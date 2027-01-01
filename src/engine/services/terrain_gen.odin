package services

import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:sync"
import "core:thread"

TERRAIN_GEN_COLUMN_DIM :: TERRAIN_CHUNK_SIZE + 2
TERRAIN_GEN_COMMIT_PER_FRAME :: 48

TERRAIN_GEN_REF :: f32(4)

TERRAIN_GEN_DEFAULT_WORKERS :: #config(KINE_TERRAIN_GEN_WORKERS, 4)

Terrain_Biome :: enum u8 {
	Ocean,
	Beach,
	Plains,
	Forest,
	Swamp,
	Desert,
	Tundra,
	Alpine,
	Snow,
}


Terrain_Chunk_Gen_Options :: struct {
	seed:             i64,
	voxel_size:       f32,
	flat_shading:     Maybe(bool),
	sea_level:        f32,
	base_height:      f32,
	mountain_height:  f32,
	hill_height:      f32,
	snow_line:        f32,
	min_y, max_y:     f32,
	feature_scale:    f32,
	cave_size:        f32,
	caves:            bool,
	overhangs:        bool,
	natural:          bool,
	biomes:           bool,
	workers:          int,
	sdf_style:        bool,
	sdf_scale:        f32,
	sdf_octaves:      int,
	sdf_gain:         f32,
	sdf_lacunarity:   f32,
	sdf_amplitude:    f32,
	sdf_blend:        f32,
	sdf_material:     enums.Material,
	sdf_rock_size:    f32,
	sdf_rock_density: f32,
	min_chunk_y:      int,
	max_chunk_y:      int,
	height_map:       Terrain_Heightmap_Placement,
}

Terrain_Gen_Column :: struct {
	height:    f32,
	mountain:  f32,
	temp:      f32,
	moist:     f32,
	gx, gz:    f32,
	biome:     Terrain_Biome,
	sdf_rocks: [9]Terrain_SDF_Rock,
}

Terrain_Gen_Columns :: [TERRAIN_GEN_COLUMN_DIM * TERRAIN_GEN_COLUMN_DIM]Terrain_Gen_Column

Terrain_Gen_Column_Job :: struct {
	cx, cz: int,
	dist2:  int,
	ready:  int,
	low:    f32,
	chunks: [dynamic]^Terrain_Chunk_Data,
}

Terrain_Chunk_Generation :: struct {
	options:      Terrain_Chunk_Gen_Options,
	jobs:         []Terrain_Gen_Column_Job,
	workers:      [dynamic]^thread.Thread,
	next_job:     int,
	cancel:       int,
	commit_job:   int,
	commit_chunk: int,
}

terrain_default_chunk_gen_options :: proc() -> Terrain_Chunk_Gen_Options {
	return Terrain_Chunk_Gen_Options {
		seed = 49297,
		sea_level = 48,
		base_height = 200,
		mountain_height = 360,
		hill_height = 56,
		snow_line = 220,
		min_y = -192,
		max_y = 704,
		feature_scale = 1,
		cave_size = 1,
		caves = true,
		overhangs = true,
		biomes = true,
		workers = TERRAIN_GEN_DEFAULT_WORKERS,
		sdf_scale = 120,
		sdf_octaves = 7,
		sdf_gain = 0.41,
		sdf_lacunarity = 2,
		sdf_amplitude = 18,
		sdf_blend = 5,
		sdf_material = .Rock,
		sdf_rock_size = 7,
		sdf_rock_density = 0.28,
	}
}


terrain_value_noise_2d :: proc(x, z: f32, seed: i64) -> f32 {
	ix, iz := int(math.floor(x)), int(math.floor(z))
	ux, uz := terrain_fade(x - f32(ix)), terrain_fade(z - f32(iz))
	a := terrain_lerp(terrain_hash(ix, 0, iz, seed), terrain_hash(ix + 1, 0, iz, seed), ux)
	b := terrain_lerp(terrain_hash(ix, 0, iz + 1, seed), terrain_hash(ix + 1, 0, iz + 1, seed), ux)
	return terrain_lerp(a, b, uz)
}


