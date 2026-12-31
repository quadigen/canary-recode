package services
// wire:service global="workspace"
import "core:fmt"


import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import materials "../material"
import platform "../platform"
import profiling "../profiling"
import renderer "../renderer"
import serializer "../serializer"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"
import "core:strings"


Workspace_Class := classes.Class_Info {
	name   = "Workspace",
	parent = &Service_Class,
}

Workspace_Streamed_Region :: struct {
	name:    string,
	payload: []u8,
}

Workspace :: struct {
	using service:               Service,
	streamed_regions:            [dynamic]Workspace_Streamed_Region,
	cell_streaming:              World_Cell_Streaming,
	rewind:                      Replication_Rewind_History,
	input_replays:               Replication_Replay_Registry,
	water_time:                  f64,
	post_process2d_time:         f64,
	cube_mesh:                   ^kineffi.KineFilamentMesh,
	surface_mesh:                ^kineffi.KineFilamentMesh,
	surface_textures:            [4]^kineffi.KineFilamentTex,
	water_grid_mesh:             ^kineffi.KineFilamentMesh,
	sphere_mesh:                 ^kineffi.KineFilamentMesh,
	cylinder_mesh:               ^kineffi.KineFilamentMesh,
	cone_mesh:                   ^kineffi.KineFilamentMesh,
	torus_mesh:                  ^kineffi.KineFilamentMesh,
	pyramid_mesh:                ^kineffi.KineFilamentMesh,
	truss_mesh:                  ^kineffi.KineFilamentMesh,
	wedge_mesh:                  ^kineffi.KineFilamentMesh,
	triangle_wedge_mesh:         ^kineffi.KineFilamentMesh,
	corner_wedge_mesh:           ^kineffi.KineFilamentMesh,
	capsule_mesh:                ^kineffi.KineFilamentMesh,
	fallen_parts_destroy_height: f32,
	fall_height_enabled:         bool,
	distributed_game_time:       f64,
	simulate_physics:            bool,
	dimension:                   enums.Dimension,
	global_wind:                 datatypes.Vector3,
	current_camera:              ^classes.Camera,
	finished_replicating:        ^signals.Signal,
	dynamic_stream:              Workspace_Draw_Stream,
	static_streams:              map[[3]i32]^Workspace_Draw_Stream,
	stale_cells:                 [dynamic][3]i32,
	draw_frame:                  u64,
	dynamic_objects:             [dynamic]^classes.Object,
	scratch_surfaces:            [dynamic]kineffi.KineFilamentDrawItem,
	cache_valid:                 bool,
	cache_promote:               bool,
	cache_material_revision:     u64,
	cache_hidden_character:      ^classes.Object,
	cache_filament:              ^kineffi.KineFilamentContext,
	cache_rebuild_frame:         u64,
	cache_rebuilds:              u64,
	cache_refreshes:             u64,
	draw_version:                u64,
	scatter_tick:                u64,
	enable_3d:                   bool,
	cull_parts:                  bool,
	max_draw_distance:           f32,
	lod_distance:                f32,
}

load_mesh :: proc(
	ctx: ^kineffi.KineFilamentContext,
	data: string,
	format_hint: cstring = "glb",
) -> ^kineffi.KineFilamentMesh {
	mesh := kineffi.Kine_Filament_CreateMeshFromMemory(
		ctx,
		raw_data(data),
		uintptr(len(data)),
		format_hint,
	)
	kineffi.Kine_Filament_SetUseImportedMaterials(ctx, mesh, false)
	return mesh
}

workspace_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	workspace := new(Workspace)
	workspace.service = Service_Init(&Workspace_Class, "Workspace", data_model)
	workspace.fallen_parts_destroy_height = -500
	workspace.fall_height_enabled = true
	workspace.simulate_physics = true
	workspace.enable_3d = true
	workspace.cull_parts = true
	workspace.dimension = enums.Dimension.D3
	workspace.max_draw_distance = 0
	workspace.lod_distance = 0
	workspace.dynamic_stream.id = WORKSPACE_STREAM_ID
	return &workspace.object
}

// SimulatePhysics is a setting of the game. While a project is edited its parts
// stay where they are put, whatever the setting says.
Workspace_Simulates :: proc(workspace: ^Workspace) -> bool {
	if workspace == nil || !workspace.simulate_physics {return false}
	model := workspace.service.data_model
	if model == nil || model.registry == nil {return true}
	return !(model.registry.editing && model.registry.mode == .Editor)
}

workspace_part_mesh :: proc(
	workspace: ^Workspace,
	filament: ^kineffi.KineFilamentContext,
	shape: enums.PartType,
) -> ^kineffi.KineFilamentMesh {
	slot := &workspace.cube_mesh
	data := #load("../assets/shapes/Block.glb")
	primitive: i32
	switch shape {
	case .Block:
	case .Ball:
		slot, data = &workspace.sphere_mesh, #load("../assets/shapes/Ball.glb")
	case .Cylinder:
		slot, primitive = &workspace.cylinder_mesh, kineffi.KINE_MESH_CYLINDER
	case .Wedge:
		slot, data = &workspace.wedge_mesh, #load("../assets/shapes/Wedge.glb")
	case .CornerWedge:
		slot, data = &workspace.corner_wedge_mesh, #load("../assets/shapes/Corner Wedge.glb")
	case .Cone:
		slot, data = &workspace.cone_mesh, #load("../assets/shapes/Cone.glb")
	case .Pyramid:
		slot, data = &workspace.pyramid_mesh, #load("../assets/shapes/Pyramid.glb")
	case .Truss:
		slot, data = &workspace.truss_mesh, #load("../assets/shapes/Truss.glb")
	case .Torus:
		slot, data = &workspace.torus_mesh, #load("../assets/shapes/Torus.glb")
	case .TriangleWedge:
		slot, data = &workspace.triangle_wedge_mesh, #load("../assets/shapes/Triangle Wedge.glb")
	case .Capsule:
		slot, data = &workspace.capsule_mesh, #load("../assets/shapes/Capsule.glb")
	}
	if slot^ == nil {
		tracy.ZoneNC("Workspace Primitive Mesh Load", 0xB48EAD)
		if primitive != 0 {
			slot^ = kineffi.Kine_Filament_CreateMesh(filament, primitive)
		} else {
			slot^ = load_mesh(filament, string(data))
		}
	}
	return slot^
}

workspace_water_mesh :: proc(
	workspace: ^Workspace,
	filament: ^kineffi.KineFilamentContext,
	size: datatypes.Vector3,
) -> ^kineffi.KineFilamentMesh {
	mesh: ^kineffi.KineFilamentMesh
	when ODIN_OS == .JS {
		if workspace.water_grid_mesh == nil {
			workspace.water_grid_mesh = kineffi.Kine_Filament_CreateMesh(
				filament,
				kineffi.KINE_MESH_WATER_GRID,
			)
		}
		mesh = workspace.water_grid_mesh
	} else {
		mesh = kineffi.Kine_Filament_GetWaterGrid(filament, f32(size.x), f32(size.z))
	}
	if mesh == nil {return workspace_part_mesh(workspace, filament, .Block)}
	return mesh
}

workspace_meshpart_bundle_take :: proc(
	part: ^classes.MeshPart,
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	revision: u64,
	embedded: bool,
	bundle: ^kineffi.KineFilamentMeshBundle,
) -> (
	^kineffi.KineFilamentMesh,
	bool,
) {
	if bundle == nil {return nil, false}
	mesh := classes.Shared_Mesh_Bundle_Take(ctx, source, revision, embedded, part.mesh_index)
	if mesh == nil {
		present := classes.Shared_Mesh_Bundle_Acquire(ctx, source, revision, embedded) != nil
		return nil, present
	}
	if classes.Shared_Mesh_Can_Share(mesh) {
		mesh = classes.Shared_Mesh_Register(ctx, source, part.mesh_index, revision, embedded, mesh)
	}
	part.native_mesh = mesh
	part.native_context = ctx
	return mesh, true
}

workspace_meshpart_mesh :: proc(
	part: ^classes.MeshPart,
	ctx: ^kineffi.KineFilamentContext,
) -> ^kineffi.KineFilamentMesh {
	if part == nil || ctx == nil {return nil}
	if part.editable_mesh_id != 0 {
		return workspace_editable_meshpart_mesh(part, ctx)
	}

	mesh_path := classes.MeshPart_Source_Path(part)
	if mesh_path == "" {
		classes.MeshPart_Release_Native_Mesh(part)
		return nil
	}

	if part.native_mesh != nil &&
	   part.native_context == ctx &&
	   !part.native_is_editable &&
	   part.native_mesh_id == mesh_path &&
	   part.native_mesh_index == part.mesh_index &&
	   classes.MeshPart_Source_Current(part) {
		return part.native_mesh
	}
	if classes.MeshPart_Load_Still_Fails(part, ctx, mesh_path) {return nil}

	classes.MeshPart_Release_Native_Mesh(part)
	tracy.ZoneNC("Workspace Load MeshPart", 0xB48EAD)
	delete(part.native_mesh_id)
	part.native_mesh_id = strings.clone(mesh_path)
	part.native_mesh_index = part.mesh_index
	part.native_watch_epoch = classes.Mesh_Watch_Epoch()
	part.native_watch_revision = classes.Mesh_Watch_Revision(mesh_path)
	defer if part.native_mesh == nil {classes.MeshPart_Record_Load_Failure(part, ctx)}

	from_folder := assetstore.Loads_From_Folder(mesh_path)
	hint := assetstore.Format_Hint(mesh_path)
	defer delete(hint)


	if !from_folder {
		if data, found := assetstore.Resolve_Bytes(mesh_path); found && len(data) > 0 {
			if shared := classes.Shared_Mesh_Acquire(ctx, mesh_path, part.mesh_index, 0, true);
			   shared != nil {
				part.native_mesh = shared
				part.native_context = ctx
				return shared
			}
			c_hint := strings.clone_to_cstring(hint == "" ? "glb" : hint)
			defer delete(c_hint)
			if part.mesh_index != 0 {
				bundle := classes.Shared_Mesh_Bundle_Acquire(ctx, mesh_path, 0, true)
				if bundle == nil {
					bundle = kineffi.Kine_Filament_CreateMeshBundleFromMemory(
						ctx,
						raw_data(data),
						uintptr(len(data)),
						c_hint,
					)
					if bundle != nil {
						classes.Shared_Mesh_Bundle_Store(ctx, mesh_path, 0, true, bundle)
						bundle = classes.Shared_Mesh_Bundle_Acquire(ctx, mesh_path, 0, true)
					}
				}
				if mesh, bundled := workspace_meshpart_bundle_take(
					part,
					ctx,
					mesh_path,
					0,
					true,
					bundle,
				); bundled {
					return mesh
				}
			}
			loaded := kineffi.Kine_Filament_CreateMeshFromMemoryIndexed(
				ctx,
				raw_data(data),
				uintptr(len(data)),
				c_hint,
				part.mesh_index,
			)
			if loaded != nil {
				if classes.Shared_Mesh_Can_Share(loaded) {
					loaded = classes.Shared_Mesh_Register(
						ctx,
						mesh_path,
						part.mesh_index,
						0,
						true,
						loaded,
					)
				}
				part.native_mesh = loaded
				part.native_context = ctx
			}
			return part.native_mesh
		}
	}

	if assetstore.Is_Uri(mesh_path) && !from_folder {
		assetstore.Report_Missing_Asset(mesh_path, "Part mesh")
		return nil
	}

	resolved := assetstore.Resolve_Path(mesh_path)
	defer delete(resolved)
	if resolved == "" {return nil}


	revision := classes.Mesh_File_Revision(resolved)

	if shared := classes.Shared_Mesh_Acquire(ctx, resolved, part.mesh_index, revision, false);
	   shared != nil {
		part.native_mesh = shared
		part.native_context = ctx
		return shared
	}

	if part.mesh_index != 0 {
		bundle := classes.Shared_Mesh_Bundle_Acquire(ctx, resolved, revision, false)
		if bundle == nil {
			bundle_path := strings.clone_to_cstring(resolved)
			bundle = kineffi.Kine_Filament_CreateMeshBundleFromPath(ctx, bundle_path)
			delete(bundle_path)
			if bundle != nil {
				classes.Shared_Mesh_Bundle_Store(ctx, resolved, revision, false, bundle)
				bundle = classes.Shared_Mesh_Bundle_Acquire(ctx, resolved, revision, false)
			}
		}
		if mesh, bundled := workspace_meshpart_bundle_take(
			part,
			ctx,
			resolved,
			revision,
			false,
			bundle,
		); bundled {
			return mesh
		}
	}

	c_path := strings.clone_to_cstring(resolved)
	defer delete(c_path)
	loaded := kineffi.Kine_Filament_CreateMeshFromPathIndexed(ctx, c_path, part.mesh_index)
	if loaded != nil {
		if classes.Shared_Mesh_Can_Share(loaded) {
			loaded = classes.Shared_Mesh_Register(
				ctx,
				resolved,
				part.mesh_index,
				revision,
				false,
				loaded,
			)
		}
		part.native_mesh = loaded
		part.native_context = ctx
	}
	return part.native_mesh
}

