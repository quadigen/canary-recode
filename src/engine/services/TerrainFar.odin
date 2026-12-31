package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import "core:math"
import "core:slice"

TERRAIN_FAR_SEGMENTS :: 64
TERRAIN_FAR_WATER_SEGMENTS :: 8
TERRAIN_FAR_MAX_LEVELS :: 12
TERRAIN_FAR_SPLIT :: 2.5
TERRAIN_FAR_EVICT_TICKS :: 240
TERRAIN_FAR_RING_SEGMENTS :: 96
TERRAIN_FAR_RING_REACH :: 30
TERRAIN_FAR_DETAIL_VOXEL :: f32(16)

Terrain_Far_Key :: struct {
	level, x, z: int,
}

Terrain_Far_Tile :: struct {
	mesh:   ^kineffi.KineFilamentMesh,
	queued: bool,
	ready:  bool,
	low:    f32,
	used:   u64,
	wanted: u64,
	built:  u64,
}

Terrain_Far_Request :: struct {
	key:   Terrain_Far_Key,
	score: f64,
}

Terrain_Far_Job :: struct {
	key:              Terrain_Far_Key,
	size:             f64,
	revision:         u64,
	flat:             bool,
	detailed:         bool,
	low:              f32,
	vertex_data:      [dynamic]f32,
	material_weights: [dynamic]f32,
	indices:          [dynamic]u16,
	edits:            []Terrain_Ground_Record,
	serial:           u64,
}

Terrain_Far_Field :: struct {
	tiles:     map[Terrain_Far_Key]^Terrain_Far_Tile,
	water:     [TERRAIN_FAR_MAX_LEVELS]^kineffi.KineFilamentMesh,
	selected:  [dynamic]Terrain_Far_Key,
	next:      [dynamic]Terrain_Far_Key,
	requests:  [dynamic]Terrain_Far_Request,
	cursor:    int,
	top:       int,
	leaf_size: f64,
	revision:  u64,
	flat:      bool,
	eye:       datatypes.Vector3,
	ring:      ^kineffi.KineFilamentMesh,
	ring_view: f64,
	ring_at:   [2]f64,
}

terrain_far_configure :: proc(stream: ^Terrain_Stream) {
	far := &stream.far
	far.leaf_size =
		f64(stream.config.gen.voxel_size) * TERRAIN_CHUNK_SIZE * TERRAIN_STREAM_REGION
	far.top = 0
	for far.top < TERRAIN_FAR_MAX_LEVELS - 1 &&
	    terrain_far_size(far, far.top) * 4 < stream.config.view_distance {far.top += 1}
}

terrain_far_size :: proc(far: ^Terrain_Far_Field, level: int) -> f64 {
	return far.leaf_size * f64(int(1) << uint(max(level, 0)))
}

terrain_far_plane :: proc(stream: ^Terrain_Stream) -> f64 {
	if stream.config.view_distance <= 0 {return stream.config.radius * 2}
	return stream.config.view_distance * (TERRAIN_FAR_RING_REACH + 1)
}

terrain_far_touch :: proc(stream: ^Terrain_Stream, key: Terrain_Far_Key) -> ^Terrain_Far_Tile {
	tile := stream.far.tiles[key]
	if tile == nil {
		tile = new(Terrain_Far_Tile)
		stream.far.tiles[key] = tile
	}
	tile.used = stream.tick
	return tile
}

terrain_far_distance :: proc(stream: ^Terrain_Stream, key: Terrain_Far_Key) -> f64 {
	size := terrain_far_size(&stream.far, key.level)
	return terrain_stream_square_distance(
		stream.far.eye,
		f64(key.x) * size,
		f64(key.z) * size,
		size,
		terrain_stream_height_ceiling(&stream.config.gen),
	)
}

terrain_far_request :: proc(
	stream: ^Terrain_Stream,
	key: Terrain_Far_Key,
	tile: ^Terrain_Far_Tile,
) {
	stale := tile.ready && tile.wanted != tile.built
	if (tile.ready && !stale) || tile.queued {return}
	score :=
		terrain_far_distance(stream, key) / terrain_far_size(&stream.far, key.level) -
		f64(key.level) * 0.5 -
		(1000 if stale else 0)
	append(&stream.far.requests, Terrain_Far_Request{key, score})
}

