package classes

import assetstore "../assetstore"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:strconv"
import "core:strings"
import image "vendor:stb/image"

ColorLUTEffect_Class := Class_Info {
	name   = "ColorLUTEffect",
	parent = &LightingEffect_Class,
}

COLOR_LUT_MAX_SIZE :: 64

ColorLUTEffect :: struct {
	using effect: LightingEffect,
	lut:          string,
	intensity:    f64,
	last_error:   string,
	values:       [dynamic]f32,
	size:         int,
	revision:     u64,
}

Asset_File_Bytes :: proc(path: string) -> (data: []u8, owned: bool, ok: bool) {
	if len(path) == 0 {return nil, false, false}
	if found_data, found := Texture_Resolve_Bytes(path); found && len(found_data) > 0 {
		return found_data, false, true
	}
	file, read := assetstore.Read_Asset_File(path)
	if !read {return nil, false, false}
	return file, true, true
}

Color_LUT_Parse_Cube :: proc(text: string, out: ^[dynamic]f32) -> (size: int, problem: string) {
	clear(out)
	low := [3]f32{0, 0, 0}
	high := [3]f32{1, 1, 1}
	remaining := text
	for line in strings.split_lines_iterator(&remaining) {
		entry := strings.trim_space(line)
		if len(entry) == 0 || entry[0] == '#' {continue}
		fields := strings.fields(entry, context.temp_allocator)
		switch fields[0] {
		case "TITLE":
		case "LUT_1D_SIZE":
			return 0, "only 3D .cube tables are supported"
		case "LUT_3D_SIZE":
			value, ok := strconv.parse_int(len(fields) > 1 ? fields[1] : "")
			if !ok || value < 2 || value > COLOR_LUT_MAX_SIZE {
				return 0, "LUT_3D_SIZE must be from 2 to 64"
			}
			size = value
		case "DOMAIN_MIN", "DOMAIN_MAX":
			target := fields[0] == "DOMAIN_MIN" ? &low : &high
			if len(fields) < 4 {return 0, "a DOMAIN line needs three numbers"}
			for i in 0 ..< 3 {
				value, ok := strconv.parse_f32(fields[i + 1])
				if !ok {return 0, "a DOMAIN line needs three numbers"}
				target[i] = value
			}
		case:
			if len(fields) < 3 {return 0, "a colour line needs three numbers"}
			for i in 0 ..< 3 {
				value, ok := strconv.parse_f32(fields[i])
				if !ok || math.is_nan(value) || math.is_inf(value) {
					return 0, "a colour line needs three numbers"
				}
				append(out, value)
			}
		}
	}
	if size == 0 {return 0, "LUT_3D_SIZE is missing"}
	if len(out) !=
	   size * size * size * 3 {return 0, "the number of colours does not match LUT_3D_SIZE"}
	if low != {0, 0, 0} || high != {1, 1, 1} {return 0, "only a 0 to 1 DOMAIN is supported"}
	return size, ""
}

Color_LUT_From_Strip :: proc(
	pixels: [^]u8,
	width, height: int,
	out: ^[dynamic]f32,
) -> (
	size: int,
	problem: string,
) {
	clear(out)
	if height < 2 || height > COLOR_LUT_MAX_SIZE || width != height * height {
		return 0, "a LUT image must be a strip of square tiles, such as 1024 by 32"
	}
	for blue in 0 ..< height {
		for green in 0 ..< height {
			for red in 0 ..< height {
				offset := (green * width + blue * height + red) * 4
				for channel in 0 ..< 3 {append(out, f32(pixels[offset + channel]) / 255)}
			}
		}
	}
	return height, ""
}

color_lut_load :: proc(value: ^ColorLUTEffect) {
	value.revision += 1
	value.size = 0
	clear(&value.values)
	problem := ""
	if len(value.lut) > 0 {
		data, owned, ok := Asset_File_Bytes(value.lut)
		defer if owned {delete(data)}
		if !ok {
			problem = "the file could not be read"
		} else if text := string(data);
		   strings.contains(text, "LUT_3D_SIZE") || strings.contains(text, "LUT_1D_SIZE") {
			value.size, problem = Color_LUT_Parse_Cube(string(data), &value.values)
		} else {
			when ODIN_OS != .JS {
				width, height, channels: i32
				pixels := image.load_from_memory(
					raw_data(data),
					i32(len(data)),
					&width,
					&height,
					&channels,
					4,
				)
				if pixels == nil {
					problem = "the file is not a .cube table or an image"
				} else {
					defer image.image_free(pixels)
					value.size, problem = Color_LUT_From_Strip(
						pixels,
						int(width),
						int(height),
						&value.values,
					)
				}
			} else {
				problem = "image tables are not available in web builds"
			}
		}
	}
	delete(value.last_error)
	value.last_error =
		len(problem) > 0 ? strings.concatenate({"Could not load the colour table: ", problem}) : ""
}

ColorLUTEffect_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(ColorLUTEffect)
	value.effect = lighting_effect_init(&ColorLUTEffect_Class, "ColorLUTEffect")
	value.intensity = 1
	return &value.object
}

ColorLUTEffect_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	value := cast(^ColorLUTEffect)object
	delete(value.lut)
	delete(value.last_error)
	delete(value.values)
	Object_Destroy(object)
	free(value)
}

ColorLUTEffect_get :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	value := cast(^ColorLUTEffect)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, value.enabled)
	case "LUT":
		vm.PushString(L, value.lut)
	case "Intensity":
		vm.PushNumber(L, value.intensity)
	case "LastError":
		vm.PushString(L, value.last_error)
	case:
		return false
	}
	return true
}

ColorLUTEffect_set :: proc(
	L: ^vm.State,
	object: ^Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	arg: int,
) -> bool {
	value := cast(^ColorLUTEffect)object
	switch key {
	case "Enabled":
		value.enabled = vm.ArgBoolean(L, arg)
	case "LUT":
		path := strings.clone(vm.ArgString(L, arg))
		delete(value.lut)
		value.lut = path
		color_lut_load(value)
	case "Intensity":
		number := vm.ArgNumber(L, arg)
		if !scene_lighting_finite(L, number) {return true}
		value.intensity = clamp(number, 0, 1)
	case:
		return false
	}
	return true
}

ColorLUTEffect_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^ColorLUTEffect)source, cast(^ColorLUTEffect)destination
	dst.enabled = src.enabled
	dst.intensity = src.intensity
	delete(dst.lut)
	dst.lut = strings.clone(src.lut)
	color_lut_load(dst)
}

Register_ColorLUTEffect :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ColorLUTEffect_Class,
		ColorLUTEffect_construct,
		ColorLUTEffect_destroy,
		get = ColorLUTEffect_get,
		set = ColorLUTEffect_set,
		clone = ColorLUTEffect_clone,
		properties = {"Enabled", "LUT", "Intensity", "LastError"},
	)
}
