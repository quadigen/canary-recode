package kineffi

when ODIN_OS == .JS {
	foreign import lib "../../../build/web-native/lib/kine_jolt_web.o"
} else when ODIN_OS == .Windows {
	foreign import lib {"../../../vendor/build/lib/kine_jolt.lib", "../../../vendor/build/lib/kine_jolt_core.lib"}
} else when #config(KINE_ANDROID, false) {
	foreign import lib "../../../build/android-native/lib/libJoltWrapper.a"
} else when ODIN_OS == .Linux {
	foreign import lib {"../../../vendor/build/lib/KinemiumLibs.a", "system:stdc++", "system:m", "system:pthread"}
} else {
	foreign import lib {"../../../vendor/build/lib/KinemiumLibs.a", "system:c++"}
}

JPH_Vec3 :: struct {
	x: f32,
	y: f32,
	z: f32,
}

JPH_RVec3 :: struct {
	x: f64,
	y: f64,
	z: f64,
}

JPH_Quat :: struct {
	x: f32,
	y: f32,
	z: f32,
	w: f32,
}

JPH_Triangle :: struct {
	v1:            JPH_Vec3,
	v2:            JPH_Vec3,
	v3:            JPH_Vec3,
	materialIndex: u32,
}

JPH_ShapeRef :: rawptr
JPH_BodyCreationSettingsRef :: rawptr
JPH_BodyRef :: rawptr
JPH_BodyID :: u32
JPH_ObjectLayer :: u32
JPH_BroadPhaseLayer :: u32
JPH_PhysicsSystemRef :: rawptr
JPH_BodyInterfaceRef :: rawptr
JPH_JobSystemRef :: rawptr
JPH_BroadPhaseLayerInterfaceRef :: rawptr
JPH_ObjectLayerPairFilterRef :: rawptr
JPH_ObjectVsBroadPhaseLayerFilterRef :: rawptr
JPH_MotionPropertiesRef :: rawptr
JPH_ContactListenerRef :: rawptr
JPH_ConstraintRef :: rawptr
JPH_RopeRef :: rawptr
JPH_ROPE_MAX_POINTS :: 49

JPH_BODY_ID_INVALID :: JPH_BodyID(0xffffffff)

JPH_MotionType :: enum i32 {
	Static    = 0,
	Kinematic = 1,
	Dynamic   = 2,
}

JPH_ActivationMode :: enum i32 {
	Activate     = 0,
	DontActivate = 1,
}

JPH_ConstraintSpace :: enum i32 {
	LocalToBodyCOM = 0,
	WorldSpace     = 1,
}

JPH_SpringMode :: enum u32 {
	FrequencyAndDamping               = 0,
	StiffnessAndDamping               = 1,
	MassNormalizedStiffnessAndDamping = 2,
}

JPH_MotorState :: enum i32 {
	Off                 = 0,
	Velocity            = 1,
	Position            = 2,
	PositionAndVelocity = 3,
}

JPH_SwingType :: enum u32 {
	Cone    = 0,
	Pyramid = 1,
}

JPH_SixDOFAxis :: enum u32 {
	TranslationX = 0,
	TranslationY = 1,
	TranslationZ = 2,
	RotationX    = 3,
	RotationY    = 4,
	RotationZ    = 5,
}

JPH_SIX_DOF_AXIS_COUNT :: u32(6)
JPH_SIX_DOF_TRANSLATION_AXIS_COUNT :: u32(3)

JPH_RayFilterMode :: enum i32 {
	None           = 0,
	Exclude        = 1,
	Include        = 2,
	Include_Sorted = 3,
}


JPH_MotionQuality :: enum i32 {
	Discrete   = 0,
	LinearCast = 1,
}


JPH_AllowedDOF :: enum u32 {
	TranslationX = 0,
	TranslationY = 1,
	TranslationZ = 2,
	RotationX    = 3,
	RotationY    = 4,
	RotationZ    = 5,
}
JPH_AllowedDOFs :: bit_set[JPH_AllowedDOF;u32]
JPH_ALLOWED_DOFS_ALL :: JPH_AllowedDOFs {
	.TranslationX,
	.TranslationY,
	.TranslationZ,
	.RotationX,
	.RotationY,
	.RotationZ,
}

JPH_SpringSettings :: struct {
	mode:                 JPH_SpringMode,
	frequencyOrStiffness: f32,
	damping:              f32,
}

JPH_MotorSettings :: struct {
	springSettings: JPH_SpringSettings,
	minForceLimit:  f32,
	maxForceLimit:  f32,
	minTorqueLimit: f32,
	maxTorqueLimit: f32,
}

JPH_ConstraintSettings :: struct {
	enabled:                  u8,
	priority:                 u32,
	numVelocityStepsOverride: u32,
	numPositionStepsOverride: u32,
	drawConstraintSize:       f32,
	userData:                 u64,
}

JPH_FixedConstraintSettings :: struct {
	base:            JPH_ConstraintSettings,
	space:           JPH_ConstraintSpace,
	autoDetectPoint: u8,
	point1:          JPH_RVec3,
	axisX1:          JPH_Vec3,
	axisY1:          JPH_Vec3,
	point2:          JPH_RVec3,
	axisX2:          JPH_Vec3,
	axisY2:          JPH_Vec3,
}

JPH_DistanceConstraintSettings :: struct {
	base:                 JPH_ConstraintSettings,
	space:                JPH_ConstraintSpace,
	point1:               JPH_RVec3,
	point2:               JPH_RVec3,
	minDistance:          f32,
	maxDistance:          f32,
	limitsSpringSettings: JPH_SpringSettings,
}

