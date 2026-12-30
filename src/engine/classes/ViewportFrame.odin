package classes


import kineffi "../bindings"

import datatypes "../datatypes"

import enums "../enum"

import guilib "../gui"

import materials "../material"

import sdl3 "../platform"

import vm "../vm"

import "core:math"


ViewportFrame_Class := Class_Info {
	name   = "ViewportFrame",
	parent = &GuiObject_Class,
}

ViewportFrame_MeshPart_Provider: proc(
	part: ^MeshPart,
	ctx: ^kineffi.KineFilamentContext,
) -> ^kineffi.KineFilamentMesh


ViewportFrame_Max_Updates_Per_Frame :: 4
ViewportFrame_Max_Checks_Per_Frame :: 12
ViewportFrame_Max_Pixels_Per_Frame :: 2 * 1024 * 1024
ViewportFrame_Hidden_Release_Seconds :: f32(1.5)
ViewportFrame_Static_Refresh_Seconds :: f32(1.0)
viewport_frame_scheduler_cursor: int

ViewportFrame :: struct {
	using gui_object:         GuiObject,
	current_camera:           ^Camera,
	ambient:                  datatypes.Color3,
	light_color:              datatypes.Color3,
	light_direction:          datatypes.Vector3,
	image_color:              datatypes.Color3,
	image_transparency:       f32,
	resolution_scale:         f32,
	update_rate:              f32,
	shadows, post_processing: bool,
	use_world_skybox:         bool,
	elapsed:                  f32,
	animation_time:           f64,
	adaptive_quality:         bool,
	continuous_update:        bool,
	hidden_elapsed:           f32,
	idle_elapsed:             f32,
	visible_this_frame:       bool,
	has_presented:            bool,
	last_submission_hash:     u64,
	native:                   ^kineffi.KineFilamentViewport,
	items:                    [dynamic]kineffi.KineFilamentDrawItem,
}


ViewportFrame_Init :: proc() -> ViewportFrame {

	gui := GuiObject_Init()

	gui.object.class = &ViewportFrame_Class

	gui.clips_descendants = true

	return ViewportFrame {
		gui_object = gui,
		ambient = {0.5, 0.5, 0.5},
		light_color = {1, 1, 1},
		light_direction = {-1, -1, -1},
		image_color = {1, 1, 1},
		resolution_scale = 1,
		update_rate = 60,
		elapsed = 10,
		adaptive_quality = true,
		shadows = true,
		post_processing = true,
		use_world_skybox = false,
	}

}

viewport_frame_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {

	frame := new(ViewportFrame)

	frame^ = ViewportFrame_Init()

	frame.name = "ViewportFrame"

	return &frame.object

}

viewport_frame_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {

	frame := cast(^ViewportFrame)object

	if frame.native != nil {kineffi.Kine_Filament_Viewport_Destroy(frame.native)}

	delete(frame.items)

	GuiObject_Free_Signals(&frame.gui_object)

	Object_Destroy(object)

	free(frame)

}

viewport_frame_get :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enums: ^enums.Registry,
	key: string,
) -> bool {

	frame := cast(^ViewportFrame)object

	switch key {

	case "CurrentCamera":
		Push_Object(L, cast(^Object)frame.current_camera)

	case "Ambient":
		datatypes.Push_Color3(L, types, frame.ambient)

	case "LightColor":
		datatypes.Push_Color3(L, types, frame.light_color)

	case "LightDirection":
		datatypes.Push_Vector3(L, frame.light_direction)

	case "ImageColor3":
		datatypes.Push_Color3(L, types, frame.image_color)

	case "ImageTransparency":
		vm.PushNumber(L, f64(frame.image_transparency))

	case "ResolutionScale":
		vm.PushNumber(L, f64(frame.resolution_scale))

	case "UpdateRate":
		vm.PushNumber(L, f64(frame.update_rate))

	case "AdaptiveQuality":
		vm.PushBoolean(L, frame.adaptive_quality)

	case "ContinuousUpdate":
		vm.PushBoolean(L, frame.continuous_update)

	case "Shadows":
		vm.PushBoolean(L, frame.shadows)

	case "PostProcessing":
		vm.PushBoolean(L, frame.post_processing)

	case "UseWorldSkybox":
		vm.PushBoolean(L, frame.use_world_skybox)

	case:
		return GuiObject_get(L, object, types, enums, key)

	}

	return true

}

