package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

ProjectedDecal_Class := Class_Info {
	name   = "ProjectedDecal",
	parent = &Instance_Class,
}

PROJECTED_DECAL_RESCAN_FRAMES :: 15
PROJECTED_DECAL_MAX_TRIANGLES :: 65536
PROJECTED_DECAL_MAX_TARGETS :: 256

Projected_Decal_Target :: struct {
	part:  ^Part,
	cframe: datatypes.CFrame,
	size:  datatypes.Vector3,
	shape: enums.PartType,
	mesh:  u64,
}

ProjectedDecal :: struct {
	using object:      Object,
	cframe:            datatypes.CFrame,
	size:              datatypes.Vector3,
	texture:           string,
	color:             datatypes.Color3,
	transparency:      f32,
	max_angle:         f32,
	z_offset:          f32,
	enabled:           bool,
	cast_shadows:      bool,
	native_texture:    ^kineffi.KineFilamentTex,
	native_decal:      i32,
	texture_dirty:     bool,
	color_dirty:       bool,
	geometry_dirty:    bool,
	frames_since_scan: int,
	targets:           [dynamic]Projected_Decal_Target,
	triangle_count:    int,
}

ProjectedDecal_Init :: proc() -> ProjectedDecal {
	return ProjectedDecal {
		object = Object_Init(&ProjectedDecal_Class),
		cframe = datatypes.CFrame_Identity,
		size = {4, 4, 2},
		texture = strings.clone(""),
		color = {1, 1, 1},
		max_angle = 80,
		z_offset = 0.01,
		enabled = true,
		native_decal = -1,
		texture_dirty = true,
		color_dirty = true,
		geometry_dirty = true,
	}
}

ProjectedDecal_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	decal := new(ProjectedDecal)
	decal^ = ProjectedDecal_Init()
	decal.name = "ProjectedDecal"
	return &decal.object
}

projected_decal_remove_renderable :: proc(decal: ^ProjectedDecal, renderer: ^Renderer_Object) {
	if decal.native_decal >= 0 && renderer != nil && renderer.Filament != nil {
		kineffi.Kine_Filament_RemoveDecal(renderer.Filament, decal.native_decal)
	}
	decal.native_decal = -1
	decal.triangle_count = 0
}

projected_decal_release_texture :: proc(decal: ^ProjectedDecal, renderer: ^Renderer_Object) {
	projected_decal_remove_renderable(decal, renderer)
	if decal.native_texture != nil && renderer != nil && renderer.Filament != nil {
		kineffi.Kine_Filament_DestroyTex(renderer.Filament, decal.native_texture)
	}
	decal.native_texture = nil
}

ProjectedDecal_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	decal := cast(^ProjectedDecal)object
	projected_decal_release_texture(decal, renderer)
	delete(decal.texture)
	delete(decal.targets)
	Object_Destroy(object)
	free(decal)
}

ProjectedDecal_Forget_Part :: proc(registry: ^Registry, part: ^Part) {
	if registry == nil || part == nil {return}
	descriptor := Find_Class(registry, "ProjectedDecal")
	if descriptor == nil {return}
	for instance in descriptor.instances {
		if instance == nil {continue}
		decal := cast(^ProjectedDecal)instance
		for i := len(decal.targets) - 1; i >= 0; i -= 1 {
			if decal.targets[i].part == part {
				ordered_remove(&decal.targets, i)
				decal.geometry_dirty = true
			}
		}
	}
}

Projected_Mesh_Triangles :: struct {
	vertices: []datatypes.Vector3,
	indices:  []u32,
}

projected_mesh_cache: map[string]Projected_Mesh_Triangles

projected_mesh_triangles :: proc(
	registry: ^Registry,
	mesh_part: ^MeshPart,
) -> (
	Projected_Mesh_Triangles,
	bool,
) {
	if registry == nil || registry.mesh_triangles == nil {return {}, false}
	if mesh_part.editable_mesh_id != 0 {
		vertices, indices, ok := registry.mesh_triangles(registry.mesh_triangles_ctx, mesh_part)
		return {vertices, indices}, ok
	}
	source := MeshPart_Source_Path(mesh_part)
	key := fmt.aprintf("%s#%d#%d", source, mesh_part.mesh_index, Mesh_Watch_Revision(source))
	if cached, found := projected_mesh_cache[key]; found {
		delete(key)
		return cached, len(cached.indices) > 0
	}
	vertices, indices, ok := registry.mesh_triangles(registry.mesh_triangles_ctx, mesh_part)
	entry := Projected_Mesh_Triangles{vertices, indices}
	if !ok {entry = {}}
	projected_mesh_cache[key] = entry
	return entry, ok
}

