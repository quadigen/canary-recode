


package services

import target "../target"
import "core:strings"

PAYLOAD_MAGIC :: "KINEPAY1"
PAYLOAD_VERSION :: u8(7)
PAYLOAD_V6_VERSION :: u8(6)
PAYLOAD_V5_VERSION :: u8(5)
PAYLOAD_V4_VERSION :: u8(4)
PAYLOAD_V3_VERSION :: u8(3)
PAYLOAD_V2_VERSION :: u8(2)
PAYLOAD_LEGACY_VERSION :: u8(1)

// Render_Backend is the requested renderer backend baked into exports.
// Default means "whatever this build prefers" (Vulkan on desktop, OpenGL
// on Android/web).
Render_Backend :: enum u8 {
	Default,
	Vulkan,
	OpenGL,
}

Render_Backend_Name :: proc(backend: Render_Backend) -> string {
	switch backend {
	case .Vulkan:
		return "Vulkan"
	case .OpenGL:
		return "OpenGL"
	case .Default:
	}
	return "Vulkan"
}

Render_Backend_From_String :: proc(value: string) -> (Render_Backend, bool) {
	if strings.equal_fold(value, "vulkan") {return .Vulkan, true}
	if strings.equal_fold(value, "opengl") || strings.equal_fold(value, "gl") {
		return .OpenGL, true
	}
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	return .Default, false
}

Render_Present_Mode :: enum u8 {
	Default,
	Immediate,
	Mailbox,
	Fifo,
	Relaxed,
	Fast,
}

Render_Present_Mode_Name :: proc(mode: Render_Present_Mode) -> string {
	switch mode {
	case .Immediate:
		return "Immediate"
	case .Mailbox:
		return "Mailbox"
	case .Fifo:
		return "FIFO"
	case .Relaxed:
		return "Relaxed"
	case .Fast:
		return "Fast"
	case .Default:
	}
	return "Default"
}

Render_Present_Mode_From_String :: proc(value: string) -> (Render_Present_Mode, bool) {
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	if strings.equal_fold(value, "immediate") ||
	   strings.equal_fold(value, "off") ||
	   strings.equal_fold(value, "nosync") {
		return .Immediate, true
	}
	if strings.equal_fold(value, "mailbox") || strings.equal_fold(value, "triple") {
		return .Mailbox, true
	}
	if strings.equal_fold(value, "fifo") ||
	   strings.equal_fold(value, "vsync") ||
	   strings.equal_fold(value, "on") {
		return .Fifo, true
	}
	if strings.equal_fold(value, "relaxed") || strings.equal_fold(value, "fifo-relaxed") {
		return .Relaxed, true
	}
	if strings.equal_fold(value, "fast") || strings.equal_fold(value, "low-latency") {
		return .Fast, true
	}
	return .Default, false
}

Render_Swapchain_Images_Valid :: proc(images: int) -> bool {
	return images == 0 || (images >= 2 && images <= 8)
}

// Render_Settings are the VSync / frame-rate / backend / potato defaults
// baked into an export payload (and read back at startup). max_fps 0
// means unlimited.
Render_Quality_Preset :: enum u8 {
	Default,
	Low,
	Medium,
	High,
	Ultra,
}

Render_Quality_Preset_Name :: proc(mode: Render_Quality_Preset) -> string {
	switch mode {
	case .Low:
		return "Low"
	case .Medium:
		return "Medium"
	case .High:
		return "High"
	case .Ultra:
		return "Ultra"
	case .Default:
	}
	return "Default"
}

Render_Quality_Preset_From_String :: proc(value: string) -> (Render_Quality_Preset, bool) {
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	if strings.equal_fold(value, "low") {
		return .Low, true
	}
	if strings.equal_fold(value, "medium") || strings.equal_fold(value, "med") {
		return .Medium, true
	}
	if strings.equal_fold(value, "high") {
		return .High, true
	}
	if strings.equal_fold(value, "ultra") {
		return .Ultra, true
	}
	return .Default, false
}

Render_AA_Mode :: enum u8 {
	Default,
	Off,
	FXAA,
	TAA,
	MSAA2,
	MSAA4,
	MSAA8,
}

Render_AA_Mode_Name :: proc(mode: Render_AA_Mode) -> string {
	switch mode {
	case .Off:
		return "Off"
	case .FXAA:
		return "FXAA"
	case .TAA:
		return "TAA"
	case .MSAA2:
		return "MSAA2"
	case .MSAA4:
		return "MSAA4"
	case .MSAA8:
		return "MSAA8"
	case .Default:
	}
	return "Default"
}