terrain_fbm2 :: proc(x, z: f32, octaves: int, frequency: f32, seed: i64) -> f32 {
	sum, total: f32
	freq, amp := frequency, f32(1)
	for octave in 0 ..< octaves {
		sum += terrain_value_noise_2d(x * freq, z * freq, seed + i64(octave) * 7919) * amp
		total += amp
		freq *= 2
		amp *= 0.5
	}
	return sum / total
}


terrain_ridged2 :: proc(x, z: f32, octaves: int, frequency: f32, seed: i64) -> f32 {
	sum, total: f32
	freq, amp := frequency, f32(1)
	for octave in 0 ..< octaves {
		n := terrain_value_noise_2d(x * freq, z * freq, seed + i64(octave) * 104729)
		t := 2 * n - 1
		r := clamp(1 - math.sqrt(t * t + 0.02) + 0.141, 0, 1)
		sum += r * r * amp
		total += amp
		freq *= 2.03
		amp *= 0.5
	}
	return sum / total
}

terrain_stretch :: proc(v, k: f32) -> f32 {
	return clamp((v - 0.5) * k + 0.5, 0, 1)
}

terrain_smoothstep :: proc(edge0, edge1, v: f32) -> f32 {
	t := clamp((v - edge0) / (edge1 - edge0), 0, 1)
	return t * t * (3 - 2 * t)
}


terrain_gen_sample_column :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	world_x, world_z: f32,
) -> Terrain_Gen_Column {
	k := 1 / TERRAIN_GEN_REF
	x, z := world_x * k, world_z * k
	s := o.feature_scale
	sea := o.sea_level * k
	vref := o.voxel_size * k
	if o.height_map.source != nil {
		height := terrain_heightmap_height(&o.height_map, world_x, world_z, o.voxel_size, o.seed)
		return Terrain_Gen_Column{height = height * k, temp = 0.5, moist = 0.5}
	}
	if o.natural {return terrain_landscape_column(o, world_x, world_z)}
	if o.sdf_style {
		h := Terrain_SDF_Height(o, world_x, world_z) * k
		return Terrain_Gen_Column{height = h, mountain = 0.5, temp = 0.5, moist = 0.5}
	}


	detail_fade := terrain_smoothstep(2.5, 6, (1 / (0.09 * s)) / vref)
	ridge_octaves := vref <= 2 ? 4 : (vref <= 4 ? 3 : 2)

	wx := x + (terrain_fbm2(x, z, 2, 0.007 * s, o.seed + 11) - 0.5) * 70
	wz := z + (terrain_fbm2(x, z, 2, 0.007 * s, o.seed + 12) - 0.5) * 70

	continent := terrain_stretch(terrain_fbm2(wx, wz, 4, 0.004 * s, o.seed + 1), 2.4)
	land := terrain_smoothstep(0.38, 0.5, continent)

	range_noise := terrain_stretch(terrain_fbm2(wx, wz, 3, 0.007 * s, o.seed + 2), 2.2)
	mountain :=
		terrain_smoothstep(0.55, 0.85, range_noise) * terrain_smoothstep(0.5, 0.65, continent)

	h := sea + (continent - 0.45) * o.base_height * k * 1.6
	hills :=
		(terrain_fbm2(wx, wz, 4, 0.018 * s, o.seed + 3) - 0.5) *
		2 *
		o.hill_height *
		k *
		(1 - 0.6 * mountain)
	crests := terrain_ridged2(wx, wz, ridge_octaves, 0.012 * s, o.seed + 4)
	peaks := mountain * (0.25 + 0.75 * crests) * o.mountain_height * k
	detail := (terrain_fbm2(x, z, 2, 0.09 * s, o.seed + 5) - 0.5) * 1.5 * detail_fade
	h += (hills + detail) * land + peaks

	river_noise := math.abs(terrain_fbm2(wx, wz, 3, 0.006 * s, o.seed + 6) - 0.5)
	river :=
		(1 - terrain_smoothstep(0.01, 0.035, river_noise)) *
		land *
		(1 - mountain) *
		(1 - terrain_smoothstep(sea + 6, sea + 18, h))
	h = terrain_lerp(h, min(h, sea - 2), river)

	temp := terrain_stretch(terrain_fbm2(wx, wz, 3, 0.005 * s, o.seed + 7), 2.0)
	temp = clamp(temp - max(h - sea, 0) * 0.006, 0, 1)
	moist := terrain_stretch(terrain_fbm2(wx, wz, 3, 0.006 * s, o.seed + 8), 2.0)

	return Terrain_Gen_Column{height = h, mountain = mountain, temp = temp, moist = moist}
}

