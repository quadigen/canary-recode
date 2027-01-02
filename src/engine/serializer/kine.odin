package serializer

import assetstore "../assetstore"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:bytes"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:sort"
import "core:strings"

KINE_MAGIC :: "KINE"
KINE_VERSION :: 16
KINE_TERRAIN_VARIANT_VERSION :: 14
KINE_EXPORT_VERSION :: 17
KINE_MAX_VERSION :: 17
KINE_EXPORT_VERSION_LEGACY :: 13
KINE_EXPORT_VERSION_PREVIOUS :: 15
KINE_COMPACT_VERSION :: 16

is_export_version :: proc(version: u8) -> bool {
	return(
		version == u8(KINE_EXPORT_VERSION_LEGACY) ||
		version == u8(KINE_EXPORT_VERSION_PREVIOUS) ||
		version == u8(KINE_EXPORT_VERSION) \
	)
}

KINE_POOL_STRING_MAX :: 256
KINE_SCENE_VERSION :: 12
KINE_SYMBOL_VERSION :: 11
KINE_TERRAIN_RAYMARCH_VERSION :: 10
KINE_DOUBLE_COORDINATE_VERSION :: 9
KINE_REFERENCE_VERSION :: 8
KINE_MATERIAL_VARIANT_VERSION :: 7


KINE_EXTENSION_VERSION :: 6


KINE_FONT_VERSION :: 5


KINE_TERRAIN_VERSION :: 4


KINE_ASSET_VERSION :: 3


KINE_LEGACY_VERSION :: 2


KINE_MAX_FONT_BYTES :: 32 * 1024 * 1024

KINE_MAX_STRING_LENGTH :: 64 * 1024 * 1024

KINE_MAX_SYMBOL_COUNT :: 1 << 20


KINE_MAX_INSTANCE_DEPTH :: 256

KINE_MIN_INSTANCE_RECORD_BYTES :: 2 + 1 + 16 + 4 + 4 + 4
KINE_MAX_TREE_BYTES :: 512 * 1024 * 1024
KINE_MAX_STREAM_BYTES :: assetstore.MAX_ASSET_TOTAL_BYTES + KINE_MAX_TREE_BYTES

READ_ONLY_PROPERTIES := [?]string {
	"Parent",
	"LastError",
	"Compiled",
	"ShaderCompiled",
	"ShaderError",
	"AbsolutePosition",
	"AbsoluteSize",
	"TextBounds",
	"ContentText",
	"AbsoluteContentSize",
	"AbsoluteCanvasSize",
	"AbsoluteWindowSize",
	"AbsoluteCellCount",
	"AbsoluteCellSize",
	"PositionCallback",
	"IsLoaded",
	"Grounded",
	"CurrentPhysicalProperties",
}

Value_Tag :: enum u8 {
	Nil,
	Boolean,
	Number,
	Integer,
	String,
	Vector3,
	Userdata,
	EnumItem,
	ExtensionDatatype = 18,
	InstanceReference = 19,
	ScriptBytecode = 20,
	CompactNumber = 21,
}

Datatype_Id :: enum u16 {
	Axes,
	BrickColor,
	CFrame,
	Color3,
	ColorSequence,
	Content,
	DateTime,
	Faces,
	Font,
	NumberRange,
	NumberSequence,
	PathWaypoint,
	PhysicalProperties,
	Quaternion,
	Region3,
	Region3int16,
	SecurityCapabilities,
	TweenInfo,
	UDim,
	UDim2,
	UniqueId,
	Vector2,
	Vector2int16,
	Vector3,
	Vector3int16,
	Rect,
	Animated,
	Spline,
	InstanceHandle,
}


Datatype_Id_Name :: proc(id: Datatype_Id) -> string {
	switch id {
	case .Axes:
		return "Axes"
	case .BrickColor:
		return "BrickColor"
	case .CFrame:
		return "CFrame"
	case .Color3:
		return "Color3"
	case .ColorSequence:
		return "ColorSequence"
	case .Animated:
		return "Animated"
	case .Content:
		return "Content"
	case .DateTime:
		return "DateTime"
	case .Faces:
		return "Faces"
	case .Font:
		return "Font"
	case .NumberRange:
		return "NumberRange"
	case .NumberSequence:
		return "NumberSequence"
	case .PathWaypoint:
		return "PathWaypoint"
	case .PhysicalProperties:
		return "PhysicalProperties"
	case .Quaternion:
		return "Quaternion"
	case .Region3:
		return "Region3"
	case .Region3int16:
		return "Region3int16"
	case .SecurityCapabilities:
		return "SecurityCapabilities"
	case .TweenInfo:
		return "TweenInfo"
	case .UDim:
		return "UDim"
	case .UDim2:
		return "UDim2"
	case .UniqueId:
		return "UniqueId"
	case .Vector2:
		return "Vector2"
	case .Vector2int16:
		return "Vector2int16"
	case .Vector3:
		return "Vector3"
	case .Vector3int16:
		return "Vector3int16"
	case .Rect:
		return "Rect"
	case .Spline:
		return "Spline"
	case .InstanceHandle:
		return "InstanceHandle"
	}
	return fmt.tprintf("datatype #%d", int(id))
}

Native_Imported_Key :: struct {
	class:    ^classes.Class_Info,
	property: string,
}

Writer :: struct {
	data:               [dynamic]u8,
	exclude_child:      proc(parent: ^classes.Object, object: ^classes.Object) -> bool,
	used_ids:           [dynamic]string,
	used_seen:          map[string]bool,
	class_properties:   map[^classes.Class_Info][dynamic]string,
	// Whether a class implements an imported property itself, by class and name.
	native_imported:    map[Native_Imported_Key]bool,
	symbol_indices:     map[string]u32,
	symbols:            [dynamic]string,
	embed_assets:       bool,
	script_asset_root:  string,
	project_files:      map[string]bool,
	path_assets:        map[string]assetstore.Asset,
	script_assets_seen: map[string]bool,
	version:            u8,
	replicated_value:   bool,
	warn:               string,
	fatal:              Error,
	instance_indices:   map[^classes.Object]u32,
	instance_patches:   [dynamic]Instance_Reference_Patch,
	root:               ^classes.Object,
	root_is_container:  bool,
	live_editables:     bool,
	editable_uris:      map[^classes.Object]string,
	bytecode_pool:      [dynamic][]u8,
	bytecode_indices:   map[string]u32,
	strings:            [dynamic]string,
	string_indices:     map[string]u32,
	pool_strings:       bool,
}

Instance_Reference_Patch :: struct {
	offset: int,
	target: ^classes.Object,
	padded: bool,
}

Pending_Instance_Reference :: struct {
	object:     ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	key:        string,
	index:      u32,
}

Loaded_Service_Property :: struct {
	name:      string,
	value_ref: i32,
}

Loaded_Service_Properties :: map[^classes.Object][dynamic]Loaded_Service_Property

Loaded_Service_Properties_Destroy :: proc(L: ^vm.State, properties: Loaded_Service_Properties) {
	for _, entries in properties {
		for entry in entries {
			delete(entry.name)
			vm.ReleaseValue(L, entry.value_ref)
		}
		delete(entries)
	}
	delete(properties)
}

Reader :: struct {
	data:                []u8,
	kept_assets:         ^[dynamic]string,
	terrain_setup:       string,
	pos:                 int,
	version:             u8,
	replicated_value:    bool,
	fresh_unique_ids:    bool,
	err:                 Error,
	instances:           [dynamic]^classes.Object,
	instance_references: [dynamic]Pending_Instance_Reference,
	service_properties:  ^Loaded_Service_Properties,
	symbols:             [dynamic]string,
	bytecode_pool:       [dynamic][]u8,
	strings:             [dynamic]string,
	missing_classes:     ^[dynamic]string,
	live_editables:      bool,
	pending:             Pending_Value,
	pending_values:      [dynamic]Pending_Value,
	editable_payloads:   map[string][]u8,
	editables:           map[string]^classes.Object,
	saved_ids:           map[datatypes.UniqueId]^classes.Object,
}


write_u8 :: proc(w: ^Writer, value: u8) {
	append(&w.data, value)
}

write_u16 :: proc(w: ^Writer, value: u16) {
	bytes := transmute([2]u8)value
	append(&w.data, bytes[0], bytes[1])
}

write_u32 :: proc(w: ^Writer, value: u32) {
	bytes := transmute([4]u8)value
	append(&w.data, bytes[0], bytes[1], bytes[2], bytes[3])
}

write_var_u32 :: proc(w: ^Writer, value: u32) {
	remaining := value
	for remaining >= 0x80 {
		write_u8(w, u8(remaining) | 0x80)
		remaining >>= 7
	}
	write_u8(w, u8(remaining))
}

write_var_u64 :: proc(w: ^Writer, value: u64) {
	remaining := value
	for remaining >= 0x80 {
		write_u8(w, u8(remaining) | 0x80)
		remaining >>= 7
	}
	write_u8(w, u8(remaining))
}

write_var_i64 :: proc(w: ^Writer, value: i64) {
	bits := transmute(u64)value
	sign: u64 = 0
	if bits >> 63 != 0 {sign = max(u64)}
	write_var_u64(w, (bits << 1) ~ sign)
}

write_packed_u32 :: proc(w: ^Writer, value: u32) {
	if w.version >= KINE_COMPACT_VERSION {
		write_var_u32(w, value)
	} else {
		write_u32(w, value)
	}
}

write_packed_i64 :: proc(w: ^Writer, value: i64) {
	if w.version >= KINE_COMPACT_VERSION {
		write_var_i64(w, value)
	} else {
		write_i64(w, value)
	}
}

write_packed_i32 :: proc(w: ^Writer, value: i32) {
	if w.version >= KINE_COMPACT_VERSION {
		write_var_i64(w, i64(value))
	} else {
		write_i32(w, value)
	}
}

write_u64 :: proc(w: ^Writer, value: u64) {
	bytes := transmute([8]u8)value
	append(&w.data, ..bytes[:])
}

write_i16 :: proc(w: ^Writer, value: i16) {
	write_u16(w, transmute(u16)value)
}

write_i32 :: proc(w: ^Writer, value: i32) {
	write_u32(w, transmute(u32)value)
}

write_i64 :: proc(w: ^Writer, value: i64) {
	write_u64(w, transmute(u64)value)
}

write_f32 :: proc(w: ^Writer, value: f32) {
	write_u32(w, transmute(u32)value)
}

write_f64 :: proc(w: ^Writer, value: f64) {
	write_u64(w, transmute(u64)value)
}

write_string :: proc(w: ^Writer, value: string) {
	write_var_u32(w, u32(len(value)))
	append(&w.data, ..transmute([]u8)value)
}


write_symbol :: proc(w: ^Writer, value: string) {
	if w.version < KINE_SYMBOL_VERSION {
		write_string(w, value)
		return
	}
	if index, exists := w.symbol_indices[value]; exists {
		write_var_u32(w, index * 2 + 1)
		return
	}
	if len(w.symbols) >= KINE_MAX_SYMBOL_COUNT {


		write_var_u32(w, max(u32))
		write_string(w, value)
		return
	}
	write_var_u32(w, u32(len(value)) * 2)
	append(&w.data, ..transmute([]u8)value)
	owned := strings.clone(value)
	w.symbol_indices[owned] = u32(len(w.symbols))
	append(&w.symbols, owned)
}


rollback_write :: proc(w: ^Writer, data_offset, symbol_count, string_count, patch_count: int) {
	resize(&w.data, data_offset)
	for len(w.symbols) > symbol_count {
		last := len(w.symbols) - 1
		value := w.symbols[last]
		delete_key(&w.symbol_indices, value)
		delete(value)
		resize(&w.symbols, last)
	}
	for len(w.strings) > string_count {
		last := len(w.strings) - 1
		value := w.strings[last]
		delete_key(&w.string_indices, value)
		delete(value)
		resize(&w.strings, last)
	}
	resize(&w.instance_patches, patch_count)
}

write_string_pooled :: proc(w: ^Writer, value: string) {
	if w.version < KINE_COMPACT_VERSION {
		write_string(w, value)
		return
	}
	if !w.pool_strings ||
	   len(value) > KINE_POOL_STRING_MAX ||
	   len(w.strings) >= KINE_MAX_SYMBOL_COUNT {
		write_var_u32(w, max(u32))
		write_string(w, value)
		return
	}
	if w.string_indices == nil {
		w.string_indices = make(map[string]u32)
	}
	if index, exists := w.string_indices[value]; exists {
		write_var_u32(w, index * 2 + 1)
		return
	}
	write_var_u32(w, u32(len(value)) * 2)
	append(&w.data, ..transmute([]u8)value)
	owned := strings.clone(value)
	w.string_indices[owned] = u32(len(w.strings))
	append(&w.strings, owned)
}

insert_bytes_at :: proc(w: ^Writer, pos: int, data: []u8) {
	count := len(data)
	if count == 0 {return}
	old_len := len(w.data)
	resize(&w.data, old_len + count)
	for i := old_len - 1; i >= pos; i -= 1 {
		w.data[i + count] = w.data[i]
	}
	copy(w.data[pos:pos + count], data)
	for patch_index := len(w.instance_patches) - 1; patch_index >= 0; patch_index -= 1 {
		patch := &w.instance_patches[patch_index]
		if patch.offset < pos {break}
		patch.offset += count
	}
}

insert_packed_u32 :: proc(w: ^Writer, pos: int, value: u32) {
	encoded: [5]u8
	n := 0
	remaining := value
	for remaining >= 0x80 {
		encoded[n] = u8(remaining) | 0x80
		n += 1
		remaining >>= 7
	}
	encoded[n] = u8(remaining)
	n += 1
	insert_bytes_at(w, pos, encoded[:n])
}


patch_u32 :: proc(w: ^Writer, offset: int, value: u32) {
	bytes := transmute([4]u8)value
	for i in 0 ..< 4 {
		w.data[offset + i] = bytes[i]
	}
}


read_bytes :: proc(r: ^Reader, count: int) -> ([]u8, bool) {
	if r == nil {
		return nil, false
	}
	if count < 0 {
		return nil, reader_fail(r, .Malformed_Record, "negative read of %d bytes", count)
	}


	available := len(r.data) - r.pos
	if count > available {
		return nil, reader_fail(
			r,
			.Truncated,
			"stream ended while reading %d byte(s); only %d remain",
			count,
			available,
		)
	}
	result := r.data[r.pos:r.pos + count]
	r.pos += count
	return result, true
}

read_u8 :: proc(r: ^Reader) -> (u8, bool) {
	bytes, ok := read_bytes(r, 1)
	if !ok {
		return 0, false
	}
	return bytes[0], true
}

read_u16 :: proc(r: ^Reader) -> (u16, bool) {
	bytes, ok := read_bytes(r, 2)
	if !ok {
		return 0, false
	}
	return transmute(u16)[2]u8{bytes[0], bytes[1]}, true
}

read_u32 :: proc(r: ^Reader) -> (u32, bool) {
	bytes, ok := read_bytes(r, 4)
	if !ok {
		return 0, false
	}
	return transmute(u32)[4]u8{bytes[0], bytes[1], bytes[2], bytes[3]}, true
}

read_var_u32 :: proc(r: ^Reader) -> (u32, bool) {
	value: u32
	for shift: u32 = 0; shift < 35; shift += 7 {
		byte, ok := read_u8(r)
		if !ok {

			return 0, false
		}
		if shift == 28 && byte > 0x0f {
			return 0, reader_fail(r, .Malformed_Record, "varuint is longer than 32 bits")
		}
		value |= u32(byte & 0x7f) << shift
		if byte & 0x80 == 0 {return value, true}
	}
	return 0, reader_fail(r, .Malformed_Record, "varuint did not terminate within 5 bytes")
}

read_var_u64 :: proc(r: ^Reader) -> (u64, bool) {
	value: u64
	for shift: u64 = 0; shift < 70; shift += 7 {
		byte, ok := read_u8(r)
		if !ok {return 0, false}
		if shift == 63 && byte > 1 {
			return 0, reader_fail(r, .Malformed_Record, "varuint is longer than 64 bits")
		}
		value |= u64(byte & 0x7f) << shift
		if byte & 0x80 == 0 {return value, true}
	}
	return 0, reader_fail(r, .Malformed_Record, "varuint did not terminate within 10 bytes")
}

read_var_i64 :: proc(r: ^Reader) -> (i64, bool) {
	value, ok := read_var_u64(r)
	if !ok {return 0, false}
	decoded := value >> 1
	if value & 1 != 0 {decoded = ~decoded}
	return transmute(i64)decoded, true
}

read_packed_u32 :: proc(r: ^Reader) -> (u32, bool) {
	if r.version >= KINE_COMPACT_VERSION {return read_var_u32(r)}
	return read_u32(r)
}

read_packed_i64 :: proc(r: ^Reader) -> (i64, bool) {
	if r.version >= KINE_COMPACT_VERSION {return read_var_i64(r)}
	return read_i64(r)
}

read_packed_i32 :: proc(r: ^Reader) -> (i32, bool) {
	if r.version >= KINE_COMPACT_VERSION {
		value, ok := read_var_i64(r)
		if !ok {return 0, false}
		if value < i64(min(i32)) || value > i64(max(i32)) {
			return 0, reader_fail(r, .Malformed_Record, "packed integer is out of range")
		}
		return i32(value), true
	}
	return read_i32(r)
}

read_u64 :: proc(r: ^Reader) -> (u64, bool) {
	bytes, ok := read_bytes(r, 8)
	if !ok {
		return 0, false
	}
	return transmute(u64)[8]u8 {
			bytes[0],
			bytes[1],
			bytes[2],
			bytes[3],
			bytes[4],
			bytes[5],
			bytes[6],
			bytes[7],
		},
		true
}

read_i16 :: proc(r: ^Reader) -> (i16, bool) {
	value, ok := read_u16(r)
	return transmute(i16)value, ok
}

read_i32 :: proc(r: ^Reader) -> (i32, bool) {
	value, ok := read_u32(r)
	return transmute(i32)value, ok
}

read_i64 :: proc(r: ^Reader) -> (i64, bool) {
	value, ok := read_u64(r)
	return transmute(i64)value, ok
}

read_f32 :: proc(r: ^Reader) -> (f32, bool) {
	value, ok := read_u32(r)
	return transmute(f32)value, ok
}

PATH2D_POINT_BYTES :: 3 * 4 * 4