terrain_far_visit :: proc(stream: ^Terrain_Stream, key: Terrain_Far_Key) {
	far := &stream.far
	tile := terrain_far_touch(stream, key)
	if key.level > 0 {
		size := terrain_far_size(far, key.level)
		distance := terrain_far_distance(stream, key)
		if distance < max(size * TERRAIN_FAR_SPLIT, stream.config.radius + far.leaf_size * 2) {
			children: [4]Terrain_Far_Key
			available := true
			for &child, index in children {
				child = {key.level - 1, key.x * 2 + index % 2, key.z * 2 + index / 2}
				child_tile := terrain_far_touch(stream, child)
				if !child_tile.ready {
					available = false
					terrain_far_request(stream, child, child_tile)
				}
			}
			if available || !tile.ready {
				for child in children {terrain_far_visit(stream, child)}
				return
			}
		}
	}
	if tile.ready {append(&far.next, key)}
	terrain_far_request(stream, key, tile)
}

terrain_far_select :: proc(service: ^Terrain, eye: datatypes.Vector3) {
	tracy.ZoneNC("Terrain Horizon Select", 0xC678DD)
	stream := service.stream
	far := &stream.far
	far.eye = eye
	if far.flat != service.flat_shading {
		far.flat = service.flat_shading
		far.revision += 1
		for _, tile in far.tiles {
			terrain_far_destroy_mesh(service.renderer, tile.mesh)
			tile^ = {used = tile.used, wanted = tile.wanted}
		}
		service.draw_dirty = true
	}
	clear(&far.next)
	clear(&far.requests)
	far.cursor = 0
	view := stream.config.view_distance
	if view <= 0 {view = stream.config.radius}
	if view > 0 {
		size := terrain_far_size(far, far.top)
		for x in int(math.floor((eye.x - view) / size)) ..= int(math.floor((eye.x + view) / size)) {
			for z in int(math.floor((eye.z - view) / size)) ..= int(math.floor((eye.z + view) / size)) {
				key := Terrain_Far_Key{far.top, x, z}
				if terrain_far_distance(stream, key) <= view {terrain_far_visit(stream, key)}
			}
		}
	}
	slice.sort_by(far.requests[:], proc(a, b: Terrain_Far_Request) -> bool {
		return a.score < b.score
	})
	if !slice.equal(far.next[:], far.selected[:]) {
		far.next, far.selected = far.selected, far.next
		service.draw_dirty = true
	}
	terrain_far_update_ring(service, eye)
	if stream.tick % TERRAIN_FAR_EVICT_TICKS == 0 {
		expired: [dynamic]Terrain_Far_Key
		defer delete(expired)
		for key, tile in far.tiles {
			if tile.used + TERRAIN_FAR_EVICT_TICKS < stream.tick && !tile.queued {append(&expired, key)}
		}
		for key in expired {
			tile := far.tiles[key]
			terrain_far_destroy_mesh(service.renderer, tile.mesh)
			delete_key(&far.tiles, key)
			free(tile)
		}
	}
}

terrain_far_update_ring :: proc(service: ^Terrain, eye: datatypes.Vector3) {
	stream := service.stream
	far := &stream.far
	view := stream.config.view_distance
	if far.ring_view != view {
		terrain_far_destroy_mesh(service.renderer, far.ring)
		far.ring = nil
		far.ring_view = view
		service.draw_dirty = true
		if view > 0 {
			N :: TERRAIN_FAR_RING_SEGMENTS
			vertices: [(N + 1) * 3 * 8]f32
			indices: [N * 12]u32
			radii := [3]f64{view * 0.8, view * 3, view * TERRAIN_FAR_RING_REACH}
			for step in 0 ..= N {
				angle := f64(step) / N * math.TAU
				for radius, band in radii {
					vertex := vertices[(step * 3 + band) * 8:][:8]
					vertex[0] = f32(math.cos(angle) * radius)
					vertex[2] = f32(math.sin(angle) * radius)
					vertex[4] = 1
				}
			}
			for step in 0 ..< N {
				for band in 0 ..< 2 {
					a := u32(step * 3 + band)
					b, c := a + 1, a + 3
					quad := indices[(step * 2 + band) * 6:][:6]
					copy(quad, []u32{a, c, b, b, c, c + 1})
				}
			}
			far.ring = kineffi.Kine_Filament_CreateCustomMesh32(
				service.renderer.Filament,
				&vertices[0],
				(N + 1) * 3,
				&indices[0],
				N * 12,
			)
		}
	}
	grid := terrain_far_size(far, far.top) * 0.25
	at := [2]f64{math.round(eye.x / grid) * grid, math.round(eye.z / grid) * grid}
	if far.ring != nil && at != far.ring_at {service.draw_dirty = true}
	far.ring_at = at
}