projected_mesh_signature :: proc(part: ^Part) -> u64 {
	if !Is_A_Class(&part.object, &MeshPart_Class) {return 0}
	mesh_part := cast(^MeshPart)part
	h: u64 = 1469598103934665603
	for b in transmute([]u8)MeshPart_Source_Path(mesh_part) {
		h = (h ~ u64(b)) * 1099511628211
	}
	h = (h ~ u64(mesh_part.mesh_index)) * 1099511628211
	h = (h ~ u64(mesh_part.editable_mesh_id)) * 1099511628211
	h = (h ~ Mesh_Watch_Revision(MeshPart_Source_Path(mesh_part))) * 1099511628211
	return h
}

Projected_Builder :: struct {
	decal:     ^ProjectedDecal,
	inverse:   datatypes.CFrame,
	half:      [3]f64,
	min_cos:   f64,
	vertices:  [dynamic][8]f32,
	indices:   [dynamic]u32,
	triangles: int,
}

pv_sub :: proc(a, b: datatypes.Vector3) -> datatypes.Vector3 {return {a.x - b.x, a.y - b.y, a.z - b.z}}
pv_add :: proc(a, b: datatypes.Vector3) -> datatypes.Vector3 {return {a.x + b.x, a.y + b.y, a.z + b.z}}
pv_scale :: proc(a: datatypes.Vector3, s: f64) -> datatypes.Vector3 {return {a.x * s, a.y * s, a.z * s}}
pv_dot :: proc(a, b: datatypes.Vector3) -> f64 {return a.x * b.x + a.y * b.y + a.z * b.z}
pv_cross :: proc(a, b: datatypes.Vector3) -> datatypes.Vector3 {
	return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}
pv_axis :: proc(a: datatypes.Vector3, axis: int) -> f64 {
	switch axis {
	case 0:
		return a.x
	case 1:
		return a.y
	}
	return a.z
}

PROJECTED_CLIP_CAPACITY :: 16

Projected_Polygon :: struct {
	points: [PROJECTED_CLIP_CAPACITY]datatypes.Vector3,
	count:  int,
}

projected_clip_plane :: proc(input: ^Projected_Polygon, output: ^Projected_Polygon, axis: int, sign: f64, limit: f64) {
	output.count = 0
	if input.count == 0 {return}
	previous := input.points[input.count - 1]
	previous_inside := sign * pv_axis(previous, axis) <= limit
	for i in 0 ..< input.count {
		current := input.points[i]
		inside := sign * pv_axis(current, axis) <= limit
		if inside != previous_inside && output.count < PROJECTED_CLIP_CAPACITY {
			a := sign * pv_axis(previous, axis) - limit
			b := sign * pv_axis(current, axis) - limit
			t := a / (a - b)
			output.points[output.count] = pv_add(previous, pv_scale(pv_sub(current, previous), t))
			output.count += 1
		}
		if inside && output.count < PROJECTED_CLIP_CAPACITY {
			output.points[output.count] = current
			output.count += 1
		}
		previous = current
		previous_inside = inside
	}
}

projected_add_triangle :: proc(builder: ^Projected_Builder, a, b, c: datatypes.Vector3) {
	if builder.triangles >= PROJECTED_DECAL_MAX_TRIANGLES {return}
	la := datatypes.CFrame_PointToWorldSpace(builder.inverse, a)
	lb := datatypes.CFrame_PointToWorldSpace(builder.inverse, b)
	lc := datatypes.CFrame_PointToWorldSpace(builder.inverse, c)
	normal := pv_cross(pv_sub(lb, la), pv_sub(lc, la))
	length := math.sqrt(pv_dot(normal, normal))
	if length < 1e-12 {return}
	normal = pv_scale(normal, 1 / length)
	if normal.z < builder.min_cos {return}

	buffers: [2]Projected_Polygon
	buffers[0].points[0], buffers[0].points[1], buffers[0].points[2] = la, lb, lc
	buffers[0].count = 3
	current := 0
	for axis in 0 ..< 3 {
		for sign in ([2]f64{1, -1}) {
			projected_clip_plane(&buffers[current], &buffers[1 - current], axis, sign, builder.half[axis])
			current = 1 - current
			if buffers[current].count < 3 {return}
		}
	}
	polygon := buffers[current].points[:buffers[current].count]

	offset := pv_scale(normal, f64(builder.decal.z_offset))
	base := u32(len(builder.vertices))
	for point in polygon {
		lifted := pv_add(point, offset)
		append(
			&builder.vertices,
			[8]f32 {
				f32(lifted.x),
				f32(lifted.y),
				f32(lifted.z),
				f32(normal.x),
				f32(normal.y),
				f32(normal.z),
				f32(point.x / (builder.half[0] * 2) + 0.5),
				f32(0.5 + point.y / (builder.half[1] * 2)),
			},
		)
	}
	for i in 1 ..< len(polygon) - 1 {
		append(&builder.indices, base, base + u32(i), base + u32(i + 1))
	}
	builder.triangles += 1
}