terrain_gen_pick_biome :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	c: ^Terrain_Gen_Column,
) -> Terrain_Biome {
	k := 1 / TERRAIN_GEN_REF
	elev := c.height - o.sea_level * k
	slope := math.sqrt(c.gx * c.gx + c.gz * c.gz)
	if !o.biomes {
		return elev < -0.5 ? Terrain_Biome.Ocean : Terrain_Biome.Plains
	}
	snow_line := o.snow_line * k + (c.temp - 0.5) * 40
	switch {
	case elev < -0.5:
		return .Ocean
	case elev < 2.5 && c.mountain < 0.2:
		return .Beach
	case elev > snow_line:
		return .Snow
	case c.mountain > 0.45 || (slope > 1.0 && elev > 8):
		return .Alpine
	case c.temp < 0.3:
		return .Tundra
	case c.temp > 0.62 && c.moist < 0.45:
		return .Desert
	case c.moist > 0.6:
		if elev < 5 && c.moist > 0.72 {return .Swamp}
		return .Forest
	}
	return .Plains
}


terrain_gen_material :: proc(biome: Terrain_Biome, dist: f32, steep: bool) -> enums.Material {
	if dist > 28 {return .Basalt}
	if dist > 6 {
		if (biome == .Desert || biome == .Beach) && dist < 12 {return .Sandstone}
		return .Slate
	}
	shell := dist <= 3
	if steep && biome != .Ocean {return shell ? .Rock : .Slate}
	switch biome {
	case .Ocean, .Beach, .Desert:
		return shell ? .Sand : .Sandstone
	case .Plains:
		return shell ? .Grass : .Ground
	case .Forest:
		return shell ? .LeafyGrass : .Ground
	case .Swamp:
		return shell ? .Mud : .Ground
	case .Tundra:
		return shell ? .Ground : .Slate
	case .Alpine:
		return shell ? .Rock : .Slate
	case .Snow:
		return shell ? .SmoothPlastic : .Rock
	}
	return .Grass
}


