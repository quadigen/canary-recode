package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import "core:math"
import "core:strconv"
import "core:strings"
import image "vendor:stb/image"

LIGHT_PROFILE_SIZE :: 64

Light_Profile_Parse_IES :: proc(
	text: string,
	out: ^[LIGHT_PROFILE_SIZE * LIGHT_PROFILE_SIZE]f32,
) -> (
	problem: string,
) {
	remaining := text
	tilt := ""
	for line in strings.split_lines_iterator(&remaining) {
		entry := strings.trim_space(line)
		if strings.has_prefix(entry, "TILT=") {
			tilt = entry[5:]
			break
		}
	}
	if tilt == "" {return "the TILT line is missing"}
	replaced, _ := strings.replace_all(remaining, ",", " ", context.temp_allocator)
	fields := strings.fields(replaced, context.temp_allocator)
	numbers := make([dynamic]f64, 0, len(fields), context.temp_allocator)
	for field in fields {
		value, ok := strconv.parse_f64(field)
		if !ok || math.is_nan(value) || math.is_inf(value) {return "a value is not a number"}
		append(&numbers, value)
	}
	at := 0
	if tilt == "INCLUDE" {
		if len(numbers) < 2 || numbers[1] < 0 || numbers[1] > 10000 {return "the TILT table is incomplete"}
		at = 2 + 2 * int(numbers[1])
	}
	if len(numbers) < at + 13 {return "the lamp header is incomplete"}
	if numbers[at + 3] < 1 || numbers[at + 3] > 4096 || numbers[at + 4] < 1 || numbers[at + 4] > 4096 {
		return "the number of angles is out of range"
	}
	vertical_count, horizontal_count := int(numbers[at + 3]), int(numbers[at + 4])
	at += 13
	if len(numbers) < at + vertical_count + horizontal_count + vertical_count * horizontal_count {
		return "the candela table is incomplete"
	}
	vertical := numbers[at:][:vertical_count]
	horizontal := numbers[at + vertical_count:][:horizontal_count]
	candela := numbers[at + vertical_count + horizontal_count:][:vertical_count * horizontal_count]
	peak := 0.0
	for value in candela {peak = max(peak, value)}
	if peak <= 0 {return "the lamp gives no light"}
	locate :: proc(angles: []f64, angle: f64) -> (index: int, blend: f64) {
		if len(angles) < 2 || angle <= angles[0] {return 0, 0}
		for i in 1 ..< len(angles) {
			if angle <= angles[i] {
				span := angles[i] - angles[i - 1]
				return i - 1, span > 0 ? (angle - angles[i - 1]) / span : 1
			}
		}
		return len(angles) - 2, 1
	}
	last := horizontal[horizontal_count - 1]
	for y in 0 ..< LIGHT_PROFILE_SIZE {
		theta := (f64(y) + 0.5) * 180 / LIGHT_PROFILE_SIZE
		row, row_blend := locate(vertical, theta)
		outside := theta < vertical[0] - 1.5 || theta > vertical[vertical_count - 1] + 1.5
		for x in 0 ..< LIGHT_PROFILE_SIZE {
			phi := (f64(x) + 0.5) * 360 / LIGHT_PROFILE_SIZE
			if last <= 90 {
				phi = math.mod(phi, 180)
				if phi > 90 {phi = 180 - phi}
			} else if last <= 180 && phi > 180 {
				phi = 360 - phi
			}
			column, column_blend := locate(horizontal, phi)
			sample :: proc(candela: []f64, column, row, rows, columns: int, blend: f64) -> f64 {
				c := min(column, columns - 1)
				a := candela[c * rows + min(row, rows - 1)]
				b := candela[c * rows + min(row + 1, rows - 1)]
				return a + (b - a) * blend
			}
			a := sample(candela, column, row, vertical_count, horizontal_count, row_blend)
			b := sample(candela, column + 1, row, vertical_count, horizontal_count, row_blend)
			out[y * LIGHT_PROFILE_SIZE + x] =
				outside ? 0 : f32(max(a + (b - a) * column_blend, 0) / peak)
		}
	}
	return ""
}

light_mask_report :: proc(light: ^Light, problem: string) {
	delete(light.mask_error)
	light.mask_error = strings.clone(problem)
}

light_sync_mask :: proc(
	light: ^Light,
	filament: ^kineffi.KineFilamentContext,
	up: datatypes.Vector3,
	projected: bool,
) {
	when ODIN_OS != .JS {
		if light.native_id < 0 {return}
		direction := [3]f32{f32(up.x), f32(up.y), f32(up.z)}
		if !light.mask_dirty &&
		   light.mask_native_id == light.native_id &&
		   light.mask_up == direction {return}
		had_mask := light.mask_applied && light.mask_native_id == light.native_id
		light.mask_dirty = false
		light.mask_native_id = light.native_id
		light.mask_up = direction
		light.mask_applied = false
		path := len(light.ies_profile) > 0 ? light.ies_profile : light.cookie
		problem := ""
		if len(path) > 0 {
			data, owned, ok := Asset_File_Bytes(path)
			defer if owned {delete(data)}
			if !ok {
				problem = "the file could not be read"
			} else if len(light.ies_profile) > 0 {
				table := new([LIGHT_PROFILE_SIZE * LIGHT_PROFILE_SIZE]f32)
				defer free(table)
				problem = Light_Profile_Parse_IES(string(data), table)
				if problem == "" {
					light.mask_applied = kineffi.Kine_Filament_SetLightCookie(
						filament,
						light.native_id,
						&table[0],
						LIGHT_PROFILE_SIZE,
						LIGHT_PROFILE_SIZE,
						true,
						direction.x,
						direction.y,
						direction.z,
					)
				}
			} else {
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
					problem = "the file is not an image"
				} else {
					defer image.image_free(pixels)
					values := make([]f32, int(width) * int(height))
					defer delete(values)
					for &value, i in values {
						r, g, b := f32(pixels[i * 4]), f32(pixels[i * 4 + 1]), f32(pixels[i * 4 + 2])
						value =
							(0.2126 * r + 0.7152 * g + 0.0722 * b) /
							255 *
							f32(pixels[i * 4 + 3]) /
							255
					}
					light.mask_applied = kineffi.Kine_Filament_SetLightCookie(
						filament,
						light.native_id,
						raw_data(values),
						width,
						height,
						!projected,
						direction.x,
						direction.y,
						direction.z,
					)
				}
			}
			if problem == "" && !light.mask_applied {
				problem = "too many different light shapes are in use (at most 16)"
			}
		}
		if had_mask && !light.mask_applied {
			kineffi.Kine_Filament_SetLightCookie(filament, light.native_id, nil, 0, 0, false, 0, 1, 0)
		}
		if light.mask_error != problem {light_mask_report(light, problem)}
	}
}