Render_AA_Mode_From_String :: proc(value: string) -> (Render_AA_Mode, bool) {
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	if strings.equal_fold(value, "off") || strings.equal_fold(value, "none") {
		return .Off, true
	}
	if strings.equal_fold(value, "fxaa") {
		return .FXAA, true
	}
	if strings.equal_fold(value, "taa") {
		return .TAA, true
	}
	if strings.equal_fold(value, "msaa2") || strings.equal_fold(value, "msaa") {
		return .MSAA2, true
	}
	if strings.equal_fold(value, "msaa4") {
		return .MSAA4, true
	}
	if strings.equal_fold(value, "msaa8") {
		return .MSAA8, true
	}
	return .Default, false
}

Render_Shadow_Quality :: enum u8 {
	Default,
	Off,
	Low,
	Medium,
	High,
}

Render_Shadow_Quality_Name :: proc(mode: Render_Shadow_Quality) -> string {
	switch mode {
	case .Off:
		return "Off"
	case .Low:
		return "Low"
	case .Medium:
		return "Medium"
	case .High:
		return "High"
	case .Default:
	}
	return "Default"
}

Render_Shadow_Quality_From_String :: proc(value: string) -> (Render_Shadow_Quality, bool) {
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	if strings.equal_fold(value, "off") || strings.equal_fold(value, "none") {
		return .Off, true
	}
	if strings.equal_fold(value, "low") {
		return .Low, true
	}
	if strings.equal_fold(value, "medium") || strings.equal_fold(value, "med") {
		return .Medium, true
	}
	if strings.equal_fold(value, "high") {
		return .High, true
	}
	return .Default, false
}

Render_Toggle :: enum u8 {
	Default,
	Off,
	On,
}

Render_Toggle_Name :: proc(toggle: Render_Toggle) -> string {
	switch toggle {
	case .Off:
		return "Off"
	case .On:
		return "On"
	case .Default:
	}
	return "Default"
}

Render_Toggle_From_String :: proc(value: string) -> (Render_Toggle, bool) {
	if strings.equal_fold(value, "default") || strings.equal_fold(value, "auto") {
		return .Default, true
	}
	if strings.equal_fold(value, "off") || strings.equal_fold(value, "false") || value == "0" {
		return .Off, true
	}
	if strings.equal_fold(value, "on") || strings.equal_fold(value, "true") || value == "1" {
		return .On, true
	}
	return .Default, false
}

Render_Settings :: struct {
	vsync:              bool,
	max_fps:            int,
	backend:            Render_Backend,
	potato:             bool,
	present:            Render_Present_Mode,
	swapchain_images:   int,
	quality_preset:     Render_Quality_Preset,
	render_scale:       f32,
	dynamic_res:        Render_Toggle,
	aa_mode:            Render_AA_Mode,
	shadow_quality:     Render_Shadow_Quality,
	bloom:              Render_Toggle,
	ambient_occlusion:  Render_Toggle,
	screen_reflections: Render_Toggle,
	window_fullscreen:  bool,
	window_borderless:  bool,
	window_lock_size:   bool,
	window_width:       int,
	window_height:      int,
	ui_scale:           f32,
	crash_reporting:    bool,
	audio_volume:       int,
	audio_muted:        bool,
	physics_substeps:   int,
	physics_max_dt:     f32,
}
PAYLOAD_MAX_NATIVE_EXTENSIONS :: 128
PAYLOAD_MAX_NATIVE_EXTENSION_NAME_BYTES :: 255
PAYLOAD_MAX_NATIVE_EXTENSION_MANIFEST_BYTES :: 1024 * 1024
PAYLOAD_MAX_NATIVE_EXTENSION_METADATA_BYTES :: 8 * 1024 * 1024
PROJECT_ASSET_EXPORT_MARKER :: "Kinemium: embedded game with project asset support"
SINGLEPLAYER_EXPORT_MARKER :: "Kinemium: starting embedded single-player game"
EXPORT_FORMAT_MARKER :: "Kinemium: exported bytecode game format support"


ANDROID_APK_PAYLOAD_MARKER :: "Kinemium: game loaded from the APK"
PAYLOAD_TAIL_LEN :: 8
PAYLOAD_LEN_FIELD :: 8
PAYLOAD_TAIL_SIZE :: PAYLOAD_LEN_FIELD + PAYLOAD_TAIL_LEN