terrain_gen_fill_chunk :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	cols: ^Terrain_Gen_Columns,
	max_h: f32,
	key: Terrain_Chunk_Key,
	cancel: ^int = nil,
) -> ^Terrain_Chunk_Data {
	S :: TERRAIN_CHUNK_SIZE
	vs := o.voxel_size
	scale := vs / TERRAIN_GEN_REF
	x0, y0, z0 := key.x * S, key.y * S, key.z * S
	margin: f32 = o.overhangs ? 12 : 2
	if o.sdf_style {margin = terrain_sdf_band(o) / TERRAIN_GEN_REF}
	sea_ref := o.sea_level / TERRAIN_GEN_REF
	if f32(y0) * scale > max(max_h + margin, sea_ref) {return nil}

	sea_vox := o.sea_level / vs
	caves := o.caves && scale <= 2.5
	data := new(Terrain_Chunk_Data)
	full_cells := 0
	for lx in 0 ..< S {
		if cancel != nil && sync.atomic_load(cancel) != 0 {free(data); return nil}
		for lz in 0 ..< S {
			col := cols[(lx + 1) * TERRAIN_GEN_COLUMN_DIM + lz + 1]
			wx, wz := x0 + lx, z0 + lz
			hv := col.height / scale
			slope := math.sqrt(col.gx * col.gx + col.gz * col.gz)

			norm := 1 / math.sqrt(1 + slope * slope)


			jitter :=
				(terrain_value_noise_2d(
						f32(wx) * scale * 0.08,
						f32(wz) * scale * 0.08,
						o.seed + 21,
					) -
					0.5) *
				0.5
			steep := slope + jitter > 1.1
			surface := terrain_surface_material(o, &col, f32(wx) * vs, f32(wz) * vs, 0, steep)

			for ly in 0 ..< S {
				wy := y0 + ly
				depth := hv - f32(wy)
				d := depth * norm

				if o.sdf_style {
					field := Terrain_SDF_Density(
						o,
						f32(wx) * vs,
						f32(wy) * vs,
						f32(wz) * vs,
						col.height * TERRAIN_GEN_REF,
					)
					field = terrain_sdf_merge_rocks(o, field, f32(wy) * vs, &col.sdf_rocks)
					d = field * norm / vs
				} else if o.overhangs && col.mountain > 0.6 && math.abs(d) * scale < 6 {
					n := terrain_fbm(
						f32(wx) * scale,
						f32(wy) * scale,
						f32(wz) * scale,
						2,
						0.03 * o.feature_scale,
						1,
						o.seed + 9,
					)
					d += (n - 0.5) * col.mountain * 4 / scale
				}
				occ := clamp(0.5 + d, 0, 1)

				if !o.sdf_style && caves && depth * scale > 6 && occ > 0 {
					cf := 0.045 * o.feature_scale
					px, py, pz := f32(wx) * scale, f32(wy) * scale, f32(wz) * scale
					a := terrain_fbm(px, py, pz, 2, cf, 1, o.seed + 4049) - 0.5
					b := terrain_fbm(px, py, pz, 2, cf, 1, o.seed + 8101) - 0.5
					radius := 0.04 * o.cave_size
					r := math.sqrt(a * a + b * b)
					if r < radius {
						tunnel := clamp((1 - r / radius) * 3, 0, 1)
						tunnel *= terrain_smoothstep(6, 12, depth * scale)
						occ = min(occ, 1 - tunnel)
					}
				}

				water: f32
				level := clamp(sea_vox - f32(wy), 0, 1)
				at_sea_surface := f32(wy) + 1 >= sea_vox && hv < sea_vox
				if level > 0 && ((occ < 1 && depth < 1) || at_sea_surface) {
					water = level
				}
				if occ <= 0 && water <= 0 {continue}

				material := enums.Material.Water
				if occ > 0 {
					material =
						o.sdf_material if o.sdf_style else surface if o.height_map.source != nil else terrain_gen_material(col.biome, max(depth * norm, 0) * scale, steep)
				}

				idx := (lx * S + ly) * S + lz
				data.occupancy[idx] = occ
				data.water[idx] = water
				data.material[idx] = u8(material)
				data.present += 1
				if occ > 0 {data.solid += 1}
				if occ >= 1 && water <= 0 {full_cells += 1}
				if terrain_cell_has_surface(water, material) {data.surface += 1}
			}
		}
	}
	data.full = full_cells == TERRAIN_CHUNK_VOXELS
	if data.present == 0 {
		free(data)
		return nil
	}
	return data
}

terrain_gen_height :: proc(cols: ^Terrain_Gen_Columns, i, j: int) -> f32 {
	return cols[i * TERRAIN_GEN_COLUMN_DIM + j].height
}

