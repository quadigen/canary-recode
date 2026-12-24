package classes


import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import platform "../platform"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"

Highlight_Class := Class_Info {
	name   = "Highlight",
	parent = &Instance_Class,
}


Highlight_Part_Mesh_Provider: proc(
	data_model: rawptr,
	ctx: ^kineffi.KineFilamentContext,
	shape: enums.PartType,
) -> ^kineffi.KineFilamentMesh

Highlight :: struct {
	using object:         Object,
	adornee:              ^Object,
	depth_mode:           enums.HighlightDepthMode,
	enabled:              bool,
	fill_color:           datatypes.Color3,
	fill_transparency:    f64,
	outline_color:        datatypes.Color3,
	outline_transparency: f64,
	line_thickness:       f32,
	meshes:               [11]^kineffi.KineFilamentMesh,
	mesh_context:         ^kineffi.KineFilamentContext,
}

highlight_shape_glb :: proc(shape: enums.PartType) -> (data: string, ok: bool) {
	switch shape {
	case .Ball:
		return #load("../assets/shapes/Ball.glb"), true
	case .Block:
		return #load("../assets/shapes/Block.glb"), true
	case .Cylinder:
		return #load("../assets/shapes/Cylinder.glb"), true
	case .Wedge:
		return #load("../assets/shapes/Wedge.glb"), true
	case .CornerWedge:
		return #load("../assets/shapes/Corner Wedge.glb"), true
	case .Cone:
		return #load("../assets/shapes/Cone.glb"), true
	case .Pyramid:
		return #load("../assets/shapes/Pyramid.glb"), true
	case .Truss:
		return #load("../assets/shapes/Truss.glb"), true
	case .Torus:
		return #load("../assets/shapes/Torus.glb"), true
	case .TriangleWedge:
		return #load("../assets/shapes/Triangle Wedge.glb"), true
	case .Capsule:
		return #load("../assets/shapes/Capsule.glb"), true
	}
	return "", false
}

highlight_destroy_meshes :: proc(highlight: ^Highlight) {
	if highlight.mesh_context != nil {
		for mesh in highlight.meshes {
			if mesh != nil {
				kineffi.Kine_Filament_DestroyMesh(highlight.mesh_context, mesh)
			}
		}
	}
	highlight.meshes = {}
	highlight.mesh_context = nil
}

highlight_shape_mesh :: proc(
	highlight: ^Highlight,
	ctx: ^kineffi.KineFilamentContext,
	shape: enums.PartType,
) -> ^kineffi.KineFilamentMesh {
	if ctx == nil {
		return nil
	}

	slot := i32(shape)
	if slot < 0 || slot >= len(highlight.meshes) {
		return nil
	}

	if highlight.mesh_context != ctx {


		highlight.meshes = {}
		highlight.mesh_context = ctx
	}

	if highlight.meshes[slot] != nil {
		return highlight.meshes[slot]
	}

	tracy.ZoneNC("Highlight Primitive Mesh Load", 0xB48EAD)
	data, ok := highlight_shape_glb(shape)
	if !ok {
		highlight.meshes[slot] = kineffi.Kine_Filament_CreateMesh(ctx, kineffi.KINE_MESH_CUBE)
		return highlight.meshes[slot]
	}

	highlight.meshes[slot] = kineffi.Kine_Filament_CreateMeshFromMemory(
		ctx,
		raw_data(data),
		uintptr(len(data)),
		"glb",
	)
	kineffi.Kine_Filament_SetUseImportedMaterials(ctx, highlight.meshes[slot], false)
	return highlight.meshes[slot]
}

Highlight_Init :: proc() -> Highlight {
	return Highlight {
		object = Object_Init(&Highlight_Class, "Highlight"),
		depth_mode = .AlwaysOnTop,
		enabled = true,
		fill_color = datatypes.Color3{R = 255.0 / 255.0, G = 100.0 / 255.0, B = 50.0 / 255.0},
		fill_transparency = 0.5,
		outline_color = datatypes.Color3{1, 1, 1},
		outline_transparency = 0,
		line_thickness = 0.05,
	}
}

highlight_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	highlight := new(Highlight)
	highlight^ = Highlight_Init()
	return &highlight.object
}

highlight_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	highlight := cast(^Highlight)object
	highlight_destroy_meshes(highlight)
	Object_Destroy(object)
	free(highlight)
}

highlight_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Highlight)source
	dst := cast(^Highlight)destination
	if src == nil || dst == nil {
		return
	}
	dst.adornee = src.adornee
	dst.depth_mode = src.depth_mode
	dst.enabled = src.enabled
	dst.fill_color = src.fill_color
	dst.fill_transparency = src.fill_transparency
	dst.outline_color = src.outline_color
	dst.outline_transparency = src.outline_transparency
	dst.line_thickness = src.line_thickness
}

