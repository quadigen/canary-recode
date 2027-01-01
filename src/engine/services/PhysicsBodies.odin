package services

import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import jolt "../physics"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"
import "core:strings"

physics_finite_f32 :: proc(value: f32) -> bool {
	return value == value && value > -1.0e20 && value < 1.0e20
}

physics_finite_f64 :: proc(value: f64) -> bool {
	return value == value && value > -1.0e20 && value < 1.0e20
}

physics_valid_cframe :: proc(cf: datatypes.CFrame) -> bool {
	return(
		physics_finite_f64(cf.x) &&
		physics_finite_f64(cf.y) &&
		physics_finite_f64(cf.z) &&
		physics_finite_f64(cf.r00) &&
		physics_finite_f64(cf.r01) &&
		physics_finite_f64(cf.r02) &&
		physics_finite_f64(cf.r10) &&
		physics_finite_f64(cf.r11) &&
		physics_finite_f64(cf.r12) &&
		physics_finite_f64(cf.r20) &&
		physics_finite_f64(cf.r21) &&
		physics_finite_f64(cf.r22) \
	)
}

physics_quaternion_from_cframe :: proc(cf: datatypes.CFrame) -> kineffi.JPH_Quat {
	trace := cf.r00 + cf.r11 + cf.r22
	result: kineffi.JPH_Quat
	if trace > 0 {
		s := math.sqrt(trace + 1.0) * 2.0
		result = kineffi.JPH_Quat {
			f32((cf.r21 - cf.r12) / s),
			f32((cf.r02 - cf.r20) / s),
			f32((cf.r10 - cf.r01) / s),
			f32(0.25 * s),
		}
	} else if cf.r00 > cf.r11 && cf.r00 > cf.r22 {
		s := math.sqrt(1.0 + cf.r00 - cf.r11 - cf.r22) * 2.0
		result = kineffi.JPH_Quat {
			f32(0.25 * s),
			f32((cf.r01 + cf.r10) / s),
			f32((cf.r02 + cf.r20) / s),
			f32((cf.r21 - cf.r12) / s),
		}
	} else if cf.r11 > cf.r22 {
		s := math.sqrt(1.0 + cf.r11 - cf.r00 - cf.r22) * 2.0
		result = kineffi.JPH_Quat {
			f32((cf.r01 + cf.r10) / s),
			f32(0.25 * s),
			f32((cf.r12 + cf.r21) / s),
			f32((cf.r02 - cf.r20) / s),
		}
	} else {
		s := math.sqrt(1.0 + cf.r22 - cf.r00 - cf.r11) * 2.0
		result = kineffi.JPH_Quat {
			f32((cf.r02 + cf.r20) / s),
			f32((cf.r12 + cf.r21) / s),
			f32(0.25 * s),
			f32((cf.r10 - cf.r01) / s),
		}
	}
	return result
}

physics_shape_for_part :: proc(
	service: ^Physics,
	part: ^classes.Part,
	mesh_part: ^classes.MeshPart = nil,
) -> kineffi.JPH_ShapeRef {
	half := datatypes.Vector3 {
		max(part.size.x * 0.5, 0.001),
		max(part.size.y * 0.5, 0.001),
		max(part.size.z * 0.5, 0.001),
	}
	scale := datatypes.Vector3{half.x, half.y, half.z}


	mesh := mesh_part
	if mesh == nil {
		mesh = physics_mesh_part_of(part)
	}
	if mesh != nil {


		if physics_is_mesh_operation(mesh) {
			return physics_meshpart_shape(service, mesh, scale)
		}
		if shape := physics_meshpart_shape(service, mesh, scale); shape != nil {
			return shape
		}
	}

	return physics_cached_primitive_shape(service, part.shape, part.size)
}

physics_cached_primitive_shape :: proc(
	service: ^Physics,
	shape_kind: enums.PartType,
	size: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	if service == nil ||
	   !physics_finite_f64(size.x) ||
	   !physics_finite_f64(size.y) ||
	   !physics_finite_f64(size.z) {
		return physics_create_primitive_shape(shape_kind, size)
	}
	key := Physics_Primitive_Shape_Key {
		shape_kind,
		{max(size.x, 0.002), max(size.y, 0.002), max(size.z, 0.002)},
	}
	h := u64(shape_kind)
	dimensions := [3]f64{key.size.x, key.size.y, key.size.z}
	for dimension in dimensions {
		bits := transmute(u64)dimension
		h ~= bits + 0x9e3779b97f4a7c15 + (h << 6) + (h >> 2)
	}
	h ~= h >> 33
	h *= 0xff51afd7ed558ccd
	h ~= h >> 33
	if service.primitive_shape_cache == nil {
		service.primitive_shape_cache = make(
			[]Physics_Primitive_Shape_Entry,
			PHYSICS_PRIMITIVE_CACHE_CAPACITY,
		)
	}
	entry := &service.primitive_shape_cache[int(h & (PHYSICS_PRIMITIVE_CACHE_CAPACITY - 1))]
	if entry.shape != nil && entry.key == key {
		kineffi.JPH_Shape_AddRef(entry.shape)
		return entry.shape
	}
	shape := physics_create_primitive_shape(shape_kind, key.size)
	if shape == nil {return nil}
	if entry.shape != nil {kineffi.JPH_Shape_Destroy(entry.shape)}
	entry^ = Physics_Primitive_Shape_Entry{key, shape}
	kineffi.JPH_Shape_AddRef(shape)
	return shape
}

physics_create_primitive_shape :: proc(
	shape_kind: enums.PartType,
	size: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	half := datatypes.Vector3 {
		max(size.x * 0.5, 0.001),
		max(size.y * 0.5, 0.001),
		max(size.z * 0.5, 0.001),
	}
	scale := half
	#partial switch shape_kind {
	case .Ball:
		return kineffi.JPH_SphereShape_Create(f32(max(min(half.x, min(half.y, half.z)), 0.001)))
	case .Cylinder:
		return physics_cylinder_shape(half)
	case .Capsule:
		return physics_capsule_shape(size)
	case .Wedge:
		return physics_convex_hull_shape(physics_wedge_verts[:], scale)
	case .CornerWedge:
		return physics_convex_hull_shape(physics_corner_wedge_verts[:], scale)
	case .Cone:
		return physics_cone_shape(scale)
	case .Pyramid:
		return physics_convex_hull_shape(physics_pyramid_verts[:], scale)
	case .TriangleWedge:
		return physics_convex_hull_shape(physics_triangle_wedge_verts[:], scale)
	case .Truss, .Torus:
		value := kineffi.JPH_Vec3{f32(half.x), f32(half.y), f32(half.z)}
		return kineffi.JPH_BoxShape_Create(&value, 0)
	case:
		value := kineffi.JPH_Vec3{f32(half.x), f32(half.y), f32(half.z)}
		return kineffi.JPH_BoxShape_Create(&value, 0)
	}
}

physics_wedge_verts := [6]datatypes.Vector3 {
	{1, -1, -1},
	{1, -1, 1},
	{-1, 1, -1},
	{-1, -1, -1},
	{-1, 1, 1},
	{-1, -1, 1},
}

physics_corner_wedge_verts := [7]datatypes.Vector3 {
	{-1, -1, 1},
	{-1, -1, -1},
	{1, -1, 1},
	{1, -1, -1},
	{-1, 1, 1},
	{-1, 1, -1},
	{1, 1, 1},
}

physics_pyramid_verts := [5]datatypes.Vector3 {
	{-1, -1, 1},
	{-1, -1, -1},
	{1, -1, 1},
	{1, -1, -1},
	{0, 1, 0},
}

physics_triangle_wedge_verts := [5]datatypes.Vector3 {
	{-1, -1, 1},
	{-1, -1, -1},
	{1, -1, 1},
	{1, -1, -1},
	{-1, 1, 1},
}

physics_convex_hull_shape :: proc(
	unit_verts: []datatypes.Vector3,
	scale: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	if len(unit_verts) < 4 {
		return nil
	}
	points := make([]kineffi.JPH_Vec3, len(unit_verts))
	defer delete(points)
	for vert, i in unit_verts {
		points[i] = kineffi.JPH_Vec3 {
			f32(vert.x * scale.x),
			f32(vert.y * scale.y),
			f32(vert.z * scale.z),
		}
	}
	return kineffi.JPH_ConvexHullShape_Create(raw_data(points), u32(len(points)), 0)
}

physics_cone_shape :: proc(scale: datatypes.Vector3) -> kineffi.JPH_ShapeRef {
	SEGMENTS :: 16
	points := make([dynamic]kineffi.JPH_Vec3, 0, SEGMENTS + 1)
	defer delete(points)
	for i in 0 ..< SEGMENTS {
		angle := f32(i) * 2.0 * math.PI / SEGMENTS
		append(
			&points,
			kineffi.JPH_Vec3 {
				f32(f64(math.cos(angle)) * scale.x),
				f32(-scale.y),
				f32(f64(math.sin(angle)) * scale.z),
			},
		)
	}
	append(&points, kineffi.JPH_Vec3{0, f32(scale.y), 0})
	return kineffi.JPH_ConvexHullShape_Create(raw_data(points), u32(len(points)), 0)
}

physics_cylinder_shape :: proc(half: datatypes.Vector3) -> kineffi.JPH_ShapeRef {
	inner := kineffi.JPH_CylinderShape_Create(f32(half.x), f32(max(min(half.y, half.z), 0.001)), 0)
	if inner == nil {return nil}
	defer kineffi.JPH_Shape_Destroy(inner)
	position := kineffi.JPH_Vec3{}
	rotation := kineffi.JPH_Quat{0, 0, -math.SQRT_TWO * 0.5, math.SQRT_TWO * 0.5}
	return kineffi.JPH_RotatedTranslatedShape_Create(inner, &position, &rotation)
}

physics_capsule_shape :: proc(size: datatypes.Vector3) -> kineffi.JPH_ShapeRef {
	if !physics_finite_f32(f32(size.x)) ||
	   !physics_finite_f32(f32(size.y)) ||
	   !physics_finite_f32(f32(size.z)) {return nil}
	half_x := max(size.x * 0.5, 0.001)
	half_y := max(size.y * 0.5, 0.001)
	half_z := max(size.z * 0.5, 0.001)
	radius := min(half_x, min(half_y, half_z))
	half_height := max(half_y - radius, 0)
	if half_height <= 0 {return kineffi.JPH_SphereShape_Create(f32(radius))}
	return kineffi.JPH_CapsuleShape_Create(f32(half_height), f32(radius), 0)
}