terrain_gen_run_column :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	job: ^Terrain_Gen_Column_Job,
	cancel: ^int = nil,
) {
	S :: TERRAIN_CHUNK_SIZE
	DIM :: TERRAIN_GEN_COLUMN_DIM
	vs := o.voxel_size
	scale := vs / TERRAIN_GEN_REF
	x0, z0 := job.cx * S, job.cz * S

	cols: Terrain_Gen_Columns
	for i in 0 ..< DIM {
		if cancel != nil && sync.atomic_load(cancel) != 0 {return}
		for j in 0 ..< DIM {
			cols[i * DIM + j] = terrain_gen_sample_column(
				o,
				f32(x0 - 1 + i) * vs,
				f32(z0 - 1 + j) * vs,
			)
		}
	}


	inv := 0.125 / scale
	max_h := f32(-1.0e9)
	min_h := f32(1.0e9)
	for i in 1 ..< DIM - 1 {
		for j in 1 ..< DIM - 1 {
			c := &cols[i * DIM + j]
			c.gx =
				((terrain_gen_height(&cols, i + 1, j - 1) +
						2 * terrain_gen_height(&cols, i + 1, j) +
						terrain_gen_height(&cols, i + 1, j + 1)) -
					(terrain_gen_height(&cols, i - 1, j - 1) +
							2 * terrain_gen_height(&cols, i - 1, j) +
							terrain_gen_height(&cols, i - 1, j + 1))) *
				inv
			c.gz =
				((terrain_gen_height(&cols, i - 1, j + 1) +
						2 * terrain_gen_height(&cols, i, j + 1) +
						terrain_gen_height(&cols, i + 1, j + 1)) -
					(terrain_gen_height(&cols, i - 1, j - 1) +
							2 * terrain_gen_height(&cols, i, j - 1) +
							terrain_gen_height(&cols, i + 1, j - 1))) *
				inv
			c.biome = terrain_gen_pick_biome(o, c)
			if o.height_map.source != nil && o.overhangs {
				c.mountain = terrain_smoothstep(0.8, 1.5, math.sqrt(c.gx * c.gx + c.gz * c.gz))
			}
			max_h = max(max_h, c.height)
			min_h = min(min_h, c.height)
			if o.sdf_style {
				c.sdf_rocks = terrain_sdf_rocks_at(o, f32(x0 - 1 + i) * vs, f32(z0 - 1 + j) * vs)
				for rock in c.sdf_rocks {
					if rock.radius <= 0 {break}
					max_h = max(
						max_h,
						(rock.center_y + rock.radius + o.sdf_blend) / TERRAIN_GEN_REF,
					)
				}
			}
		}
	}

	job.low = min_h * TERRAIN_GEN_REF
	if o.sdf_style {job.low -= terrain_sdf_band(o)}
	count := o.max_chunk_y - o.min_chunk_y + 1
	job.chunks = make([dynamic]^Terrain_Chunk_Data, 0, count)
	for cy in o.min_chunk_y ..= o.max_chunk_y {
		if cancel != nil && sync.atomic_load(cancel) != 0 {return}
		append(
			&job.chunks,
			terrain_gen_fill_chunk(o, &cols, max_h, Terrain_Chunk_Key{job.cx, cy, job.cz}, cancel),
		)
	}
}

terrain_chunk_gen_worker :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	tracy.ZoneNC("Terrain Chunk Gen Worker", 0xC678DD)
	gen := cast(^Terrain_Chunk_Generation)t.data
	for {
		if sync.atomic_load(&gen.cancel) != 0 {break}
		i := sync.atomic_add(&gen.next_job, 1)
		if i >= len(gen.jobs) {break}
		terrain_gen_run_column(&gen.options, &gen.jobs[i], &gen.cancel)
		sync.atomic_store(&gen.jobs[i].ready, 1)
	}
}


terrain_gen_apply_resolution :: proc(service: ^Terrain, o: ^Terrain_Chunk_Gen_Options) {
	if o.voxel_size > 0 {
		o.voxel_size = clamp(o.voxel_size, 1, 64)
		if o.voxel_size != service.voxel_size {
			terrain_clear(service, service.renderer)
			service.voxel_size = o.voxel_size
		}
	} else {
		o.voxel_size = service.voxel_size
	}
	if fs, ok := o.flat_shading.?; ok && fs != service.flat_shading {
		service.flat_shading = fs
		terrain_mark_all_dirty(service)
	}
	if o.sdf_style {terrain_set_raymarching(service, true)}
	span := f32(TERRAIN_CHUNK_SIZE) * o.voxel_size
	o.min_chunk_y = int(math.floor(o.min_y / span))
	o.max_chunk_y = max(int(math.floor(o.max_y / span)), o.min_chunk_y)
}


