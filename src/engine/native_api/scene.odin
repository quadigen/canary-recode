package native_api

import kineffi "../bindings"
import datatypes "../datatypes"
import services "../services"
import odin_runtime "base:runtime"
import "core:math"
import "core:strings"

SCENE_MAX_VERTICES :: u32(4_000_000)
SCENE_MAX_INDICES :: u32(12_000_000)
SCENE_MAX_TEXTURE_SIZE :: u32(8192)
SCENE_MAX_MODEL_BYTES :: u64(256 * 1024 * 1024)
SCENE_NEON_INTENSITY :: f32(6)
SCENE_GLASS_IOR :: f32(1.5)
SCENE_GLASS_THICKNESS :: f32(0.08)

SDK_Scene_Shape :: enum u32 {
	Cube,
	Sphere,
	Cylinder,
	Pyramid,
}

SDK_Scene_Material :: enum u32 {
	Standard,
	Neon,
	Glass,
}

SCENE_DRAW_CAST_SHADOWS :: u32(1 << 0)
SCENE_DRAW_RECEIVE_SHADOWS :: u32(1 << 1)

SDK_Scene_Vertex :: struct {
	position: [3]f32,
	normal:   [3]f32,
	uv:       [2]f32,
}

SDK_Scene_Mesh_Desc :: struct {
	size:         u32,
	vertex_count: u32,
	index_count:  u32,
	double_sided: bool,
	vertices:     [^]SDK_Scene_Vertex,
	colors:       [^][4]f32,
	indices:      [^]u32,
}

SDK_Scene_Draw_Item :: struct {
	size:      u32,
	mesh:      u32,
	texture:   u32,
	material:  SDK_Scene_Material,
	flags:     u32,
	color:     [4]f32,
	roughness: f32,
	metallic:  f32,
	glow:      f32,
	scale:     [3]f64,
	cframe:    datatypes.CFrame,
}

Scene_Render_Callback :: proc "c" (ctx: ^Context, user_data: rawptr, delta_seconds: f64)

Scene_Mesh :: struct {
	owner:    string,
	filament: ^kineffi.KineFilamentContext,
	mesh:     ^kineffi.KineFilamentMesh,
}

Scene_Texture :: struct {
	owner:    string,
	filament: ^kineffi.KineFilamentContext,
	texture:  ^kineffi.KineFilamentTex,
}

Scene_Callback :: struct {
	owner:     string,
	callback:  Scene_Render_Callback,
	user_data: rawptr,
}

Scene_State :: struct {
	meshes:         map[u32]Scene_Mesh,
	textures:       map[u32]Scene_Texture,
	callbacks:      [dynamic]Scene_Callback,
	items:          [dynamic]kineffi.KineFilamentDrawItem,
	next_id:        u32,
	rendering:      bool,
	in_game_module: bool,
}

scene_filament :: proc(ctx: ^Context) -> ^kineffi.KineFilamentContext {
	if ctx == nil || !ctx.active {return nil}
	if ctx.renderer == nil || ctx.renderer.Filament == nil {
		sdk_error(ctx, "there is no 3D renderer in this process")
		return nil
	}
	return ctx.renderer.Filament
}

scene_fail :: proc(ctx: ^Context, message: string) -> bool {
	sdk_error(ctx, message)
	return false
}

scene_next_id :: proc(ctx: ^Context) -> u32 {
	for {
		ctx.scene.next_id += 1
		id := ctx.scene.next_id
		if id != 0 && id not_in ctx.scene.meshes && id not_in ctx.scene.textures {return id}
	}
}

scene_owner :: proc(ctx: ^Context) -> string {
	return services.NativePluginLoader_Active_ID(ctx.services)
}

scene_store_mesh :: proc(
	ctx: ^Context,
	filament: ^kineffi.KineFilamentContext,
	mesh: ^kineffi.KineFilamentMesh,
	output: ^u32,
) -> bool {
	if mesh == nil {return scene_fail(ctx, "the renderer could not create this mesh")}
	id := scene_next_id(ctx)
	ctx.scene.meshes[id] = {
		owner    = strings.clone(scene_owner(ctx)),
		filament = filament,
		mesh     = mesh,
	}
	output^ = id
	sdk_clear_error(ctx)
	return true
}