projected_add_face :: proc(
	builder: ^Projected_Builder,
	part: ^Part,
	corners: []datatypes.Vector3,
	scale: datatypes.Vector3,
) {
	world: [8]datatypes.Vector3
	count := min(len(corners), len(world))
	if count < 3 {return}
	centroid: datatypes.Vector3
	for i in 0 ..< count {
		corner := corners[i]
		local := datatypes.Vector3{corner.x * scale.x, corner.y * scale.y, corner.z * scale.z}
		world[i] = datatypes.CFrame_PointToWorldSpace(part.cframe, local)
		centroid = pv_add(centroid, world[i])
	}
	centroid = pv_scale(centroid, 1 / f64(count))
	center := datatypes.CFrame_Position(part.cframe)
	for i in 1 ..< count - 1 {
		a, b, c := world[0], world[i], world[i + 1]
		normal := pv_cross(pv_sub(b, a), pv_sub(c, a))
		if pv_dot(normal, pv_sub(centroid, center)) < 0 {b, c = c, b}
		projected_add_triangle(builder, a, b, c)
	}
}

projected_add_hull :: proc(
	builder: ^Projected_Builder,
	part: ^Part,
	points: []datatypes.Vector3,
	faces: [][]int,
	scale: datatypes.Vector3,
) {
	for face in faces {
		corners: [8]datatypes.Vector3
		count := min(len(face), len(corners))
		for i in 0 ..< count {corners[i] = points[face[i]]}
		projected_add_face(builder, part, corners[:count], scale)
	}
}

projected_box_points := [8]datatypes.Vector3 {
	{-1, -1, -1},
	{1, -1, -1},
	{1, 1, -1},
	{-1, 1, -1},
	{-1, -1, 1},
	{1, -1, 1},
	{1, 1, 1},
	{-1, 1, 1},
}
projected_box_faces := [][]int {
	{0, 1, 2, 3},
	{4, 5, 6, 7},
	{0, 1, 5, 4},
	{3, 2, 6, 7},
	{0, 3, 7, 4},
	{1, 2, 6, 5},
}
projected_wedge_points := [6]datatypes.Vector3 {
	{1, -1, -1},
	{1, -1, 1},
	{-1, 1, -1},
	{-1, -1, -1},
	{-1, 1, 1},
	{-1, -1, 1},
}
projected_wedge_faces := [][]int{{0, 1, 5, 3}, {3, 5, 4, 2}, {0, 3, 2}, {1, 5, 4}, {0, 2, 4, 1}}
projected_corner_wedge_points := [7]datatypes.Vector3 {
	{-1, -1, 1},
	{-1, -1, -1},
	{1, -1, 1},
	{1, -1, -1},
	{-1, 1, 1},
	{-1, 1, -1},
	{1, 1, 1},
}
projected_corner_wedge_faces := [][]int {
	{0, 1, 3, 2},
	{0, 1, 5, 4},
	{0, 2, 6, 4},
	{4, 5, 6},
	{2, 3, 6},
	{1, 3, 5},
	{3, 5, 6},
}
projected_pyramid_points := [5]datatypes.Vector3{{-1, -1, 1}, {-1, -1, -1}, {1, -1, 1}, {1, -1, -1}, {0, 1, 0}}
projected_pyramid_faces := [][]int{{0, 1, 3, 2}, {0, 1, 4}, {1, 3, 4}, {3, 2, 4}, {2, 0, 4}}
projected_triangle_wedge_points := [5]datatypes.Vector3 {
	{-1, -1, 1},
	{-1, -1, -1},
	{1, -1, 1},
	{1, -1, -1},
	{-1, 1, 1},
}
projected_triangle_wedge_faces := [][]int{{0, 1, 3, 2}, {0, 1, 4}, {0, 2, 4}, {1, 3, 4}, {2, 3, 4}}