read_ray_value :: proc(r: ^Reader, object: ^classes.Object) -> bool {
	tag, tag_ok := read_u8(r)
	length, length_ok := read_var_u32(r)
	if !tag_ok || !length_ok || tag != u8(Value_Tag.String) || length != 48 {return false}
	values: [6]f64
	for &value in values {
		ok: bool
		value, ok = read_f64(r)
		if !ok {return false}
	}
	(cast(^classes.RayValue)object).value = datatypes.Ray {
		Origin = {values[0], values[1], values[2]},
		Direction = {values[3], values[4], values[5]},
	}
	return true
}

read_syntax_rules :: proc(r: ^Reader, object: ^classes.Object) -> bool {
	tag, tag_ok := read_u8(r)
	length, length_ok := read_var_u32(r)
	if !tag_ok ||
	   !length_ok ||
	   tag != u8(Value_Tag.String) ||
	   int(length) > len(r.data) - r.pos {return false}
	finish := r.pos + int(length)
	for r.pos < finish {
		kind, kind_ok := read_u8(r)
		red, red_ok := read_f32(r)
		green, green_ok := read_f32(r)
		blue, blue_ok := read_f32(r)
		head_length, head_length_ok := read_u32(r)
		tail_length, tail_length_ok := read_u32(r)
		if !kind_ok ||
		   !red_ok ||
		   !green_ok ||
		   !blue_ok ||
		   !head_length_ok ||
		   !tail_length_ok ||
		   kind > u8(max(classes.Syntax_Rule_Kind)) ||
		   u64(head_length) + u64(tail_length) > u64(max(finish - r.pos, 0)) {return false}
		head, head_ok := read_bytes(r, int(head_length))
		tail, tail_ok := read_bytes(r, int(tail_length))
		if !head_ok || !tail_ok {return false}
		classes.SyntaxHighlighter_Restore_Rule(
			object,
			classes.Syntax_Rule_Kind(kind),
			{R = red, G = green, B = blue},
			string(head),
			string(tail),
		)
	}
	return r.pos == finish
}

read_path2d_control_points :: proc(r: ^Reader, object: ^classes.Object) -> bool {
	tag, tag_ok := read_u8(r)
	length, length_ok := read_var_u32(r)
	if !tag_ok ||
	   !length_ok ||
	   tag != u8(Value_Tag.String) ||
	   length % PATH2D_POINT_BYTES != 0 ||
	   length > classes.PATH2D_MAX_CONTROL_POINTS * PATH2D_POINT_BYTES ||
	   int(length) > len(r.data) - r.pos {
		return false
	}
	count := int(length / PATH2D_POINT_BYTES)
	points := make([]datatypes.Path2DControlPoint, count, context.temp_allocator)
	for i in 0 ..< count {
		values: [12]f32
		for j in 0 ..< 12 {
			value, ok := read_f32(r)
			if !ok || math.is_nan(value) || math.is_inf(value) {return false}
			values[j] = value
		}
		points[i] = datatypes.Path2DControlPoint {
			Position     = {values[0], values[1], values[2], values[3]},
			LeftTangent  = {values[4], values[5], values[6], values[7]},
			RightTangent = {values[8], values[9], values[10], values[11]},
		}
	}
	classes.Path2D_Set_Control_Points(object, points)
	return true
}

read_f64 :: proc(r: ^Reader) -> (f64, bool) {
	value, ok := read_u64(r)
	return transmute(f64)value, ok
}

read_string_view :: proc(r: ^Reader) -> (string, bool) {
	length_offset := r.pos
	length, ok := read_var_u32(r)
	if !ok {return "", false}
	available := len(r.data) - r.pos
	if length > KINE_MAX_STRING_LENGTH {
		return "", reader_fail_at(
			r,
			.Malformed_Record,
			length_offset,
			"string declares %d bytes, over the %d byte limit",
			length,
			KINE_MAX_STRING_LENGTH,
		)
	}
	if u64(length) > u64(available) {
		return "", reader_fail_at(
			r,
			.Truncated,
			length_offset,
			"string declares %d bytes but only %d remain in the stream",
			length,
			available,
		)
	}
	bytes, bytes_ok := read_bytes(r, int(length))
	if !bytes_ok {return "", false}
	return string(bytes), true
}

read_string :: proc(r: ^Reader) -> (string, bool) {
	value, ok := read_string_view(r)
	if !ok {return "", false}
	return strings.clone(value), true
}


read_symbol :: proc(r: ^Reader) -> (string, bool) {


	if r.version < KINE_SYMBOL_VERSION {return read_string_view(r)}
	start := r.pos
	code, ok := read_var_u32(r)
	if !ok {return "", false}
	if code == max(u32) {
		return read_string_view(r)
	}
	if code & 1 != 0 {
		index := int(code >> 1)
		if index >= len(r.symbols) {
			return "", reader_fail_at(
				r,
				.Malformed_Record,
				start,
				"metadata symbol index %d is undefined (only %d symbols precede it)",
				index,
				len(r.symbols),
			)
		}
		return r.symbols[index], true
	}
	length := int(code >> 1)
	if length > KINE_MAX_STRING_LENGTH {
		return "", reader_fail_at(
			r,
			.Malformed_Record,
			start,
			"metadata symbol exceeds the %d byte string limit",
			KINE_MAX_STRING_LENGTH,
		)
	}
	if len(r.symbols) >= KINE_MAX_SYMBOL_COUNT {
		return "", reader_fail_at(
			r,
			.Malformed_Record,
			start,
			"metadata symbol dictionary exceeds %d entries",
			KINE_MAX_SYMBOL_COUNT,
		)
	}
	bytes, valid := read_bytes(r, length)
	if !valid {return "", false}
	value := string(bytes)
	append(&r.symbols, value)
	return value, true
}

read_pooled_string :: proc(r: ^Reader) -> (string, bool) {
	start := r.pos
	code, ok := read_var_u32(r)
	if !ok {return "", false}
	if code == max(u32) {
		return read_string_view(r)
	}
	if code & 1 != 0 {
		index := int(code >> 1)
		if index >= len(r.strings) {
			return "", reader_fail_at(
				r,
				.Malformed_Record,
				start,
				"pooled string index %d is undefined (only %d strings precede it)",
				index,
				len(r.strings),
			)
		}
		return r.strings[index], true
	}
	length := int(code >> 1)
	if length > KINE_MAX_STRING_LENGTH {
		return "", reader_fail_at(
			r,
			.Malformed_Record,
			start,
			"pooled string exceeds the %d byte string limit",
			KINE_MAX_STRING_LENGTH,
		)
	}
	if len(r.strings) >= KINE_MAX_SYMBOL_COUNT {
		return "", reader_fail_at(
			r,
			.Malformed_Record,
			start,
			"string pool exceeds %d entries",
			KINE_MAX_SYMBOL_COUNT,
		)
	}
	bytes, valid := read_bytes(r, length)
	if !valid {return "", false}
	value := string(bytes)
	append(&r.strings, value)
	return value, true
}

read_f32s :: proc(r: ^Reader, out: []f32) -> bool {
	for i in 0 ..< len(out) {
		value, ok := read_f32(r)
		if !ok {
			return reader_context(r, "while reading float %d of %d", i + 1, len(out))
		}
		out[i] = value
	}
	return true
}

read_i16s :: proc(r: ^Reader, out: []i16) -> bool {
	for i in 0 ..< len(out) {
		value, ok := read_i16(r)
		if !ok {
			return reader_context(r, "while reading int16 %d of %d", i + 1, len(out))
		}
		out[i] = value
	}
	return true
}


asset_kind_of :: proc(class_name, property: string) -> (assetstore.Asset_Kind, bool) {
	switch class_name {
	case "WaterCompartment":
		if property == "MeshId" {return .Mesh, true}
	case "MeshPart", "SoftBody", "UnionOperation", "NegateOperation", "IntersectOperation":
		switch property {
		case "MeshId", "MeshContent":
			return .Mesh, true
		case "TextureId":
			return .Texture, true
		}
	case "Sprite2D":
		switch property {
		case "Image", "NormalMap", "HeightMap", "DepthMap":
			return .Texture, true
		}
	case "ImageLabel", "ImageButton":
		if property == "Image" {
			return .Texture, true
		}
	case "ScrollingFrame":
		if property == "TopImage" || property == "MidImage" || property == "BottomImage" {
			return .Texture, true
		}
	case "Decal", "ProjectedDecal", "Texture", "Beam", "Trail", "ParticleEmitter":
		if property == "Texture" {
			return .Texture, true
		}
	case "ClickDetector":
		if property == "CursorIcon" {
			return .Texture, true
		}
	case "SpecialMesh":
		switch property {
		case "MeshId":
			return .Mesh, true
		case "TextureId":
			return .Texture, true
		}
	case "Sky":
		switch property {
		case "SkyboxBk",
		     "SkyboxDn",
		     "SkyboxFt",
		     "SkyboxLf",
		     "SkyboxRt",
		     "SkyboxUp",
		     "SunTextureId",
		     "MoonTextureId":
			return .Texture, true
		}
	case "Sound":
		if property == "SoundId" {
			return .Audio, true
		}
	case "AudioPlayer":
		if property == "Asset" {
			return .Audio, true
		}
	case "Animation":
		if property == "AnimationId" {
			return .Animation, true
		}
	case "PointLight", "SpotLight":
		switch property {
		case "Cookie":
			return .Texture, true
		case "IESProfile":
			return .Data, true
		}
	case "ColorLUTEffect":
		if property == "LUT" {
			return .Data, true
		}
	case "MaterialVariant":
		switch property {
		case "ColorMap",
		     "AlbedoMap",
		     "NormalMap",
		     "RoughnessMap",
		     "MetalnessMap",
		     "HeightMap",
		     "AOMap",
		     "AmbientOcclusionMap",
		     "EmissiveMap":
			return .Texture, true
		}
	case "SurfaceAppearance":
		switch property {
		case "ColorMap",
		     "ColorMapContent",
		     "NormalMap",
		     "NormalMapContent",
		     "RoughnessMap",
		     "RoughnessMapContent",
		     "MetalnessMap",
		     "MetalnessMapContent",
		     "EmissiveMap",
		     "EmissiveMask",
		     "EmissiveMaskContent",
		     "TexturePackContent":
			return .Texture, true
		}
	}
	return .Unknown, false
}


note_asset :: proc(w: ^Writer, id: string) {
	if w.used_seen == nil {
		w.used_seen = make(map[string]bool)
	}
	if w.used_seen[id] {
		return
	}
	w.used_seen[id] = true
	append(&w.used_ids, strings.clone(id))
}


embed_path :: proc(w: ^Writer, authored: string, kind: assetstore.Asset_Kind) -> string {
	if !w.embed_assets || authored == "" {
		return strings.clone(authored)
	}

	if id, embedded := assetstore.Parse_Uri(authored); embedded {
		if entry, found := assetstore.Find(id); found {
			note_asset(w, id)
			serializer_note_gltf_sidecars(w, id, entry.path, entry.bytes)
		}
		return strings.clone(authored)
	}

	if strings.has_prefix(authored, assetstore.PROJECT_ASSET_SCHEME) {
		if file, found := assetstore.Find_Path_File(authored);
		   found && authored not_in w.project_files {
			note_asset(w, file.id)
			serializer_note_gltf_sidecars(w, file.id, file.path, file.bytes)
		}
		return strings.clone(authored)
	}

	data: []u8
	if (kind == .Texture || kind == .Data) &&
	   strings.has_prefix(authored, classes.RUNTIME_IMAGE_PREFIX) {
		if image, found := classes.ImageLabel_Find_Runtime_Image(authored);
		   found && len(image) <= assetstore.MAX_ASSET_BYTES {
			data = slice.clone(transmute([]u8)image)
		}
	} else if !strings.contains(authored, "://") || strings.has_prefix(authored, "file://") {
		data, _ = assetstore.Read_Asset_File(authored)
	}
	if data == nil {
		if file, found := assetstore.Find_Path_File(authored); found {
			note_asset(w, file.id)
			serializer_note_gltf_sidecars(w, file.id, file.path, file.bytes)
			return assetstore.Make_Uri(file.id)
		}
		return strings.clone(authored)
	}

	id := assetstore.Register(data, authored, kind)
	defer delete(id)
	if id == "" {
		return strings.clone(authored)
	}
	if entry, found := assetstore.Find(id); found {
		serializer_note_gltf_sidecars(w, id, authored, entry.bytes)
	}
	note_asset(w, id)
	return assetstore.Make_Uri(id)
}

note_path_asset :: proc(w: ^Writer, path: string, data: []u8) -> bool {
	id := assetstore.Content_Id(data, path)
	if existing, found := assetstore.Find(id);
	   found &&
	   (existing.kind != .Path_File ||
			   existing.path != path ||
			   !bytes.equal(existing.bytes, data)) {
		delete(id)
		delete(data)
		return false
	}
	if id in w.path_assets {
		delete(id)
		delete(data)
		return false
	}
	w.path_assets[id] = {
		id    = id,
		path  = strings.clone(path),
		kind  = .Path_File,
		bytes = data,
	}
	note_asset(w, id)
	return true
}

writer_find_asset :: proc(w: ^Writer, id: string) -> (assetstore.Asset, bool) {
	if asset, found := w.path_assets[id]; found {return asset, true}
	asset, found := assetstore.Find(id)
	if !found {return {}, false}
	return asset^, true
}

serialize_script_asset :: proc "c" (text: [^]u8, length: uintptr, user_data: rawptr) {
	context = tracy.DefaultContext()
	w := cast(^Writer)user_data
	path := string(text[:int(length)])
	if strings.has_prefix(path, "file://") {path = path[len("file://"):]}
	if !assetstore.Is_Ugc_File_Path(path) || w.script_assets_seen[path] {return}
	w.script_assets_seen[strings.clone(path)] = true

	data: []u8
	when ODIN_OS != .JS {
		data = read_project_script_asset(w.script_asset_root, path)
	}
	if data == nil {data, _ = assetstore.Read_Asset_File(path)}
	if data != nil {
		_ = note_path_asset(w, path, data)
	} else if file, found := assetstore.Find_Path_File(path); found {
		note_asset(w, file.id)
	}
}


replace_stack_asset :: proc(
	w: ^Writer,
	L: ^vm.State,
	value_index: int,
	kind: assetstore.Asset_Kind,
) -> bool {
	if !w.embed_assets || vm.TypeOf(L, value_index) != .String {
		return false
	}
	authored := vm.ArgString(L, value_index)
	uri := embed_path(w, authored, kind)
	defer delete(uri)
	if uri == authored {return false}
	vm.SetStackTop(L, value_index - 1)
	vm.PushString(L, uri)
	return true
}


datatype_id_of_binding :: proc(name: string) -> (Datatype_Id, bool) {
	switch name {
	case "Axes":
		return .Axes, true
	case "BrickColor":
		return .BrickColor, true
	case "CFrame":
		return .CFrame, true
	case "Color3":
		return .Color3, true
	case "ColorSequence":
		return .ColorSequence, true
	case "Animated":
		return .Animated, true
	case "Content":
		return .Content, true
	case "DateTime":
		return .DateTime, true
	case "Faces":
		return .Faces, true
	case "Font":
		return .Font, true
	case "NumberRange":
		return .NumberRange, true
	case "NumberSequence":
		return .NumberSequence, true
	case "PathWaypoint":
		return .PathWaypoint, true
	case "PhysicalProperties":
		return .PhysicalProperties, true
	case "Quaternion":
		return .Quaternion, true
	case "Region3":
		return .Region3, true
	case "Region3int16":
		return .Region3int16, true
	case "SecurityCapabilities":
		return .SecurityCapabilities, true
	case "TweenInfo":
		return .TweenInfo, true
	case "UDim":
		return .UDim, true
	case "UDim2":
		return .UDim2, true
	case "UniqueId":
		return .UniqueId, true
	case "Vector2":
		return .Vector2, true
	case "Vector2int16":
		return .Vector2int16, true
	case "Vector3":
		return .Vector3, true
	case "Vector3int16":
		return .Vector3int16, true
	case "Rect":
		return .Rect, true
	case "Spline":
		return .Spline, true
	case "InstanceHandle":
		return .InstanceHandle, true
	}
	return {}, false
}