editable_mesh_render_scale :: proc(bounds: datatypes.Vector3) -> datatypes.Vector3 {
	scale := datatypes.Vector3{1, 1, 1}
	if bounds.x > 0 {
		scale.x = 2.0 / bounds.x
	}
	if bounds.y > 0 {
		scale.y = 2.0 / bounds.y
	}
	if bounds.z > 0 {
		scale.z = 2.0 / bounds.z
	}
	return scale
}

workspace_editable_meshpart_mesh :: proc(
	part: ^classes.MeshPart,
	ctx: ^kineffi.KineFilamentContext,
) -> ^kineffi.KineFilamentMesh {
	mesh := classes.EditableMesh_Of_Handle(part.editable_mesh_id)
	if mesh == nil {
		return nil
	}
	if part.native_mesh != nil &&
	   part.native_context == ctx &&
	   part.native_is_editable &&
	   part.editable_mesh_version == mesh.version {
		return part.native_mesh
	}
	classes.MeshPart_Release_Native_Mesh(part)

	corners: [dynamic]classes.EditableMesh_Corner_Data
	_ = classes.EditableMesh_Collect_Triangles(mesh, &corners)
	defer delete(corners)

	vertex_count := len(corners)
	if vertex_count == 0 {
		part.editable_mesh_version = mesh.version
		return nil
	}

	center := classes.EditableMesh_Get_Center(mesh)
	bounds := classes.EditableMesh_Get_Size(mesh)
	scale := editable_mesh_render_scale(bounds)

	vertex_data := make([dynamic]f32, 0, vertex_count * 8)
	defer delete(vertex_data)
	color_data := make([dynamic]f32, 0, vertex_count * 4)
	defer delete(color_data)
	indices := make([dynamic]u32, 0, vertex_count)
	defer delete(indices)

	for corner_index in 0 ..< vertex_count {
		corner := corners[corner_index]
		position := datatypes.Vector3 {
			(corner.position.x - center.x) * scale.x,
			(corner.position.y - center.y) * scale.y,
			(corner.position.z - center.z) * scale.z,
		}
		append(&indices, u32(corner_index))
		append(&vertex_data, f32(position.x), f32(position.y), f32(position.z))
		append(&vertex_data, f32(corner.normal.x), f32(corner.normal.y), f32(corner.normal.z))
		append(&vertex_data, corner.uv.X, corner.uv.Y)
		append(&color_data, corner.color.R, corner.color.G, corner.color.B, corner.alpha)
	}

	part.native_mesh = kineffi.Kine_Filament_CreateCustomMeshEx32(
		ctx,
		cast(^f32)raw_data(vertex_data),
		cast(^f32)raw_data(color_data),
		i32(vertex_count),
		cast(^u32)raw_data(indices),
		i32(len(indices)),
	)
	if part.native_mesh != nil {
		part.native_context = ctx
		part.native_is_editable = true
		part.editable_mesh_version = mesh.version
	}
	return part.native_mesh
}

Workspace_Render_Kind :: enum u8 {
	Unclassified = 0,
	Other,
	ViewportFrame,
	Cloth,
	SoftBody,
	Beam,
	Trail,
	Rope,
	Part,
	MeshPart,
}


workspace_render_kind :: #force_inline proc(object: ^classes.Object) -> Workspace_Render_Kind {
	class := object.class
	if class == nil {return .Other}
	if class.render_kind != 0 {return Workspace_Render_Kind(class.render_kind)}
	return workspace_classify(object)
}

workspace_classify :: #force_no_inline proc(object: ^classes.Object) -> Workspace_Render_Kind {
	kind := Workspace_Render_Kind.Other
	switch {
	case classes.Is_A_Class(object, &classes.ViewportFrame_Class):
		kind = .ViewportFrame
	case classes.Is_A_Class(object, &classes.Cloth_Class):
		kind = .Cloth
	case classes.Is_A_Class(object, &classes.SoftBody_Class):
		kind = .SoftBody
	case classes.Is_A_Class(object, &classes.Beam_Class):
		kind = .Beam
	case classes.Is_A_Class(object, &classes.Trail_Class):
		kind = .Trail
	case classes.Is_A_Class(object, &classes.RopeConstraint_Class):
		kind = .Rope
	case classes.Is_A_Class(object, &classes.MeshPart_Class):
		kind = .MeshPart
	case classes.Is_A_Class(object, &classes.Part_Class):
		kind = .Part
	}
	object.class.render_kind = u8(kind)
	return kind
}

workspace_has_parts :: proc(object: ^classes.Object) -> bool {
	if object == nil {return false}
	for child in object.children {
		if child == nil || child.destroyed {continue}
		switch workspace_render_kind(child) {
		case .ViewportFrame:
			continue
		case .Part, .MeshPart, .Cloth, .SoftBody, .Rope, .Beam, .Trail:
			return true
		case .Unclassified, .Other:
		}
		if workspace_has_parts(child) {return true}
	}
	return false
}

workspace_prepare_3d :: proc(workspace: ^Workspace, renderer: ^classes.Renderer_Object) {
	tracy.ZoneNC("Workspace Prepare 3D", 0xB48EAD)
	z := profiling.Begin("Workspace Prepare 3D", 0xB48EAD)
	if workspace == nil || !workspace_has_parts(&workspace.object) {return}
	if renderer == nil || renderer.Filament == nil {return}

	materials.init(renderer)

}

Workspace_Apply_View :: proc(
	renderer: ^classes.Renderer_Object,
	cframe: datatypes.CFrame,
) -> datatypes.CFrame {
	if renderer == nil || !renderer.HasWorldToView {return cframe}
	view := renderer.WorldToView
	return datatypes.CFrame_Mul_CFrame(
		datatypes.CFrame {
			x = f64(view[0]),
			y = f64(view[1]),
			z = f64(view[2]),
			r00 = f64(view[3]),
			r01 = f64(view[4]),
			r02 = f64(view[5]),
			r10 = f64(view[6]),
			r11 = f64(view[7]),
			r12 = f64(view[8]),
			r20 = f64(view[9]),
			r21 = f64(view[10]),
			r22 = f64(view[11]),
		},
		cframe,
	)
}

workspace_part_flags :: proc(part: ^classes.Part) -> u32 {
	flags := u32(kineffi.KINE_FILAMENT_DRAW_CULLING)


	if part.castshadow {
		flags |= u32(kineffi.KINE_FILAMENT_DRAW_CAST_SHADOWS)
	}


	flags |= u32(kineffi.KINE_FILAMENT_DRAW_RECEIVE_SHADOWS)
	if part.snow_moving || snow_character(part) != nil {
		flags |= u32(kineffi.KINE_FILAMENT_DRAW_SNOW_MOVER)
	}

	return flags
}


WORKSPACE_FRUSTUM_NEAR :: f32(0.1)
WORKSPACE_CULL_MARGIN :: f32(2.0)


WORKSPACE_STREAM_ID :: u64(0x574F524B53504345)

Workspace_Frustum_Plane :: struct {
	normal: datatypes.Vector3,
	offset: f64,
}

Workspace_Frustum :: struct {
	eye:    datatypes.Vector3,
	planes: [6]Workspace_Frustum_Plane,
}

Workspace_Frustum_Build :: proc(
	camera: ^classes.Camera,
	far: f32,
) -> (
	frustum: Workspace_Frustum,
	ok: bool,
) {
	if camera == nil {return {}, false}

	width, height := classes.Camera_Effective_Viewport(camera)
	if width <= 0 || height <= 0 {return {}, false}

	tan_half_v := f32(math.tan(math.to_radians(f64(camera.field_of_view)) * 0.5))
	tan_half_x := tan_half_v * (width / height)

	cframe := camera.CFrame
	eye := datatypes.Vector3{cframe.x, cframe.y, cframe.z}
	forward := datatypes.CFrame_LookVector(cframe)
	right := datatypes.CFrame_RightVector(cframe)
	up := datatypes.CFrame_UpVector(cframe)


	normals := [6]datatypes.Vector3 {
		forward,
		datatypes.Vec3_Negate(forward),
		datatypes.Vec3_Subtract(datatypes.Vec3_Multiply(forward, f64(tan_half_v)), up),
		datatypes.Vec3_Add(datatypes.Vec3_Multiply(forward, f64(tan_half_v)), up),
		datatypes.Vec3_Subtract(datatypes.Vec3_Multiply(forward, f64(tan_half_x)), right),
		datatypes.Vec3_Add(datatypes.Vec3_Multiply(forward, f64(tan_half_x)), right),
	}

	frustum.eye = eye
	offsets := [6]f64{-f64(WORKSPACE_FRUSTUM_NEAR), f64(far), 0, 0, 0, 0}

	for i in 0 ..< 6 {
		length := datatypes.Vec3_Magnitude(normals[i])
		if length <= 0 {return {}, false}
		inverse := 1.0 / length
		frustum.planes[i] = Workspace_Frustum_Plane {
			normal = datatypes.Vec3_Multiply(normals[i], inverse),
			offset = offsets[i] * inverse,
		}
	}

	return frustum, true
}


