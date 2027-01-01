package services

import "core:fmt"
import "core:math"

import assetstore "../assetstore"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

replication_put_u32 :: proc(bytes: ^[dynamic]u8, value: u32) {
	for shift := 0; shift < 32; shift += 8 {append(bytes, u8(value >> u32(shift)))}
}

replication_put_u64 :: proc(bytes: ^[dynamic]u8, value: u64) {
	for shift := 0; shift < 64; shift += 8 {append(bytes, u8(value >> u64(shift)))}
}

replication_put_string :: proc(bytes: ^[dynamic]u8, value: string) {
	replication_put_u32(bytes, u32(len(value)))
	append(bytes, ..transmute([]u8)value)
}

replication_put_f32 :: proc(bytes: ^[dynamic]u8, value: f32) {
	replication_put_u32(bytes, transmute(u32)value)
}

replication_put_cframe :: proc(bytes: ^[dynamic]u8, frame: datatypes.CFrame) {
	values := [12]f64 {
		frame.x,
		frame.y,
		frame.z,
		frame.r00,
		frame.r01,
		frame.r02,
		frame.r10,
		frame.r11,
		frame.r12,
		frame.r20,
		frame.r21,
		frame.r22,
	}
	for value in values {replication_put_f64(bytes, value)}
}


replication_put_compact_f64s :: proc(bytes: ^[dynamic]u8, values: []f64) {
	mask_offset := len(bytes^)
	mask_size := (len(values) + 3) / 4
	for _ in 0 ..< mask_size {append(bytes, 0)}
	for value, i in values {
		bits := transmute(u64)value
		tag: u8
		if bits == 0 {
			tag = 0
		} else if value == 1 {
			tag = 1
		} else if !math.is_nan(value) && f64(f32(value)) == value {
			tag = 2
			replication_put_f32(bytes, f32(value))
		} else {
			tag = 3
			replication_put_f64(bytes, value)
		}
		bytes^[mask_offset + i / 4] |= tag << u8((i % 4) * 2)
	}
}

replication_read_compact_f64s :: proc(reader: ^Replication_Reader, values: []f64) {
	mask_size := (len(values) + 3) / 4
	if !reader.valid || mask_size > len(reader.data) - reader.offset {
		reader.valid = false
		return
	}
	tags := reader.data[reader.offset:reader.offset + mask_size]
	reader.offset += mask_size
	for &value, i in values {
		tag := (tags[i / 4] >> u8((i % 4) * 2)) & 3
		switch tag {
		case 0:
			value = 0
		case 1:
			value = 1
		case 2:
			value = f64(replication_read_f32(reader))
		case 3:
			value = replication_read_f64(reader)
		}
	}
}

replication_frame_values :: proc(frame: datatypes.CFrame) -> [12]f64 {
	return {
		frame.x,
		frame.y,
		frame.z,
		frame.r00,
		frame.r01,
		frame.r02,
		frame.r10,
		frame.r11,
		frame.r12,
		frame.r20,
		frame.r21,
		frame.r22,
	}
}

replication_frame_from_values :: proc(values: []f64) -> datatypes.CFrame {
	return {
		x = values[0],
		y = values[1],
		z = values[2],
		r00 = values[3],
		r01 = values[4],
		r02 = values[5],
		r10 = values[6],
		r11 = values[7],
		r12 = values[8],
		r20 = values[9],
		r21 = values[10],
		r22 = values[11],
	}
}

Replication_Reader :: struct {
	data:         []u8,
	offset:       int,
	valid:        bool,
	capabilities: u32,
	peer:         ^Replication_Transport_Peer,
}

replication_read_u8 :: proc(reader: ^Replication_Reader) -> u8 {
	if !reader.valid || reader.offset + 1 > len(reader.data) {reader.valid = false; return 0}
	value := reader.data[reader.offset]
	reader.offset += 1
	return value
}

replication_read_u32 :: proc(reader: ^Replication_Reader) -> u32 {
	if !reader.valid || reader.offset + 4 > len(reader.data) {reader.valid = false; return 0}
	value: u32
	for shift := 0; shift < 32; shift += 8 {
		value |= u32(reader.data[reader.offset]) << u32(shift)
		reader.offset += 1
	}
	return value
}

replication_read_u64 :: proc(reader: ^Replication_Reader) -> u64 {
	if !reader.valid || reader.offset + 8 > len(reader.data) {reader.valid = false; return 0}
	value: u64
	for shift := 0; shift < 64; shift += 8 {
		value |= u64(reader.data[reader.offset]) << u64(shift)
		reader.offset += 1
	}
	return value
}

replication_read_string :: proc(reader: ^Replication_Reader) -> string {
	size := replication_read_u32(reader)
	if !reader.valid ||
	   size > 1048576 ||
	   int(size) > len(reader.data) - reader.offset {reader.valid = false; return ""}
	value := string(reader.data[reader.offset:reader.offset + int(size)])
	reader.offset += int(size)
	return value
}

replication_read_f32 :: proc(reader: ^Replication_Reader) -> f32 {
	return transmute(f32)replication_read_u32(reader)
}