physics_is_mesh_operation :: proc(mesh: ^classes.MeshPart) -> bool {
	return(
		classes.Is_A_Class(&mesh.object, &classes.PartOperation_Class) &&
		(classes.MeshPart_Source_Path(mesh) != "" || mesh.editable_mesh_id != 0) \
	)
}

physics_meshpart_shape :: proc(
	service: ^Physics,
	mesh_part: ^classes.MeshPart,
	scale: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	if classes.Is_A(&mesh_part.object, "MeshPart") &&
	   (classes.MeshPart_Source_Path(mesh_part) != "" || mesh_part.editable_mesh_id != 0) {
		fidelity := mesh_part.collision_fidelity
		if physics_is_mesh_operation(mesh_part) && fidelity != .Box && fidelity != .Hull {
			effective := enums.CollisionFidelity.Default
			if fidelity != .Default {effective = .PreciseConvexDecomposition}
			if mesh_part.anchored {effective = .TriangleMesh}
			return physics_cached_mesh_shape(service, mesh_part, scale, effective)
		}
		#partial switch fidelity {
		case .Box:
			return physics_cached_primitive_shape(service, .Block, mesh_part.size)
		case .Hull, .Default:
			return physics_cached_mesh_shape(service, mesh_part, scale, .Hull)
		case .PreciseConvexDecomposition:
			return physics_cached_mesh_shape(
				service,
				mesh_part,
				scale,
				.PreciseConvexDecomposition,
			)
		case .TriangleMesh:
			if mesh_part.anchored {
				return physics_cached_mesh_shape(service, mesh_part, scale, .TriangleMesh)
			}
			return physics_cached_mesh_shape(service, mesh_part, scale, .Hull)
		}
	}
	return nil
}

physics_static_triangle_mesh_shape :: proc(
	vertices: []kineffi.JPH_Vec3,
	indices: []u32,
) -> kineffi.JPH_ShapeRef {
	for &vertex in vertices {
		vertex.x *= PHYSICS_MESH_BASE_SCALE
		vertex.y *= PHYSICS_MESH_BASE_SCALE
		vertex.z *= PHYSICS_MESH_BASE_SCALE
	}
	triangles := make([]kineffi.JPH_Triangle, len(indices) / 3)
	defer delete(triangles)
	for &triangle, i in triangles {
		offset := i * 3
		triangle.v1 = vertices[indices[offset]]
		triangle.v2 = vertices[indices[offset + 1]]
		triangle.v3 = vertices[indices[offset + 2]]
	}
	return kineffi.JPH_MeshShape_Create(raw_data(triangles), u32(len(triangles)))
}

physics_load_mesh_data :: proc(
	mesh_part: ^classes.MeshPart,
) -> (
	[]kineffi.JPH_Vec3,
	[dynamic]u32,
	bool,
) {
	return physics_load_mesh_asset(
		classes.MeshPart_Source_Path(mesh_part),
		mesh_part.mesh_index,
		"Physics collision mesh",
	)
}

mesh_data_load :: proc(uri: string, mesh_index: u32, subject: string) -> ^kineffi.KineFilamentMeshData {
	if !assetstore.Loads_From_Folder(uri) {
		if bytes, found := assetstore.Resolve_Bytes(uri); found && len(bytes) > 0 {
			hint := assetstore.Format_Hint(uri)
			defer delete(hint)
			c_hint := strings.clone_to_cstring(hint)
			defer delete(c_hint)
			data := kineffi.Kine_Filament_LoadMeshDataFromMemoryIndexed(
				raw_data(bytes),
				uintptr(len(bytes)),
				c_hint,
				mesh_index,
			)
			if data != nil {return data}
		}
	}
	resolved := assetstore.Resolve_C_Path(uri)
	if resolved == nil {
		assetstore.Report_Missing_Asset(uri, subject)
		return nil
	}
	defer delete(resolved)
	return kineffi.Kine_Filament_LoadMeshDataFromPathIndexed(resolved, mesh_index)
}

physics_load_mesh_asset :: proc(
	uri: string,
	mesh_index: u32,
	subject: string,
) -> (
	[]kineffi.JPH_Vec3,
	[dynamic]u32,
	bool,
) {
	data := mesh_data_load(uri, mesh_index, subject)
	if data == nil {
		return nil, nil, false
	}
	defer kineffi.Kine_Filament_DestroyMeshData(data)
	vertex_count := kineffi.Kine_Filament_GetMeshDataVertexCount(data)
	index_count := kineffi.Kine_Filament_GetMeshDataIndexCount(data)
	if vertex_count <= 0 || index_count < 3 || index_count % 3 != 0 {
		return nil, nil, false
	}
	positions := make([]f32, vertex_count * 3)
	defer delete(positions)
	indices := make([]u32, index_count)
	defer delete(indices)
	if kineffi.Kine_Filament_CopyMeshDataPositions(
		   data,
		   raw_data(positions),
		   i32(len(positions)),
	   ) ==
		   0 ||
	   kineffi.Kine_Filament_CopyMeshDataIndices(data, raw_data(indices), i32(len(indices))) == 0 {
		return nil, nil, false
	}
	verts := make([]kineffi.JPH_Vec3, vertex_count)
	for i in 0 ..< vertex_count {
		verts[i] = kineffi.JPH_Vec3{positions[i * 3], positions[i * 3 + 1], positions[i * 3 + 2]}
	}
	idx := make([dynamic]u32, index_count)
	copy(idx[:], indices)
	return verts, idx, true
}

// Points of the mesh's convex hull before the part's size is applied. The hull
// keeps the same points at every size, so a resize only has to scale these.
physics_mesh_hull_points :: proc(mesh_part: ^classes.MeshPart) -> ([]kineffi.JPH_Vec3, bool) {
	verts: []kineffi.JPH_Vec3
	ok := false
	if mesh_part.editable_mesh_id != 0 {
		verts, ok = physics_editable_mesh_vertices(mesh_part)
	} else {
		indices: [dynamic]u32
		verts, indices, ok = physics_load_mesh_data(mesh_part)
		delete(indices)
	}
	if !ok || len(verts) <= PHYSICS_HULL_POINT_LIMIT {return verts, ok}

	// Built large, because Jolt's hull tolerance is an absolute distance.
	enlarged := make([]kineffi.JPH_Vec3, len(verts))
	defer delete(enlarged)
	for vertex, i in verts {
		enlarged[i] = {
			vertex.x * PHYSICS_MESH_BASE_SCALE,
			vertex.y * PHYSICS_MESH_BASE_SCALE,
			vertex.z * PHYSICS_MESH_BASE_SCALE,
		}
	}
	hull := kineffi.JPH_ConvexHullShape_Create(raw_data(enlarged), u32(len(enlarged)), 0)
	if hull == nil {return verts, true}
	defer kineffi.JPH_Shape_Destroy(hull)

	corners: [PHYSICS_HULL_POINT_LIMIT * 2 * 3]kineffi.JPH_Vec3
	origin: kineffi.JPH_RVec3
	rotation := kineffi.JPH_Quat{0, 0, 0, 1}
	truncated: i32
	triangles := kineffi.JPH_Shape_CollectTriangles(
		hull,
		&origin,
		&rotation,
		&corners[0],
		i32(len(corners) / 3),
		&truncated,
	)
	if triangles < 4 || truncated != 0 {return verts, true}
	points := make([dynamic]kineffi.JPH_Vec3, 0, PHYSICS_HULL_POINT_LIMIT)
	next_corner: for corner in corners[:triangles * 3] {
		for point in points {if point == corner {continue next_corner}}
		append(&points, corner)
	}
	for &point in points {
		point.x /= PHYSICS_MESH_BASE_SCALE
		point.y /= PHYSICS_MESH_BASE_SCALE
		point.z /= PHYSICS_MESH_BASE_SCALE
	}
	delete(verts)
	return points[:], true
}

physics_hull_shape_from_points :: proc(
	points: []kineffi.JPH_Vec3,
	scale: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	if len(points) < 4 {return nil}
	scaled := make([]kineffi.JPH_Vec3, len(points))
	defer delete(scaled)
	for point, i in points {
		scaled[i] = {
			f32(f64(point.x) * scale.x),
			f32(f64(point.y) * scale.y),
			f32(f64(point.z) * scale.z),
		}
	}
	return kineffi.JPH_ConvexHullShape_Create(raw_data(scaled), u32(len(scaled)), 0)
}

physics_editable_mesh_vertices :: proc(
	mesh_part: ^classes.MeshPart,
) -> (
	[]kineffi.JPH_Vec3,
	bool,
) {
	mesh := classes.EditableMesh_Of_Handle(mesh_part.editable_mesh_id)
	if mesh == nil {
		return nil, false
	}
	center := classes.EditableMesh_Get_Center(mesh)
	bounds := classes.EditableMesh_Get_Size(mesh)
	scale := editable_mesh_render_scale(bounds)

	corners: [dynamic]classes.EditableMesh_Corner_Data
	_ = classes.EditableMesh_Collect_Corners(mesh, &corners)
	defer delete(corners)

	if len(corners) == 0 {
		return nil, false
	}
	verts := make([]kineffi.JPH_Vec3, len(corners))
	for corner, i in corners {
		verts[i] = kineffi.JPH_Vec3 {
			f32((corner.position.x - center.x) * scale.x),
			f32((corner.position.y - center.y) * scale.y),
			f32((corner.position.z - center.z) * scale.z),
		}
	}
	return verts, true
}

physics_editable_mesh_triangles :: proc(
	mesh_part: ^classes.MeshPart,
) -> (
	[]kineffi.JPH_Vec3,
	[dynamic]u32,
	bool,
) {
	mesh := classes.EditableMesh_Of_Handle(mesh_part.editable_mesh_id)
	if mesh == nil {
		return nil, nil, false
	}
	center := classes.EditableMesh_Get_Center(mesh)
	bounds := classes.EditableMesh_Get_Size(mesh)
	scale := editable_mesh_render_scale(bounds)

	corners: [dynamic]classes.EditableMesh_Corner_Data
	_ = classes.EditableMesh_Collect_Triangles(mesh, &corners)
	defer delete(corners)

	if len(corners) == 0 || len(corners) % 3 != 0 {
		return nil, nil, false
	}
	verts := make([]kineffi.JPH_Vec3, len(corners))
	idx := make([dynamic]u32, len(corners))
	for corner, i in corners {
		verts[i] = kineffi.JPH_Vec3 {
			f32((corner.position.x - center.x) * scale.x),
			f32((corner.position.y - center.y) * scale.y),
			f32((corner.position.z - center.z) * scale.z),
		}
		idx[i] = u32(i)
	}
	return verts, idx, true
}