terrain_far_submit :: proc(stream: ^Terrain_Stream, flat: bool, detailed := false) -> bool {
	far := &stream.far
	for far.cursor < len(far.requests) {
		request := far.requests[far.cursor]
		far.cursor += 1
		tile := far.tiles[request.key]
		if tile == nil || tile.queued || (tile.ready && tile.wanted == tile.built) {continue}
		tile.queued = true
		job := new(Terrain_Stream_Job)
		job.gen = stream.config.gen
		job.far.key = request.key
		job.far.size = terrain_far_size(far, request.key.level)
		job.far.revision = far.revision
		job.far.flat = flat
		job.far.detailed = detailed
		job.far.edits = terrain_ground_edits_within(stream, request.key, job.far.size)
		job.far.serial = tile.wanted
		terrain_stream_submit(stream, job)
		return true
	}
	return false
}

terrain_far_commit :: proc(
	service: ^Terrain,
	job: ^Terrain_Far_Job,
	renderer: ^classes.Renderer_Object,
) -> bool {
	far := &service.stream.far
	tile := far.tiles[job.key]
	if tile == nil || job.revision != far.revision {return false}
	tile.queued = false
	if (tile.ready && tile.built == job.serial && tile.wanted == job.serial) || renderer == nil || renderer.Filament == nil {return false}
	terrain_ensure_texture_set(service, renderer)
	previous := tile.mesh
	tile.mesh = kineffi.Kine_Filament_CreateTerrainMesh(
		renderer.Filament,
		raw_data(job.vertex_data),
		raw_data(job.material_weights),
		i32(len(job.vertex_data) / 8),
		raw_data(job.indices),
		i32(len(job.indices)),
		service.detailed,
	)
	terrain_far_destroy_mesh(renderer, previous)
	if previous != nil {service.draw_dirty = true}
	tile.built = job.serial
	tile.ready = tile.mesh != nil
	tile.low = job.low
	if tile.ready && tile.low < service.stream.config.gen.sea_level {
		terrain_far_ensure_water(far, job.key.level, renderer)
	}
	service.frame_work.upload_bytes += u64(
		(len(job.vertex_data) + len(job.material_weights)) * size_of(f32) +
		len(job.indices) * size_of(u16),
	)
	return true
}

terrain_far_ensure_water :: proc(
	far: ^Terrain_Far_Field,
	level: int,
	renderer: ^classes.Renderer_Object,
) {
	if far.water[level] != nil {return}
	surface: Terrain_Surface_Geometry
	defer {
		delete(surface.vertices)
		delete(surface.indices)
	}
	size := f32(terrain_far_size(far, level))
	terrain_append_surface_grid(&surface, 0, 0, 0, size, TERRAIN_FAR_WATER_SEGMENTS * (4 if level == 0 else 1))
	far.water[level] = kineffi.Kine_Filament_CreateCustomMesh32(
		renderer.Filament,
		raw_data(surface.vertices),
		i32(len(surface.vertices) / 8),
		raw_data(surface.indices),
		i32(len(surface.indices)),
	)
}

terrain_far_destroy_mesh :: proc(
	renderer: ^classes.Renderer_Object,
	mesh: ^kineffi.KineFilamentMesh,
) {
	if mesh != nil && renderer != nil && renderer.Filament != nil {
		kineffi.Kine_Filament_DestroyMesh(renderer.Filament, mesh)
	}
}

terrain_far_release :: proc(far: ^Terrain_Far_Field, renderer: ^classes.Renderer_Object) {
	for _, tile in far.tiles {
		terrain_far_destroy_mesh(renderer, tile.mesh)
		free(tile)
	}
	for mesh in far.water {terrain_far_destroy_mesh(renderer, mesh)}
	terrain_far_destroy_mesh(renderer, far.ring)
	delete(far.tiles)
	delete(far.selected)
	delete(far.next)
	delete(far.requests)
	far^ = {}
}