viewport_frame_set :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enums: ^enums.Registry,
	key: string,
	index: int,
) -> bool {

	frame := cast(^ViewportFrame)object

	switch key {

	case "CurrentCamera":
		camera := object_from_argument(L, index)

		if !vm.IsNil(L, index) && (camera == nil || !Is_A_Class(camera, &Camera_Class)) {

			_ = vm.RaiseError(L, "ViewportFrame.CurrentCamera must be a Camera or nil")

			return true

		}

		frame.current_camera = cast(^Camera)camera

		frame.elapsed = 1

	case "Ambient":
		frame.ambient = datatypes.Arg_Color3(L, index, types)

	case "LightColor":
		frame.light_color = datatypes.Arg_Color3(L, index, types)

	case "LightDirection":
		frame.light_direction = datatypes.Arg_Vector3(L, index)

	case "ImageColor3":
		frame.image_color = datatypes.Arg_Color3(L, index, types)

	case "ImageTransparency":
		value := vm.ArgNumber(L, index)
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "ViewportFrame.ImageTransparency must be finite")
			return true
		}
		frame.image_transparency = f32(clamp(value, f64(0), f64(1)))

	case "ResolutionScale":
		value := vm.ArgNumber(L, index)
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "ViewportFrame.ResolutionScale must be finite")
			return true
		}
		frame.resolution_scale = f32(clamp(value, f64(0.25), f64(2)))

	case "UpdateRate":
		value := vm.ArgNumber(L, index)
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "ViewportFrame.UpdateRate must be finite")
			return true
		}
		frame.update_rate = f32(clamp(value, f64(0), f64(240)))

	case "AdaptiveQuality":
		frame.adaptive_quality = vm.ArgBoolean(L, index)

	case "ContinuousUpdate":
		frame.continuous_update = vm.ArgBoolean(L, index)

	case "Shadows":
		frame.shadows = vm.ArgBoolean(L, index)

	case "PostProcessing":
		frame.post_processing = vm.ArgBoolean(L, index)

	case "UseWorldSkybox":
		frame.use_world_skybox = vm.ArgBoolean(L, index)

	case:
		return GuiObject_set(L, object, types, enums, key, index)

	}


	if key != "ImageColor3" && key != "ImageTransparency" {frame.elapsed = 10}
	return true

}

viewport_frame_clone :: proc(source, destination: ^Object) {

	src, dst := cast(^ViewportFrame)source, cast(^ViewportFrame)destination

	dst.current_camera = src.current_camera

	dst.ambient =
		src.ambient; dst.light_color = src.light_color; dst.light_direction = src.light_direction

	dst.image_color = src.image_color; dst.image_transparency = src.image_transparency

	dst.resolution_scale = src.resolution_scale; dst.update_rate = src.update_rate

	dst.shadows = src.shadows; dst.post_processing = src.post_processing
	dst.use_world_skybox = src.use_world_skybox
	dst.adaptive_quality = src.adaptive_quality
	dst.continuous_update = src.continuous_update
	dst.elapsed = 10

}


viewport_frame_find_clone :: proc(src, dst, target: ^Object) -> ^Object {

	if src == target {return dst}

	next := 0

	for child in src.children {

		if child == nil || !child.archivable {continue}

		if next >= len(dst.children) {break}

		if result := viewport_frame_find_clone(child, dst.children[next], target);
		   result != nil {return result}

		next += 1

	}

	return nil

}

ViewportFrame_Remap_Cloned_Camera :: proc(source, destination: ^Object) {

	target := (cast(^ViewportFrame)source).current_camera

	if target == nil {return}

	if copy := viewport_frame_find_clone(source, destination, &target.object); copy != nil {

		(cast(^ViewportFrame)destination).current_camera = cast(^Camera)copy

	}

}