physics_cached_mesh_shape :: proc(
	service: ^Physics,
	mesh_part: ^classes.MeshPart,
	scale: datatypes.Vector3,
	fidelity: enums.CollisionFidelity,
) -> kineffi.JPH_ShapeRef {
	key := Physics_Shape_Cache_Key {
		mesh_id               = classes.MeshPart_Source_Path(mesh_part),
		mesh_index            = mesh_part.mesh_index,
		editable_mesh_id      = mesh_part.editable_mesh_id,
		editable_mesh_version = physics_mesh_part_version(mesh_part),
		size                  = mesh_part.size,
		fidelity              = fidelity,
	}
	if service != nil {
		if cached, ok := service.mesh_shape_cache[key]; ok {
			kineffi.JPH_Shape_AddRef(cached)
			return cached
		}
	}

	shape: kineffi.JPH_ShapeRef
	if service == nil {
		base, loaded := physics_mesh_base_create(mesh_part, fidelity)
		if loaded {
			shape = physics_mesh_base_shape(base, scale)
			physics_mesh_base_destroy(base)
		}
	} else if base := physics_mesh_base(service, mesh_part, key); base != nil {
		shape = physics_mesh_base_shape(base^, scale)
	}
	if shape == nil && fidelity == .Default {
		return physics_cached_mesh_shape(service, mesh_part, scale, .Hull)
	}
	if shape != nil && service != nil {
		if len(service.mesh_shape_cache) >= PHYSICS_MESH_SHAPE_CACHE_LIMIT {
			physics_clear_mesh_shape_cache(service)
		}
		key.mesh_id = strings.clone(key.mesh_id)
		service.mesh_shape_cache[key] = shape
		kineffi.JPH_Shape_AddRef(shape)
	}
	return shape
}

// The slow part of a mesh's collision (reading the file and working out its
// hull or decomposition), kept once for every size the mesh is used at.
Physics_Mesh_Base :: struct {
	hull_points: []kineffi.JPH_Vec3,
	shape:       kineffi.JPH_ShapeRef,
}

PHYSICS_HULL_POINT_LIMIT :: 256
PHYSICS_MESH_BASE_SCALE :: 50
PHYSICS_MESH_SHAPE_CACHE_LIMIT :: 1024

physics_mesh_base :: proc(
	service: ^Physics,
	mesh_part: ^classes.MeshPart,
	shape_key: Physics_Shape_Cache_Key,
) -> ^Physics_Mesh_Base {
	key := shape_key
	key.size = {}
	if base, found := &service.mesh_base_cache[key]; found {return base}
	base, loaded := physics_mesh_base_create(mesh_part, key.fidelity, service, key)
	if !loaded {return nil}

	// An edited mesh gets a new version, and its old one is never used again.
	outdated: [dynamic]Physics_Shape_Cache_Key
	defer delete(outdated)
	for other in service.mesh_base_cache {
		if other.mesh_id == key.mesh_id &&
		   other.mesh_index == key.mesh_index &&
		   other.editable_mesh_id == key.editable_mesh_id &&
		   other.editable_mesh_version != key.editable_mesh_version {
			append(&outdated, other)
		}
	}
	for other in outdated {
		_, old := delete_key(&service.mesh_base_cache, other)
		physics_mesh_base_destroy(old)
		delete(other.mesh_id)
	}

	key.mesh_id = strings.clone(key.mesh_id)
	service.mesh_base_cache[key] = base
	return &service.mesh_base_cache[key]
}

physics_mesh_base_create :: proc(
	mesh_part: ^classes.MeshPart,
	fidelity: enums.CollisionFidelity,
	service: ^Physics = nil,
	key: Physics_Shape_Cache_Key = {},
) -> (
	base: Physics_Mesh_Base,
	loaded: bool,
) {
	#partial switch fidelity {
	case .TriangleMesh, .Default, .PreciseConvexDecomposition:
		vertices: []kineffi.JPH_Vec3
		indices: [dynamic]u32
		if mesh_part.editable_mesh_id != 0 {
			vertices, indices, loaded = physics_editable_mesh_triangles(mesh_part)
		} else {
			vertices, indices, loaded = physics_load_mesh_data(mesh_part)
		}
		if !loaded {return}
		if fidelity == .PreciseConvexDecomposition &&
		   physics_decomposition_deferred(service, len(indices)) {
			base.shape = physics_mesh_pcd_shape(vertices, indices[:], .Default)
			if base.shape != nil {
				physics_queue_decomposition(service, key, vertices, indices)
				return
			}
		}
		defer delete(vertices)
		defer delete(indices)
		if fidelity == .TriangleMesh {
			base.shape = physics_static_triangle_mesh_shape(vertices, indices[:])
		} else {
			base.shape = physics_mesh_pcd_shape(vertices, indices[:], fidelity)
		}
	case .Hull:
		base.hull_points, loaded = physics_mesh_hull_points(mesh_part)
	}
	return
}

physics_mesh_base_shape :: proc(
	base: Physics_Mesh_Base,
	scale: datatypes.Vector3,
) -> kineffi.JPH_ShapeRef {
	if base.shape == nil {return physics_hull_shape_from_points(base.hull_points, scale)}
	relative := kineffi.JPH_Vec3 {
		f32(scale.x / PHYSICS_MESH_BASE_SCALE),
		f32(scale.y / PHYSICS_MESH_BASE_SCALE),
		f32(scale.z / PHYSICS_MESH_BASE_SCALE),
	}
	return kineffi.JPH_ScaledShape_Create(base.shape, &relative)
}

physics_mesh_base_destroy :: proc(base: Physics_Mesh_Base) {
	delete(base.hull_points)
	if base.shape != nil {kineffi.JPH_Shape_Destroy(base.shape)}
}

// Bodies keep their own reference, so a shape in use survives this.
physics_clear_mesh_shape_cache :: proc(service: ^Physics) {
	for key, shape in service.mesh_shape_cache {
		delete(key.mesh_id)
		kineffi.JPH_Shape_Destroy(shape)
	}
	clear(&service.mesh_shape_cache)
}

physics_mesh_pcd_shape :: proc(
	vertices: []kineffi.JPH_Vec3,
	indices: []u32,
	fidelity: enums.CollisionFidelity,
) -> kineffi.JPH_ShapeRef {
	decompose := kineffi.JPH_VHACD_Compound_Create
	if fidelity == .Default {decompose = kineffi.JPH_VHACD_Compound_CreateDefault}
	return decompose(
		raw_data(vertices),
		u32(len(vertices)),
		raw_data(indices),
		u32(len(indices)),
		&kineffi.JPH_Vec3 {
			PHYSICS_MESH_BASE_SCALE,
			PHYSICS_MESH_BASE_SCALE,
			PHYSICS_MESH_BASE_SCALE,
		},
	)
}

part_in_character_model :: proc(part: ^classes.Part) -> bool {
	if part == nil {return false}
	node: ^classes.Object = &part.object
	for node != nil {


		if classes.Is_A_Class(node, &classes.CharacterModel_Class) {return true}
		node = node.parent
	}
	return false
}


when ODIN_OS != .JS {
	Physics_Ownership_Context :: struct {
		replicator: ^ReplicatorService,
		players:    ^Players,
	}
} else {
	Physics_Ownership_Context :: struct {
		players: ^Players,
	}
}

physics_ownership_context :: proc(service: ^Physics) -> Physics_Ownership_Context {

	resolved: Physics_Ownership_Context
	if service == nil || service.data_model == nil {return resolved}


	when ODIN_OS == .JS {
		return resolved
	} else {
		resolved.replicator = cast(^ReplicatorService)DataModel_Get_Service(
			service.data_model,
			"ReplicatorService",
		)
		resolved.players = cast(^Players)DataModel_Get_Service(service.data_model, "Players")
		return resolved
	}
}

physics_remote_owned :: proc(
	service: ^Physics,
	part: ^classes.Part,
	ownership: Physics_Ownership_Context,
) -> bool {
	if service == nil || service.data_model == nil || part == nil {return false}


	when ODIN_OS == .JS {
		return false
	} else {
		replicator := ownership.replicator
		if replicator == nil || replicator.mode == .Stopped {return false}
		entity := replication_entity(replicator, &part.object)
		if entity == nil {return false}


		if replicator.mode == .Client {
			players := ownership.players


			if players == nil || players.local_player == nil {return true}
			return entity.owner_id != players.local_player.user_id
		}


		return entity.owner_id != 0
	}
}