write_datatype_value :: proc(w: ^Writer, L: ^vm.State, id: Datatype_Id, value_index: int) -> bool {
	ptr := vm.UserdataValue(L, value_index)
	if ptr == nil {
		return writer_skip(w, "the %s value is not a live userdata", Datatype_Id_Name(id))
	}

	switch id {
	case .Axes:
		value := cast(^datatypes.Axes)ptr
		if w.version >= KINE_COMPACT_VERSION {
			flags: u8 = 0
			if value.X {flags |= 1}
			if value.Y {flags |= 2}
			if value.Z {flags |= 4}
			write_u8(w, flags)
		} else {
			write_u8(w, value.X ? 1 : 0)
			write_u8(w, value.Y ? 1 : 0)
			write_u8(w, value.Z ? 1 : 0)
		}
	case .BrickColor:
		value := cast(^datatypes.BrickColor)ptr
		write_packed_i32(w, value.number)
	case .CFrame:
		value := cast(^datatypes.CFrame)ptr
		write_coordinates(
			w,
			[]f64 {
				value.x,
				value.y,
				value.z,
				value.r00,
				value.r01,
				value.r02,
				value.r10,
				value.r11,
				value.r12,
				value.r20,
				value.r21,
				value.r22,
			},
		)
	case .Color3:
		value := cast(^datatypes.Color3)ptr
		write_f32(w, value.R)
		write_f32(w, value.G)
		write_f32(w, value.B)
	case .ColorSequence:
		value := cast(^datatypes.ColorSequence)ptr
		write_packed_u32(w, u32(len(value.Keypoints)))
		for keypoint in value.Keypoints {
			write_f32(w, keypoint.Time)
			write_f32(w, keypoint.Value.R)
			write_f32(w, keypoint.Value.G)
			write_f32(w, keypoint.Value.B)
		}
	case .Animated:
		value := cast(^datatypes.Animated)ptr
		uri := embed_path(w, value.uri, .Texture)
		write_string(w, uri)
		delete(uri)
	case .Content:
		value := cast(^datatypes.Content)ptr
		if w.version >= KINE_ASSET_VERSION {
			write_content_value(w, value)
		} else {
			uri := embed_path(w, value.uri, .Data)
			write_string(w, uri)
			delete(uri)
		}
	case .DateTime:
		value := cast(^datatypes.DateTime)ptr
		write_f64(w, value.UnixTimestampMillis)
	case .Faces:
		value := cast(^datatypes.Faces)ptr
		if w.version >= KINE_COMPACT_VERSION {
			flags: u8 = 0
			if value.Top {flags |= 1}
			if value.Bottom {flags |= 2}
			if value.Left {flags |= 4}
			if value.Right {flags |= 8}
			if value.Front {flags |= 16}
			if value.Back {flags |= 32}
			write_u8(w, flags)
		} else {
			write_u8(w, value.Top ? 1 : 0)
			write_u8(w, value.Bottom ? 1 : 0)
			write_u8(w, value.Left ? 1 : 0)
			write_u8(w, value.Right ? 1 : 0)
			write_u8(w, value.Front ? 1 : 0)
			write_u8(w, value.Back ? 1 : 0)
		}
	case .Font:
		value := cast(^datatypes.Font)ptr
		has_face_bytes := datatypes.Font_Has_Memory(value^)
		family := value.Family
		if !has_face_bytes {
			family = embed_path(w, family, .Data)
		}
		defer if !has_face_bytes {delete(family)}
		write_string(w, family)
		write_packed_i64(w, i64(value.Weight))
		write_packed_i64(w, i64(value.Style))


		if w.version >= KINE_FONT_VERSION {
			write_u8(w, has_face_bytes ? 1 : 0)
			if has_face_bytes {
				write_var_u32(w, u32(len(value.Data)))
				append(&w.data, ..value.Data[:])
			}
		}
	case .NumberRange:
		value := cast(^datatypes.NumberRange)ptr
		write_f32(w, value.Min)
		write_f32(w, value.Max)
	case .Spline:
		value := cast(^datatypes.Spline)ptr
		flags: u8 = 0
		if value.Closed {flags |= 1}
		if value.Linear {flags |= 2}
		write_u8(w, flags)
		write_packed_u32(w, u32(len(value.Points)))
		for point in value.Points {
			write_coordinates(w, []f64{point.x, point.y, point.z})
		}
	case .NumberSequence:
		value := cast(^datatypes.NumberSequence)ptr
		write_packed_u32(w, u32(len(value.Keypoints)))
		for keypoint in value.Keypoints {
			write_f32(w, keypoint.Time)
			write_f32(w, keypoint.Value)
			write_f32(w, keypoint.Envelope)
		}
	case .PathWaypoint:
		value := cast(^datatypes.PathWaypoint)ptr
		write_coordinates(w, []f64{value.Position.x, value.Position.y, value.Position.z})
		write_packed_i64(w, i64(value.Action))
		write_string(w, value.Label)
	case .PhysicalProperties:
		value := cast(^datatypes.PhysicalProperties)ptr
		write_f32(w, value.Density)
		write_f32(w, value.Friction)
		write_f32(w, value.Elasticity)
		write_f32(w, value.FrictionWeight)
		write_f32(w, value.ElasticityWeight)
	case .Quaternion:
		value := cast(^datatypes.Quaternion)ptr
		write_f32(w, value.X)
		write_f32(w, value.Y)
		write_f32(w, value.Z)
		write_f32(w, value.W)
	case .Region3:
		value := cast(^datatypes.Region3)ptr
		write_coordinates(
			w,
			[]f64{value.Min.x, value.Min.y, value.Min.z, value.Max.x, value.Max.y, value.Max.z},
		)
	case .Region3int16:
		value := cast(^datatypes.Region3int16)ptr
		write_i16(w, value.Min.X)
		write_i16(w, value.Min.Y)
		write_i16(w, value.Min.Z)
		write_i16(w, value.Max.X)
		write_i16(w, value.Max.Y)
		write_i16(w, value.Max.Z)
	case .SecurityCapabilities:
		value := cast(^datatypes.SecurityCapabilities)ptr
		write_u64(w, value.bits_low)
		write_u64(w, value.bits_high)
	case .TweenInfo:
		value := cast(^datatypes.TweenInfo)ptr
		write_f32(w, value.Time)
		write_packed_i64(w, i64(value.EasingStyle))
		write_packed_i64(w, i64(value.EasingDirection))
		write_packed_i32(w, value.RepeatCount)
		write_u8(w, value.Reverses ? 1 : 0)
		write_f32(w, value.DelayTime)
	case .UDim:
		value := cast(^datatypes.UDim)ptr
		write_f32(w, value.Scale)
		write_f32(w, value.Offset)
	case .UDim2:
		value := cast(^datatypes.UDim2)ptr
		write_f32(w, value.X_Scale)
		write_f32(w, value.X_Offset)
		write_f32(w, value.Y_Scale)
		write_f32(w, value.Y_Offset)
	case .UniqueId:
		value := cast(^datatypes.UniqueId)ptr
		write_packed_i64(w, value.Random)
		write_packed_u32(w, value.Time)
		write_packed_u32(w, value.Index)
	case .Vector2:
		value := cast(^datatypes.Vector2)ptr
		write_f32(w, value.X)
		write_f32(w, value.Y)
	case .Vector2int16:
		value := cast(^datatypes.Vector2int16)ptr
		write_i16(w, value.X)
		write_i16(w, value.Y)
	case .Vector3:
		value := cast(^datatypes.Vector3)ptr
		write_coordinates(w, []f64{value.x, value.y, value.z})
	case .Vector3int16:
		value := cast(^datatypes.Vector3int16)ptr
		write_i16(w, value.X)
		write_i16(w, value.Y)
		write_i16(w, value.Z)
	case .Rect:
		value := cast(^datatypes.Rect)ptr
		write_f32(w, value.Min.X)
		write_f32(w, value.Min.Y)
		write_f32(w, value.Max.X)
		write_f32(w, value.Max.Y)
	case .InstanceHandle:
		value := cast(^datatypes.InstanceHandle)ptr
		network_id := value.network_id
		if !w.replicated_value && w.version >= KINE_REFERENCE_VERSION {
			if binding := vm.UserdataBindingOf(L, value_index);
			   binding != nil && binding.owner != nil {
				target := cast(^classes.Object)datatypes.InstanceHandle_Resolve(
					cast(^datatypes.Registry)binding.owner,
					nil,
					value^,
				)
				if writer_tree_contains(w, target) {
					write_packed_i64(w, 0)
					write_packed_u32(w, 0)
					write_reference_index(w, target)
					write_packed_u32(w, 0)
					return true
				}
			}
		}
		if w.replicated_value && network_id == 0 && value.target_id != (datatypes.UniqueId{}) {
			if binding := vm.UserdataBindingOf(L, value_index);
			   binding != nil && binding.owner != nil {
				if resolved := datatypes.InstanceHandle_Resolve(
					cast(^datatypes.Registry)binding.owner,
					nil,
					value^,
				); resolved != nil {
					network_id = (cast(^classes.Object)resolved).network_id
				}
			}
		}
		write_packed_i64(w, value.target_id.Random)
		write_packed_u32(w, value.target_id.Time)
		write_packed_u32(w, value.target_id.Index)
		write_packed_u32(w, network_id)
	case:
		return writer_skip(w, "this build has no layout for %s", Datatype_Id_Name(id))
	}

	return true
}

write_value :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	value_index: int,
) -> bool {
	if w == nil || L == nil || registry == nil {
		return writer_skip(w, "a nil writer, VM, or registry")
	}

	#partial switch vm.TypeOf(L, value_index) {
	case .Nil:
		write_u8(w, u8(Value_Tag.Nil))
		return true
	case .Boolean:
		write_u8(w, u8(Value_Tag.Boolean))
		write_u8(w, vm.ArgBoolean(L, value_index) ? 1 : 0)
		return true
	case .Number:
		number := vm.ArgNumber(L, value_index)
		if w.version >= KINE_COMPACT_VERSION &&
		   number == math.trunc(number) &&
		   number >= -9223372036854775808.0 &&
		   number < 9223372036854775808.0 {
			integer := i64(number)
			if f64(integer) == number {
				write_u8(w, u8(Value_Tag.CompactNumber))
				write_var_i64(w, integer)
				return true
			}
		}
		write_u8(w, u8(Value_Tag.Number))
		write_f64(w, number)
		return true
	case .Integer:
		write_u8(w, u8(Value_Tag.Integer))
		write_packed_i64(w, vm.ArgInteger(L, value_index))
		return true
	case .String:
		write_u8(w, u8(Value_Tag.String))
		write_string_pooled(w, vm.ArgString(L, value_index))
		return true
	case .Vector:
		write_u8(w, u8(Value_Tag.Vector3))
		x, y, z := vm.ArgVector3(L, value_index)
		write_coordinates(w, []f64{x, y, z})
		return true
	case .Userdata:
		binding := vm.UserdataBindingOf(L, value_index)
		if binding == nil {
			return writer_skip(w, "a userdata with no registered binding")
		}
		if binding.name == "EnumItem" {
			item := cast(^enums.Enum_Item)vm.UserdataValue(L, value_index)
			if item == nil || item.enum_type == nil {
				return writer_skip(w, "an EnumItem with no enum behind it")
			}
			write_u8(w, u8(Value_Tag.EnumItem))
			if w.version >= KINE_COMPACT_VERSION {
				write_symbol(w, item.enum_type.name)
			} else {
				write_string(w, item.enum_type.name)
			}
			write_packed_i64(w, item.value)
			return true
		}
		if codec := datatypes.Find_Native_Codec_By_Binding(registry.datatypes, binding);
		   codec != nil {
			if w.version <
			   KINE_EXTENSION_VERSION {return writer_skip(w, "%s requires KINE version 6", binding.name)}
			required_flag :=
				datatypes.NATIVE_REPLICATED if w.replicated_value else datatypes.NATIVE_PERSISTABLE
			if codec.flags & required_flag == 0 {
				purpose := "replication" if w.replicated_value else "persistence"
				return writer_skip(w, "%s does not allow %s", binding.name, purpose)
			}
			write_u8(w, u8(Value_Tag.ExtensionDatatype))
			write_string(w, codec.native_id)
			write_string(w, codec.type_name)
			write_u32(w, codec.wire_version)
			size: uintptr
			payload := vm.UserdataValue(L, value_index)
			status := datatypes.Native_Codec_Encode_Value(
				registry.datatypes,
				binding,
				payload,
				nil,
				0,
				&size,
			)
			if status < 0 || size > KINE_MAX_STRING_LENGTH {
				return writer_skip(w, "%s failed to encode", binding.name)
			}
			write_var_u32(w, u32(size))
			if size > 0 {
				offset := len(w.data)
				resize(&w.data, offset + int(size))
				status = datatypes.Native_Codec_Encode_Value(
					registry.datatypes,
					binding,
					payload,
					&w.data[offset],
					size,
					&size,
				)
				if status < 0 {
					resize(&w.data, offset)
					return writer_skip(w, "%s failed to encode", binding.name)
				}
			}
			return true
		}
		id, ok := datatype_id_of_binding(binding.name)
		if !ok {
			return writer_skip(w, "%s has no serialized layout", binding.name)
		}
		write_u8(w, u8(Value_Tag.Userdata))
		if w.version >= KINE_COMPACT_VERSION {
			write_var_u32(w, u32(id))
		} else {
			write_u16(w, u16(id))
		}
		return write_datatype_value(w, L, id, value_index)
	case:
		return writer_skip(w, "a value of Lua type %v", vm.TypeName(L, value_index))
	}
}


REPLICATED_VALUE_VERSION :: 8

Append_Replicated_Value :: proc(
	bytes: ^[dynamic]u8,
	L: ^vm.State,
	registry: ^classes.Registry,
) -> bool {
	if binding := vm.UserdataBindingOf(L, -1); binding != nil && binding.name == "Content" {
		value := cast(^datatypes.Content)vm.UserdataValue(L, -1)
		if value.object_id != 0 {return false}
	}
	w := Writer {
		data             = bytes^,
		version          = REPLICATED_VALUE_VERSION,
		replicated_value = true,
	}
	start := len(w.data)
	ok := write_value(&w, L, registry, -1)
	if !ok {resize(&w.data, start)}
	delete(w.warn)
	bytes^ = w.data
	return ok
}

Read_Replicated_Value :: proc(
	data: []u8,
	L: ^vm.State,
	registry: ^classes.Registry,
) -> (
	int,
	bool,
) {
	r := Reader {
		data             = data,
		version          = REPLICATED_VALUE_VERSION,
		replicated_value = true,
	}
	defer Error_Delete(&r.err)
	ok := read_value(&r, L, registry)
	return r.pos, ok
}


read_datatype_value :: proc(
	r: ^Reader,
	L: ^vm.State,
	registry: ^datatypes.Registry,
	id: Datatype_Id,
) -> bool {
	if r == nil || L == nil || registry == nil {
		return reader_fail(r, .Invalid_Argument, "a nil reader, VM, or datatype registry")
	}
	if !read_datatype_value_record(r, L, registry, id) {
		return reader_context(r, "while reading a %s value", Datatype_Id_Name(id))
	}
	return true
}