Payload_Native_Extension :: struct {
	manifest_json: string,
	library_name:  string,
}

Payload :: struct {
	mode:               target.Mode,
	address:            string,
	port:               u16,
	name:               string,
	map_bytes:          []u8,
	native_extensions:  []Payload_Native_Extension,
	// v3+: render defaults (backend since v4, potato since v5).
	// render_given distinguishes a payload that explicitly turned VSync
	// off from a legacy payload.
	vsync:              bool,
	max_fps:            int,
	backend:            Render_Backend,
	potato:             bool,
	present:            Render_Present_Mode,
	swapchain_images:   int,
	quality_preset:     Render_Quality_Preset,
	render_scale:       f32,
	dynamic_res:        Render_Toggle,
	aa_mode:            Render_AA_Mode,
	shadow_quality:     Render_Shadow_Quality,
	bloom:              Render_Toggle,
	ambient_occlusion:  Render_Toggle,
	screen_reflections: Render_Toggle,
	window_fullscreen:  bool,
	window_borderless:  bool,
	window_lock_size:   bool,
	window_width:       int,
	window_height:      int,
	ui_scale:           f32,
	crash_reporting:    bool,
	audio_volume:       int,
	audio_muted:        bool,
	physics_substeps:   int,
	physics_max_dt:     f32,
	render_given:       bool,
}


payload_self_region: []u8


Payload_Set_Region :: proc(region: []u8) -> bool {
	if _, ok := Payload_Parse_Region(region); !ok {return false}
	payload_self_region = region
	return true
}

Payload_Region :: proc(p: Payload) -> (region: []u8, ok: bool) {
	address_bytes := transmute([]u8)p.address
	name_bytes := transmute([]u8)p.name
	if (len(address_bytes) + len(name_bytes)) > int(max(u16)) ||
	   len(p.native_extensions) > PAYLOAD_MAX_NATIVE_EXTENSIONS {
		return nil, false
	}
	extension_metadata_size := 2
	for extension in p.native_extensions {
		manifest_bytes := transmute([]u8)extension.manifest_json
		library_bytes := transmute([]u8)extension.library_name
		if len(manifest_bytes) == 0 ||
		   len(manifest_bytes) > PAYLOAD_MAX_NATIVE_EXTENSION_MANIFEST_BYTES ||
		   len(library_bytes) == 0 ||
		   len(library_bytes) > PAYLOAD_MAX_NATIVE_EXTENSION_NAME_BYTES {
			return nil, false
		}
		extension_metadata_size += 2 + len(library_bytes) + 4 + len(manifest_bytes)
		if extension_metadata_size > PAYLOAD_MAX_NATIVE_EXTENSION_METADATA_BYTES {
			return nil, false
		}
	}
	max_fps := clamp(p.max_fps, 0, 1000)
	swapchain_images := Render_Swapchain_Images_Valid(p.swapchain_images) ? p.swapchain_images : 0
	render_scale_pct: u16
	if p.render_scale > 0 {render_scale_pct = u16(clamp(int(p.render_scale * 100 + 0.5), 25, 200))}
	ui_scale_pct: u8
	if p.ui_scale > 0 {ui_scale_pct = u8(clamp(int(p.ui_scale * 100 + 0.5), 50, 300))}
	window_flags: u8
	if p.window_fullscreen {window_flags |= 1}
	if p.window_borderless {window_flags |= 2}
	if p.window_lock_size {window_flags |= 4}
	physics_substeps :=
		(p.physics_substeps >= 1 && p.physics_substeps <= 8) ? p.physics_substeps : 0
	physics_max_dt_ms: u16
	if p.physics_max_dt >
	   0 {physics_max_dt_ms = u16(clamp(int(p.physics_max_dt * 1000 + 0.5), 1, 1000))}
	region = make(
		[]u8,
		8 +
		1 +
		1 +
		1 +
		2 +
		2 +
		len(address_bytes) +
		2 +
		len(name_bytes) +
		4 +
		len(p.map_bytes) +
		extension_metadata_size +
		28,
	)
	offset := 0
	copy(region[offset:], PAYLOAD_MAGIC); offset += 8
	region[offset] = PAYLOAD_VERSION; offset += 1
	region[offset] = u8(p.mode); offset += 1
	region[offset] = 0; offset += 1
	payload_write_le_u16(region, offset, p.port); offset += 2
	payload_write_le_u16(region, offset, u16(len(address_bytes))); offset += 2
	copy(region[offset:], address_bytes); offset += len(address_bytes)
	payload_write_le_u16(region, offset, u16(len(name_bytes))); offset += 2
	copy(region[offset:], name_bytes); offset += len(name_bytes)
	payload_write_le_u32(region, offset, u32(len(p.map_bytes))); offset += 4
	copy(region[offset:], p.map_bytes); offset += len(p.map_bytes)
	payload_write_le_u16(region, offset, u16(len(p.native_extensions))); offset += 2
	for extension in p.native_extensions {
		manifest_bytes := transmute([]u8)extension.manifest_json
		library_bytes := transmute([]u8)extension.library_name
		payload_write_le_u16(region, offset, u16(len(library_bytes))); offset += 2
		copy(region[offset:], library_bytes); offset += len(library_bytes)
		payload_write_le_u32(region, offset, u32(len(manifest_bytes))); offset += 4
		copy(region[offset:], manifest_bytes); offset += len(manifest_bytes)
	}
	region[offset] = u8(1 if p.vsync else 0); offset += 1
	payload_write_le_u16(region, offset, u16(max_fps)); offset += 2
	region[offset] = u8(p.backend); offset += 1
	region[offset] = u8(1 if p.potato else 0); offset += 1
	region[offset] = u8(p.present); offset += 1
	region[offset] = u8(swapchain_images); offset += 1
	region[offset] = u8(p.quality_preset); offset += 1
	payload_write_le_u16(region, offset, render_scale_pct); offset += 2
	region[offset] = u8(p.dynamic_res); offset += 1
	region[offset] = u8(p.aa_mode); offset += 1
	region[offset] = u8(p.shadow_quality); offset += 1
	region[offset] = u8(p.bloom); offset += 1
	region[offset] = u8(p.ambient_occlusion); offset += 1
	region[offset] = u8(p.screen_reflections); offset += 1
	region[offset] = window_flags; offset += 1
	payload_write_le_u16(region, offset, u16(clamp(p.window_width, 0, 65535))); offset += 2
	payload_write_le_u16(region, offset, u16(clamp(p.window_height, 0, 65535))); offset += 2
	region[offset] = ui_scale_pct; offset += 1
	region[offset] = u8(1 if p.crash_reporting else 0); offset += 1
	region[offset] = u8(clamp(p.audio_volume, 0, 100) + 1); offset += 1
	region[offset] = u8(1 if p.audio_muted else 0); offset += 1
	region[offset] = u8(physics_substeps); offset += 1
	payload_write_le_u16(region, offset, physics_max_dt_ms); offset += 2
	return region, true
}