physics_create_body :: proc(
	service: ^Physics,
	part: ^classes.Part,
	ownership: Physics_Ownership_Context,
	mesh_part: ^classes.MeshPart = nil,
) -> (
	Physics_Body,
	bool,
) {
	if part == nil {return Physics_Body{}, false}
	if part.material == .Water {return Physics_Body{}, false}
	if !physics_valid_cframe(part.cframe) {return Physics_Body{}, false}
	if part_in_character_model(part) {return Physics_Body{}, false}


	when ODIN_OS != .JS {
		if replication_part_awaiting_transform(
			ownership.replicator,
			part,
		) {return Physics_Body{}, false}
	}

	shape := physics_shape_for_part(service, part, mesh_part)
	if shape == nil {
		return Physics_Body{}, false
	}
	defer kineffi.JPH_Shape_Destroy(shape)

	position := kineffi.JPH_RVec3{f64(part.cframe.x), f64(part.cframe.y), f64(part.cframe.z)}

	rotation := physics_quaternion_from_cframe(part.cframe)

	remote := physics_remote_owned(service, part, ownership)

	when ODIN_OS != .JS {
		mode :=
			ownership.replicator == nil ? Replication_Mode(.Stopped) : ownership.replicator.mode
		_ = mode
	}

	static := part.anchored || remote

	motion_type: kineffi.JPH_MotionType = static ? .Static : .Dynamic

	layer := physics_group_layer(service, part, !static)

	settings := kineffi.JPH_BodyCreationSettings_Create3(
		shape,
		&position,
		&rotation,
		motion_type,
		layer,
	)

	if settings == nil {
		return Physics_Body{}, false
	}
	defer kineffi.JPH_BodyCreationSettings_Destroy(settings)

	properties := classes.Part_Material_Properties(part)
	kineffi.JPH_BodyCreationSettings_SetMaterialProperties(
		settings,
		properties.density,
		properties.friction,
		properties.restitution,
		properties.friction_weight,
		properties.restitution_weight,
	)
	kineffi.JPH_BodyCreationSettings_SetIsSensor(settings, part.can_collide ? 0 : 1)
	gravity := physics_part_gravity(service, part)
	gravity_factor := physics_part_gravity_factor(service, gravity)
	speed_limit := physics_body_speed_limit(&part.object)
	if !static {
		kineffi.JPH_BodyCreationSettings_SetGravityFactor(settings, gravity_factor)
		kineffi.JPH_BodyCreationSettings_SetMaxLinearVelocity(settings, speed_limit)

		if speed_limit > 500 && part.can_collide {
			kineffi.JPH_BodyCreationSettings_SetMotionQuality(settings, .LinearCast)
		}
	}

	body := kineffi.JPH_BodyInterface_CreateBody(service.system.body_interface, settings)

	if body == nil {
		return Physics_Body{}, false
	}

	body_id := kineffi.JPH_Body_GetID(body)

	if body_id == kineffi.JPH_BODY_ID_INVALID {
		kineffi.JPH_BodyInterface_DestroyBody(service.system.body_interface, body)
		return Physics_Body{}, false
	}

	motion_properties: kineffi.JPH_MotionPropertiesRef
	if !static {motion_properties = kineffi.JPH_Body_GetMotionProperties(body)}
	activation: kineffi.JPH_ActivationMode = static ? .DontActivate : .Activate

	kineffi.JPH_BodyInterface_AddBody(service.system.body_interface, body_id, activation)

	service.body_to_part[body_id] = part


	when ODIN_OS != .JS {
		if !static {
			replicator := ownership.replicator
			if replicator != nil {
				entity := replication_entity(replicator, &part.object)
				if entity != nil && entity.pending_velocity_valid {
					linear_velocity := kineffi.JPH_Vec3 {
						f32(entity.pending_linear_velocity.x),
						f32(entity.pending_linear_velocity.y),
						f32(entity.pending_linear_velocity.z),
					}
					kineffi.JPH_BodyInterface_SetLinearVelocity(
						service.system.body_interface,
						body_id,
						&linear_velocity,
					)
					angular_velocity := kineffi.JPH_Vec3 {
						f32(entity.pending_angular_velocity.x),
						f32(entity.pending_angular_velocity.y),
						f32(entity.pending_angular_velocity.z),
					}
					kineffi.JPH_BodyInterface_SetAngularVelocity(
						service.system.body_interface,
						body_id,
						&angular_velocity,
					)
					entity.pending_velocity_valid = false
				}
			}
		}
	}


	mesh := mesh_part
	if mesh == nil {
		mesh = physics_mesh_part_of(part)
	}

	mesh_id := ""
	mesh_index := u32(0)
	editable_mesh_id := u32(0)

	if mesh != nil {
		mesh_id = strings.clone(classes.MeshPart_Source_Path(mesh))
		mesh_index = mesh.mesh_index
		editable_mesh_id = mesh.editable_mesh_id
	}

	return Physics_Body {
			object = &part.object,
			body_id = body_id,
			layer = layer,
			size = part.size,
			shape = part.shape,
			material = part.material,
			has_custom_physical_properties = part.has_custom_physical_properties,
			custom_physical_properties = part.custom_physical_properties,
			anchored = part.anchored,
			can_collide = part.can_collide,
			remote = remote,
			gravity = gravity,
			gravity_factor = gravity_factor,
			motion_properties = motion_properties,
			volume = kineffi.JPH_Shape_GetVolume(shape),
			max_linear_velocity = speed_limit,
			linear_cast = speed_limit > 500 && part.can_collide,
			last_cframe = part.cframe,
			mesh_id = mesh_id,
			mesh_index = mesh_index,
			editable_mesh_id = editable_mesh_id,
			editable_mesh_version = physics_mesh_part_version(mesh),
			collision_fidelity = mesh_part_collision_fidelity(mesh),
		},
		true
}


physics_update_body_material :: proc(service: ^Physics, body: ^Physics_Body, part: ^classes.Part) {
	if service == nil || body == nil || part == nil {return}
	custom_changed :=
		body.has_custom_physical_properties != part.has_custom_physical_properties ||
		body.custom_physical_properties != part.custom_physical_properties
	if body.material == part.material && !custom_changed {return}
	properties := classes.Part_Material_Properties(part)
	kineffi.JPH_PhysicsSystem_SetBodyMaterialProperties(
		service.system.handle,
		body.body_id,
		properties.density,
		properties.friction,
		properties.restitution,
		properties.friction_weight,
		properties.restitution_weight,
	)
	body.material = part.material
	body.has_custom_physical_properties = part.has_custom_physical_properties
	body.custom_physical_properties = part.custom_physical_properties
	if !body.anchored && !body.remote {
		kineffi.JPH_BodyInterface_ActivateBody(service.system.body_interface, body.body_id)
	}
}


TERRAIN_COLLISION_REBUILDS_PER_SYNC: int = 8


physics_build_chunk_shape :: proc(
	terrain: ^Terrain,
	key: Terrain_Chunk_Key,
) -> (
	shape: kineffi.JPH_ShapeRef,
	triangle_count: int,
) {
	vertex_data: [dynamic]f32
	indices: [dynamic]u16
	defer delete(vertex_data)
	defer delete(indices)
	if !Terrain_Build_Chunk_Mesh(terrain, key, &vertex_data, nil, &indices, true) {
		return
	}

	triangles := make([dynamic]kineffi.JPH_Triangle, 0, len(indices) / 3)
	defer delete(triangles)
	for i in 0 ..< len(indices) / 3 {
		a := int(indices[i * 3]) * 8
		b := int(indices[i * 3 + 1]) * 8
		c := int(indices[i * 3 + 2]) * 8
		append(
			&triangles,
			kineffi.JPH_Triangle {
				v1 = {vertex_data[a], vertex_data[a + 1], vertex_data[a + 2]},
				v2 = {vertex_data[b], vertex_data[b + 1], vertex_data[b + 2]},
				v3 = {vertex_data[c], vertex_data[c + 1], vertex_data[c + 2]},
				materialIndex = 0,
			},
		)
	}
	triangle_count = len(triangles)
	if triangle_count == 0 {return}
	shape = kineffi.JPH_MeshShape_Create(raw_data(triangles), u32(triangle_count))
	return
}

physics_reset_scratch_parts :: proc(parts: ^[dynamic]^classes.Part) {
	resize(parts, 0)
}

physics_reset_scratch_ids :: proc(ids: ^[dynamic]kineffi.JPH_BodyID) {
	resize(ids, 0)
}


physics_create_terrain_body :: proc(
	service: ^Physics,
	shape: kineffi.JPH_ShapeRef,
	origin: datatypes.Vector3,
) -> kineffi.JPH_BodyID {
	position := kineffi.JPH_RVec3{origin.x, origin.y, origin.z}
	rotation := kineffi.JPH_Quat{0, 0, 0, 1}

	settings := kineffi.JPH_BodyCreationSettings_Create3(
		shape,
		&position,
		&rotation,
		.Static,
		jolt.OBJECT_LAYER_NON_MOVING,
	)
	if settings == nil {return kineffi.JPH_BODY_ID_INVALID}
	defer kineffi.JPH_BodyCreationSettings_Destroy(settings)

	kineffi.JPH_BodyCreationSettings_SetFriction(settings, 1.0)
	kineffi.JPH_BodyCreationSettings_SetRestitution(settings, 0)

	body := kineffi.JPH_BodyInterface_CreateBody(service.system.body_interface, settings)
	if body == nil {return kineffi.JPH_BODY_ID_INVALID}

	body_id := kineffi.JPH_Body_GetID(body)
	if body_id == kineffi.JPH_BODY_ID_INVALID {
		kineffi.JPH_BodyInterface_DestroyBody(service.system.body_interface, body)
		return kineffi.JPH_BODY_ID_INVALID
	}

	kineffi.JPH_BodyInterface_AddBody(service.system.body_interface, body_id, .DontActivate)
	return body_id
}

physics_destroy_terrain_chunk_body :: proc(service: ^Physics, key: Terrain_Chunk_Key) {
	body_id, ok := service.terrain_bodies[key]
	if !ok {return}

	kineffi.JPH_BodyInterface_RemoveAndDestroyBody(service.system.body_interface, body_id)
	delete_key(&service.terrain_bodies, key)
	delete_key(&service.terrain_body_ids, body_id)
	if count, has := service.terrain_chunk_triangles[key]; has {
		service.terrain_triangles -= count
		delete_key(&service.terrain_chunk_triangles, key)
	}
}

physics_destroy_terrain_body :: proc(service: ^Physics) {
	for _, body_id in service.terrain_bodies {
		kineffi.JPH_BodyInterface_RemoveAndDestroyBody(service.system.body_interface, body_id)
	}
	clear(&service.terrain_bodies)
	clear(&service.terrain_body_ids)
	clear(&service.terrain_chunk_triangles)
	service.terrain_valid = false
	service.terrain_triangles = 0
}


physics_rebuild_chunk_body :: proc(service: ^Physics, terrain: ^Terrain, key: Terrain_Chunk_Key) {
	shape, triangle_count := physics_build_chunk_shape(terrain, key)
	physics_replace_chunk_body(service, terrain, key, shape, triangle_count)
}

physics_replace_chunk_body :: proc(
	service: ^Physics,
	terrain: ^Terrain,
	key: Terrain_Chunk_Key,
	shape: kineffi.JPH_ShapeRef,
	triangle_count: int,
) {
	physics_destroy_terrain_chunk_body(service, key)
	if shape == nil {return}
	defer kineffi.JPH_Shape_Destroy(shape)

	body_id := physics_create_terrain_body(
		service,
		shape,
		terrain_patch_origin(terrain.voxel_size, {key.x, key.z}) if key.y == TERRAIN_PATCH_LAYER else terrain_chunk_world_origin(terrain, key),
	)
	if body_id == kineffi.JPH_BODY_ID_INVALID {return}

	service.terrain_bodies[key] = body_id
	service.terrain_body_ids[body_id] = true
	service.terrain_chunk_triangles[key] = triangle_count
	service.terrain_triangles += triangle_count
}

