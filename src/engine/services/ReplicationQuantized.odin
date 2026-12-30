package services

import "core:math"
import "core:mem"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"

Replication_Appearance_State :: struct {
	hash:          u64,
	carrier_token: u32,
	confirmed:     u64,
}

REPLICATION_QUANT_SUBTYPE :: u8(4)
REPLICATION_QUANT_FLAG_APPEARANCE :: u8(1)
REPLICATION_QUANT_FLAG_VELOCITY :: u8(2)
REPLICATION_QUANT_FLAG_WIDE :: u8(4)
REPLICATION_QUANT_FLAGS :: u8(7)
REPLICATION_QUANT_NARROW_LIMIT :: 32768.0
REPLICATION_QUAT_BITS :: 20
REPLICATION_QUAT_MAX :: (1 << REPLICATION_QUAT_BITS) - 1
REPLICATION_QUAT_RANGE :: 0.70710678118654752440

Replication_Quantized_State :: struct {
	frame:        datatypes.CFrame,
	sample:       Replication_Sample,
	appearance:   bool,
	name:         string,
	size:         datatypes.Vector3,
	color:        datatypes.Color3,
	transparency: f32,
	anchored:     bool,
	can_collide:  bool,
	material:     enums.Material,
	shape:        enums.PartType,
}

replication_quaternion_from_frame :: proc(frame: datatypes.CFrame) -> [4]f64 {
	trace := frame.r00 + frame.r11 + frame.r22
	q: [4]f64
	if trace > 0 {
		s := 0.5 / math.sqrt(trace + 1)
		q = {(frame.r21 - frame.r12) * s, (frame.r02 - frame.r20) * s, (frame.r10 - frame.r01) * s, 0.25 / s}
	} else if frame.r00 > frame.r11 && frame.r00 > frame.r22 {
		s := 2 * math.sqrt(1 + frame.r00 - frame.r11 - frame.r22)
		q = {0.25 * s, (frame.r01 + frame.r10) / s, (frame.r02 + frame.r20) / s, (frame.r21 - frame.r12) / s}
	} else if frame.r11 > frame.r22 {
		s := 2 * math.sqrt(1 + frame.r11 - frame.r00 - frame.r22)
		q = {(frame.r01 + frame.r10) / s, 0.25 * s, (frame.r12 + frame.r21) / s, (frame.r02 - frame.r20) / s}
	} else {
		s := 2 * math.sqrt(1 + frame.r22 - frame.r00 - frame.r11)
		q = {(frame.r02 + frame.r20) / s, (frame.r12 + frame.r21) / s, 0.25 * s, (frame.r10 - frame.r01) / s}
	}
	length := math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
	if length <= 0 {return {0, 0, 0, 1}}
	for &value in q {value /= length}
	return q
}

replication_frame_rotation_from_quaternion :: proc(frame: ^datatypes.CFrame, q: [4]f64) {
	x, y, z, w := q[0], q[1], q[2], q[3]
	frame.r00 = 1 - 2 * (y * y + z * z)
	frame.r01 = 2 * (x * y - z * w)
	frame.r02 = 2 * (x * z + y * w)
	frame.r10 = 2 * (x * y + z * w)
	frame.r11 = 1 - 2 * (x * x + z * z)
	frame.r12 = 2 * (y * z - x * w)
	frame.r20 = 2 * (x * z - y * w)
	frame.r21 = 2 * (y * z + x * w)
	frame.r22 = 1 - 2 * (x * x + y * y)
}

replication_pack_quaternion :: proc(q: [4]f64) -> u64 {
	largest := 0
	for index in 1 ..< 4 {
		if abs(q[index]) > abs(q[largest]) {largest = index}
	}
	sign := 1.0 if q[largest] >= 0 else -1.0
	packed := u64(largest) << 60
	slot := 2
	for index in 0 ..< 4 {
		if index == largest {continue}
		normalized := clamp(q[index] * sign / REPLICATION_QUAT_RANGE * 0.5 + 0.5, 0, 1)
		value := u64(math.round(normalized * REPLICATION_QUAT_MAX))
		packed |= value << u64(slot * REPLICATION_QUAT_BITS)
		slot -= 1
	}
	return packed
}

replication_unpack_quaternion :: proc(packed: u64) -> ([4]f64, bool) {
	if packed >> 62 != 0 {return {}, false}
	largest := int((packed >> 60) & 3)
	q: [4]f64
	sum := 0.0
	slot := 2
	for index in 0 ..< 4 {
		if index == largest {continue}
		value := f64((packed >> u64(slot * REPLICATION_QUAT_BITS)) & REPLICATION_QUAT_MAX)
		q[index] = (value / REPLICATION_QUAT_MAX - 0.5) * 2 * REPLICATION_QUAT_RANGE
		sum += q[index] * q[index]
		slot -= 1
	}
	q[largest] = math.sqrt(max(0, 1 - sum))
	length := math.sqrt(sum + q[largest] * q[largest])
	for &value in q {value /= length}
	return q, true
}