highlight_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	highlight := cast(^Highlight)object

	switch key {
	case "Adornee":
		Push_Object(L, highlight.adornee)
	case "DepthMode":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"HighlightDepthMode",
			i64(highlight.depth_mode),
		)
	case "Enabled":
		vm.PushBoolean(L, highlight.enabled)
	case "FillColor":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, highlight.fill_color)
	case "FillTransparency":
		vm.PushNumber(L, highlight.fill_transparency)
	case "OutlineColor":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, highlight.outline_color)
	case "OutlineTransparency":
		vm.PushNumber(L, highlight.outline_transparency)
	case:
		return false
	}

	return true
}

highlight_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	highlight := cast(^Highlight)object

	switch key {
	case "Adornee":
		if vm.IsNil(L, value_index) {
			highlight.adornee = nil
			return true
		}
		adornee := object_from_argument(L, value_index)
		if adornee == nil {
			_ = vm.RaiseError(L, "Adornee must be an Instance or nil")
			return true
		}
		highlight.adornee = adornee
	case "DepthMode":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "HighlightDepthMode")
		highlight.depth_mode = enums.HighlightDepthMode(item.value)
	case "Enabled":
		highlight.enabled = vm.ArgBoolean(L, value_index)
	case "FillColor":
		if datatype_registry == nil {return false}
		highlight.fill_color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "FillTransparency":
		highlight.fill_transparency = vm.ArgNumber(L, value_index)
	case "OutlineColor":
		if datatype_registry == nil {return false}
		highlight.outline_color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "OutlineTransparency":
		highlight.outline_transparency = vm.ArgNumber(L, value_index)
	case:
		return false
	}

	return true
}


HIGHLIGHT_OUTLINE_PIXELS :: f32(4.0)


HIGHLIGHT_FIELD_OF_VIEW_DEGREES :: f32(60.0)


HIGHLIGHT_FALLBACK_DISTANCE :: f32(40.0)

highlight_world_per_pixel :: proc(distance: f32, viewport_height: i32) -> f32 {
	if viewport_height <= 0 {
		return 0
	}
	half_fov := math.tan(f64(HIGHLIGHT_FIELD_OF_VIEW_DEGREES) * 0.5 * math.PI / 180.0)
	return 2.0 * distance * f32(half_fov) / f32(viewport_height)
}


highlight_depth_bias :: proc(world_per_pixel: f32) -> f32 {
	bias := world_per_pixel * 0.5
	if bias < 1.0 / 4096.0 {
		bias = 1.0 / 4096.0
	}
	return bias
}

highlight_camera_position :: proc(
	ctx: ^Class_Step_Context,
) -> (
	position: datatypes.Vector3,
	ok: bool,
) {
	if ctx == nil || ctx.renderer == nil || ctx.renderer.ActiveCamera == nil {
		return datatypes.Vector3{}, false
	}
	camera := cast(^Camera)ctx.renderer.ActiveCamera
	if camera == nil {
		return datatypes.Vector3{}, false
	}
	return datatypes.CFrame_Position(camera.CFrame), true
}

highlight_part_mesh :: proc(
	highlight: ^Highlight,
	part: ^Part,
	ctx: ^kineffi.KineFilamentContext,
	data_model: rawptr,
) -> ^kineffi.KineFilamentMesh {
	if Is_A_Class(&part.object, &MeshPart_Class) {


		mesh_part := cast(^MeshPart)part
		if mesh_part.native_mesh != nil && mesh_part.native_context == ctx {
			return mesh_part.native_mesh
		}
	}

	if part.shape != .Cylinder && Highlight_Part_Mesh_Provider != nil {
		if mesh := Highlight_Part_Mesh_Provider(data_model, ctx, part.shape); mesh != nil {
			return mesh
		}
	}
	return highlight_shape_mesh(highlight, ctx, part.shape)
}

highlight_transform :: proc(part: ^Part) -> [16]f32 {
	cframe := part.cframe


	render_size := datatypes.Vector3{part.size.x * 0.5, part.size.y * 0.5, part.size.z * 0.5}

	return [16]f32 {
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
	}
}


