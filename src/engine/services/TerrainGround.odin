package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import tracy "../util/odin-tracy"
import enums "../enum"
import "core:math"
import "core:slice"
import "core:sync"

TERRAIN_PATCH_DIM :: TERRAIN_CHUNK_SIZE + 1
TERRAIN_PATCH_LAYER :: min(int)
TERRAIN_PATCHES_PER_STEP :: 2

Terrain_Ground_Patch :: struct {
	heights: [TERRAIN_PATCH_DIM * TERRAIN_PATCH_DIM]f32,
	dirty:   bool,
}

Terrain_Ground_Edit :: struct {
	height:   f32,
	material: enums.Material,
}

Terrain_Ground_Record :: struct {
	x, z: int,
	edit: Terrain_Ground_Edit,
}

TERRAIN_GROUND_SAMPLES :: 32768

terrain_ground_find_edit :: proc(stream: ^Terrain_Stream, x, z: int) -> (Terrain_Ground_Edit, bool) {
	if len(stream.edits) == 0 {return {}, false}
	cells, found := stream.edits[{terrain_floor_div(x, TERRAIN_CHUNK_SIZE), terrain_floor_div(z, TERRAIN_CHUNK_SIZE)}]
	if !found {return {}, false}
	return cells[{x, z}]
}

terrain_ground_sample :: proc(stream: ^Terrain_Stream, x, z: int) -> Terrain_Gen_Column {
	sync.mutex_guard(&stream.samples_mutex)
	if column, found := stream.samples[{x, z}]; found {return column}
	if len(stream.samples) >= TERRAIN_GROUND_SAMPLES {clear(&stream.samples)}
	o := &stream.config.gen
	column := terrain_gen_sample_column(o, f32(x) * o.voxel_size, f32(z) * o.voxel_size)
	stream.samples[{x, z}] = column
	return column
}

terrain_ground_height_at :: proc(stream: ^Terrain_Stream, x, z: int) -> f32 {
	if edit, edited := terrain_ground_find_edit(stream, x, z); edited {return edit.height}
	return terrain_ground_sample(stream, x, z).height * TERRAIN_GEN_REF
}

terrain_ground_height :: proc(service: ^Terrain, world_x, world_z: f32) -> f32 {
	stream := service.stream
	vs := stream.config.gen.voxel_size
	u, v := world_x / vs, world_z / vs
	x, z := int(math.floor(u)), int(math.floor(v))
	edited := false
	for corner in 0 ..< 4 {
		_, found := terrain_ground_find_edit(stream, x + corner % 2, z + corner / 2)
		edited = edited || found
	}
	if !edited {return terrain_gen_sample_column(&stream.config.gen, world_x, world_z).height * TERRAIN_GEN_REF}
	u, v = u - f32(x), v - f32(z)
	b, c := terrain_ground_height_at(stream, x + 1, z), terrain_ground_height_at(stream, x, z + 1)
	if u + v <= 1 {
		a := terrain_ground_height_at(stream, x, z)
		return a + (b - a) * u + (c - a) * v
	}
	d := terrain_ground_height_at(stream, x + 1, z + 1)
	return d + (c - d) * (1 - u) + (b - d) * (1 - v)
}

terrain_ground_material :: proc(stream: ^Terrain_Stream, x, z: int, depth: f32) -> enums.Material {
	o := &stream.config.gen
	column := terrain_ground_sample(stream, x, z)
	inverse := TERRAIN_GEN_REF / (2 * o.voxel_size)
	column.gx = (terrain_ground_sample(stream, x + 1, z).height - terrain_ground_sample(stream, x - 1, z).height) * inverse
	column.gz = (terrain_ground_sample(stream, x, z + 1).height - terrain_ground_sample(stream, x, z - 1).height) * inverse
	if o.sdf_style {return o.sdf_material}
	column.biome = terrain_gen_pick_biome(o, &column)
	steep := math.sqrt(column.gx * column.gx + column.gz * column.gz) > 1.1
	return terrain_surface_material(
		o,
		&column,
		f32(x) * o.voxel_size,
		f32(z) * o.voxel_size,
		max(depth, 0) / TERRAIN_GEN_REF,
		steep,
	)
}

terrain_ground_cell :: proc(service: ^Terrain, x, y, z: int) -> (cell: Terrain_Cell, found: bool) {
	stream := service.stream
	vs := stream.config.gen.voxel_size
	edit, edited := terrain_ground_find_edit(stream, x, z)
	surface := (edit.height if edited else terrain_ground_sample(stream, x, z).height * TERRAIN_GEN_REF) / vs
	sea := stream.config.gen.sea_level / vs
	cell.occupancy = clamp(0.5 + surface - f32(y), 0, 1)
	if surface < sea && f32(y) > surface - 1 {cell.water = clamp(sea - f32(y), 0, 1)}
	if cell.occupancy <= 0 && cell.water <= 0 {return {}, false}
	cell.material = .Water
	if cell.occupancy > 0 {
		depth := (surface - f32(y)) * vs
		cell.material = edit.material if edited && depth < vs * 1.5 else terrain_ground_material(stream, x, z, depth)
	}
	return cell, true
}