scene_release_mesh :: proc(ctx: ^Context, id: u32) {
	entry := ctx.scene.meshes[id]
	if ctx.renderer != nil && ctx.renderer.Filament != nil && ctx.renderer.Filament == entry.filament {
		kineffi.Kine_Filament_DestroyMesh(entry.filament, entry.mesh)
	}
	delete_key(&ctx.scene.meshes, id)
	delete(entry.owner)
}

scene_release_texture :: proc(ctx: ^Context, id: u32) {
	entry := ctx.scene.textures[id]
	if ctx.renderer != nil && ctx.renderer.Filament != nil && ctx.renderer.Filament == entry.filament {
		kineffi.Kine_Filament_DestroyTex(entry.filament, entry.texture)
	}
	delete_key(&ctx.scene.textures, id)
	delete(entry.owner)
}

Scene_Release_Owner :: proc(opaque: rawptr, owner: string) {
	ctx := cast(^Context)opaque
	if ctx == nil {return}
	for index := len(ctx.scene.callbacks) - 1; index >= 0; index -= 1 {
		if ctx.scene.callbacks[index].owner != owner {continue}
		if ctx.scene.rendering {
			ctx.scene.callbacks[index].callback = nil
			continue
		}
		delete(ctx.scene.callbacks[index].owner)
		ordered_remove(&ctx.scene.callbacks, index)
	}
	ids: [dynamic]u32
	defer delete(ids)
	for id, entry in ctx.scene.meshes {if entry.owner == owner {append(&ids, id)}}
	for id in ids {scene_release_mesh(ctx, id)}
	clear(&ids)
	for id, entry in ctx.scene.textures {if entry.owner == owner {append(&ids, id)}}
	for id in ids {scene_release_texture(ctx, id)}
}

scene_destroy :: proc(ctx: ^Context) {
	ids: [dynamic]u32
	defer delete(ids)
	for id in ctx.scene.meshes {append(&ids, id)}
	for id in ids {scene_release_mesh(ctx, id)}
	clear(&ids)
	for id in ctx.scene.textures {append(&ids, id)}
	for id in ids {scene_release_texture(ctx, id)}
	for entry in ctx.scene.callbacks {delete(entry.owner)}
	delete(ctx.scene.meshes)
	delete(ctx.scene.textures)
	delete(ctx.scene.callbacks)
	delete(ctx.scene.items)
	ctx.scene = {}
}

Scene_Render :: proc(ctx: ^Context, delta_seconds: f64) {
	if ctx == nil ||
	   !ctx.active ||
	   ctx.scene.rendering ||
	   len(ctx.scene.callbacks) == 0 ||
	   ctx.renderer == nil ||
	   ctx.renderer.Filament == nil ||
	   !ctx.renderer.RenderFilament {return}
	ctx.scene.rendering = true
	count := len(ctx.scene.callbacks)
	for index in 0 ..< count {
		entry := ctx.scene.callbacks[index]
		if entry.callback == nil {continue}
		entered := entry.owner != ""
		if entered && !services.NativePluginLoader_Begin_Callback(ctx.services, entry.owner) {continue}
		clear(&ctx.scene.items)
		entry.callback(ctx, entry.user_data, delta_seconds)
		if entered {services.NativePluginLoader_End_Callback(ctx.services)}
		if len(ctx.scene.items) > 0 {
			kineffi.Kine_Filament_DrawMeshList(
				ctx.renderer.Filament,
				raw_data(ctx.scene.items),
				u32(len(ctx.scene.items)),
			)
		}
	}
	clear(&ctx.scene.items)
	ctx.scene.rendering = false
	for index := len(ctx.scene.callbacks) - 1; index >= 0; index -= 1 {
		if ctx.scene.callbacks[index].callback != nil {continue}
		delete(ctx.scene.callbacks[index].owner)
		ordered_remove(&ctx.scene.callbacks, index)
	}
}

scene_finite :: proc(values: ..f64) -> bool {
	for value in values {if math.is_nan(value) || math.is_inf(value) {return false}}
	return true
}

