package services
// wire:service

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import jolt "../physics"
import vm "../vm"

Physics_Class := classes.Class_Info {
	name   = "Physics",
	parent = &Service_Class,
}

Physics_Body :: struct {
	object:                         ^classes.Object,
	body_id:                        kineffi.JPH_BodyID,
	layer:                          kineffi.JPH_ObjectLayer,
	size:                           datatypes.Vector3,
	shape:                          enums.PartType,
	material:                       enums.Material,
	has_custom_physical_properties: bool,
	custom_physical_properties:     datatypes.PhysicalProperties,
	anchored:                       bool,
	can_collide:                    bool,
	remote:                         bool,
	script_moved:                   bool,
	assembly_anchored:              bool,
	assembly:                       int,
	velocity_requests:              bit_set[Physics_Velocity_Request],
	gravity:                        datatypes.Vector3,
	gravity_factor:                 f32,
	motion_properties:              kineffi.JPH_MotionPropertiesRef,
	volume:                         f32,
	water_submersion:               f32,
	max_linear_velocity:            f32,
	linear_cast:                    bool,
	speed_limit_floor:              f32,
	last_cframe:                    datatypes.CFrame,
	mesh_id:                        string,
	mesh_index:                     u32,
	editable_mesh_id:               u32,
	editable_mesh_version:          u64,
	collision_fidelity:             enums.CollisionFidelity,
}

Physics :: struct {
	using service:                Service,
	wake_regions:                 [dynamic]Physics_Region,
	pending_parts:                [dynamic]^classes.Part,
	system:                       jolt.System,
	bodies:                       [dynamic]Physics_Body,
	body_to_part:                 map[kineffi.JPH_BodyID]^classes.Part,
	contact_listener:             kineffi.JPH_ContactListenerRef,
	character_capsules:           map[kineffi.JPH_BodyID]^classes.Part,
	deformable_contacts:          map[Deformable_Contact_Key]Deformable_Contact,
	previous_deformable_contacts: map[Deformable_Contact_Key]Deformable_Contact,
	active_contacts:              map[Contact_Pair_Key]i32,
	character_bodies:             map[kineffi.JPH_BodyID]bool,
	dormant_contacts:             map[Contact_Pair_Key]u8,
	removed_contact_bodies:       map[kineffi.JPH_BodyID]^classes.Part,
	gravity:                      f32,
	mesh_shape_cache:             map[Physics_Shape_Cache_Key]kineffi.JPH_ShapeRef,
	mesh_base_cache:              map[Physics_Shape_Cache_Key]Physics_Mesh_Base,
	decompositions:               [dynamic]^Physics_Decomposition_Job,
	primitive_shape_cache:        []Physics_Primitive_Shape_Entry,
	terrain_valid:                bool,
	terrain_bodies:               map[Terrain_Chunk_Key]kineffi.JPH_BodyID,
	terrain_chunk_triangles:      map[Terrain_Chunk_Key]int,
	terrain_body_ids:             map[kineffi.JPH_BodyID]bool,
	terrain_version:              u64,
	terrain_ticks:                u64,
	scatter:                      Physics_Scatter,
	terrain_triangles:            int,
	collision_steps:              int,
	max_linear_speed:             f32,
	step_clamp:                   f32,
	weld_groups_dirty:            bool,
	weld_revision:                u64,
	assemblies:                   [dynamic]Physics_Assembly,
	assembly_members:             [dynamic]kineffi.JPH_AssemblyMember,
	assembly_solvers:             [dynamic]kineffi.JPH_AssemblyRef,
	assembly_links:               [dynamic]Physics_Assembly_Link,
	weld_groups:                  map[kineffi.JPH_BodyID]kineffi.JPH_BodyID,
	scratch_parts:                [dynamic]^classes.Part,
	scratch_parts_workspace:      ^classes.Object,
	constraint_steps:             [dynamic]Physics_Cached_Constraint,
	constraint_epoch:             u64,
	constraint_workspace:         ^classes.Object,
	scratch_excluded_pairs:       [dynamic]kineffi.JPH_BodyID,
	applied_excluded_pairs:       [dynamic]kineffi.JPH_BodyID,
	scratch_ray_candidates:       [dynamic]kineffi.JPH_BodyID,
	scratch_sweep_candidates:     [dynamic]kineffi.JPH_BodyID,
	sync_epoch:                   u64,
	synced_structure_epoch:       u64,
	synced_epoch:                 u64,
	has_synced:                   bool,
	sync_bumped:                  bool,
	body_ids:                     [dynamic]kineffi.JPH_BodyID,
	initialized:                  bool,
	cloth_candidates:             [dynamic]kineffi.JPH_BodyID,
	cloth_collision_shape:        kineffi.JPH_ShapeRef,
	water_splashes:               [WATER_SPLASH_CAPACITY]Water_Splash_Event,
	water_splash_count:           int,
	cloth_jobs:                   [dynamic]Cloth_Physics_Job,
	cloth_workers:                Cloth_Physics_Workers,
}