Workspace_Frustum_Contains_Sphere :: proc(
	frustum: ^Workspace_Frustum,
	center: datatypes.Vector3,
	radius: f32,
) -> bool {
	if frustum == nil {return true}
	relative := datatypes.Vec3_Subtract(center, frustum.eye)
	for plane in frustum.planes {
		if datatypes.Vec3_Dot(plane.normal, relative) + f64(plane.offset) < f64(-radius) {
			return false
		}
	}
	return true
}


Workspace_Draw_Params :: struct {
	hidden_character:  ^classes.Object,
	replicator:        ^ReplicatorService,
	reflection_center: datatypes.Vector3,
	reflection_radius: f32,
	sun_caster_center: datatypes.Vector3,
	sun_caster_radius: f32,
	rain_reach:        f32,
	frustum:           ^Workspace_Frustum,
	eye:               datatypes.Vector3,
	max_distance:      f32,
	lod_distance_sq:   f32,
	lod_mesh:          ^kineffi.KineFilamentMesh,
	hash:              u64,
	dynamic_stream:    ^Workspace_Draw_Stream,
	last_cell_min:     [3]f64,
	last_stream:       ^Workspace_Draw_Stream,
}

WORKSPACE_HASH_SEED :: u64(1469598103934665603)


WORKSPACE_STREAM_CELL_SIZE :: f64(1024)
WORKSPACE_STREAM_IDLE_FRAMES :: u64(300)

Workspace_Draw_Stream :: struct {
	id:              u64,
	items:           [dynamic]kineffi.KineFilamentDrawItem,
	hash:            u64,
	submitted_hash:  u64,
	version:         u64,
	submitted:       bool,
	last_frame:      u64,
	verify_sum:      u64,
	entries:         [dynamic]Workspace_Static_Entry,
	surfaces:        [dynamic]kineffi.KineFilamentDrawItem,
	surface_garbage: int,
}

workspace_hash_f32 :: proc(hash: u64, value: f32) -> u64 {
	return (hash ~ u64(transmute(u32)value)) * 1099511628211
}

workspace_hash_u64 :: proc(hash: u64, value: u64) -> u64 {
	return (hash ~ value) * 1099511628211
}

workspace_hash_f64 :: proc(hash: u64, value: f64) -> u64 {
	return workspace_hash_u64(hash, transmute(u64)value)
}

workspace_distance_squared :: proc(a, b: datatypes.Vector3) -> f32 {
	dx := a.x - b.x
	dy := a.y - b.y
	dz := a.z - b.z
	return f32(dx * dx + dy * dy + dz * dz)
}

workspace_cell_stream_id :: proc(cell: [3]i32) -> u64 {
	id := workspace_hash_u64(WORKSPACE_STREAM_ID, u64(u32(cell.x)))
	id = workspace_hash_u64(id, u64(u32(cell.y)))
	id = workspace_hash_u64(id, u64(u32(cell.z)))
	if id == 0 || id == WORKSPACE_STREAM_ID {id ~= 0x9E3779B97F4A7C15}
	return id
}

workspace_part_stream :: proc(
	workspace: ^Workspace,
	part: ^classes.Part,
	params: ^Workspace_Draw_Params,
) -> ^Workspace_Draw_Stream {
	if !part.anchored {return params.dynamic_stream}
	position := [3]f64{part.cframe.x, part.cframe.y, part.cframe.z}


	if params.last_stream != nil {
		offset := position - params.last_cell_min
		if offset.x >= 0 &&
		   offset.x < WORKSPACE_STREAM_CELL_SIZE &&
		   offset.y >= 0 &&
		   offset.y < WORKSPACE_STREAM_CELL_SIZE &&
		   offset.z >= 0 &&
		   offset.z < WORKSPACE_STREAM_CELL_SIZE {
			return params.last_stream
		}
	}
	LIMIT :: f64(1 << 30)
	scaled := position * (1.0 / WORKSPACE_STREAM_CELL_SIZE)
	if !(abs(scaled.x) < LIMIT && abs(scaled.y) < LIMIT && abs(scaled.z) < LIMIT) {
		return params.dynamic_stream
	}
	cell := [3]i32{i32(math.floor(scaled.x)), i32(math.floor(scaled.y)), i32(math.floor(scaled.z))}
	stream, found := workspace.static_streams[cell]
	if !found {
		stream = new(Workspace_Draw_Stream)
		stream.id = workspace_cell_stream_id(cell)
		stream.hash = WORKSPACE_HASH_SEED
		workspace.static_streams[cell] = stream
	}
	params.last_cell_min = {f64(cell.x), f64(cell.y), f64(cell.z)} * WORKSPACE_STREAM_CELL_SIZE
	params.last_stream = stream
	return stream
}

workspace_stream_submit :: proc(
	workspace: ^Workspace,
	stream: ^Workspace_Draw_Stream,
	filament: ^kineffi.KineFilamentContext,
) {
	if len(stream.items) == 0 {
		if !stream.submitted {return}
		workspace.draw_version += 1
		stream.version = workspace.draw_version
		stream.submitted = false
		if filament != nil {
			kineffi.Kine_Filament_DrawMeshListVersioned(
				filament,
				nil,
				0,
				stream.id,
				stream.version,
			)
		}
		return
	}
	stream.last_frame = workspace.draw_frame
	hash := workspace_hash_u64(stream.hash, u64(len(stream.items)))
	if !stream.submitted || hash != stream.submitted_hash {
		workspace.draw_version += 1
		stream.version = workspace.draw_version
		stream.submitted_hash = hash
		stream.submitted = true
	}
	if filament != nil {
		kineffi.Kine_Filament_DrawMeshListVersioned(
			filament,
			raw_data(stream.items),
			u32(len(stream.items)),
			stream.id,
			stream.version,
		)
	}
}

workspace_streams_reset :: proc(workspace: ^Workspace) {
	clear(&workspace.dynamic_stream.items)
	workspace.dynamic_stream.hash = WORKSPACE_HASH_SEED
	workspace.dynamic_stream.verify_sum = 0
	for _, stream in workspace.static_streams {
		clear(&stream.items)
		stream.hash = WORKSPACE_HASH_SEED
		stream.verify_sum = 0
	}
}

workspace_streams_submit :: proc(workspace: ^Workspace, filament: ^kineffi.KineFilamentContext) {
	workspace_stream_submit(workspace, &workspace.dynamic_stream, filament)
	clear(&workspace.stale_cells)
	for cell, stream in workspace.static_streams {
		workspace_stream_submit(workspace, stream, filament)
		if len(stream.items) == 0 &&
		   len(stream.entries) == 0 &&
		   workspace.draw_frame - stream.last_frame > WORKSPACE_STREAM_IDLE_FRAMES {
			append(&workspace.stale_cells, cell)
		}
	}
	for cell in workspace.stale_cells {
		stream := workspace.static_streams[cell]
		delete_key(&workspace.static_streams, cell)
		delete(stream.items)
		delete(stream.entries)
		delete(stream.surfaces)
		free(stream)
	}
}

workspace_streams_destroy :: proc(workspace: ^Workspace) {
	delete(workspace.dynamic_stream.items)
	delete(workspace.dynamic_objects)
	delete(workspace.scratch_surfaces)
	for _, stream in workspace.static_streams {
		delete(stream.items)
		delete(stream.entries)
		delete(stream.surfaces)
		free(stream)
	}
	delete(workspace.static_streams)
	delete(workspace.stale_cells)
}


Workspace_Draw_Item_Count :: proc(workspace: ^Workspace) -> int {
	count := len(workspace.dynamic_stream.items)
	for _, stream in workspace.static_streams {count += len(stream.items)}
	return count
}


Workspace_Draw_Items :: proc(
	workspace: ^Workspace,
	allocator := context.temp_allocator,
) -> [dynamic]kineffi.KineFilamentDrawItem {
	items := make(
		[dynamic]kineffi.KineFilamentDrawItem,
		0,
		Workspace_Draw_Item_Count(workspace),
		allocator,
	)
	for _, stream in workspace.static_streams {append(&items, ..stream.items[:])}
	append(&items, ..workspace.dynamic_stream.items[:])
	return items
}

workspace_set_3d_state :: proc(state: bool, workspace: ^Workspace) {
	registry := cast(^DataModel)workspace.data_model
	if registry != nil && registry.registry.classes.renderer != nil {
		r := registry.registry.classes.renderer
		r.RenderFilament = state
	}
}


Workspace_Static_Entry :: struct {
	part:          ^classes.Part,
	center:        datatypes.Vector3,
	radius:        f64,
	hash:          u64,
	lod_hash:      u64,
	surface_first: i32,
	surface_count: i32,
	has_item:      bool,
	has_lod:       bool,
	cast_shadow:   bool,
	item:          kineffi.KineFilamentDrawItem,
	lod_item:      kineffi.KineFilamentDrawItem,
}


Workspace_Part_State :: struct {
	part:            ^classes.Part,
	is_meshpart:     bool,
	special:         ^classes.SpecialMesh,
	special_tex:     ^kineffi.KineFilamentTex,
	part_tex:        ^kineffi.KineFilamentTex,
	variant:         ^classes.MaterialVariant,
	appearance:      ^classes.SurfaceAppearance,
	cframe:          datatypes.CFrame,
	size:            datatypes.Vector3,
	render_size:     datatypes.Vector3,
	render_material: ^materials.Material,
	material_kind:   i32,
	param1:          f32,
	param2:          f32,
	param3:          f32,
	transmission:    f32,
	alpha_bits:      u32,
}

WORKSPACE_PROMOTE_INTERVAL :: u64(30)


Workspace_Verify_Static_Cache := false

workspace_verify_cache :: proc() -> bool {
	@(static) checked: bool
	@(static) enabled: bool
	if Workspace_Verify_Static_Cache {return true}
	if !checked {
		checked = true
		enabled = workspace_env_flag("KINE_WORKSPACE_VERIFY_CACHE")
	}
	return enabled
}


workspace_part_cacheable :: proc(
	part: ^classes.Part,
	is_meshpart: bool,
	params: ^Workspace_Draw_Params,
) -> bool {
	return(
		!is_meshpart &&
		part.anchored &&
		len(part.material_variant) == 0 &&
		classes.SpecialMesh_Find(&part.object) == nil &&
		!replication_part_awaiting_transform(params.replicator, part) \
	)
}