Terrain_Generate_Area :: proc(
	service: ^Terrain,
	x, z, radius: f32,
	options: Terrain_Chunk_Gen_Options,
) {
	if service == nil {return}
	vs := options.voxel_size > 0 ? clamp(options.voxel_size, 1, 64) : service.voxel_size
	span := f32(TERRAIN_CHUNK_SIZE) * vs
	r := max(radius, 0)
	Terrain_Generate_Chunks(
		service,
		int(math.floor((x - r) / span)),
		int(math.floor((z - r) / span)),
		int(math.floor((x + r) / span)),
		int(math.floor((z + r) / span)),
		options,
	)
}


TERRAIN_GEN_COLUMN_LIMIT :: 262144
TERRAIN_GEN_CHUNK_LIMIT :: 262144

terrain_gen_area_error :: proc(
	service: ^Terrain,
	x, z, radius: f32,
	options: Terrain_Chunk_Gen_Options,
) -> string {
	for value in ([5]f32{x, z, radius, options.min_y, options.max_y}) {
		if math.is_nan(value) || math.is_inf(value) {return "the position, size and heights must be finite numbers"}
	}
	vs := options.voxel_size > 0 ? clamp(options.voxel_size, 1, 64) : service.voxel_size
	span := f64(TERRAIN_CHUNK_SIZE) * f64(vs)
	side := math.floor(2 * f64(max(radius, 0)) / span) + 2
	layers := math.floor(max(f64(options.max_y) - f64(options.min_y), 0) / span) + 1
	if math.abs(f64(x)) + f64(max(radius, 0)) > 1e7 || math.abs(f64(z)) + f64(max(radius, 0)) > 1e7 {
		return "the area is too far from the origin (the limit is 10000000 studs)"
	}
	if side * side > TERRAIN_GEN_COLUMN_LIMIT || side * side * layers > TERRAIN_GEN_CHUNK_LIMIT {
		return fmt.tprintf(
			"the area is too large: it needs about %.0f chunks, and the limit is %d chunks in at most %d columns. Use a smaller radius, a larger voxelSize, or StartStreaming",
			side * side * layers,
			TERRAIN_GEN_CHUNK_LIMIT,
			TERRAIN_GEN_COLUMN_LIMIT,
		)
	}
	return ""
}


Terrain_Generate_Chunks :: proc(
	service: ^Terrain,
	min_cx, min_cz, max_cx, max_cz: int,
	options: Terrain_Chunk_Gen_Options,
) {
	if service == nil || max_cx < min_cx || max_cz < min_cz {return}
	if service.stream != nil {terrain_clear(service, service.renderer)}
	terrain_release_chunk_generation(service)

	gen := new(Terrain_Chunk_Generation)
	gen.options = options
	terrain_heightmap_acquire(options.height_map.source)
	terrain_gen_apply_resolution(service, &gen.options)

	count_x := max_cx - min_cx + 1
	count_z := max_cz - min_cz + 1
	gen.jobs = make([]Terrain_Gen_Column_Job, count_x * count_z)

	mid_x, mid_z := (min_cx + max_cx) / 2, (min_cz + max_cz) / 2
	n := 0
	for cx in min_cx ..= max_cx {
		for cz in min_cz ..= max_cz {
			gen.jobs[n].cx = cx
			gen.jobs[n].cz = cz
			gen.jobs[n].dist2 = (cx - mid_x) * (cx - mid_x) + (cz - mid_z) * (cz - mid_z)
			n += 1
		}
	}
	slice.sort_by(gen.jobs, proc(a, b: Terrain_Gen_Column_Job) -> bool {return a.dist2 < b.dist2})

	worker_count := min(clamp(options.workers, 1, 32), len(gen.jobs))
	if !thread.IS_SUPPORTED {worker_count = 0}
	for _ in 0 ..< worker_count {
		worker := thread.create(terrain_chunk_gen_worker)
		if worker == nil {break}
		worker.data = gen
		append(&gen.workers, worker)
	}
	if len(gen.workers) == 0 {
		for i in 0 ..< len(gen.jobs) {
			terrain_gen_run_column(&gen.options, &gen.jobs[i])
			gen.jobs[i].ready = 1
		}
	} else {
		for worker in gen.workers {thread.start(worker)}
	}
	service.chunk_gen = gen
}

