package classes

import datatypes "../datatypes"
import "core:math"
import "core:mem"
import "core:slice"
import "core:strings"

EDITABLE_DATA_MAGIC :: "KEDT"
EDITABLE_DATA_VERSION :: 1
EDITABLE_KIND_MESH :: 1
EDITABLE_KIND_SOUND :: 2
EDITABLE_KIND_IMAGE :: 3

Editable_Data_Header :: struct {
	kind:       u8,
	class_name: string,
	name:       string,
	source:     string,
}

editable_data_reader :: struct {
	data: []u8,
	pos:  int,
	bad:  bool,
}

Editable_Kind_Of :: proc(object: ^Object) -> u8 {
	_, kind := editable_mesh_resolve_content(object)
	return kind
}

Editable_From_Reference :: proc(id: u32, kind: u8) -> ^Object {
	if id == 0 {return nil}
	object := cast(^Object)editable_mesh_content_of_id(id, kind)
	if object == nil || object.destroyed {return nil}
	return object
}

Editable_Data_Is_Payload :: proc(data: []u8) -> bool {
	return(
		len(data) > len(EDITABLE_DATA_MAGIC) &&
		string(data[:len(EDITABLE_DATA_MAGIC)]) == EDITABLE_DATA_MAGIC &&
		data[len(EDITABLE_DATA_MAGIC)] == EDITABLE_DATA_VERSION \
	)
}

Editable_Image_Needs_Data :: proc(image: ^EditableImage) -> bool {
	if image.source == "" {return true}
	for byte in image.pixels {if byte != 0 {return true}}
	return false
}

editable_put :: proc(out: ^[dynamic]u8, value: $T) {
	bytes := transmute([size_of(T)]u8)value
	append(out, ..bytes[:])
}

editable_put_string :: proc(out: ^[dynamic]u8, value: string) {
	editable_put(out, u32(len(value)))
	append(out, ..transmute([]u8)value)
}

editable_put_slice :: proc(out: ^[dynamic]u8, values: []$T) {
	editable_put(out, u32(len(values)))
	append(out, ..slice.to_bytes(values))
}

editable_put_short_ids :: proc(out: ^[dynamic]u8, values: []i32) {
	append(out, u8(len(values)))
	append(out, ..slice.to_bytes(values))
}

editable_take_bytes :: proc(r: ^editable_data_reader, count: int) -> []u8 {
	if r.bad || count < 0 || count > len(r.data) - r.pos {
		r.bad = true
		return nil
	}
	bytes := r.data[r.pos:r.pos + count]
	r.pos += count
	return bytes
}

editable_take :: proc(r: ^editable_data_reader, $T: typeid) -> T {
	value: T
	bytes := editable_take_bytes(r, size_of(T))
	if bytes != nil {mem.copy(&value, raw_data(bytes), size_of(T))}
	return value
}

editable_take_string :: proc(r: ^editable_data_reader) -> string {
	return string(editable_take_bytes(r, int(editable_take(r, u32))))
}

editable_take_values :: proc(
	r: ^editable_data_reader,
	$T: typeid,
	count, limit: int,
) -> [dynamic]T {
	if count > limit {r.bad = true}
	bytes := editable_take_bytes(r, count * size_of(T))
	if r.bad || count == 0 {return nil}
	values := make([dynamic]T, count)
	mem.copy(raw_data(values), raw_data(bytes), len(bytes))
	return values
}

editable_take_slice :: proc(r: ^editable_data_reader, $T: typeid, limit: int) -> [dynamic]T {
	return editable_take_values(r, T, int(editable_take(r, u32)), limit)
}

editable_take_ids :: proc(r: ^editable_data_reader, limit, valid: int) -> [dynamic]i32 {
	ids := editable_take_values(r, i32, int(editable_take(r, u8)), limit)
	for id in ids {
		if id < EDITABLE_MESH_NONE || int(id) >= valid {r.bad = true}
	}
	return ids
}

Editable_Data_Encode :: proc(object: ^Object, serial: u32, source: string) -> []u8 {
	kind := Editable_Kind_Of(object)
	if kind == 0 {return nil}
	out: [dynamic]u8
	append(&out, ..transmute([]u8)string(EDITABLE_DATA_MAGIC))
	append(&out, EDITABLE_DATA_VERSION, kind)
	editable_put(&out, serial)
	editable_put_string(&out, object.class.name)
	editable_put_string(&out, object.name)
	editable_put_string(&out, source)
	switch kind {
	case EDITABLE_KIND_IMAGE:
		image := cast(^EditableImage)object
		editable_put(&out, u32(image.width))
		editable_put(&out, u32(image.height))
		append(&out, ..image.pixels)
	case EDITABLE_KIND_SOUND:
		sound := cast(^EditableSound)object
		editable_put(&out, u32(sound.sample_rate))
		editable_put(&out, u32(sound.channels))
		editable_put_slice(&out, sound.samples)
	case EDITABLE_KIND_MESH:
		editable_mesh_encode(&out, cast(^EditableMesh)object)
	}
	return out[:]
}