MAX_COLLISION_SUBSTEPS :: 8


PHYSICS_PRIMITIVE_CACHE_CAPACITY :: 128

Physics_Primitive_Shape_Key :: struct {
	shape: enums.PartType,
	size:  datatypes.Vector3,
}

Physics_Primitive_Shape_Entry :: struct {
	key:   Physics_Primitive_Shape_Key,
	shape: kineffi.JPH_ShapeRef,
}


Physics_Shape_Cache_Key :: struct {
	mesh_id:               string,
	mesh_index:            u32,
	editable_mesh_id:      u32,
	editable_mesh_version: u64,
	size:                  datatypes.Vector3,
	fidelity:              enums.CollisionFidelity,
}

Physics_Set_Gravity :: proc(service: ^Physics, gravity: f32) {
	if service == nil {return}
	value := max(gravity, 0)
	if service.gravity == value {return}
	service.gravity = value
	if service.initialized {jolt.System_Set_Gravity(&service.system, value)}
}


Physics_Set_Collision_Substeps :: proc(service: ^Physics, substeps: int) {
	if service == nil {return}
	service.collision_steps = clamp(substeps, 1, MAX_COLLISION_SUBSTEPS)
}


MAX_SLEEP_THRESHOLD :: 2.0
MAX_SLEEP_DELAY :: 10.0


Physics_Set_Sleep_Threshold :: proc(service: ^Physics, velocity: f64) {
	if service == nil {return}
	value := f32(clamp(velocity, 0, MAX_SLEEP_THRESHOLD))
	solver := service.system.solver
	if solver.point_velocity_sleep_threshold == value {return}
	solver.point_velocity_sleep_threshold = value
	service.system.solver = solver
	jolt.System_Apply_Solver(&service.system, &solver)
}


Physics_Set_Sleep_Delay :: proc(service: ^Physics, seconds: f64) {
	if service == nil {return}
	value := f32(clamp(seconds, 0, MAX_SLEEP_DELAY))
	solver := service.system.solver
	if solver.time_before_sleep == value {return}
	solver.time_before_sleep = value
	service.system.solver = solver
	jolt.System_Apply_Solver(&service.system, &solver)
}

physics_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(Physics)
	service.service = Service_Init(&Physics_Class, "Physics", data_model)
	classes.humanoid_floor_probe = humanoid_floor_probe
	service.gravity = 196.2
	service.mesh_shape_cache = make(map[Physics_Shape_Cache_Key]kineffi.JPH_ShapeRef)
	service.mesh_base_cache = make(map[Physics_Shape_Cache_Key]Physics_Mesh_Base)
	service.terrain_bodies = make(map[Terrain_Chunk_Key]kineffi.JPH_BodyID)
	service.terrain_chunk_triangles = make(map[Terrain_Chunk_Key]int)
	service.terrain_body_ids = make(map[kineffi.JPH_BodyID]bool)
	service.collision_steps = DEFAULT_COLLISION_SUBSTEPS
	service.step_clamp = 0.1
	service.system, service.initialized = jolt.System_Create_3D()
	if service.initialized {
		physics_groups_apply(service)
		jolt.System_Set_Gravity(&service.system, service.gravity)
		service.contact_listener = kineffi.JPH_ContactListener_Create()
		if service.contact_listener != nil {
			kineffi.JPH_PhysicsSystem_SetContactListener(
				service.system.handle,
				service.contact_listener,
			)
		}
	}
	return &service.object
}