@(export)
Kinemium_SceneSetRenderCallback :: proc "c" (
	ctx: ^Context,
	callback: Scene_Render_Callback,
	user_data: rawptr,
) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active {return false}
	owner := scene_owner(ctx)
	if callback != nil &&
	   owner == "" &&
	   !ctx.scene.in_game_module &&
	   services.NativePluginLoader_Has_In_Process(ctx.services) {
		return scene_fail(ctx, "set the scene render callback from the plugin's start or update")
	}
	sdk_clear_error(ctx)
	for &entry in ctx.scene.callbacks {
		if entry.owner != owner {continue}
		entry.callback = callback
		entry.user_data = user_data
		return true
	}
	if callback != nil {
		append(&ctx.scene.callbacks, Scene_Callback{strings.clone(owner), callback, user_data})
	}
	return true
}

@(export)
Kinemium_SceneCreateShape :: proc "c" (
	ctx: ^Context,
	shape: SDK_Scene_Shape,
	output: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil || output == nil {return false}
	kind: i32
	switch shape {
	case .Cube:
		kind = kineffi.KINE_MESH_CUBE
	case .Sphere:
		kind = kineffi.KINE_MESH_SPHERE
	case .Cylinder:
		kind = kineffi.KINE_MESH_CYLINDER
	case .Pyramid:
		kind = kineffi.KINE_MESH_PYRAMID
	case:
		return scene_fail(ctx, "unknown scene shape")
	}
	mesh := kineffi.Kine_Filament_CreateMesh(filament, kind)
	return scene_store_mesh(ctx, filament, mesh, output)
}

@(export)
Kinemium_SceneCreateMesh :: proc "c" (
	ctx: ^Context,
	desc: ^SDK_Scene_Mesh_Desc,
	output: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil || output == nil {return false}
	if desc == nil || desc.size < u32(size_of(SDK_Scene_Mesh_Desc)) {
		return scene_fail(ctx, "invalid scene mesh descriptor")
	}
	if desc.vertices == nil ||
	   desc.indices == nil ||
	   desc.vertex_count == 0 ||
	   desc.vertex_count > SCENE_MAX_VERTICES ||
	   desc.index_count == 0 ||
	   desc.index_count > SCENE_MAX_INDICES ||
	   desc.index_count % 3 != 0 {
		return scene_fail(ctx, "a scene mesh needs vertices and complete triangles within the size limits")
	}
	for index in desc.indices[:desc.index_count] {
		if index >= desc.vertex_count {return scene_fail(ctx, "a scene mesh index is out of range")}
	}
	for vertex in desc.vertices[:desc.vertex_count] {
		for value in vertex.position {
			if math.is_nan(value) || math.is_inf(value) {
				return scene_fail(ctx, "scene mesh positions must be finite")
			}
		}
	}
	colors: ^f32
	if desc.colors != nil {colors = &desc.colors[0][0]}
	mesh := kineffi.Kine_Filament_CreateCustomMeshEx32(
		filament,
		&desc.vertices[0].position[0],
		colors,
		i32(desc.vertex_count),
		&desc.indices[0],
		i32(desc.index_count),
	)
	if mesh != nil && desc.double_sided {kineffi.Kine_Filament_SetMeshDoubleSided(mesh)}
	return scene_store_mesh(ctx, filament, mesh, output)
}

@(export)
Kinemium_SceneLoadModel :: proc "c" (
	ctx: ^Context,
	data: rawptr,
	bytes: u64,
	format: cstring,
	output: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil || output == nil {return false}
	if data == nil || bytes == 0 || bytes > SCENE_MAX_MODEL_BYTES || format == nil {
		return scene_fail(ctx, "a scene model needs file bytes and a format such as \"glb\"")
	}
	mesh := kineffi.Kine_Filament_CreateMeshFromMemory(filament, data, uintptr(bytes), format)
	return scene_store_mesh(ctx, filament, mesh, output)
}