terrain_ground_store :: proc(service: ^Terrain, x, y, z: int, filled: f32, material: enums.Material) {
	occupancy := filled if material != .Air else 0
	current, _ := terrain_ground_cell(service, x, y, z)
	stream := service.stream
	vs := stream.config.gen.voxel_size
	height := terrain_ground_height_at(stream, x, z)
	level := (f32(y) + occupancy - 0.5) * vs
	edit, edited := terrain_ground_find_edit(stream, x, z)
	if occupancy < current.occupancy - 1e-4 {
		if level >= height {return}
		natural := terrain_ground_sample(stream, x, z).height * TERRAIN_GEN_REF
		edit = {level, terrain_ground_material(stream, x, z, natural - level)}
	} else if occupancy > current.occupancy + 1e-4 {
		if level <= height {return}
		edit = {level, material}
	} else {
		if occupancy <= 0 || material == current.material || abs(f32(y) * vs - height) > vs {return}
		edit = {height, material}
	}
	terrain_ground_set(service, x, z, edit)
}

terrain_ground_restore :: proc(service: ^Terrain, x, y, z: int, occupancy: f32, material: enums.Material) {
	if !physics_finite_f32(occupancy) || material == .Air || terrain_material_is_liquid(material) {return}
	level := (f32(y) + clamp(occupancy, 0, 1) - 0.5) * service.stream.config.gen.voxel_size
	terrain_ground_set(service, x, z, {level, material})
}

terrain_ground_cell_record :: proc(vs: f32, x, z: int, edit: Terrain_Ground_Edit) -> Terrain_Cell_Entry {
	level := edit.height / vs + 0.5
	y := math.ceil(level) - 1
	return {x, int(y), z, {occupancy = level - y, material = edit.material}}
}

terrain_ground_collect_edits :: proc(service: ^Terrain) -> [dynamic]Terrain_Cell_Entry {
	entries := make([dynamic]Terrain_Cell_Entry)
	vs := service.stream.config.gen.voxel_size
	for _, cells in service.stream.edits {
		for key, edit in cells {append(&entries, terrain_ground_cell_record(vs, key.x, key.y, edit))}
	}
	return entries
}

terrain_ground_set :: proc(service: ^Terrain, x, z: int, wanted: Terrain_Ground_Edit) {
	stream := service.stream
	edit := wanted
	if edit.material == .Air || terrain_material_is_liquid(edit.material) {return}
	edit.height = clamp(edit.height, -TERRAIN_STREAM_HEIGHT_LIMIT, TERRAIN_STREAM_HEIGHT_LIMIT)
	column := Terrain_Column_Key{terrain_floor_div(x, TERRAIN_CHUNK_SIZE), terrain_floor_div(z, TERRAIN_CHUNK_SIZE)}
	cells, found := &stream.edits[column]
	if !found {
		stream.edits[column] = make(map[[2]int]Terrain_Ground_Edit)
		cells = &stream.edits[column]
	}
	if previous, exists := cells[{x, z}]; exists && previous == edit {return}
	cells[{x, z}] = edit
	stream.edit_serial = classes.scatter_next_serial()
	service.geometry_version += 1

	for dx in 0 ..= 1 {
		for dz in 0 ..= 1 {
			cx, cz := terrain_floor_div(x - dx, TERRAIN_CHUNK_SIZE), terrain_floor_div(z - dz, TERRAIN_CHUNK_SIZE)
			patch := stream.patches[{cx, cz}]
			if patch == nil {continue}
			patch.heights[(x - cx * TERRAIN_CHUNK_SIZE) * TERRAIN_PATCH_DIM + z - cz * TERRAIN_CHUNK_SIZE] = edit.height
			patch.dirty = true
		}
	}
	vs := f64(stream.config.gen.voxel_size)
	for level in 0 ..= stream.far.top {
		size := terrain_far_size(&stream.far, level)
		spacing := size / TERRAIN_FAR_SEGMENTS
		if math.mod(f64(x) * vs, spacing) != 0 || math.mod(f64(z) * vs, spacing) != 0 {break}
		low := [2]int{int(math.floor((f64(x) * vs - spacing) / size)), int(math.floor((f64(z) * vs - spacing) / size))}
		high := [2]int{int(math.floor((f64(x) * vs + spacing) / size)), int(math.floor((f64(z) * vs + spacing) / size))}
		for tx in low.x ..= high.x {
			for tz in low.y ..= high.y {
				if tile := stream.far.tiles[{level, tx, tz}]; tile != nil {tile.wanted += 1}
			}
		}
	}
	entry := terrain_ground_cell_record(stream.config.gen.voxel_size, x, z, edit)
	if !service.dirty_tracking {return}
	service.change_serial += 1
	service.replication_dirty[{x, TERRAIN_PATCH_LAYER, z}] = {
		record = {
			x = i32(x),
			y = i32(entry.y),
			z = i32(z),
			occupancy = entry.cell.occupancy,
			material = edit.material,
		},
		serial = service.change_serial,
	}
	if len(service.replication_dirty) > TERRAIN_DIRTY_LIMIT {
		service.dirty_epoch += 1
		clear(&service.replication_dirty)
	}
}