ViewportFrame_Camera_Destroyed :: proc(camera: ^Camera) {

	registry := camera.signal_registry

	if registry == nil {return}

	descriptor := Find_Class(registry, "ViewportFrame")

	if descriptor == nil {return}

	for object in descriptor.instances {

		if object == nil || object.destroyed {continue}

		frame := cast(^ViewportFrame)object

		if frame.current_camera == camera {frame.current_camera = nil}

	}

}

ViewportFrame_Scene_Root :: proc(frame: ^ViewportFrame) -> ^Object {
	if frame == nil {return nil}
	if frame.current_camera == nil {return &frame.object}

	camera_object := &frame.current_camera.object
	if Is_Descendant_Of(camera_object, &frame.object) {return &frame.object}

	for ancestor := camera_object.parent; ancestor != nil; ancestor = ancestor.parent {
		if Is_A(ancestor, "Workspace") {return ancestor}
	}

	return &frame.object
}

viewport_frame_hash :: proc(hash: u64, value: u64) -> u64 {return (hash ~ value) * 1099511628211}

viewport_frame_collect :: proc(
	frame: ^ViewportFrame,
	scene_root, parent: ^Object,
	ctx: ^kineffi.KineFilamentContext,
	hash: ^u64,
) {

	for child in parent.children {

		if child == nil || child.destroyed || Is_A_Class(child, &ViewportFrame_Class) {continue}

		if Is_A_Class(child, &Beam_Class) {
			beam := cast(^Beam)child
			camera_frame := datatypes.CFrame_Identity
			if frame.current_camera != nil && !frame.current_camera.destroyed {
				camera_frame = frame.current_camera.CFrame
			}
			if item, ok := Beam_Draw_Item(
				beam,
				scene_root,
				ctx,
				camera_frame,
				frame.animation_time,
			); ok {
				hash^ = viewport_frame_hash(hash^, u64(uintptr(item.mesh)))
				hash^ = viewport_frame_hash(hash^, u64(uintptr(item.tex)))
				hash^ = viewport_frame_hash(hash^, beam.mesh_revision)
				append(&frame.items, item)
			}
		} else if Is_A_Class(child, &RopeConstraint_Class) {
			rope := cast(^RopeConstraint)child
			if item, ok := RopeConstraint_Draw_Item(rope, scene_root, ctx); ok {
				hash^ = viewport_frame_hash(hash^, u64(uintptr(item.mesh)))
				hash^ = viewport_frame_hash(hash^, rope.mesh_revision)
				append(&frame.items, item)
			}
		} else if Is_A_Class(child, &Part_Class) {

			part := cast(^Part)child

			if part.transparency < 1 {

				mesh: ^kineffi.KineFilamentMesh

				if part.material == .Water {
					when ODIN_OS == .JS {
						mesh = kineffi.Kine_Filament_Viewport_Primitive(
							ctx,
							kineffi.KINE_MESH_WATER_GRID,
						)
					} else {
						mesh = kineffi.Kine_Filament_GetWaterGrid(
							ctx,
							f32(part.size.x),
							f32(part.size.z),
						)
					}

				} else if Is_A_Class(child, &MeshPart_Class) &&
				   ViewportFrame_MeshPart_Provider != nil {

					mesh = ViewportFrame_MeshPart_Provider(cast(^MeshPart)child, ctx)

				}

				if mesh == nil {

					bytes, ok := highlight_shape_glb(part.shape)

					if ok {

						mesh = kineffi.Kine_Filament_Viewport_Mesh(
							ctx,
							u64(part.shape) + 1,
							raw_data(bytes),
							uintptr(len(bytes)),
							"glb",
						)

						kineffi.Kine_Filament_SetUseImportedMaterials(ctx, mesh, false)

					}

				}

				if mesh != nil {

					cf, size := part.cframe, part.size

					scale: f32 = part.material == .Water ? 1 : 0.5

					item := kineffi.KineFilamentDrawItem {
						mesh         = mesh,
						transform    = {
							f32(cf.r00 * size.x * f64(scale)),
							f32(cf.r01 * size.y * f64(scale)),
							f32(cf.r02 * size.z * f64(scale)),
							f32(cf.x),
							f32(cf.r10 * size.x * f64(scale)),
							f32(cf.r11 * size.y * f64(scale)),
							f32(cf.r12 * size.z * f64(scale)),
							f32(cf.y),
							f32(cf.r20 * size.x * f64(scale)),
							f32(cf.r21 * size.y * f64(scale)),
							f32(cf.r22 * size.z * f64(scale)),
							f32(cf.z),
							0,
							0,
							0,
							1,
						},
						r            = part.color.R,
						g            = part.color.G,
						b            = part.color.B,
						transmission = f32(1 - part.transparency),
					}

					entry, params := materials.Lookup(part.material)

					shader, shader_revision := MaterialVariant_Resolve(
						child.signal_registry,
						part.material_variant,
						ctx,
					)

					item.shader = shader

					hash^ = viewport_frame_hash(hash^, u64(uintptr(shader)))

					hash^ = viewport_frame_hash(hash^, shader_revision)

					item.materialKind = params.kind

					if Is_A_Class(child, &MeshPart_Class) {
						if appearance_shader, appearance_revision := SurfaceAppearance_Resolve(
							child,
							ctx,
						); appearance_shader != nil {
							shader = appearance_shader
							shader_revision = appearance_revision
							item.shader = appearance_shader
							item.materialKind = kineffi.KINE_MAT_DEFAULT
							item.transmission = f32(1 - part.transparency)
							hash^ = viewport_frame_hash(hash^, u64(uintptr(appearance_shader)))
							hash^ = viewport_frame_hash(hash^, appearance_revision)
						}
					}

					item.param1 =
						params.param1; item.param2 = params.param2; item.param3 = params.param3

					item.tex = entry.texture

					if params.kind ==
					   kineffi.KINE_MAT_GLASS {item.transmission = f32(part.transparency)}

					if params.kind ==
					   kineffi.KINE_MAT_WATER {item.transmission = params.transmission}

					mesh_texture := kineffi.Kine_Filament_GetMeshTexture(mesh)

					if mesh_texture != nil &&
					   params.kind ==
						   kineffi.KINE_MAT_DEFAULT {item.tex = mesh_texture; item.param3 = 1}

					if item.tex != nil &&
					   mesh_texture == nil &&
					   params.kind ==
						   kineffi.KINE_MAT_DEFAULT {item.param3 = f32(max(1, max(size.x, max(size.y, size.z)) / 4))}

					if Is_A_Class(child, &MeshPart_Class) &&
					   MeshPart_Shows_Texture(cast(^MeshPart)child, params.kind) {
						if texture := MeshPart_Texture(cast(^MeshPart)child, ctx); texture != nil {
							item.tex = texture
							if params.kind == kineffi.KINE_MAT_DEFAULT {item.param3 = 1}
						}
					}

					hash^ = viewport_frame_hash(hash^, u64(uintptr(item.tex)))

					hash^ = viewport_frame_hash(hash^, u64(item.materialKind))

					for value in ([3]f32{item.param1, item.param2, item.param3}) {hash^ = viewport_frame_hash(hash^, u64(transmute(u32)value))}

					item.flags = u32(
						kineffi.KINE_FILAMENT_DRAW_RECEIVE_SHADOWS |
						kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
					)
					item.worldPosition = {cf.x, cf.y, cf.z}
					for v in item.worldPosition {hash^ = viewport_frame_hash(hash^, transmute(u64)v)}

					if part.castshadow {item.flags |= u32(kineffi.KINE_FILAMENT_DRAW_CAST_SHADOWS)}

					hash^ = viewport_frame_hash(hash^, u64(item.flags))

					hash^ = viewport_frame_hash(hash^, u64(uintptr(mesh)))

					if Is_A_Class(child, &MeshPart_Class) {
						hash^ = viewport_frame_hash(hash^, (cast(^MeshPart)child).native_mesh_serial)
					}

					for value in item.transform {hash^ = viewport_frame_hash(hash^, u64(transmute(u32)value))}

					for value in ([4]f32{item.r, item.g, item.b, item.transmission}) {hash^ = viewport_frame_hash(hash^, u64(transmute(u32)value))}

					append(&frame.items, item)

				}

			}

		}

		viewport_frame_collect(frame, scene_root, child, ctx, hash)

	}

}