terrain_commit_gen_chunk :: proc(
	service: ^Terrain,
	key: Terrain_Chunk_Key,
	data: ^Terrain_Chunk_Data,
) {
	existing, ok := service.chunks[key]
	if data == nil && (!ok || existing == nil || existing.data == nil) {
		return
	}
	chunk := terrain_get_or_create_chunk(service, key)
	terrain_chunk_data_release(chunk.data)
	chunk.data = data
	terrain_mark_chunk_dirty(service, key)

	for dx in -1 ..= 1 {
		for dy in -1 ..= 1 {
			for dz in -1 ..= 1 {
				if dx == 0 && dy == 0 && dz == 0 {continue}
				nk := Terrain_Chunk_Key{key.x + dx, key.y + dy, key.z + dz}
				if neighbour, found := service.chunks[nk]; found && neighbour != nil {
					neighbour.dirty = true
					neighbour.collision_dirty = true
					terrain_queue_chunk_dirty(service, nk)
				}
			}
		}
	}
}


terrain_poll_chunk_generation :: proc(service: ^Terrain) -> bool {
	gen := service.chunk_gen
	if gen == nil {return false}
	tracy.ZoneNC("Terrain Chunk Gen Commit", 0xB48EAD)

	budget := TERRAIN_GEN_COMMIT_PER_FRAME
	committed := false
	for gen.commit_job < len(gen.jobs) && budget > 0 && terrain_frame_has_budget(service) {
		job := &gen.jobs[gen.commit_job]
		if sync.atomic_load(&job.ready) == 0 {break}
		for gen.commit_chunk < len(job.chunks) && budget > 0 && terrain_frame_has_budget(service) {
			cy := gen.options.min_chunk_y + gen.commit_chunk
			terrain_commit_gen_chunk(
				service,
				Terrain_Chunk_Key{job.cx, cy, job.cz},
				job.chunks[gen.commit_chunk],
			)
			job.chunks[gen.commit_chunk] = nil
			gen.commit_chunk += 1
			budget -= 1
			committed = true
		}
		if gen.commit_chunk >= len(job.chunks) {
			delete(job.chunks)
			job.chunks = nil
			gen.commit_job += 1
			gen.commit_chunk = 0
		}
	}

	if committed {
		service.geometry_version += 1
		if service.dirty_tracking {
			service.change_serial += 1
			service.dirty_epoch += 1
			clear(&service.replication_dirty)
		}
	}
	if gen.commit_job >= len(gen.jobs) {
		terrain_release_chunk_generation(service)
		return false
	}
	return true
}

terrain_release_chunk_generation :: proc(service: ^Terrain) {
	gen := service.chunk_gen
	if gen == nil {return}
	sync.atomic_store(&gen.cancel, 1)
	for worker in gen.workers {
		thread.join(worker)
		thread.destroy(worker)
	}
	delete(gen.workers)
	for &job in gen.jobs {
		for data in job.chunks {
			if data != nil {free(data)}
		}
		delete(job.chunks)
	}
	delete(gen.jobs)
	terrain_heightmap_release(gen.options.height_map.source)
	free(gen)
	service.chunk_gen = nil
}


