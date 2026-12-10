package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import "core:c"
import "core:math"
import image "vendor:stb/image"

BEAM_MAX_SEGMENTS :: 100

Beam_Release_Mesh :: proc(beam: ^Beam) {
	if beam == nil {return}
	if beam.mesh != nil && beam.mesh_context != nil {
		kineffi.Kine_Filament_DestroyMesh(beam.mesh_context, beam.mesh)
	}
	beam.mesh = nil
	beam.mesh_context = nil
	beam.mesh_segments = 0
}

Beam_Release_Texture :: proc(beam: ^Beam) {
	if beam == nil {return}
	if beam.native_texture != nil && beam.texture_context != nil {
		kineffi.Kine_Filament_DestroyTex(beam.texture_context, beam.native_texture)
	}
	beam.native_texture = nil
	beam.texture_context = nil
}

beam_load_texture :: proc(beam: ^Beam, ctx: ^kineffi.KineFilamentContext) {
	if beam == nil || ctx == nil || beam.texture == "" {return}
	if beam.texture_context != ctx {
		Beam_Release_Texture(beam)
		beam.texture_context = ctx
	}
	if beam.native_texture != nil {return}
	when ODIN_OS != .JS {
		width, height, channels: c.int
		pixels: [^]u8
		if data, found := Texture_Resolve_Bytes(beam.texture); found && len(data) > 0 {
			if len(data) <= 2147483647 {
				pixels = image.load_from_memory(
					raw_data(data),
					c.int(len(data)),
					&width,
					&height,
					&channels,
					4,
				)
			}
		} else {
			path := assetstore.Resolve_C_Path(beam.texture)
			defer delete(path)
			if path != nil {pixels = image.load(path, &width, &height, &channels, 4)}
		}
		if pixels == nil {
			assetstore.Report_Missing_Asset(beam.texture, "Beam texture")
			return
		}
		defer image.image_free(pixels)
		beam.native_texture = kineffi.Kine_Filament_CreateTexFromPixels(
			ctx,
			i32(width),
			i32(height),
			i32(width) * 4,
			pixels,
		)
	}
}

beam_finite_vector :: proc(value: datatypes.Vector3) -> bool {
	return(
		!math.is_nan(value.x) &&
		!math.is_nan(value.y) &&
		!math.is_nan(value.z) &&
		!math.is_inf(value.x) &&
		!math.is_inf(value.y) &&
		!math.is_inf(value.z) \
	)
}

beam_unit :: proc(value, fallback: datatypes.Vector3) -> datatypes.Vector3 {
	length := datatypes.Vec3_Magnitude(value)
	if !(length > 0.000001) || math.is_inf(length) {return fallback}
	return datatypes.Vec3_Multiply(value, 1 / length)
}

beam_curve_position :: proc(p0, p1, p2, p3: datatypes.Vector3, t: f64) -> datatypes.Vector3 {
	u := 1 - t
	return datatypes.Vector3 {
		u * u * u * p0.x + 3 * u * u * t * p1.x + 3 * u * t * t * p2.x + t * t * t * p3.x,
		u * u * u * p0.y + 3 * u * u * t * p1.y + 3 * u * t * t * p2.y + t * t * t * p3.y,
		u * u * u * p0.z + 3 * u * u * t * p1.z + 3 * u * t * t * p2.z + t * t * t * p3.z,
	}
}

beam_curve_tangent :: proc(p0, p1, p2, p3: datatypes.Vector3, t: f64) -> datatypes.Vector3 {
	u := 1 - t
	return datatypes.Vector3 {
		3 * u * u * (p1.x - p0.x) + 6 * u * t * (p2.x - p1.x) + 3 * t * t * (p3.x - p2.x),
		3 * u * u * (p1.y - p0.y) + 6 * u * t * (p2.y - p1.y) + 3 * t * t * (p3.y - p2.y),
		3 * u * u * (p1.z - p0.z) + 6 * u * t * (p2.z - p1.z) + 3 * t * t * (p3.z - p2.z),
	}
}