viewport_frame_effects :: proc(root: ^Object, s: ^kineffi.KineViewportSettings) {

	for child in root.children {

		if child == nil || child.destroyed {continue}

		switch Get_Class_Name(child) {

		case "BloomEffect":
			e := cast(^BloomEffect)child; s.effectMask |= 1

			s.bloom = {
				e.enabled ? 1 : 0,
				f32(e.intensity),
				f32(e.size),
				e.threshold > 0 ? 1 : 0,
				e.lens_flare ? 1 : 0,
			}

		case "BlurEffect":
			e := cast(^BlurEffect)child; s.effectMask |= 1

			s.bloom = {e.enabled ? 1 : 0, f32(e.size / 100), f32(max(8, e.size)), 0, 0}

		case "SSAOEffect":
			e := cast(^SSAOEffect)child; s.effectMask |= 2

			s.ao = {
				e.enabled ? 1 : 0,
				f32(e.radius),
				f32(e.power),
				f32(e.intensity),
				f32(e.quality),
				f32(e.ao_type),
				0,
			}

		case "DepthOfFieldEffect":
			e := cast(^DepthOfFieldEffect)child; s.effectMask |= 4

			s.dof = DepthOfFieldEffect_Render_Options(e)

		case "ColorCorrectionEffect":
			e := cast(^ColorCorrectionEffect)child; s.effectMask |= 8

			s.color = {
				e.enabled ? 1 : 0,
				f32(e.brightness),
				f32(1 + e.contrast),
				f32(1 + e.saturation),
				e.tint_color.R,
				e.tint_color.G,
				e.tint_color.B,
			}

		case "VignetteEffect":
			e := cast(^VignetteEffect)child; s.effectMask |= 16

			s.vignette = {
				e.enabled ? 1 : 0,
				f32(e.midpoint),
				f32(e.roundness),
				f32(e.feather),
				e.color.R,
				e.color.G,
				e.color.B,
				f32(1 - e.transparency),
			}

		case "ScreenSpaceReflectionsEffect":
			e := cast(^ScreenSpaceReflectionsEffect)child; s.effectMask |= 32

			s.reflections = {
				e.enabled ? 1 : 0,
				f32(e.thickness),
				f32(e.bias),
				f32(e.max_distance),
				f32(e.stride),
			}

		case "AntiAliasingEffect":
			e := cast(^AntiAliasingEffect)child; s.effectMask |= 64

			s.antialiasing = {
				e.fxaa || e.taa ? 1 : 0,
				e.msaa ? 1 : 0,
				f32(e.sample_count),
				e.enabled ? 1 : 0,
			}

		case "DitheringEffect":
			e := cast(^DitheringEffect)child; s.effectMask |= 128; s.dithering = e.enabled ? 1 : 0

		case "RenderQualityEffect":
			e := cast(^RenderQualityEffect)child; s.effectMask |= 256

			s.quality = e.enabled ? i32(e.quality) : 2

		}

	}

}


