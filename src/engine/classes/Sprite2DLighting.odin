package classes

import kineffi "../bindings"
import enums "../enum"
import "core:fmt"
import "core:slice"

SPRITE2D_MAX_LIGHTS :: 16

Sprite2D_Map :: enum {
	Normal,
	Height,
	Depth,
}

sprite2d_light_shader: ^kineffi.KineSkiaRuntimeShader
sprite2d_light_shader_failed: bool

SPRITE2D_LIGHT_SOURCE: cstring : `
uniform shader image;
uniform shader normalMap;
uniform shader heightMap;
uniform shader depthMap;
uniform float4 source;
uniform float2 extent;
uniform float4 tile;
uniform float2 inset;
uniform float2 heightTexel;
uniform float4 tint;
uniform float4 strength;
uniform float4 ambient;
uniform float4 lightPlace[16];
uniform float4 lightColor[16];

float2 inside(float2 uv) {
	return clamp(uv, source.xy + inset, source.xy + max(source.zw - inset, inset)) * extent;
}

half4 main(float2 p) {
	float2 t = (p - tile.zw) / tile.xy;
	if (strength.w > 0.5) { t = fract(t); }
	float2 uv = source.xy + t * source.zw;
	half4 color = image.eval(inside(uv));

	float3 normal = float3(normalMap.eval(inside(uv)).rgb) * 2.0 - 1.0;
	normal = strength.x > 0.0
		? float3(normal.x * strength.x, -normal.y * strength.x, max(normal.z, 0.01))
		: float3(0.0, 0.0, 1.0);
	float lift = 0.0;
	if (strength.y != 0.0) {
		float2 dx = float2(heightTexel.x, 0.0);
		float2 dy = float2(0.0, heightTexel.y);
		float2 rise = float2(
			heightMap.eval(inside(uv + dx)).r - heightMap.eval(inside(uv - dx)).r,
			heightMap.eval(inside(uv + dy)).r - heightMap.eval(inside(uv - dy)).r);
		normal.xy -= rise * strength.y / (2.0 * heightTexel * extent) * normal.z;
		lift += heightMap.eval(inside(uv)).r * strength.y;
	}
	if (strength.z != 0.0) { lift += depthMap.eval(inside(uv)).r * strength.z; }
	normal = normalize(normal);

	float3 light = ambient.rgb;
	for (int i = 0; i < 16; i++) {
		float4 place = lightPlace[i];
		if (place.w > 0.0) {
			float3 toLight = float3(place.xy - p, place.z - lift);
			float distance = max(length(toLight), 0.001);
			float falloff = saturate(1.0 - (distance * distance) / (place.w * place.w));
			light += lightColor[i].rgb * falloff * falloff * max(dot(normal, toLight / distance), 0.0);
		}
	}
	half3 lit = min(color.rgb * half3(tint.rgb * light), half3(color.a));
	return half4(lit, color.a) * half(tint.a);
}
`

sprite2d_light_shader_get :: proc() -> ^kineffi.KineSkiaRuntimeShader {
	if sprite2d_light_shader == nil && !sprite2d_light_shader_failed {
		sprite2d_light_shader = kineffi.Kine_Skia_RuntimeShader_Create(SPRITE2D_LIGHT_SOURCE)
		if sprite2d_light_shader == nil {
			sprite2d_light_shader_failed = true
			fmt.eprintln(
				"Sprite2D lighting is unavailable:",
				kineffi.Kine_Skia_RuntimeShader_GetLastError(),
			)
		}
	}
	return sprite2d_light_shader
}

Sprite2D_Map_Image :: proc(s: ^Sprite2D, kind: Sprite2D_Map) -> ^kineffi.KineSkiaImage {
	holder := s.maps[kind]
	if holder == nil {return nil}
	ImageLabel_Refresh_Icon_Pack(holder)
	if holder.aseprite_playback != nil {ImageLabel_Tick_Aseprite(holder)}
	return holder.stored_image
}

Sprite2D_Set_Map :: proc(s: ^Sprite2D, kind: Sprite2D_Map, path: string) {
	if path == "" {
		Sprite2D_Free_Map(s, kind)
		return
	}
	if s.maps[kind] == nil {s.maps[kind] = new(ImageLabel)}
	ImageLabel_Set_Image(s.maps[kind], path)
}

Sprite2D_Free_Map :: proc(s: ^Sprite2D, kind: Sprite2D_Map) {
	holder := s.maps[kind]
	if holder == nil {return}
	ImageLabel_Destroy_Stored_Image(holder)
	delete(holder.owned_image)
	free(holder)
	s.maps[kind] = nil
}