terrain_far_append_draw_items :: proc(service: ^Terrain) {
	stream := service.stream
	if stream == nil {return}
	far := &stream.far
	identity := [16]f32{1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1}
	if far.ring != nil && stream.config.gen.sea_level > stream.config.gen.min_y {
		ring: Terrain_Chunk
		ring.surface_meshes[.Water] = far.ring
		terrain_append_chunk_surfaces(
			service,
			&ring,
			identity,
			{far.ring_at.x, f64(stream.config.gen.sea_level) - 1, far.ring_at.y},
		)
	}
	if placement := &stream.config.gen.height_map; far.ring != nil && placement.source != nil {
		color := terrain_material_color(
			service,
			placement.rules[placement.rule_count - 1].material if placement.rule_count > 0 else .Ground,
		)
		append(
			&service.draw_items,
			kineffi.KineFilamentDrawItem {
				mesh = far.ring,
				transform = identity,
				r = color.R * 0.8,
				g = color.G * 0.8,
				b = color.B * 0.8,
				param1 = 0.95,
				materialKind = kineffi.KINE_MAT_DEFAULT,
				worldPosition = {
					far.ring_at.x,
					f64(placement.position.y + placement.source.border * placement.size.y * 0.8),
					far.ring_at.y,
				},
				flags = u32(kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION),
			},
		)
	}
	for key in far.selected {
		tile := far.tiles[key]
		if tile == nil || tile.mesh == nil {continue}
		size := terrain_far_size(far, key.level)
		origin := [3]f64{f64(key.x) * size, 0, f64(key.z) * size}
		append(
			&service.draw_items,
			kineffi.KineFilamentDrawItem {
				mesh = tile.mesh,
				tex = service.texture_set,
				transform = identity,
				r = 1,
				g = 1,
				b = 1,
				param1 = 0.9,
				param3 = 0.25,
				param2 = 1 if stream.config.gen.height_map.source != nil else 0,
				materialKind = kineffi.KINE_MAT_TERRAIN_DETAIL if service.detailed else kineffi.KINE_MAT_TERRAIN,
				worldPosition = origin,
				flags = u32(
					kineffi.KINE_FILAMENT_DRAW_RECEIVE_SHADOWS |
					kineffi.KINE_FILAMENT_DRAW_CULLING |
					kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION |
					(kineffi.KINE_FILAMENT_DRAW_CAST_SHADOWS if key.level == 0 else kineffi.KINE_FILAMENT_DRAW_NO_GRASS),
				),
			},
		)
		sea := stream.config.gen.sea_level
		if tile.low >= sea || far.water[key.level] == nil {continue}
		origin.y = f64(sea)
		water: Terrain_Chunk
		water.surface_meshes[.Water] = far.water[key.level]
		terrain_append_chunk_surfaces(
			service,
			&water,
			identity,
			{origin.x, origin.y, origin.z},
		)
	}
}

terrain_far_push_vertex :: proc(
	job: ^Terrain_Far_Job,
	position, normal: [3]f32,
	layer: int,
) -> u16 {
	index := u16(len(job.vertex_data) / 8)
	append(
		&job.vertex_data,
		position.x,
		position.y,
		position.z,
		normal.x,
		normal.y,
		normal.z,
		0,
		0,
	)
	weights: [16]f32
	weights[layer] = 1
	append(&job.material_weights, ..weights[:])
	return index
}