Physics_Synchronize_Terrain :: proc(service: ^Physics) {
	if service == nil || !service.initialized {return}

	terrain_object := DataModel_Get_Service(service.data_model, "Terrain")
	if terrain_object == nil {return}
	terrain := cast(^Terrain)terrain_object
	if terrain == nil {return}
	if terrain.stream != nil {
		physics_sync_ground(service, terrain)
		return
	}


	if service.terrain_valid && service.terrain_version == terrain.geometry_version {
		return
	}


	stale: [dynamic]Terrain_Chunk_Key
	for key, _ in service.terrain_bodies {
		if _, ok := terrain.chunks[key]; !ok || key.y == TERRAIN_PATCH_LAYER {
			append(&stale, key)
		}
	}
	for key in stale {
		physics_destroy_terrain_chunk_body(service, key)
	}
	delete(stale)


	processed := 0
	budget_exhausted := false
	for key, chunk in terrain.chunks {
		if chunk == nil || !chunk.collision_dirty {continue}
		if processed >= TERRAIN_COLLISION_REBUILDS_PER_SYNC {
			budget_exhausted = true
			break
		}
		chunk.collision_dirty = false
		physics_rebuild_chunk_body(service, terrain, key)
		processed += 1
	}

	service.terrain_valid = len(service.terrain_bodies) > 0
	if !budget_exhausted {


		service.terrain_version = terrain.geometry_version
	}
}


physics_mesh_part_of :: proc(part: ^classes.Part) -> ^classes.MeshPart {
	if part == nil || !classes.Is_A_Class(&part.object, &classes.MeshPart_Class) {return nil}
	return cast(^classes.MeshPart)part
}

physics_mesh_part_version :: proc(mesh_part: ^classes.MeshPart) -> u64 {
	if mesh_part != nil && mesh_part.editable_mesh_id != 0 {
		mesh := classes.EditableMesh_Of_Handle(mesh_part.editable_mesh_id)
		if mesh != nil {
			return mesh.version
		}
		return 0
	}
	if mesh_part != nil {
		return classes.Mesh_Watch_Revision(classes.MeshPart_Source_Path(mesh_part))
	}
	return 0
}

mesh_part_collision_fidelity :: proc(mesh_part: ^classes.MeshPart) -> enums.CollisionFidelity {
	if mesh_part == nil {return enums.CollisionFidelity.Default}
	return mesh_part.collision_fidelity
}

physics_refresh_part :: proc(service: ^Physics, part: ^classes.Part) {
	if service == nil || !service.initialized || part == nil {return}
	body_index := physics_find_body_index(service, &part.object)
	if body_index < 0 {return}
	body := service.bodies[body_index]
	physics_destroy_body(service, body)
	new_body, ok := physics_create_body(service, part, physics_ownership_context(service))
	if ok {
		service.bodies[body_index] = new_body

		part.part_index = body_index
	} else {
		service.bodies[body_index].body_id = kineffi.JPH_BODY_ID_INVALID
		service.bodies[body_index].object = nil
		part.part_index = -1
	}


	Physics_Reindex_Bodies(service)


	classes.Hierarchy_Touched()
}


PHYSICS_WAKE_REGION_LIMIT :: 256

Physics_Region :: struct {
	low, high: [3]f64,
}

physics_region_of :: proc(frame: datatypes.CFrame, size: datatypes.Vector3, margin: f64) -> Physics_Region {
	half := [3]f64 {
		(abs(frame.r00) * size.x + abs(frame.r01) * size.y + abs(frame.r02) * size.z) / 2 + margin,
		(abs(frame.r10) * size.x + abs(frame.r11) * size.y + abs(frame.r12) * size.z) / 2 + margin,
		(abs(frame.r20) * size.x + abs(frame.r21) * size.y + abs(frame.r22) * size.z) / 2 + margin,
	}
	center := [3]f64{frame.x, frame.y, frame.z}
	return {low = center - half, high = center + half}
}

physics_wake_later :: proc(service: ^Physics, body: ^Physics_Body) {
	region := physics_region_of(body.last_cframe, body.size, 0.2)
	if len(service.wake_regions) >= PHYSICS_WAKE_REGION_LIMIT {
		last := &service.wake_regions[PHYSICS_WAKE_REGION_LIMIT - 1]
		for axis in 0 ..< 3 {
			last.low[axis] = min(last.low[axis], region.low[axis])
			last.high[axis] = max(last.high[axis], region.high[axis])
		}
		return
	}
	append(&service.wake_regions, region)
}

physics_wake_regions :: proc(service: ^Physics) {
	if len(service.wake_regions) == 0 {return}
	defer clear(&service.wake_regions)
	bi := service.system.body_interface
	for body in service.bodies {
		if body.motion_properties == nil ||
		   body.remote ||
		   body.body_id == kineffi.JPH_BODY_ID_INVALID ||
		   kineffi.JPH_BodyInterface_IsActive(bi, body.body_id) != 0 {continue}
		own := physics_region_of(body.last_cframe, body.size, 0)
		for region in service.wake_regions {
			if own.low.x > region.high.x ||
			   own.high.x < region.low.x ||
			   own.low.y > region.high.y ||
			   own.high.y < region.low.y ||
			   own.low.z > region.high.z ||
			   own.high.z < region.low.z {continue}
			kineffi.JPH_BodyInterface_ActivateBody(bi, body.body_id)
			break
		}
	}
}

physics_destroy_body :: proc(service: ^Physics, body: Physics_Body, clear_part_index := true) {
	if body.body_id != kineffi.JPH_BODY_ID_INVALID {
		body := body
		physics_wake_later(service, &body)
	}
	if service.system.body_interface != nil && body.body_id != kineffi.JPH_BODY_ID_INVALID {
		if descriptor := classes.Find_Class(service.signal_registry, "HingeConstraint");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil {continue}
				hinge := cast(^classes.HingeConstraint)object
				if hinge.joint != nil &&
				   hinge.system == service.system.handle &&
				   (hinge.frames[0].body == body.body_id || hinge.frames[1].body == body.body_id) {
					classes.HingeConstraint_release(hinge)
				}
			}
		}
		if descriptor := classes.Find_Class(service.signal_registry, "WeldConstraint");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil {continue}
				weld := cast(^classes.WeldConstraint)object
				if weld.jolt_constraint != nil &&
				   weld.jolt_system == service.system.handle &&
				   (weld.jolt_body0 == body.body_id || weld.jolt_body1 == body.body_id) {
					classes.WeldConstraint_release(weld)
				}
			}
		}
		for name in classes.JOINT_CLASS_NAMES {
			descriptor := classes.Find_Class(service.signal_registry, name)
			if descriptor == nil {continue}
			for object in descriptor.instances {
				if object == nil {continue}
				joint := cast(^classes.JointInstance)object
				if joint.jolt_constraint != nil &&
				   joint.jolt_system == service.system.handle &&
				   (joint.jolt_body0 == body.body_id || joint.jolt_body1 == body.body_id) {
					classes.Weld_release(joint)
				}
			}
		}
		if descriptor := classes.Find_Class(service.signal_registry, "RigidConstraint");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil {continue}
				rc := cast(^classes.RigidConstraint)object
				if rc.joint != nil &&
				   rc.system == service.system.handle &&
				   (rc.frames[0].body == body.body_id || rc.frames[1].body == body.body_id) {
					classes.RigidConstraint_release(rc)
				}
			}
		}
		if descriptor := classes.Find_Class(service.signal_registry, "RopeConstraint");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil {continue}
				rope := cast(^classes.RopeConstraint)object
				if rope.jolt_system == service.system.handle &&
				   (rope.jolt_body0 == body.body_id || rope.jolt_body1 == body.body_id) {
					classes.RopeConstraint_release(rope)
				}
			}
		}
		if descriptor := classes.Find_Class(service.signal_registry, "SpringConstraint");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil {continue}
				spring := cast(^classes.SpringConstraint)object
				if spring.system == service.system.handle &&
				   (spring.frames[0].body == body.body_id ||
						   spring.frames[1].body == body.body_id) {
					classes.SpringConstraint_release(spring)
				}
			}
		}
		for class in classes.Attachment_Joint_Classes {
			descriptor := classes.Find_Class(service.signal_registry, class.name)
			if descriptor == nil {continue}
			for object in descriptor.instances {
				if object == nil {continue}
				joint := cast(^classes.Attachment_Joint)object
				if joint.system == service.system.handle &&
				   (joint.frames[0].body == body.body_id || joint.frames[1].body == body.body_id) {
					classes.Attachment_Joint_release(joint)
				}
			}
		}
		kineffi.JPH_BodyInterface_RemoveAndDestroyBody(service.system.body_interface, body.body_id)
	}
	physics_contacts_body_removed(service, body.body_id)
	delete_key(&service.body_to_part, body.body_id)


	if clear_part_index {
		if part := cast(^classes.Part)body.object; part != nil {
			part.part_index = -1
		}
	}
	delete(body.mesh_id)
}

physics_forget_part :: proc(service: ^Physics, part: ^classes.Part) {
	defer physics_contacts_forget_part(service, part)
	physics_forget_pending_part(service, part)
	physics_scatter_forget_part(service, part)
	index := part.part_index
	if index < 0 || index >= len(service.bodies) || service.bodies[index].object != &part.object {
		index = physics_find_body_index(service, &part.object)
	}
	if index < 0 {
		return
	}
	physics_destroy_body(service, service.bodies[index])
	unordered_remove(&service.bodies, index)
	if len(service.body_ids) > len(service.bodies) {
		resize(&service.body_ids, len(service.bodies))
	}
	if index < len(service.bodies) {
		moved := &service.bodies[index]
		if moved_part := cast(^classes.Part)moved.object; moved_part != nil {
			moved_part.part_index = index
		}
		if index < len(service.body_ids) {
			service.body_ids[index] = moved.body_id
		}
	}
}

physics_part_for_body :: proc(service: ^Physics, body_id: kineffi.JPH_BodyID) -> ^classes.Part {
	if service == nil {return nil}
	part, ok := service.body_to_part[body_id]
	if !ok {return nil}
	return part
}

Physics_Reindex_Bodies :: proc(service: ^Physics) {
	resize(&service.body_ids, len(service.bodies))
	for body, index in service.bodies {
		service.body_ids[index] = body.body_id
		if part := cast(^classes.Part)body.object; part != nil {
			part.part_index = index
		}
	}
}