JPH_HingeConstraintSettings :: struct {
	base:                 JPH_ConstraintSettings,
	space:                JPH_ConstraintSpace,
	point1:               JPH_RVec3,
	hingeAxis1:           JPH_Vec3,
	normalAxis1:          JPH_Vec3,
	point2:               JPH_RVec3,
	hingeAxis2:           JPH_Vec3,
	normalAxis2:          JPH_Vec3,
	limitsMin:            f32,
	limitsMax:            f32,
	limitsSpringSettings: JPH_SpringSettings,
	maxFrictionTorque:    f32,
	motorSettings:        JPH_MotorSettings,
}

JPH_SliderConstraintSettings :: struct {
	base:                 JPH_ConstraintSettings,
	space:                JPH_ConstraintSpace,
	autoDetectPoint:      u8,
	point1:               JPH_RVec3,
	sliderAxis1:          JPH_Vec3,
	normalAxis1:          JPH_Vec3,
	point2:               JPH_RVec3,
	sliderAxis2:          JPH_Vec3,
	normalAxis2:          JPH_Vec3,
	limitsMin:            f32,
	limitsMax:            f32,
	limitsSpringSettings: JPH_SpringSettings,
	maxFrictionForce:     f32,
	motorSettings:        JPH_MotorSettings,
}

JPH_SixDOFConstraintSettings :: struct {
	base:                 JPH_ConstraintSettings,
	space:                JPH_ConstraintSpace,
	position1:            JPH_RVec3,
	axisX1:               JPH_Vec3,
	axisY1:               JPH_Vec3,
	position2:            JPH_RVec3,
	axisX2:               JPH_Vec3,
	axisY2:               JPH_Vec3,
	maxFriction:          [6]f32,
	swingType:            JPH_SwingType,
	limitMin:             [6]f32,
	limitMax:             [6]f32,
	limitsSpringSettings: [3]JPH_SpringSettings,
	motorSettings:        [6]JPH_MotorSettings,
}

JPH_RayCastResult :: struct {
	position: JPH_RVec3,
	normal:   JPH_Vec3,
	bodyID:   JPH_BodyID,
	fraction: f32,
}

JPH_MeshSoftBodySettings :: struct {
	mass, spring_compliance, bend_compliance, linear_damping: f32,
	pressure, friction, gravity_factor, vertex_radius:        f32,
	iterations:                                               u32,
}
JPH_SoftBodyCollider :: struct {
	body_id:        JPH_BodyID,
	closed_surface: u32,
}

JPH_AssemblyRef :: distinct rawptr
JPH_AssemblyMember :: struct {
	body:     JPH_BodyID,
	position: JPH_Vec3,
	rotation: JPH_Quat,
}

JPH_PhysicsSettings :: struct {
	num_velocity_steps:             u32,
	num_position_steps:             u32,
	speculative_contact_distance:   f32,
	min_velocity_for_restitution:   f32,
	time_before_sleep:              f32,
	point_velocity_sleep_threshold: f32,
	allow_sleeping:                 u32,
	_padding:                       u32,
}

JPH_PhysicsSystemSettings :: struct {
	maxBodies:                     u32,
	numBodyMutexes:                u32,
	maxBodyPairs:                  u32,
	maxContactConstraints:         u32,
	_padding:                      u32,
	broadPhaseLayerInterface:      JPH_BroadPhaseLayerInterfaceRef,
	objectLayerPairFilter:         JPH_ObjectLayerPairFilterRef,
	objectVsBroadPhaseLayerFilter: JPH_ObjectVsBroadPhaseLayerFilterRef,
}

JPH_QueueJobFunction :: proc "c" (_context: rawptr, job: rawptr)
JPH_QueueJobsFunction :: proc "c" (_context: rawptr, jobs: ^rawptr, numJobs: u32)

JPH_JobSystemConfig :: struct {
	_context:       rawptr,
	queueJob:       JPH_QueueJobFunction,
	queueJobs:      JPH_QueueJobsFunction,
	maxConcurrency: u32,
	maxBarriers:    u32,
	observeThreads: u32,
	_padding:       u32,
}

JPH_ContactManifoldData :: struct {
	normal:           JPH_Vec3,
	penetrationDepth: f32,
	numContactPoints: u32,
	contactPoints:    [4]JPH_RVec3,
	relativeVelocity: JPH_Vec3,
}

JPH_ContactAddedCallback :: proc "c" (
	body1: JPH_BodyID,
	body2: JPH_BodyID,
	manifold: ^JPH_ContactManifoldData,
)
JPH_ContactPersistedCallback :: proc "c" (
	body1: JPH_BodyID,
	body2: JPH_BodyID,
	manifold: ^JPH_ContactManifoldData,
)
JPH_ContactRemovedCallback :: proc "c" (
	body1: JPH_BodyID,
	body2: JPH_BodyID,
	subShapeID1: u32,
	subShapeID2: u32,
)

JPH_ContactListener_Procs :: struct {
	OnContactAdded:     JPH_ContactAddedCallback,
	OnContactPersisted: JPH_ContactPersistedCallback,
	OnContactRemoved:   JPH_ContactRemovedCallback,
}