ViewportFrame_Is_Visible :: proc(frame: ^ViewportFrame, width, height: f32) -> bool {
	if frame == nil || frame.current_camera == nil || frame.image_transparency >= 1 {return false}

	content_width, content_height := width, height
	has_screen, has_surface := false, false
	for parent := frame.object.parent; parent != nil; parent = parent.parent {
		if Is_A(parent, "ScreenGui") {has_screen = true}
		if Is_A_Class(parent, &SurfaceGui_Class) {
			surface := cast(^SurfaceGui)parent
			if !surface.enabled {return false}
			part := surfacegui_target_part(surface)
			if part == nil || part.destroyed || !decal_in_workspace(&part.object) {return false}
			content_width, content_height = surfacegui_canvas_size(surface, part)
			if content_width <= 0 || content_height <= 0 {return false}
			has_surface = true
			break
		}
	}
	if !has_screen && !has_surface {return false}

	position, size := frame.absolute_position, frame.absolute_size
	if size.X <= 0 ||
	   size.Y <= 0 ||
	   position.X + size.X <= 0 ||
	   position.Y + size.Y <= 0 ||
	   position.X >= content_width ||
	   position.Y >= content_height {return false}
	if !GuiObject_effectively_visible(&frame.gui_object) {return false}

	left, top, right, bottom :=
		max(position.X, 0),
		max(position.Y, 0),
		min(position.X + size.X, content_width),
		min(position.Y + size.Y, content_height)

	for parent := frame.object.parent; parent != nil; parent = parent.parent {
		if Is_A(parent, "GuiObject") {
			gui := cast(^GuiObject)parent
			if gui.clips_descendants || Is_A(parent, "ScrollingFrame") {
				p, s := gui.absolute_position, gui.absolute_size
				left = max(left, p.X)
				top = max(top, p.Y)
				right = min(right, p.X + s.X)
				bottom = min(bottom, p.Y + s.Y)
				if right <= left || bottom <= top {return false}
			}
		}
	}
	return right > left && bottom > top
}