replication_read_cframe :: proc(reader: ^Replication_Reader) -> datatypes.CFrame {
	return {
		x = replication_read_f64(reader),
		y = replication_read_f64(reader),
		z = replication_read_f64(reader),
		r00 = replication_read_f64(reader),
		r01 = replication_read_f64(reader),
		r02 = replication_read_f64(reader),
		r10 = replication_read_f64(reader),
		r11 = replication_read_f64(reader),
		r12 = replication_read_f64(reader),
		r20 = replication_read_f64(reader),
		r21 = replication_read_f64(reader),
		r22 = replication_read_f64(reader),
	}
}

Replication_Terrain_Subtype_Header: u8 = 0
Replication_Terrain_Subtype_Batch: u8 = 1
Replication_Terrain_Subtype_End: u8 = 2
Replication_Terrain_Subtype_Stream: u8 = 3


Replication_Terrain_Max_Cells: u32 = 4096
Replication_Terrain_Max_Total_Cells: u32 = 4 * 1024 * 1024


Replication_Terrain_Max_Coordinate: i32 = TERRAIN_STREAM_CELL_LIMIT


replication_put_u16 :: proc(bytes: ^[dynamic]u8, value: u16) {
	append(bytes, u8(value >> 8))
	append(bytes, u8(value & 0xFF))
}

replication_read_u16 :: proc(reader: ^Replication_Reader) -> u16 {
	high := replication_read_u8(reader)
	low := replication_read_u8(reader)
	if !reader.valid {return 0}
	return u16(high) << 8 | u16(low)
}

replication_put_fixed16 :: proc(bytes: ^[dynamic]u8, value: f32) {
	scaled := u16(clamp(value, 0, 1) * 65535.0 + 0.5)
	append(bytes, u8(scaled >> 8))
	append(bytes, u8(scaled & 0xFF))
}

replication_read_fixed16 :: proc(reader: ^Replication_Reader) -> f32 {
	return f32(replication_read_u16(reader)) / 65535.0
}

replication_put_i32 :: proc(bytes: ^[dynamic]u8, value: i32) {
	bits := transmute(u32)value
	append(bytes, u8(bits >> 24))
	append(bytes, u8(bits >> 16))
	append(bytes, u8(bits >> 8))
	append(bytes, u8(bits))
}

replication_read_i32 :: proc(reader: ^Replication_Reader) -> i32 {
	a := replication_read_u8(reader)
	b := replication_read_u8(reader)
	c := replication_read_u8(reader)
	d := replication_read_u8(reader)
	if !reader.valid {return 0}
	return transmute(i32)(u32(a) << 24 | u32(b) << 16 | u32(c) << 8 | u32(d))
}


encode_terrain_header :: proc(bytes: ^[dynamic]u8, terrain: ^Terrain) {
	append(bytes, Replication_Terrain_Subtype_Header)
	replication_put_u32(bytes, u32(Terrain_Cell_Count(terrain)))
	replication_put_f32(bytes, terrain.voxel_size)
	replication_put_f32(bytes, terrain.iso_level)
	replication_put_u32(bytes, u32(terrain.draw_version))
}


encode_terrain_batch :: proc(bytes: ^[dynamic]u8, cells: []Terrain_Cell_Record) {
	append(bytes, Replication_Terrain_Subtype_Batch)
	replication_put_u32(bytes, u32(len(cells)))
	for cell in cells {
		replication_put_i32(bytes, cell.x)
		replication_put_i32(bytes, cell.y)
		replication_put_i32(bytes, cell.z)
		append(bytes, u8(cell.material))
		replication_put_fixed16(bytes, cell.occupancy)
		replication_put_fixed16(bytes, cell.water)
		append(bytes, cell.variant)
	}
}


terrain_stream_wire_floats :: proc(config: ^Terrain_Stream_Config) -> [17]^f32 {
	o := &config.gen
	return {
		&o.voxel_size,
		&o.sea_level,
		&o.base_height,
		&o.mountain_height,
		&o.hill_height,
		&o.snow_line,
		&o.min_y,
		&o.max_y,
		&o.feature_scale,
		&o.cave_size,
		&o.sdf_scale,
		&o.sdf_gain,
		&o.sdf_lacunarity,
		&o.sdf_amplitude,
		&o.sdf_blend,
		&o.sdf_rock_size,
		&o.sdf_rock_density,
	}
}

encode_terrain_stream :: proc(bytes: ^[dynamic]u8, terrain: ^Terrain) {
	append(bytes, Replication_Terrain_Subtype_Stream)
	if terrain.stream == nil {
		append(bytes, 0)
		return
	}
	append(bytes, 1)
	config := terrain.stream.config
	seed := transmute(u64)config.gen.seed
	replication_put_u32(bytes, u32(seed >> 32))
	replication_put_u32(bytes, u32(seed & 0xffffffff))
	for value in terrain_stream_wire_floats(&config) {replication_put_f32(bytes, value^)}
	replication_put_f32(bytes, f32(config.radius))
	replication_put_f32(bytes, f32(config.view_distance))
	replication_put_f32(bytes, f32(config.collision_radius))
	flags: u8
	if config.gen.caves {flags |= 1}
	if config.gen.overhangs {flags |= 2}
	if config.gen.biomes {flags |= 4}
	if config.gen.sdf_style {flags |= 8}
	if terrain.flat_shading {flags |= 16}
	if config.gen.height_map.source != nil {flags |= 32}
	if terrain.detailed {flags |= 64}
	append(bytes, flags, u8(config.gen.sdf_octaves), u8(config.gen.sdf_material))
	if config.gen.height_map.source != nil {encode_terrain_heightmap(bytes, &config.gen.height_map)}
}