PROJECTED_ROUND_SEGMENTS :: 24
PROJECTED_SPHERE_RINGS :: 12

projected_add_lathe :: proc(
	builder: ^Projected_Builder,
	part: ^Part,
	profile: [][2]f64,
	axis: int,
	radius_scale: [2]f64,
) {
	center := datatypes.CFrame_Position(part.cframe)
	point_at :: proc(height, radius, angle: f64, axis: int, radius_scale: [2]f64) -> datatypes.Vector3 {
		c := math.cos(angle) * radius * radius_scale[0]
		s := math.sin(angle) * radius * radius_scale[1]
		switch axis {
		case 0:
			return {height, c, s}
		case 1:
			return {c, height, s}
		}
		return {c, s, height}
	}
	for ring in 0 ..< len(profile) - 1 {
		for segment in 0 ..< PROJECTED_ROUND_SEGMENTS {
			a0 := f64(segment) * math.TAU / PROJECTED_ROUND_SEGMENTS
			a1 := f64(segment + 1) * math.TAU / PROJECTED_ROUND_SEGMENTS
			quad := [4]datatypes.Vector3 {
				point_at(profile[ring][0], profile[ring][1], a0, axis, radius_scale),
				point_at(profile[ring][0], profile[ring][1], a1, axis, radius_scale),
				point_at(profile[ring + 1][0], profile[ring + 1][1], a1, axis, radius_scale),
				point_at(profile[ring + 1][0], profile[ring + 1][1], a0, axis, radius_scale),
			}
			world: [4]datatypes.Vector3
			for corner, i in quad {world[i] = datatypes.CFrame_PointToWorldSpace(part.cframe, corner)}
			centroid := pv_scale(pv_add(pv_add(world[0], world[1]), pv_add(world[2], world[3])), 0.25)
			outward := pv_sub(centroid, center)
			for tri in ([2][3]int{{0, 1, 2}, {0, 2, 3}}) {
				a, b, c := world[tri[0]], world[tri[1]], world[tri[2]]
				normal := pv_cross(pv_sub(b, a), pv_sub(c, a))
				if pv_dot(normal, normal) < 1e-18 {continue}
				if pv_dot(normal, outward) < 0 {b, c = c, b}
				projected_add_triangle(builder, a, b, c)
			}
		}
	}
}