viewport_frame_settings_hash :: proc(settings: ^kineffi.KineViewportSettings) -> u64 {
	hash: u64 = 14695981039346656037
	for value in settings.camera {
		hash = viewport_frame_hash(hash, u64(transmute(u32)value))
	}
	for value in settings.ambient {
		hash = viewport_frame_hash(hash, u64(transmute(u32)value))
	}
	for value in settings.lightColor {
		hash = viewport_frame_hash(hash, u64(transmute(u32)value))
	}
	for value in settings.lightDirection {
		hash = viewport_frame_hash(hash, u64(transmute(u32)value))
	}
	hash = viewport_frame_hash(hash, u64(transmute(u32)settings.fieldOfView))
	hash = viewport_frame_hash(hash, u64(settings.width))
	hash = viewport_frame_hash(hash, u64(settings.height))
	hash = viewport_frame_hash(hash, u64(settings.shadows))
	hash = viewport_frame_hash(hash, u64(settings.postProcessing))
	hash = viewport_frame_hash(hash, u64(settings.effectMask))
	effect_values := [?][]f32 {
		settings.bloom[:],
		settings.ao[:],
		settings.dof[:],
		settings.color[:],
		settings.vignette[:],
		settings.reflections[:],
		settings.antialiasing[:],
	}
	for values in effect_values {
		for value in values {hash = viewport_frame_hash(hash, u64(transmute(u32)value))}
	}
	hash = viewport_frame_hash(hash, u64(settings.dithering))
	hash = viewport_frame_hash(hash, u64(settings.quality))
	hash = viewport_frame_hash(hash, u64(settings.useWorldSkybox))
	return hash
}


