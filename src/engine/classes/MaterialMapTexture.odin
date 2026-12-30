package classes

import kineffi "../bindings"
import image "../imagecodec"
import "core:strings"

// Web and Android builds leave out the material compiler, so a SurfaceAppearance
// or MaterialVariant gets no shader there. Its color and normal maps still draw,
// through the built-in material.
MATERIAL_SHADERS_AVAILABLE :: ODIN_OS != .JS && !#config(KINE_ANDROID, false)

Material_Map_Texture :: struct {
	filament:      ^kineffi.KineFilamentContext,
	texture:       ^kineffi.KineFilamentTex,
	color, normal: string,
}

Material_Map_Texture_Release :: proc(m: ^Material_Map_Texture) {
	if m.texture != nil && m.filament != nil {
		kineffi.Kine_Filament_DestroyTex(m.filament, m.texture)
	}
	delete(m.color)
	delete(m.normal)
	m^ = {}
}

Material_Map_Texture_Get :: proc(
	m: ^Material_Map_Texture,
	filament: ^kineffi.KineFilamentContext,
	color, normal: string,
) -> ^kineffi.KineFilamentTex {
	if m.filament == filament && m.color == color && m.normal == normal {return m.texture}
	Material_Map_Texture_Release(m)
	m.filament = filament
	m.color = strings.clone(color)
	m.normal = strings.clone(normal)

	width, height, normal_width, normal_height, channels: i32
	color_pixels, normal_pixels: [^]u8
	if data, found := Texture_Resolve_Bytes(color); found && len(data) > 0 {
		color_pixels = image.load_from_memory(
			raw_data(data),
			i32(len(data)),
			&width,
			&height,
			&channels,
			4,
		)
	}
	if color_pixels == nil {return nil}
	defer image.image_free(color_pixels)
	if data, found := Texture_Resolve_Bytes(normal); found && len(data) > 0 {
		normal_pixels = image.load_from_memory(
			raw_data(data),
			i32(len(data)),
			&normal_width,
			&normal_height,
			&channels,
			4,
		)
	}
	defer if normal_pixels != nil {image.image_free(normal_pixels)}
	m.texture = kineffi.Kine_Filament_CreatePbrTexFromPixels(
		filament,
		width,
		height,
		width * 4,
		color_pixels,
		normal_width,
		normal_height,
		normal_width * 4,
		normal_pixels,
		0,
		0,
		0,
		nil,
		0,
		0,
		0,
		nil,
		0,
	)
	return m.texture
}