physics_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^Physics)object
	physics_release_softbodies(service)
	physics_stop_cloth_workers(service)
	if service.cloth_collision_shape !=
	   nil {kineffi.JPH_Shape_Destroy(service.cloth_collision_shape)}
	delete(service.cloth_candidates)
	delete(service.cloth_jobs)

	physics_release_assembly_solvers(service)
	delete(service.assembly_solvers)
	delete(service.assembly_links)
	for body in service.bodies {physics_destroy_body(service, body, false)}

	physics_scatter_destroy(service)
	physics_release_decompositions(service)
	physics_destroy_terrain_body(service)
	delete(service.terrain_bodies)
	delete(service.terrain_chunk_triangles)
	delete(service.terrain_body_ids)
	delete(service.body_to_part)
	delete(service.weld_groups)
	delete(service.assemblies)
	delete(service.assembly_members)
	delete(service.character_capsules)
	delete(service.deformable_contacts)
	delete(service.previous_deformable_contacts)
	delete(service.active_contacts)
	delete(service.character_bodies)
	delete(service.dormant_contacts)
	delete(service.removed_contact_bodies)
	delete(service.bodies)
	delete(service.wake_regions)
	delete(service.pending_parts)
	delete(service.body_ids)

	delete(service.scratch_parts)
	delete(service.constraint_steps)
	delete(service.scratch_excluded_pairs)
	delete(service.applied_excluded_pairs)
	delete(service.scratch_ray_candidates)
	delete(service.scratch_sweep_candidates)
	physics_clear_mesh_shape_cache(service)
	delete(service.mesh_shape_cache)
	for key, base in service.mesh_base_cache {
		delete(key.mesh_id)
		physics_mesh_base_destroy(base)
	}
	delete(service.mesh_base_cache)
	for entry in service.primitive_shape_cache {
		if entry.shape != nil {kineffi.JPH_Shape_Destroy(entry.shape)}
	}
	delete(service.primitive_shape_cache)
	jolt.System_Destroy_3D(&service.system)
	if service.contact_listener != nil {
		kineffi.JPH_ContactListener_Destroy(service.contact_listener)
		service.contact_listener = nil
	}
	classes.Object_Destroy(object)
	free(service)
}

physics_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^Physics)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, service.initialized)
	case "Gravity":
		vm.PushNumber(L, f64(service.gravity))
	case "BodyCount":
		vm.PushNumber(L, f64(len(service.bodies)))
	case "PhysicsThreadCount":
		vm.PushNumber(L, f64(jolt.System_Num_Threads(&service.system)))
	case "CollisionSubsteps":
		vm.PushNumber(L, f64(service.collision_steps))
	case "SleepThreshold":
		vm.PushNumber(L, f64(service.system.solver.point_velocity_sleep_threshold))
	case "SleepDelay":
		vm.PushNumber(L, f64(service.system.solver.time_before_sleep))
	case:
		return false
	}
	return true
}

physics_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^Physics)object
	switch key {
	case "Gravity":
		Physics_Set_Gravity(service, f32(vm.ArgNumber(L, value_index)))
		return true
	case "CollisionSubsteps":
		Physics_Set_Collision_Substeps(service, int(vm.ArgNumber(L, value_index)))
		return true
	case "SleepThreshold":
		Physics_Set_Sleep_Threshold(service, vm.ArgNumber(L, value_index))
		return true
	case "SleepDelay":
		Physics_Set_Sleep_Delay(service, vm.ArgNumber(L, value_index))
		return true
	case:
		return false
	}
	return true
}

Register_Physics_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Physics_Class,
		physics_construct,
		physics_destroy,
		creatable = false,
		get = physics_get,
		set = physics_set,
		properties = []string {
			"Enabled",
			"Gravity",
			"BodyCount",
			"PhysicsThreadCount",
			"CollisionSubsteps",
			"SleepThreshold",
			"SleepDelay",
		},
		events = []string{},
		methods = []string{},
	)
}