viewport_frame_submit :: proc(
	frame: ^ViewportFrame,
	ctx: ^kineffi.KineFilamentContext,
	visible_count: int,
) -> bool {
	camera := frame.current_camera
	if camera == nil {return false}

	if frame.native == nil {
		frame.native = kineffi.Kine_Filament_Viewport_Create(ctx)
		frame.has_presented = false
		if frame.native == nil {return false}
	}


	_ = resize(&frame.items, 0)
	scene_root := ViewportFrame_Scene_Root(frame)
	scene_hash: u64 = 14695981039346656037
	scene_hash = viewport_frame_hash(scene_hash, u64(uintptr(scene_root)))
	if frame.use_world_skybox {
		scene_hash = viewport_frame_hash(scene_hash, kineffi.Kine_Filament_GetSkyboxRevision(ctx))
	}
	viewport_frame_collect(frame, scene_root, scene_root, ctx, &scene_hash)
	origin := [3]f64 {
		math.floor(camera.CFrame.x / 1024) * 1024,
		math.floor(camera.CFrame.y / 1024) * 1024,
		math.floor(camera.CFrame.z / 1024) * 1024,
	}
	for v in origin {scene_hash = viewport_frame_hash(scene_hash, transmute(u64)v)}
	for &item in frame.items {
		for axis in 0 ..< 3 {
			offset := axis * 4 + 3
			world :=
				item.worldPosition[axis] if (item.flags & kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION) != 0 else f64(item.transform[offset])
			item.transform[offset] = f32(world - origin[axis])
		}
		item.flags &= ~u32(kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION)
	}

	size := frame.absolute_size
	density := max(f32(1), sdl3.UI_Scale) * frame.resolution_scale
	if frame.adaptive_quality && visible_count > 16 {


		density *= max(f32(0.5), math.sqrt(f32(16) / f32(visible_count)))
	}
	factor := min(f32(1), f32(1024) / max(size.X * density, size.Y * density))
	quality_shadows := frame.shadows && (!frame.adaptive_quality || visible_count <= 24)
	quality_post := frame.post_processing && (!frame.adaptive_quality || visible_count <= 16)

	settings := kineffi.KineViewportSettings {
		camera         = {
			f32(camera.CFrame.r00),
			f32(camera.CFrame.r01),
			f32(camera.CFrame.r02),
			f32(camera.CFrame.x - origin[0]),
			f32(camera.CFrame.r10),
			f32(camera.CFrame.r11),
			f32(camera.CFrame.r12),
			f32(camera.CFrame.y - origin[1]),
			f32(camera.CFrame.r20),
			f32(camera.CFrame.r21),
			f32(camera.CFrame.r22),
			f32(camera.CFrame.z - origin[2]),
			0,
			0,
			0,
			1,
		},
		ambient        = {frame.ambient.R, frame.ambient.G, frame.ambient.B},
		lightColor     = {frame.light_color.R, frame.light_color.G, frame.light_color.B},
		lightDirection = {
			f32(frame.light_direction.x),
			f32(frame.light_direction.y),
			f32(frame.light_direction.z),
		},
		fieldOfView    = camera.field_of_view,
		shadows        = quality_shadows ? 1 : 0,
		postProcessing = quality_post ? 1 : 0,
		width          = i32(max(f32(1), math.ceil(size.X * density * factor))),
		height         = i32(max(f32(1), math.ceil(size.Y * density * factor))),
		useWorldSkybox = 1 if frame.use_world_skybox else 0,
	}

	viewport_frame_effects(&frame.object, &settings)
	viewport_frame_effects(&camera.object, &settings)
	if scene_root == &frame.object {
		camera.viewport_width = f32(settings.width)
		camera.viewport_height = f32(settings.height)
	}


	hash := viewport_frame_hash(scene_hash, viewport_frame_settings_hash(&settings))
	is_temporal := settings.effectMask != 0 || frame.continuous_update
	if !is_temporal {
		for item in frame.items {
			if item.shader != nil {is_temporal = true; break}
		}
	}
	if frame.has_presented &&
	   hash == frame.last_submission_hash &&
	   !is_temporal &&
	   frame.idle_elapsed < ViewportFrame_Static_Refresh_Seconds {
		kineffi.Kine_Filament_Viewport_Touch(frame.native)
		return false
	}

	if !kineffi.Kine_Filament_Viewport_Update(
		frame.native,
		&settings,
		raw_data(frame.items),
		u32(len(frame.items)),
		scene_hash,
	) {


		frame.has_presented = false
		return false
	}
	frame.last_submission_hash = hash
	frame.has_presented = true
	frame.idle_elapsed = 0
	return true
}