decode_terrain_stream :: proc(
	reader: ^Replication_Reader,
) -> (
	config: Terrain_Stream_Config,
	active: bool,
	ok: bool,
) {
	config = terrain_default_stream_config()
	active = replication_read_u8(reader) != 0
	if !reader.valid || !active {return config, active, reader.valid}
	high := u64(replication_read_u32(reader))
	low := u64(replication_read_u32(reader))
	config.gen.seed = transmute(i64)(high << 32 | low)
	for value in terrain_stream_wire_floats(&config) {value^ = replication_read_f32(reader)}
	radius := replication_read_f32(reader)
	view_distance := replication_read_f32(reader)
	collision_radius := replication_read_f32(reader)
	flags := replication_read_u8(reader)
	config.gen.sdf_octaves = int(replication_read_u8(reader))
	config.gen.sdf_material = enums.Material(replication_read_u8(reader))
	if !reader.valid ||
	   !physics_finite_f32(radius) ||
	   !physics_finite_f32(view_distance) ||
	   !physics_finite_f32(collision_radius) {
		reader.valid = false
		return config, false, false
	}
	config.radius = f64(radius)
	config.view_distance = f64(view_distance)
	config.collision_radius = f64(collision_radius)
	config.gen.caves = flags & 1 != 0
	config.gen.overhangs = flags & 2 != 0
	config.gen.biomes = flags & 4 != 0
	config.gen.sdf_style = flags & 8 != 0
	config.gen.flat_shading = flags & 16 != 0
	config.detailed = flags & 64 != 0
	if flags & 32 != 0 && !decode_terrain_heightmap(reader, &config.gen) {return config, false, false}
	return config, true, true
}


decode_terrain_header :: proc(
	reader: ^Replication_Reader,
) -> (
	voxel_size, iso_level: f32,
	draw_version: u32,
	declared: u32,
	ok: bool,
) {
	if !reader.valid {return 0, 0, 0, 0, false}


	declared = replication_read_u32(reader)
	voxel_size = replication_read_f32(reader)
	iso_level = replication_read_f32(reader)
	draw_version = replication_read_u32(reader)
	if !reader.valid {return 0, 0, 0, 0, false}


	if !physics_finite_f32(voxel_size) ||
	   !physics_finite_f32(iso_level) ||
	   voxel_size <= 0 ||
	   iso_level <= 0 ||
	   declared > Replication_Terrain_Max_Total_Cells {return 0, 0, 0, 0, false}
	return voxel_size, iso_level, draw_version, declared, true
}


decode_terrain_batch :: proc(
	reader: ^Replication_Reader,
) -> (
	cells: [dynamic]Terrain_Cell_Record,
	ok: bool,
) {
	if !reader.valid {return}
	count := replication_read_u32(reader)
	if !reader.valid {return}
	if count > Replication_Terrain_Max_Cells {reader.valid = false; return}


	if int(count) > (len(reader.data) - reader.offset) / 18 {
		reader.valid = false
		return
	}

	reserve := int(count)
	cells = make([dynamic]Terrain_Cell_Record, 0, reserve)
	defer if !ok {delete(cells); cells = nil}
	for _ in 0 ..< int(count) {
		cell: Terrain_Cell_Record
		cell.x = replication_read_i32(reader)
		cell.y = replication_read_i32(reader)
		cell.z = replication_read_i32(reader)
		material := replication_read_u8(reader)
		cell.occupancy = replication_read_fixed16(reader)
		cell.water = replication_read_fixed16(reader)
		if !reader.valid {return}
		if cell.x < -Replication_Terrain_Max_Coordinate ||
		   cell.x > Replication_Terrain_Max_Coordinate ||
		   cell.y < -Replication_Terrain_Max_Coordinate ||
		   cell.y > Replication_Terrain_Max_Coordinate ||
		   cell.z < -Replication_Terrain_Max_Coordinate ||
		   cell.z > Replication_Terrain_Max_Coordinate {
			reader.valid = false
			return
		}
		if !enums.Material_Is_Valid(int(material)) {reader.valid = false; return}
		cell.variant = replication_read_u8(reader)
		if !reader.valid {return}
		cell.material = enums.Material(material)
		append(&cells, cell)
	}
	ok = true
	return
}


Replication_Asset_Subtype_Entry: u8 = 0
Replication_Asset_Subtype_End: u8 = 1


Replication_Asset_Subtype_Begin: u8 = 2
Replication_Asset_Subtype_Chunk: u8 = 3


Replication_Asset_Max_Chunk: u32 = 256 * 1024


Replication_Asset_Max_Path: u32 = 4096


Replication_Asset_Max_Id_Length: u32 = 16

encode_asset_entry :: proc(
	bytes: ^[dynamic]u8,
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	data: []u8,
) {
	append(bytes, Replication_Asset_Subtype_Entry)
	replication_put_string(bytes, id)
	replication_put_string(bytes, path)
	append(bytes, u8(kind))
	replication_put_u32(bytes, u32(len(data)))
	append(bytes, ..data)
}