@(default_calling_convention = "c")
foreign lib {


	JPH_Init :: proc() -> i32 ---
	JPH_Shutdown :: proc() ---
	JPH_Get_Num_Cores :: proc() -> u32 ---
	JPH_JobSystemThreadPool_Create :: proc(config: ^JPH_JobSystemConfig) -> JPH_JobSystemRef ---
	JPH_JobSystem_Destroy :: proc(jobSystem: JPH_JobSystemRef) ---
	JPH_JobSystem_Get_Num_Threads :: proc(jobSystem: JPH_JobSystemRef) -> u32 ---
	JPH_JobSystem_Get_Observed_Thread_Count :: proc(jobSystem: JPH_JobSystemRef) -> u32 ---


	JPH_BroadPhaseLayerInterfaceTable_Create :: proc(numObjectLayers: u32, numBroadPhaseLayers: u32) -> JPH_BroadPhaseLayerInterfaceRef ---
	JPH_BroadPhaseLayerInterfaceTable_Destroy :: proc(bpInterface: JPH_BroadPhaseLayerInterfaceRef) ---
	JPH_BroadPhaseLayerInterfaceTable_MapObjectToBroadPhaseLayer :: proc(bpInterface: JPH_BroadPhaseLayerInterfaceRef, objectLayer: JPH_ObjectLayer, broadPhaseLayer: JPH_BroadPhaseLayer) ---
	JPH_ObjectLayerPairFilterTable_Create :: proc(numObjectLayers: u32) -> JPH_ObjectLayerPairFilterRef ---
	JPH_ObjectLayerPairFilterTable_Destroy :: proc(filter: JPH_ObjectLayerPairFilterRef) ---
	JPH_ObjectLayerPairFilterTable_EnableCollision :: proc(filter: JPH_ObjectLayerPairFilterRef, layer1: JPH_ObjectLayer, layer2: JPH_ObjectLayer) ---
	JPH_ObjectLayerPairFilterTable_DisableCollision :: proc(filter: JPH_ObjectLayerPairFilterRef, layer1: JPH_ObjectLayer, layer2: JPH_ObjectLayer) ---
	JPH_ObjectLayerPairFilterTable_ShouldCollide :: proc(filter: JPH_ObjectLayerPairFilterRef, layer1: JPH_ObjectLayer, layer2: JPH_ObjectLayer) -> i32 ---
	JPH_ObjectVsBroadPhaseLayerFilterTable_Create :: proc(bpInterface: JPH_BroadPhaseLayerInterfaceRef, numBroadPhaseLayers: u32, objectLayerPairFilter: JPH_ObjectLayerPairFilterRef, numObjectLayers: u32) -> JPH_ObjectVsBroadPhaseLayerFilterRef ---
	JPH_ObjectVsBroadPhaseLayerFilterTable_Destroy :: proc(filter: JPH_ObjectVsBroadPhaseLayerFilterRef) ---
	JPH_ObjectVsBroadPhaseLayerFilterTable_ShouldCollide :: proc(filter: JPH_ObjectVsBroadPhaseLayerFilterRef, objectLayer: JPH_ObjectLayer, broadPhaseLayer: JPH_BroadPhaseLayer) -> i32 ---


	JPH_BoxShape_Create :: proc(halfExtent: ^JPH_Vec3, convexRadius: f32) -> JPH_ShapeRef ---
	JPH_SphereShape_Create :: proc(radius: f32) -> JPH_ShapeRef ---
	JPH_CylinderShape_Create :: proc(halfHeight: f32, radius: f32, convexRadius: f32) -> JPH_ShapeRef ---
	JPH_CapsuleShape_Create :: proc(halfHeight: f32, radius: f32, convexRadius: f32) -> JPH_ShapeRef ---
	JPH_ConvexHullShape_Create :: proc(points: [^]JPH_Vec3, pointCount: u32, maxConvexRadius: f32) -> JPH_ShapeRef ---
	JPH_MeshShape_Create :: proc(triangles: [^]JPH_Triangle, triangleCount: u32) -> JPH_ShapeRef ---
	JPH_VHACD_Compound_Create :: proc(points: [^]JPH_Vec3, pointCount: u32, triangles: [^]u32, triangleCount: u32, scale: ^JPH_Vec3) -> JPH_ShapeRef ---
	JPH_VHACD_Compound_CreateCancellable :: proc(points: [^]JPH_Vec3, pointCount: u32, triangles: [^]u32, triangleCount: u32, scale: ^JPH_Vec3, cancel: ^i32) -> JPH_ShapeRef ---
	JPH_VHACD_Compound_CreateDefault :: proc(points: [^]JPH_Vec3, pointCount: u32, triangles: [^]u32, triangleCount: u32, scale: ^JPH_Vec3) -> JPH_ShapeRef ---
	JPH_Shape_AddRef :: proc(shape: JPH_ShapeRef) ---
	JPH_Shape_Destroy :: proc(shape: JPH_ShapeRef) ---
	JPH_Shape_CollectTriangles :: proc(shape: JPH_ShapeRef, position: ^JPH_RVec3, rotation: ^JPH_Quat, outVertices: [^]JPH_Vec3, maxTriangles: i32, outTruncated: ^i32) -> i32 ---


	JPH_ScaledShape_Create :: proc(shape: JPH_ShapeRef, scale: ^JPH_Vec3) -> JPH_ShapeRef ---
	JPH_RotatedTranslatedShape_Create :: proc(shape: JPH_ShapeRef, position: ^JPH_Vec3, rotation: ^JPH_Quat) -> JPH_ShapeRef ---
	JPH_OffsetCenterOfMassShape_Create :: proc(shape: JPH_ShapeRef, offset: ^JPH_Vec3) -> JPH_ShapeRef ---
	JPH_StaticCompoundShape_Create :: proc(shapes: [^]JPH_ShapeRef, positions: [^]JPH_Vec3, rotations: [^]JPH_Quat, count: u32) -> JPH_ShapeRef ---

	JPH_Shape_GetLocalBounds :: proc(shape: JPH_ShapeRef, outMin: ^JPH_Vec3, outMax: ^JPH_Vec3) ---
	JPH_Shape_GetCenterOfMass :: proc(shape: JPH_ShapeRef, outCenterOfMass: ^JPH_Vec3) ---
	JPH_Shape_GetVolume :: proc(shape: JPH_ShapeRef) -> f32 ---
	JPH_Shape_GetInnerRadius :: proc(shape: JPH_ShapeRef) -> f32 ---

	JPH_Shape_GetType :: proc(shape: JPH_ShapeRef) -> i32 ---


	JPH_BodyCreationSettings_Create3 :: proc(shape: JPH_ShapeRef, position: ^JPH_RVec3, rotation: ^JPH_Quat, motionType: JPH_MotionType, objectLayer: JPH_ObjectLayer) -> JPH_BodyCreationSettingsRef ---
	JPH_BodyCreationSettings_Destroy :: proc(settings: JPH_BodyCreationSettingsRef) ---
	JPH_BodyCreationSettings_SetAllowSleeping :: proc(settings: JPH_BodyCreationSettingsRef, allow: i32) ---
	JPH_BodyCreationSettings_SetAllowDynamicOrKinematic :: proc(settings: JPH_BodyCreationSettingsRef, allow: i32) ---
	JPH_BodyCreationSettings_SetFriction :: proc(settings: JPH_BodyCreationSettingsRef, friction: f32) ---
	JPH_BodyCreationSettings_SetRestitution :: proc(settings: JPH_BodyCreationSettingsRef, restitution: f32) ---
	JPH_BodyCreationSettings_SetLinearDamping :: proc(settings: JPH_BodyCreationSettingsRef, damping: f32) ---
	JPH_BodyCreationSettings_SetAngularDamping :: proc(settings: JPH_BodyCreationSettingsRef, damping: f32) ---
	JPH_BodyCreationSettings_SetGravityFactor :: proc(settings: JPH_BodyCreationSettingsRef, factor: f32) ---
	JPH_BodyCreationSettings_SetIsSensor :: proc(settings: JPH_BodyCreationSettingsRef, isSensor: i32) ---
	JPH_BodyCreationSettings_SetUserData :: proc(settings: JPH_BodyCreationSettingsRef, userData: u64) ---
	JPH_BodyCreationSettings_SetMotionQuality :: proc(settings: JPH_BodyCreationSettingsRef, quality: JPH_MotionQuality) ---
	JPH_BodyCreationSettings_SetMaxLinearVelocity :: proc(settings: JPH_BodyCreationSettingsRef, maxVelocity: f32) ---
	JPH_BodyCreationSettings_SetMaxAngularVelocity :: proc(settings: JPH_BodyCreationSettingsRef, maxVelocity: f32) ---

	JPH_BodyCreationSettings_SetMass :: proc(settings: JPH_BodyCreationSettingsRef, mass: f32) ---
	JPH_BodyCreationSettings_SetMaterialProperties :: proc(settings: JPH_BodyCreationSettingsRef, density, friction, restitution, frictionWeight, restitutionWeight: f32) ---

	JPH_BodyCreationSettings_SetAllowedDOFs :: proc(settings: JPH_BodyCreationSettingsRef, dofs: u32) ---
	JPH_BodyCreationSettings_SetCollideKinematicVsNonDynamic :: proc(settings: JPH_BodyCreationSettingsRef, allow: i32) ---
	JPH_BodyCreationSettings_SetUseManifoldReduction :: proc(settings: JPH_BodyCreationSettingsRef, use: i32) ---
	JPH_BodyCreationSettings_SetEnhancedInternalEdgeRemoval :: proc(settings: JPH_BodyCreationSettingsRef, enable: i32) ---


	JPH_PhysicsSystem_Create :: proc(settings: ^JPH_PhysicsSystemSettings) -> JPH_PhysicsSystemRef ---
	JPH_Rope_Create :: proc(system: JPH_PhysicsSystemRef, body0, body1: JPH_BodyID, start, end: ^JPH_RVec3, length, radius: f32, canCollide: i32, layer: JPH_ObjectLayer) -> JPH_RopeRef ---
	JPH_Rope_Destroy :: proc(rope: JPH_RopeRef) ---
	JPH_Rope_Wake :: proc(rope: JPH_RopeRef) ---
	JPH_Rope_SetCanCollide :: proc(rope: JPH_RopeRef, canCollide: i32) ---
	JPH_Rope_GetPoints :: proc(rope: JPH_RopeRef, points: ^JPH_RVec3, capacity: u32) -> u32 ---
	JPH_Rope_GetBodies :: proc(rope: JPH_RopeRef, bodies: ^JPH_BodyID, capacity: u32) -> u32 ---
	JPH_Rope_GetRestPoints :: proc(start, end: ^JPH_RVec3, length: f32, points: ^JPH_RVec3, capacity: u32) -> u32 ---
	JPH_PhysicsSystem_Destroy :: proc(system: JPH_PhysicsSystemRef) ---
	JPH_PhysicsSystem_SetPhysicsSettings :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_PhysicsSettings) ---
	JPH_PhysicsSystem_GetPhysicsSettings :: proc(system: JPH_PhysicsSystemRef, outSettings: ^JPH_PhysicsSettings) ---
	JPH_PhysicsSystem_GetBodyInterface :: proc(system: JPH_PhysicsSystemRef) -> JPH_BodyInterfaceRef ---
	JPH_PhysicsSystem_SetGravity :: proc(system: JPH_PhysicsSystemRef, gravity: ^JPH_Vec3) ---
	JPH_PhysicsSystem_GetGravity :: proc(system: JPH_PhysicsSystemRef, outGravity: ^JPH_Vec3) ---
	JPH_PhysicsSystem_Update :: proc(system: JPH_PhysicsSystemRef, deltaTime: f32, collisionSteps: i32, jobSystem: JPH_JobSystemRef) ---
	JPH_PhysicsSystem_UpdateSingleThreaded :: proc(system: JPH_PhysicsSystemRef, deltaTime: f32, collisionSteps: i32) ---
	JPH_PhysicsSystem_OptimizeBroadPhase :: proc(system: JPH_PhysicsSystemRef) ---
	JPH_MeshSoftBody_Create :: proc(system: JPH_PhysicsSystemRef, vertices: [^]JPH_Vec3, vertex_count: u32, indices: [^]u32, index_count: u32, position: ^JPH_RVec3, rotation: ^JPH_Quat, layer: JPH_ObjectLayer, settings: ^JPH_MeshSoftBodySettings) -> JPH_BodyID ---
	JPH_MeshSoftBody_Configure :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID, settings: ^JPH_MeshSoftBodySettings) -> i32 ---
	JPH_MeshSoftBody_Freeze :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID) ---
	JPH_MeshSoftBody_Destroy :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID) ---
	JPH_MeshSoftBody_Read :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID, vertices: [^]JPH_Vec3, vertex_count: u32, position: ^JPH_RVec3, rotation: ^JPH_Quat) -> i32 ---
	JPH_MeshSoftBody_ApplyImpulse :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID, impulse: ^JPH_Vec3) ---
	JPH_MeshSoftBody_RetainShape :: proc(system: JPH_PhysicsSystemRef, body_id: JPH_BodyID, strength, delta_time: f32) ---
	JPH_MeshSoftBody_Collide :: proc(system: JPH_PhysicsSystemRef, bodies: [^]JPH_SoftBodyCollider, count: u32, rigid_bodies: [^]JPH_BodyID, rigid_count: u32, delta_time: f32, deformable_capsule_layer: JPH_ObjectLayer, on_contact: proc "c" (_: u32, _: JPH_BodyID, _: rawptr), user_data: rawptr) ---
	JPH_PhysicsSystem_SetContactListener :: proc(system: JPH_PhysicsSystemRef, listener: JPH_ContactListenerRef) ---
	JPH_PhysicsSystem_GetMaxBodies :: proc(system: JPH_PhysicsSystemRef) -> u32 ---
	JPH_PhysicsSystem_GetNumBodies :: proc(system: JPH_PhysicsSystemRef) -> u32 ---
	JPH_PhysicsSystem_GetNumActiveBodies :: proc(system: JPH_PhysicsSystemRef) -> u32 ---
	JPH_PhysicsSystem_SetBodyIsSensor :: proc(system: JPH_PhysicsSystemRef, bodyID: JPH_BodyID, isSensor: i32) ---
	JPH_PhysicsSystem_SetBodyMaterialProperties :: proc(system: JPH_PhysicsSystemRef, bodyID: JPH_BodyID, density, friction, restitution, frictionWeight, restitutionWeight: f32) ---
	JPH_PhysicsSystem_IsBodySensor :: proc(system: JPH_PhysicsSystemRef, bodyID: JPH_BodyID) -> i32 ---


	JPH_PhysicsSystem_AddConstraint :: proc(system: JPH_PhysicsSystemRef, constraint: JPH_ConstraintRef) ---
	JPH_PhysicsSystem_RemoveConstraint :: proc(system: JPH_PhysicsSystemRef, constraint: JPH_ConstraintRef) ---
	JPH_PhysicsSystem_AddConstraints :: proc(system: JPH_PhysicsSystemRef, constraints: [^]JPH_ConstraintRef, count: u32) ---
	JPH_PhysicsSystem_RemoveConstraints :: proc(system: JPH_PhysicsSystemRef, constraints: [^]JPH_ConstraintRef, count: u32) ---
	JPH_Constraint_AddRef :: proc(constraint: JPH_ConstraintRef) ---
	JPH_Constraint_Destroy :: proc(constraint: JPH_ConstraintRef) ---


	JPH_Constraint_ApplyBaseSettings :: proc(constraint: JPH_ConstraintRef, settings: ^JPH_ConstraintSettings) ---
	JPH_Constraint_SetEnabled :: proc(constraint: JPH_ConstraintRef, enabled: i32) ---
	JPH_Constraint_GetEnabled :: proc(constraint: JPH_ConstraintRef) -> i32 ---
	JPH_Constraint_SetUserData :: proc(constraint: JPH_ConstraintRef, userData: u64) ---
	JPH_Constraint_GetUserData :: proc(constraint: JPH_ConstraintRef) -> u64 ---

	JPH_Constraint_GetType :: proc(constraint: JPH_ConstraintRef) -> i32 ---
	JPH_Constraint_GetSubType :: proc(constraint: JPH_ConstraintRef) -> i32 ---

	JPH_Constraint_GetBodyIDs :: proc(constraint: JPH_ConstraintRef, outBody1: ^JPH_BodyID, outBody2: ^JPH_BodyID) -> i32 ---


	JPH_FixedConstraintSettings_Init :: proc(settings: ^JPH_FixedConstraintSettings) ---
	JPH_FixedConstraint_Create :: proc(settings: ^JPH_FixedConstraintSettings, body1: JPH_BodyRef, body2: JPH_BodyRef) -> JPH_ConstraintRef ---
	JPH_FixedConstraint_CreateFromIDs :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_FixedConstraintSettings, bodyID1: JPH_BodyID, bodyID2: JPH_BodyID) -> JPH_ConstraintRef ---


	JPH_DistanceConstraintSettings_Init :: proc(settings: ^JPH_DistanceConstraintSettings) ---
	JPH_DistanceConstraint_Create :: proc(settings: ^JPH_DistanceConstraintSettings, body1: JPH_BodyRef, body2: JPH_BodyRef) -> JPH_ConstraintRef ---
	JPH_DistanceConstraint_CreateFromIDs :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_DistanceConstraintSettings, bodyID1: JPH_BodyID, bodyID2: JPH_BodyID) -> JPH_ConstraintRef ---
	JPH_DistanceConstraint_SetDistance :: proc(constraint: JPH_ConstraintRef, minDistance: f32, maxDistance: f32) ---
	JPH_DistanceConstraint_SetLimitsSpringSettings :: proc(constraint: JPH_ConstraintRef, settings: ^JPH_SpringSettings) ---
	JPH_DistanceConstraint_GetMinDistance :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_DistanceConstraint_GetMaxDistance :: proc(constraint: JPH_ConstraintRef) -> f32 ---


	JPH_HingeConstraintSettings_Init :: proc(settings: ^JPH_HingeConstraintSettings) ---
	JPH_HingeConstraint_Create :: proc(settings: ^JPH_HingeConstraintSettings, body1: JPH_BodyRef, body2: JPH_BodyRef) -> JPH_ConstraintRef ---
	JPH_HingeConstraint_CreateFromIDs :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_HingeConstraintSettings, bodyID1: JPH_BodyID, bodyID2: JPH_BodyID) -> JPH_ConstraintRef ---
	JPH_HingeConstraint_SetMotorState :: proc(constraint: JPH_ConstraintRef, state: JPH_MotorState) ---
	JPH_HingeConstraint_GetMotorState :: proc(constraint: JPH_ConstraintRef) -> JPH_MotorState ---
	JPH_HingeConstraint_SetTargetAngularVelocity :: proc(constraint: JPH_ConstraintRef, velocity: f32) ---
	JPH_HingeConstraint_GetTargetAngularVelocity :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_HingeConstraint_SetTargetAngle :: proc(constraint: JPH_ConstraintRef, angle: f32) ---
	JPH_HingeConstraint_GetTargetAngle :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_HingeConstraint_GetCurrentAngle :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_HingeConstraint_SetLimits :: proc(constraint: JPH_ConstraintRef, minAngle: f32, maxAngle: f32) ---
	JPH_HingeConstraint_GetLimitsMin :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_HingeConstraint_GetLimitsMax :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_HingeConstraint_SetMotorSettings :: proc(constraint: JPH_ConstraintRef, settings: ^JPH_MotorSettings) ---
	JPH_HingeConstraint_SetMaxFrictionTorque :: proc(constraint: JPH_ConstraintRef, torque: f32) ---
	JPH_HingeConstraint_GetMaxFrictionTorque :: proc(constraint: JPH_ConstraintRef) -> f32 ---


	JPH_SliderConstraintSettings_Init :: proc(settings: ^JPH_SliderConstraintSettings) ---
	JPH_SliderConstraint_Create :: proc(settings: ^JPH_SliderConstraintSettings, body1: JPH_BodyRef, body2: JPH_BodyRef) -> JPH_ConstraintRef ---
	JPH_SliderConstraint_CreateFromIDs :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_SliderConstraintSettings, bodyID1: JPH_BodyID, bodyID2: JPH_BodyID) -> JPH_ConstraintRef ---
	JPH_SliderConstraint_SetLimits :: proc(constraint: JPH_ConstraintRef, minDistance: f32, maxDistance: f32) ---
	JPH_SliderConstraint_GetLimitsMin :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_SliderConstraint_GetLimitsMax :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_SliderConstraint_SetMotorSettings :: proc(constraint: JPH_ConstraintRef, settings: ^JPH_MotorSettings) ---
	JPH_SliderConstraint_SetMotorState :: proc(constraint: JPH_ConstraintRef, state: JPH_MotorState) ---
	JPH_SliderConstraint_GetMotorState :: proc(constraint: JPH_ConstraintRef) -> JPH_MotorState ---
	JPH_SliderConstraint_SetTargetVelocity :: proc(constraint: JPH_ConstraintRef, velocity: f32) ---
	JPH_SliderConstraint_GetTargetVelocity :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_SliderConstraint_SetTargetPosition :: proc(constraint: JPH_ConstraintRef, position: f32) ---
	JPH_SliderConstraint_GetTargetPosition :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_SliderConstraint_GetCurrentPosition :: proc(constraint: JPH_ConstraintRef) -> f32 ---
	JPH_SliderConstraint_SetMaxFrictionForce :: proc(constraint: JPH_ConstraintRef, force: f32) ---
	JPH_SliderConstraint_GetMaxFrictionForce :: proc(constraint: JPH_ConstraintRef) -> f32 ---


	JPH_SixDOFConstraintSettings_Init :: proc(settings: ^JPH_SixDOFConstraintSettings) ---
	JPH_SixDOFConstraintSettings_MakeFixedAxis :: proc(settings: ^JPH_SixDOFConstraintSettings, axis: JPH_SixDOFAxis) ---
	JPH_SixDOFConstraintSettings_MakeFreeAxis :: proc(settings: ^JPH_SixDOFConstraintSettings, axis: JPH_SixDOFAxis) ---
	JPH_SixDOFConstraintSettings_SetLimitedAxis :: proc(settings: ^JPH_SixDOFConstraintSettings, axis: JPH_SixDOFAxis, minValue: f32, maxValue: f32) ---
	JPH_SixDOFConstraintSettings_SetLimitsSpringSettings :: proc(settings: ^JPH_SixDOFConstraintSettings, axis: JPH_SixDOFAxis, spring: ^JPH_SpringSettings) ---
	JPH_SixDOFConstraint_Create :: proc(settings: ^JPH_SixDOFConstraintSettings, body1: JPH_BodyRef, body2: JPH_BodyRef) -> JPH_ConstraintRef ---
	JPH_SixDOFConstraint_CreateFromIDs :: proc(system: JPH_PhysicsSystemRef, settings: ^JPH_SixDOFConstraintSettings, bodyID1: JPH_BodyID, bodyID2: JPH_BodyID) -> JPH_ConstraintRef ---
	JPH_SixDOFConstraint_SetTranslationLimits :: proc(constraint: JPH_ConstraintRef, minLimit: ^JPH_Vec3, maxLimit: ^JPH_Vec3) ---
	JPH_SixDOFConstraint_SetRotationLimits :: proc(constraint: JPH_ConstraintRef, minLimit: ^JPH_Vec3, maxLimit: ^JPH_Vec3) ---
	JPH_SixDOFConstraint_SetMaxFriction :: proc(constraint: JPH_ConstraintRef, axis: JPH_SixDOFAxis, friction: f32) ---
	JPH_SixDOFConstraint_SetMotorState :: proc(constraint: JPH_ConstraintRef, axis: JPH_SixDOFAxis, state: JPH_MotorState) ---
	JPH_SixDOFConstraint_SetMotorSettings :: proc(constraint: JPH_ConstraintRef, axis: JPH_SixDOFAxis, settings: ^JPH_MotorSettings) ---
	JPH_SixDOFConstraint_SetTargetVelocityCS :: proc(constraint: JPH_ConstraintRef, velocity: ^JPH_Vec3) ---
	JPH_SixDOFConstraint_SetTargetAngularVelocityCS :: proc(constraint: JPH_ConstraintRef, velocity: ^JPH_Vec3) ---
	JPH_SixDOFConstraint_SetTargetPositionCS :: proc(constraint: JPH_ConstraintRef, position: ^JPH_Vec3) ---
	JPH_SixDOFConstraint_SetTargetOrientationCS :: proc(constraint: JPH_ConstraintRef, orientation: ^JPH_Quat) ---


	JPH_PhysicsSystem_CastRay :: proc(system: JPH_PhysicsSystemRef, origin: ^JPH_RVec3, direction: ^JPH_Vec3, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, outResult: ^JPH_RayCastResult) -> i32 ---

	JPH_PhysicsSystem_CastRayAll :: proc(system: JPH_PhysicsSystemRef, origin: ^JPH_RVec3, direction: ^JPH_Vec3, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, outResults: [^]JPH_RayCastResult, maxResults: u32) -> u32 ---
	JPH_PhysicsSystem_CastShape :: proc(system: JPH_PhysicsSystemRef, origin: ^JPH_RVec3, displacement: ^JPH_Vec3, shape: JPH_ShapeRef, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, maxDistance: f32, outResult: ^JPH_RayCastResult) -> i32 ---
	JPH_PhysicsSystem_CastShapeDetailed :: proc(system: JPH_PhysicsSystemRef, origin: ^JPH_RVec3, displacement: ^JPH_Vec3, shape: JPH_ShapeRef, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, maxDistance: f32, outResult: ^JPH_RayCastResult, outPenetrationDepth: ^f32) -> i32 ---
	JPH_PhysicsSystem_CastShapeRotated :: proc(system: JPH_PhysicsSystemRef, origin: ^JPH_RVec3, rotation: ^JPH_Quat, displacement: ^JPH_Vec3, shape: JPH_ShapeRef, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, maxDistance: f32, outResult: ^JPH_RayCastResult, outPenetrationDepth: ^f32) -> i32 ---

	JPH_PhysicsSystem_OverlapShape :: proc(system: JPH_PhysicsSystemRef, shape: JPH_ShapeRef, position: ^JPH_RVec3, rotation: ^JPH_Quat, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, outBodyIDs: [^]JPH_BodyID, maxResults: u32) -> u32 ---
	JPH_PhysicsSystem_OverlapShapeEx :: proc(system: JPH_PhysicsSystemRef, shape: JPH_ShapeRef, position: ^JPH_RVec3, rotation: ^JPH_Quat, maxSeparationDistance: f32, planarOnly: i32, bodyIDs: [^]JPH_BodyID, bodyIDCount: u32, filterMode: JPH_RayFilterMode, outBodyIDs: [^]JPH_BodyID, maxResults: u32) -> u32 ---


	JPH_BodyInterface_CreateBody :: proc(bodyInterface: JPH_BodyInterfaceRef, settings: JPH_BodyCreationSettingsRef) -> JPH_BodyRef ---
	JPH_BodyInterface_AddBody :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, activationMode: JPH_ActivationMode) ---
	JPH_BodyInterface_RemoveBody :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) ---
	JPH_BodyInterface_DestroyBody :: proc(bodyInterface: JPH_BodyInterfaceRef, body: JPH_BodyRef) ---
	JPH_BodyInterface_RemoveAndDestroyBody :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) ---
	JPH_BodyInterface_SetShape :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, shape: JPH_ShapeRef, updateMassProperties: i32, activationMode: JPH_ActivationMode) ---

	JPH_BodyInterface_GetShape :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> JPH_ShapeRef ---
	JPH_BodyInterface_SetMotionType :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, motionType: JPH_MotionType, activationMode: JPH_ActivationMode) ---
	JPH_BodyInterface_GetMotionType :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> JPH_MotionType ---
	JPH_BodyInterface_SetObjectLayer :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, layer: JPH_ObjectLayer) ---
	JPH_BodyInterface_GetObjectLayer :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> JPH_ObjectLayer ---
	JPH_BodyInterface_ActivateBody :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) ---
	JPH_BodyInterface_DeactivateBody :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) ---
	JPH_BodyInterface_IsActive :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> i32 ---
	JPH_BodyInterface_IsAdded :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> i32 ---
	JPH_BodyInterface_SetFriction :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, friction: f32) ---
	JPH_BodyInterface_GetFriction :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> f32 ---
	JPH_BodyInterface_SetRestitution :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, restitution: f32) ---
	JPH_BodyInterface_GetRestitution :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> f32 ---
	JPH_BodyInterface_SetGravityFactor :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, factor: f32) ---
	JPH_BodyInterface_SetMotionQuality :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, quality: JPH_MotionQuality) ---
	JPH_BodyInterface_GetGravityFactor :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> f32 ---
	JPH_BodyInterface_SetUserData :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, userData: u64) ---
	JPH_BodyInterface_GetUserData :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID) -> u64 ---
	JPH_BodyInterface_SetWeldGroup :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID, groupID: JPH_BodyID) ---
	JPH_BodyInterface_SetPosition :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, position: ^JPH_RVec3, activationMode: JPH_ActivationMode) ---
	JPH_BodyInterface_SetPositionAndRotation :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, position: ^JPH_RVec3, rotation: ^JPH_Quat, activationMode: JPH_ActivationMode) ---
	JPH_BodyInterface_SetRotation :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, rotation: ^JPH_Quat, activationMode: JPH_ActivationMode) ---
	JPH_BodyInterface_SetLinearVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, velocity: ^JPH_Vec3) ---
	JPH_BodyInterface_SetAngularVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, velocity: ^JPH_Vec3) ---
	JPH_BodyInterface_SetLinearAndAngularVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, linear: ^JPH_Vec3, angular: ^JPH_Vec3) ---
	JPH_Assembly_Create :: proc(system: JPH_PhysicsSystemRef, members: [^]JPH_AssemblyMember, count: u32) -> JPH_AssemblyRef ---
	JPH_Assembly_SetMembers :: proc(assembly: JPH_AssemblyRef, members: [^]JPH_AssemblyMember, count: u32) ---
	JPH_Assembly_Destroy :: proc(assembly: JPH_AssemblyRef) ---
	JPH_Assemblies_Begin :: proc(system: JPH_PhysicsSystemRef, assemblies: [^]JPH_AssemblyRef, count: u32, delta_time: f32) ---
	JPH_Assemblies_End :: proc(assemblies: [^]JPH_AssemblyRef, count: u32) ---
	JPH_PhysicsSystem_PlaceAssembly :: proc(system: JPH_PhysicsSystemRef, members: [^]JPH_AssemblyMember, count: u32, lead: u32) ---
	JPH_PhysicsSystem_GetAssemblyVelocity :: proc(system: JPH_PhysicsSystemRef, members: [^]JPH_AssemblyMember, count: u32, linear, angular: ^JPH_Vec3) -> i32 ---
	JPH_PhysicsSystem_SetAssemblyVelocity :: proc(system: JPH_PhysicsSystemRef, members: [^]JPH_AssemblyMember, count: u32, reference: JPH_BodyID, linear, angular: ^JPH_Vec3) -> i32 ---
	JPH_BodyInterface_SetPositionRotationAndVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, position: ^JPH_RVec3, rotation: ^JPH_Quat, linearVelocity: ^JPH_Vec3, angularVelocity: ^JPH_Vec3) ---

	JPH_BodyInterface_MoveKinematic :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, targetPosition: ^JPH_RVec3, targetRotation: ^JPH_Quat, deltaTime: f32) ---
	JPH_BodyInterface_GetPosition :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outPosition: ^JPH_RVec3) ---
	JPH_BodyInterface_GetCenterOfMassPosition :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outPosition: ^JPH_RVec3) ---
	JPH_BodyInterface_GetPositionAndRotation :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outPosition: ^JPH_RVec3, outRotation: ^JPH_Quat) ---
	JPH_BodyInterface_GetRotation :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outRotation: ^JPH_Quat) ---
	JPH_BodyInterface_GetLinearVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outVelocity: ^JPH_Vec3) ---
	JPH_BodyInterface_GetAngularVelocity :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, outVelocity: ^JPH_Vec3) ---
	JPH_BodyInterface_AddImpulse :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, impulse: ^JPH_Vec3) ---
	JPH_BodyInterface_AddImpulse2 :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, impulse: ^JPH_Vec3, position: ^JPH_RVec3) ---
	JPH_BodyInterface_AddAngularImpulse :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, angularImpulse: ^JPH_Vec3) ---
	JPH_BodyInterface_AddForce :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, force: ^JPH_Vec3) ---
	JPH_BodyInterface_AddForce2 :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, force: ^JPH_Vec3, position: ^JPH_RVec3) ---
	JPH_BodyInterface_AddTorque :: proc(bodyInterface: JPH_BodyInterfaceRef, bodyID: JPH_BodyID, torque: ^JPH_Vec3) ---


	JPH_Body_GetID :: proc(body: JPH_BodyRef) -> JPH_BodyID ---
	JPH_Body_GetMotionProperties :: proc(body: JPH_BodyRef) -> JPH_MotionPropertiesRef ---
	JPH_Body_SetFriction :: proc(body: JPH_BodyRef, friction: f32) ---
	JPH_MotionProperties_ScaleToMass :: proc(motionProperties: JPH_MotionPropertiesRef, mass: f32) ---
	JPH_MotionProperties_SetLinearDamping :: proc(motionProperties: JPH_MotionPropertiesRef, damping: f32) ---
	JPH_MotionProperties_SetAngularDamping :: proc(motionProperties: JPH_MotionPropertiesRef, damping: f32) ---
	JPH_MotionProperties_SetGravityFactor :: proc(motionProperties: JPH_MotionPropertiesRef, factor: f32) ---
	JPH_MotionProperties_SetMaxLinearVelocity :: proc(motionProperties: JPH_MotionPropertiesRef, maxVelocity: f32) ---
	JPH_MotionProperties_SetMaxAngularVelocity :: proc(motionProperties: JPH_MotionPropertiesRef, maxVelocity: f32) ---
	JPH_MotionProperties_GetInverseMass :: proc(motionProperties: JPH_MotionPropertiesRef) -> f32 ---


	JPH_ContactListener_SetExcludedPairs :: proc(listener: JPH_ContactListenerRef, bodyInterface: JPH_BodyInterfaceRef, pairs: ^JPH_BodyID, count: u32) ---
	JPH_ContactListener_Create :: proc() -> JPH_ContactListenerRef ---
	JPH_ContactListener_Destroy :: proc(listener: JPH_ContactListenerRef) ---
	JPH_ContactListener_PollEvents :: proc(listener: JPH_ContactListenerRef, procs: ^JPH_ContactListener_Procs, maxEvents: u32) -> u32 ---
}