Payload_Parse_Region :: proc(region: []u8) -> (payload: Payload, ok: bool) {
	if len(region) < 8 + 1 + 1 + 1 + 2 + 2 + 2 + 4 {
		return {}, false
	}
	offset := 0
	if string(region[0:8]) != PAYLOAD_MAGIC {
		return {}, false
	}
	offset = 8
	version := region[offset]
	if version != PAYLOAD_VERSION &&
	   version != PAYLOAD_V6_VERSION &&
	   version != PAYLOAD_V5_VERSION &&
	   version != PAYLOAD_V4_VERSION &&
	   version != PAYLOAD_V3_VERSION &&
	   version != PAYLOAD_V2_VERSION &&
	   version != PAYLOAD_LEGACY_VERSION {
		return {}, false
	}
	offset += 1
	mode_value := region[offset]
	offset += 1
	offset += 1
	if mode_value > u8(target.Mode.Server) && mode_value != u8(target.Mode.Singleplayer) {
		return {}, false
	}
	payload.port = payload_read_le_u16(region, offset); offset += 2
	address_len := int(payload_read_le_u16(region, offset)); offset += 2
	if offset + address_len + 2 + 4 > len(region) {
		return {}, false
	}
	payload.address = string(region[offset:offset + address_len]); offset += address_len
	name_len := int(payload_read_le_u16(region, offset)); offset += 2
	if offset + name_len + 4 > len(region) {
		return {}, false
	}
	payload.name = string(region[offset:offset + name_len]); offset += name_len
	map_len := int(payload_read_le_u32(region, offset)); offset += 4
	if offset + map_len > len(region) {
		return {}, false
	}
	payload.map_bytes = region[offset:offset + map_len]
	offset += map_len
	payload.mode = target.Mode(mode_value)
	if version == PAYLOAD_LEGACY_VERSION {
		return payload, offset == len(region)
	}
	if offset + 2 > len(region) {return {}, false}
	extension_count := int(payload_read_le_u16(region, offset)); offset += 2
	if extension_count > PAYLOAD_MAX_NATIVE_EXTENSIONS {return {}, false}
	if extension_count > 0 {
		payload.native_extensions = make([]Payload_Native_Extension, extension_count)
	}
	metadata_size := 0
	for index in 0 ..< extension_count {
		if offset + 2 > len(region) {
			delete(payload.native_extensions)
			return {}, false
		}
		library_name_len := int(payload_read_le_u16(region, offset)); offset += 2
		if library_name_len == 0 ||
		   library_name_len > PAYLOAD_MAX_NATIVE_EXTENSION_NAME_BYTES ||
		   offset + library_name_len + 4 > len(region) {
			delete(payload.native_extensions)
			return {}, false
		}
		library_name := string(region[offset:offset + library_name_len])
		offset += library_name_len
		manifest_len := int(payload_read_le_u32(region, offset)); offset += 4
		if manifest_len == 0 ||
		   manifest_len > PAYLOAD_MAX_NATIVE_EXTENSION_MANIFEST_BYTES ||
		   offset + manifest_len > len(region) {
			delete(payload.native_extensions)
			return {}, false
		}
		metadata_size += library_name_len + manifest_len
		if metadata_size > PAYLOAD_MAX_NATIVE_EXTENSION_METADATA_BYTES {
			delete(payload.native_extensions)
			return {}, false
		}
		payload.native_extensions[index] = Payload_Native_Extension {
			manifest_json = string(region[offset:offset + manifest_len]),
			library_name  = library_name,
		}
		offset += manifest_len
	}
	if version == PAYLOAD_V3_VERSION ||
	   version == PAYLOAD_V4_VERSION ||
	   version == PAYLOAD_V5_VERSION ||
	   version == PAYLOAD_V6_VERSION ||
	   version == PAYLOAD_VERSION {
		trailer := 28
		if version ==
		   PAYLOAD_V3_VERSION {trailer = 3} else if version == PAYLOAD_V4_VERSION {trailer = 4} else if version == PAYLOAD_V5_VERSION {trailer = 5} else if version == PAYLOAD_V6_VERSION {trailer = 7}
		if offset + trailer != len(region) {
			delete(payload.native_extensions)
			return {}, false
		}
		payload.vsync = region[offset] != 0
		payload.max_fps = int(payload_read_le_u16(region, offset + 1))
		payload.render_given = true
		payload.crash_reporting = true
		payload.audio_volume = 100
		if version == PAYLOAD_V4_VERSION ||
		   version == PAYLOAD_V5_VERSION ||
		   version == PAYLOAD_V6_VERSION ||
		   version == PAYLOAD_VERSION {
			backend_value := Render_Backend(region[offset + 3])
			if backend_value > .OpenGL {
				delete(payload.native_extensions)
				return {}, false
			}
			payload.backend = backend_value
		}
		if version == PAYLOAD_V5_VERSION ||
		   version == PAYLOAD_V6_VERSION ||
		   version == PAYLOAD_VERSION {
			payload.potato = region[offset + 4] != 0
		}
		if version == PAYLOAD_V6_VERSION || version == PAYLOAD_VERSION {
			present_value := Render_Present_Mode(region[offset + 5])
			images_value := int(region[offset + 6])
			if present_value > .Fast || !Render_Swapchain_Images_Valid(images_value) {
				delete(payload.native_extensions)
				return {}, false
			}
			payload.present = present_value
			payload.swapchain_images = images_value
		}
		if version == PAYLOAD_VERSION {
			quality_value := Render_Quality_Preset(region[offset + 7])
			scale_pct := int(payload_read_le_u16(region, offset + 8))
			dyn_value := Render_Toggle(region[offset + 10])
			aa_value := Render_AA_Mode(region[offset + 11])
			shadow_value := Render_Shadow_Quality(region[offset + 12])
			bloom_value := Render_Toggle(region[offset + 13])
			ao_value := Render_Toggle(region[offset + 14])
			ssr_value := Render_Toggle(region[offset + 15])
			window_flags := region[offset + 16]
			volume_value := int(region[offset + 23])
			substeps_value := int(region[offset + 25])
			max_dt_ms := int(payload_read_le_u16(region, offset + 26))
			if quality_value > .Ultra ||
			   scale_pct > 200 ||
			   dyn_value > .On ||
			   aa_value > .MSAA8 ||
			   shadow_value > .High ||
			   bloom_value > .On ||
			   ao_value > .On ||
			   ssr_value > .On ||
			   volume_value > 101 ||
			   (substeps_value != 0 && (substeps_value < 1 || substeps_value > 8)) ||
			   max_dt_ms > 1000 {
				delete(payload.native_extensions)
				return {}, false
			}
			payload.quality_preset = quality_value
			if scale_pct > 0 {payload.render_scale = f32(scale_pct) / 100}
			payload.dynamic_res = dyn_value
			payload.aa_mode = aa_value
			payload.shadow_quality = shadow_value
			payload.bloom = bloom_value
			payload.ambient_occlusion = ao_value
			payload.screen_reflections = ssr_value
			payload.window_fullscreen = window_flags & 1 != 0
			payload.window_borderless = window_flags & 2 != 0
			payload.window_lock_size = window_flags & 4 != 0
			payload.window_width = int(payload_read_le_u16(region, offset + 17))
			payload.window_height = int(payload_read_le_u16(region, offset + 19))
			if region[offset + 21] != 0 {payload.ui_scale = f32(region[offset + 21]) / 100}
			payload.crash_reporting = region[offset + 22] != 0
			if volume_value > 0 {payload.audio_volume = volume_value - 1}
			payload.audio_muted = region[offset + 24] != 0
			payload.physics_substeps = substeps_value
			if max_dt_ms > 0 {payload.physics_max_dt = f32(max_dt_ms) / 1000}
		}
		return payload, true
	}
	if offset != len(region) {
		delete(payload.native_extensions)
		return {}, false
	}
	return payload, true
}