workspace_part_item :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	state: ^Workspace_Part_State,
	mesh_in: ^kineffi.KineFilamentMesh,
) -> (
	item: kineffi.KineFilamentDrawItem,
	hash: u64,
) {
	mesh := mesh_in
	cframe := state.cframe
	render_size := state.render_size
	size := state.size
	part := state.part
	material_kind := state.material_kind
	param3 := state.param3
	surface_default :=
		material_kind == kineffi.KINE_MAT_DEFAULT || material_kind == kineffi.KINE_MAT_FADE

	if mesh != nil && mesh == workspace.cylinder_mesh {
		cframe = datatypes.CFrame_Mul_CFrame(
			cframe,
			datatypes.CFrame{r00 = 0, r01 = 1, r10 = -1, r11 = 0, r22 = 1},
		)
		render_size = {size.y, size.x, size.z}
	}

	draw_texture := state.render_material.texture
	mesh_texture: ^kineffi.KineFilamentTex = nil
	if mesh != nil && surface_default {
		mesh_texture = kineffi.Kine_Filament_GetMeshTexture(mesh)
		if mesh_texture != nil {
			draw_texture = mesh_texture
			param3 = 1.0
		}
	}
	if state.special_tex != nil {
		mesh_texture = state.special_tex
		draw_texture = state.special_tex
		param3 = 1
	}
	if state.part_tex != nil {
		draw_texture = state.part_tex
		if surface_default {
			mesh_texture = state.part_tex
			param3 = 1
		}
	}

	when ODIN_OS != .JS {
		if surface_default &&
		   state.render_material.texture != nil &&
		   mesh_texture == nil &&
		   !state.is_meshpart {
			param3 = -0.25
		}
	} else {
		if surface_default && state.render_material.texture != nil && mesh_texture == nil {
			param3 = f32(max(1.0, max(size.x, max(size.y, size.z)) / 4.0))
		}
	}

	shader: ^kineffi.KineFilamentShader
	shader_revision: u64
	if state.appearance != nil && renderer.Filament != nil {
		classes.SurfaceAppearance_Prepare(state.appearance, renderer.Filament)
		shader, shader_revision = state.appearance.filament_shader, state.appearance.revision
	} else if state.variant != nil && renderer.Filament != nil {
		classes.MaterialVariant_Prepare(state.variant, renderer.Filament)
		shader, shader_revision = state.variant.filament_shader, state.variant.revision
		if shader != nil && material_kind == kineffi.KINE_MAT_FADE {
			shader = kineffi.Kine_Filament_Shader_ResolveFade(shader)
		}
	}
	when !classes.MATERIAL_SHADERS_AVAILABLE {
		map_texture: ^classes.Material_Map_Texture
		maps: []string
		map_scale := f32(1)
		if state.appearance != nil {
			map_texture, maps = &state.appearance.map_texture, state.appearance.maps[:]
		} else if state.variant != nil {
			map_texture, maps = &state.variant.map_texture, state.variant.maps[:]
			if mesh == nil || !state.is_meshpart {
				map_scale = f32(max(size.x, size.y, size.z)) / max(state.variant.studs_per_tile, 0.01)
			}
		}
		if map_texture != nil && renderer.Filament != nil {
			if texture := classes.Material_Map_Texture_Get(
				map_texture,
				renderer.Filament,
				maps[0],
				maps[1],
			); texture != nil {
				draw_texture = texture
				param3 = map_scale
			}
		}
	}
	item = kineffi.KineFilamentDrawItem {
		shader        = shader,
		mesh          = mesh,
		tex           = draw_texture,
		transform     = {
			f32(cframe.r00 * render_size.x),
			f32(cframe.r01 * render_size.y),
			f32(cframe.r02 * render_size.z),
			f32(cframe.x),
			f32(cframe.r10 * render_size.x),
			f32(cframe.r11 * render_size.y),
			f32(cframe.r12 * render_size.z),
			f32(cframe.y),
			f32(cframe.r20 * render_size.x),
			f32(cframe.r21 * render_size.y),
			f32(cframe.r22 * render_size.z),
			f32(cframe.z),
			0,
			0,
			0,
			1,
		},
		r             = part.color.R,
		g             = part.color.G,
		b             = part.color.B,
		param1        = state.param1,
		param2        = state.param2,
		param3        = param3,
		transmission  = state.transmission,
		materialKind  = material_kind,
		flags         = workspace_part_flags(part) | kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
		reserved      = state.alpha_bits,
		worldPosition = {cframe.x, cframe.y, cframe.z},
	}
	if state.special != nil {
		item.r *= f32(state.special.vertex_color.x)
		item.g *= f32(state.special.vertex_color.y)
		item.b *= f32(state.special.vertex_color.z)
	}

	hash = WORKSPACE_HASH_SEED
	hash = workspace_hash_u64(hash, u64(uintptr(shader)))
	hash = workspace_hash_u64(hash, shader_revision)
	hash = workspace_hash_u64(hash, u64(uintptr(mesh)))
	hash = workspace_hash_u64(hash, u64(uintptr(draw_texture)))
	for i in 0 ..< 16 {hash = workspace_hash_f32(hash, item.transform[i])}
	for v in item.worldPosition {hash = workspace_hash_u64(hash, transmute(u64)v)}
	hash = workspace_hash_f32(hash, item.r)
	hash = workspace_hash_f32(hash, item.g)
	hash = workspace_hash_f32(hash, item.b)
	hash = workspace_hash_f32(hash, item.param1)
	hash = workspace_hash_f32(hash, item.param2)
	hash = workspace_hash_f32(hash, item.param3)
	hash = workspace_hash_f32(hash, item.transmission)
	hash = workspace_hash_u64(hash, u64(item.materialKind))
	hash = workspace_hash_u64(hash, u64(item.flags))
	hash = workspace_hash_u64(hash, u64(item.reserved))
	return
}


workspace_build_part :: proc(
	workspace: ^Workspace,
	part: ^classes.Part,
	is_meshpart: bool,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
	surfaces: ^[dynamic]kineffi.KineFilamentDrawItem,
) -> (
	entry: Workspace_Static_Entry,
) {
	entry.part = part
	entry.surface_first = i32(len(surfaces))
	if part.transparency >= 1.0 || replication_part_awaiting_transform(params.replicator, part) {
		return
	}

	state := Workspace_Part_State {
		part        = part,
		is_meshpart = is_meshpart,
		cframe      = part.cframe,
		size        = part.size,
	}
	mesh: ^kineffi.KineFilamentMesh
	if is_meshpart {
		mesh = workspace_meshpart_mesh(cast(^classes.MeshPart)part, renderer.Filament)
	}
	state.render_size = datatypes.Vector3 {
		state.size.x * 0.5,
		state.size.y * 0.5,
		state.size.z * 0.5,
	}
	special := classes.SpecialMesh_Find(&part.object)
	shape := part.shape
	if special != nil && !is_meshpart {
		state.special = special
		mesh, state.special_tex = classes.SpecialMesh_Geometry(special, renderer.Filament)
		state.cframe = datatypes.CFrame_Add_Vector3(
			state.cframe,
			datatypes.CFrame_VectorToWorldSpace(state.cframe, special.offset),
		)
		switch special.mesh_type {
		case .FileMesh:
			state.render_size = special.scale
		case .Sphere:
			shape = .Ball
		case .Cylinder:
			shape = .Cylinder
		case .Wedge, .RightAngleRamp:
			shape = .Wedge
		case .CornerWedge:
			shape = .CornerWedge
		case .Pyramid:
			shape = .Pyramid
		case .Head:
			shape = .Ball
		case .Brick, .Torso, .Prism, .ParallelRamp:
			shape = .Block
		}
		if special.mesh_type != .FileMesh {
			state.size = {
				state.size.x * special.scale.x,
				state.size.y * special.scale.y,
				state.size.z * special.scale.z,
			}
			state.render_size = datatypes.Vec3_Multiply(state.size, 0.5)
		}
	}

	render_material, material_params := materials.Lookup(part.material)
	state.render_material = render_material
	state.material_kind = material_params.kind
	state.param1 = material_params.param1
	state.param2 = material_params.param2
	state.param3 = material_params.param3
	state.transmission = material_params.transmission
	state.alpha_bits = 0
	if state.material_kind == kineffi.KINE_MAT_GLASS {
		state.transmission = f32(part.transparency)
	} else if part.transparency > 0 {
		opacity := f32(1 - part.transparency)
		switch state.material_kind {
		case kineffi.KINE_MAT_WATER, kineffi.KINE_MAT_FORCEFIELD:
			state.alpha_bits = transmute(u32)opacity
		case kineffi.KINE_MAT_NEON:
			state.material_kind, state.transmission = kineffi.KINE_MAT_NEON_FADE, opacity
		case:
			state.material_kind, state.transmission = kineffi.KINE_MAT_FADE, opacity
		}
	}
	is_water := state.material_kind == kineffi.KINE_MAT_WATER
	if is_water {
		mesh = workspace_water_mesh(workspace, renderer.Filament, state.size)
		state.render_size = state.size
	}

	center := datatypes.Vector3{state.cframe.x, state.cframe.y, state.cframe.z}
	radius := 0.5 * datatypes.Vec3_Magnitude(state.size) + f64(WORKSPACE_CULL_MARGIN)
	if (is_meshpart || special != nil) && mesh != nil {
		local_center, half_extent: [3]f32
		if kineffi.Kine_Filament_GetMeshBounds(mesh, &local_center[0], &half_extent[0]) {
			rs := state.render_size
			center = datatypes.CFrame_PointToWorldSpace(
				state.cframe,
				{
					f64(local_center[0]) * rs.x,
					f64(local_center[1]) * rs.y,
					f64(local_center[2]) * rs.z,
				},
			)
			radius =
				datatypes.Vec3_Magnitude(
					datatypes.Vector3 {
						f64(half_extent[0]) * rs.x,
						f64(half_extent[1]) * rs.y,
						f64(half_extent[2]) * rs.z,
					},
				) +
				f64(WORKSPACE_CULL_MARGIN)
		}
	}
	state.variant = classes.MaterialVariant_Find(part.signal_registry, part.material_variant)
	state.appearance = classes.SurfaceAppearance_Find(&part.object)
	if state.appearance != nil {
		state.variant = nil
		state.material_kind = kineffi.KINE_MAT_DEFAULT
		state.transmission = f32(1 - part.transparency)
		state.alpha_bits = 0
	}
	if is_meshpart {
		mesh_part := cast(^classes.MeshPart)part
		if classes.MeshPart_Shows_Texture(mesh_part, state.material_kind) {
			state.part_tex = classes.MeshPart_Texture(mesh_part, renderer.Filament)
		}
	}
	if state.variant != nil {
		radius += f64(abs(state.variant.height_scale) + state.variant.displacement_bounds)
	}

	if mesh == nil && !is_water {
		mesh = workspace_part_mesh(workspace, renderer.Filament, shape)
	}

	entry.center = center
	entry.radius = radius
	entry.cast_shadow = part.castshadow
	entry.has_item = true
	item_hash: u64
	entry.item, item_hash = workspace_part_item(workspace, renderer, &state, mesh)
	if is_meshpart {
		item_hash = workspace_hash_u64(
			item_hash,
			(cast(^classes.MeshPart)part).native_mesh_serial,
		)
	}
	lod_item_hash := item_hash
	if !is_meshpart && special == nil && !is_water {
		entry.has_lod = true
		lod_mesh := workspace_part_mesh(workspace, renderer.Filament, .Block)
		entry.lod_item, lod_item_hash = workspace_part_item(workspace, renderer, &state, lod_mesh)
	}

	surface_hash := WORKSPACE_HASH_SEED
	if !is_meshpart &&
	   special == nil &&
	   shape == .Block &&
	   state.material_kind == kineffi.KINE_MAT_DEFAULT &&
	   part.transparency == 0 {


		saved := params.hash
		params.hash = surface_hash
		workspace_append_part_surfaces(
			workspace,
			renderer.Filament,
			part,
			entry.item,
			surfaces,
			params,
		)
		surface_hash = params.hash
		params.hash = saved
	}
	entry.surface_count = i32(len(surfaces)) - entry.surface_first
	entry.hash = workspace_hash_u64(item_hash, surface_hash)
	entry.lod_hash = workspace_hash_u64(lod_item_hash, surface_hash)
	return
}