read_datatype_value_record :: proc(
	r: ^Reader,
	L: ^vm.State,
	registry: ^datatypes.Registry,
	id: Datatype_Id,
) -> bool {
	switch id {
	case .Axes:
		if r.version >= KINE_COMPACT_VERSION {
			flags, flags_ok := read_u8(r)
			if !flags_ok {return false}
			datatypes.Push_Axes(
				L,
				registry,
				datatypes.Axes{X = flags & 1 != 0, Y = flags & 2 != 0, Z = flags & 4 != 0},
			)
			break
		}
		x, o1 := read_u8(r)
		y, o2 := read_u8(r)
		z, o3 := read_u8(r)
		if !o1 || !o2 || !o3 {
			return false
		}
		datatypes.Push_Axes(L, registry, datatypes.Axes{X = x != 0, Y = y != 0, Z = z != 0})
	case .BrickColor:
		value, ok := read_packed_i32(r)
		if !ok {
			return false
		}
		datatypes.Push_BrickColor(L, registry, datatypes.BrickColor_From_Number(value))
	case .CFrame:
		values := [12]f64{}
		if !read_coordinates(r, values[:]) {
			return false
		}
		datatypes.Push_CFrame(
			L,
			registry,
			datatypes.CFrame {
				x = f64(values[0]),
				y = f64(values[1]),
				z = f64(values[2]),
				r00 = f64(values[3]),
				r01 = f64(values[4]),
				r02 = f64(values[5]),
				r10 = f64(values[6]),
				r11 = f64(values[7]),
				r12 = f64(values[8]),
				r20 = f64(values[9]),
				r21 = f64(values[10]),
				r22 = f64(values[11]),
			},
		)
	case .Color3:
		values := [3]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_Color3(
			L,
			registry,
			datatypes.Color3{R = values[0], G = values[1], B = values[2]},
		)
	case .ColorSequence:
		count, ok := read_packed_u32(r)
		if !ok {
			return false
		}
		if count > u32((len(r.data) - r.pos) / 16) {
			return reader_fail(
				r,
				.Malformed_Record,
				"colour sequence declares %d keypoints",
				count,
			)
		}
		keypoints := make([]datatypes.ColorSequenceKeypoint, count)
		for i in 0 ..< int(count) {
			values := [4]f32{}
			if !read_f32s(r, values[:]) {
				delete(keypoints)
				return false
			}
			keypoints[i] = datatypes.ColorSequenceKeypoint {
				Time = values[0],
				Value = datatypes.Color3{R = values[1], G = values[2], B = values[3]},
			}
		}
		datatypes.Push_ColorSequence(L, registry, datatypes.ColorSequence{Keypoints = keypoints})
		delete(keypoints)
	case .Animated:
		uri, ok := read_string(r)
		if !ok {return false}
		defer delete(uri)
		datatypes.Push_Animated(L, registry, datatypes.Animated{uri = uri})
	case .Content:
		uri, ok := read_string(r)
		if !ok {
			return false
		}
		content := datatypes.Content {
			uri = uri,
		}
		if r.version >= 3 {
			object_id, id_ok := read_packed_u32(r)
			object_kind, kind_ok := read_u8(r)
			if !id_ok || !kind_ok {
				delete(uri)
				return false
			}
			if r.replicated_value && object_id != 0 {
				delete(uri)
				return reader_fail(
					r,
					.Malformed_Record,
					"a Content object handle cannot be replicated",
				)
			}
			content = read_content_value(r, uri, object_id, object_kind)
		}
		datatypes.Push_Content(L, registry, content)
	case .DateTime:
		millis, ok := read_f64(r)
		if !ok {
			return false
		}
		datatypes.Push_DateTime(L, registry, datatypes.DateTime{UnixTimestampMillis = millis})
	case .Faces:
		if r.version >= KINE_COMPACT_VERSION {
			flags, flags_ok := read_u8(r)
			if !flags_ok {return false}
			datatypes.Push_Faces(
				L,
				registry,
				datatypes.Faces {
					Top = flags & 1 != 0,
					Bottom = flags & 2 != 0,
					Left = flags & 4 != 0,
					Right = flags & 8 != 0,
					Front = flags & 16 != 0,
					Back = flags & 32 != 0,
				},
			)
			break
		}
		top, o1 := read_u8(r)
		bottom, o2 := read_u8(r)
		left, o3 := read_u8(r)
		right, o4 := read_u8(r)
		front, o5 := read_u8(r)
		back, o6 := read_u8(r)
		if !o1 || !o2 || !o3 || !o4 || !o5 || !o6 {
			return false
		}
		datatypes.Push_Faces(
			L,
			registry,
			datatypes.Faces {
				Top = top != 0,
				Bottom = bottom != 0,
				Left = left != 0,
				Right = right != 0,
				Front = front != 0,
				Back = back != 0,
			},
		)
	case .Font:
		family, ok := read_string(r)
		if !ok {
			return false
		}
		weight, o1 := read_packed_i64(r)
		style, o2 := read_packed_i64(r)
		if !o1 || !o2 {
			delete(family)
			return false
		}
		font := datatypes.Font {
			Family = strings.clone(family),
			Weight = enums.FontWeight(weight),
			Style  = enums.FontStyle(style),
		}
		if r.version >= KINE_FONT_VERSION {
			has_data, data_ok := read_u8(r)
			if !data_ok {
				delete(font.Family)
				delete(family)
				return false
			}
			if has_data != 0 {
				length, length_ok := read_var_u32(r)
				if !length_ok || length > KINE_MAX_FONT_BYTES {
					delete(font.Family)
					delete(family)
					return reader_context(
						r,
						"a Font record declares %d face byte(s), over the %d byte limit",
						length,
						KINE_MAX_FONT_BYTES,
					)
				}
				bytes, bytes_ok := read_bytes(r, int(length))
				if !bytes_ok {
					delete(font.Family)
					delete(family)
					return false
				}


				owned := make([]u8, len(bytes))
				if owned == nil {
					delete(font.Family)
					delete(family)
					return reader_context(r, "could not allocate %d font byte(s)", len(bytes))
				}
				copy(owned, bytes)
				font.Data = owned
			}
		}
		datatypes.Push_Font(L, registry, font)
		delete(font.Family)
		delete(font.Data)
		delete(family)
	case .NumberRange:
		minimum, o1 := read_f32(r)
		maximum, o2 := read_f32(r)
		if !o1 || !o2 {
			return false
		}
		datatypes.Push_NumberRange(
			L,
			registry,
			datatypes.NumberRange{Min = minimum, Max = maximum},
		)
	case .NumberSequence:
		count, ok := read_packed_u32(r)
		if !ok {
			return false
		}
		if count > u32((len(r.data) - r.pos) / 12) {
			return reader_fail(
				r,
				.Malformed_Record,
				"number sequence declares %d keypoints",
				count,
			)
		}
		keypoints := make([]datatypes.NumberSequenceKeypoint, count)
		for i in 0 ..< int(count) {
			values := [3]f32{}
			if !read_f32s(r, values[:]) {
				delete(keypoints)
				return false
			}
			keypoints[i] = datatypes.NumberSequenceKeypoint {
				Time     = values[0],
				Value    = values[1],
				Envelope = values[2],
			}
		}

		datatypes.Push_NumberSequence(L, registry, datatypes.NumberSequence{Keypoints = keypoints})
		delete(keypoints)
	case .Spline:
		flags, flags_ok := read_u8(r)
		if !flags_ok {
			return false
		}
		count, ok := read_packed_u32(r)
		if !ok {
			return false
		}
		if count < 2 ||
		   count > datatypes.SPLINE_MAX_POINTS ||
		   count > u32((len(r.data) - r.pos) / 12) {
			return reader_fail(r, .Malformed_Record, "spline declares %d points", count)
		}
		points := make([]datatypes.Vector3, count)
		defer delete(points)
		for i in 0 ..< int(count) {
			values := [3]f64{}
			if !read_coordinates(r, values[:]) {
				return false
			}
			points[i] = {values[0], values[1], values[2]}
		}
		spline, spline_ok := datatypes.Spline_New(points, flags & 1 != 0, flags & 2 != 0)
		if !spline_ok {
			return reader_fail(r, .Malformed_Record, "spline points are invalid")
		}
		datatypes.Push_Spline(L, registry, spline)
		datatypes.Spline_Destroy(spline)
	case .PathWaypoint:
		values := [3]f64{}
		if !read_coordinates(r, values[:]) {
			return false
		}
		action, o1 := read_packed_i64(r)
		label, o2 := read_string(r)
		if !o1 || !o2 {
			return false
		}
		waypoint := datatypes.PathWaypoint {
			Position = datatypes.Vector3 {
				x = f64(values[0]),
				y = f64(values[1]),
				z = f64(values[2]),
			},
			Action = enums.PathWaypointAction(action),
			Label = strings.clone(label),
		}

		datatypes.Push_PathWaypoint(L, registry, waypoint)
		delete(waypoint.Label)
		delete(label)
	case .PhysicalProperties:
		values := [5]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_PhysicalProperties(
			L,
			registry,
			datatypes.PhysicalProperties {
				Density = values[0],
				Friction = values[1],
				Elasticity = values[2],
				FrictionWeight = values[3],
				ElasticityWeight = values[4],
			},
		)
	case .Quaternion:
		values := [4]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_Quaternion(
			L,
			registry,
			datatypes.Quaternion{X = values[0], Y = values[1], Z = values[2], W = values[3]},
		)
	case .Region3:
		values := [6]f64{}
		if !read_coordinates(r, values[:]) {
			return false
		}
		datatypes.Push_Region3(
			L,
			registry,
			datatypes.Region3 {
				Min = datatypes.Vector3 {
					x = f64(values[0]),
					y = f64(values[1]),
					z = f64(values[2]),
				},
				Max = datatypes.Vector3 {
					x = f64(values[3]),
					y = f64(values[4]),
					z = f64(values[5]),
				},
			},
		)
	case .Region3int16:
		values := [6]i16{}
		if !read_i16s(r, values[:]) {
			return false
		}
		datatypes.Push_Region3int16(
			L,
			registry,
			datatypes.Region3int16 {
				Min = datatypes.Vector3int16{X = values[0], Y = values[1], Z = values[2]},
				Max = datatypes.Vector3int16{X = values[3], Y = values[4], Z = values[5]},
			},
		)
	case .SecurityCapabilities:
		low, o1 := read_u64(r)
		high, o2 := read_u64(r)
		if !o1 || !o2 {
			return false
		}
		datatypes.Push_SecurityCapabilities(
			L,
			registry,
			datatypes.SecurityCapabilities{bits_low = low, bits_high = high},
		)
	case .TweenInfo:
		time, o1 := read_f32(r)
		style, o2 := read_packed_i64(r)
		direction, o3 := read_packed_i64(r)
		repeat, o4 := read_packed_i32(r)
		reverses, o5 := read_u8(r)
		delay, o6 := read_f32(r)
		if !o1 || !o2 || !o3 || !o4 || !o5 || !o6 {
			return false
		}
		datatypes.Push_TweenInfo(
			L,
			registry,
			datatypes.TweenInfo {
				Time = time,
				EasingStyle = enums.EasingStyle(style),
				EasingDirection = enums.EasingDirection(direction),
				RepeatCount = repeat,
				Reverses = reverses != 0,
				DelayTime = delay,
			},
		)
	case .UDim:
		scale, o1 := read_f32(r)
		offset, o2 := read_f32(r)
		if !o1 || !o2 {
			return false
		}
		datatypes.Push_UDim(L, registry, datatypes.UDim{Scale = scale, Offset = offset})
	case .UDim2:
		values := [4]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_UDim2(
			L,
			registry,
			datatypes.UDim2 {
				X_Scale = values[0],
				X_Offset = values[1],
				Y_Scale = values[2],
				Y_Offset = values[3],
			},
		)
	case .UniqueId:
		random, o1 := read_packed_i64(r)
		time, o2 := read_packed_u32(r)
		index, o3 := read_packed_u32(r)
		if !o1 || !o2 || !o3 {
			return false
		}
		datatypes.Push_UniqueId(
			L,
			registry,
			datatypes.UniqueId{Random = random, Time = time, Index = index},
		)
	case .Vector2:
		values := [2]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_Vector2(L, registry, datatypes.Vector2{X = values[0], Y = values[1]})
	case .Vector2int16:
		x, o1 := read_i16(r)
		y, o2 := read_i16(r)
		if !o1 || !o2 {
			return false
		}
		datatypes.Push_Vector2int16(L, registry, datatypes.Vector2int16{X = x, Y = y})
	case .Vector3:
		values := [3]f64{}
		if !read_coordinates(r, values[:]) {
			return false
		}
		datatypes.Push_Vector3(
			L,
			datatypes.Vector3{x = f64(values[0]), y = f64(values[1]), z = f64(values[2])},
		)
	case .Vector3int16:
		values := [3]i16{}
		if !read_i16s(r, values[:]) {
			return false
		}
		datatypes.Push_Vector3int16(
			L,
			registry,
			datatypes.Vector3int16{X = values[0], Y = values[1], Z = values[2]},
		)
	case .Rect:
		values := [4]f32{}
		if !read_f32s(r, values[:]) {
			return false
		}
		datatypes.Push_Rect(
			L,
			registry,
			datatypes.Rect{Min = {values[0], values[1]}, Max = {values[2], values[3]}},
		)
	case .InstanceHandle:
		random, o1 := read_packed_i64(r)
		time, o2 := read_packed_u32(r)
		index, o3 := read_packed_u32(r)
		network_id, o4 := read_packed_u32(r)
		if !o1 || !o2 || !o3 || !o4 {
			return false
		}
		if !r.replicated_value && r.version >= KINE_REFERENCE_VERSION {
			if random == 0 && time == 0 && network_id == 0 {
				if index != 0 {r.pending = {kind = .Tree_Handle, index = index}}
				index = 0
			} else {
				r.pending = {
					kind      = .Id_Handle,
					target_id = {Random = random, Time = time, Index = index},
				}
			}
		}
		datatypes.Push_InstanceHandle(
			L,
			registry,
			datatypes.InstanceHandle {
				target_id = datatypes.UniqueId{Random = random, Time = time, Index = index},
				network_id = network_id,
			},
		)
	case:
		return reader_fail(
			r,
			.Unknown_Datatype,
			"this build has no layout for %s",
			Datatype_Id_Name(id),
		)
	}

	return true
}


read_value :: proc(r: ^Reader, L: ^vm.State, registry: ^classes.Registry) -> bool {
	if r == nil || L == nil || registry == nil {
		return reader_fail(r, .Invalid_Argument, "a nil reader, VM, or class registry")
	}

	tag_byte, ok := read_u8(r)
	if !ok {
		return false
	}
	if !read_value_record(r, L, registry, tag_byte) {
		return reader_context(r, "while reading a %s value", value_tag_name(tag_byte))
	}
	return true
}


value_tag_name :: proc(tag_byte: u8) -> string {
	switch Value_Tag(tag_byte) {
	case .Nil:
		return "nil"
	case .Boolean:
		return "Boolean"
	case .Number, .CompactNumber:
		return "number"
	case .Integer:
		return "integer"
	case .String:
		return "string"
	case .Vector3:
		return "Vector3"
	case .Userdata:
		return "userdata"
	case .EnumItem:
		return "EnumItem"
	case .ExtensionDatatype:
		return "extension datatype"
	case .InstanceReference:
		return "instance reference"
	case .ScriptBytecode:
		return "script bytecode"
	}
	return fmt.tprintf("unknown tag %d", int(tag_byte))
}

read_value_record :: proc(
	r: ^Reader,
	L: ^vm.State,
	registry: ^classes.Registry,
	tag_byte: u8,
) -> bool {
	switch Value_Tag(tag_byte) {
	case .Nil:
		vm.PushNil(L)
		return true
	case .Boolean:
		value, ok := read_u8(r)
		if !ok {
			return false
		}
		vm.PushBoolean(L, value != 0)
		return true
	case .Number:
		value, ok := read_f64(r)
		if !ok {
			return false
		}
		vm.PushNumber(L, value)
		return true
	case .Integer:
		value, ok := read_packed_i64(r)
		if !ok {
			return false
		}
		vm.PushInteger(L, value)
		return true
	case .CompactNumber:
		if r.version < KINE_COMPACT_VERSION {
			return reader_fail(
				r,
				.Unknown_Value_Tag,
				"compact numbers need KINE version %d",
				KINE_COMPACT_VERSION,
			)
		}
		value, ok := read_var_i64(r)
		if !ok {
			return false
		}
		vm.PushNumber(L, f64(value))
		return true
	case .String:
		if r.version >= KINE_COMPACT_VERSION {
			value, ok := read_pooled_string(r)
			if !ok {
				return false
			}
			vm.PushString(L, value)
			return true
		}
		value, ok := read_string(r)
		if !ok {
			return false
		}
		vm.PushString(L, value)
		delete(value)
		return true
	case .Vector3:
		values := [3]f64{}
		if !read_coordinates(r, values[:]) {
			return false
		}
		vm.PushVector3(L, values[0], values[1], values[2])
		return true
	case .Userdata:
		if r.version >= KINE_COMPACT_VERSION {
			id, ok := read_var_u32(r)
			if !ok {
				return false
			}
			return read_datatype_value(r, L, registry.datatypes, Datatype_Id(id))
		}
		id, ok := read_u16(r)
		if !ok {
			return false
		}
		return read_datatype_value(r, L, registry.datatypes, Datatype_Id(id))
	case .ExtensionDatatype:
		native_id, id_ok := read_string(r)
		type_name, type_ok := read_string(r)
		wire_version, version_ok := read_u32(r)
		size, size_ok := read_var_u32(r)
		if !id_ok || !type_ok || !version_ok || !size_ok || size > KINE_MAX_STRING_LENGTH {
			delete(native_id)
			delete(type_name)
			return reader_fail(r, .Unknown_Datatype, "a truncated extension datatype record")
		}
		bytes, bytes_ok := read_bytes(r, int(size))
		if !bytes_ok {
			delete(native_id)
			delete(type_name)
			return reader_fail(r, .Truncated, "the extension datatype payload")
		}
		allowed := true
		if r.replicated_value {
			codec := datatypes.Find_Native_Codec(
				registry.datatypes,
				native_id,
				type_name,
				wire_version,
			)
			allowed = codec != nil && codec.flags & datatypes.NATIVE_REPLICATED != 0
		}
		decoded :=
			allowed &&
			datatypes.Native_Codec_Decode_Value(
				registry.datatypes,
				L,
				native_id,
				type_name,
				wire_version,
				raw_data(bytes),
				uintptr(size),
			)
		if !decoded {
			fmt.eprintf(
				"[kine] skipped unavailable extension datatype %s.%s (wire %d)\n",
				native_id,
				type_name,
				wire_version,
			)
			vm.PushNil(L)
		}
		delete(native_id)
		delete(type_name)
		return true
	case .EnumItem:
		if r.version >= KINE_COMPACT_VERSION {
			enum_name, ok := read_symbol(r)
			if !ok {
				return false
			}
			value, value_ok := read_packed_i64(r)
			if !value_ok {
				return false
			}
			_ = enums.Push_Item_By_Value(L, registry.enums, enum_name, value)
			return true
		}
		enum_name, ok := read_string(r)
		if !ok {
			return false
		}
		value, value_ok := read_i64(r)
		if !value_ok {
			delete(enum_name)
			return false
		}

		_ = enums.Push_Item_By_Value(L, registry.enums, enum_name, value)
		delete(enum_name)
		return true
	case .InstanceReference:
		return reader_fail(
			r,
			.Unknown_Value_Tag,
			"instance references are only supported on reference properties",
		)
	case .ScriptBytecode:
		return reader_fail(
			r,
			.Unknown_Value_Tag,
			"script bytecode is only supported on script Source properties",
		)
	case:
		return reader_fail(
			r,
			.Unknown_Value_Tag,
			"value tag %d is not one this build knows",
			int(tag_byte),
		)
	}
}


serialize_read_context :: struct {
	object:     ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	key:        string,
}

serialize_read_property :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	value := cast(^serialize_read_context)vm.UpvaluePointer(L, 1)
	if value == nil {
		return 0
	}
	base := vm.StackTop(L)
	handled := classes.descriptor_get(L, value.object, value.descriptor, value.key)
	if handled && vm.StackTop(L) == base + 1 {
		return 1
	}
	vm.SetStackTop(L, base)
	return 0
}

class_read_property :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	value := cast(^serialize_read_context)vm.UpvaluePointer(L, 1)
	registry := value.descriptor.registry
	handled := value.descriptor.get(
		L,
		value.object,
		registry.datatypes,
		registry.enums,
		value.key,
	)
	vm.PushBoolean(L, handled)
	return 1
}

// An imported property normally lives in the object's imported values, but a class can implement
// one itself. Its value is then never in that table, so an empty table doesn't mean it is unset.
class_reads_property :: proc(
	w: ^Writer,
	L: ^vm.State,
	object: ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	property: string,
) -> bool {
	if descriptor.get == nil {return false}
	key := Native_Imported_Key{object.class, property}
	if native, known := w.native_imported[key]; known {return native}
	base := vm.StackTop(L)
	defer vm.SetStackTop(L, base)
	read_context := serialize_read_context {
		object     = object,
		descriptor = descriptor,
		key        = property,
	}
	vm.PushLightUserdata(L, &read_context)
	vm.PushFunction(L, "kine_class_reads_property", class_read_property, 1)
	ok, call_err := vm.ProtectedCall(L, 0, 1)
	native := !ok
	if ok {native = vm.ArgBoolean(L, base + 1)} else {delete(call_err)}
	w.native_imported[key] = native
	return native
}

read_class_property :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	class_name: string,
	property: string,
) -> bool {
	base := vm.StackTop(L)

	read_context := serialize_read_context {
		object     = object,
		descriptor = descriptor,
		key        = property,
	}
	vm.PushLightUserdata(L, &read_context)
	vm.PushFunction(L, "kine_read_property", serialize_read_property, 1)

	ok, call_err := vm.ProtectedCall(L, 0, 1)
	if !ok {
		vm.SetStackTop(L, base)
		defer delete(call_err)
		return writer_skip(w, "property %s getter raised: %s", property, call_err)
	}
	if vm.StackTop(L) != base + 1 {
		vm.SetStackTop(L, base)
		return writer_skip(w, "property %s getter returned nothing", property)
	}

	if property == "Image" &&
	   (classes.Is_A_Class(object, &classes.ImageLabel_Class) ||
			   classes.Is_A_Class(object, &classes.ImageButton_Class)) {
		if source := classes.Object_From_Argument(L, base + 1);
		   source != nil && classes.Is_A_Class(source, &classes.EditableImage_Class) {
			uri := (cast(^classes.EditableImage)source).source
			vm.SetStackTop(L, base)
			if uri == "" && w.version >= KINE_ASSET_VERSION {
				datatypes.Push_Content(L, registry.datatypes, datatypes.Content_From_Object(source))
			} else {
				vm.PushString(L, uri)
			}
		}
	}


	if kind, is_asset := asset_kind_of(class_name, property); is_asset {
		_ = replace_stack_asset(w, L, base + 1, kind)
	} else if w.embed_assets && vm.TypeOf(L, base + 1) == .String {
		value := vm.ArgString(L, base + 1)
		if strings.has_prefix(value, assetstore.KINE_ASSET_SCHEME) ||
		   strings.has_prefix(value, assetstore.PROJECT_ASSET_SCHEME) {
			_ = replace_stack_asset(w, L, base + 1, .Unknown)
		}
	}
	if w.embed_assets &&
	   property == "Source" &&
	   (class_name == "Script" || class_name == "LocalScript" || class_name == "ModuleScript") {
		source := vm.ArgString(L, base + 1)
		if len(source) > 0 {
			luauh.luau_visit_string_literals(
				raw_data(source),
				uintptr(len(source)),
				serialize_script_asset,
				w,
			)
		}
	}
	offset := len(w.data)
	symbol_count := len(w.symbols)
	string_count := len(w.strings)
	patch_count := len(w.instance_patches)
	write_symbol(w, property)
	if w.version >= KINE_REFERENCE_VERSION && property_is_instance_reference(object, property) {
		if target := classes.Object_From_Argument(L, base + 1); target != nil {
			write_u8(w, u8(Value_Tag.InstanceReference))
			append(&w.instance_patches, Instance_Reference_Patch{len(w.data), target, false})
			write_u32(w, 0)
			vm.SetStackTop(L, base)
			return true
		}
	}
	if w.version >= KINE_REFERENCE_VERSION && property_is_handle_reference(object, property) {
		if target := classes.Object_From_Argument(L, base + 1); target != nil {
			if !writer_tree_contains(w, target) {
				rollback_write(w, offset, symbol_count, string_count, patch_count)
				vm.SetStackTop(L, base)
				return writer_skip(w, "property %s points outside the saved tree", property)
			}
			datatypes.Push_InstanceHandle(
				L,
				registry.datatypes,
				datatypes.InstanceHandle_From_Object_Ptr(registry.datatypes, target),
			)
			vm.Remove(L, base + 1)
		}
	}
	pooling := w.pool_strings
	if property == "Source" {w.pool_strings = false}
	wrote_value := write_value(w, L, registry, base + 1)
	w.pool_strings = pooling
	if !wrote_value {
		rollback_write(w, offset, symbol_count, string_count, patch_count)
		vm.SetStackTop(L, base)
		return writer_skip_context(w, "property %s", property)
	}
	vm.SetStackTop(L, base)
	return true
}