payload_write_le_u16 :: proc(buf: []u8, offset: int, value: u16) {
	buf[offset] = u8(value)
	buf[offset + 1] = u8(value >> 8)
}

payload_write_le_u32 :: proc(buf: []u8, offset: int, value: u32) {
	buf[offset] = u8(value)
	buf[offset + 1] = u8(value >> 8)
	buf[offset + 2] = u8(value >> 16)
	buf[offset + 3] = u8(value >> 24)
}

payload_write_le_u64 :: proc(buf: []u8, offset: int, value: u64) {
	for i in 0 ..< 8 {
		buf[offset + i] = u8(value >> (8 * u64(i)))
	}
}

payload_read_le_u16 :: proc(buf: []u8, offset: int) -> u16 {
	return u16(buf[offset]) | u16(buf[offset + 1]) << 8
}

payload_read_le_u32 :: proc(buf: []u8, offset: int) -> u32 {
	return(
		u32(buf[offset]) |
		u32(buf[offset + 1]) << 8 |
		u32(buf[offset + 2]) << 16 |
		u32(buf[offset + 3]) << 24 \
	)
}

payload_read_le_u64 :: proc(buf: []u8, offset: int) -> u64 {
	result: u64
	for i in 0 ..< 8 {
		result |= u64(buf[offset + i]) << (8 * u64(i))
	}
	return result
}