ViewportFrame_Prepare_All :: proc(registry: ^Registry, width, height: i32, dt: f32) {
	if registry == nil || registry.renderer == nil || registry.renderer.Filament == nil {return}
	ctx := registry.renderer.Filament
	materials.init(registry.renderer)


	kineffi.Kine_Filament_Viewport_Begin(ctx)
	descriptor := Find_Class(registry, "ViewportFrame")
	if descriptor == nil || len(descriptor.instances) == 0 {return}

	delta := clamp(dt, f32(0), f32(0.25))
	visible_count := 0
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		frame := cast(^ViewportFrame)object
		frame.elapsed = min(f32(10), frame.elapsed + delta)
		frame.animation_time += f64(delta)
		frame.visible_this_frame = ViewportFrame_Is_Visible(frame, f32(width), f32(height))
		if !frame.visible_this_frame {
			frame.hidden_elapsed += delta
			if frame.native != nil &&
			   frame.hidden_elapsed >= ViewportFrame_Hidden_Release_Seconds {
				kineffi.Kine_Filament_Viewport_Destroy(frame.native)
				frame.native = nil
				frame.has_presented = false
				delete(frame.items)
				frame.items = nil
			}
			continue
		}

		visible_count += 1
		frame.hidden_elapsed = 0
		frame.idle_elapsed = min(f32(10), frame.idle_elapsed + delta)
		if frame.native != nil {
			if !kineffi.Kine_Filament_Viewport_IsValid(frame.native, ctx) {
				kineffi.Kine_Filament_Viewport_Destroy(frame.native)
				frame.native = nil
				frame.has_presented = false
				frame.elapsed = 10
			} else {

				kineffi.Kine_Filament_Viewport_Touch(frame.native)
			}
		}
	}
	if visible_count == 0 {return}

	count := len(descriptor.instances)
	start := viewport_frame_scheduler_cursor % count
	attempted := 0
	submitted := 0
	used_pixels: i64
	inspected := 0
	for step in 0 ..< count {
		if attempted >= ViewportFrame_Max_Checks_Per_Frame ||
		   submitted >= ViewportFrame_Max_Updates_Per_Frame {break}
		inspected += 1

		index := (start + step) % count
		object := descriptor.instances[index]
		if object == nil || object.destroyed {continue}
		frame := cast(^ViewportFrame)object
		if !frame.visible_this_frame {continue}

		effective_rate := frame.update_rate
		if frame.adaptive_quality && visible_count > 8 {
			effective_rate = min(effective_rate, max(f32(4), f32(240) / f32(visible_count)))
		}
		if effective_rate > 0 && frame.elapsed < f32(1) / effective_rate {continue}


		size := frame.absolute_size
		pixel_estimate := i64(
			max(
				f32(1),
				size.X *
				size.Y *
				frame.resolution_scale *
				frame.resolution_scale *
				max(f32(1), sdl3.UI_Scale) *
				max(f32(1), sdl3.UI_Scale),
			),
		)
		pixel_estimate = min(pixel_estimate, i64(1024 * 1024))
		if visible_count > 4 &&
		   submitted > 0 &&
		   used_pixels + pixel_estimate > ViewportFrame_Max_Pixels_Per_Frame {continue}

		attempted += 1
		frame.elapsed = 0
		if viewport_frame_submit(frame, ctx, visible_count) {
			used_pixels += pixel_estimate
			submitted += 1
		}
	}


	advance := inspected
	if inspected == count {advance = max(1, min(attempted, ViewportFrame_Max_Checks_Per_Frame))}
	viewport_frame_scheduler_cursor = (start + max(1, advance)) % count
}


ViewportFrame_Draw_Image :: proc(
	frame: ^ViewportFrame,
	ctx: ^Class_Step_Context,
	rect: guilib.Rect,
) {

	if frame.native == nil || frame.current_camera == nil || frame.image_transparency >= 1 {return}

	guilib.save(ctx.renderer.SkiaSurface)

	corner := Find_Child(&frame.object, "UICorner")

	if corner !=
	   nil {guilib.clipRoundedRect(ctx.renderer.SkiaSurface, rect, gui_corner_radius(corner, rect))} else {guilib.clipRect(ctx.renderer.SkiaSurface, rect)}

	color := frame.image_color

	kineffi.Kine_Filament_Viewport_Draw(
		frame.native,
		ctx.renderer.SkiaSurface,
		rect.x,
		rect.y,
		rect.width,
		rect.height,
		color.R,
		color.G,
		color.B,
		1 - frame.image_transparency,
	)

	guilib.restore(ctx.renderer.SkiaSurface)

}

Register_ViewportFrame :: proc(registry: ^Registry) {

	Register_Class(
		registry,
		&ViewportFrame_Class,
		viewport_frame_construct,
		viewport_frame_destroy,
		get = viewport_frame_get,
		set = viewport_frame_set,
		clone = viewport_frame_clone,
		properties = []string {
			"CurrentCamera",
			"Ambient",
			"LightColor",
			"LightDirection",
			"ImageColor3",
			"ImageTransparency",
			"ResolutionScale",
			"UpdateRate",
			"AdaptiveQuality",
			"ContinuousUpdate",
			"Shadows",
			"PostProcessing",
			"UseWorldSkybox",
		},
	)

}