terrain_ground_edits_within :: proc(stream: ^Terrain_Stream, key: Terrain_Far_Key, size: f64) -> []Terrain_Ground_Record {
	if len(stream.edits) == 0 {return nil}
	records: [dynamic]Terrain_Ground_Record
	vs := f64(stream.config.gen.voxel_size)
	margin := size / TERRAIN_FAR_SEGMENTS
	low := [2]f64{f64(key.x) * size - margin, f64(key.z) * size - margin} / vs
	high := [2]f64{f64(key.x + 1) * size + margin, f64(key.z + 1) * size + margin} / vs
	for column, cells in stream.edits {
		x, z := f64(column.x * TERRAIN_CHUNK_SIZE), f64(column.y * TERRAIN_CHUNK_SIZE)
		if x > high.x || z > high.y || x + TERRAIN_CHUNK_SIZE < low.x || z + TERRAIN_CHUNK_SIZE < low.y {continue}
		for at, edit in cells {
			if f64(at.x) < low.x || f64(at.x) > high.x || f64(at.y) < low.y || f64(at.y) > high.y {continue}
			append(&records, Terrain_Ground_Record{at.x, at.y, edit})
		}
	}
	return records[:]
}

terrain_ground_apply_records :: proc(
	records: []Terrain_Ground_Record,
	columns: []Terrain_Gen_Column,
	painted: []enums.Material,
	dim: int,
	x0, z0, spacing, vs: f64,
) {
	for record in records {
		i, j := (f64(record.x) * vs - x0) / spacing + 1, (f64(record.z) * vs - z0) / spacing + 1
		if i != math.floor(i) || j != math.floor(j) || i < 0 || j < 0 || int(i) >= dim || int(j) >= dim {continue}
		index := int(i) * dim + int(j)
		columns[index].height = record.edit.height / TERRAIN_GEN_REF
		painted[index] = record.edit.material
	}
}

terrain_build_patch :: proc(stream: ^Terrain_Stream, key: Terrain_Column_Key) {
	tracy.ZoneNC("Terrain Ground Patch", 0xC678DD)
	patch := new(Terrain_Ground_Patch)
	for x in 0 ..< TERRAIN_PATCH_DIM {
		for z in 0 ..< TERRAIN_PATCH_DIM {
			patch.heights[x * TERRAIN_PATCH_DIM + z] = terrain_ground_height_at(
				stream,
				key.x * TERRAIN_CHUNK_SIZE + x,
				key.y * TERRAIN_CHUNK_SIZE + z,
			)
		}
	}
	stream.patches[key] = patch
}

physics_sync_ground :: proc(service: ^Physics, terrain: ^Terrain) {
	stream := terrain.stream
	stale: [dynamic]Terrain_Chunk_Key
	defer delete(stale)
	for key in service.terrain_bodies {
		if key.y != TERRAIN_PATCH_LAYER || stream.patches[{key.x, key.z}] == nil {append(&stale, key)}
	}
	for key in stale {physics_destroy_terrain_chunk_body(service, key)}
	for column, patch in stream.patches {
		key := Terrain_Chunk_Key{column.x, TERRAIN_PATCH_LAYER, column.y}
		if key in service.terrain_bodies && !patch.dirty {continue}
		patch.dirty = false
		shape, count := physics_build_patch_shape(patch, terrain.voxel_size)
		physics_replace_chunk_body(service, terrain, key, shape, count)
	}
	service.terrain_valid = len(service.terrain_bodies) > 0
	service.terrain_version = terrain.geometry_version
}

terrain_ground_sanitize :: proc(config: ^Terrain_Stream_Config) {
	o := &config.gen
	o.caves, o.overhangs = false, false
	if o.height_map.source != nil {return}
	o.natural = !o.sdf_style
	LIMIT :: TERRAIN_STREAM_HEIGHT_LIMIT
	o.max_y = min(max(o.max_y, f32(terrain_stream_height_ceiling(o)) + 64), LIMIT)
	o.min_y = max(min(o.min_y, o.sea_level - o.base_height - o.hill_height - 32), -LIMIT)
}