workspace_entry_visible :: proc(
	entry: ^Workspace_Static_Entry,
	params: ^Workspace_Draw_Params,
) -> (
	visible: bool,
	distance_sq: f32,
) {
	center, radius := entry.center, entry.radius
	distance_sq = workspace_distance_squared(center, params.eye)
	draw_distance := f64(params.max_distance) + radius
	within_draw_distance :=
		params.max_distance <= 0 || f64(distance_sq) <= draw_distance * draw_distance
	visible = within_draw_distance
	if visible &&
	   params.frustum != nil &&
	   !Workspace_Frustum_Contains_Sphere(params.frustum, center, f32(radius)) {
		visible = false
	}
	if !visible && params.reflection_radius > 0 {
		capture_radius := f64(params.reflection_radius) + radius
		visible =
			f64(workspace_distance_squared(center, params.reflection_center)) <=
			capture_radius * capture_radius
	}
	if !visible && within_draw_distance && entry.cast_shadow && params.sun_caster_radius > 0 {
		caster_radius := f64(params.sun_caster_radius) + radius
		visible =
			f64(workspace_distance_squared(center, params.sun_caster_center)) <=
			caster_radius * caster_radius
	}
	if !visible && within_draw_distance && params.rain_reach > 0 {
		rain_reach := f64(params.rain_reach) + radius
		visible = f64(distance_sq) <= rain_reach * rain_reach
	}
	return
}

workspace_emit_entry :: proc(
	stream: ^Workspace_Draw_Stream,
	entry: ^Workspace_Static_Entry,
	surfaces: []kineffi.KineFilamentDrawItem,
	params: ^Workspace_Draw_Params,
) {
	if !entry.has_item {return}
	visible, distance_sq := workspace_entry_visible(entry, params)
	if !visible {return}
	use_lod :=
		entry.has_lod &&
		params.lod_mesh != nil &&
		params.lod_distance_sq > 0 &&
		distance_sq > params.lod_distance_sq
	hash := entry.hash
	if use_lod {
		append(&stream.items, entry.lod_item)
		hash = entry.lod_hash
	} else {
		append(&stream.items, entry.item)
	}
	if entry.surface_count > 0 {
		first := int(entry.surface_first)
		append(&stream.items, ..surfaces[first:first + int(entry.surface_count)])
	}
	stream.hash = workspace_hash_u64(stream.hash, hash)
	stream.verify_sum += hash
}

workspace_cache_part :: proc(
	workspace: ^Workspace,
	part: ^classes.Part,
	is_meshpart: bool,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
	epoch: u64,
) {
	if !workspace_part_cacheable(part, is_meshpart, params) {
		append(&workspace.dynamic_objects, &part.object)
		return
	}
	stream := workspace_part_stream(workspace, part, params)
	if stream == params.dynamic_stream {
		append(&workspace.dynamic_objects, &part.object)
		return
	}
	entry := workspace_build_part(workspace, part, false, renderer, params, &stream.surfaces)
	part.render_epoch = epoch
	part.render_queued = 0
	part.render_slot = i32(len(stream.entries))
	part.render_cell = stream
	append(&stream.entries, entry)
}

workspace_cache_walk :: proc(
	workspace: ^Workspace,
	object: ^classes.Object,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
	epoch: u64,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		kind := workspace_render_kind(child)
		if kind == .ViewportFrame || child == params.hidden_character {continue}
		if classes.Is_A_Class(child, &classes.ScatterModel_Class) &&
		   !(cast(^classes.ScatterModel)child).show_templates {continue}
		switch kind {
		case .Cloth, .SoftBody, .Beam, .Trail, .Rope:
			append(&workspace.dynamic_objects, child)
		case .Part, .MeshPart:
			workspace_cache_part(
				workspace,
				cast(^classes.Part)child,
				kind == .MeshPart,
				renderer,
				params,
				epoch,
			)
		case .Unclassified, .Other, .ViewportFrame:
		}
		workspace_cache_walk(workspace, child, renderer, params, epoch)
	}
}

workspace_cache_rebuild :: proc(
	workspace: ^Workspace,
	state: ^classes.Render_Static_State,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) {
	tracy.ZoneNC("WS Static Cache Rebuild", 0xB48EAD)
	state.epoch += 1
	if state.epoch == 0 {state.epoch = 1}
	state.invalid = false
	clear(&state.dirty)
	clear(&workspace.dynamic_objects)
	for _, stream in workspace.static_streams {
		clear(&stream.entries)
		clear(&stream.surfaces)
		stream.surface_garbage = 0
	}
	workspace_cache_walk(workspace, &workspace.object, renderer, params, state.epoch)
	workspace.cache_valid = true
	workspace.cache_material_revision = materials.Revision()
	workspace.cache_hidden_character = params.hidden_character
	workspace.cache_filament = renderer.Filament
	workspace.cache_rebuild_frame = workspace.draw_frame
	workspace.cache_promote = false
	workspace.cache_rebuilds += 1
}


workspace_cache_refresh_part :: proc(
	workspace: ^Workspace,
	part: ^classes.Part,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) -> bool {
	if part.destroyed ||
	   workspace_render_kind(&part.object) != .Part ||
	   !workspace_part_cacheable(part, false, params) {
		return false
	}
	old := cast(^Workspace_Draw_Stream)part.render_cell
	slot := int(part.render_slot)
	if old == nil || slot < 0 || slot >= len(old.entries) || old.entries[slot].part != part {
		return false
	}
	stream := workspace_part_stream(workspace, part, params)
	if stream == params.dynamic_stream {return false}

	old.surface_garbage += int(old.entries[slot].surface_count)
	entry := workspace_build_part(workspace, part, false, renderer, params, &stream.surfaces)
	if stream == old {
		old.entries[slot] = entry
	} else {
		last := len(old.entries) - 1
		if slot != last {
			old.entries[slot] = old.entries[last]
			old.entries[slot].part.render_slot = i32(slot)
		}
		pop(&old.entries)
		part.render_slot = i32(len(stream.entries))
		part.render_cell = stream
		append(&stream.entries, entry)
	}
	part.render_queued = 0
	workspace.cache_refreshes += 1
	return stream.surface_garbage <= max(1024, len(stream.surfaces) / 2)
}


workspace_cache_update :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
	force_rebuild: bool,
) -> bool {
	registry := workspace.signal_registry
	fallback: classes.Render_Static_State
	state := registry != nil ? &registry.render_static : &fallback
	defer if registry == nil {delete(fallback.dirty)}

	rebuild :=
		force_rebuild ||
		!workspace.cache_valid ||
		state.invalid ||
		materials.Revision() != workspace.cache_material_revision ||
		params.hidden_character != workspace.cache_hidden_character ||
		renderer.Filament != workspace.cache_filament ||
		(workspace.cache_promote &&
				workspace.draw_frame - workspace.cache_rebuild_frame >= WORKSPACE_PROMOTE_INTERVAL)
	if !rebuild {
		for part in state.dirty {
			if !workspace_cache_refresh_part(workspace, part, renderer, params) {
				rebuild = true
				break
			}
		}
		clear(&state.dirty)
	}
	if rebuild {workspace_cache_rebuild(workspace, state, renderer, params)}

	if len(workspace.dynamic_objects) > 0 {return true}
	for _, stream in workspace.static_streams {
		if len(stream.entries) > 0 {return true}
	}
	return false
}

workspace_emit_dynamic :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) {
	dynamic_stream := params.dynamic_stream
	for object in workspace.dynamic_objects {
		if object.destroyed {continue}
		switch workspace_render_kind(object) {
		case .Cloth:
			params.hash = dynamic_stream.hash
			workspace_append_cloth(
				workspace,
				cast(^classes.Cloth)object,
				renderer,
				&dynamic_stream.items,
				params,
			)
			dynamic_stream.hash = params.hash
		case .SoftBody:
			params.hash = dynamic_stream.hash
			workspace_append_softbody(
				cast(^classes.SoftBody)object,
				renderer,
				&dynamic_stream.items,
				params,
			)
			dynamic_stream.hash = params.hash
		case .Beam:
			beam := cast(^classes.Beam)object
			camera_frame := datatypes.CFrame_Identity
			if camera := cast(^classes.Camera)renderer.ActiveCamera; camera != nil {
				camera_frame = camera.CFrame
			}
			if item, ok := classes.Beam_Draw_Item(
				beam,
				&workspace.object,
				renderer.Filament,
				camera_frame,
				workspace.water_time,
			); ok {
				hash := workspace_hash_u64(dynamic_stream.hash, u64(uintptr(item.mesh)))
				hash = workspace_hash_u64(hash, u64(uintptr(item.tex)))
				dynamic_stream.hash = workspace_hash_u64(hash, beam.mesh_revision)
				append(&dynamic_stream.items, item)
			}
		case .Trail:
			trail := cast(^classes.Trail)object
			if item, ok := classes.Trail_Draw_Item(
				trail,
				&workspace.object,
				renderer.Filament,
				workspace.water_time,
			); ok {
				hash := workspace_hash_u64(dynamic_stream.hash, u64(uintptr(item.mesh)))
				hash = workspace_hash_u64(hash, u64(uintptr(item.tex)))
				dynamic_stream.hash = workspace_hash_u64(hash, trail.mesh_revision)
				append(&dynamic_stream.items, item)
			}
		case .Rope:
			rope := cast(^classes.RopeConstraint)object
			if item, ok := classes.RopeConstraint_Draw_Item(
				rope,
				&workspace.object,
				renderer.Filament,
			); ok {
				fabric, _ := materials.Lookup(.Fabric)
				item.tex = fabric.texture
				hash := workspace_hash_u64(dynamic_stream.hash, u64(uintptr(item.mesh)))
				hash = workspace_hash_u64(hash, u64(uintptr(item.tex)))
				dynamic_stream.hash = workspace_hash_u64(hash, rope.mesh_revision)
				append(&dynamic_stream.items, item)
			}
		case .Part, .MeshPart:
			part := cast(^classes.Part)object
			is_meshpart := workspace_render_kind(object) == .MeshPart
			clear(&workspace.scratch_surfaces)
			entry := workspace_build_part(
				workspace,
				part,
				is_meshpart,
				renderer,
				params,
				&workspace.scratch_surfaces,
			)
			workspace_emit_entry(dynamic_stream, &entry, workspace.scratch_surfaces[:], params)
		case .Unclassified, .Other, .ViewportFrame:
		}
	}
}

