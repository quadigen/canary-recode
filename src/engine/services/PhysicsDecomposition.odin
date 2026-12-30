package services

import kineffi "../bindings"
import classes "../classes"
import tracy "../util/odin-tracy"
import "core:strings"
import "core:sync"
import "core:thread"

PHYSICS_DECOMPOSITION_INLINE_INDICES :: 3 * 2000

Physics_Decomposition_Job :: struct {
	worker:   ^thread.Thread,
	key:      Physics_Shape_Cache_Key,
	vertices: []kineffi.JPH_Vec3,
	indices:  [dynamic]u32,
	shape:    kineffi.JPH_ShapeRef,
	cancel:   i32,
}

physics_decomposition_deferred :: proc(service: ^Physics, index_count: int) -> bool {
	return(
		thread.IS_SUPPORTED &&
		service != nil &&
		index_count > PHYSICS_DECOMPOSITION_INLINE_INDICES \
	)
}

physics_decomposition_run :: proc(t: ^thread.Thread) {
	tracy.ZoneNC("Mesh Decomposition Worker", 0xC678DD)
	job := cast(^Physics_Decomposition_Job)t.data
	scale := kineffi.JPH_Vec3 {
		PHYSICS_MESH_BASE_SCALE,
		PHYSICS_MESH_BASE_SCALE,
		PHYSICS_MESH_BASE_SCALE,
	}
	job.shape = kineffi.JPH_VHACD_Compound_CreateCancellable(
		raw_data(job.vertices),
		u32(len(job.vertices)),
		raw_data(job.indices),
		u32(len(job.indices)),
		&scale,
		&job.cancel,
	)
}

physics_queue_decomposition :: proc(
	service: ^Physics,
	key: Physics_Shape_Cache_Key,
	vertices: []kineffi.JPH_Vec3,
	indices: [dynamic]u32,
) {
	job := new(Physics_Decomposition_Job)
	job.key = key
	job.key.mesh_id = strings.clone(key.mesh_id)
	job.vertices = vertices
	job.indices = indices
	append(&service.decompositions, job)
}

physics_release_decomposition :: proc(job: ^Physics_Decomposition_Job) {
	if job.worker != nil {
		sync.atomic_store(&job.cancel, 1)
		thread.join(job.worker)
		thread.destroy(job.worker)
	}
	if job.shape != nil {kineffi.JPH_Shape_Destroy(job.shape)}
	delete(job.key.mesh_id)
	delete(job.vertices)
	delete(job.indices)
	free(job)
}

physics_release_decompositions :: proc(service: ^Physics) {
	for job in service.decompositions {physics_release_decomposition(job)}
	delete(service.decompositions)
	service.decompositions = nil
}

physics_poll_decompositions :: proc(service: ^Physics) {
	for len(service.decompositions) > 0 {
		job := service.decompositions[0]
		base, wanted := &service.mesh_base_cache[job.key]
		if job.worker == nil && wanted {
			job.worker = thread.create(physics_decomposition_run)
			if job.worker != nil {
				job.worker.data = job
				thread.start(job.worker)
				return
			}
		}
		if job.worker != nil {
			if !wanted {sync.atomic_store(&job.cancel, 1)}
			if !thread.is_done(job.worker) {return}
		}
		if wanted && job.shape != nil {
			physics_mesh_base_destroy(base^)
			base^ = {
				shape = job.shape,
			}
			job.shape = nil
			physics_clear_mesh_shape_cache(service)
			physics_refresh_mesh_bodies(service, job.key)
		}
		ordered_remove(&service.decompositions, 0)
		physics_release_decomposition(job)
	}
}

physics_part_uses_mesh :: proc(part: ^classes.Part, key: Physics_Shape_Cache_Key) -> bool {
	mesh := physics_mesh_part_of(part)
	return(
		mesh != nil &&
		mesh.mesh_index == key.mesh_index &&
		mesh.editable_mesh_id == key.editable_mesh_id &&
		classes.MeshPart_Source_Path(mesh) == key.mesh_id \
	)
}

physics_refresh_mesh_bodies :: proc(service: ^Physics, key: Physics_Shape_Cache_Key) {
	parts: [dynamic]^classes.Part
	defer delete(parts)
	for body in service.bodies {
		part := cast(^classes.Part)body.object
		if part != nil && !part.destroyed && physics_part_uses_mesh(part, key) {append(&parts, part)}
	}
	for part in parts {
		index := physics_find_body_index(service, &part.object)
		if index < 0 {continue}
		linear, angular: kineffi.JPH_Vec3
		moving := service.bodies[index].motion_properties != nil
		if moving {
			body_interface := service.system.body_interface
			id := service.bodies[index].body_id
			kineffi.JPH_BodyInterface_GetLinearVelocity(body_interface, id, &linear)
			kineffi.JPH_BodyInterface_GetAngularVelocity(body_interface, id, &angular)
		}
		physics_refresh_part(service, part)
		index = physics_find_body_index(service, &part.object)
		if !moving || index < 0 || service.bodies[index].motion_properties == nil {continue}
		id := service.bodies[index].body_id
		kineffi.JPH_BodyInterface_SetLinearVelocity(service.system.body_interface, id, &linear)
		kineffi.JPH_BodyInterface_SetAngularVelocity(service.system.body_interface, id, &angular)
	}
	if len(parts) > 0 {service.weld_groups_dirty = true}

	clear(&parts)
	for _, part in service.scatter.parts {
		if part != nil && physics_part_uses_mesh(part, key) {append(&parts, part)}
	}
	for part in parts {physics_scatter_forget_part(service, part)}
}