@(export)
Kinemium_SceneDestroyMesh :: proc "c" (ctx: ^Context, mesh: u32) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active {return false}
	if ctx.scene.rendering {return scene_fail(ctx, "destroy scene resources outside the render callback")}
	if mesh not_in ctx.scene.meshes {return scene_fail(ctx, "unknown scene mesh")}
	scene_release_mesh(ctx, mesh)
	sdk_clear_error(ctx)
	return true
}

scene_texture_valid :: proc(ctx: ^Context, width, height: u32, rgba: rawptr) -> bool {
	if rgba == nil ||
	   width == 0 ||
	   height == 0 ||
	   width > SCENE_MAX_TEXTURE_SIZE ||
	   height > SCENE_MAX_TEXTURE_SIZE {
		return scene_fail(ctx, "a scene texture needs RGBA pixels and a size from 1 to 8192")
	}
	return true
}

@(export)
Kinemium_SceneCreateTexture :: proc "c" (
	ctx: ^Context,
	width, height: u32,
	rgba: rawptr,
	output: ^u32,
) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil || output == nil || !scene_texture_valid(ctx, width, height, rgba) {return false}
	texture := kineffi.Kine_Filament_CreateTexFromPixels(
		filament,
		i32(width),
		i32(height),
		i32(width * 4),
		rgba,
	)
	if texture == nil {return scene_fail(ctx, "the renderer could not create this texture")}
	id := scene_next_id(ctx)
	ctx.scene.textures[id] = {strings.clone(scene_owner(ctx)), filament, texture}
	output^ = id
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SceneUpdateTexture :: proc "c" (
	ctx: ^Context,
	texture: u32,
	width, height: u32,
	rgba: rawptr,
) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil || !scene_texture_valid(ctx, width, height, rgba) {return false}
	entry, found := ctx.scene.textures[texture]
	if !found || entry.filament != filament {return scene_fail(ctx, "unknown scene texture")}
	updated := kineffi.Kine_Filament_UpdateTexFromPixels(
		filament,
		entry.texture,
		i32(width),
		i32(height),
		i32(width * 4),
		rgba,
	)
	if updated & 0xff == 0 {
		return scene_fail(ctx, "a scene texture update must keep the original size")
	}
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SceneDestroyTexture :: proc "c" (ctx: ^Context, texture: u32) -> bool {
	context = odin_runtime.default_context()
	if ctx == nil || !ctx.active {return false}
	if ctx.scene.rendering {return scene_fail(ctx, "destroy scene resources outside the render callback")}
	if texture not_in ctx.scene.textures {return scene_fail(ctx, "unknown scene texture")}
	scene_release_texture(ctx, texture)
	sdk_clear_error(ctx)
	return true
}

@(export)
Kinemium_SceneDraw :: proc "c" (ctx: ^Context, items: [^]SDK_Scene_Draw_Item, count: u32) -> bool {
	context = odin_runtime.default_context()
	filament := scene_filament(ctx)
	if filament == nil {return false}
	if !ctx.scene.rendering {return scene_fail(ctx, "draw from the scene render callback")}
	if count == 0 {return true}
	if items == nil {return scene_fail(ctx, "scene draw items are missing")}
	start := len(ctx.scene.items)
	for &item in items[:count] {
		draw, message := scene_draw_item(ctx, filament, &item)
		if message != "" {
			resize(&ctx.scene.items, start)
			return scene_fail(ctx, message)
		}
		append(&ctx.scene.items, draw)
	}
	sdk_clear_error(ctx)
	return true
}