workspace_emit_frame :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) {
	workspace_streams_reset(workspace)
	for _, stream in workspace.static_streams {
		for &entry in stream.entries {
			workspace_emit_entry(stream, &entry, stream.surfaces[:], params)
		}
	}
	workspace_emit_dynamic(workspace, renderer, params)
}

Workspace_Verify_Record :: struct {
	count: int,
	sum:   u64,
}


workspace_draw_item_hash :: proc(item: kineffi.KineFilamentDrawItem) -> u64 {
	hash := WORKSPACE_HASH_SEED
	hash = workspace_hash_u64(hash, u64(uintptr(item.shader)))
	hash = workspace_hash_u64(hash, u64(uintptr(item.mesh)))
	hash = workspace_hash_u64(hash, u64(uintptr(item.tex)))
	for value in item.transform {hash = workspace_hash_f32(hash, value)}
	for value in item.worldPosition {hash = workspace_hash_f64(hash, value)}
	hash = workspace_hash_f32(hash, item.r)
	hash = workspace_hash_f32(hash, item.g)
	hash = workspace_hash_f32(hash, item.b)
	hash = workspace_hash_f32(hash, item.param1)
	hash = workspace_hash_f32(hash, item.param2)
	hash = workspace_hash_f32(hash, item.param3)
	hash = workspace_hash_f32(hash, item.transmission)
	hash = workspace_hash_u64(hash, u64(item.materialKind))
	hash = workspace_hash_u64(hash, u64(item.flags))
	hash = workspace_hash_u64(hash, u64(item.reserved))
	return hash
}


workspace_draw_output_checksum :: proc(workspace: ^Workspace) -> Workspace_Verify_Record {
	result := Workspace_Verify_Record {
		count = len(workspace.dynamic_stream.items),
	}
	for item in workspace.dynamic_stream.items {
		result.sum += workspace_draw_item_hash(item)
	}
	for _, stream in workspace.static_streams {
		result.count += len(stream.items)
		for item in stream.items {result.sum += workspace_draw_item_hash(item)}
	}
	return result
}


workspace_verify_frame :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) {
	cached := workspace_draw_output_checksum(workspace)
	workspace_cache_update(workspace, renderer, params, true)
	workspace_emit_frame(workspace, renderer, params)
	fresh := workspace_draw_output_checksum(workspace)

	if cached.count != fresh.count || cached.sum != fresh.sum {
		fmt.eprintfln(
			"[Workspace] static draw cache diverged: cached %d items (%x), fresh %d items (%x)",
			cached.count,
			cached.sum,
			fresh.count,
			fresh.sum,
		)
		panic("Workspace static draw cache diverged from a fresh walk")
	}
}

workspace_clear_draw_items :: proc(workspace: ^Workspace, renderer: ^classes.Renderer_Object) {
	workspace.draw_frame += 1
	workspace_streams_reset(workspace)
	workspace_streams_submit(workspace, renderer != nil ? renderer.Filament : nil)
}

workspace_render :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	workspace := cast(^Workspace)object
	if ctx == nil || ctx.renderer == nil {return}
	ctx.renderer.RenderFilament = workspace.dimension == .D3 && workspace.enable_3d
	if !ctx.renderer.RenderFilament {return}

	tracy.ZoneNC("Workspace Render 3D", 0xB48EAD)
	z := profiling.Begin("Workspace Render 3D", 0xB48EAD)
	if ctx.renderer.Filament == nil {return}

	{
		tracy.ZoneNC("WS Mesh Setup", 0x9CDCFE)
		setup := profiling.Begin("WS Mesh Setup", 0x9CDCFE)
		materials.init(ctx.renderer)
	}

	{
		tc := tracy.ZoneNC("WS Collect Draw Items", 0xB48EAD)
		collect := profiling.Begin("WS Collect Draw Items", 0xB48EAD)

		workspace.draw_frame += 1

		params := Workspace_Draw_Params {
			dynamic_stream = &workspace.dynamic_stream,
			replicator     = cast(^ReplicatorService)Service_Get_Service(
				&workspace.service,
				"ReplicatorService",
			),
		}
		probe_center: [3]f32
		if kineffi.Kine_Filament_GetReflectionProbeRegion(
			ctx.renderer.Filament,
			&probe_center[0],
			&params.reflection_radius,
		) {
			params.reflection_center = {
				f64(probe_center[0]),
				f64(probe_center[1]),
				f64(probe_center[2]),
			}
		}
		frustum: Workspace_Frustum

		if camera := cast(^classes.Camera)ctx.renderer.ActiveCamera; camera != nil {
			params.eye = datatypes.Vector3{camera.CFrame.x, camera.CFrame.y, camera.CFrame.z}
			lighting := cast(^Lighting)Service_Get_Service(&workspace.service, "Lighting")
			if lighting != nil && lighting.sun_rays_distance > 0 {

				half := f64(lighting.sun_rays_distance) * 1.05
				direction := lighting_effective_sun_direction(lighting)
				params.sun_caster_center = datatypes.Vec3_Add(
					params.eye,
					datatypes.Vec3_Multiply(direction, 24),
				)
				params.sun_caster_radius = f32(
					math.sqrt(2 * half * half + (half + 25) * (half + 25)),
				)
			}
			if lighting != nil {params.rain_reach = lighting.rain_reach}
			if camera.CameraType == .FirstPerson {
				players := cast(^Players)Service_Get_Service(&workspace.service, "Players")
				if players != nil && players.local_player != nil {
					character := players.local_player.character
					if character != nil &&
					   !character.destroyed &&
					   camera.CameraSubject == &character.object {
						params.hidden_character = &character.object
					}
				}
			}

			if workspace.lod_distance > 0 {
				params.lod_distance_sq = workspace.lod_distance * workspace.lod_distance
				params.lod_mesh = workspace_part_mesh(workspace, ctx.renderer.Filament, .Block)
			}

			params.max_distance = workspace.max_draw_distance


			xr_active := VR_Service_Enabled(&workspace.service)
			if workspace.cull_parts && !xr_active {
				_, camera_far := classes.Camera_Clip_Planes(camera)
				far := f32(camera_far)
				if workspace.max_draw_distance > 0 && workspace.max_draw_distance < far {
					far = workspace.max_draw_distance
				}
				if built, ok := Workspace_Frustum_Build(camera, far); ok {
					frustum = built
					params.frustum = &frustum
				}
			}
		}

		workspace_set_3d_state(workspace.enable_3d, workspace)
		classes.Mesh_Watch_Poll()
		Scatter_Render(workspace, ctx.renderer, &params)
		if !workspace_cache_update(workspace, ctx.renderer, &params, false) {
			workspace_streams_reset(workspace)
			workspace_streams_submit(workspace, ctx.renderer.Filament)
			return
		}
		workspace_emit_frame(workspace, ctx.renderer, &params)
		if workspace_verify_cache() {workspace_verify_frame(workspace, ctx.renderer, &params)}
		item_count := Workspace_Draw_Item_Count(workspace)
		tracy.ZoneValue(tc, u64(item_count))

		ts := tracy.ZoneNC("WS Filament Submit", 0xC678DD)
		submit := profiling.Begin("WS Filament Submit", 0xC678DD)
		tracy.ZoneValue(ts, u64(item_count))
		workspace_streams_submit(workspace, ctx.renderer.Filament)
	}
}

workspace_physics :: proc(workspace: ^Workspace) -> ^Physics {
	object := Service_Get_Service(&workspace.service, "Physics")
	if object == nil {return nil}
	return cast(^Physics)object
}


Workspace_Finished_Replicating_Signal :: proc(workspace: ^Workspace) -> ^signals.Signal {
	if workspace == nil {return nil}
	if workspace.finished_replicating != nil {return workspace.finished_replicating}
	registry := workspace.signal_registry
	if registry == nil {return nil}
	L := registry.vm_state
	if L == nil || registry.signal_registry == nil {return nil}
	signal := signals.Create(registry.signal_registry)
	workspace.finished_replicating = signal
	return signal
}


Workspace_Fire_Finished_Replicating :: proc(L: ^vm.State, workspace: ^Workspace) {
	if workspace == nil || L == nil {return}
	signal := workspace.finished_replicating
	if signal == nil || signal.destroyed {return}
	if len(signal.listeners) == 0 && len(signal.waiters) == 0 {return}
	signals.Fire(L, signal, 0)
}


workspace_stream_error :: proc(L: ^vm.State, err: ^serializer.Error) -> i32 {
	message := serializer.Error_String(err^)
	owned := strings.clone(message, context.temp_allocator)
	delete(message)
	serializer.Error_Delete(err)
	return vm.RaiseError(L, owned)
}

workspace_stream_unload :: proc(L: ^vm.State, workspace: ^Workspace) -> i32 {
	if workspace.object.signal_registry == nil ||
	   workspace.object.signal_registry.mode == .Client {
		return vm.RaiseError(L, "only the server may unload world regions")
	}
	if vm.ThreadIsParallel(
		L,
	) {return vm.RaiseError(L, "region streaming is not allowed in parallel Luau")}
	region := classes.Object_From_Argument(L, 2)
	if region == nil ||
	   region.destroyed ||
	   !classes.Is_A(region, "Model") ||
	   region.parent != &workspace.object {
		return vm.RaiseError(L, "UnloadRegion expects a direct child Model of Workspace")
	}
	if region.name == "" {return vm.RaiseError(L, "region Model must have a name")}
	for existing in workspace.streamed_regions {
		if existing.name == region.name {return vm.RaiseError(L, "region already unloaded")}
	}
	data, err := serializer.Serialize(workspace.signal_registry, L, region, live_editables = true)
	if !serializer.Error_Is_None(err) {
		delete(data)
		return workspace_stream_error(L, &err)
	}
	if len(data) == 0 || len(data) > 128 * 1024 * 1024 {
		delete(data)
		return vm.RaiseError(L, "region snapshot must be between 1 byte and 128 MiB")
	}
	append(
		&workspace.streamed_regions,
		Workspace_Streamed_Region{name = strings.clone(region.name), payload = data},
	)
	classes.Destroy_Hierarchy(region)
	vm.PushBoolean(L, true)
	return 1
}