decode_asset_entry_body :: proc(
	reader: ^Replication_Reader,
) -> (
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	data: []u8,
	ok: bool,
) {
	if !reader.valid {return "", "", .Unknown, nil, false}
	id = replication_read_string(reader)
	if !reader.valid || id == "" || len(id) > int(Replication_Asset_Max_Id_Length) {
		reader.valid = false
		return
	}
	path = replication_read_string(reader)
	if !reader.valid || len(path) > int(Replication_Asset_Max_Path) {
		reader.valid = false
		return
	}
	kind = assetstore.Asset_Kind(replication_read_u8(reader))
	if !reader.valid {return}
	length := replication_read_u32(reader)
	if !reader.valid {return}
	if length > u32(assetstore.MAX_ASSET_BYTES) || int(length) > len(reader.data) - reader.offset {
		reader.valid = false
		return
	}
	data = reader.data[reader.offset:reader.offset + int(length)]
	reader.offset += int(length)
	ok = true
	return
}


decode_asset_entry :: proc(
	reader: ^Replication_Reader,
) -> (
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	data: []u8,
	ok: bool,
) {
	if !reader.valid || reader.offset >= len(reader.data) {
		reader.valid = false
		return "", "", .Unknown, nil, false
	}
	subtype := reader.data[reader.offset]
	reader.offset += 1
	if subtype != Replication_Asset_Subtype_Entry {
		reader.valid = false
		return "", "", .Unknown, nil, false
	}
	return decode_asset_entry_body(reader)
}


encode_asset_begin :: proc(
	bytes: ^[dynamic]u8,
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	total: u32,
) {
	append(bytes, Replication_Asset_Subtype_Begin)
	replication_put_string(bytes, id)
	replication_put_string(bytes, path)
	append(bytes, u8(kind))
	replication_put_u32(bytes, total)
}


encode_asset_chunk :: proc(bytes: ^[dynamic]u8, index: u32, data: []u8) {
	append(bytes, Replication_Asset_Subtype_Chunk)
	replication_put_u32(bytes, index)
	append(bytes, ..data)
}

decode_asset_begin :: proc(
	reader: ^Replication_Reader,
) -> (
	id: string,
	path: string,
	kind: assetstore.Asset_Kind,
	total: u32,
	ok: bool,
) {
	if !reader.valid {return "", "", .Unknown, 0, false}
	id = replication_read_string(reader)
	if !reader.valid || id == "" || len(id) > int(Replication_Asset_Max_Id_Length) {
		reader.valid = false
		return
	}
	path = replication_read_string(reader)
	if !reader.valid || len(path) > int(Replication_Asset_Max_Path) {
		reader.valid = false
		return
	}
	kind = assetstore.Asset_Kind(replication_read_u8(reader))
	if !reader.valid {return}
	total = replication_read_u32(reader)


	if !reader.valid || total > u32(assetstore.MAX_ASSET_BYTES) {
		reader.valid = false
		return
	}
	ok = true
	return
}


decode_asset_chunk :: proc(reader: ^Replication_Reader) -> (index: u32, data: []u8, ok: bool) {
	if !reader.valid {return 0, nil, false}
	index = replication_read_u32(reader)
	if !reader.valid {return}
	data = reader.data[reader.offset:]
	reader.offset = len(reader.data)
	if len(data) > int(Replication_Asset_Max_Chunk) {
		reader.valid = false
		return 0, nil, false
	}
	ok = true
	return
}

