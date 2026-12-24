package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import jolt "../physics"
import tracy "../util/odin-tracy"

physics_filter_matches :: proc(
	object: ^classes.Object,
	filters: []datatypes.Raycast_Instance_Reference,
) -> bool {
	for filter in filters {
		root := cast(^classes.Object)filter.object
		if root != nil && (object == root || classes.Is_Descendant_Of(object, root)) {return true}
	}
	return false
}

physics_is_query_candidate :: proc(part: ^classes.Part, params: ^$Params) -> bool {
	if params == nil {return part.can_query}
	if !params.BruteForceAllSlow {
		if params.RespectCanCollide {
			if !part.can_collide {return false}
		} else if !part.can_query {return false}
	}
	object := &part.object
	if params.ExcludeFilterSet &&
	   physics_filter_matches(object, params.ExcludeInstances[:]) {return false}
	if params.IncludeFilterSet &&
	   !physics_filter_matches(object, params.IncludeInstances[:]) {return false}
	if params.LegacyFilterSet {
		matches := physics_filter_matches(object, params.FilterDescendantsInstances[:])
		if params.FilterType == .Exclude && matches {return false}
		if params.FilterType == .Include && !matches {return false}
	}
	return true
}


terrain_material_at_world :: proc(
	service: ^Physics,
	position: datatypes.Vector3,
) -> enums.Material {
	if service.data_model == nil {return .Air}
	descriptor := Find_Service(service.data_model.registry, "Terrain")
	if descriptor == nil {return .Air}
	terrain := cast(^Terrain)descriptor.object
	if terrain == nil {return .Air}
	x, y, z := terrain_cell_from_world(terrain, position)
	if cell, ok := terrain_get_cell(terrain, x, y, z); ok {
		return cell.material
	}
	return .Air
}

PHYSICS_RAY_LAZY_REJECTS :: 40
PHYSICS_RAY_RECENT_REJECTS :: 16

@(thread_local)
physics_ray_recent: [PHYSICS_RAY_RECENT_REJECTS]kineffi.JPH_BodyID
@(thread_local)
physics_ray_recent_count: int

Physics_Ray_Accept :: proc(part: ^classes.Part, data: rawptr) -> bool

physics_ray_body_accepted :: proc(
	service: ^Physics,
	id: kineffi.JPH_BodyID,
	accept: Physics_Ray_Accept,
	data: rawptr,
) -> bool {
	if service.terrain_body_ids[id] {return true}
	if part, found := service.scatter.parts[id]; found {return accept(part, data)}
	part := physics_part_for_body(service, id)
	if part == nil ||
	   part.part_index < 0 ||
	   part.part_index >= len(service.bodies) ||
	   service.bodies[part.part_index].body_id != id {return false}
	return accept(part, data)
}

physics_cast_filtered_ray :: proc(
	service: ^Physics,
	origin, direction: datatypes.Vector3,
	accept: Physics_Ray_Accept,
	data: rawptr,
) -> (
	result: kineffi.JPH_RayCastResult,
	hit: bool,
) {
	tracy.ZoneNC("Jolt Raycast", 0xE06C75)
	start := kineffi.JPH_RVec3{f64(origin.x), f64(origin.y), f64(origin.z)}
	displacement := kineffi.JPH_Vec3{f32(direction.x), f32(direction.y), f32(direction.z)}
	rejected: [PHYSICS_RAY_LAZY_REJECTS]kineffi.JPH_BodyID
	count := 0
	for id in physics_ray_recent[:min(physics_ray_recent_count, PHYSICS_RAY_RECENT_REJECTS)] {
		if physics_ray_body_accepted(service, id, accept, data) {continue}
		rejected[count] = id
		count += 1
	}
	for ; count < len(rejected); count += 1 {
		result, hit = jolt.System_Cast_Ray(
			&service.system,
			start,
			displacement,
			rejected[:count],
			.Exclude if count > 0 else .None,
		)
		if !hit {return {}, false}
		if physics_ray_body_accepted(service, result.bodyID, accept, data) {return}
		rejected[count] = result.bodyID
		physics_ray_recent[physics_ray_recent_count % PHYSICS_RAY_RECENT_REJECTS] = result.bodyID
		physics_ray_recent_count += 1
	}

	candidates: [dynamic]kineffi.JPH_BodyID
	defer delete(candidates)
	for _, terrain_body in service.terrain_bodies {
		if terrain_body != kineffi.JPH_BODY_ID_INVALID {append(&candidates, terrain_body)}
	}
	for id, part in service.scatter.parts {
		if accept(part, data) {append(&candidates, id)}
	}
	for body in service.bodies {
		if accept(cast(^classes.Part)body.object, data) {append(&candidates, body.body_id)}
	}
	if len(candidates) == 0 {return {}, false}
	return jolt.System_Cast_Ray(&service.system, start, displacement, candidates[:], .Include)
}