workspace_stream_load :: proc(L: ^vm.State, workspace: ^Workspace) -> i32 {
	if workspace.object.signal_registry == nil ||
	   workspace.object.signal_registry.mode == .Client {
		return vm.RaiseError(L, "only the server may load world regions")
	}
	if vm.ThreadIsParallel(
		L,
	) {return vm.RaiseError(L, "region streaming is not allowed in parallel Luau")}
	name := vm.ArgString(L, 2)
	index := -1
	for region, i in workspace.streamed_regions {
		if region.name == name {index = i; break}
	}
	if index < 0 {return vm.RaiseError(L, "no unloaded region with that name")}
	for child in workspace.object.children {
		if child != nil && !child.destroyed && child.name == name {
			return vm.RaiseError(L, "Workspace already has a child with that region name")
		}
	}
	region := &workspace.streamed_regions[index]

	model, err := serializer.Deserialize(
		workspace.signal_registry,
		L,
		nil,
		region.payload,
		fresh_unique_ids = true,
		live_editables = true,
	)
	if !serializer.Error_Is_None(err) {return workspace_stream_error(L, &err)}
	if model == nil || !classes.Is_A(model, "Model") {
		if model != nil {classes.Destroy_Hierarchy(model)}
		return vm.RaiseError(L, "region snapshot is not a Model")
	}
	classes.Set_Parent(model, &workspace.object)
	classes.Push_Object(L, model)
	delete(region.name)
	delete(region.payload)
	ordered_remove(&workspace.streamed_regions, index)
	return 1
}

workspace_stream_list :: proc(L: ^vm.State, workspace: ^Workspace) -> i32 {
	vm.NewTable(L, len(workspace.streamed_regions))
	for region, i in workspace.streamed_regions {
		vm.PushString(L, region.name)
		vm.SetArrayValue(L, -2, i + 1)
	}
	return 1
}

workspace_replicator :: proc(workspace: ^Workspace) -> ^ReplicatorService {
	if workspace == nil || workspace.data_model == nil {return nil}
	return(
		cast(^ReplicatorService)DataModel_Get_Service(
			cast(^DataModel)workspace.data_model,
			"ReplicatorService",
		) \
	)
}

workspace_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	workspace := cast(^Workspace)object
	switch key {
	case "Gravity":
		physics := workspace_physics(workspace)
		if physics == nil {return false}
		vm.PushNumber(L, f64(physics.gravity))
	case "CurrentCamera":
		classes.Push_Object(L, cast(^classes.Object)workspace.current_camera)
	case "Terrain":
		classes.Push_Object(L, Service_Get_Service(&workspace.service, "Terrain"))
	case "FluidForces":
		aerodynamics := cast(^Aerodynamics)Service_Get_Service(&workspace.service, "Aerodynamics")
		vm.PushBoolean(L, aerodynamics != nil && aerodynamics.enabled)
	case "SimulatePhysics", "AutoSimulate":
		vm.PushBoolean(L, workspace.simulate_physics)
	case "IsSimulating":
		vm.PushBoolean(L, Workspace_Simulates(workspace))
	case "StreamingEnabled", "StreamingTargetRadius", "StreamingMinRadius":
		replicator := workspace_replicator(workspace)
		if replicator == nil {return false}
		switch key {
		case "StreamingEnabled":
			vm.PushBoolean(L, replicator.streaming_enabled)
		case "StreamingTargetRadius":
			vm.PushNumber(L, f64(replicator.relevancy_distance))
		case:
			vm.PushNumber(L, f64(replicator.streaming_min_radius))
		}
	case "Dimension":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(L, enum_registry, "Dimension", i64(workspace.dimension))
	case "Enable3dRendering":
		vm.PushBoolean(L, workspace.enable_3d)
	case "GlobalWind":
		datatypes.Push_Vector3(L, workspace.global_wind)
	case "FallenPartsDestroyHeight":
		vm.PushNumber(L, f64(workspace.fallen_parts_destroy_height))
	case "FallHeightEnabled":
		vm.PushBoolean(L, workspace.fall_height_enabled)
	case "DistributedGameTime":
		vm.PushNumber(L, workspace.distributed_game_time)
	case "RenderCulling":
		vm.PushBoolean(L, workspace.cull_parts)
	case "MaxDrawDistance":
		vm.PushNumber(L, f64(workspace.max_draw_distance))
	case "LODDistance":
		vm.PushNumber(L, f64(workspace.lod_distance))
	case "FinishedReplicating":
		signal := Workspace_Finished_Replicating_Signal(workspace)
		if signal == nil {return false}
		signals.Push(L, signal)
	case "Raycast",
	     "FindPartOnRayWithIgnoreList",
	     "FindPartOnRay",
	     "GetPartBoundsInBox",
	     "GetPartBoundsInRadius",
	     "GetPartsInPart",
	     "GetNumAwakeParts",
	     "GetPhysicsThrottling",
	     "GetRealPhysicsFPS",
	     "Disable3D",
	     "Enable3D",
	     "PGSIsEnabled",
	     "UnloadRegion",
	     "LoadRegion",
	     "GetUnloadedRegions",
	     "ConfigureCellStreaming",
	     "RegisterWorldCell",
	     "SetCellStreamingFocus",
	     "GetCellStreamingStats",
	     "GetWorldCells",
	     "RetryWorldCell",
	     "UnregisterWorldCell",
	     "ConfigureRewind",
	     "GetHistoricalTransform",
	     "RaycastRewind",
	     "GetRewindStats",
	     "GetRewindTime",
	     "CreateInputReplay",
	     "PushReplayInput",
	     "ReconcileInputReplay",
	     "GetInputReplayState",
	     "DestroyInputReplay":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

workspace_render_state :: proc(object: ^classes.Object, key: string) -> ([3]f64, bool) {
	return {}, false
}

workspace_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	workspace := cast(^Workspace)object
	switch key {
	case "Gravity":
		physics := workspace_physics(workspace)
		if physics == nil {return false}
		Physics_Set_Gravity(physics, f32(vm.ArgNumber(L, value_index)))
	case "StreamingEnabled", "StreamingTargetRadius", "StreamingMinRadius":
		replicator := workspace_replicator(workspace)
		if replicator == nil {return false}
		switch key {
		case "StreamingEnabled":
			replicator.streaming_enabled = vm.ArgBoolean(L, value_index)
		case:
			radius := vm.ArgNumber(L, value_index)
			if radius < 0 || radius > 1000000 {
				_ = vm.RaiseError(L, fmt.tprintf("%s must be between 0 and 1000000", key))
				return true
			}
			if key ==
			   "StreamingTargetRadius" {replicator.relevancy_distance = f32(radius)} else {replicator.streaming_min_radius = f32(radius)}
		}
	case "CurrentCamera":
		camera := classes.object_from_argument(L, value_index)
		if camera == nil || !classes.Is_A(camera, "Camera") {return false}
		workspace.current_camera = cast(^classes.Camera)camera
		registry := cast(^DataModel)workspace.data_model
		if registry != nil && registry.registry.classes.renderer != nil {
			registry.registry.classes.renderer.ActiveCamera = camera
		}
	case "FluidForces":
		aerodynamics := cast(^Aerodynamics)Service_Get_Service(&workspace.service, "Aerodynamics")
		if aerodynamics != nil {
			aerodynamics.enabled = vm.ArgBoolean(L, value_index)
		}
	case "SimulatePhysics", "AutoSimulate":
		simulate := vm.ArgBoolean(L, value_index)
		if workspace.simulate_physics && !simulate {
			if descriptor := classes.Find_Class(workspace.signal_registry, "Cloth");
			   descriptor != nil {
				for object in descriptor.instances {
					cloth := cast(^classes.Cloth)object
					if cloth.pose_source == .Simulation {cloth.pose_source = .Preview}
				}
			}
		}
		workspace.simulate_physics = simulate
	case "Enable3dRendering":
		workspace.enable_3d = vm.ArgBoolean(L, value_index)
	case "Dimension":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "Dimension")
		workspace.dimension = enums.Dimension(item.value)
	case "GlobalWind":
		wind := datatypes.Arg_Vector3(L, value_index)
		if !physics_finite_f32(f32(wind.x)) ||
		   !physics_finite_f32(f32(wind.y)) ||
		   !physics_finite_f32(f32(wind.z)) {
			_ = vm.RaiseError(L, "Workspace.GlobalWind must be finite")
			return true
		}
		workspace.global_wind = wind
	case "FallenPartsDestroyHeight":
		workspace.fallen_parts_destroy_height = clamp(
			f32(vm.ArgNumber(L, value_index)),
			-50_000,
			50_000,
		)
	case "FallHeightEnabled":
		workspace.fall_height_enabled = vm.ArgBoolean(L, value_index)
	case "RenderCulling":
		workspace.cull_parts = vm.ArgBoolean(L, value_index)
	case "MaxDrawDistance":
		workspace.max_draw_distance = max(0, f32(vm.ArgNumber(L, value_index)))
	case "LODDistance":
		workspace.lod_distance = max(0, f32(vm.ArgNumber(L, value_index)))
	case:
		return false
	}
	return true
}

workspace_native_raycast :: proc "contextless" (ctx: ^classes.Class_Export_Context) -> i32 {
	context = tracy.DefaultContext()
	count, _ := workspace_namecall(ctx.L, ctx.object, ctx.datatypes, ctx.enums, "Raycast")
	return count
}