highlight_append_part_items :: proc(
	highlight: ^Highlight,
	part: ^Part,
	mesh: ^kineffi.KineFilamentMesh,
	ctx: ^Class_Step_Context,
	camera_position: datatypes.Vector3,
	have_camera: bool,
	items: ^[dynamic]kineffi.KineFilamentDrawItem,
) {
	delta := datatypes.Vector3 {
		x = part.cframe.x - camera_position.x,
		y = part.cframe.y - camera_position.y,
		z = part.cframe.z - camera_position.z,
	}
	distance := datatypes.Vec3_Magnitude(delta)
	if !have_camera {


		distance = f64(HIGHLIGHT_FALLBACK_DISTANCE)
	}

	world_per_pixel := highlight_world_per_pixel(f32(distance), ctx.viewport_height)

	transform := highlight_transform(part)


	if highlight.outline_transparency < 1.0 &&
	   Is_A_Class(&highlight.object, &SelectionBox_Class) {
		selection_box_append_edges(
			highlight,
			part,
			highlight_shape_mesh(highlight, ctx.renderer.Filament, .Block),
			highlight_depth_bias(world_per_pixel),
			items,
		)
	} else if highlight.outline_transparency < 1.0 {
		outline_width := HIGHLIGHT_OUTLINE_PIXELS * platform.Pixel_Density * world_per_pixel
		outline_kind := i32(kineffi.KINE_MAT_HIGHLIGHT_OUTLINE)
		if highlight.depth_mode == .AlwaysOnTop {
			outline_kind = kineffi.KINE_MAT_HIGHLIGHT_OUTLINE_TOP
		}
		append(
			items,
			kineffi.KineFilamentDrawItem {
				mesh = mesh,
				transform = transform,
				flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
				worldPosition = {part.cframe.x, part.cframe.y, part.cframe.z},
				r = highlight.outline_color.R,
				g = highlight.outline_color.G,
				b = highlight.outline_color.B,
				param1 = max(outline_width, f32(1.0 / 4096.0)),
				transmission = f32(1.0 - highlight.outline_transparency),
				materialKind = outline_kind,
			},
		)
	}

	if highlight.fill_transparency < 1.0 {
		fill_kind := i32(kineffi.KINE_MAT_HIGHLIGHT_FILL)
		if highlight.depth_mode == .AlwaysOnTop {
			fill_kind = kineffi.KINE_MAT_HIGHLIGHT_FILL_TOP
		}
		append(
			items,
			kineffi.KineFilamentDrawItem {
				mesh = mesh,
				transform = transform,
				flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
				worldPosition = {part.cframe.x, part.cframe.y, part.cframe.z},
				r = highlight.fill_color.R,
				g = highlight.fill_color.G,
				b = highlight.fill_color.B,
				param1 = highlight_depth_bias(world_per_pixel),
				transmission = f32(1.0 - highlight.fill_transparency),
				materialKind = fill_kind,
			},
		)
	}
}

highlight_append_part :: proc(
	highlight: ^Highlight,
	root: ^Object,
	ctx: ^Class_Step_Context,
	camera_position: datatypes.Vector3,
	have_camera: bool,
	items: ^[dynamic]kineffi.KineFilamentDrawItem,
) {


	if highlight.fill_transparency >= 1.0 && highlight.outline_transparency >= 1.0 {
		return
	}

	if Is_A_Class(root, &Part_Class) {
		part := cast(^Part)root
		mesh := highlight_part_mesh(highlight, part, ctx.renderer.Filament, ctx.data_model)
		if mesh != nil {
			highlight_append_part_items(
				highlight,
				part,
				mesh,
				ctx,
				camera_position,
				have_camera,
				items,
			)
		}
	}

	for child in root.children {
		if child == nil || child.destroyed || Is_A_Class(child, &ViewportFrame_Class) {
			continue
		}
		highlight_append_part(highlight, child, ctx, camera_position, have_camera, items)
	}
}


highlight_collect :: proc(
	highlight: ^Highlight,
	ctx: ^Class_Step_Context,
	items: ^[dynamic]kineffi.KineFilamentDrawItem,
) {
	if !highlight.enabled {
		return
	}
	if highlight.fill_transparency >= 1.0 && highlight.outline_transparency >= 1.0 {
		return
	}

	adornee := highlight.adornee
	if adornee == nil {
		adornee = highlight.object.parent
	}
	if adornee == nil || adornee.destroyed || render_3d_viewport_ancestor(adornee) {
		return
	}

	tracy.ZoneNC("Render Highlight", 0xB48EAD)
	camera_position, have_camera := highlight_camera_position(ctx)
	highlight_append_part(highlight, adornee, ctx, camera_position, have_camera, items)
}

highlight_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	highlight := cast(^Highlight)object
	if highlight == nil || ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {
		return
	}

	items: [dynamic]kineffi.KineFilamentDrawItem
	defer delete(items)
	highlight_collect(highlight, ctx, &items)
	if len(items) > 0 {
		kineffi.Kine_Filament_DrawMeshList(ctx.renderer.Filament, raw_data(items), u32(len(items)))
	}
}

Register_Highlight :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Highlight_Class,
		highlight_construct,
		highlight_destroy,
		get = highlight_get,
		set = highlight_set,
		clone = highlight_clone,
		_step = highlight_step,
		_step_phase = .Render_3D,
		properties = []string {
			"Adornee",
			"DepthMode",
			"Enabled",
			"FillColor",
			"FillTransparency",
			"OutlineColor",
			"OutlineTransparency",
		},
	)
}