property_is_instance_reference :: proc(object: ^classes.Object, property: string) -> bool {
	if classes.Custom_Property_Is_Instance(object.signal_registry, object, property) {return true}
	if classes.Audio_Property_Is_Instance_Reference(object, property) {return true}
	if classes.Physics2D_Property_Is_Instance_Reference(object, property) {return true}
	if object.class == &classes.ObjectValue_Class && property == "Value" {return true}
	if object.class == &classes.Cloth_Class {
		if _, kind, ok := classes.Cloth_Pin_Property(property);
		   ok && kind == .Attachment {return true}
	}
	if object.class == &classes.BillboardGui_Class &&
	   (property == "Adornee" || property == "PlayerToHideFrom") {return true}
	if property == "PrimaryPart" &&
	   classes.Is_A_Class(object, &classes.Model_Class) &&
	   object.class != &classes.CharacterModel_Class {
		return true
	}
	if property == "SelectionImageObject" && classes.Is_A_Class(object, &classes.GuiObject_Class) {
		return true
	}
	if (object.class == &classes.WeldConstraint_Class ||
		   object.class == &classes.NoCollisionConstraint_Class ||
		   classes.Is_A_Class(object, &classes.JointInstance_Class)) &&
	   (property == "Part0" || property == "Part1") {
		return true
	}
	return(
		(property == "Attachment0" || property == "Attachment1") &&
		(object.class == &classes.Cloth_Class ||
				classes.Is_A_Class(object, &classes.Constraint_Class) ||
				object.class == &classes.Beam_Class ||
				object.class == &classes.Trail_Class) \
	)
}

// These references are saved as an InstanceHandle, not as an InstanceReference: an engine that
// doesn't know the property as a reference then skips it, and doesn't refuse the whole file.
property_is_handle_reference :: proc(object: ^classes.Object, property: string) -> bool {
	switch property {
	case "Adornee":
		return object.class != &classes.BillboardGui_Class
	case "MeshPart":
		return(
			object.class == &classes.Animator_Class ||
			object.class == &classes.AnimationController_Class \
		)
	case "Source":
		return object.class == &classes.Animation_Class
	case "CameraSubject":
		return object.class == &classes.Camera_Class
	case "CurrentCamera":
		return object.class == &classes.ViewportFrame_Class
	}
	return false
}

property_is_saveable :: proc(property: string) -> bool {
	for read_only in READ_ONLY_PROPERTIES {
		if read_only == property {
			return false
		}
	}
	return true
}


instance_label :: proc(object: ^classes.Object) -> string {
	if object == nil {
		return strings.clone("(nil instance)")
	}
	name := object.name
	if name == "" {
		name = "(unnamed)"
	}
	if object.class == nil || object.class.name == "" {
		return strings.clone(fmt.tprintf("%q", name))
	}
	return strings.clone(fmt.tprintf("%s %q", object.class.name, name))
}


report_skip :: proc(w: ^Writer, object: ^classes.Object, format: string, args: ..any) {
	warning := writer_take_warning(w)
	defer delete(warning)


	what := strings.clone(fmt.tprintf(format, ..args))
	defer delete(what)
	label := instance_label(object)
	defer delete(label)
	fmt.eprintf("[kine] skipped %s of %s: %s\n", what, label, warning)
}

write_script_source_exported :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
) -> bool {
	common := classes.Script_Common_Of(object)
	if common == nil {
		return writer_fatal(
			w,
			.Script_Compile_Failed,
			"script %s has no script state to export",
			classes.Get_Full_Name(object),
		)
	}
	if common.language != "" {
		exported, compiled, compile_error := classes.Script_Language_Export(
			registry,
			object,
			common,
		)
		defer delete(exported)
		if !compiled {
			failed := writer_fatal(
				w,
				.Script_Compile_Failed,
				"could not compile script %s for export: %s",
				classes.Get_Full_Name(object),
				compile_error != "" ? compile_error : "see the errors in the output",
			)
			delete(compile_error)
			return failed
		}
		write_symbol(w, "Source")
		write_u8(w, u8(Value_Tag.String))
		pooling := w.pool_strings
		w.pool_strings = false
		write_string_pooled(w, exported)
		w.pool_strings = pooling
		return true
	}
	if w.embed_assets && len(common.source) > 0 {
		luauh.luau_visit_string_literals(
			raw_data(common.source),
			uintptr(len(common.source)),
			serialize_script_asset,
			w,
		)
	}
	write_symbol(w, "Source")
	write_u8(w, u8(Value_Tag.ScriptBytecode))
	if len(common.bytecode) > 0 {
		write_var_u32(w, writer_intern_bytecode(w, common.bytecode))
		return true
	}
	if len(common.source) == 0 {
		write_var_u32(w, max(u32))
		return true
	}
	vm_state := registry.vm_state
	if vm_state == nil {
		return writer_fatal(
			w,
			.Script_Compile_Failed,
			"script %s has no script VM to compile with",
			classes.Get_Full_Name(object),
		)
	}
	options := vm_state.compile_options
	options.optimization_level = 2
	options.debug_level = 0
	options.coverage_level = 0
	bytecode, err := vm.Compile_To_Bytecode(
		vm_state,
		L,
		common.source,
		classes.Get_Full_Name(object),
		&options,
	)
	if err != "" || bytecode == nil {
		detail := err
		if detail == "" {
			detail = "luau_compile returned nil"
		}
		failed := writer_fatal(
			w,
			.Script_Compile_Failed,
			"could not compile script %s for export: %s",
			classes.Get_Full_Name(object),
			detail,
		)
		if err != "" {delete(err)}
		delete(bytecode)
		return failed
	}
	defer delete(err)
	write_var_u32(w, writer_intern_bytecode(w, bytecode))
	delete(bytecode)
	return true
}

writer_intern_bytecode :: proc(w: ^Writer, payload: []u8) -> u32 {
	if w.bytecode_indices == nil {
		w.bytecode_indices = make(map[string]u32)
	}
	if index, exists := w.bytecode_indices[string(payload)]; exists {
		return index
	}
	owned := make([]u8, len(payload))
	copy(owned, payload)
	index := u32(len(w.bytecode_pool))
	append(&w.bytecode_pool, owned)
	w.bytecode_indices[string(owned)] = index
	return index
}

write_bytecode_pool :: proc(w: ^Writer) {
	write_packed_u32(w, u32(len(w.bytecode_pool)))
	for entry in w.bytecode_pool {
		write_var_u32(w, u32(len(entry)))
		append(&w.data, ..entry[:])
	}
}

read_bytecode_pool :: proc(r: ^Reader) -> bool {
	count, ok := read_packed_u32(r)
	if !ok {
		return reader_context(r, "while reading the script bytecode pool count")
	}
	if u64(count) > u64(len(r.data) - r.pos) {
		return reader_fail(
			r,
			.Malformed_Record,
			"script bytecode pool declares %d entries but only %d bytes remain",
			int(count),
			len(r.data) - r.pos,
		)
	}
	for i in 0 ..< int(count) {
		length, length_ok := read_var_u32(r)
		if !length_ok || length > KINE_MAX_STRING_LENGTH {
			return reader_fail(
				r,
				.Malformed_Record,
				"script bytecode pool entry %d declares %d bytes",
				i,
				int(length),
			)
		}
		bytes, bytes_ok := read_bytes(r, int(length))
		if !bytes_ok {
			return reader_context(r, "while reading script bytecode pool entry %d", i)
		}
		owned := make([]u8, len(bytes))
		copy(owned, bytes)
		append(&r.bytecode_pool, owned)
	}
	return true
}

write_instance :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
) -> bool {
	if w == nil || L == nil || registry == nil || object == nil {
		return writer_skip(w, "a nil writer, VM, registry, or instance")
	}
	if object.class == nil {
		return writer_skip(w, "the instance has no class")
	}

	descriptor := classes.Find_Class(registry, object.class.name)
	if descriptor == nil {
		return writer_skip(w, "class %q is not registered", object.class.name)
	}

	if classes.Is_A_Class(object, &classes.Part_Class) {
		// A part posed by the animation editor is saved where it rests.
		part := cast(^classes.Part)object
		if rest, posed := classes.Pose_Preview_Rest(part); posed {
			shown, shown_position := part.cframe, part.position
			part.cframe, part.position = rest, {rest.x, rest.y, rest.z}
			defer part.cframe, part.position = shown, shown_position
			return write_instance_record(w, L, registry, object, descriptor)
		}
	}
	return write_instance_record(w, L, registry, object, descriptor)
}

write_instance_record :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
) -> bool {
	if w.version >= KINE_REFERENCE_VERSION {
		w.instance_indices[object] = u32(len(w.instance_indices)) + 1
	}
	serialized_name, serialized_base := classes.Custom_Class_Serialized_Name(object)
	if serialized_base != "" {
		write_symbol(w, fmt.tprintf("%s\x00%s", serialized_name, serialized_base))
	} else {
		write_symbol(w, serialized_name)
	}
	write_symbol(w, object.name)
	write_u8(w, object.archivable ? 1 : 0)
	if w.version < KINE_COMPACT_VERSION {
		if is_export_version(w.version) {
			write_i64(w, 0)
			write_u32(w, 0)
			write_u32(w, 0)
		} else {
			write_i64(w, object.unique_id.Random)
			write_u32(w, object.unique_id.Time)
			write_u32(w, object.unique_id.Index)
		}
	}

	properties, cached := w.class_properties[object.class]
	if !cached {
		properties = classes.Get_Properties(registry, object)
		w.class_properties[object.class] = properties
	}


	property_section := len(w.data)
	if w.version < KINE_COMPACT_VERSION {write_u32(w, 0)}
	property_count: u32 = 0

	if len(object.tags) > 0 {
		tags := strings.join(object.tags[:], "\x00")
		write_symbol(w, "Tags")
		write_u8(w, u8(Value_Tag.String))
		write_string_pooled(w, tags)
		delete(tags)
		property_count += 1
	}
	for property in properties {

		if classes.Is_A_Class(object, &classes.Part_Class) && property == "BrickColor" {
			continue
		}
		if !property_is_saveable(property) ||
		   classes.Audio_Property_Is_Read_Only(object, property) ||
		   classes.Physics2D_Property_Is_Derived(object, property) ||
		   (classes.Imported_Property_Is_Unset(descriptor, object, property) &&
				   !class_reads_property(w, L, object, descriptor, property)) {
			continue
		}
		// Color is the nearest BrickColor to Color3, so loading it would replace the real color.
		if object.class == &classes.SelectionBox_Class && property == "Color" {continue}
		if (object.class == &classes.Handles_Class || object.class == &classes.ArcHandles_Class) &&
		   (property == "MouseButton1Down" ||
				   property == "MouseButton1Up" ||
				   property == "MouseDrag" ||
				   property == "Hovered" ||
				   property == "Dragging") {continue}
		if object.class == &classes.SyntaxHighlighter_Class &&
		   (property == "Rules" || property == "RuleCount") {continue}
		if object.class == &classes.RayValue_Class && property == "Value" {
			ray := (cast(^classes.RayValue)object).value
			write_symbol(w, property)
			write_u8(w, u8(Value_Tag.String))
			write_var_u32(w, 48)
			for value in ([6]f64 {
					ray.Origin.x,
					ray.Origin.y,
					ray.Origin.z,
					ray.Direction.x,
					ray.Direction.y,
					ray.Direction.z,
				}) {write_f64(w, value)}
			property_count += 1
			continue
		}


		if object.class == &classes.CharacterAnimator_Class &&
		   (property == "Status" ||
				   property == "State" ||
				   property == "HorizontalSpeed") {continue}
		if object.class == &classes.CharacterPhysicsSolver_Class {
			switch property {
			case "RigMesh",
			     "Status",
			     "IsReady",
			     "IsGrounded",
			     "GroundNormal",
			     "HorizontalSpeed",
			     "SolveCount",
			     "LeftFootTarget",
			     "RightFootTarget",
			     "LeftHandTarget",
			     "RightHandTarget",
			     "HandContactCount",
			     "CenterOfMass",
			     "SupportCenter",
			     "HasSupport",
			     "ImpactCompression":
				continue
			}
		}

		if classes.Is_A_Class(object, &classes.Sprite2D_Class) &&
		   property == "ImageContent" {continue}
		if object.class.name == "Workspace2D" &&
		   (property == "BodyCount" || property == "ViewportSize") {continue}


		if object.class == &classes.Path2D_Class &&
		   (property == "SelectedControlPoint" || property == "SelectedControlPointData") {
			continue
		}

		if property == "Points" && (object.class == &classes.Shape2D_Class) {
			shape := cast(^classes.Shape2D)object
			write_symbol(w, property)
			write_u8(w, u8(Value_Tag.String))
			write_var_u32(w, u32(len(shape.points) * 8))
			for point in shape.points {write_f32(w, point.X); write_f32(w, point.Y)}
			property_count += 1
			continue
		}

		if object.class == &classes.Camera_Class &&
		   (property == "ViewportSize" || property == "DiagonalFieldOfView") {continue}
		if object.class.name == "DataModel" && property == "Loaded" {continue}
		if object.class.name == "Workspace" &&
		   (property == "CurrentCamera" || property == "FinishedReplicating") {
			continue
		}
		// The editor used to turn SimulatePhysics off to keep the scene still, and saved
		// that with every project. The real setting is saved under its other name.
		if object.class.name == "Workspace" && property == "SimulatePhysics" {
			if read_class_property(
				w,
				L,
				registry,
				object,
				descriptor,
				object.class.name,
				"AutoSimulate",
			) {property_count += 1} else {report_skip(w, object, "property")}
			continue
		}
		if classes.Is_A_Class(object, &classes.Attachment_Class) && property == "CFrame" {

			continue
		}
		if object.class == &classes.HingeConstraint_Class &&
		   (property == "Active" || property == "CurrentAngle") {
			continue
		}
		if object.class == &classes.SpringConstraint_Class &&
		   (property == "Active" || property == "CurrentLength") {
			continue
		}
		if object.class == &classes.RopeConstraint_Class && property == "Active" {continue}
		if (object.class == &classes.NoCollisionConstraint_Class ||
			   object.class == &classes.LinearVelocity_Class ||
			   object.class == &classes.AlignOrientation_Class) &&
		   property == "Active" {continue}
		if object.class == &classes.BillboardGui_Class && property == "CurrentDistance" {continue}
		if object.class == &classes.Sound_Class && property == "EditableSound" {continue}
		if object.class == &classes.EditableSound_Class &&
		   (property == "SampleRate" ||
				   property == "Channels" ||
				   property == "FrameCount" ||
				   property == "TimeLength") {continue}
		if classes.Is_Attachment_Joint(object.class) &&
		   (property == "Active" || property == "CurrentPosition") {
			continue
		}
		if property == "Language" {
			if common := classes.Script_Common_Of(object); common != nil && common.language == "" {
				continue
			}
		}
		if is_export_version(w.version) && property == "Source" {
			if _, is_script := classes.Script_Kind_Of(object); is_script {
				if write_script_source_exported(w, L, registry, object) {
					property_count += 1
					continue
				}
				return false
			}
		}
		if read_class_property(w, L, registry, object, descriptor, object.class.name, property) {
			property_count += 1
			continue
		}
		writer_skip_context(w, "%s", instance_label(object))
		report_skip(w, object, "property")
	}
	if object.class == &classes.SyntaxHighlighter_Class {
		rules := (cast(^classes.SyntaxHighlighter)object).rules[:]
		if len(rules) > 0 {
			size := 0
			for rule in rules {size += 21 + len(rule.head) + len(rule.tail)}
			write_symbol(w, "Rules")
			write_u8(w, u8(Value_Tag.String))
			write_var_u32(w, u32(size))
			for rule in rules {
				write_u8(w, u8(rule.kind))
				write_f32(w, rule.color3.R)
				write_f32(w, rule.color3.G)
				write_f32(w, rule.color3.B)
				write_u32(w, u32(len(rule.head)))
				write_u32(w, u32(len(rule.tail)))
				append(&w.data, rule.head)
				append(&w.data, rule.tail)
			}
			property_count += 1
		}
	}
	if object.class == &classes.Path2D_Class {
		points := classes.Path2D_Control_Points(object)
		if len(points) > 0 {
			write_symbol(w, "ControlPoints")
			write_u8(w, u8(Value_Tag.String))
			write_var_u32(w, u32(len(points) * PATH2D_POINT_BYTES))
			for point in points {
				for udim in ([3]datatypes.UDim2{point.Position, point.LeftTangent, point.RightTangent}) {
					write_f32(w, udim.X_Scale)
					write_f32(w, udim.X_Offset)
					write_f32(w, udim.Y_Scale)
					write_f32(w, udim.Y_Offset)
				}
			}
			property_count += 1
		}
	}
	if object.class == &classes.Cloth_Class {
		cloth := cast(^classes.Cloth)object
		for pin, i in cloth.pin_attachments {
			if pin == nil {continue}
			names := [3]string{fmt.tprintf("PinAttachment%d", i + 1), "", ""}
			if cloth.pin_offsets[i] != {} {names[1] = fmt.tprintf("PinOffset%d", i + 1)}
			if cloth.pin_weights[i] != 1 {names[2] = fmt.tprintf("PinWeight%d", i + 1)}
			for property in names {
				if property == "" {continue}
				if read_class_property(
					w,
					L,
					registry,
					object,
					descriptor,
					object.class.name,
					property,
				) {property_count += 1} else {report_skip(w, object, "property %q", property)}
			}
		}
	}
	if write_editable_data(w, L, registry, object) {property_count += 1}
	extras := classes.Custom_Class_Placeholder_Extras(registry, object)
	for key in extras {
		ref, stored := classes.object_imported_value(object, key)
		if !stored {continue}
		base := vm.StackTop(L)
		vm.PushRegistryReference(L, ref)
		offset := len(w.data)
		symbol_count := len(w.symbols)
		string_count := len(w.strings)
		patch_count := len(w.instance_patches)
		write_symbol(w, key)
		target := classes.Object_From_Argument(L, base + 1)
		if w.version >= KINE_REFERENCE_VERSION && target != nil {
			write_u8(w, u8(Value_Tag.InstanceReference))
			append(&w.instance_patches, Instance_Reference_Patch{len(w.data), target, false})
			write_u32(w, 0)
			property_count += 1
		} else if write_value(w, L, registry, base + 1) {
			property_count += 1
		} else {
			rollback_write(w, offset, symbol_count, string_count, patch_count)
			report_skip(w, object, "property %q", key)
		}
		vm.SetStackTop(L, base)
	}
	delete(extras)
	if w.version >= KINE_COMPACT_VERSION {
		insert_packed_u32(w, property_section, property_count)
	} else {
		patch_u32(w, property_section, property_count)
	}


	attribute_section := len(w.data)
	if w.version < KINE_COMPACT_VERSION {write_u32(w, 0)}
	attribute_count: u32 = 0
	for attribute in object.attributes {
		base := vm.StackTop(L)
		vm.PushRegistryReference(L, attribute.value_ref)

		offset := len(w.data)
		symbol_count := len(w.symbols)
		string_count := len(w.strings)
		patch_count := len(w.instance_patches)
		write_symbol(w, attribute.name)
		if write_value(w, L, registry, base + 1) {
			attribute_count += 1
			vm.SetStackTop(L, base)
			continue
		}
		rollback_write(w, offset, symbol_count, string_count, patch_count)
		vm.SetStackTop(L, base)
		writer_skip_context(w, "%s", instance_label(object))
		report_skip(w, object, "attribute %q", attribute.name)
	}
	if w.version >= KINE_COMPACT_VERSION {
		insert_packed_u32(w, attribute_section, attribute_count)
	} else {
		patch_u32(w, attribute_section, attribute_count)
	}


	child_section := len(w.data)
	if w.version < KINE_COMPACT_VERSION {write_u32(w, 0)}
	child_count: u32 = 0
	for child in object.children {
		if child == nil || child == object || !child.archivable {
			continue
		}
		if w.exclude_child != nil && w.exclude_child(object, child) {
			continue
		}
		offset := len(w.data)
		symbol_count := len(w.symbols)
		string_count := len(w.strings)
		patch_count := len(w.instance_patches)
		if write_instance(w, L, registry, child) {
			child_count += 1
			continue
		}
		if writer_has_fatal(w) {return false}
		rollback_write(w, offset, symbol_count, string_count, patch_count)
		writer_skip_context(w, "%s", instance_label(child))
		report_skip(w, object, "child")
	}
	if w.version >= KINE_COMPACT_VERSION {
		insert_packed_u32(w, child_section, child_count)
	} else {
		patch_u32(w, child_section, child_count)
	}

	return true
}