replication_appearance_hash :: proc(part: ^classes.Part) -> u64 {
	hash: u64 = 14695981039346656037
	mix :: proc(hash: ^u64, bytes: []u8) {
		for byte in bytes {hash^ = (hash^ ~ u64(byte)) * 1099511628211}
	}
	mix(&hash, transmute([]u8)part.name)
	values := [8]f32 {
		f32(part.size.x),
		f32(part.size.y),
		f32(part.size.z),
		part.color.R,
		part.color.G,
		part.color.B,
		f32(part.transparency),
		0,
	}
	for &value in values {
		bits := transmute([4]u8)value
		mix(&hash, bits[:])
	}
	flags := [4]u8 {
		part.anchored ? 1 : 0,
		part.can_collide ? 1 : 0,
		u8(part.material),
		u8(part.shape),
	}
	mix(&hash, flags[:])
	return hash
}

replication_put_f16 :: proc(bytes: ^[dynamic]u8, value: f64) {
	half := f16(clamp(value, -65504, 65504))
	bits := transmute(u16)half
	append(bytes, u8(bits), u8(bits >> 8))
}

replication_read_f16 :: proc(reader: ^Replication_Reader) -> f64 {
	low := replication_read_u8(reader)
	high := replication_read_u8(reader)
	return f64(transmute(f16)(u16(low) | u16(high) << 8))
}

replication_quantized_supported :: proc(service: ^ReplicatorService, connection: ^Replication_Peer, part: ^classes.Part) -> bool {
	return(
		(connection.client_capabilities &
				service.server_capabilities &
				Replication_Capability_Quantized_Physics) !=
			0 &&
		replication_frame_rotation_valid(part.cframe) &&
		replication_frame_finite(part.cframe) &&
		len(part.name) <= 255 \
	)
}

replication_send_quantized_part_state :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	part: ^classes.Part,
	tick: u32,
	suppress: bool,
	confirmed_token: u32,
	reliable: bool,
	repeat_acknowledged: bool,
) -> (
	bool,
	u32,
	bool,
) {
	id := replication_entity_id(service, &part.object)
	appearance_hash := replication_appearance_hash(part)
	state := connection.appearance_states[id]
	include := state.confirmed != appearance_hash
	linear, angular, valid := replication_body_velocity(service, part)
	valid =
		valid &&
		(connection.client_capabilities & service.server_capabilities & Replication_Capability_Body_Velocity) !=
			0
	frame := simulation_shown_frame(simulation_of(service.data_model), part)
	wide :=
		abs(frame.x) >= REPLICATION_QUANT_NARROW_LIMIT ||
		abs(frame.y) >= REPLICATION_QUANT_NARROW_LIMIT ||
		abs(frame.z) >= REPLICATION_QUANT_NARROW_LIMIT

	storage: [512]u8
	arena: mem.Arena
	mem.arena_init(&arena, storage[:])
	bytes := make([dynamic]u8, 0, 384, mem.arena_allocator(&arena))
	append(&bytes, REPLICATION_QUANT_SUBTYPE)
	replication_put_u32(&bytes, id)
	replication_put_u32(&bytes, tick)
	flags := u8(0)
	if include {flags |= REPLICATION_QUANT_FLAG_APPEARANCE}
	if valid {flags |= REPLICATION_QUANT_FLAG_VELOCITY}
	if wide {flags |= REPLICATION_QUANT_FLAG_WIDE}
	append(&bytes, flags)
	if wide {
		replication_put_f64(&bytes, frame.x)
		replication_put_f64(&bytes, frame.y)
		replication_put_f64(&bytes, frame.z)
	} else {
		replication_put_f32(&bytes, f32(frame.x))
		replication_put_f32(&bytes, f32(frame.y))
		replication_put_f32(&bytes, f32(frame.z))
	}
	replication_put_u64(&bytes, replication_pack_quaternion(replication_quaternion_from_frame(frame)))
	if valid {
		replication_put_f16(&bytes, linear.x)
		replication_put_f16(&bytes, linear.y)
		replication_put_f16(&bytes, linear.z)
		replication_put_f16(&bytes, angular.x)
		replication_put_f16(&bytes, angular.y)
		replication_put_f16(&bytes, angular.z)
	}
	body_end := len(bytes)
	if include {
		append(&bytes, u8(len(part.name)))
		append(&bytes, ..transmute([]u8)part.name)
		replication_put_f32(&bytes, f32(part.size.x))
		replication_put_f32(&bytes, f32(part.size.y))
		replication_put_f32(&bytes, f32(part.size.z))
		replication_put_f32(&bytes, part.color.R)
		replication_put_f32(&bytes, part.color.G)
		replication_put_f32(&bytes, part.color.B)
		replication_put_f32(&bytes, f32(part.transparency))
		append(&bytes, part.anchored ? u8(1) : u8(0))
		append(&bytes, part.can_collide ? u8(1) : u8(0))
		append(&bytes, u8(part.material))
		append(&bytes, u8(part.shape))
	}

	hash: u64 = 14695981039346656037
	for byte in bytes[9:body_end] {hash = (hash ~ u64(byte)) * 1099511628211}
	for shift := u64(0); shift < 64; shift += 8 {
		hash = (hash ~ ((appearance_hash >> shift) & 0xFF)) * 1099511628211
	}
	token := u32(hash & 0xFFFFFFFF)
	if token == 0 {token = 1}
	repeating := suppress && token == confirmed_token
	if repeating && !repeat_acknowledged {return true, token, true}
	replication_put_u32(&bytes, token)
	if !replication_send(service, connection.peer, 5, bytes[:], reliable || repeating) {
		return false, token, false
	}
	if include {
		connection.appearance_states[id] = {
			hash          = appearance_hash,
			carrier_token = token,
			confirmed     = state.confirmed,
		}
	}
	service.quantized_states_sent += 1
	service.quantized_bytes_sent += u64(len(bytes) + 5)
	return true, token, false
}