projected_add_part :: proc(builder: ^Projected_Builder, part: ^Part, registry: ^Registry) {
	half := datatypes.Vector3{part.size.x * 0.5, part.size.y * 0.5, part.size.z * 0.5}
	if Is_A_Class(&part.object, &MeshPart_Class) {
		mesh, ok := projected_mesh_triangles(registry, cast(^MeshPart)part)
		if ok {
			defer if (cast(^MeshPart)part).editable_mesh_id != 0 {
				delete(mesh.vertices)
				delete(mesh.indices)
			}
			for i := 0; i + 2 < len(mesh.indices); i += 3 {
				corners: [3]datatypes.Vector3
				valid := true
				for k in 0 ..< 3 {
					index := int(mesh.indices[i + k])
					if index >= len(mesh.vertices) {valid = false; break}
					v := mesh.vertices[index]
					corners[k] = datatypes.CFrame_PointToWorldSpace(
						part.cframe,
						{v.x * half.x, v.y * half.y, v.z * half.z},
					)
				}
				if valid {projected_add_triangle(builder, corners[0], corners[1], corners[2])}
			}
			return
		}
	}
	#partial switch part.shape {
	case .Wedge:
		projected_add_hull(builder, part, projected_wedge_points[:], projected_wedge_faces, half)
	case .CornerWedge:
		projected_add_hull(builder, part, projected_corner_wedge_points[:], projected_corner_wedge_faces, half)
	case .Pyramid:
		projected_add_hull(builder, part, projected_pyramid_points[:], projected_pyramid_faces, half)
	case .TriangleWedge:
		projected_add_hull(
			builder,
			part,
			projected_triangle_wedge_points[:],
			projected_triangle_wedge_faces,
			half,
		)
	case .Ball:
		radius := min(half.x, half.y, half.z)
		profile: [PROJECTED_SPHERE_RINGS + 1][2]f64
		for ring in 0 ..= PROJECTED_SPHERE_RINGS {
			angle := f64(ring) * math.PI / PROJECTED_SPHERE_RINGS
			profile[ring] = {-math.cos(angle) * radius, math.sin(angle) * radius}
		}
		projected_add_lathe(builder, part, profile[:], 1, {1, 1})
	case .Cylinder:
		radius := min(half.y, half.z)
		profile := [][2]f64{{-half.x, 0}, {-half.x, radius}, {half.x, radius}, {half.x, 0}}
		projected_add_lathe(builder, part, profile, 0, {1, 1})
	case .Cone:
		profile := [][2]f64{{-half.y, 0}, {-half.y, 1}, {half.y, 0}}
		projected_add_lathe(builder, part, profile, 1, {half.x, half.z})
	case .Capsule:
		radius := min(half.x, half.y, half.z)
		body := max(half.y - radius, 0)
		profile := make([dynamic][2]f64, 0, PROJECTED_SPHERE_RINGS + 2)
		defer delete(profile)
		for ring in 0 ..= PROJECTED_SPHERE_RINGS / 2 {
			angle := f64(ring) * math.PI / PROJECTED_SPHERE_RINGS
			append(&profile, [2]f64{-body - math.cos(angle) * radius, math.sin(angle) * radius})
		}
		for ring in PROJECTED_SPHERE_RINGS / 2 ..= PROJECTED_SPHERE_RINGS {
			angle := f64(ring) * math.PI / PROJECTED_SPHERE_RINGS
			append(&profile, [2]f64{body - math.cos(angle) * radius, math.sin(angle) * radius})
		}
		projected_add_lathe(builder, part, profile[:], 1, {1, 1})
	case:
		projected_add_hull(builder, part, projected_box_points[:], projected_box_faces, half)
	}
}

projected_part_may_touch :: proc(decal: ^ProjectedDecal, part: ^Part) -> bool {
	if part.destroyed || part.transparency >= 1 {return false}
	local := datatypes.CFrame_PointToObjectSpace(decal.cframe, datatypes.CFrame_Position(part.cframe))
	radius := 0.5 * math.sqrt(part.size.x * part.size.x + part.size.y * part.size.y + part.size.z * part.size.z)
	return(
		math.abs(local.x) <= decal.size.x * 0.5 + radius &&
		math.abs(local.y) <= decal.size.y * 0.5 + radius &&
		math.abs(local.z) <= decal.size.z * 0.5 + radius \
	)
}

projected_collect_targets :: proc(
	decal: ^ProjectedDecal,
	root: ^Object,
	out: ^[dynamic]Projected_Decal_Target,
) {
	for child in root.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &ViewportFrame_Class) {continue}
		if len(out) >= PROJECTED_DECAL_MAX_TARGETS {return}
		if Is_A_Class(child, &Part_Class) {
			part := cast(^Part)child
			if projected_part_may_touch(decal, part) {
				append(out, Projected_Decal_Target{part, part.cframe, part.size, part.shape, projected_mesh_signature(part)})
			}
		}
		if len(child.children) > 0 {projected_collect_targets(decal, child, out)}
	}
}

projected_targets_equal :: proc(a, b: []Projected_Decal_Target) -> bool {
	if len(a) != len(b) {return false}
	for target, i in a {
		if target != b[i] {return false}
	}
	return true
}

projected_targets_moved :: proc(decal: ^ProjectedDecal) -> bool {
	for target in decal.targets {
		part := target.part
		if part.cframe != target.cframe ||
		   part.size != target.size ||
		   part.shape != target.shape ||
		   projected_mesh_signature(part) != target.mesh {return true}
	}
	return false
}

projected_workspace :: proc(object: ^Object) -> ^Object {
	for current := object.parent; current != nil; current = current.parent {
		if Is_A_Class(current, &ViewportFrame_Class) {return nil}
		if Is_A(current, "Workspace") {return current}
	}
	return nil
}