deserialize_apply_context :: struct {
	registry:   ^classes.Registry,
	object:     ^classes.Object,
	descriptor: rawptr,
	key:        string,
}

deserialize_apply_property :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	value := cast(^deserialize_apply_context)vm.UpvaluePointer(L, 1)
	if value == nil {
		return 0
	}
	_ = classes.descriptor_set(L, value.object, value.descriptor, value.key, 1)
	return 0
}

apply_property :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	key: string,
	value_index: int,
) -> (
	ok: bool,
	err: string,
) {
	if L == nil || object == nil || descriptor == nil {
		return false, ""
	}
	if classes.Custom_Class_Store_Placeholder_Value(L, registry, object, key, value_index) {
		vm.SetStackTop(L, value_index - 1)
		return true, ""
	}

	apply_context := deserialize_apply_context {
		registry   = registry,
		object     = object,
		descriptor = descriptor,
		key        = key,
	}
	vm.PushLightUserdata(L, &apply_context)
	vm.PushFunction(L, "kine_apply_property", deserialize_apply_property, 1)

	vm.PushValue(L, value_index)

	ok, err = vm.ProtectedCall(L, 1, 0)
	vm.SetStackTop(L, value_index - 1)
	return ok, err
}


Apply_Loaded_Service_Properties :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	target: ^classes.Object,
	properties: []Loaded_Service_Property,
) {
	if len(properties) == 0 {return}
	descriptor := classes.Find_Class(registry, target.class.name)
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, vm.THREAD_SECURITY_DATA)
	defer vm.SetThreadSecurityCapabilities(L, previous)

	for property in properties {
		vm.PushRegistryReference(L, property.value_ref)
		if property.name == "Gravity" &&
		   target.class != nil &&
		   target.class.name == "Workspace" &&
		   vm.IsNil(L, vm.StackTop(L)) {
			vm.Pop(L)
			vm.PushNumber(L, 196.2)
		}
		applied, apply_err := apply_property(
			L,
			registry,
			target,
			descriptor,
			property.name,
			vm.StackTop(L),
		)
		if !applied {
			fmt.eprintf(
				"[kine] could not restore %s.%s: %s\n",
				target.class.name,
				property.name,
				apply_err,
			)
		}
		delete(apply_err)
	}
}

loaded_service_property_is_setting :: proc(key: string) -> bool {
	switch key {
	case "Name",
	     "Parent",
	     "Archivable",
	     "CanReplicate",
	     "ReplicationMode",
	     "ReplicationGroup",
	     "Capabilities",
	     "Sandboxed",
	     "CurrentCamera":
		return false
	}
	return true
}

deserialize_apply_attribute :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	value := cast(^deserialize_apply_context)vm.UpvaluePointer(L, 1)
	if value == nil {
		return 0
	}
	name := vm.ArgString(L, 1)
	_ = classes.Set_Attribute(L, value.object, name, 2)
	return 0
}

apply_attribute :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
	name: string,
	value_index: int,
) -> (
	ok: bool,
	err: string,
) {
	if L == nil || object == nil {
		return false, ""
	}
	_ = registry

	apply_context := deserialize_apply_context {
		registry   = registry,
		object     = object,
		descriptor = nil,
		key        = "",
	}
	vm.PushLightUserdata(L, &apply_context)
	vm.PushFunction(L, "kine_apply_attribute", deserialize_apply_attribute, 1)

	vm.PushString(L, name)
	vm.PushValue(L, value_index)

	ok, err = vm.ProtectedCall(L, 2, 0)
	vm.SetStackTop(L, value_index - 1)
	return ok, err
}


read_instance :: proc(
	r: ^Reader,
	L: ^vm.State,
	registry: ^classes.Registry,
	parent: ^classes.Object,
	depth: int = 1,
) -> (
	^classes.Object,
	bool,
) {
	if r == nil || L == nil || registry == nil {
		return nil, reader_fail(r, .Invalid_Argument, "a nil reader, VM, or class registry")
	}

	if depth > KINE_MAX_INSTANCE_DEPTH {
		return nil, reader_fail(
			r,
			.Malformed_Record,
			"instance hierarchy exceeds maximum depth of %d",
			KINE_MAX_INSTANCE_DEPTH,
		)
	}

	class_name, ok := read_symbol(r)
	if !ok {
		return nil, reader_context(r, "while reading an instance's class name")
	}
	placeholder_name := ""
	if separator := strings.index_byte(class_name, 0); separator >= 0 {
		custom_name := class_name[:separator]
		root_name := class_name[separator + 1:]
		if classes.Find_Class(registry, custom_name) != nil {
			class_name = custom_name
		} else {
			class_name = root_name
			placeholder_name = custom_name
		}
	}


	unsupported_class := ""
	object, object_ok := classes.Push_New(registry, &vm.VM{L = L}, class_name, false)
	if (!object_ok || object == nil) && classes.Find_Class(registry, class_name) == nil {
		object, object_ok = classes.Push_New(registry, &vm.VM{L = L}, "Folder", false)
		if object_ok && object != nil {
			unsupported_class = class_name
			class_name = "Folder"
			if r.missing_classes != nil && !slice.contains(r.missing_classes[:], unsupported_class) {
				append(r.missing_classes, strings.clone(unsupported_class))
			}
		}
	}
	if !object_ok || object == nil {
		return nil, reader_fail(
			r,
			.Object_Create_Failed,
			"class %q could not be constructed",
			class_name,
		)
	}


	if class_name == "Lighting" || class_name == "StarterPlayer" {
		for len(object.children) > 0 {
			classes.Destroy_Hierarchy(object.children[len(object.children) - 1])
		}
	}


	vm.Pop(L)
	if r.version >= KINE_REFERENCE_VERSION {
		append(&r.instances, object)
	}

	if parent != nil {
		classes.Set_Parent(object, parent)
	}


	name, name_ok := read_symbol(r)
	if !name_ok {
		classes.Destroy_Hierarchy(object)
		return nil, reader_context(r, "while reading the name of %s", class_name)
	}
	classes.Set_Name(object, name)
	if unsupported_class != "" {
		fmt.eprintf(
			"[kine] %s %q uses a class this engine build doesn't have; it was loaded as a Folder\n",
			unsupported_class,
			object.name,
		)
	}

	archivable, archivable_ok := read_u8(r)
	if !archivable_ok {
		classes.Destroy_Hierarchy(object)
		return nil, reader_context(
			r,
			"while reading the archivable flag of %s %q",
			class_name,
			object.name,
		)
	}
	object.archivable = archivable != 0

	if r.version < KINE_COMPACT_VERSION {
		random, o1 := read_i64(r)
		time, o2 := read_u32(r)
		index, o3 := read_u32(r)
		if !o1 || !o2 || !o3 {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading the unique id of %s %q",
				class_name,
				object.name,
			)
		}
		saved_id := datatypes.UniqueId {
			Random = random,
			Time   = time,
			Index  = index,
		}
		if saved_id != (datatypes.UniqueId{}) && !is_export_version(r.version) {
			r.saved_ids[saved_id] = object
			if !r.fresh_unique_ids {classes.Set_Unique_Id(registry, object, saved_id)}
		}
	}

	if placeholder_name != "" {
		classes.Custom_Class_Mark_Placeholder(object, placeholder_name)
	}
	descriptor := classes.Find_Class(registry, class_name)
	if descriptor == nil {
		classes.Destroy_Hierarchy(object)
		return nil, reader_fail(r, .Unknown_Class, "class %q is not registered", class_name)
	}


	track_service :=
		r.service_properties != nil &&
		parent != nil &&
		parent.parent == nil &&
		classes.Is_A(parent, "DataModel") &&
		classes.Is_A(object, "Service")
	property_count, property_count_ok := read_packed_u32(r)
	if !property_count_ok {
		classes.Destroy_Hierarchy(object)
		return nil, reader_context(
			r,
			"while reading the property count of %s %q",
			class_name,
			object.name,
		)
	}
	for i in 0 ..< property_count {
		key, ok := read_symbol(r)
		if !ok {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading property %d name of %s %q",
				i,
				class_name,
				object.name,
			)
		}
		if key == "Tags" && r.pos < len(r.data) && r.data[r.pos] == u8(Value_Tag.String) {
			r.pos += 1
			tags: string
			tags_owned := false
			tags_ok: bool
			if r.version >= KINE_COMPACT_VERSION {
				tags, tags_ok = read_pooled_string(r)
			} else {
				tags, tags_ok = read_string(r)
				tags_owned = true
			}
			if !tags_ok {
				classes.Destroy_Hierarchy(object)
				return nil, reader_context(
					r,
					"while reading tags of %s %q",
					class_name,
					object.name,
				)
			}
			remaining := tags
			for len(remaining) > 0 {
				tag, _ := strings.split_iterator(&remaining, "\x00")
				if classes.Tag_Name_Is_Valid(tag) {classes.Object_Add_Tag(object, tag)}
			}
			if tags_owned {delete(tags)}
			continue
		}
		if key == "Source" &&
		   is_export_version(r.version) &&
		   r.pos < len(r.data) &&
		   r.data[r.pos] == u8(Value_Tag.ScriptBytecode) {
			r.pos += 1
			index, index_ok := read_var_u32(r)
			if !index_ok {
				classes.Destroy_Hierarchy(object)
				return nil, reader_context(
					r,
					"while reading the bytecode index of %s %q",
					class_name,
					object.name,
				)
			}
			if index == max(u32) {
				continue
			}
			if int(index) >= len(r.bytecode_pool) {
				classes.Destroy_Hierarchy(object)
				return nil, reader_fail(
					r,
					.Malformed_Record,
					"script bytecode index %d of %s %q is outside the pool of %d entries",
					int(index),
					class_name,
					object.name,
					len(r.bytecode_pool),
				)
			}
			if unsupported_class == "" {
				if common := classes.Script_Common_Of(object); common != nil {
					classes.Script_Common_Set_Bytecode(L, common, r.bytecode_pool[index], false)
				}
			}
			continue
		}
		if unsupported_class != "" &&
		   r.version >= KINE_REFERENCE_VERSION &&
		   r.pos < len(r.data) &&
		   r.data[r.pos] == u8(Value_Tag.InstanceReference) {
			r.pos += 1
			if _, index_ok := read_u32(r); !index_ok {
				classes.Destroy_Hierarchy(object)
				return nil, reader_context(
					r,
					"while reading an instance reference of %s %q",
					unsupported_class,
					object.name,
				)
			}
			continue
		}
		if r.version >= KINE_REFERENCE_VERSION &&
		   property_is_instance_reference(object, key) &&
		   r.pos < len(r.data) &&
		   r.data[r.pos] == u8(Value_Tag.InstanceReference) {
			r.pos += 1
			index, index_ok := read_u32(r)
			if !index_ok {
				classes.Destroy_Hierarchy(object)
				return nil, reader_context(
					r,
					"while reading an instance reference of %s %q",
					class_name,
					object.name,
				)
			}
			append(
				&r.instance_references,
				Pending_Instance_Reference{object, descriptor, strings.clone(key), index},
			)
			continue
		}
		if (key == "Value" && object.class == &classes.RayValue_Class) ||
		   (key == "Rules" && object.class == &classes.SyntaxHighlighter_Class) {
			read_ok := false
			if key == "Value" {
				read_ok = read_ray_value(r, object)
			} else {
				read_ok = read_syntax_rules(r, object)
			}
			if !read_ok {
				classes.Destroy_Hierarchy(object)
				return nil, reader_fail(
					r,
					.Malformed_Record,
					"invalid %s in %s %q",
					key,
					class_name,
					object.name,
				)
			}
			continue
		}
		if key == "ControlPoints" && (object.class == &classes.Path2D_Class) {
			if !read_path2d_control_points(r, object) {
				classes.Destroy_Hierarchy(object)
				return nil, reader_fail(
					r,
					.Malformed_Record,
					"invalid Path2D control points in %s %q",
					class_name,
					object.name,
				)
			}
			continue
		}
		if key == "Points" && (object.class == &classes.Shape2D_Class) {
			tag, tag_ok := read_u8(r)
			length, length_ok := read_var_u32(r)
			if !tag_ok ||
			   !length_ok ||
			   tag != u8(Value_Tag.String) ||
			   length % 8 != 0 ||
			   length > 65536 * 8 ||
			   int(length) > len(r.data) - r.pos {
				classes.Destroy_Hierarchy(object)
				return nil, reader_fail(
					r,
					.Malformed_Record,
					"invalid 2D point array in %s %q",
					class_name,
					object.name,
				)
			}
			shape := cast(^classes.Shape2D)object
			clear(&shape.points)
			reserve(&shape.points, int(length / 8))
			for _ in 0 ..< int(length / 8) {
				x, xok := read_f32(r)
				y, yok := read_f32(r)
				if !xok ||
				   !yok ||
				   math.is_nan(x) ||
				   math.is_inf(x) ||
				   math.is_nan(y) ||
				   math.is_inf(y) {
					classes.Destroy_Hierarchy(object)
					return nil, reader_fail(
						r,
						.Malformed_Record,
						"invalid 2D point in %s %q",
						class_name,
						object.name,
					)
				}
				append(&shape.points, datatypes.Vector2{x, y})
			}
			continue
		}
		pending_value_delete(&r.pending)
		if !read_value(r, L, registry) {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading property %q of %s %q",
				key,
				class_name,
				object.name,
			)
		}
		value_index := vm.StackTop(L)


		if key == "UniqueId" {
			if registry.datatypes != nil &&
			   vm.IsUserdataType(L, value_index, &registry.datatypes.unique_id) {
				saved_id := datatypes.Arg_UniqueId(L, value_index, registry.datatypes)
				r.saved_ids[saved_id] = object
				if !r.fresh_unique_ids {classes.Set_Unique_Id(registry, object, saved_id)}
			}
			vm.Pop(L)
			continue
		}

		if key == EDITABLE_DATA_PROPERTY && unsupported_class == "" {
			reader_load_editable_data(r, object)
			vm.Pop(L)
			continue
		}
		if unsupported_class == "" && reader_queue_pending(r, object, descriptor, key, false) {
			vm.Pop(L)
			continue
		}

		if key == "IsLoaded" ||
		   key == "CurrentPhysicalProperties" ||
		   unsupported_class != "" ||
		   (vm.IsNil(L, value_index) && classes.Is_Imported_Property(descriptor, key)) {
			vm.Pop(L)
			continue
		}
		if key == "SimulatePhysics" && class_name == "Workspace" {
			// Saved by an older editor, so it says nothing about the game.
			vm.Pop(L)
			vm.PushBoolean(L, true)
		}
		if track_service {
			if loaded_service_property_is_setting(key) {
				entries := r.service_properties^[object]
				append(
					&entries,
					Loaded_Service_Property{strings.clone(key), vm.RetainValue(L, value_index)},
				)
				r.service_properties^[object] = entries
			}
			vm.Pop(L)
			continue
		}
		applied, apply_err := apply_property(L, registry, object, descriptor, key, value_index)
		if !applied {


			fmt.eprintf(
				"[kine] skipped property %s of %s %q: the setter refused the value%s%s\n",
				key,
				class_name,
				object.name,
				apply_err == "" ? "" : ": ",
				apply_err,
			)
		}
		delete(apply_err)
	}

	if depth > 1 {object.archivable = true}

	attribute_count, attribute_count_ok := read_packed_u32(r)
	if !attribute_count_ok {
		classes.Destroy_Hierarchy(object)
		return nil, reader_context(
			r,
			"while reading the attribute count of %s %q",
			class_name,
			object.name,
		)
	}
	for i in 0 ..< attribute_count {
		name, ok := read_symbol(r)
		if !ok {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading attribute %d name of %s %q",
				i,
				class_name,
				object.name,
			)
		}
		pending_value_delete(&r.pending)
		if !read_value(r, L, registry) {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading attribute %q of %s %q",
				name,
				class_name,
				object.name,
			)
		}
		if reader_queue_pending(r, object, descriptor, name, true) {
			vm.Pop(L)
			continue
		}
		applied, apply_err := apply_attribute(L, registry, object, name, vm.StackTop(L))
		if !applied {
			classes.Destroy_Hierarchy(object)
			defer delete(apply_err)
			return nil, reader_fail(
				r,
				.Property_Rejected,
				"attribute %q of %s could not be stored: %s",
				name,
				class_name,
				object.name,
				apply_err,
			)
		}
		delete(apply_err)
	}


	child_count, child_count_ok := read_packed_u32(r)
	if !child_count_ok {
		classes.Destroy_Hierarchy(object)
		return nil, reader_context(
			r,
			"while reading the child count of %s %q",
			class_name,
			object.name,
		)
	}
	remaining_bytes := len(r.data) - r.pos
	min_record := KINE_MIN_INSTANCE_RECORD_BYTES
	if r.version >= KINE_COMPACT_VERSION {min_record = 6}
	if u64(child_count) > u64(remaining_bytes) / u64(min_record) {
		classes.Destroy_Hierarchy(object)
		return nil, reader_fail(
			r,
			.Malformed_Record,
			"child count %d cannot fit in the remaining %d byte(s)",
			child_count,
			remaining_bytes,
		)
	}


	reserve(&object.children, len(object.children) + int(child_count))


	if r.version >= KINE_REFERENCE_VERSION && child_count >= 64 {
		reserve(&r.instances, len(r.instances) + int(child_count))
	}
	for i in 0 ..< child_count {
		child, ok := read_instance(r, L, registry, object, depth + 1)
		if !ok {
			classes.Destroy_Hierarchy(object)
			return nil, reader_context(
				r,
				"while reading child %d of %s %q",
				i,
				class_name,
				object.name,
			)
		}
		_ = child
	}

	return object, true
}