workspace_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	workspace := cast(^Workspace)object
	if count, handled := Replication_Replay_Namecall(&workspace.input_replays, L, method);
	   handled {return count, true}

	if count, handled := World_Cells_Namecall(workspace, L, datatype_registry, method);
	   handled {return count, true}
	switch method {
	case "ConfigureRewind",
	     "GetHistoricalTransform",
	     "RaycastRewind",
	     "GetRewindStats",
	     "GetRewindTime":
		replicator := cast(^ReplicatorService)Service_Get_Service(
			&workspace.service,
			"ReplicatorService",
		)
		return Replication_Rewind_Namecall(
			&workspace.rewind,
			replicator,
			L,
			datatype_registry,
			method,
		)
	}

	physics: ^Physics
	if vm.ThreadIsParallel(L) {
		if model := workspace.service.data_model; model != nil {
			if descriptor := Find_Service(model.registry, "Physics"); descriptor != nil {
				physics = cast(^Physics)descriptor.object
			}
		}
	} else {
		physics = workspace_physics(workspace)
	}
	switch method {
	case "UnloadRegion":
		return workspace_stream_unload(L, workspace), true
	case "LoadRegion":
		return workspace_stream_load(L, workspace), true
	case "GetUnloadedRegions":
		return workspace_stream_list(L, workspace), true
	case "FindPartOnRayWithIgnoreList", "FindPartOnRay":
		if datatype_registry ==
		   nil {return vm.RaiseError(L, "datatype registry is unavailable"), true}
		ray := datatypes.Arg_Ray(L, 2, datatype_registry)
		params := datatypes.RaycastParams_New()
		params.LegacyFilterSet = true
		params.FilterType = .Exclude
		if method == "FindPartOnRayWithIgnoreList" && vm.IsTable(L, 3) {
			if !datatypes.read_instance_references(L, 3, &params.FilterDescendantsInstances) {
				return vm.RaiseError(L, "invalid ignore list for FindPartOnRayWithIgnoreList"),
					true
			}
		} else if method == "FindPartOnRay" && !vm.IsNoneOrNil(L, 3) {
			binding := vm.UserdataBindingOf(L, 3)
			if binding != nil && binding.name == "Instance" {
				append(
					&params.FilterDescendantsInstances,
					datatypes.Raycast_Instance_Reference {
						object = vm.UserdataValue(L, 3),
						lua_ref = vm.RetainValue(L, 3),
					},
				)
			}
		}
		defer datatypes.release_instance_references(L, &params.FilterDescendantsInstances)
		params.IgnoreWater = vm.ArgOptionalBoolean(L, 5, false)
		end_position := datatypes.Vec3_Add(ray.Origin, ray.Direction)
		if physics == nil {
			vm.PushNil(L)
			datatypes.Push_Vector3(L, end_position)
			datatypes.Push_Vector3(L, datatypes.Vector3{})
			vm.PushNil(L)
			return 4, true
		}
		result, hit := Physics_Raycast(
			physics,
			object,
			ray.Origin,
			ray.Direction,
			&params,
			synchronize = !vm.ThreadIsParallel(L),
		)
		if !hit {
			vm.PushNil(L)
			datatypes.Push_Vector3(L, end_position)
			datatypes.Push_Vector3(L, datatypes.Vector3{})
			vm.PushNil(L)
			return 4, true
		}
		if result.ObjectRef == nil {
			vm.PushNil(L)
		} else {
			classes.Push_Object(L, cast(^classes.Object)result.ObjectRef)
		}
		datatypes.Push_Vector3(L, result.Position)
		datatypes.Push_Vector3(L, result.Normal)
		_ = enums.Push_Item_By_Value(L, enum_registry, "Material", i64(result.Material))
		return 4, true
	case "Raycast":
		if datatype_registry ==
		   nil {return vm.RaiseError(L, "datatype registry is unavailable"), true}
		x, y, z := vm.ArgVector3(L, 2)
		dx, dy, dz := vm.ArgVector3(L, 3)
		params: ^datatypes.RaycastParams
		if !vm.IsNoneOrNil(L, 4) {params = datatypes.Arg_RaycastParams(L, 4, datatype_registry)}
		if physics == nil {
			vm.PushNil(L)
			return 1, true
		}
		result, hit := Physics_Raycast(
			physics,
			object,
			datatypes.Vector3{x, y, z},
			datatypes.Vector3{dx, dy, dz},
			params,
			synchronize = !vm.ThreadIsParallel(L),
		)
		if !hit {vm.PushNil(L)} else {datatypes.Push_RaycastResult(L, datatype_registry, result)}
		return 1, true
	case "GetPartBoundsInBox", "GetPartBoundsInRadius":
		return workspace_get_part_bounds(
				L,
				object,
				datatype_registry,
				method == "GetPartBoundsInBox",
			),
			true
	case "GetPartsInPart":
		return workspace_get_parts_in_part(L, object, physics, datatype_registry), true
	case "JoinToOutsiders", "UnjoinFromOutsiders":
		return workspace_update_outsider_welds(
				L,
				object,
				physics,
				enum_registry,
				method == "JoinToOutsiders",
			),
			true
	case "Disable3D":
		workspace.enable_3d = false
		return 1, true
	case "Enable3D":
		workspace.enable_3d = true
		return 1, true
	case "GetNumAwakeParts":
		vm.PushNumber(L, f64(Physics_Get_Num_Awake_Parts(physics)))
		return 1, true
	case "Dimension":
		if enum_registry == nil {return 0, false}
		_ = enums.Push_Item_By_Value(L, enum_registry, "Dimension", i64(workspace.dimension))
	case "GetPhysicsThrottling":
		vm.PushNumber(L, 0)
		return 1, true
	case "GetRealPhysicsFPS":
		vm.PushNumber(L, 60)
		return 1, true
	case "PGSIsEnabled":
		vm.PushBoolean(L, true)
		return 1, true
	case "GetWindowDimensions":
		width, height: i32
		if workspace.data_model != nil && workspace.data_model.registry != nil {
			r := workspace.data_model.registry.classes.renderer
			if r != nil && r.Window != nil {
				_ = platform.GetWindowSizeInPixels(r.Window, &width, &height)
			}
		}
		vec2 := datatypes.Vector2 {
			max(f32(width) - platform.UI_Safe_Left - platform.UI_Safe_Right, 0) /
			platform.UI_Scale,
			max(f32(height) - platform.UI_Safe_Top - platform.UI_Safe_Bottom, 0) /
			platform.UI_Scale,
		}
		datatypes.Push_Vector2(L, datatype_registry, vec2)
		return 1, true
	}
	return 0, false
}

workspace_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "Terrain":
		workspace := cast(^Workspace)object
		if model := workspace.service.data_model; model != nil {
			if descriptor := Find_Service(model.registry, "Terrain");
			   descriptor != nil && Service_Access_Allowed(L, descriptor) {
				classes.Push_Object(L, descriptor.object)
				return true
			}
		}
		vm.PushNil(L)
		return true
	case "Gravity",
	     "CurrentCamera",
	     "SimulatePhysics",
	     "AutoSimulate",
	     "IsSimulating",
	     "GlobalWind",
	     "Dimension",
	     "DistributedGameTime",
	     "Enable3dRendering",
	     "FallenPartsDestroyHeight",
	     "FallHeightEnabled",
	     "RenderCulling",
	     "MaxDrawDistance",
	     "LODDistance",
	     "Raycast",
	     "GetPartBoundsInBox",
	     "GetPartBoundsInRadius",
	     "GetPartsInPart":
		return workspace_get(L, object, d, e, key)
	}
	return false
}

workspace_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "Raycast", "GetPartBoundsInBox", "GetPartBoundsInRadius", "GetPartsInPart":
		return workspace_namecall(L, object, d, e, method)
	}
	return 0, false
}

workspace_existing_service :: proc(workspace: ^Workspace, name: string) -> ^classes.Object {
	if workspace == nil ||
	   workspace.data_model == nil ||
	   workspace.data_model.registry == nil {return nil}
	descriptor := Find_Service(workspace.data_model.registry, name)
	if descriptor == nil {return nil}
	return descriptor.object
}

workspace_update :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	workspace := cast(^Workspace)object
	if ctx == nil {return}
	if ctx.renderer == nil ||
	   ctx.renderer.Filament == nil ||
	   !workspace.enable_3d ||
	   workspace.dimension != .D3 {
		terrain := cast(^Terrain)workspace_existing_service(workspace, "Terrain")
		if terrain != nil {Terrain_Process_Background(terrain)}
		Scatter_Step(workspace, ctx.renderer)
	}
	World_Cells_Step(workspace, ctx.L)
	if workspace.rewind.enabled {
		replicator := cast(^ReplicatorService)workspace_existing_service(
			workspace,
			"ReplicatorService",
		)
		if replicator !=
		   nil {Replication_Rewind_Capture(&workspace.rewind, replicator, f64(replicator.clock))}
	}
}

workspace_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	workspace := cast(^Workspace)object

	World_Cells_Destroy(workspace)
	Replication_Rewind_Destroy(&workspace.rewind)
	Replication_Replay_Destroy_All(&workspace.input_replays)

	materials.shutdown(renderer)

	if renderer != nil && renderer.Filament != nil {
		meshes := [?]^kineffi.KineFilamentMesh {
			workspace.cube_mesh,
			workspace.surface_mesh,
			workspace.sphere_mesh,
			workspace.cylinder_mesh,
			workspace.cone_mesh,
			workspace.torus_mesh,
			workspace.pyramid_mesh,
			workspace.truss_mesh,
			workspace.wedge_mesh,
			workspace.triangle_wedge_mesh,
			workspace.corner_wedge_mesh,
			workspace.capsule_mesh,
			workspace.water_grid_mesh,
		}
		for texture in workspace.surface_textures {
			if texture != nil {kineffi.Kine_Filament_DestroyTex(renderer.Filament, texture)}
		}
		for mesh in meshes {
			if mesh != nil {kineffi.Kine_Filament_DestroyMesh(renderer.Filament, mesh)}
		}
	}
	workspace_streams_destroy(workspace)
	for region in workspace.streamed_regions {
		delete(region.name)
		delete(region.payload)
	}
	delete(workspace.streamed_regions)
	classes.Object_Destroy(object)
	free(workspace)
}

Register_Workspace_Class :: proc(registry: ^classes.Registry) {
	classes.ViewportFrame_MeshPart_Provider = workspace_meshpart_mesh
	classes.ScatterModel_Runtime_Release = scatter_runtime_release
	classes.ScatterModel_Fill_Area = scatter_fill_area
	classes.Highlight_Part_Mesh_Provider = proc(
		data_model: rawptr,
		ctx: ^kineffi.KineFilamentContext,
		shape: enums.PartType,
	) -> ^kineffi.KineFilamentMesh {
		workspace := cast(^Workspace)DataModel_Get_Service(cast(^DataModel)data_model, "Workspace")
		if workspace == nil {return nil}
		return workspace_part_mesh(workspace, ctx, shape)
	}
	classes.Register_Class(
		registry,
		&Workspace_Class,
		workspace_construct,
		workspace_destroy,
		creatable = false,
		get = workspace_get,
		set = workspace_set,
		render_state = workspace_render_state,
		namecall = workspace_namecall,
		_step = workspace_update,
		_step_phase = .Update,
		parallel_get = workspace_parallel_get,
		parallel_namecall = workspace_parallel_namecall,
		properties = []string {
			"CurrentCamera",
			"Gravity",
			"SimulatePhysics",
			"StreamingEnabled",
			"StreamingTargetRadius",
			"StreamingMinRadius",
			"GlobalWind",
			"FallenPartsDestroyHeight",
			"FallHeightEnabled",
			"DistributedGameTime",
			"FluidForces",
			"Dimension",
			"RenderCulling",
			"MaxDrawDistance",
			"Enable3dRendering",
			"LODDistance",
			"FinishedReplicating",
		},
		methods = []string {
			"Raycast",
			"FindPartOnRayWithIgnoreList",
			"FindPartOnRay",
			"GetPartBoundsInBox",
			"GetPartBoundsInRadius",
			"GetPartsInPart",
			"JoinToOutsiders",
			"UnjoinFromOutsiders",
			"GetNumAwakeParts",
			"GetPhysicsThrottling",
			"Disable3D",
			"Enable3D",
			"GetRealPhysicsFPS",
			"PGSIsEnabled",
			"UnloadRegion",
			"LoadRegion",
			"GetUnloadedRegions",
			"ConfigureCellStreaming",
			"RegisterWorldCell",
			"SetCellStreamingFocus",
			"GetCellStreamingStats",
			"GetWorldCells",
			"RetryWorldCell",
			"UnregisterWorldCell",
			"ConfigureRewind",
			"GetHistoricalTransform",
			"RaycastRewind",
			"GetRewindStats",
			"GetRewindTime",
			"CreateInputReplay",
			"PushReplayInput",
			"ReconcileInputReplay",
			"GetInputReplayState",
			"DestroyInputReplay",
		},
		events = []string{"FinishedReplicating"},
		exports = []classes.Class_Export{{name = "Raycast", handler = workspace_native_raycast}},
	)
}