editable_mesh_encode :: proc(out: ^[dynamic]u8, mesh: ^EditableMesh) {
	append(out, u8(mesh.fixed_size))
	editable_put_slice(out, mesh.vertices[:])
	editable_put_slice(out, mesh.normals[:])
	editable_put_slice(out, mesh.colors[:])
	editable_put_slice(out, mesh.uvs[:])
	editable_put(out, u32(len(mesh.bones)))
	for bone in mesh.bones {
		editable_put_string(out, bone.name)
		editable_put(out, bone.parent)
		append(out, u8(bone.is_virtual))
		editable_put(out, bone.cframe)
		editable_put(out, bone.bind)
		editable_put(out, bone.inverse_bind)
	}
	editable_put(out, u32(len(mesh.faces)))
	for face in mesh.faces {
		editable_put_short_ids(out, face.vertices[:])
		editable_put_short_ids(out, face.normals[:])
		editable_put_short_ids(out, face.colors[:])
		editable_put_short_ids(out, face.uvs[:])
	}
	skinned := 0
	for entry in mesh.vertex_bones {if len(entry) > 0 {skinned += 1}}
	editable_put(out, u32(skinned))
	for entry, vertex in mesh.vertex_bones {
		if len(entry) == 0 {continue}
		editable_put(out, u32(vertex))
		editable_put_short_ids(out, entry[:])
		weights: []f32
		if vertex < len(mesh.vertex_weights) {weights = mesh.vertex_weights[vertex][:]}
		append(out, u8(len(weights)))
		append(out, ..slice.to_bytes(weights))
	}
	editable_put(out, u32(len(mesh.facs_poses)))
	for pose in mesh.facs_poses {
		editable_put(out, i64(pose.action))
		append(out, u8(pose.corrective))
		editable_put_slice(out, pose.bone_ids[:])
		editable_put_slice(out, pose.cframes[:])
	}
}

editable_read_header :: proc(r: ^editable_data_reader) -> Editable_Data_Header {
	header: Editable_Data_Header
	if !Editable_Data_Is_Payload(r.data) {
		r.bad = true
		return header
	}
	r.pos = len(EDITABLE_DATA_MAGIC) + 1
	header.kind = editable_take(r, u8)
	_ = editable_take(r, u32)
	header.class_name = editable_take_string(r)
	header.name = editable_take_string(r)
	header.source = editable_take_string(r)
	return header
}

Editable_Data_Header_Of :: proc(data: []u8) -> (Editable_Data_Header, bool) {
	r := editable_data_reader {
		data = data,
	}
	header := editable_read_header(&r)
	return header, !r.bad
}

Editable_Data_Decode :: proc(object: ^Object, data: []u8) -> bool {
	r := editable_data_reader {
		data = data,
	}
	header := editable_read_header(&r)
	if r.bad || header.kind == 0 || header.kind != Editable_Kind_Of(object) {return false}
	switch header.kind {
	case EDITABLE_KIND_IMAGE:
		width, height := int(editable_take(&r, u32)), int(editable_take(&r, u32))
		if r.bad ||
		   width < 1 ||
		   height < 1 ||
		   width > EDITABLE_IMAGE_MAX_SIZE ||
		   height > EDITABLE_IMAGE_MAX_SIZE {return false}
		pixels := editable_take_bytes(&r, width * height * 4)
		if r.bad || r.pos != len(r.data) {return false}
		image := cast(^EditableImage)object
		EditableImage_Resize(image, width, height)
		copy(image.pixels, pixels)
		Image_Set_Source(image, header.source)
		return true
	case EDITABLE_KIND_SOUND:
		rate, channels := int(editable_take(&r, u32)), int(editable_take(&r, u32))
		samples := editable_take_slice(&r, f32, EDITABLE_SOUND_MAX_SAMPLES)
		defer delete(samples)
		if r.bad || r.pos != len(r.data) || channels < 1 || len(samples) % channels != 0 {
			return false
		}
		frames := len(samples) / channels
		if !EditableSound_Valid_Format(f64(rate), f64(channels), f64(frames)) {return false}
		for sample in samples {
			if math.is_nan(sample) || math.is_inf(sample) {return false}
		}
		sound := cast(^EditableSound)object
		EditableSound_Resize(sound, rate, channels, frames)
		copy(sound.samples, samples[:])
		sound.revision += 1
		return true
	case EDITABLE_KIND_MESH:
		return editable_mesh_decode(&r, cast(^EditableMesh)object)
	}
	return false
}