write_asset_table :: proc(w: ^Writer) -> bool {
	count := len(w.used_ids)
	if count > assetstore.MAX_ASSET_COUNT {
		return writer_skip(
			w,
			"refusing to write %d assets, over the limit of %d",
			count,
			assetstore.MAX_ASSET_COUNT,
		)
	}

	total: i64 = 0
	for id in w.used_ids {
		entry, ok := writer_find_asset(w, id)
		if !ok {
			return writer_skip(
				w,
				"asset %q was registered but is gone by the time the table is written",
				id,
			)
		}
		if len(entry.bytes) > assetstore.MAX_ASSET_BYTES {
			return writer_skip(
				w,
				"asset %q is %d bytes, over the %d byte limit",
				id,
				len(entry.bytes),
				assetstore.MAX_ASSET_BYTES,
			)
		}
		total += i64(len(entry.bytes))
		if total > i64(assetstore.MAX_ASSET_TOTAL_BYTES) {
			return writer_skip(
				w,
				"embedded assets total %d bytes, over the %d byte limit",
				total,
				assetstore.MAX_ASSET_TOTAL_BYTES,
			)
		}
	}

	write_packed_u32(w, u32(count))
	for id in w.used_ids {
		entry, _ := writer_find_asset(w, id)
		write_string(w, entry.id)
		if is_export_version(w.version) && entry.kind != .Path_File {
			// The authored path stays private, but the loaders need its extension
			// to tell an .fbx from a .gltf.
			hint := assetstore.extension_of(entry.path)
			defer delete(hint)
			write_string(w, hint == "" ? "" : fmt.tprintf("asset.%s", hint))
		} else {
			write_string(w, entry.path)
		}
		write_u8(w, u8(entry.kind))
		write_var_u32(w, u32(len(entry.bytes)))
		append(&w.data, ..entry.bytes)
	}
	return true
}


read_asset_table :: proc(r: ^Reader) -> bool {
	count, ok := read_packed_u32(r)
	if !ok {
		return reader_context(r, "while reading the asset count")
	}
	if count > u32(assetstore.MAX_ASSET_COUNT) {
		return reader_fail(
			r,
			.Asset_Count_Exceeded,
			"asset count %d is over the limit of %d",
			count,
			assetstore.MAX_ASSET_COUNT,
		)
	}

	total: i64 = 0
	for i in 0 ..< int(count) {
		id, id_ok := read_string(r)
		if !id_ok {
			return reader_context(r, "while reading the content id of asset %d", i)
		}
		defer delete(id)
		path, path_ok := read_string(r)
		if !path_ok {
			return reader_context(r, "while reading the authored path of asset %q", id)
		}
		defer delete(path)

		kind_byte, kind_ok := read_u8(r)
		if !kind_ok {
			return reader_context(r, "while reading the kind of asset %q", id)
		}
		length_offset := r.pos
		length, length_ok := read_var_u32(r)
		if !length_ok {
			return reader_context(r, "while reading the byte length of asset %q", id)
		}
		if length > u32(assetstore.MAX_ASSET_BYTES) {
			return reader_fail_at(
				r,
				.Asset_Size_Exceeded,
				length_offset,
				"asset %q claims %d bytes, over the %d byte limit",
				id,
				length,
				assetstore.MAX_ASSET_BYTES,
			)
		}
		total += i64(length)
		if total > i64(assetstore.MAX_ASSET_TOTAL_BYTES) {
			return reader_fail(
				r,
				.Asset_Total_Exceeded,
				"the asset table declares %d bytes, over the %d byte limit",
				total,
				assetstore.MAX_ASSET_TOTAL_BYTES,
			)
		}

		bytes, bytes_ok := read_bytes(r, int(length))
		if !bytes_ok {
			return reader_context(r, "while reading the %d bytes of asset %q", length, id)
		}
		if path == assetstore.TERRAIN_SETUP_PATH {
			r.terrain_setup = string(bytes)
			continue
		}
		if path == assetstore.KEPT_LIST_PATH {
			if r.kept_assets != nil {
				lines := string(bytes)
				for line in strings.split_iterator(&lines, "\n") {
					if assetstore.Id_Is_Valid(line) {append(r.kept_assets, strings.clone(line))}
				}
			}
			continue
		}


		if kind_byte == u8(assetstore.Asset_Kind.Data) && classes.Editable_Data_Is_Payload(bytes) {
			if id not_in r.editable_payloads {r.editable_payloads[strings.clone(id)] = bytes}
			continue
		}
		owned := slice.clone(bytes)
		accepted := assetstore.Register_As(id, owned, path, assetstore.Asset_Kind(kind_byte))
		if !accepted {
			return reader_fail(
				r,
				.Asset_Corrupt,
				"asset %q (%s, kind %d) is corrupt or already stored under a different id",
				id,
				path,
				int(kind_byte),
			)
		}
	}
	return true
}


KINE_TERRAIN_MAX_CELLS :: 4 * 1024 * 1024


KINE_TERRAIN_MAX_COORDINATE :: 16000


KINE_TERRAIN_MAX_MATERIAL_COLOURS :: 4096

KINE_TERRAIN_CELL_BYTES :: 17
KINE_TERRAIN_CELL_BYTES_VARIANT :: 18
KINE_TERRAIN_CELL_BYTES_COMPACT :: 12


KINE_TERRAIN_HEADER_BYTES :: 45

Kine_Terrain_Cell :: struct {
	x, y, z:   i32,
	material:  u32,
	occupancy: f32,
	water:     f32,
	variant:   u8,
}


Kine_Terrain :: struct {
	material_variant:   string,
	cells:              [dynamic]Kine_Terrain_Cell,
	voxel_size:         f32,
	iso_level:          f32,
	decoration:         bool,
	raymarching:        bool,
	grass_length:       f32,
	water_color:        datatypes.Color3,
	water_reflectance:  f32,
	water_transparency: f32,
	water_wave_size:    f32,
	water_wave_speed:   f32,
	material_colours:   map[u32]datatypes.Color3,
	variant_name:       string,
	setup:              string,
}


Kine_Terrain_Destroy :: proc(terrain: ^Kine_Terrain) {
	if terrain == nil {
		return
	}
	delete(terrain.cells)
	delete(terrain.material_colours)
	delete(terrain.material_variant)
	delete(terrain.variant_name)
	delete(terrain.setup)
	terrain^ = Kine_Terrain{}
}

kine_write_fixed16 :: proc(w: ^Writer, value: f32) {
	scaled := u16(clamp(value, 0, 1) * 65535.0 + 0.5)
	write_u16(w, scaled)
}

kine_read_fixed16 :: proc(r: ^Reader) -> (f32, bool) {
	value, ok := read_u16(r)
	if !ok {
		return 0, false
	}
	return f32(value) / 65535.0, true
}

write_terrain_table :: proc(w: ^Writer, terrain: ^Kine_Terrain) -> bool {
	if terrain == nil || !(terrain.voxel_size > 0) {


		write_u8(w, 0)
		return true
	}

	write_u8(w, 1)
	flags := u8(terrain.decoration ? 1 : 0)
	if w.version >= KINE_TERRAIN_RAYMARCH_VERSION && terrain.raymarching {flags |= 2}
	write_u8(w, flags)
	write_f32(w, terrain.voxel_size)
	write_f32(w, terrain.iso_level)
	write_f32(w, terrain.grass_length)
	write_f32(w, terrain.water_reflectance)
	write_f32(w, terrain.water_transparency)
	write_f32(w, terrain.water_wave_size)
	write_f32(w, terrain.water_wave_speed)
	write_f32(w, terrain.water_color.R)
	write_f32(w, terrain.water_color.G)
	write_f32(w, terrain.water_color.B)
	if w.version >= 7 {write_string(w, terrain.material_variant)}
	if w.version >= KINE_TERRAIN_VARIANT_VERSION {
		write_string(w, terrain.variant_name)
	}

	colour_count: u32 = 0
	if terrain.material_colours != nil {
		for _ in terrain.material_colours {
			colour_count += 1
		}
	}
	write_packed_u32(w, colour_count)
	if colour_count > 0 {


		keys := make([dynamic]u32, 0, int(colour_count))
		defer delete(keys)
		for material in terrain.material_colours {
			append(&keys, material)
		}
		sort.quick_sort_proc(keys[:], proc(a, b: u32) -> int {
			if a < b {return -1}
			if a > b {return 1}
			return 0
		})
		for material in keys {
			colour := terrain.material_colours[material]
			write_packed_u32(w, material)
			write_f32(w, colour.R)
			write_f32(w, colour.G)
			write_f32(w, colour.B)
		}
	}

	write_packed_u32(w, u32(len(terrain.cells)))
	sorted_cells := make([]Kine_Terrain_Cell, len(terrain.cells))
	copy(sorted_cells, terrain.cells[:])
	defer delete(sorted_cells)
	sort.quick_sort_proc(sorted_cells, proc(a, b: Kine_Terrain_Cell) -> int {
		if a.x != b.x {return -1 if a.x < b.x else 1}
		if a.y != b.y {return -1 if a.y < b.y else 1}
		if a.z != b.z {return -1 if a.z < b.z else 1}
		return 0
	})
	for cell in sorted_cells {
		if w.version >= KINE_COMPACT_VERSION {
			if cell.x < i32(min(i16)) ||
			   cell.x > i32(max(i16)) ||
			   cell.y < i32(min(i16)) ||
			   cell.y > i32(max(i16)) ||
			   cell.z < i32(min(i16)) ||
			   cell.z > i32(max(i16)) {
				return writer_skip(w, "terrain cell coordinates are out of range")
			}
			write_i16(w, i16(cell.x))
			write_i16(w, i16(cell.y))
			write_i16(w, i16(cell.z))
		} else {
			write_i32(w, cell.x)
			write_i32(w, cell.y)
			write_i32(w, cell.z)
		}
		write_u8(w, u8(cell.material))
		kine_write_fixed16(w, cell.occupancy)
		kine_write_fixed16(w, cell.water)
		if w.version >= KINE_TERRAIN_VARIANT_VERSION {write_u8(w, cell.variant)}
	}
	return true
}


read_terrain_table :: proc(r: ^Reader, out: ^Kine_Terrain) -> bool {
	present, ok := read_u8(r)
	if !ok {
		return reader_context(r, "while reading the terrain presence flag")
	}

	if present == 0 {
		return true
	}


	if len(r.data) - r.pos < KINE_TERRAIN_HEADER_BYTES {
		return reader_fail(
			r,
			.Terrain_Truncated,
			"the terrain header needs %d bytes but only %d remain",
			KINE_TERRAIN_HEADER_BYTES,
			len(r.data) - r.pos,
		)
	}

	table: Kine_Terrain
	table.material_colours = make(map[u32]datatypes.Color3)


	defer Kine_Terrain_Destroy(&table)

	decoration, decoration_ok := read_u8(r)
	voxel_size, voxel_size_ok := read_f32(r)
	iso_level, iso_level_ok := read_f32(r)
	grass_length, grass_ok := read_f32(r)
	reflectance, reflectance_ok := read_f32(r)
	transparency, transparency_ok := read_f32(r)
	wave_size, wave_size_ok := read_f32(r)
	wave_speed, wave_speed_ok := read_f32(r)
	red, red_ok := read_f32(r)
	green, green_ok := read_f32(r)
	blue, blue_ok := read_f32(r)
	if !decoration_ok ||
	   !voxel_size_ok ||
	   !iso_level_ok ||
	   !grass_ok ||
	   !reflectance_ok ||
	   !transparency_ok ||
	   !wave_size_ok ||
	   !wave_speed_ok ||
	   !red_ok ||
	   !green_ok ||
	   !blue_ok {
		return reader_fail(
			r,
			.Terrain_Truncated,
			"the terrain header needs 45 bytes but the stream ends partway through it",
		)
	}


	if !(voxel_size > 0) || !(iso_level > 0) {
		return reader_fail(
			r,
			.Terrain_Invalid_Grid,
			"voxel size %f and iso level %f; both must be greater than zero",
			voxel_size,
			iso_level,
		)
	}

	table.voxel_size = voxel_size
	table.iso_level = iso_level
	table.decoration = decoration != 0
	if r.version >= KINE_TERRAIN_RAYMARCH_VERSION {
		table.decoration = decoration & 1 != 0
		table.raymarching = decoration & 2 != 0
	}
	table.grass_length = grass_length
	table.water_reflectance = reflectance
	table.water_transparency = transparency
	table.water_wave_size = wave_size
	table.water_wave_speed = wave_speed
	table.water_color = datatypes.Color3{red, green, blue}
	if r.version >= 7 {
		variant, variant_ok := read_string(r)
		if !variant_ok {return reader_context(r, "while reading the terrain material variant")}
		table.material_variant = variant
	}
	if r.version >= KINE_TERRAIN_VARIANT_VERSION {
		variant_name, variant_name_ok := read_string(r)
		if !variant_name_ok {
			return reader_context(r, "while reading the terrain variant name")
		}
		table.variant_name = variant_name
	}

	colour_count, colour_count_ok := read_packed_u32(r)
	if !colour_count_ok {
		return reader_context(r, "while reading the terrain material colour count")
	}
	if colour_count > KINE_TERRAIN_MAX_MATERIAL_COLOURS {
		return reader_fail(
			r,
			.Malformed_Record,
			"terrain material colour count %d is over the limit of %d",
			colour_count,
			KINE_TERRAIN_MAX_MATERIAL_COLOURS,
		)
	}
	for i in 0 ..< int(colour_count) {
		material, material_ok := read_packed_u32(r)
		if !material_ok {
			return reader_context(r, "while reading material colour %d", i)
		}
		colour_red, colour_red_ok := read_f32(r)
		colour_green, colour_green_ok := read_f32(r)
		colour_blue, colour_blue_ok := read_f32(r)
		if !colour_red_ok || !colour_green_ok || !colour_blue_ok {
			return reader_context(r, "while reading the colour of material %d", material)
		}
		table.material_colours[material] = datatypes.Color3{colour_red, colour_green, colour_blue}
	}

	count_offset := r.pos
	count, count_ok := read_packed_u32(r)
	if !count_ok {
		return reader_context(r, "while reading the terrain cell count")
	}
	if count > u32(KINE_TERRAIN_MAX_CELLS) {
		return reader_fail_at(
			r,
			.Terrain_Cell_Count_Exceeded,
			count_offset,
			"terrain claims %d cells, over the limit of %d",
			count,
			KINE_TERRAIN_MAX_CELLS,
		)
	}


	cell_stride := KINE_TERRAIN_CELL_BYTES
	if r.version >= KINE_TERRAIN_VARIANT_VERSION {cell_stride = KINE_TERRAIN_CELL_BYTES_VARIANT}
	if r.version >= KINE_COMPACT_VERSION {cell_stride = KINE_TERRAIN_CELL_BYTES_COMPACT}
	coord_size := 4
	if cell_stride == KINE_TERRAIN_CELL_BYTES_COMPACT {coord_size = 2}
	available := len(r.data) - r.pos
	if i64(count) * i64(cell_stride) > i64(available) {
		return reader_fail_at(
			r,
			.Terrain_Cell_Count_Exceeded,
			count_offset,
			"terrain claims %d cells needing %d bytes but only %d remain",
			count,
			int(i64(count) * i64(cell_stride)),
			available,
		)
	}

	table.cells = make([dynamic]Kine_Terrain_Cell, 0, int(count))
	resize(&table.cells, int(count))
	cell_bytes := r.data[r.pos:r.pos + int(count) * cell_stride]
	for i in 0 ..< int(count) {
		base := i * cell_stride
		x: i32
		y: i32
		z: i32
		if coord_size == 2 {
			x = i32(transmute(i16)[2]u8{cell_bytes[base], cell_bytes[base + 1]})
			y = i32(transmute(i16)[2]u8{cell_bytes[base + 2], cell_bytes[base + 3]})
			z = i32(transmute(i16)[2]u8{cell_bytes[base + 4], cell_bytes[base + 5]})
		} else {
			x = transmute(i32)[4]u8 {
				cell_bytes[base],
				cell_bytes[base + 1],
				cell_bytes[base + 2],
				cell_bytes[base + 3],
			}
			y = transmute(i32)[4]u8 {
				cell_bytes[base + 4],
				cell_bytes[base + 5],
				cell_bytes[base + 6],
				cell_bytes[base + 7],
			}
			z = transmute(i32)[4]u8 {
				cell_bytes[base + 8],
				cell_bytes[base + 9],
				cell_bytes[base + 10],
				cell_bytes[base + 11],
			}
		}
		fields_at := base + 3 * coord_size
		material := cell_bytes[fields_at]
		occupancy :=
			f32(transmute(u16)[2]u8{cell_bytes[fields_at + 1], cell_bytes[fields_at + 2]}) /
			65535.0
		water :=
			f32(transmute(u16)[2]u8{cell_bytes[fields_at + 3], cell_bytes[fields_at + 4]}) /
			65535.0
		if x < -KINE_TERRAIN_MAX_COORDINATE ||
		   x > KINE_TERRAIN_MAX_COORDINATE ||
		   y < -KINE_TERRAIN_MAX_COORDINATE ||
		   y > KINE_TERRAIN_MAX_COORDINATE ||
		   z < -KINE_TERRAIN_MAX_COORDINATE ||
		   z > KINE_TERRAIN_MAX_COORDINATE {
			return reader_fail(
				r,
				.Terrain_Cell_Out_Of_Range,
				"cell %d of %d sits at (%d, %d, %d); every axis must be within %d",
				i,
				count,
				x,
				y,
				z,
				KINE_TERRAIN_MAX_COORDINATE,
			)
		}
		variant: u8 = 0
		if cell_stride > fields_at - base + 5 {variant = cell_bytes[fields_at + 5]}
		table.cells[i] = Kine_Terrain_Cell {
			x         = x,
			y         = y,
			z         = z,
			material  = u32(material),
			occupancy = occupancy,
			water     = water,
			variant   = variant,
		}
	}
	r.pos += int(count) * cell_stride


	if out != nil {
		out^ = table
		table.cells = nil
		table.material_colours = nil
		table.material_variant = ""
		table.variant_name = ""
	}
	return true
}


