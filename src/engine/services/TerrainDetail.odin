package services

import "core:math"
import "core:strings"
import "core:thread"

import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import enums "../enum"
import materials "../material"
import tracy "../util/odin-tracy"

TERRAIN_DETAIL_LAYERS :: 16
TERRAIN_DETAIL_SIZE :: 512

terrain_detail_materials := [TERRAIN_DETAIL_LAYERS]enums.Material {
	.Grass,
	.Sand,
	.Slate,
	.Concrete,
	.SmoothPlastic,
	.Wood,
	.Grass,
	.Sandstone,
	.Rock,
	.Pebble,
	.Snow,
	.Ground,
	.Mud,
	.LeafyGrass,
	.Basalt,
	.Cobblestone,
}

terrain_detail_layer :: proc(material: enums.Material) -> int {
	#partial switch material {
	case .Rock, .Granite, .CrackedLava:
		return 8
	case .Pebble:
		return 9
	case .Snow, .Glacier, .Ice:
		return 10
	case .Ground:
		return 11
	case .Mud:
		return 12
	case .LeafyGrass:
		return 13
	case .Basalt:
		return 14
	case .Cobblestone, .Brick:
		return 15
	}
	return terrain_material_layer(material)
}

terrain_layer_of :: proc(service: ^Terrain, material: enums.Material) -> int {
	return terrain_detail_layer(material) if service.detailed else terrain_material_layer(material)
}

terrain_set_detailed :: proc(service: ^Terrain, value: bool) {
	when ODIN_OS != .JS {
		if service.detailed == value {return}
		service.detailed = value
		terrain_drop_texture_set(service)
		if service.stream != nil {
			far := &service.stream.far
			far.revision += 1
			for _, tile in far.tiles {
				terrain_far_destroy_mesh(service.renderer, tile.mesh)
				tile^ = {used = tile.used}
			}
			service.stream.refresh = true
		}
		terrain_mark_all_dirty(service)
		service.draw_dirty = true
	}
}

terrain_drop_texture_set :: proc(service: ^Terrain) {
	if service.texture_set != nil && service.texture_context != nil {
		kineffi.Kine_Filament_DestroyTex(service.texture_context, service.texture_set)
	}
	service.texture_set = nil
	service.texture_context = nil
	service.draw_dirty = true
}

Terrain_Detail_Decode :: struct {
	material:        enums.Material,
	albedo, surface: []u8,
}

terrain_detail_texel :: proc(image: ^materials.Decoded_Image, x, y: int) -> [4]u8 {
	sx := x * int(image.width) / TERRAIN_DETAIL_SIZE
	sy := y * int(image.height) / TERRAIN_DETAIL_SIZE
	return (^[4]u8)(&image.pixels[(sy * int(image.width) + sx) * 4])^
}

terrain_detail_decode_layer :: proc(layer: ^Terrain_Detail_Decode) {
	N :: TERRAIN_DETAIL_SIZE
	decoded := materials.Texture_Decode {
		files = materials.builtin_material_files(layer.material),
	}
	materials.decode_pbr_texture(&decoded)
	defer {
		materials.destroy_decoded_image(&decoded.albedo)
		materials.destroy_decoded_image(&decoded.normal)
		materials.destroy_decoded_image(&decoded.orm)
		materials.destroy_decoded_image(&decoded.height)
	}
	heights := make([]f32, N * N)
	defer delete(heights)
	low, high: f32 = 1, 0
	for y in 0 ..< N {
		for x in 0 ..< N {
			index := y * N + x
			color := [4]u8{128, 128, 128, 255}
			if decoded.albedo.pixels != nil {color = terrain_detail_texel(&decoded.albedo, x, y)}
			copy(layer.albedo[index * 4:][:3], color[:3])
			if decoded.height.pixels != nil {
				heights[index] = f32(terrain_detail_texel(&decoded.height, x, y).r) / 255
			} else {
				heights[index] =
					(f32(color.r) * 0.3 + f32(color.g) * 0.59 + f32(color.b) * 0.11) / 255
			}
			low, high = min(low, heights[index]), max(high, heights[index])
		}
	}
	span := max(high - low, 0.02)
	for y in 0 ..< N {
		for x in 0 ..< N {
			index := y * N + x
			height := (heights[index] - low) / span
			layer.albedo[index * 4 + 3] = u8(height * 255 + 0.5)
			surface := layer.surface[index * 4:][:4]
			if decoded.normal.pixels != nil {
				normal := terrain_detail_texel(&decoded.normal, x, y)
				surface[0], surface[1] = normal.r, normal.g
			} else {
				right := heights[y * N + (x + 1) % N] - heights[y * N + (x + N - 1) % N]
				below := heights[(y + 1) % N * N + x] - heights[(y + N - 1) % N * N + x]
				slope := [2]f32{-right, below} * 3
				length := 1 / math.sqrt(slope.x * slope.x + slope.y * slope.y + 1)
				surface[0] = u8(clamp(slope.x * length * 0.5 + 0.5, 0, 1) * 255 + 0.5)
				surface[1] = u8(clamp(slope.y * length * 0.5 + 0.5, 0, 1) * 255 + 0.5)
			}
			surface[2], surface[3] = 220, 255
			if decoded.orm.pixels != nil {
				orm := terrain_detail_texel(&decoded.orm, x, y)
				surface[2], surface[3] = orm.g, orm.r
			}
		}
	}
}