Sprite2D_Draw_Lit :: proc(
	s: ^Sprite2D,
	ctx: ^Class_Step_Context,
	x, y, width, height: f32,
	tile_width, tile_height: f32,
) -> bool {
	if len(ctx.world2d_lights) == 0 || width <= 0 || height <= 0 {return false}
	images := [4]^kineffi.KineSkiaImage {
		s.stored_image,
		Sprite2D_Map_Image(s, .Normal),
		Sprite2D_Map_Image(s, .Height),
		Sprite2D_Map_Image(s, .Depth),
	}
	if images[0] == nil || (images[1] == nil && images[2] == nil && images[3] == nil) {return false}
	shader := sprite2d_light_shader_get()
	if shader == nil {return false}

	image_size := [2]f32 {
		f32(kineffi.Kine_Skia_Image_GetWidth(images[0])),
		f32(kineffi.Kine_Skia_Image_GetHeight(images[0])),
	}
	if image_size[0] < 1 || image_size[1] < 1 {return false}
	offset := [2]f32{f32(s.image_rect_offset.X), f32(s.image_rect_offset.Y)}
	size := [2]f32{f32(s.image_rect_size.X), f32(s.image_rect_size.Y)}
	for axis in 0 ..< 2 {
		offset[axis] = clamp(offset[axis], 0, image_size[axis] - 1)
		if size[axis] <= 0 {size[axis] = image_size[axis]}
		size[axis] = min(size[axis], image_size[axis] - offset[axis])
	}

	origin, area := [2]f32{x, y}, [2]f32{width, height}
	step, shift, repeats := area, [2]f32{}, false
	#partial switch s.scale_type {
	case .Fit:
		scale := min(width / size[0], height / size[1])
		area = size * scale
		origin += ([2]f32{width, height} - area) * 0.5
		step = area
	case .Crop:
		scale := max(width / size[0], height / size[1])
		visible := area / scale
		offset += (size - visible) * 0.5
		size = visible
	case .Tile:
		step = {
			tile_width if tile_width > 0 else size[0],
			tile_height if tile_height > 0 else size[1],
		}
		shift = {f32(s.tile_offset.X), f32(s.tile_offset.Y)}
		repeats = true
	}

	source := [4]f32 {
		offset[0] / image_size[0],
		offset[1] / image_size[1],
		size[0] / image_size[0],
		size[1] / image_size[1],
	}
	extent := [2]f32{step[0] / source[2], step[1] / source[3]}
	tile := [4]f32{step[0], step[1], shift[0], shift[1]}
	inset := [2]f32{0.5 / image_size[0], 0.5 / image_size[1]}
	height_texel := inset * 2
	if images[2] != nil {
		height_texel = {
			1 / max(f32(kineffi.Kine_Skia_Image_GetWidth(images[2])), 1),
			1 / max(f32(kineffi.Kine_Skia_Image_GetHeight(images[2])), 1),
		}
	}
	tint := [4]f32 {
		f32(s.image_color3.R),
		f32(s.image_color3.G),
		f32(s.image_color3.B),
		1 - clamp(f32(s.image_transparency), 0, 1),
	}
	strength := [4]f32 {
		s.normal_strength if images[1] != nil else 0,
		s.height_scale if images[2] != nil else 0,
		s.depth_scale if images[3] != nil else 0,
		1 if repeats else 0,
	}
	ambient := World2D_Ambient_For(&s.object)

	corner, angle := WorldObject2D_World_Point(&s.object, ctx, {})
	Nearby :: struct {
		light: World2D_Light,
		gap:   f32,
	}
	nearby := make([dynamic]Nearby, context.temp_allocator)
	for light in ctx.world2d_lights {
		local := world2d_rotate(light.position - corner, -angle) + {x, y} - origin
		closest := [2]f32{clamp(local[0], 0, area[0]), clamp(local[1], 0, area[1])}
		apart := local - closest
		gap := apart[0] * apart[0] + apart[1] * apart[1]
		if gap >= light.range * light.range {continue}
		placed := light
		placed.position = local
		append(&nearby, Nearby{placed, gap / (light.range * light.range)})
	}
	if len(nearby) > SPRITE2D_MAX_LIGHTS {
		slice.sort_by(nearby[:], proc(a, b: Nearby) -> bool {return a.gap < b.gap})
	}
	places, colors: [SPRITE2D_MAX_LIGHTS][4]f32
	for entry, i in nearby {
		if i >= SPRITE2D_MAX_LIGHTS {break}
		light := entry.light
		places[i] = {light.position[0], light.position[1], light.height, light.range}
		colors[i] = {light.color[0], light.color[1], light.color[2], 0}
	}

	set :: proc(shader: ^kineffi.KineSkiaRuntimeShader, name: cstring, values: []f32) {
		_ = kineffi.Kine_Skia_RuntimeShader_SetUniform(
			shader,
			name,
			raw_data(values),
			i32(len(values)),
		)
	}
	set(shader, "source", source[:])
	set(shader, "extent", extent[:])
	set(shader, "tile", tile[:])
	set(shader, "inset", inset[:])
	set(shader, "heightTexel", height_texel[:])
	set(shader, "tint", tint[:])
	set(shader, "strength", strength[:])
	set(shader, "ambient", ambient[:])
	set(shader, "lightPlace", (cast([^]f32)&places)[:SPRITE2D_MAX_LIGHTS * 4])
	set(shader, "lightColor", (cast([^]f32)&colors)[:SPRITE2D_MAX_LIGHTS * 4])
	return kineffi.Kine_Skia_Surface_DrawImageShader(
		ctx.renderer.SkiaSurface,
		shader,
		raw_data(images[:]),
		len(images),
		i32(s.resample_mode),
		origin[0],
		origin[1],
		area[0],
		area[1],
		extent[0],
		extent[1],
	)
}