Payload_Append :: proc(template: []u8, payload: Payload) -> (out: []u8, ok: bool) {
	region, region_ok := Payload_Region(payload)
	if !region_ok {
		return nil, false
	}
	defer delete(region)
	out = make([]u8, len(template) + len(region) + PAYLOAD_TAIL_SIZE)
	copy(out, template)
	copy(out[len(template):], region)
	payload_write_le_u64(out, len(template) + len(region), u64(len(region)))
	copy(out[len(out) - PAYLOAD_TAIL_LEN:], PAYLOAD_MAGIC)
	return out, true
}

Payload_Read_Back :: proc(file_bytes: []u8) -> (payload: Payload, ok: bool) {
	if len(file_bytes) < PAYLOAD_TAIL_SIZE {
		return {}, false
	}
	tail := file_bytes[len(file_bytes) - PAYLOAD_TAIL_SIZE:]
	if string(tail[PAYLOAD_LEN_FIELD:]) != PAYLOAD_MAGIC {
		return {}, false
	}
	total := payload_read_le_u64(tail, 0)
	if total > u64(len(file_bytes) - PAYLOAD_TAIL_SIZE) {
		return {}, false
	}
	region_left := len(file_bytes) - PAYLOAD_TAIL_SIZE - int(total)
	region := file_bytes[region_left:region_left + int(total)]
	return Payload_Parse_Region(region)
}