Physics_Raycast :: proc(
	service: ^Physics,
	workspace: ^classes.Object,
	origin, direction: datatypes.Vector3,
	params: ^datatypes.RaycastParams = nil,
	synchronize := true,
) -> (
	result: datatypes.RaycastResult,
	hit: bool,
) {
	if service == nil || !service.initialized || datatypes.Vec3_Magnitude(direction) == 0 {return}

	if synchronize {Physics_Synchronize(service, workspace)}

	accept :: proc(part: ^classes.Part, data: rawptr) -> bool {
		return physics_is_query_candidate(part, cast(^datatypes.RaycastParams)data)
	}
	native_result, did_hit := physics_cast_filtered_ray(service, origin, direction, accept, params)
	if !did_hit {return}


	if service.terrain_body_ids[native_result.bodyID] {
		hit_position := datatypes.Vector3 {
			native_result.position.x,
			native_result.position.y,
			native_result.position.z,
		}
		result = datatypes.RaycastResult {
			Position    = hit_position,
			Normal      = {
				f64(native_result.normal.x),
				f64(native_result.normal.y),
				f64(native_result.normal.z),
			},
			Distance    = f32(datatypes.Vec3_Magnitude(direction) * f64(native_result.fraction)),
			Material    = terrain_material_at_world(service, hit_position),
			InstanceRef = 0,
			ObjectRef   = nil,
		}
		return result, true
	}


	part := physics_part_for_body(service, native_result.bodyID)
	if part == nil {part = service.scatter.parts[native_result.bodyID]}
	if part == nil {return}
	result = datatypes.RaycastResult {
		Position    = {
			native_result.position.x,
			native_result.position.y,
			native_result.position.z,
		},
		Normal      = {
			f64(native_result.normal.x),
			f64(native_result.normal.y),
			f64(native_result.normal.z),
		},
		Distance    = f32(datatypes.Vec3_Magnitude(direction) * f64(native_result.fraction)),
		Material    = part.material,
		InstanceRef = part.lua_ref,
		ObjectRef   = part,
	}
	return result, true
}

physics_overlap_part :: proc(
	service: ^Physics,
	part: ^classes.Part,
	candidates, results: []kineffi.JPH_BodyID,
	tolerance: f32,
	planar_only := false,
) -> []kineffi.JPH_BodyID {
	if len(candidates) == 0 {return nil}
	index := part.part_index
	if index < 0 || index >= len(service.bodies) || service.bodies[index].object != &part.object {
		return nil
	}
	body_id := service.bodies[index].body_id

	shape := kineffi.JPH_BodyInterface_GetShape(service.system.body_interface, body_id)
	if shape == nil {return nil}
	position: kineffi.JPH_RVec3
	rotation: kineffi.JPH_Quat
	kineffi.JPH_BodyInterface_GetPositionAndRotation(
		service.system.body_interface,
		body_id,
		&position,
		&rotation,
	)
	count := kineffi.JPH_PhysicsSystem_OverlapShapeEx(
		service.system.handle,
		shape,
		&position,
		&rotation,
		tolerance,
		i32(planar_only),
		raw_data(candidates),
		u32(len(candidates)),
		.Include,
		raw_data(results),
		u32(len(results)),
	)
	return results[:count]
}