physics_collect_parts :: proc(object: ^classes.Object, parts: ^[dynamic]^classes.Part) {
	if object == nil || classes.Is_A_Class(object, &classes.ViewportFrame_Class) {return}
	for child in object.children {
		if child == nil || child.destroyed {continue}


		if classes.Is_A_Class(child, &classes.Part_Class) {
			append(parts, cast(^classes.Part)child)
		}
		if len(child.children) != 0 {physics_collect_parts(child, parts)}
	}
}


Physics_Collect_Service_Parts :: proc(
	service: ^Physics,
	workspace: ^classes.Object,
) -> [dynamic]^classes.Part {
	parts := service.scratch_parts
	physics_reset_scratch_parts(&parts)
	physics_collect_parts(workspace, &parts)
	service.scratch_parts = parts


	service.scratch_parts_workspace = nil
	return parts
}

physics_contains_part :: proc(parts: []^classes.Part, object: ^classes.Object) -> bool {
	for part in parts {if &part.object == object {return true}}
	return false
}

physics_find_body_index :: proc(service: ^Physics, object: ^classes.Object) -> int {
	for body, i in service.bodies {if body.object == object {return i}}
	return -1
}


Physics_Sync_Needed :: proc(service: ^Physics) -> bool {
	if service == nil {return false}
	epoch := classes.Hierarchy_Epoch()


	if service.has_synced &&
	   service.synced_epoch == epoch &&
	   service.synced_structure_epoch == classes.Hierarchy_Structure_Epoch() &&
	   service.scratch_parts_workspace != nil &&
	   !service.sync_bumped {
		return false
	}
	service.sync_epoch = epoch
	return true
}


Physics_Sync_Complete :: proc(service: ^Physics, epoch: u64) {
	service.synced_epoch = epoch
	service.has_synced = true
	service.sync_bumped = false
}


Physics_Request_Sync :: proc(service: ^Physics) {
	if service == nil {return}
	service.sync_bumped = true
}


Physics_Request_Sync_For_Data_Model :: proc(data_model: ^DataModel) {
	if data_model == nil {return}
	physics := cast(^Physics)DataModel_Get_Service(data_model, "Physics")
	Physics_Request_Sync(physics)
}


Physics_Part_Transform_Applied :: proc() {}

Physics_Synchronize :: proc(service: ^Physics, workspace: ^classes.Object) {
	if service == nil || !service.initialized || workspace == nil {
		return
	}


	physics_poll_decompositions(service)
	tracy.ZoneNC("Jolt Terrain Synchronize", 0xE06C75)
	Physics_Synchronize_Terrain(service)
	Physics_Synchronize_Scatter(service, workspace)

	if !Physics_Sync_Needed(service) && service.scratch_parts_workspace == workspace {
		return
	}
	sync_epoch := service.sync_epoch
	structure_epoch := classes.Hierarchy_Structure_Epoch()
	structure_changed :=
		!service.has_synced ||
		service.synced_structure_epoch != structure_epoch ||
		service.scratch_parts_workspace != workspace
	if structure_changed {service.weld_groups_dirty = true}


	tracy.ZoneNC("Physics Ownership", 0xE06C75)

	ownership := physics_ownership_context(service)
	sim := simulation_of(service.data_model)


	if structure_changed || service.scratch_parts_workspace != workspace {
		parts := service.scratch_parts
		physics_reset_scratch_parts(&parts)
		physics_collect_parts(workspace, &parts)
		service.scratch_parts = parts
		service.scratch_parts_workspace = workspace
	}
	parts := service.scratch_parts

	topology_changed := false


	tracy.ZoneNC("Physics Drop Bodies", 0xE06C75)

	i := len(service.bodies)
	for i > 0 {
		i -= 1

		body := service.bodies[i]
		part := cast(^classes.Part)body.object
		if part != nil &&
		   part.part_index == i &&
		   !part.destroyed &&
		   part.material != .Water &&
		   classes.InstancedModel_Physics_Enabled(&part.object) &&
		   (!structure_changed || workspace_contains_physics_object(workspace, &part.object)) {
			continue
		}
		physics_destroy_body(service, body)
		unordered_remove(&service.bodies, i)
		topology_changed = true
	}


	if topology_changed {
		tracy.ZoneNC("Jolt Reindex", 0xE06C75)

		Physics_Reindex_Bodies(service)
	}

	tracy.ZoneNC("Physics Create Bodies", 0xE06C75)

	for part in parts {
		if !classes.InstancedModel_Physics_Enabled(&part.object) {continue}

		mesh_part := physics_mesh_part_of(part)

		body_index := part.part_index


		exists :=
			body_index >= 0 &&
			body_index < len(service.bodies) &&
			service.bodies[body_index].object == &part.object

		if !exists {
			body, ok := physics_create_body(service, part, ownership, mesh_part)

			if ok {
				part.part_index = len(service.bodies)
				append(&service.bodies, body)
				if part.pending_motion.waiting {append(&service.pending_parts, part)}
				topology_changed = true
			}

			continue
		}

		body := &service.bodies[body_index]

		mesh_id := ""
		mesh_index := u32(0)
		editable_mesh_id := u32(0)

		if mesh_part != nil {
			mesh_id = classes.MeshPart_Source_Path(mesh_part)
			mesh_index = mesh_part.mesh_index
			editable_mesh_id = mesh_part.editable_mesh_id
		}

		mesh_version := physics_mesh_part_version(mesh_part)
		collision_fidelity := mesh_part_collision_fidelity(mesh_part)
		remote := physics_remote_owned(service, part, ownership)

		if body.size != part.size ||
		   body.shape != part.shape ||
		   body.anchored != part.anchored ||
		   body.remote != remote ||
		   body.mesh_id != mesh_id ||
		   body.mesh_index != mesh_index ||
		   body.editable_mesh_id != editable_mesh_id ||
		   body.editable_mesh_version != mesh_version ||
		   body.collision_fidelity != collision_fidelity {

			physics_destroy_body(service, body^)

			new_body, ok := physics_create_body(service, part, ownership, mesh_part)

			if ok {
				body^ = new_body
				if part.pending_motion.waiting {append(&service.pending_parts, part)}

				part.part_index = body_index
			} else {
				body.body_id = kineffi.JPH_BODY_ID_INVALID
				body.object = nil
			}

			topology_changed = true
			continue
		}

		layer := physics_group_layer(service, part, !part.anchored && !remote)
		if body.layer != layer {
			kineffi.JPH_BodyInterface_SetObjectLayer(
				service.system.body_interface,
				body.body_id,
				layer,
			)
			body.layer = layer
			physics_wake_later(service, body)
		}
		physics_update_body_material(service, body, part)
		if body.can_collide != part.can_collide {
			kineffi.JPH_PhysicsSystem_SetBodyIsSensor(
				service.system.handle,
				body.body_id,
				part.can_collide ? 0 : 1,
			)
			body.can_collide = part.can_collide
			if !part.can_collide {physics_wake_later(service, body)}
			if !part.anchored && !remote {
				kineffi.JPH_BodyInterface_ActivateBody(service.system.body_interface, body.body_id)
			}
		}

		frame := simulation_exact_frame(sim, part)
		if body.last_cframe != frame && physics_valid_cframe(frame) {
			position := kineffi.JPH_RVec3 {
				f64(frame.x),
				f64(frame.y),
				f64(frame.z),
			}

			activation: kineffi.JPH_ActivationMode =
				(part.anchored || remote) ? .DontActivate : .Activate

			physics_wake_later(service, body)
			rotation_changed :=
				body.last_cframe.r00 != frame.r00 ||
				body.last_cframe.r01 != frame.r01 ||
				body.last_cframe.r02 != frame.r02 ||
				body.last_cframe.r10 != frame.r10 ||
				body.last_cframe.r11 != frame.r11 ||
				body.last_cframe.r12 != frame.r12 ||
				body.last_cframe.r20 != frame.r20 ||
				body.last_cframe.r21 != frame.r21 ||
				body.last_cframe.r22 != frame.r22

			if rotation_changed {
				rotation := physics_quaternion_from_cframe(frame)

				kineffi.JPH_BodyInterface_SetPositionAndRotation(
					service.system.body_interface,
					body.body_id,
					&position,
					&rotation,
					activation,
				)
			} else {
				kineffi.JPH_BodyInterface_SetPosition(
					service.system.body_interface,
					body.body_id,
					&position,
					activation,
				)
			}

			body.last_cframe = frame
			body.script_moved = true
		}
	}


	i = len(service.bodies)
	for i > 0 {
		i -= 1

		if service.bodies[i].body_id == kineffi.JPH_BODY_ID_INVALID {
			unordered_remove(&service.bodies, i)
			topology_changed = true
		}
	}


	tracy.ZoneNC("Jolt Reindex", 0xE06C75)

	if topology_changed {
		service.weld_groups_dirty = true
		Physics_Reindex_Bodies(service)
	}

	tracy.ZoneNC("Jolt Sync Complete", 0xE06C75)

	service.synced_structure_epoch = structure_epoch
	Physics_Sync_Complete(service, sync_epoch)
}

physics_capsule_size_from_root :: proc(root: ^classes.Part) -> (radius, half_height: f32) {
	radius = f32(max(root.size.x, root.size.z) / 2 * 0.55)
	half_height = f32(root.size.y / 2 - f64(radius))
	if radius <= 0.001 {radius = 0.001}
	if half_height < 0.01 {half_height = 0.01}
	return
}

physics_cframe_from_quaternion :: proc(q: kineffi.JPH_Quat) -> datatypes.CFrame {
	x := q.x
	y := q.y
	z := q.z
	w := q.w
	xx := x * x
	yy := y * y
	zz := z * z
	xy := x * y
	xz := x * z
	yz := y * z
	wx := w * x
	wy := w * y
	wz := w * z
	return datatypes.CFrame {
		r00 = f64(1 - 2 * (yy + zz)),
		r01 = f64(2 * (xy - wz)),
		r02 = f64(2 * (xz + wy)),
		r10 = f64(2 * (xy + wz)),
		r11 = f64(1 - 2 * (xx + zz)),
		r12 = f64(2 * (yz - wx)),
		r20 = f64(2 * (xz - wy)),
		r21 = f64(2 * (yz + wx)),
		r22 = f64(1 - 2 * (xx + yy)),
	}
}

Physics_Ensure_Character_Shape :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
) {
	if service == nil || coll == nil || root == nil || !service.initialized {return}
	if coll.shape != nil {return}
	radius, half_height := physics_capsule_size_from_root(root)
	coll.radius = radius
	coll.half_height = half_height
	coll.shape = kineffi.JPH_CapsuleShape_Create(half_height, radius, 0)
}