terrain_read_chunk_gen_options :: proc(
	L: ^vm.State,
	table_index: int,
	enum_registry: ^enums.Registry = nil,
) -> Terrain_Chunk_Gen_Options {
	o := terrain_default_chunk_gen_options()
	if !vm.IsTable(L, table_index) {return o}


	if preset, ok := terrain_table_string(L, table_index, "detail"); ok {
		switch {
		case terrain_equal_fold(preset, "lowpoly"):
			o.voxel_size = 16
			o.flat_shading = true
			o.caves = false
			o.overhangs = false
		case terrain_equal_fold(preset, "medium"):
			o.voxel_size = 8
			o.flat_shading = false
		case terrain_equal_fold(preset, "high"):
			o.voxel_size = 4
			o.flat_shading = false
		case terrain_equal_fold(preset, "smooth"):
			o.voxel_size = 2
			o.flat_shading = false
			o.sdf_style = true
		case terrain_equal_fold(preset, "ultra"):
			o.voxel_size = 2
			o.flat_shading = false
		}
	}
	vsize := terrain_table_number(L, table_index, "voxelSize", f64(o.voxel_size))
	o.voxel_size = vsize > 0 ? clamp(f32(vsize), 1, 64) : 0
	_ = vm.GetField(L, table_index, "flatShading")
	if vm.IsBoolean(L, -1) {o.flat_shading = vm.ArgBoolean(L, -1)}
	vm.Pop(L)

	o.seed = i64(math.floor(terrain_table_number(L, table_index, "seed", f64(o.seed))))
	o.sea_level = f32(terrain_table_number(L, table_index, "seaLevel", f64(o.sea_level)))
	o.base_height = clamp(
		f32(terrain_table_number(L, table_index, "baseHeight", f64(o.base_height))),
		0,
		2000,
	)
	o.mountain_height = clamp(
		f32(terrain_table_number(L, table_index, "mountainHeight", f64(o.mountain_height))),
		0,
		3000,
	)
	o.hill_height = clamp(
		f32(terrain_table_number(L, table_index, "hillHeight", f64(o.hill_height))),
		0,
		1000,
	)
	o.snow_line = f32(terrain_table_number(L, table_index, "snowLine", f64(o.snow_line)))
	o.min_y = f32(terrain_table_number(L, table_index, "minY", f64(o.min_y)))
	o.max_y = f32(terrain_table_number(L, table_index, "maxY", f64(o.max_y)))
	o.feature_scale = clamp(f32(terrain_table_number(L, table_index, "featureScale", 1)), 0.1, 8)
	o.cave_size = clamp(f32(terrain_table_number(L, table_index, "caveSize", 1)), 0.25, 3)
	o.workers = int(math.floor(terrain_table_number(L, table_index, "workers", f64(o.workers))))
	o.caves = terrain_table_bool(L, table_index, "caves", o.caves)
	o.overhangs = terrain_table_bool(L, table_index, "overhangs", o.overhangs)
	o.biomes = terrain_table_bool(L, table_index, "biomes", o.biomes)
	if style, ok := terrain_table_string(L, table_index, "style"); ok {
		o.sdf_style = terrain_equal_fold(style, "sdf") || terrain_equal_fold(style, "smooth")
	}
	if o.sdf_style {
		if o.voxel_size <= 0 {o.voxel_size = 2}
		if _, specified := o.flat_shading.?; !specified {o.flat_shading = false}
	}
	o.sdf_scale = clamp(
		f32(terrain_table_number(L, table_index, "scale", f64(o.sdf_scale))),
		8,
		2000,
	)
	o.sdf_octaves = clamp(
		int(math.floor(terrain_table_number(L, table_index, "octaves", f64(o.sdf_octaves)))),
		1,
		10,
	)
	o.sdf_gain = clamp(
		f32(terrain_table_number(L, table_index, "gain", f64(o.sdf_gain))),
		0.05,
		0.95,
	)
	o.sdf_lacunarity = clamp(
		f32(terrain_table_number(L, table_index, "lacunarity", f64(o.sdf_lacunarity))),
		1.2,
		4,
	)
	o.sdf_amplitude = clamp(
		f32(terrain_table_number(L, table_index, "surfaceAmplitude", f64(o.sdf_amplitude))),
		0,
		200,
	)
	o.sdf_blend = clamp(
		f32(terrain_table_number(L, table_index, "blendRadius", f64(o.sdf_blend))),
		0,
		64,
	)
	o.sdf_rock_size = clamp(
		f32(terrain_table_number(L, table_index, "rockSize", f64(o.sdf_rock_size))),
		1,
		64,
	)
	o.sdf_rock_density = clamp(
		f32(terrain_table_number(L, table_index, "rockDensity", f64(o.sdf_rock_density))),
		0,
		1,
	)
	if mat, ok := terrain_table_material(L, table_index, enum_registry);
	   ok && mat != .Air && !terrain_material_is_liquid(mat) {o.sdf_material = mat}
	return o
}