projected_rebuild :: proc(decal: ^ProjectedDecal, renderer: ^Renderer_Object, registry: ^Registry) {
	projected_decal_remove_renderable(decal, renderer)
	if len(decal.targets) == 0 || decal.native_texture == nil {return}
	builder := Projected_Builder {
		decal   = decal,
		inverse = datatypes.CFrame_Inverse(decal.cframe),
		half    = {decal.size.x * 0.5, decal.size.y * 0.5, decal.size.z * 0.5},
		min_cos = math.cos(f64(clamp(decal.max_angle, 0, 180)) * math.PI / 180),
	}
	defer delete(builder.vertices)
	defer delete(builder.indices)
	for target in decal.targets {projected_add_part(&builder, target.part, registry)}
	if len(builder.indices) == 0 {return}
	mesh := kineffi.Kine_Filament_CreateCustomMesh32(
		renderer.Filament,
		&builder.vertices[0][0],
		i32(len(builder.vertices)),
		&builder.indices[0],
		i32(len(builder.indices)),
	)
	if mesh == nil {return}
	decal.native_decal = kineffi.Kine_Filament_CreateMeshDecal(renderer.Filament, mesh, decal.native_texture)
	if decal.native_decal < 0 {
		kineffi.Kine_Filament_DestroyMesh(renderer.Filament, mesh)
		return
	}
	decal.triangle_count = len(builder.indices) / 3
	cf := decal.cframe
	transform := [16]f64 {
		cf.r00, cf.r01, cf.r02, cf.x,
		cf.r10, cf.r11, cf.r12, cf.y,
		cf.r20, cf.r21, cf.r22, cf.z,
		0, 0, 0, 1,
	}
	_ = kineffi.Kine_Filament_SetDecalTransform(renderer.Filament, decal.native_decal, &transform[0])
	_ = kineffi.Kine_Filament_SetDecalTiling(renderer.Filament, decal.native_decal, 1, 1, 0, 0, 1, 1)
	_ = kineffi.Kine_Filament_EditMeshDecal(
		renderer.Filament,
		decal.native_decal,
		mesh,
		false,
		decal.cast_shadows,
		true,
	)
	decal.color_dirty = true
}

ProjectedDecal_Step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	decal := cast(^ProjectedDecal)object
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	renderer := ctx.renderer
	if decal.texture_dirty {
		projected_decal_release_texture(decal, renderer)
		decal.native_texture = Decal_Load_Native_Texture(decal.texture, renderer, "ProjectedDecal texture")
		decal.texture_dirty = false
		decal.geometry_dirty = true
	}
	workspace := projected_workspace(object)
	if !decal.enabled || decal.native_texture == nil || workspace == nil || decal.transparency >= 1 {
		projected_decal_remove_renderable(decal, renderer)
		clear(&decal.targets)
		decal.geometry_dirty = true
		return
	}

	decal.frames_since_scan += 1
	rebuild := decal.geometry_dirty || projected_targets_moved(decal)
	if rebuild || decal.frames_since_scan >= PROJECTED_DECAL_RESCAN_FRAMES {
		decal.frames_since_scan = 0
		found: [dynamic]Projected_Decal_Target
		projected_collect_targets(decal, workspace, &found)
		if !projected_targets_equal(found[:], decal.targets[:]) {rebuild = true}
		delete(decal.targets)
		decal.targets = found
	}
	if rebuild {
		decal.geometry_dirty = false
		projected_rebuild(decal, renderer, object.signal_registry)
	}
	if decal.native_decal >= 0 && decal.color_dirty {
		_ = kineffi.Kine_Filament_SetDecalColor(
			renderer.Filament,
			decal.native_decal,
			decal.color.R,
			decal.color.G,
			decal.color.B,
			1 - decal.transparency,
		)
		decal.color_dirty = false
	}
}

ProjectedDecal_Get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	decal := cast(^ProjectedDecal)object
	switch key {
	case "CFrame":
		if datatype_registry == nil {return false}
		datatypes.Push_CFrame(L, datatype_registry, decal.cframe)
	case "Position":
		datatypes.Push_Vector3(L, datatypes.CFrame_Position(decal.cframe))
	case "Size":
		datatypes.Push_Vector3(L, decal.size)
	case "Texture":
		vm.PushString(L, decal.texture)
	case "Color3":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, decal.color)
	case "Transparency":
		vm.PushNumber(L, f64(decal.transparency))
	case "MaxAngle":
		vm.PushNumber(L, f64(decal.max_angle))
	case "ZOffset":
		vm.PushNumber(L, f64(decal.z_offset))
	case "Enabled":
		vm.PushBoolean(L, decal.enabled)
	case "CastShadows":
		vm.PushBoolean(L, decal.cast_shadows)
	case "TriangleCount":
		vm.PushNumber(L, f64(decal.triangle_count))
	case:
		return false
	}
	return true
}