replication_encode_value :: proc(
	L: ^vm.State,
	index: int,
	bytes: ^[dynamic]u8,
	depth: int,
	connection: ^Replication_Peer = nil,
	remote_capabilities: u32 = 0,
) -> bool {
	if depth > 8 || len(bytes^) > 1048576 {return false}
	#partial switch vm.TypeOf(L, index) {
	case .Nil, .None:
		append(bytes, 0)
	case .Boolean:
		append(bytes, vm.ArgBoolean(L, index) ? u8(2) : u8(1))
	case .Number, .Integer:
		value := vm.ArgNumber(L, index)
		if (remote_capabilities & Replication_Capability_Compact_Values) != 0 {
			if value >= -128 &&
			   value <= 127 &&
			   f64(i8(value)) == value &&
			   transmute(u64)value != 0x8000000000000000 {
				append(bytes, 22, transmute(u8)i8(value))
				return true
			}
			if !math.is_nan(value) && f64(f32(value)) == value {
				append(bytes, 23)
				replication_put_f32(bytes, f32(value))
				return true
			}
		}
		append(bytes, 3)
		bits := transmute(u64)value
		for shift := 0; shift < 64; shift += 8 {append(bytes, u8(bits >> u64(shift)))}
	case .String:
		append(bytes, 4)
		value, _ := vm.ToString(L, index)
		if len(value) > int(Replication_Max_Frame_Payload) - len(bytes^) - 4 {return false}
		replication_put_string(bytes, value)
	case .Buffer:
		if (remote_capabilities & Replication_Capability_Buffer) == 0 {return false}
		value, ok := vm.ToBuffer(L, index)
		if !ok || len(value) > int(Replication_Max_Frame_Payload) - len(bytes^) - 5 {return false}
		append(bytes, 21)
		replication_put_u32(bytes, u32(len(value)))
		append(bytes, ..value)
	case .Table:
		append(bytes, 5)
		count_offset := len(bytes^)
		replication_put_u32(bytes, 0)
		count: u32
		table_index := index < 0 ? vm.StackTop(L) + index + 1 : index
		vm.PushNil(L)
		for vm.Next(L, table_index) {
			if count >= 256 ||
			   (vm.TypeOf(L, -2) != .String &&
					   vm.TypeOf(L, -2) != .Number &&
					   vm.TypeOf(L, -2) != .Integer) {
				vm.Pop(L)
				vm.Pop(L)
				return false
			}
			if vm.IsNumber(L, -2) && vm.TypeOf(L, -2) != .String {
				key := vm.ArgNumber(L, -2)
				if !(key >= 1 && key <= 65535) ||
				   f64(i64(key)) != key {vm.Pop(L); vm.Pop(L); return false}
			}
			if !replication_encode_value(
				   L,
				   -2,
				   bytes,
				   depth + 1,
				   connection,
				   remote_capabilities,
			   ) ||
			   !replication_encode_value(
					   L,
					   -1,
					   bytes,
					   depth + 1,
					   connection,
					   remote_capabilities,
				   ) {
				vm.Pop(L)
				vm.Pop(L)
				return false
			}
			count += 1
			vm.Pop(L)
		}
		for i in 0 ..< 4 {bytes^[count_offset + i] = u8(count >> u32(i * 8))}
	case .Vector:
		append(bytes, 6)
		x, y, z := vm.ArgVector3(L, index)
		replication_put_f64(bytes, x)
		replication_put_f64(bytes, y)
		replication_put_f64(bytes, z)
	case .Userdata:
		binding := vm.UserdataBindingOf(L, index)
		if binding == nil {return false}
		extension_codec := datatypes.Find_Native_Codec_By_Binding(
			cast(^datatypes.Registry)binding.owner,
			binding,
		)
		if binding.name == "Color3" {
			append(bytes, 7)
			color := cast(^datatypes.Color3)vm.UserdataValue(L, index)
			replication_put_f32(bytes, color.R)
			replication_put_f32(bytes, color.G)
			replication_put_f32(bytes, color.B)
		} else if binding.name == "CFrame" {
			append(bytes, 8)
			frame := cast(^datatypes.CFrame)vm.UserdataValue(L, index)
			values := [12]f64 {
				frame.x,
				frame.y,
				frame.z,
				frame.r00,
				frame.r01,
				frame.r02,
				frame.r10,
				frame.r11,
				frame.r12,
				frame.r20,
				frame.r21,
				frame.r22,
			}
			for value in values {replication_put_f64(bytes, value)}
		} else if binding.name == "UDim" {
			append(bytes, 9)
			value := cast(^datatypes.UDim)vm.UserdataValue(L, index)
			replication_put_f32(bytes, value.Scale)
			replication_put_f32(bytes, value.Offset)
		} else if binding.name == "UDim2" {
			append(bytes, 10)
			value := cast(^datatypes.UDim2)vm.UserdataValue(L, index)
			replication_put_f32(bytes, value.X_Scale)
			replication_put_f32(bytes, value.X_Offset)
			replication_put_f32(bytes, value.Y_Scale)
			replication_put_f32(bytes, value.Y_Offset)
		} else if binding.name == "Vector2" {
			append(bytes, 11)
			value := cast(^datatypes.Vector2)vm.UserdataValue(L, index)
			replication_put_f32(bytes, value.X)
			replication_put_f32(bytes, value.Y)
		} else if binding.name == "Rect" {
			append(bytes, 12)
			value := cast(^datatypes.Rect)vm.UserdataValue(L, index)
			replication_put_f32(bytes, value.Min.X)
			replication_put_f32(bytes, value.Min.Y)
			replication_put_f32(bytes, value.Max.X)
			replication_put_f32(bytes, value.Max.Y)
		} else if binding.name == "ColorSequence" {
			append(bytes, 13)
			value := cast(^datatypes.ColorSequence)vm.UserdataValue(L, index)
			count := min(len(value.Keypoints), 32)
			replication_put_u32(bytes, u32(count))
			for i in 0 ..< count {
				replication_put_f32(bytes, value.Keypoints[i].Time)
				replication_put_f32(bytes, value.Keypoints[i].Value.R)
				replication_put_f32(bytes, value.Keypoints[i].Value.G)
				replication_put_f32(bytes, value.Keypoints[i].Value.B)
			}
		} else if binding.name == "NumberSequence" {
			append(bytes, 14)
			value := cast(^datatypes.NumberSequence)vm.UserdataValue(L, index)
			count := min(len(value.Keypoints), 32)
			replication_put_u32(bytes, u32(count))
			for i in 0 ..< count {
				replication_put_f32(bytes, value.Keypoints[i].Time)
				replication_put_f32(bytes, value.Keypoints[i].Value)
				replication_put_f32(bytes, value.Keypoints[i].Envelope)
			}
		} else if binding.name == "Spline" {
			value := cast(^datatypes.Spline)vm.UserdataValue(L, index)
			if value == nil || len(value.Points) > datatypes.SPLINE_MAX_POINTS {return false}
			append(bytes, 24)
			flags: u8 = 0
			if value.Closed {flags |= 1}
			if value.Linear {flags |= 2}
			append(bytes, flags)
			replication_put_u32(bytes, u32(len(value.Points)))
			for point in value.Points {
				replication_put_f64(bytes, point.x)
				replication_put_f64(bytes, point.y)
				replication_put_f64(bytes, point.z)
			}
		} else if binding.name == "Font" {
			append(bytes, 15)
			value := cast(^datatypes.Font)vm.UserdataValue(L, index)
			replication_put_string(bytes, value.Family)
			replication_put_f32(bytes, f32(value.Weight))
			replication_put_f32(bytes, f32(value.Style))
		} else if binding.name == "InstanceHandle" {
			handle := (cast(^datatypes.InstanceHandle)vm.UserdataValue(L, index))^
			if handle.network_id == 0 && handle.target_id != (datatypes.UniqueId{}) {
				if resolved := datatypes.InstanceHandle_Resolve(
					cast(^datatypes.Registry)binding.owner,
					nil,
					handle,
				); resolved != nil {
					obj := cast(^classes.Object)resolved
					handle.network_id = obj.network_id
				}
			}
			append(bytes, 25)
			replication_put_u64(bytes, transmute(u64)handle.target_id.Random)
			replication_put_u32(bytes, handle.target_id.Time)
			replication_put_u32(bytes, handle.target_id.Index)
			replication_put_u32(bytes, handle.network_id)
		} else if binding.name == "Instance" {
			object := cast(^classes.Object)vm.UserdataValue(L, index)
			if object == nil || object.destroyed {return false}
			if (remote_capabilities & Replication_Capability_Player_Reference) != 0 &&
			   object.class == &Player_Class {
				append(bytes, 20)
				replication_put_u32(bytes, (cast(^Player)object).user_id)
				return true
			}
			if object.network_id == 0 {return false}
			if connection != nil && connection.known[object.network_id] == 0 {return false}
			append(bytes, 17)
			replication_put_u32(bytes, object.network_id)
		} else if extension_codec != nil {
			if extension_codec.flags & datatypes.NATIVE_REPLICATED == 0 {return false}
			size: uintptr
			payload := vm.UserdataValue(L, index)
			status := datatypes.Native_Codec_Encode_Value(
				cast(^datatypes.Registry)binding.owner,
				binding,
				payload,
				nil,
				0,
				&size,
			)
			if status < 0 || size > 1048576 {return false}
			append(bytes, 18)
			replication_put_string(bytes, extension_codec.native_id)
			replication_put_string(bytes, extension_codec.type_name)
			replication_put_u32(bytes, extension_codec.wire_version)
			replication_put_u32(bytes, u32(size))
			if size > 0 {
				offset := len(bytes^)
				resize(bytes, offset + int(size))
				status = datatypes.Native_Codec_Encode_Value(
					cast(^datatypes.Registry)binding.owner,
					binding,
					payload,
					&bytes[offset],
					size,
					&size,
				)
				if status < 0 {
					resize(bytes, offset)
					return false
				}
			}
		} else if binding.tag == enums.ENUM_ITEM_TAG {
			append(bytes, 16)
			item := cast(^enums.Enum_Item)vm.UserdataValue(L, index)
			if item == nil || item.enum_type == nil || item.value < 0 {return false}
			replication_put_string(bytes, item.enum_type.name)
			replication_put_u32(bytes, u32(item.value))
		} else {
			return(
				replication_encode_datatype(L, index, binding, bytes, connection) &&
				len(bytes^) <= 1048576 \
			)
		}
	case:
		return false
	}
	return len(bytes^) <= 1048576
}