terrain_detail_worker :: proc(worker: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	terrain_detail_decode_layer(cast(^Terrain_Detail_Decode)worker.data)
}

terrain_create_detail_set :: proc(service: ^Terrain, renderer: ^classes.Renderer_Object) {
	tracy.ZoneNC("Terrain Detail Setup", 0xB48EAD)
	LAYER_BYTES :: TERRAIN_DETAIL_SIZE * TERRAIN_DETAIL_SIZE * 4
	albedo := make([]u8, LAYER_BYTES * TERRAIN_DETAIL_LAYERS)
	surface := make([]u8, LAYER_BYTES * TERRAIN_DETAIL_LAYERS)
	defer delete(albedo)
	defer delete(surface)
	layers: [TERRAIN_DETAIL_LAYERS]Terrain_Detail_Decode
	workers: [TERRAIN_DETAIL_LAYERS]^thread.Thread
	for &layer, index in layers {
		layer.material = terrain_detail_materials[index]
		layer.albedo = albedo[index * LAYER_BYTES:][:LAYER_BYTES]
		layer.surface = surface[index * LAYER_BYTES:][:LAYER_BYTES]
		workers[index] = thread.create(terrain_detail_worker)
		if workers[index] == nil {
			terrain_detail_decode_layer(&layer)
			continue
		}
		workers[index].data = &layer
		thread.start(workers[index])
	}
	for worker in workers {
		if worker == nil {continue}
		thread.join(worker)
		thread.destroy(worker)
	}

	plain := [4]u8{128, 128, 128, 255}
	macro: []u8
	defer delete(macro)
	width, depth := 1, 1
	rect: [4]f32
	strata, ripples: f32
	if service.stream != nil && service.stream.config.gen.height_map.source != nil {
		placement := &service.stream.config.gen.height_map
		macro, width, depth = terrain_heightmap_macro(placement)
		rect = {
			placement.position.x - placement.size.x * 0.5,
			placement.position.z - placement.size.z * 0.5,
			1 / placement.size.x,
			1 / placement.size.z,
		}
		strata, ripples = placement.strata, placement.ripples
	}
	service.texture_context = renderer.Filament
	service.texture_set = kineffi.Kine_Filament_CreateTerrainDetailSet(
		renderer.Filament,
		TERRAIN_DETAIL_SIZE,
		TERRAIN_DETAIL_LAYERS,
		raw_data(albedo),
		raw_data(surface),
		i32(width),
		i32(depth),
		raw_data(macro) if macro != nil else &plain[0],
		&rect[0],
		strata,
		ripples,
	)
	service.draw_dirty = true
}

terrain_setup_text :: proc(service: ^Terrain) -> string {
	if service.stream == nil {
		return strings.clone("1") if service.detailed else ""
	}
	HEX := "0123456789abcdef"
	bytes: [dynamic]u8
	defer delete(bytes)
	encode_terrain_stream(&bytes, service)
	text := make([]u8, (len(bytes) - 1) * 2 + 1)
	text[0] = '1' if service.detailed else '0'
	for value, index in bytes[1:] {
		text[index * 2 + 1] = HEX[value >> 4]
		text[index * 2 + 2] = HEX[value & 15]
	}
	return string(text)
}

terrain_stream_load_text :: proc(text: string) -> (Terrain_Stream_Config, bool) {
	if len(text) == 0 || len(text) % 2 != 0 || len(text) > 4096 {return {}, false}
	bytes := make([]u8, len(text) / 2)
	defer delete(bytes)
	for index in 0 ..< len(text) {
		value: u8
		switch text[index] {
		case '0' ..= '9':
			value = text[index] - '0'
		case 'a' ..= 'f':
			value = text[index] - 'a' + 10
		case:
			return {}, false
		}
		bytes[index / 2] = bytes[index / 2] << 4 | value
	}
	reader := Replication_Reader {
		data  = bytes,
		valid = true,
	}
	config, active, ok := decode_terrain_stream(&reader)
	return config, ok && active
}

terrain_heightmap_keep :: proc(config: ^Terrain_Stream_Config, kept: bool) {
	if source := config.gen.height_map.source; source != nil {
		_ = assetstore.Set_Kept(source.id, kept)
	}
}