projected_finite :: proc(value: f64) -> bool {
	return !math.is_nan(value) && !math.is_inf(value)
}

ProjectedDecal_Set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	decal := cast(^ProjectedDecal)object
	switch key {
	case "CFrame":
		if datatype_registry == nil {return false}
		cf := datatypes.Arg_CFrame(L, value_index, datatype_registry)
		if !projected_finite(cf.x) || !projected_finite(cf.y) || !projected_finite(cf.z) {
			_ = vm.RaiseError(L, "ProjectedDecal.CFrame must be finite")
			return true
		}
		decal.cframe = cf
		decal.geometry_dirty = true
	case "Position":
		position := datatypes.Arg_Vector3(L, value_index)
		if !projected_finite(position.x) || !projected_finite(position.y) || !projected_finite(position.z) {
			_ = vm.RaiseError(L, "ProjectedDecal.Position must be finite")
			return true
		}
		decal.cframe.x, decal.cframe.y, decal.cframe.z = position.x, position.y, position.z
		decal.geometry_dirty = true
	case "Size":
		size := datatypes.Arg_Vector3(L, value_index)
		if !projected_finite(size.x) || !projected_finite(size.y) || !projected_finite(size.z) ||
		   size.x <= 0 || size.y <= 0 || size.z <= 0 {
			_ = vm.RaiseError(L, "ProjectedDecal.Size must be positive and finite")
			return true
		}
		decal.size = size
		decal.geometry_dirty = true
	case "Texture":
		incoming := vm.ArgString(L, value_index)
		if incoming == decal.texture {return true}
		delete(decal.texture)
		decal.texture = strings.clone(incoming)
		decal.texture_dirty = true
	case "Color3":
		if datatype_registry == nil {return false}
		decal.color = datatypes.Arg_Color3(L, value_index, datatype_registry)
		decal.color_dirty = true
	case "Transparency":
		decal.transparency = f32(clamp(vm.ArgNumber(L, value_index), 0, 1))
		decal.color_dirty = true
	case "MaxAngle":
		angle := vm.ArgNumber(L, value_index)
		if !projected_finite(angle) {
			_ = vm.RaiseError(L, "ProjectedDecal.MaxAngle must be finite")
			return true
		}
		decal.max_angle = f32(clamp(angle, 0, 180))
		decal.geometry_dirty = true
	case "ZOffset":
		offset := vm.ArgNumber(L, value_index)
		if !projected_finite(offset) {
			_ = vm.RaiseError(L, "ProjectedDecal.ZOffset must be finite")
			return true
		}
		decal.z_offset = f32(offset)
		decal.geometry_dirty = true
	case "Enabled":
		decal.enabled = vm.ArgBoolean(L, value_index)
	case "CastShadows":
		decal.cast_shadows = vm.ArgBoolean(L, value_index)
		decal.geometry_dirty = true
	case "TriangleCount":
		_ = vm.RaiseError(L, "ProjectedDecal.TriangleCount is read-only")
	case:
		return false
	}
	return true
}

ProjectedDecal_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ProjectedDecal)source
	dst := cast(^ProjectedDecal)destination
	dst.cframe = src.cframe
	dst.size = src.size
	delete(dst.texture)
	dst.texture = strings.clone(src.texture)
	dst.color = src.color
	dst.transparency = src.transparency
	dst.max_angle = src.max_angle
	dst.z_offset = src.z_offset
	dst.enabled = src.enabled
	dst.cast_shadows = src.cast_shadows
	dst.texture_dirty = true
	dst.geometry_dirty = true
}

Register_ProjectedDecal :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ProjectedDecal_Class,
		ProjectedDecal_construct,
		ProjectedDecal_destroy,
		get = ProjectedDecal_Get,
		set = ProjectedDecal_Set,
		clone = ProjectedDecal_clone,
		properties = []string {
			"CFrame",
			"Size",
			"Texture",
			"Color3",
			"Transparency",
			"MaxAngle",
			"ZOffset",
			"Enabled",
			"CastShadows",
		},
		_step = ProjectedDecal_Step,
		_step_phase = .Render_3D,
	)
}