replication_confirm_appearance :: proc(connection: ^Replication_Peer, id: u32, state_token: u32) {
	state, ok := connection.appearance_states[id]
	if !ok || state.carrier_token == 0 || state.carrier_token != state_token {return}
	state.confirmed = state.hash
	connection.appearance_states[id] = state
}

replication_read_quantized_state :: proc(
	reader: ^Replication_Reader,
	part: ^classes.Part,
	tick: u32,
) -> (
	state: Replication_Quantized_State,
	ok: bool,
) {
	flags := replication_read_u8(reader)
	if !reader.valid || (flags & ~REPLICATION_QUANT_FLAGS) != 0 {return}
	frame: datatypes.CFrame
	if (flags & REPLICATION_QUANT_FLAG_WIDE) != 0 {
		frame.x = replication_read_f64(reader)
		frame.y = replication_read_f64(reader)
		frame.z = replication_read_f64(reader)
	} else {
		frame.x = f64(replication_read_f32(reader))
		frame.y = f64(replication_read_f32(reader))
		frame.z = f64(replication_read_f32(reader))
	}
	q, valid := replication_unpack_quaternion(replication_read_u64(reader))
	if !reader.valid || !valid {return}
	replication_frame_rotation_from_quaternion(&frame, q)
	state.frame = frame
	state.sample = {
		tick  = tick,
		frame = frame,
	}
	if (flags & REPLICATION_QUANT_FLAG_VELOCITY) != 0 {
		if (reader.capabilities & Replication_Capability_Body_Velocity) == 0 {return}
		state.sample.linear_velocity = {
			replication_read_f16(reader),
			replication_read_f16(reader),
			replication_read_f16(reader),
		}
		state.sample.angular_velocity = {
			replication_read_f16(reader),
			replication_read_f16(reader),
			replication_read_f16(reader),
		}
		state.sample.has_velocity =
			replication_vector3_finite(state.sample.linear_velocity) &&
			replication_vector3_finite(state.sample.angular_velocity)
		if !state.sample.has_velocity {return}
	}
	state.name = part.name
	state.size = part.size
	state.color = part.color
	state.transparency = f32(part.transparency)
	state.anchored = part.anchored
	state.can_collide = part.can_collide
	state.material = part.material
	state.shape = part.shape
	if (flags & REPLICATION_QUANT_FLAG_APPEARANCE) != 0 {
		state.appearance = true
		length := int(replication_read_u8(reader))
		if !reader.valid || length > len(reader.data) - reader.offset {return}
		state.name = string(reader.data[reader.offset:reader.offset + length])
		reader.offset += length
		state.size = {
			f64(replication_read_f32(reader)),
			f64(replication_read_f32(reader)),
			f64(replication_read_f32(reader)),
		}
		state.color = {
			R = replication_read_f32(reader),
			G = replication_read_f32(reader),
			B = replication_read_f32(reader),
		}
		state.transparency = replication_read_f32(reader)
		if reader.offset + 4 > len(reader.data) {return}
		state.anchored = reader.data[reader.offset] != 0
		state.can_collide = reader.data[reader.offset + 1] != 0
		state.material = enums.Material(reader.data[reader.offset + 2])
		state.shape = enums.PartType(reader.data[reader.offset + 3])
		reader.offset += 4
	}
	ok = reader.valid && len(reader.data) - reader.offset == 4
	return
}