Beam_Draw_Item :: proc(
	beam: ^Beam,
	root: ^Object,
	ctx: ^kineffi.KineFilamentContext,
	camera_frame: datatypes.CFrame,
	time: f64,
) -> (
	kineffi.KineFilamentDrawItem,
	bool,
) {
	if beam == nil ||
	   root == nil ||
	   ctx == nil ||
	   !beam.enabled ||
	   beam.width0 <= 0 && beam.width1 <= 0 ||
	   beam.attachment0 == nil ||
	   beam.attachment1 == nil ||
	   beam.attachment0.destroyed ||
	   beam.attachment1.destroyed ||
	   !Is_A_Class(beam.attachment0, &Attachment_Class) ||
	   !Is_A_Class(beam.attachment1, &Attachment_Class) ||
	   !Is_Descendant_Of(beam.attachment0, root) ||
	   !Is_Descendant_Of(beam.attachment1, root) {
		return {}, false
	}

	frame0 := Attachment_World_Frame(cast(^Attachment)beam.attachment0)
	frame1 := Attachment_World_Frame(cast(^Attachment)beam.attachment1)
	p0 := datatypes.CFrame_Position(frame0)
	p3 := datatypes.CFrame_Position(frame1)
	p1 := datatypes.Vec3_Add(
		p0,
		datatypes.Vec3_Multiply(datatypes.CFrame_RightVector(frame0), f64(beam.curve_size0)),
	)
	p2 := datatypes.Vec3_Subtract(
		p3,
		datatypes.Vec3_Multiply(datatypes.CFrame_RightVector(frame1), f64(beam.curve_size1)),
	)
	if !beam_finite_vector(p0) ||
	   !beam_finite_vector(p1) ||
	   !beam_finite_vector(p2) ||
	   !beam_finite_vector(p3) {
		return {}, false
	}

	segments := clamp(beam.segments, 1, BEAM_MAX_SEGMENTS)
	vertex_count := (segments + 1) * 2
	index_count := segments * 6
	vertices: [2 * (BEAM_MAX_SEGMENTS + 1)][8]f32
	colors: [2 * (BEAM_MAX_SEGMENTS + 1)][4]f32
	indices: [BEAM_MAX_SEGMENTS * 6]u32
	points: [BEAM_MAX_SEGMENTS + 1]datatypes.Vector3
	length: f64
	for i in 0 ..= segments {
		t := f64(i) / f64(segments)
		points[i] = beam_curve_position(p0, p1, p2, p3, t)
		if i >
		   0 {length += datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(points[i], points[i - 1]))}
	}
	if !(length > 0.000001) || math.is_nan(length) || math.is_inf(length) {return {}, false}

	camera_position := datatypes.CFrame_Position(camera_frame)
	camera_look := datatypes.CFrame_LookVector(camera_frame)
	camera_available :=
		beam_finite_vector(camera_position) && datatypes.Vec3_Magnitude(camera_look) > 0.000001
	offset := datatypes.Vec3_Multiply(camera_look, f64(beam.z_offset))
	origin := datatypes.Vec3_Add(p0, offset)
	reference := datatypes.Vec3_Add(
		datatypes.CFrame_UpVector(frame0),
		datatypes.CFrame_UpVector(frame1),
	)
	if datatypes.Vec3_Magnitude(reference) < 0.000001 {
		reference = datatypes.CFrame_RightVector(frame0)
	}
	previous_side := datatypes.Vector3{0, 1, 0}
	distance: f64
	for i in 0 ..= segments {
		t := f64(i) / f64(segments)
		center := datatypes.Vec3_Add(points[i], offset)
		tangent := beam_unit(
			beam_curve_tangent(p0, p1, p2, p3, t),
			datatypes.Vec3_Subtract(p3, p0),
		)
		side: datatypes.Vector3
		if beam.face_camera && camera_available {
			to_camera := datatypes.Vec3_Subtract(camera_position, center)
			side = datatypes.Vec3_Cross(to_camera, tangent)
		}
		if datatypes.Vec3_Magnitude(side) < 0.000001 {
			projected := datatypes.Vec3_Subtract(
				reference,
				datatypes.Vec3_Multiply(tangent, datatypes.Vec3_Dot(reference, tangent)),
			)
			side = projected
		}
		if datatypes.Vec3_Magnitude(side) < 0.000001 {
			fallback := datatypes.Vector3{1, 0, 0}
			if abs(tangent.x) > 0.8 {fallback = {0, 0, 1}}
			side = datatypes.Vec3_Cross(tangent, fallback)
		}
		side = beam_unit(side, previous_side)
		if i > 0 && datatypes.Vec3_Dot(side, previous_side) < 0 {
			side = datatypes.Vec3_Multiply(side, -1)
		}
		previous_side = side
		normal := beam_unit(datatypes.Vec3_Cross(tangent, side), {0, 0, 1})
		width := f64(beam.width0) + (f64(beam.width1) - f64(beam.width0)) * t
		half_width := width * 0.5
		left := datatypes.Vec3_Subtract(center, datatypes.Vec3_Multiply(side, half_width))
		right := datatypes.Vec3_Add(center, datatypes.Vec3_Multiply(side, half_width))
		if i >
		   0 {distance += datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(points[i], points[i - 1]))}

		repeat: f64 = 1
		if beam.texture_mode == .Wrap || beam.texture_mode == .Static {
			repeat = length / f64(max(beam.texture_length, 0.001))
		}
		texture_offset := f64(beam.texture_offset) - time * f64(beam.texture_speed)
		along := -f32((distance / length) * repeat + texture_offset)
		transparency, _ := datatypes.NumberSequence_At(beam.transparency, f32(t))
		alpha := f32(clamp((1 - transparency) * (1 - beam.local_transparency_modifier), 0, 1))
		tint := datatypes.ColorSequence_At(beam.color, f32(t))
		base := i * 2
		for side_index in 0 ..< 2 {
			position := left if side_index == 0 else right
			across := f32(side_index)
			vertex_index := base + i32(side_index)
			vertices[vertex_index] = {
				f32(position.x - origin.x),
				f32(position.y - origin.y),
				f32(position.z - origin.z),
				f32(normal.x),
				f32(normal.y),
				f32(normal.z),
				across,
				along,
			}
			colors[vertex_index] = {tint.R, tint.G, tint.B, alpha}
		}
	}
	for segment in 0 ..< segments {
		a := u32(segment * 2)
		b := a + 1
		c := a + 2
		d := a + 3
		base := segment * 6
		indices[base + 0] = a
		indices[base + 1] = c
		indices[base + 2] = b
		indices[base + 3] = b
		indices[base + 4] = c
		indices[base + 5] = d
	}

	if beam.mesh_context != ctx || beam.mesh_segments != segments {Beam_Release_Mesh(beam)}
	if beam.mesh == nil {
		beam.mesh = kineffi.Kine_Filament_CreateCustomMeshEx32(
			ctx,
			&vertices[0][0],
			&colors[0][0],
			i32(vertex_count),
			&indices[0],
			i32(index_count),
		)
		if beam.mesh == nil {return {}, false}
		kineffi.Kine_Filament_SetMeshDoubleSided(beam.mesh)
		beam.mesh_context = ctx
		beam.mesh_segments = segments
	} else if !kineffi.Kine_Filament_UpdateCustomMesh(
		ctx,
		beam.mesh,
		&vertices[0][0],
		i32(vertex_count),
	) {
		Beam_Release_Mesh(beam)
		return {}, false
	}
	beam.mesh_revision += 1
	beam_load_texture(beam, ctx)

	return kineffi.KineFilamentDrawItem {
			mesh = beam.mesh,
			tex = beam.native_texture,
			transform = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1},
			r = beam.brightness,
			g = beam.brightness,
			b = beam.brightness,
			param1 = 0.0,
			param2 = 0.0,
			param3 = 0.0,
			transmission = 1.0,
			materialKind = kineffi.KINE_MAT_FADE,
			flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
			worldPosition = {origin.x, origin.y, origin.z},
		},
		true
}