scene_draw_item :: proc(
	ctx: ^Context,
	filament: ^kineffi.KineFilamentContext,
	item: ^SDK_Scene_Draw_Item,
) -> (
	draw: kineffi.KineFilamentDrawItem,
	message: string,
) {
	if item.size != u32(size_of(SDK_Scene_Draw_Item)) {
		return draw, "invalid scene draw item; start from Kinemium_SceneItem"
	}
	mesh, found := ctx.scene.meshes[item.mesh]
	if !found || mesh.filament != filament {return draw, "unknown scene mesh"}
	texture: ^kineffi.KineFilamentTex
	if item.texture != 0 {
		entry, texture_found := ctx.scene.textures[item.texture]
		if !texture_found || entry.filament != filament {return draw, "unknown scene texture"}
		texture = entry.texture
	}
	c := item.cframe
	scale := item.scale
	if !scene_finite(
		c.x, c.y, c.z,
		c.r00, c.r01, c.r02,
		c.r10, c.r11, c.r12,
		c.r20, c.r21, c.r22,
		scale.x, scale.y, scale.z,
		f64(item.color.r), f64(item.color.g), f64(item.color.b), f64(item.color.a),
		f64(item.roughness), f64(item.metallic), f64(item.glow),
	) {
		return draw, "scene draw values must be finite"
	}
	opacity := clamp(item.color.a, 0, 1)
	draw = {
		mesh          = mesh.mesh,
		tex           = texture,
		transform     = {
			f32(c.r00 * scale.x), f32(c.r01 * scale.y), f32(c.r02 * scale.z), f32(c.x),
			f32(c.r10 * scale.x), f32(c.r11 * scale.y), f32(c.r12 * scale.z), f32(c.y),
			f32(c.r20 * scale.x), f32(c.r21 * scale.y), f32(c.r22 * scale.z), f32(c.z),
			0, 0, 0, 1,
		},
		r             = item.color.r,
		g             = item.color.g,
		b             = item.color.b,
		flags         = kineffi.KINE_FILAMENT_DRAW_CULLING |
			kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
		worldPosition = {c.x, c.y, c.z},
	}
	if item.flags & SCENE_DRAW_CAST_SHADOWS != 0 {draw.flags |= kineffi.KINE_FILAMENT_DRAW_CAST_SHADOWS}
	if item.flags & SCENE_DRAW_RECEIVE_SHADOWS != 0 {draw.flags |= kineffi.KINE_FILAMENT_DRAW_RECEIVE_SHADOWS}
	switch item.material {
	case .Standard:
		draw.materialKind = kineffi.KINE_MAT_DEFAULT
		draw.param1 = clamp(item.roughness, 0.04, 1)
		draw.param2 = clamp(item.metallic, 0, 1)
		if opacity < 1 {draw.materialKind, draw.transmission = kineffi.KINE_MAT_FADE, opacity}
	case .Neon:
		draw.materialKind = kineffi.KINE_MAT_NEON
		draw.param1 = max(item.glow, 0) * SCENE_NEON_INTENSITY
		if opacity < 1 {draw.materialKind, draw.transmission = kineffi.KINE_MAT_NEON_FADE, opacity}
	case .Glass:
		draw.materialKind = kineffi.KINE_MAT_GLASS
		draw.param1 = clamp(item.roughness, 0, 1)
		draw.param2 = SCENE_GLASS_IOR
		draw.param3 = SCENE_GLASS_THICKNESS
		draw.transmission = 1 - opacity
	case:
		return draw, "unknown scene material"
	}
	return draw, ""
}

@(export)
Kinemium_SceneReadPixels :: proc "c" (
	ctx: ^Context,
	rgba: rawptr,
	capacity: u64,
	width, height: ^u32,
	frame: ^u64,
) -> u64 {
	context = odin_runtime.default_context()
	if width != nil {width^ = 0}
	if height != nil {height^ = 0}
	if frame != nil {frame^ = 0}
	filament := scene_filament(ctx)
	if filament == nil {return 0}
	if !kineffi.Kine_Filament_SceneCapture_Request(filament) {
		sdk_error(ctx, "the renderer cannot capture the scene")
		return 0
	}
	image_width, image_height: i32
	serial: u64
	sdk_clear_error(ctx)
	if !kineffi.Kine_Filament_SceneCapture_Info(filament, &image_width, &image_height, &serial) {return 0}
	if width != nil {width^ = u32(image_width)}
	if height != nil {height^ = u32(image_height)}
	if frame != nil {frame^ = serial}
	bytes := u64(image_width) * u64(image_height) * 4
	if rgba != nil {
		if capacity < bytes {
			sdk_error(ctx, "the scene pixel buffer is too small")
		} else {
			_ = kineffi.Kine_Filament_SceneCapture_Copy(filament, rgba, capacity)
		}
	}
	return bytes
}