Physics_Ensure_Character_Capsule :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
	position: datatypes.Vector3,
	deformable_only := false,
) {
	if service == nil || coll == nil || root == nil || !service.initialized {return}
	layer := jolt.OBJECT_LAYER_DEFORMABLE_CAPSULE if deformable_only else jolt.OBJECT_LAYER_MOVING
	if coll.body_created {
		if coll.deformable_only != deformable_only {
			kineffi.JPH_BodyInterface_SetObjectLayer(
				service.system.body_interface,
				coll.body_id,
				layer,
			)
			coll.deformable_only = deformable_only
			if deformable_only {
				delete_key(&service.body_to_part, coll.body_id)
			} else {
				service.body_to_part[coll.body_id] = root
			}
		}
		return
	}
	if coll.touching_prev == nil {
		coll.touching_prev = make(map[kineffi.JPH_BodyID]bool)
	}
	if coll.touching_now == nil {
		coll.touching_now = make(map[kineffi.JPH_BodyID]bool)
	}
	Physics_Ensure_Character_Shape(service, coll, root)
	if coll.shape == nil {return}
	pos := kineffi.JPH_RVec3{f64(position.x), f64(position.y), f64(position.z)}
	identity := kineffi.JPH_Quat{0, 0, 0, 1}
	motion: kineffi.JPH_MotionType = coll.ragdoll ? .Dynamic : .Kinematic
	settings := kineffi.JPH_BodyCreationSettings_Create3(
		coll.shape,
		&pos,
		&identity,
		motion,
		layer,
	)
	if settings == nil {return}
	defer kineffi.JPH_BodyCreationSettings_Destroy(settings)
	body := kineffi.JPH_BodyInterface_CreateBody(service.system.body_interface, settings)
	if body == nil {return}
	body_id := kineffi.JPH_Body_GetID(body)
	if body_id == kineffi.JPH_BODY_ID_INVALID {
		kineffi.JPH_BodyInterface_DestroyBody(service.system.body_interface, body)
		return
	}
	activation: kineffi.JPH_ActivationMode = coll.ragdoll ? .Activate : .DontActivate
	kineffi.JPH_BodyInterface_AddBody(service.system.body_interface, body_id, activation)
	coll.body_id = body_id
	service.character_bodies[body_id] = true
	if !deformable_only {service.body_to_part[coll.body_id] = root}
	coll.deformable_only = deformable_only
	coll.body_created = true
}

Physics_Set_Character_Capsule :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	position: datatypes.Vector3,
	yaw: f32,
) {
	if service == nil ||
	   coll == nil ||
	   !coll.body_created ||
	   service.system.body_interface == nil {return}
	cf := datatypes.CFrame_FromEulerAnglesYXZ(0, f64(math.to_radians(yaw)), 0)
	cf.x = position.x
	cf.y = position.y
	cf.z = position.z
	rotation := physics_quaternion_from_cframe(cf)
	pos := kineffi.JPH_RVec3{f64(position.x), f64(position.y), f64(position.z)}
	kineffi.JPH_BodyInterface_SetPositionAndRotation(
		service.system.body_interface,
		coll.body_id,
		&pos,
		&rotation,
		.DontActivate,
	)
}


CHARACTER_CAPSULE_MAX_SPEED :: 500.0


Physics_Wake_Character_Neighbors :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	from: datatypes.Vector3,
	to: datatypes.Vector3,
) {
	if service == nil || coll == nil || service.system.body_interface == nil {return}
	reach := coll.half_height + coll.radius + 2.0
	travel_x := to.x - from.x
	travel_y := to.y - from.y
	travel_z := to.z - from.z
	travel := f32(math.sqrt(f64(travel_x * travel_x + travel_y * travel_y + travel_z * travel_z)))
	for &body in service.bodies {
		if body.body_id == coll.body_id || body.body_id == kineffi.JPH_BODY_ID_INVALID {continue}
		if body.anchored || body.assembly_anchored || body.remote {continue}
		part := cast(^classes.Part)body.object
		if part == nil || !part.can_collide {continue}
		half := max(max(part.size.x, part.size.y), part.size.z) * 0.5
		r := f64(reach + travel) + half
		r_sq := r * r
		dx := part.cframe.x - from.x
		dy := part.cframe.y - from.y
		dz := part.cframe.z - from.z
		d_sq := dx * dx + dy * dy + dz * dz
		if d_sq <= r_sq {
			kineffi.JPH_BodyInterface_ActivateBody(service.system.body_interface, body.body_id)
			continue
		}
		dx = part.cframe.x - to.x
		dy = part.cframe.y - to.y
		dz = part.cframe.z - to.z
		d_sq = dx * dx + dy * dy + dz * dz
		if d_sq <= r_sq {
			kineffi.JPH_BodyInterface_ActivateBody(service.system.body_interface, body.body_id)
		}
	}
}


CHARACTER_MIN_WAKE_SPEED :: 0.5


Physics_Advance_Character_Capsule :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	from: datatypes.Vector3,
	to: datatypes.Vector3,
	orientation: datatypes.CFrame,
	delta_time: f32,
) {
	if service == nil ||
	   coll == nil ||
	   !coll.body_created ||
	   coll.body_id == kineffi.JPH_BODY_ID_INVALID ||
	   service.system.body_interface == nil {return}


	if coll.ragdoll {return}
	body_interface := service.system.body_interface
	velocity := kineffi.JPH_Vec3{0, 0, 0}
	if delta_time > 0 {
		velocity.x = f32((to.x - from.x) / f64(delta_time))
		velocity.y = f32((to.y - from.y) / f64(delta_time))
		velocity.z = f32((to.z - from.z) / f64(delta_time))
	}


	speed_squared := velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z
	limit := f32(CHARACTER_CAPSULE_MAX_SPEED)
	resting_point := to
	if delta_time <= 0 || speed_squared > limit * limit {
		velocity = kineffi.JPH_Vec3{0, 0, 0}
		resting_point = to
	} else {
		resting_point = from
		if !coll.deformable_only &&
		   speed_squared > CHARACTER_MIN_WAKE_SPEED * CHARACTER_MIN_WAKE_SPEED {
			Physics_Wake_Character_Neighbors(service, coll, from, to)
		}
	}
	rotation := physics_quaternion_from_cframe(orientation)
	kineffi.JPH_BodyInterface_SetLinearVelocity(body_interface, coll.body_id, &velocity)


	rest := kineffi.JPH_RVec3{f64(resting_point.x), f64(resting_point.y), f64(resting_point.z)}
	kineffi.JPH_BodyInterface_SetPositionAndRotation(
		body_interface,
		coll.body_id,
		&rest,
		&rotation,
		.DontActivate,
	)
}

Physics_Set_Character_Capsule_Dynamic :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	simulated: bool,
) -> bool {
	if service == nil || coll == nil {return false}
	coll.ragdoll = simulated
	if !coll.body_created || service.system.body_interface == nil {return false}
	if coll.body_id == kineffi.JPH_BODY_ID_INVALID {return false}
	motion: kineffi.JPH_MotionType = simulated ? .Dynamic : .Kinematic
	kineffi.JPH_BodyInterface_SetMotionType(
		service.system.body_interface,
		coll.body_id,
		motion,
		.Activate,
	)


	if simulated {
		zero := kineffi.JPH_Vec3{0, 0, 0}
		kineffi.JPH_BodyInterface_SetLinearVelocity(
			service.system.body_interface,
			coll.body_id,
			&zero,
		)
		kineffi.JPH_BodyInterface_SetAngularVelocity(
			service.system.body_interface,
			coll.body_id,
			&zero,
		)
	}
	return true
}


Physics_Start_Character_Ragdoll :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
) -> bool {
	if service == nil || coll == nil || root == nil || !service.initialized {return false}
	coll.ragdoll = true
	Physics_Ensure_Character_Capsule(
		service,
		coll,
		root,
		datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z},
	)
	if !coll.body_created {return false}
	return Physics_Set_Character_Capsule_Dynamic(service, coll, true)
}


Physics_Get_Character_Capsule_CFrame :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
) -> (
	datatypes.CFrame,
	bool,
) {
	if service == nil ||
	   coll == nil ||
	   !coll.body_created ||
	   service.system.body_interface == nil ||
	   coll.body_id == kineffi.JPH_BODY_ID_INVALID {
		return datatypes.CFrame_Identity, false
	}
	position: kineffi.JPH_RVec3
	rotation: kineffi.JPH_Quat
	kineffi.JPH_BodyInterface_GetPositionAndRotation(
		service.system.body_interface,
		coll.body_id,
		&position,
		&rotation,
	)
	cf := physics_cframe_from_quaternion(rotation)
	cf.x = position.x
	cf.y = position.y
	cf.z = position.z
	if !physics_valid_cframe(cf) {return datatypes.CFrame_Identity, false}
	return cf, true
}

Physics_Destroy_Character_Capsule :: proc(service: ^Physics, coll: ^classes.CollisionController) {
	if service == nil || coll == nil {return}
	if coll.body_created {
		if service.system.body_interface != nil && coll.body_id != kineffi.JPH_BODY_ID_INVALID {
			kineffi.JPH_BodyInterface_RemoveAndDestroyBody(
				service.system.body_interface,
				coll.body_id,
			)
		}
		physics_contacts_body_removed(service, coll.body_id)
		delete_key(&service.body_to_part, coll.body_id)
		delete_key(&service.character_bodies, coll.body_id)
		coll.body_created = false
		coll.deformable_only = false
		coll.body_id = kineffi.JPH_BODY_ID_INVALID
	}
	if coll.shape != nil {
		kineffi.JPH_Shape_Destroy(coll.shape)
		coll.shape = nil
	}
	if coll.touching_prev != nil {
		delete(coll.touching_prev)
		coll.touching_prev = nil
	}
	if coll.touching_now != nil {
		delete(coll.touching_now)
		coll.touching_now = nil
	}
}