replication_decode_value :: proc(
	L: ^vm.State,
	reader: ^Replication_Reader,
	datatype_registry: ^datatypes.Registry,
	depth: int,
	service: ^ReplicatorService = nil,
) {
	if !reader.valid ||
	   depth > 8 ||
	   reader.offset >= len(reader.data) {reader.valid = false; vm.PushNil(L); return}
	tag := reader.data[reader.offset]
	reader.offset += 1
	switch tag {
	case 0:
		vm.PushNil(L)
	case 1, 2:
		vm.PushBoolean(L, tag == 2)
	case 3:
		if reader.offset + 8 > len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		bits: u64
		for shift := 0;
		    shift < 64;
		    shift += 8 {bits |= u64(reader.data[reader.offset]) << u64(shift); reader.offset += 1}
		vm.PushNumber(L, transmute(f64)bits)
	case 4:
		vm.PushString(L, replication_read_string(reader))
	case 5:
		count := replication_read_u32(reader)
		if !reader.valid ||
		   count > 256 ||
		   int(count) > (len(reader.data) - reader.offset) / 2 ||
		   !vm.CheckStack(L, 32) {reader.valid = false; vm.PushNil(L); return}
		vm.NewTable(L, 0, int(count))
		for _ in 0 ..< int(count) {
			replication_decode_value(L, reader, datatype_registry, depth + 1, service)
			replication_decode_value(L, reader, datatype_registry, depth + 1, service)
			if !reader.valid {vm.Pop(L); vm.Pop(L); break}
			if vm.TypeOf(L, -2) == .String {
				key, _ := vm.ToString(L, -2)
				vm.PushValue(L, -1)
				vm.SetField(L, -4, key)
			} else if vm.IsNumber(L, -2) {
				key, valid := vm.ToNumber(L, -2)
				if !valid ||
				   !(key >= 1 && key <= 65535) ||
				   f64(i64(key)) != key {reader.valid = false}
				if reader.valid {
					vm.PushValue(L, -1)
					vm.RawSetIndex(L, -4, int(key))
				}
			} else {reader.valid = false}
			vm.Pop(L)
			vm.Pop(L)
		}
	case 6:
		x := replication_read_f64(reader)
		y := replication_read_f64(reader)
		z := replication_read_f64(reader)
		vm.PushVector3(L, f64(x), f64(y), f64(z))
	case 7:
		color := datatypes.Color3 {
			R = replication_read_f32(reader),
			G = replication_read_f32(reader),
			B = replication_read_f32(reader),
		}
		datatypes.Push_Color3(L, datatype_registry, color)
	case 8:
		frame := datatypes.CFrame{}
		frame.x = replication_read_f64(reader)
		frame.y = replication_read_f64(reader)
		frame.z = replication_read_f64(reader)
		frame.r00 = replication_read_f64(reader)
		frame.r01 = replication_read_f64(reader)
		frame.r02 = replication_read_f64(reader)
		frame.r10 = replication_read_f64(reader)
		frame.r11 = replication_read_f64(reader)
		frame.r12 = replication_read_f64(reader)
		frame.r20 = replication_read_f64(reader)
		frame.r21 = replication_read_f64(reader)
		frame.r22 = replication_read_f64(reader)
		datatypes.Push_CFrame(L, datatype_registry, frame)
	case 9:
		if reader.offset + 8 > len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		value := datatypes.UDim {
			Scale  = replication_read_f32(reader),
			Offset = replication_read_f32(reader),
		}
		datatypes.Push_UDim(L, datatype_registry, value)
	case 10:
		if reader.offset + 16 > len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		value := datatypes.UDim2 {
			X_Scale  = replication_read_f32(reader),
			X_Offset = replication_read_f32(reader),
			Y_Scale  = replication_read_f32(reader),
			Y_Offset = replication_read_f32(reader),
		}
		datatypes.Push_UDim2(L, datatype_registry, value)
	case 11:
		if reader.offset + 8 > len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		value := datatypes.Vector2 {
			X = replication_read_f32(reader),
			Y = replication_read_f32(reader),
		}
		datatypes.Push_Vector2(L, datatype_registry, value)
	case 12:
		if reader.offset + 16 > len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		value := datatypes.Rect {
			Min = datatypes.Vector2 {
				X = replication_read_f32(reader),
				Y = replication_read_f32(reader),
			},
			Max = datatypes.Vector2 {
				X = replication_read_f32(reader),
				Y = replication_read_f32(reader),
			},
		}
		datatypes.Push_Rect(L, datatype_registry, value)
	case 13:
		count := replication_read_u32(reader)
		if count > 32 || reader.offset + int(count) * 16 > len(reader.data) {
			reader.valid = false; vm.PushNil(L); return
		}
		keypoints := make([]datatypes.ColorSequenceKeypoint, count)
		for i in 0 ..< int(count) {
			keypoints[i] = datatypes.ColorSequenceKeypoint {
				Time = replication_read_f32(reader),
				Value = datatypes.Color3 {
					R = replication_read_f32(reader),
					G = replication_read_f32(reader),
					B = replication_read_f32(reader),
				},
			}
		}
		sequence, ok := datatypes.ColorSequence_FromKeypoints(keypoints)
		delete(keypoints)
		if !ok {reader.valid = false; vm.PushNil(L); return}
		datatypes.Push_ColorSequence(L, datatype_registry, sequence)
	case 14:
		count := replication_read_u32(reader)
		if count > 32 || reader.offset + int(count) * 12 > len(reader.data) {
			reader.valid = false; vm.PushNil(L); return
		}
		keypoints := make([]datatypes.NumberSequenceKeypoint, count)
		for i in 0 ..< int(count) {
			keypoints[i] = datatypes.NumberSequenceKeypoint {
				Time     = replication_read_f32(reader),
				Value    = replication_read_f32(reader),
				Envelope = replication_read_f32(reader),
			}
		}
		sequence, ok := datatypes.NumberSequence_FromKeypoints(keypoints)
		delete(keypoints)
		if !ok {reader.valid = false; vm.PushNil(L); return}
		datatypes.Push_NumberSequence(L, datatype_registry, sequence)
	case 15:
		family := replication_read_string(reader)
		if !reader.valid {vm.PushNil(L); return}
		weight := i32(replication_read_f32(reader))
		style := i32(replication_read_f32(reader))
		font := datatypes.Font {
			Family = family,
			Weight = enums.FontWeight(weight),
			Style  = enums.FontStyle(style),
		}
		datatypes.Push_Font(L, datatype_registry, font)
	case 16:
		enum_name := replication_read_string(reader)
		value := i64(replication_read_u32(reader))
		if !reader.valid || datatype_registry == nil || datatype_registry.enums == nil {
			reader.valid = false; vm.PushNil(L); return
		}
		if !enums.Push_Item_By_Value(L, datatype_registry.enums, enum_name, value) {
			reader.valid = false
		}
	case 17:
		id := replication_read_u32(reader)
		entity := replication_entity_by_id(service, id)
		if entity == nil || entity.object == nil || entity.object.destroyed {
			reader.valid = false; vm.PushNil(L); return
		}
		if service != nil && service.mode == .Server && reader.peer != nil {
			connection := replication_peer_of(service, reader.peer)
			if connection == nil ||
			   connection.known[id] == 0 ||
			   !replication_visible(service, connection, entity.object) {
				reader.valid = false; vm.PushNil(L); return
			}
		}
		classes.Push_Object(L, entity.object)
	case 18:
		native_id := replication_read_string(reader)
		type_name := replication_read_string(reader)
		wire_version := replication_read_u32(reader)
		size := replication_read_u32(reader)
		if !reader.valid || size > 1048576 || int(size) > len(reader.data) - reader.offset {
			reader.valid = false; vm.PushNil(L); return
		}
		payload := reader.data[reader.offset:reader.offset + int(size)]
		reader.offset += int(size)
		if !datatypes.Native_Codec_Decode_Value(
			datatype_registry,
			L,
			native_id,
			type_name,
			wire_version,
			raw_data(payload),
			uintptr(size),
		) {
			fmt.eprintf(
				"[replication] skipped unavailable extension datatype %s.%s (wire %d)\n",
				native_id,
				type_name,
				wire_version,
			)
			vm.PushNil(L)
		}
	case 19:
		minimum := replication_read_f32(reader)
		maximum := replication_read_f32(reader)
		value, ok := datatypes.NumberRange_New2(minimum, maximum)
		if !reader.valid || !ok || datatype_registry == nil {
			reader.valid = false
			vm.PushNil(L)
			return
		}
		datatypes.Push_NumberRange(L, datatype_registry, value)
	case 20:
		id := replication_read_u32(reader)
		player: ^Player
		if reader.valid && service != nil {
			players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
			player = Players_Find_By_User_Id(players, id)
		}
		classes.Push_Object(L, &player.object if player != nil else nil)
	case 22, 23:
		if (reader.capabilities & Replication_Capability_Compact_Values) ==
		   0 {reader.valid = false; vm.PushNil(L); return}
		if tag ==
		   22 {vm.PushNumber(L, f64(transmute(i8)replication_read_u8(reader)))} else {vm.PushNumber(L, f64(replication_read_f32(reader)))}
	case 24:
		if reader.offset >= len(reader.data) {reader.valid = false; vm.PushNil(L); return}
		flags := reader.data[reader.offset]
		reader.offset += 1
		count := replication_read_u32(reader)
		if !reader.valid ||
		   count < 2 ||
		   count > datatypes.SPLINE_MAX_POINTS ||
		   int(count) > (len(reader.data) - reader.offset) / 24 {
			reader.valid = false; vm.PushNil(L); return
		}
		points := make([]datatypes.Vector3, count)
		defer delete(points)
		for i in 0 ..< int(count) {
			points[i] = {
				replication_read_f64(reader),
				replication_read_f64(reader),
				replication_read_f64(reader),
			}
		}
		spline, ok := datatypes.Spline_New(points, flags & 1 != 0, flags & 2 != 0)
		if !reader.valid || !ok {reader.valid = false; vm.PushNil(L); return}
		datatypes.Push_Spline(L, datatype_registry, spline)
		datatypes.Spline_Destroy(spline)
	case 21:
		size := replication_read_u32(reader)
		if !reader.valid ||
		   size > Replication_Max_Frame_Payload ||
		   int(size) > len(reader.data) - reader.offset {
			reader.valid = false
			vm.PushNil(L)
			return
		}
		end := reader.offset + int(size)
		vm.PushBuffer(L, reader.data[reader.offset:end])
		reader.offset = end
	case 25:
		if reader.offset + 20 > len(reader.data) {
			reader.valid = false
			vm.PushNil(L)
			return
		}
		target_random := transmute(i64)replication_read_u64(reader)
		target_time := replication_read_u32(reader)
		target_index := replication_read_u32(reader)
		network_id := replication_read_u32(reader)
		if !reader.valid || datatype_registry == nil {
			reader.valid = false
			vm.PushNil(L)
			return
		}
		handle := datatypes.InstanceHandle {
			target_id = datatypes.UniqueId {
				Random = target_random,
				Time   = target_time,
				Index  = target_index,
			},
			network_id = network_id,
		}
		if network_id != 0 {
			handle.target_id = datatypes.UniqueId{}
			if service != nil {
				if entity := replication_entity_by_id(service, network_id);
				   entity != nil && entity.object != nil && !entity.object.destroyed {
					handle.target_id = entity.object.unique_id
				}
			}
		}
		datatypes.Push_InstanceHandle(L, datatype_registry, handle)
	case REPLICATION_TAG_DATATYPE:
		replication_decode_datatype(L, reader, datatype_registry, service)
	case:
		reader.valid = false; vm.PushNil(L)
	}
}


replication_put_f64 :: proc(bytes: ^[dynamic]u8, value: f64) {
	replication_put_u64(bytes, transmute(u64)value)
}
replication_read_f64 :: proc(reader: ^Replication_Reader) -> f64 {
	return transmute(f64)replication_read_u64(reader)
}