terrain_far_build :: proc(options: ^Terrain_Chunk_Gen_Options, job: ^Terrain_Far_Job) {
	N :: TERRAIN_FAR_SEGMENTS
	DIM := N + 3
	spacing := f32(job.size / f64(N))
	o := options^
	o.voxel_size = clamp(spacing, o.voxel_size, max(o.voxel_size, TERRAIN_FAR_DETAIL_VOXEL))
	if o.height_map.source != nil {o.voxel_size = spacing}
	x0, z0 := f64(job.key.x) * job.size, f64(job.key.z) * job.size

	columns := make([]Terrain_Gen_Column, DIM * DIM)
	defer delete(columns)
	for i in 0 ..< DIM {
		for j in 0 ..< DIM {
			columns[i * DIM + j] = terrain_gen_sample_column(
				&o,
				f32(x0 + f64(i - 1) * f64(spacing)),
				f32(z0 + f64(j - 1) * f64(spacing)),
			)
		}
	}

	painted := make([]enums.Material, DIM * DIM)
	defer delete(painted)
	for &material in painted {material = .Air}
	terrain_ground_apply_records(job.edits, columns, painted, DIM, x0, z0, f64(spacing), f64(options.voxel_size))

	reserve(&job.vertex_data, ((N + 1) * (N + 1) + 4 * (N + 1)) * 8)
	reserve(&job.material_weights, ((N + 1) * (N + 1) + 4 * (N + 1)) * 16)
	reserve(&job.indices, (N * N + 4 * N) * 6)
	job.low = max(f32)
	inverse := TERRAIN_GEN_REF / (2 * spacing)
	layers := make([]u8, DIM * DIM)
	defer delete(layers)
	for i in 0 ..< DIM {
		for j in 0 ..< DIM {
			column := &columns[i * DIM + j]
			west, east := max(i - 1, 0), min(i + 1, DIM - 1)
			north, south := max(j - 1, 0), min(j + 1, DIM - 1)
			column.gx = (columns[east * DIM + j].height - columns[west * DIM + j].height) * inverse * 2 / f32(east - west)
			column.gz = (columns[i * DIM + south].height - columns[i * DIM + north].height) * inverse * 2 / f32(south - north)
			material := o.sdf_material
			if !o.sdf_style {
				column.biome = terrain_gen_pick_biome(&o, column)
				slope := math.sqrt(column.gx * column.gx + column.gz * column.gz)
				material = terrain_surface_material(
					&o,
					column,
					f32(x0 + f64(i - 1) * f64(spacing)),
					f32(z0 + f64(j - 1) * f64(spacing)),
					0,
					slope > 1.1,
				)
			}
			if own := painted[i * DIM + j]; own != .Air {material = own}
			layers[i * DIM + j] = u8(terrain_detail_layer(material) if job.detailed else terrain_material_layer(material))
		}
	}
	for i in 0 ..= N {
		for j in 0 ..= N {
			column := &columns[(i + 1) * DIM + j + 1]
			height := column.height * TERRAIN_GEN_REF
			job.low = min(job.low, height)
			length := 1 / math.sqrt(column.gx * column.gx + 1 + column.gz * column.gz)
			vertex := terrain_far_push_vertex(
				job,
				{f32(i) * spacing, height, f32(j) * spacing},
				{-column.gx * length, length, -column.gz * length},
				int(layers[(i + 1) * DIM + j + 1]),
			)
			if !job.detailed {continue}
			weights := job.material_weights[int(vertex) * 16:][:16]
			for &weight in weights {weight = 0}
			for di in 0 ..= 2 {
				for dj in 0 ..= 2 {
					weights[layers[(i + di) * DIM + j + dj]] += f32((2 - abs(di - 1)) * (2 - abs(dj - 1))) / 16
				}
			}
		}
	}
	ROW := N + 1
	for i in 0 ..< N {
		for j in 0 ..< N {
			a := u16(i * ROW + j)
			b, c := a + u16(ROW), a + 1
			append(&job.indices, a, c, b, b, c, b + 1)
		}
	}

	drop := spacing * 3 + 8
	for side in 0 ..< 4 {
		previous_top, previous_bottom: u16
		for step in 0 ..= N {
			i, j := step, step
			switch side {
			case 0:
				j = 0
			case 1:
				j = N
			case 2:
				i = 0
			case 3:
				i = N
			}
			top := u16(i * ROW + j)
			position, normal: [3]f32
			copy(position[:], job.vertex_data[int(top) * 8:][:3])
			copy(normal[:], job.vertex_data[int(top) * 8 + 3:][:3])
			layer := int(layers[(i + 1) * DIM + j + 1])
			position.y -= drop
			bottom := terrain_far_push_vertex(job, position, normal, layer)
			if step > 0 {
				if side == 0 || side == 3 {
					append(&job.indices, previous_top, top, previous_bottom)
					append(&job.indices, top, bottom, previous_bottom)
				} else {
					append(&job.indices, previous_top, previous_bottom, top)
					append(&job.indices, top, previous_bottom, bottom)
				}
			}
			previous_top, previous_bottom = top, bottom
		}
	}
	if job.flat {terrain_far_flatten(job)}
}

terrain_far_flatten :: proc(job: ^Terrain_Far_Job) {
	vertices, weights, indices := job.vertex_data, job.material_weights, job.indices
	job.vertex_data, job.material_weights, job.indices = {}, {}, {}
	defer {
		delete(vertices)
		delete(weights)
		delete(indices)
	}
	reserve(&job.vertex_data, len(indices) * 8)
	reserve(&job.material_weights, len(indices) * 16)
	reserve(&job.indices, len(indices))
	for t := 0; t + 2 < len(indices); t += 3 {
		p: [3][3]f32
		for &point, corner in p {copy(point[:], vertices[int(indices[t + corner]) * 8:][:3])}
		u, v := p[1] - p[0], p[2] - p[0]
		face := [3]f32{u.y * v.z - u.z * v.y, u.z * v.x - u.x * v.z, u.x * v.y - u.y * v.x}
		length := math.sqrt(face.x * face.x + face.y * face.y + face.z * face.z)
		if length > 1e-9 {face /= length} else {face = {0, 1, 0}}
		for point, corner in p {
			append(&job.indices, u16(len(job.vertex_data) / 8))
			append(&job.vertex_data, point.x, point.y, point.z, face.x, face.y, face.z, 0, 0)
			append(&job.material_weights, ..weights[int(indices[t + corner]) * 16:][:16])
		}
	}
}