Physics_Fill_Candidate_Bodies :: proc(
	service: ^Physics,
	exclude: kineffi.JPH_BodyID,
	out: ^[dynamic]kineffi.JPH_BodyID,
	filter := Character_Sweep_Filter.All,
	ride := kineffi.JPH_BODY_ID_INVALID,
) {
	physics_reset_scratch_ids(out)
	if service == nil {return}
	ride_group, ride_welded := service.weld_groups[ride]
	ride_assembly := 0
	if ground := physics_part_for_body(service, ride);
	   ground != nil && ground.part_index >= 0 && ground.part_index < len(service.bodies) {
		ride_assembly = service.bodies[ground.part_index].assembly
	}


	for _, terrain_body in service.terrain_bodies {
		if terrain_body != kineffi.JPH_BODY_ID_INVALID && terrain_body != exclude {
			append(out, terrain_body)
		}
	}
	for scatter_body in service.scatter.parts {append(out, scatter_body)}
	for body in service.bodies {
		if body.body_id == exclude || body.body_id == kineffi.JPH_BODY_ID_INVALID {continue}
		part := cast(^classes.Part)body.object
		if part == nil || !part.can_collide {continue}


		if filter != .All {
			solid := body.anchored || body.assembly_anchored || body.remote
			if filter == .Solid && !solid {
				if body.body_id != ride &&
				   (ride_assembly == 0 || body.assembly != ride_assembly) {continue}
			} else if filter == .Carry {
				if !solid || body.body_id == ride {continue}
				if ride_welded {
					group, found := service.weld_groups[body.body_id]
					if found && group == ride_group {continue}
				}
			}
		}
		append(out, body.body_id)
	}
	if softbodies := classes.Find_Class(service.signal_registry, "SoftBody"); softbodies != nil {
		for object in softbodies.instances {
			body := cast(^classes.SoftBody)object
			if !body.destroyed &&
			   body.enabled &&
			   body.anchored &&
			   body.anchor_body_id != kineffi.JPH_BODY_ID_INVALID {
				append(out, body.anchor_body_id)
			}
		}
	}
	if ropes := classes.Find_Class(service.signal_registry, "RopeConstraint");
	   filter == .All && ropes != nil {
		for object in ropes.instances {
			rope := cast(^classes.RopeConstraint)object
			if rope == nil ||
			   rope.destroyed ||
			   !rope.enabled ||
			   !rope.can_collide ||
			   rope.jolt_rope == nil {continue}
			ids: [kineffi.JPH_ROPE_MAX_POINTS - 1]kineffi.JPH_BodyID
			count := int(kineffi.JPH_Rope_GetBodies(rope.jolt_rope, &ids[0], len(ids)))
			append(out, ..ids[:count])
		}
	}
}

Physics_Character_Touch_Begin :: proc(coll: ^classes.CollisionController) {
	if coll == nil {return}
	if coll.touching_now == nil {
		coll.touching_now = make(map[kineffi.JPH_BodyID]bool)
	}
	clear(&coll.touching_now)
}

Physics_Character_Report_Contact :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
	body_id: kineffi.JPH_BodyID,
) {
	if service == nil || coll == nil || root == nil {return}
	if body_id == kineffi.JPH_BODY_ID_INVALID || body_id == coll.body_id {return}
	if coll.touching_now == nil {
		coll.touching_now = make(map[kineffi.JPH_BodyID]bool)
	}
	coll.touching_now[body_id] = true
}

CHARACTER_OVERLAP_RESULTS :: 64

Physics_Character_Report_Overlaps :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
	position: datatypes.Vector3,
) {
	if service == nil || coll == nil || root == nil || !service.initialized {return}
	if coll.shape == nil || service.system.handle == nil {return}
	results: [CHARACTER_OVERLAP_RESULTS]kineffi.JPH_BodyID
	count := jolt.System_Overlap_Shape(
		&service.system,
		coll.shape,
		kineffi.JPH_RVec3{f64(position.x), f64(position.y), f64(position.z)},
		kineffi.JPH_Quat{0, 0, 0, 1},
		coll.skin_width,
		results[:],
	)
	for i in 0 ..< count {
		body_id := results[i]
		if body_id == coll.body_id {continue}
		part := physics_part_for_body(service, body_id)
		if part == root ||
		   (part == nil && physics_softbody_for_anchor(service, body_id) == nil) {continue}
		Physics_Character_Report_Contact(service, coll, root, body_id)
	}
}

Physics_Character_Touch_End :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	root: ^classes.Part,
) {
	if service == nil || coll == nil || root == nil {return}
	if coll.touching_prev == nil {
		coll.touching_prev = make(map[kineffi.JPH_BodyID]bool)
	}
	if coll.touching_now == nil {return}
	new_contacts := make([dynamic]kineffi.JPH_BodyID, 0, len(coll.touching_now))
	defer delete(new_contacts)
	for body_id in coll.touching_now {
		if coll.touching_prev[body_id] {continue}
		append(&new_contacts, body_id)
	}
	ended_contacts: [dynamic]kineffi.JPH_BodyID
	defer delete(ended_contacts)
	for body_id in coll.touching_prev {
		if coll.touching_now[body_id] {continue}
		append(&ended_contacts, body_id)
	}

	coll.touching_prev, coll.touching_now = coll.touching_now, coll.touching_prev
	clear(&coll.touching_now)
	for body_id in new_contacts {
		if root.destroyed {break}
		physics_fire_touched(service, body_id, root)
		physics_character_collision_began(service, body_id, root)
	}
	for body_id in ended_contacts {
		if root.destroyed {break}
		physics_character_collision_ended(service, body_id, root)
	}
}

physics_service_lua_state :: proc(service: ^Physics) -> ^vm.State {
	if service == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil ||
	   service.data_model.registry.vm_state == nil {return nil}
	return service.data_model.registry.vm_state.L
}

physics_closest_point_on_part :: proc(
	part: ^classes.Part,
	point: datatypes.Vector3,
) -> datatypes.Vector3 {
	center := datatypes.CFrame_Position(part.cframe)
	axes := [3]datatypes.Vector3 {
		datatypes.CFrame_XVector(part.cframe),
		datatypes.CFrame_YVector(part.cframe),
		datatypes.CFrame_ZVector(part.cframe),
	}
	half := [3]f64{part.size.x * 0.5, part.size.y * 0.5, part.size.z * 0.5}
	offset := datatypes.Vector3{point.x - center.x, point.y - center.y, point.z - center.z}
	result := center
	for axis, i in axes {
		distance := clamp(
			offset.x * axis.x + offset.y * axis.y + offset.z * axis.z,
			-half[i],
			half[i],
		)
		result.x += axis.x * distance
		result.y += axis.y * distance
		result.z += axis.z * distance
	}
	return result
}

physics_character_contact_info :: proc(
	service: ^Physics,
	root, other: ^classes.Part,
) -> Contact_Info {
	origin := datatypes.CFrame_Position(root.cframe)
	point := physics_closest_point_on_part(other, origin)
	direction := datatypes.Vector3{point.x - origin.x, point.y - origin.y, point.z - origin.z}
	length := math.sqrt(
		direction.x * direction.x + direction.y * direction.y + direction.z * direction.z,
	)
	info := Contact_Info {
		point_count = 1,
	}
	info.points[0] = point
	if length > 1e-6 {
		info.normal = {direction.x / length, direction.y / length, direction.z / length}
	} else {
		info.normal = {0, -1, 0}
	}
	registry := root.object.signal_registry
	mine := classes.Part_Linear_Velocity(registry, &root.object)
	theirs := classes.Part_Linear_Velocity(registry, &other.object)
	info.relative_velocity = {theirs.x - mine.x, theirs.y - mine.y, theirs.z - mine.z}
	return info
}

physics_character_collision_began :: proc(
	service: ^Physics,
	body_id: kineffi.JPH_BodyID,
	root: ^classes.Part,
) {
	L := physics_service_lua_state(service)
	other := physics_part_for_body(service, body_id)
	if L == nil || other == nil || other == root || other.destroyed {return}
	info := physics_character_contact_info(service, root, other)
	part_collision_began(root, other, info, L)
	part_collision_began(other, root, contact_info_flipped(info), L)
}

physics_character_collision_ended :: proc(
	service: ^Physics,
	body_id: kineffi.JPH_BodyID,
	root: ^classes.Part,
) {
	L := physics_service_lua_state(service)
	other := physics_part_for_body(service, body_id)
	if L == nil || other == nil || other == root {return}
	part_collision_ended(root, other, L)
	part_collision_ended(other, root, L)
}

physics_fire_touched :: proc(
	service: ^Physics,
	body_id: kineffi.JPH_BodyID,
	owner: ^classes.Part,
) {
	if service == nil || body_id == kineffi.JPH_BODY_ID_INVALID || owner == nil {return}
	part := physics_part_for_body(service, body_id)
	if part == owner {return}
	L: ^vm.State
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil &&
	   service.data_model.registry.vm_state.L != nil {
		L = service.data_model.registry.vm_state.L
	}
	if L == nil {return}
	if part == nil {
		if body := physics_softbody_for_anchor(service, body_id); body != nil {
			physics_fire_deformable_touched(L, body, owner)
		}
		return
	}
	if classes.Is_A_Class(&part.object, &classes.Seat_Class) && part.can_touch {
		classes.Seat_Touch_Character(&part.object, &owner.object, L)
	}
	part_touched(part, owner, L)
	part_touched(owner, part, L)
}


physics_character_sweep :: proc(
	service: ^Physics,
	coll: ^classes.CollisionController,
	origin: datatypes.Vector3,
	displacement: datatypes.Vector3,
	filter := Character_Sweep_Filter.All,
	ride := kineffi.JPH_BODY_ID_INVALID,
) -> (
	position: datatypes.Vector3,
	normal: datatypes.Vector3,
	body_id: kineffi.JPH_BodyID,
	fraction: f32,
	hit: bool,
) {
	if service == nil || coll == nil || !coll.body_created || coll.shape == nil {return}
	if datatypes.Vec3_Magnitude_Squared(displacement) <= 0 {return}


	candidates := &service.scratch_sweep_candidates
	Physics_Fill_Candidate_Bodies(service, coll.body_id, candidates, filter, ride)
	if len(candidates^) == 0 {return}
	native, did_hit := jolt.System_Cast_Shape(
		&service.system,
		kineffi.JPH_RVec3{f64(origin.x), f64(origin.y), f64(origin.z)},
		kineffi.JPH_Vec3{f32(displacement.x), f32(displacement.y), f32(displacement.z)},
		coll.shape,
		candidates[:],
		.Include,
		rotation = coll.tilt,
	)
	if !did_hit {return}
	position = datatypes.Vector3{native.position.x, native.position.y, native.position.z}
	normal = datatypes.Vector3{f64(native.normal.x), f64(native.normal.y), f64(native.normal.z)}
	body_id = native.bodyID
	fraction = native.fraction
	hit = true
	return
}