terrain_patch_distance :: proc(stream: ^Terrain_Stream, key: Terrain_Column_Key) -> f64 {
	span := f64(stream.config.gen.voxel_size) * TERRAIN_CHUNK_SIZE
	ceiling := terrain_stream_height_ceiling(&stream.config.gen)
	nearest := math.INF_F64
	for focus in stream.focuses {
		nearest = min(
			nearest,
			terrain_stream_square_distance(focus, f64(key.x) * span, f64(key.y) * span, span, ceiling),
		)
	}
	return nearest
}

terrain_update_patches :: proc(stream: ^Terrain_Stream) {
	span := f64(stream.config.gen.voxel_size) * TERRAIN_CHUNK_SIZE
	radius := stream.config.collision_radius
	expired: [dynamic]Terrain_Column_Key
	defer delete(expired)
	for key in stream.patches {
		if terrain_patch_distance(stream, key) > radius + span {append(&expired, key)}
	}
	for key in expired {
		free(stream.patches[key])
		delete_key(&stream.patches, key)
	}
	clear(&stream.patch_queue)
	stream.patch_cursor = 0
	for focus in stream.focuses {
		for x in int(math.floor((focus.x - radius) / span)) ..= int(math.floor((focus.x + radius) / span)) {
			for z in int(math.floor((focus.z - radius) / span)) ..= int(math.floor((focus.z + radius) / span)) {
				key := Terrain_Column_Key{x, z}
				if key in stream.patches {continue}
				distance := terrain_patch_distance(stream, key)
				if distance <= 0 {
					terrain_build_patch(stream, key)
				} else if distance <= radius {
					append(&stream.patch_queue, Terrain_Stream_Wanted{key, distance})
				}
			}
		}
	}
	slice.sort_by(stream.patch_queue[:], proc(a, b: Terrain_Stream_Wanted) -> bool {
		return a.distance < b.distance
	})
}

terrain_step_patches :: proc(stream: ^Terrain_Stream) {
	for built := 0; built < TERRAIN_PATCHES_PER_STEP && stream.patch_cursor < len(stream.patch_queue); {
		key := stream.patch_queue[stream.patch_cursor].key
		stream.patch_cursor += 1
		if key in stream.patches {continue}
		terrain_build_patch(stream, key)
		built += 1
	}
}

terrain_patch_origin :: proc(voxel_size: f32, key: Terrain_Column_Key) -> datatypes.Vector3 {
	span := f64(voxel_size) * TERRAIN_CHUNK_SIZE
	return {f64(key.x) * span, 0, f64(key.y) * span}
}

terrain_patch_indices :: proc(x, z: int) -> [6]int {
	a := x * TERRAIN_PATCH_DIM + z
	b, c := a + TERRAIN_PATCH_DIM, a + 1
	return {a, c, b, b, c, b + 1}
}

physics_build_patch_shape :: proc(patch: ^Terrain_Ground_Patch, voxel_size: f32) -> (kineffi.JPH_ShapeRef, int) {
	S :: TERRAIN_CHUNK_SIZE
	triangles: [S * S * 2]kineffi.JPH_Triangle
	count := 0
	for x in 0 ..< S {
		for z in 0 ..< S {
			points: [6][3]f32
			for index, corner in terrain_patch_indices(x, z) {
				points[corner] = {
					f32(index / TERRAIN_PATCH_DIM) * voxel_size,
					patch.heights[index],
					f32(index % TERRAIN_PATCH_DIM) * voxel_size,
				}
			}
			for half in 0 ..< 2 {
				p := points[half * 3:]
				triangles[count] = {
					v1 = {p[0].x, p[0].y, p[0].z},
					v2 = {p[1].x, p[1].y, p[1].z},
					v3 = {p[2].x, p[2].y, p[2].z},
				}
				count += 1
			}
		}
	}
	return kineffi.JPH_MeshShape_Create(&triangles[0], u32(count)), count
}

pathfinding_append_ground :: proc(terrain: ^Terrain, input: ^Pathfinding_Mesh_Input) {
	if terrain.stream == nil {return}
	for column, patch in terrain.stream.patches {
		base := i32(len(input.verts) / 3)
		origin := terrain_patch_origin(terrain.voxel_size, column)
		for height, index in patch.heights {
			append(
				&input.verts,
				f32(origin.x) + f32(index / TERRAIN_PATCH_DIM) * terrain.voxel_size,
				height,
				f32(origin.z) + f32(index % TERRAIN_PATCH_DIM) * terrain.voxel_size,
			)
		}
		for x in 0 ..< TERRAIN_CHUNK_SIZE {
			for z in 0 ..< TERRAIN_CHUNK_SIZE {
				for index in terrain_patch_indices(x, z) {append(&input.tris, base + i32(index))}
			}
		}
	}
}