Serialize :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	object: ^classes.Object,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool = nil,
	terrain: ^Kine_Terrain = nil,
	script_asset_root := "",
	project_output_file := "",
	project_output_directory := "",
	format_version: u8 = KINE_VERSION,
	scenes: []Kine_Scene = nil,
	start_scene := "",
	live_editables := false,
	carried_assets: []string = nil,
	kept_assets: []string = nil,
) -> (
	[]u8,
	Error,
) {
	if format_version < KINE_LEGACY_VERSION || format_version > KINE_MAX_VERSION {
		return nil, Error_Make(
			.Unsupported_Version,
			-1,
			"cannot save KINE version %d (supported versions %d through %d)",
			format_version,
			KINE_LEGACY_VERSION,
			KINE_MAX_VERSION,
		)
	}
	return serialize(
		registry,
		L,
		object,
		format_version,
		exclude_child,
		terrain,
		script_asset_root,
		project_output_file,
		project_output_directory,
		scenes,
		start_scene,
		live_editables,
		carried_assets,
		kept_assets,
	)
}


Serialize_Legacy :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	object: ^classes.Object,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool = nil,
) -> (
	[]u8,
	Error,
) {
	return serialize(
		registry,
		L,
		object,
		KINE_LEGACY_VERSION,
		exclude_child,
		nil,
		"",
		"",
		"",
		nil,
		"",
	)
}

serialize :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	object: ^classes.Object,
	version: u8,
	exclude_child: proc(parent: ^classes.Object, object: ^classes.Object) -> bool,
	terrain: ^Kine_Terrain,
	script_asset_root, project_output_file, project_output_directory: string,
	scenes: []Kine_Scene,
	start_scene: string,
	live_editables := false,
	carried_assets: []string = nil,
	kept_assets: []string = nil,
) -> (
	[]u8,
	Error,
) {
	if len(scenes) > 0 && version < KINE_SCENE_VERSION {
		return nil, Error_Make(
			.Unsupported_Version,
			-1,
			"scenes need KINE version %d; cannot save them as version %d",
			KINE_SCENE_VERSION,
			version,
		)
	}
	if err := scene_table_validate(scenes, start_scene); !Error_Is_None(err) {return nil, err}
	if is_export_version(version) {
		for scene in scenes {
			if len(scene.data) >= 5 &&
			   string(scene.data[:4]) == KINE_MAGIC &&
			   !is_export_version(scene.data[4]) {
				return nil, Error_Make(
					.Unsupported_Version,
					-1,
					"scene %q is KINE version %d; an exported game needs every scene at version %d",
					scene.name,
					int(scene.data[4]),
					KINE_EXPORT_VERSION,
				)
			}
		}
	}
	if registry == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the class registry is nil")
	}
	if L == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the script VM is nil")
	}
	if object == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the root instance is nil")
	}

	base := vm.StackTop(L)
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, vm.THREAD_SECURITY_DATA)
	defer vm.SetThreadSecurityCapabilities(L, previous)
	defer vm.SetStackTop(L, base)


	tree := Writer {
		data              = make([dynamic]u8, 0, 4096),
		exclude_child     = exclude_child,
		embed_assets      = version >= KINE_ASSET_VERSION,
		script_asset_root = script_asset_root,
		version           = version,
		class_properties  = make(map[^classes.Class_Info][dynamic]string),
		native_imported   = make(map[Native_Imported_Key]bool),
		symbol_indices    = make(map[string]u32),
		bytecode_indices  = make(map[string]u32),
		pool_strings      = true,
		root              = object,
		live_editables    = live_editables,
	}
	for child in object.children {
		if child != nil && child.parent != object {tree.root_is_container = true; break}
	}


	defer {
		for _, properties in tree.class_properties {delete(properties)}
		delete(tree.class_properties)
		delete(tree.native_imported)
		for id in tree.used_ids {
			delete(id)
		}
		delete(tree.data)
		delete(tree.used_ids)
		delete(tree.used_seen)
		for path in tree.script_assets_seen {delete(path)}
		delete(tree.script_assets_seen)
		for uri in tree.project_files {delete(uri)}
		delete(tree.project_files)
		for _, asset in tree.path_assets {
			delete(asset.id)
			delete(asset.path)
			delete(asset.bytes)
		}
		delete(tree.path_assets)
		delete(tree.warn)
		Error_Delete(&tree.fatal)
		delete(tree.instance_indices)
		delete(tree.instance_patches)
		for _, uri in tree.editable_uris {delete(uri)}
		delete(tree.editable_uris)
		for symbol in tree.symbols {delete(symbol)}
		delete(tree.symbols)
		delete(tree.symbol_indices)
		for entry in tree.bytecode_pool {delete(entry)}
		delete(tree.bytecode_pool)
		delete(tree.bytecode_indices)
		for value in tree.strings {delete(value)}
		delete(tree.strings)
		delete(tree.string_indices)
	}

	for id in carried_assets {
		if _, found := assetstore.Find(id); found {note_asset(&tree, id)}
	}
	if terrain != nil && terrain.setup != "" && version >= KINE_ASSET_VERSION {
		_ = note_path_asset(
			&tree,
			assetstore.TERRAIN_SETUP_PATH,
			slice.clone(transmute([]u8)terrain.setup),
		)
	}
	if len(kept_assets) > 0 && version >= KINE_ASSET_VERSION {
		for id in kept_assets {
			entry, found := assetstore.Find(id)
			if !found {continue}
			note_asset(&tree, id)
			serializer_note_gltf_sidecars(&tree, id, entry.path, entry.bytes)
		}
		if !is_export_version(version) {
			list := strings.join(kept_assets, "\n")
			_ = note_path_asset(&tree, assetstore.KEPT_LIST_PATH, transmute([]u8)list)
		}
	}

	if script_asset_root != "" && project_output_file != "" {
		when ODIN_OS == .JS {
			return nil, Error_Make(
				.Invalid_Argument,
				-1,
				"bundling local project files is unavailable in the browser",
			)
		} else {
			if err := bundle_project_files(
				&tree,
				script_asset_root,
				project_output_file,
				project_output_directory,
			); !Error_Is_None(err) {
				return nil, err
			}
		}
	}

	{
		tracy.ZoneNC("KINE Encode Instance Tree", 0xD19A66)
		if !write_instance(&tree, L, registry, object) {
			if writer_has_fatal(&tree) {return nil, Error_Take(&tree.fatal)}
			return nil, writer_error(&tree, .Internal, "could not write the root instance record")
		}
		if writer_has_fatal(&tree) {return nil, Error_Take(&tree.fatal)}
	}
	for patch in tree.instance_patches {
		patch_reference_index(&tree, patch)
	}


	writer := Writer {
		data    = make([dynamic]u8, 0, 1024),
		version = version,
	}


	defer {
		for id in writer.used_ids {
			delete(id)
		}
		delete(writer.data)
		delete(writer.used_ids)
		delete(writer.used_seen)
		delete(writer.warn)
		for entry in writer.bytecode_pool {delete(entry)}
		delete(writer.bytecode_pool)
		delete(writer.bytecode_indices)
	}


	writer.path_assets = tree.path_assets
	writer.used_ids = tree.used_ids
	writer.used_seen = tree.used_seen
	tree.used_ids = nil
	tree.used_seen = nil
	writer.bytecode_pool = tree.bytecode_pool
	tree.bytecode_pool = nil
	writer.bytecode_indices = tree.bytecode_indices
	tree.bytecode_indices = nil

	append(&writer.data, u8('K'), u8('I'), u8('N'), u8('E'), version)
	if version >= KINE_ASSET_VERSION {
		tracy.ZoneNC("KINE Encode Asset Table", 0xD19A66)
		if !write_asset_table(&writer) {
			return nil, writer_error(&writer, .Internal, "could not write the asset table")
		}
	}
	if version >= KINE_SCENE_VERSION {
		write_scene_table(&writer, scenes, start_scene)
	}
	if is_export_version(version) {
		write_bytecode_pool(&writer)
	}


	terrain_writer := Writer {
		data    = make([dynamic]u8, 0, 256),
		version = version,
	}
	defer delete(terrain_writer.data)
	if version >= KINE_TERRAIN_VERSION {
		tracy.ZoneNC("KINE Encode Terrain Table", 0xD19A66)
		if !write_terrain_table(&terrain_writer, terrain) {
			return nil, writer_error(
				&terrain_writer,
				.Internal,
				"could not write the terrain table",
			)
		}
	}

	total_size := len(writer.data) + len(tree.data) + len(terrain_writer.data)
	if total_size > KINE_MAX_STREAM_BYTES {
		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"serialized KINE is %d bytes, over the %d byte limit",
			total_size,
			KINE_MAX_STREAM_BYTES,
		)
	}
	result := make([]u8, total_size)
	asset_end := len(writer.data)
	tree_end := asset_end + len(tree.data)
	copy(result[:asset_end], writer.data[:])
	copy(result[asset_end:tree_end], tree.data[:])
	copy(result[tree_end:], terrain_writer.data[:])
	return result, Error_None
}


read_kine_header :: proc(reader: ^Reader) -> bool {
	if len(reader.data) < 5 {
		Error_Set(
			&reader.err,
			.Truncated,
			0,
			"a .kine stream needs at least a 4 byte magic and a version byte; this one is %d byte(s)",
			len(reader.data),
		)
		return false
	}

	magic, ok := read_bytes(reader, 4)
	if !ok {
		return false
	}
	if string(magic) != KINE_MAGIC {
		Error_Set(
			&reader.err,
			.Bad_Magic,
			0,
			"expected the magic %q but found %q; this is not a .kine file",
			KINE_MAGIC,
			string(magic),
		)
		return false
	}

	version, version_ok := read_u8(reader)
	if !version_ok {
		return false
	}


	reader.version = version


	if version < KINE_LEGACY_VERSION || version > KINE_MAX_VERSION {
		Error_Set(
			&reader.err,
			.Unsupported_Version,
			5,
			"the file is version %d; this build reads %d through %d",
			version,
			KINE_LEGACY_VERSION,
			KINE_MAX_VERSION,
		)
		return false
	}
	return true
}

Deserialize :: proc(
	registry: ^classes.Registry,
	L: ^vm.State,
	parent: ^classes.Object,
	data: []u8,
	terrain: ^Kine_Terrain = nil,
	service_properties: ^Loaded_Service_Properties = nil,
	fresh_unique_ids := false,
	scenes: ^[dynamic]Kine_Scene = nil,
	start_scene: ^string = nil,
	missing_classes: ^[dynamic]string = nil,
	live_editables := false,
	kept_assets: ^[dynamic]string = nil,
) -> (
	^classes.Object,
	Error,
) {
	if registry == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the class registry is nil")
	}
	if L == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the script VM is nil")
	}
	if data == nil {
		return nil, Error_Make(.Invalid_Argument, -1, "the stream is nil")
	}
	if len(data) > KINE_MAX_STREAM_BYTES {
		return nil, Error_Make(
			.Stream_Too_Large,
			0,
			"the KINE stream is %d bytes, over the %d byte limit",
			len(data),
			KINE_MAX_STREAM_BYTES,
		)
	}

	base := vm.StackTop(L)
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, vm.THREAD_SECURITY_DATA)
	defer vm.SetThreadSecurityCapabilities(L, previous)
	defer vm.SetStackTop(L, base)

	reader := Reader {
		data               = data,
		service_properties = service_properties,
		fresh_unique_ids   = fresh_unique_ids,
		missing_classes    = missing_classes,
		live_editables     = live_editables,
		kept_assets        = kept_assets,
	}
	defer Error_Delete(&reader.err)
	defer reader_references_destroy(&reader)

	defer delete(reader.symbols)
	defer delete(reader.strings)
	defer {
		for entry in reader.bytecode_pool {delete(entry)}
		delete(reader.bytecode_pool)
	}

	if !read_kine_header(&reader) {return nil, reader_take(&reader)}
	version := reader.version


	if version >= KINE_ASSET_VERSION && !read_asset_table(&reader) {
		return nil, reader_take(&reader)
	}
	if version >= KINE_SCENE_VERSION && !read_scene_table(&reader, scenes, start_scene) {
		if scenes != nil {Kine_Scenes_Destroy(scenes)}
		return nil, reader_take(&reader)
	}
	if scenes != nil {load_scene_path_assets(scenes[:])}
	if is_export_version(version) && !read_bytecode_pool(&reader) {
		if scenes != nil {Kine_Scenes_Destroy(scenes)}
		return nil, reader_take(&reader)
	}

	defer delete(reader.instances)
	defer {
		for reference in reader.instance_references {delete(reference.key)}
		delete(reader.instance_references)
	}
	object, root_ok := read_instance(&reader, L, registry, parent)
	if !root_ok {
		return nil, reader_take(&reader)
	}
	if version >= KINE_TERRAIN_VERSION && !read_terrain_table(&reader, terrain) {
		classes.Destroy_Hierarchy(object)
		return nil, reader_take(&reader)
	}
	if terrain != nil && reader.terrain_setup != "" {terrain.setup = strings.clone(reader.terrain_setup)}


	if reader.pos != len(reader.data) {
		classes.Destroy_Hierarchy(object)
		Error_Set(
			&reader.err,
			.Trailing_Bytes,
			reader.pos,
			"the stream ends after the last record but %d byte(s) follow it",
			len(reader.data) - reader.pos,
		)
		return nil, reader_take(&reader)
	}


	for reference in reader.instance_references {
		if reference.index > u32(len(reader.instances)) {
			classes.Destroy_Hierarchy(object)
			return nil, Error_Make(
				.Invalid_Argument,
				reader.pos,
				"instance reference is outside the saved tree",
			)
		}
	}
	for reference in reader.instance_references {
		target := reference.index == 0 ? nil : reader.instances[reference.index - 1]
		classes.Push_Object(L, target)
		applied, apply_err := apply_property(
			L,
			registry,
			reference.object,
			reference.descriptor,
			reference.key,
			vm.StackTop(L),
		)
		if !applied {
			fmt.eprintf(
				"[kine] skipped instance reference %s on %s: %s\n",
				reference.key,
				reference.object.name,
				apply_err,
			)
		}
		delete(apply_err)
	}
	reader_apply_pending(&reader, L, registry)
	classes.Custom_Class_Run_Init_List(L, reader.instances[:])
	return object, Error_None
}


write_coordinate :: proc(w: ^Writer, value: f64) {
	if w.version >=
	   KINE_DOUBLE_COORDINATE_VERSION {write_f64(w, value)} else {write_f32(w, f32(value))}
}
write_coordinates :: proc(w: ^Writer, values: []f64) {
	if w.version < KINE_COMPACT_VERSION {
		for value in values {write_coordinate(w, value)}
		return
	}
	mask_len := (len(values) + 7) / 8
	mask_at := len(w.data)
	resize(&w.data, mask_at + mask_len)
	for i in 0 ..< mask_len {w.data[mask_at + i] = 0}
	for value, i in values {
		if f64(f32(value)) == value {
			w.data[mask_at + i / 8] |= 1 << (uint(i) % 8)
			write_f32(w, f32(value))
		} else {
			write_f64(w, value)
		}
	}
}
read_coordinate :: proc(r: ^Reader) -> (f64, bool) {
	if r.version >= KINE_DOUBLE_COORDINATE_VERSION {return read_f64(r)}
	v, ok := read_f32(r)
	return f64(v), ok
}
read_coordinates :: proc(r: ^Reader, values: []f64) -> bool {
	if r.version < KINE_COMPACT_VERSION {
		for &v in values {
			value, ok := read_coordinate(r)
			if !ok {return false}
			v = value
		}
		return true
	}
	mask, mask_ok := read_bytes(r, (len(values) + 7) / 8)
	if !mask_ok {return false}
	for &value, i in values {
		if mask[i / 8] & (1 << (uint(i) % 8)) != 0 {
			short, ok := read_f32(r)
			if !ok {return false}
			value = f64(short)
		} else {
			long, ok := read_f64(r)
			if !ok {return false}
			value = long
		}
	}
	return true
}