editable_mesh_decode :: proc(r: ^editable_data_reader, mesh: ^EditableMesh) -> bool {
	loaded: EditableMesh
	defer EditableMesh_Free(&loaded)

	loaded.fixed_size = editable_take(r, u8) != 0
	loaded.vertices = editable_take_slice(r, datatypes.Vector3, EDITABLE_MESH_MAX_VERTICES)
	attribute_limit := EDITABLE_MESH_MAX_FACES * 3
	loaded.normals = editable_take_slice(r, datatypes.Vector3, attribute_limit)
	loaded.colors = editable_take_slice(r, EditableMesh_Color, attribute_limit)
	loaded.uvs = editable_take_slice(r, datatypes.Vector2, attribute_limit)

	bone_count := int(editable_take(r, u32))
	if bone_count > EDITABLE_MESH_MAX_BONES {r.bad = true}
	for _ in 0 ..< bone_count {
		if r.bad {return false}
		bone := EditableMesh_Bone {
			name         = strings.clone(editable_take_string(r)),
			parent       = editable_take(r, i32),
			is_virtual   = editable_take(r, u8) != 0,
			cframe       = editable_take(r, datatypes.CFrame),
			bind         = editable_take(r, datatypes.CFrame),
			inverse_bind = editable_take(r, datatypes.CFrame),
		}
		if bone.parent < EDITABLE_MESH_NONE || int(bone.parent) >= bone_count {r.bad = true}
		append(&loaded.bones, bone)
	}
	if r.bad {return false}
	for bone in loaded.bones {
		current := bone.parent
		for steps := 0; current != EDITABLE_MESH_NONE; steps += 1 {
			if steps > bone_count {return false}
			current = loaded.bones[current].parent
		}
	}

	face_count := int(editable_take(r, u32))
	if face_count > EDITABLE_MESH_MAX_FACES || face_count > (len(r.data) - r.pos) / 4 {
		return false
	}
	reserve(&loaded.faces, face_count)
	corners := EDITABLE_MESH_MAX_FACE_VERTICES
	for _ in 0 ..< face_count {
		append(
			&loaded.faces,
			EditableMesh_Face {
				vertices = editable_take_ids(r, corners, len(loaded.vertices)),
				normals = editable_take_ids(r, corners, len(loaded.normals)),
				colors = editable_take_ids(r, corners, len(loaded.colors)),
				uvs = editable_take_ids(r, corners, len(loaded.uvs)),
			},
		)
		if r.bad {return false}
	}

	loaded.vertex_bones = make([dynamic][dynamic]i32, len(loaded.vertices))
	loaded.vertex_weights = make([dynamic][dynamic]f32, len(loaded.vertices))
	skinned := int(editable_take(r, u32))
	if skinned > len(loaded.vertices) {return false}
	for _ in 0 ..< skinned {
		vertex := int(editable_take(r, u32))
		if r.bad ||
		   vertex >= len(loaded.vertices) ||
		   len(loaded.vertex_bones[vertex]) > 0 {return false}
		influence := EDITABLE_MESH_MAX_BONE_INFLUENCE
		loaded.vertex_bones[vertex] = editable_take_ids(r, influence, bone_count)
		loaded.vertex_weights[vertex] = editable_take_values(
			r,
			f32,
			int(editable_take(r, u8)),
			influence,
		)
		if r.bad {return false}
	}

	pose_count := int(editable_take(r, u32))
	if pose_count > (len(r.data) - r.pos) / 17 {return false}
	for _ in 0 ..< pose_count {
		pose := EditableMesh_Facs_Pose {
			action     = type_of(EditableMesh_Facs_Pose{}.action)(editable_take(r, i64)),
			corrective = editable_take(r, u8) != 0,
			bone_ids   = editable_take_slice(r, i32, EDITABLE_MESH_MAX_BONES),
			cframes    = editable_take_slice(r, datatypes.CFrame, EDITABLE_MESH_MAX_BONES),
		}
		append(&loaded.facs_poses, pose)
		if r.bad {return false}
		for id in pose.bone_ids {if id < 0 || int(id) >= bone_count {return false}}
	}
	if r.bad || r.pos != len(r.data) {return false}

	EditableMesh_Clear(mesh)
	mesh.fixed_size = loaded.fixed_size
	mesh.vertices, loaded.vertices = loaded.vertices, nil
	mesh.normals, loaded.normals = loaded.normals, nil
	mesh.colors, loaded.colors = loaded.colors, nil
	mesh.uvs, loaded.uvs = loaded.uvs, nil
	mesh.bones, loaded.bones = loaded.bones, nil
	mesh.faces, loaded.faces = loaded.faces, nil
	mesh.facs_poses, loaded.facs_poses = loaded.facs_poses, nil
	mesh.vertex_bones, loaded.vertex_bones = loaded.vertex_bones, nil
	mesh.vertex_weights, loaded.vertex_weights = loaded.vertex_weights, nil
	EditableMesh_Touch_Topology(mesh)
	EditableMesh_Ensure_Vertex_Index(mesh)
	return true
}
