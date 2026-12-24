package services

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:math"
import "core:slice"
import "core:sync"
import "core:thread"

TERRAIN_STREAM_THREADS :: thread.IS_SUPPORTED && #config(KINE_TERRAIN_STREAM_THREADS, true)
TERRAIN_STREAM_REGION :: 4
TERRAIN_STREAM_REVEAL_CHUNKS :: 3
TERRAIN_STREAM_UPDATE_TICKS :: 8
TERRAIN_STREAM_COMMITS_PER_FRAME :: 6
TERRAIN_STREAM_UNLOADS_PER_FRAME :: 1
TERRAIN_STREAM_DEFAULT_VOXELS :: 128
TERRAIN_STREAM_MAX_VOXELS :: 512
TERRAIN_STREAM_DEFAULT_VIEW :: 8192
TERRAIN_STREAM_MAX_VIEW :: 131072
TERRAIN_STREAM_DEFAULT_COLLISION :: 192
TERRAIN_STREAM_HEIGHT_LIMIT :: 8192

Terrain_Column_Key :: [2]int

Terrain_Stream_Config :: struct {
	gen:              Terrain_Chunk_Gen_Options,
	radius:           f64,
	view_distance:    f64,
	collision_radius: f64,
}

Terrain_Stream_Column :: struct {
	refs:           int,
	loaded:         bool,
	min_cy, max_cy: int,
	low:            f32,
	job:            ^Terrain_Stream_Job,
}

Terrain_Stream_Region :: struct {
	keep:      u64,
	missing:   int,
	pending:   int,
	populated: bool,
	ready:     bool,
	visible:   bool,
	deferred:  [dynamic]Terrain_Chunk_Key,
}

Terrain_Stream_Job :: struct {
	is_far: bool,
	cancel: int,
	gen:    Terrain_Chunk_Gen_Options,
	column: Terrain_Gen_Column_Job,
	far:    Terrain_Far_Job,
}

Terrain_Stream_Wanted :: struct {
	key:      Terrain_Column_Key,
	distance: f64,
}

Terrain_Stream :: struct {
	config:         Terrain_Stream_Config,
	tick:           u64,
	refresh:        bool,
	replaying:      bool,
	edit_serial:    u64,
	columns:        map[Terrain_Column_Key]^Terrain_Stream_Column,
	regions:        map[Terrain_Column_Key]^Terrain_Stream_Region,
	loose:          [dynamic]Terrain_Column_Key,
	edits:          map[Terrain_Column_Key]map[Terrain_Voxel_Key]Terrain_Cell,
	focuses:        [dynamic]datatypes.Vector3,
	wanted:         [dynamic]Terrain_Stream_Wanted,
	wanted_cursor:  int,
	workers:        [dynamic]^thread.Thread,
	mutex:          sync.Mutex,
	wake:           sync.Sema,
	quit:           int,
	queue:          [dynamic]^Terrain_Stream_Job,
	done:           [dynamic]^Terrain_Stream_Job,
	results:        [dynamic]^Terrain_Stream_Job,
	results_cursor: int,
	outstanding:    int,
	far:            Terrain_Far_Field,
	camera:         ^classes.Camera,
}

terrain_default_stream_config :: proc() -> Terrain_Stream_Config {
	return {gen = terrain_default_chunk_gen_options()}
}

terrain_stream_finite :: proc(value, fallback: f32, low, high: f32) -> f32 {
	if math.is_nan(value) || math.is_inf(value) {return fallback}
	return clamp(value, low, high)
}

terrain_stream_sanitize_distances :: proc(config: ^Terrain_Stream_Config, voxel_size: f32) {
	vs := f64(voxel_size)
	region := vs * TERRAIN_CHUNK_SIZE * TERRAIN_STREAM_REGION
	if !(config.radius > 0) {config.radius = vs * TERRAIN_STREAM_DEFAULT_VOXELS}
	config.radius = clamp(config.radius, region * 0.5, vs * TERRAIN_STREAM_MAX_VOXELS)
	if !(config.view_distance >= 0) {
		config.view_distance = max(TERRAIN_STREAM_DEFAULT_VIEW, config.radius * 4)
	}
	config.view_distance = min(config.view_distance, TERRAIN_STREAM_MAX_VIEW)
	if !(config.collision_radius > 0) {config.collision_radius = TERRAIN_STREAM_DEFAULT_COLLISION}
	config.collision_radius = clamp(
		config.collision_radius,
		vs * TERRAIN_CHUNK_SIZE,
		config.radius,
	)
}

terrain_stream_sanitize_gen :: proc(o: ^Terrain_Chunk_Gen_Options) {
	d := terrain_default_chunk_gen_options()
	o.voxel_size = terrain_stream_finite(o.voxel_size, 0, 0, 64)
	if o.voxel_size > 0 {o.voxel_size = max(o.voxel_size, 1)}
	LIMIT :: TERRAIN_STREAM_HEIGHT_LIMIT
	o.sea_level = terrain_stream_finite(o.sea_level, d.sea_level, -LIMIT, LIMIT)
	o.base_height = terrain_stream_finite(o.base_height, d.base_height, 0, 2000)
	o.mountain_height = terrain_stream_finite(o.mountain_height, d.mountain_height, 0, 3000)
	o.hill_height = terrain_stream_finite(o.hill_height, d.hill_height, 0, 1000)
	o.snow_line = terrain_stream_finite(o.snow_line, d.snow_line, -LIMIT, LIMIT)
	o.min_y = terrain_stream_finite(o.min_y, d.min_y, -LIMIT, LIMIT)
	o.max_y = terrain_stream_finite(o.max_y, d.max_y, o.min_y, LIMIT)
	o.feature_scale = terrain_stream_finite(o.feature_scale, 1, 0.1, 8)
	o.cave_size = terrain_stream_finite(o.cave_size, 1, 0.25, 3)
	o.sdf_scale = terrain_stream_finite(o.sdf_scale, d.sdf_scale, 8, 2000)
	o.sdf_octaves = clamp(o.sdf_octaves, 1, 10)
	o.sdf_gain = terrain_stream_finite(o.sdf_gain, d.sdf_gain, 0.05, 0.95)
	o.sdf_lacunarity = terrain_stream_finite(o.sdf_lacunarity, d.sdf_lacunarity, 1.2, 4)
	o.sdf_amplitude = terrain_stream_finite(o.sdf_amplitude, d.sdf_amplitude, 0, 200)
	o.sdf_blend = terrain_stream_finite(o.sdf_blend, d.sdf_blend, 0, 64)
	o.sdf_rock_size = terrain_stream_finite(o.sdf_rock_size, d.sdf_rock_size, 1, 64)
	o.sdf_rock_density = terrain_stream_finite(o.sdf_rock_density, d.sdf_rock_density, 0, 1)
	if !enums.Material_Is_Valid(int(o.sdf_material)) ||
	   o.sdf_material == .Air ||
	   terrain_material_is_liquid(o.sdf_material) {o.sdf_material = d.sdf_material}
}

terrain_read_stream_config :: proc(
	L: ^vm.State,
	table_index: int,
	enum_registry: ^enums.Registry,
) -> Terrain_Stream_Config {
	config := terrain_default_stream_config()
	config.view_distance = -1
	if !vm.IsTable(L, table_index) {return config}
	config.gen = terrain_read_chunk_gen_options(L, table_index, enum_registry)
	config.radius = terrain_table_number(L, table_index, "radius", 0)
	config.view_distance = terrain_table_number(L, table_index, "viewDistance", -1)
	config.collision_radius = terrain_table_number(L, table_index, "collisionRadius", 0)
	return config
}

Terrain_Start_Streaming :: proc(service: ^Terrain, requested: Terrain_Stream_Config) {
	if service == nil {return}
	config := requested
	terrain_stream_sanitize_gen(&config.gen)
	terrain_clear(service, service.renderer)
	terrain_gen_apply_resolution(service, &config.gen)
	terrain_stream_sanitize_distances(&config, config.gen.voxel_size)

	stream := new(Terrain_Stream)
	stream.config = config
	stream.edit_serial = classes.scatter_next_serial()
	stream.refresh = true
	terrain_far_configure(stream)
	when TERRAIN_STREAM_THREADS {
		available := max(terrain_stream_core_count() - 2, 1)
		for _ in 0 ..< clamp(config.gen.workers, 1, min(available, 16)) {
			worker := thread.create(terrain_stream_worker)
			if worker == nil {break}
			worker.data = stream
			append(&stream.workers, worker)
		}
		for worker in stream.workers {thread.start(worker)}
	}
	service.stream = stream
}

Terrain_Stop_Streaming :: proc(service: ^Terrain) {
	if service == nil || service.stream == nil {return}
	terrain_stream_release(service, service.renderer)
	terrain_mark_all_dirty(service)
	service.geometry_version += 1
	service.change_serial += 1
	service.dirty_epoch += 1
	clear(&service.replication_dirty)
	service.draw_dirty = true
}

terrain_stream_set_distances :: proc(service: ^Terrain, config: Terrain_Stream_Config) {
	stream := service.stream
	if stream == nil {return}
	stream.config = config
	terrain_stream_sanitize_distances(&stream.config, service.voxel_size)
	terrain_far_configure(stream)
	stream.refresh = true
}

terrain_stream_worker :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	tracy.ZoneNC("Terrain Stream Worker", 0xC678DD)
	stream := cast(^Terrain_Stream)t.data
	for {
		sync.sema_wait(&stream.wake)
		if sync.atomic_load(&stream.quit) != 0 {return}
		job: ^Terrain_Stream_Job
		sync.mutex_lock(&stream.mutex)
		if len(stream.queue) > 0 {
			job = stream.queue[0]
			ordered_remove(&stream.queue, 0)
		}
		sync.mutex_unlock(&stream.mutex)
		if job == nil {continue}
		terrain_stream_run_job(job)
		sync.mutex_lock(&stream.mutex)
		append(&stream.done, job)
		sync.mutex_unlock(&stream.mutex)
	}
}

terrain_stream_run_job :: proc(job: ^Terrain_Stream_Job) {
	if sync.atomic_load(&job.cancel) != 0 {return}
	if job.is_far {
		terrain_far_build(&job.gen, &job.far)
	} else {
		terrain_gen_run_column(&job.gen, &job.column, &job.cancel)
	}
}

terrain_stream_free_job :: proc(job: ^Terrain_Stream_Job) {
	for data in job.column.chunks {terrain_chunk_data_release(data)}
	delete(job.column.chunks)
	delete(job.far.vertex_data)
	delete(job.far.material_weights)
	delete(job.far.indices)
	free(job)
}

terrain_stream_submit :: proc(stream: ^Terrain_Stream, job: ^Terrain_Stream_Job) {
	stream.outstanding += 1
	if len(stream.workers) == 0 {
		terrain_stream_run_job(job)
		append(&stream.done, job)
		return
	}
	sync.mutex_lock(&stream.mutex)
	append(&stream.queue, job)
	sync.mutex_unlock(&stream.mutex)
	sync.sema_post(&stream.wake)
}

terrain_stream_release :: proc(service: ^Terrain, renderer: ^classes.Renderer_Object) {
	stream := service.stream
	if stream == nil {return}
	service.stream = nil
	sync.atomic_store(&stream.quit, 1)
	for _, column in stream.columns {
		if column.job != nil {sync.atomic_store(&column.job.cancel, 1)}
	}
	if len(stream.workers) > 0 {sync.sema_post(&stream.wake, len(stream.workers))}
	for worker in stream.workers {
		thread.join(worker)
		thread.destroy(worker)
	}
	delete(stream.workers)
	for job in stream.queue {terrain_stream_free_job(job)}
	for job in stream.done {terrain_stream_free_job(job)}
	for job in stream.results[stream.results_cursor:] {terrain_stream_free_job(job)}
	delete(stream.queue)
	delete(stream.done)
	delete(stream.results)
	for _, column in stream.columns {free(column)}
	for _, region in stream.regions {
		delete(region.deferred)
		free(region)
	}
	for _, &cells in stream.edits {delete(cells)}
	delete(stream.columns)
	delete(stream.regions)
	delete(stream.edits)
	delete(stream.loose)
	delete(stream.focuses)
	delete(stream.wanted)
	terrain_far_release(&stream.far, renderer)
	if camera := terrain_camera(renderer); camera != nil {camera.minimum_far_plane = 0}
	free(stream)
	service.draw_dirty = true
}

terrain_stream_region_of :: proc(cx, cz: int) -> Terrain_Column_Key {
	return {
		terrain_floor_div(cx, TERRAIN_STREAM_REGION),
		terrain_floor_div(cz, TERRAIN_STREAM_REGION),
	}
}

terrain_stream_has_column :: proc(service: ^Terrain, x, z: int) -> bool {
	key := Terrain_Column_Key {
		terrain_floor_div(x, TERRAIN_CHUNK_SIZE),
		terrain_floor_div(z, TERRAIN_CHUNK_SIZE),
	}
	column := service.stream.columns[key]
	return column != nil && column.loaded
}

terrain_stream_note_chunk :: proc(service: ^Terrain, key: Terrain_Chunk_Key) {
	if service.stream == nil {return}
	column := service.stream.columns[{key.x, key.z}]
	if column == nil {return}
	column.min_cy = min(column.min_cy, key.y)
	column.max_cy = max(column.max_cy, key.y)
}

terrain_stream_note_edit :: proc(
	service: ^Terrain,
	x, y, z: int,
	occupancy, water: f32,
	material: enums.Material,
	variant: u8,
) -> bool {
	stream := service.stream
	if stream == nil {return false}
	if stream.replaying {return true}
	key := Terrain_Column_Key {
		terrain_floor_div(x, TERRAIN_CHUNK_SIZE),
		terrain_floor_div(z, TERRAIN_CHUNK_SIZE),
	}
	cells, found := &stream.edits[key]
	if !found {
		stream.edits[key] = make(map[Terrain_Voxel_Key]Terrain_Cell)
		cells = &stream.edits[key]
	}
	cells[{x, y, z}] = {occupancy, water, material, variant}
	stream.edit_serial = classes.scatter_next_serial()
	return false
}

terrain_stream_collect_edits :: proc(service: ^Terrain) -> [dynamic]Terrain_Cell_Entry {
	entries := make([dynamic]Terrain_Cell_Entry)
	for _, cells in service.stream.edits {
		for key, cell in cells {append(&entries, Terrain_Cell_Entry{key.x, key.y, key.z, cell})}
	}
	return entries
}

terrain_stream_require_voxels :: proc(service: ^Terrain, min_x, min_z, max_x, max_z: int) {
	stream := service.stream
	if stream == nil || max_x < min_x || max_z < min_z {return}
	for cx in terrain_floor_div(min_x, TERRAIN_CHUNK_SIZE) ..= terrain_floor_div(max_x, TERRAIN_CHUNK_SIZE) {
		for cz in terrain_floor_div(min_z, TERRAIN_CHUNK_SIZE) ..= terrain_floor_div(max_z, TERRAIN_CHUNK_SIZE) {
			key := Terrain_Column_Key{cx, cz}
			column := terrain_stream_get_column(stream, key)
			if column.loaded {continue}
			if column.job != nil {
				sync.atomic_store(&column.job.cancel, 1)
				column.job = nil
			}
			if column.refs == 0 {append(&stream.loose, key)}
			job := Terrain_Gen_Column_Job {
				cx = cx,
				cz = cz,
			}
			terrain_gen_run_column(&stream.config.gen, &job)
			terrain_stream_commit_column(service, key, &job)
			delete(job.chunks)
		}
	}
}

terrain_stream_get_column :: proc(
	stream: ^Terrain_Stream,
	key: Terrain_Column_Key,
) -> ^Terrain_Stream_Column {
	if column := stream.columns[key]; column != nil {return column}
	column := new(Terrain_Stream_Column)
	column.min_cy = stream.config.gen.min_chunk_y
	column.max_cy = stream.config.gen.max_chunk_y
	stream.columns[key] = column
	return column
}

terrain_stream_commit_column :: proc(
	service: ^Terrain,
	key: Terrain_Column_Key,
	job: ^Terrain_Gen_Column_Job,
) {
	stream := service.stream
	column := stream.columns[key]
	column.loaded = true
	column.low = job.low
	for &data, index in job.chunks {
		if data == nil {continue}
		chunk := terrain_get_or_create_chunk(
			service,
			{key.x, stream.config.gen.min_chunk_y + index, key.y},
		)
		terrain_chunk_data_release(chunk.data)
		chunk.data = data
		chunk.dirty = false
		chunk.collision_dirty = false
		data = nil
	}
	if cells, found := stream.edits[key]; found {
		stream.replaying = true
		for voxel, cell in cells {
			_ = terrain_store_cell(
				service,
				voxel.x,
				voxel.y,
				voxel.z,
				cell.occupancy,
				cell.water,
				cell.material,
				cell.variant,
			)
		}
		stream.replaying = false
	}

	first := terrain_stream_region_of(key.x - 1, key.y - 1)
	last := terrain_stream_region_of(key.x + 1, key.y + 1)
	for rx in first.x ..= last.x {
		for rz in first.y ..= last.y {
			region := stream.regions[{rx, rz}]
			if region == nil {continue}
			region.missing -= 1
			if region.missing == 0 {terrain_stream_populate_region(service, {rx, rz}, region)}
		}
	}
}

terrain_stream_populate_region :: proc(
	service: ^Terrain,
	region_key: Terrain_Column_Key,
	region: ^Terrain_Stream_Region,
) {
	stream := service.stream
	region.populated = true
	region.pending = 0
	clear(&region.deferred)
	span := f32(TERRAIN_CHUNK_SIZE) * service.voxel_size
	base := region_key * TERRAIN_STREAM_REGION
	for lx in 0 ..< TERRAIN_STREAM_REGION {
		for lz in 0 ..< TERRAIN_STREAM_REGION {
			cx, cz := base.x + lx, base.y + lz
			low, high := max(int), min(int)
			for corner in 0 ..< 4 {
				neighbor := stream.columns[{cx + corner % 2, cz + corner / 2}]
				low = min(low, neighbor.min_cy)
				high = max(high, neighbor.max_cy)
			}
			surface_low := max(f32)
			for dx in -1 ..= 1 {
				for dz in -1 ..= 1 {
					surface_low = min(surface_low, stream.columns[{cx + dx, cz + dz}].low)
				}
			}
			for cy in low ..= high {
				full, solid := true, false
				for corner in 0 ..< 8 {
					neighbor :=
						service.chunks[{cx + corner % 2, cy + corner / 4, cz + (corner / 2) % 2}]
					if neighbor == nil || neighbor.data == nil {full = false; continue}
					full = full && neighbor.data.full
					solid = solid || neighbor.data.solid > 0
				}
				key := Terrain_Chunk_Key{cx, cy, cz}
				chunk := service.chunks[key]
				surface := chunk != nil && chunk.data != nil && chunk.data.surface > 0
				if full || (!solid && !surface) {
					if chunk != nil {chunk.dirty, chunk.collision_dirty = false, false}
					continue
				}
				if chunk == nil {chunk = terrain_get_or_create_chunk(service, key)}
				chunk.collision_dirty = solid
				if !surface && f32(cy + 1) * span <= surface_low {
					chunk.dirty = false
					chunk.deferred = true
					append(&region.deferred, key)
					continue
				}
				chunk.dirty = true
				if !chunk.stream_pending {
					chunk.stream_pending = true
					region.pending += 1
				}
				terrain_queue_chunk_dirty(service, key)
			}
		}
	}
	region.ready = region.pending == 0
	service.geometry_version += 1
}

terrain_stream_reveal_deferred :: proc(service: ^Terrain) {
	stream := service.stream
	span := f64(TERRAIN_CHUNK_SIZE) * f64(service.voxel_size)
	reach := span * TERRAIN_STREAM_REVEAL_CHUNKS
	region_span := span * TERRAIN_STREAM_REGION
	for region_key, region in stream.regions {
		if len(region.deferred) == 0 {continue}
		near := false
		for focus in stream.focuses {
			near =
				near ||
				terrain_stream_square_distance(
					focus,
					f64(region_key.x) * region_span,
					f64(region_key.y) * region_span,
					region_span,
					math.INF_F64,
				) <=
					reach
		}
		if !near {continue}
		#reverse for key, index in region.deferred {
			chunk := service.chunks[key]
			if chunk != nil && chunk.deferred {
				if terrain_stream_chunk_distance(service, key) > reach {continue}
				chunk.deferred = false
				chunk.dirty = true
				terrain_queue_chunk_dirty(service, key)
			}
			unordered_remove(&region.deferred, index)
		}
	}
}

terrain_stream_chunk_distance :: proc(service: ^Terrain, key: Terrain_Chunk_Key) -> f64 {
	span := f64(TERRAIN_CHUNK_SIZE) * f64(service.voxel_size)
	origin := terrain_chunk_world_origin(service, key)
	nearest := math.INF_F64
	for focus in service.stream.focuses {
		dx := max(origin.x - focus.x, 0, focus.x - origin.x - span)
		dy := max(origin.y - focus.y, 0, focus.y - origin.y - span)
		dz := max(origin.z - focus.z, 0, focus.z - origin.z - span)
		nearest = min(nearest, math.sqrt(dx * dx + dy * dy + dz * dz))
	}
	return nearest
}

terrain_stream_chunk_meshed :: proc(service: ^Terrain, chunk: ^Terrain_Chunk) {
	if service.stream == nil || !chunk.stream_pending {return}
	chunk.stream_pending = false
	region := service.stream.regions[terrain_stream_region_of(chunk.key.x, chunk.key.z)]
	if region == nil {return}
	region.pending -= 1
	if region.pending == 0 {region.ready = true}
}

terrain_stream_chunk_visible :: proc(service: ^Terrain, key: Terrain_Chunk_Key) -> bool {
	if service.stream == nil {return true}
	region := service.stream.regions[terrain_stream_region_of(key.x, key.z)]
	return region != nil && region.visible
}

terrain_stream_unload_column :: proc(service: ^Terrain, key: Terrain_Column_Key) {
	stream := service.stream
	column := stream.columns[key]
	if column == nil {return}
	if column.job != nil {sync.atomic_store(&column.job.cancel, 1)}
	if column.loaded {
		for cy in column.min_cy ..= column.max_cy {
			terrain_stream_unload_chunk(service, {key.x, cy, key.y})
		}
		service.geometry_version += 1
	}
	delete_key(&stream.columns, key)
	free(column)
}

terrain_stream_unload_chunk :: proc(service: ^Terrain, key: Terrain_Chunk_Key) {
	chunk := service.chunks[key]
	if chunk == nil {return}
	terrain_cancel_mesh_key(service, key)
	if len(chunk.meshes) > 0 ||
	   chunk.surface_meshes != {} {service.draw_dirty = true}
	terrain_destroy_chunk_meshes(chunk, service.renderer)
	terrain_chunk_data_release(chunk.data)
	last := len(service.lod_keys) - 1
	moved := service.lod_keys[last]
	service.lod_keys[chunk.lod_index] = moved
	service.chunks[moved].lod_index = chunk.lod_index
	pop(&service.lod_keys)
	delete_key(&service.chunks, key)
	free(chunk)
}

terrain_stream_height_ceiling :: proc(o: ^Terrain_Chunk_Gen_Options) -> f64 {
	return f64(o.sea_level + o.base_height + o.hill_height + o.mountain_height)
}

terrain_stream_square_distance :: proc(
	focus: datatypes.Vector3,
	x, z, size, ceiling: f64,
) -> f64 {
	dx := max(x - focus.x, 0, focus.x - (x + size))
	dz := max(z - focus.z, 0, focus.z - (z + size))
	dy := max(focus.y - ceiling, 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
}

stream_collect_focuses :: proc(
	data_model: ^DataModel,
	camera: ^classes.Camera,
	focuses: ^[dynamic]datatypes.Vector3,
) {
	clear(focuses)
	if camera != nil {append(focuses, datatypes.CFrame_Position(camera.CFrame))}
	if players := cast(^Players)DataModel_Get_Service(data_model, "Players");
	   players != nil {
		replicator := cast(^ReplicatorService)DataModel_Get_Service(
			data_model,
			"ReplicatorService",
		)
		client := replicator != nil && replicator.mode == .Client
		for child in players.children {
			if child == nil || child.destroyed || !classes.Is_A(child, "Player") {continue}
			player := cast(^Player)child
			if client && player != players.local_player {continue}
			if root := classes.CharacterModel_Root(player.character); root != nil {
				append(focuses, datatypes.Vector3{root.cframe.x, root.cframe.y, root.cframe.z})
			}
		}
	}
	if len(focuses) == 0 {append(focuses, datatypes.Vector3{})}
}

terrain_stream_update_regions :: proc(service: ^Terrain) {
	tracy.ZoneNC("Terrain Stream Regions", 0xC678DD)
	stream := service.stream
	span := f64(service.voxel_size) * TERRAIN_CHUNK_SIZE * TERRAIN_STREAM_REGION
	radius := stream.config.radius
	ceiling := terrain_stream_height_ceiling(&stream.config.gen)
	for focus in stream.focuses {
		reach := radius + span
		for rx in int(math.floor((focus.x - reach) / span)) ..= int(math.floor((focus.x + reach) / span)) {
			for rz in int(math.floor((focus.z - reach) / span)) ..= int(math.floor((focus.z + reach) / span)) {
				distance := terrain_stream_square_distance(
					focus,
					f64(rx) * span,
					f64(rz) * span,
					span,
					ceiling,
				)
				if distance > reach {continue}
				key := Terrain_Column_Key{rx, rz}
				region := stream.regions[key]
				if region == nil {
					if distance > radius {continue}
					region = new(Terrain_Stream_Region)
					stream.regions[key] = region
					for cx in rx * TERRAIN_STREAM_REGION - 1 ..= (rx + 1) * TERRAIN_STREAM_REGION {
						for cz in rz * TERRAIN_STREAM_REGION - 1 ..= (rz + 1) * TERRAIN_STREAM_REGION {
							column := terrain_stream_get_column(stream, {cx, cz})
							column.refs += 1
							if !column.loaded {region.missing += 1}
						}
					}
					if region.missing == 0 {terrain_stream_populate_region(service, key, region)}
				}
				region.keep = stream.tick
			}
		}
	}

	dropped: [dynamic]Terrain_Column_Key
	defer delete(dropped)
	for key, region in stream.regions {
		if region.keep != stream.tick {append(&dropped, key)}
	}
	for key, index in dropped {
		if index == TERRAIN_STREAM_UNLOADS_PER_FRAME {
			stream.refresh = true
			break
		}
		region := stream.regions[key]
		if region.visible {service.draw_dirty = true}
		delete_key(&stream.regions, key)
		delete(region.deferred)
		free(region)
		for cx in key.x * TERRAIN_STREAM_REGION - 1 ..= (key.x + 1) * TERRAIN_STREAM_REGION {
			for cz in key.y * TERRAIN_STREAM_REGION - 1 ..= (key.y + 1) * TERRAIN_STREAM_REGION {
				column := stream.columns[{cx, cz}]
				column.refs -= 1
				if column.refs == 0 {
					terrain_stream_unload_column(service, {cx, cz})
				} else if terrain_stream_region_of(cx, cz) == key {
					for cy in column.min_cy ..= column.max_cy {
						chunk := service.chunks[{cx, cy, cz}]
						if chunk == nil {continue}
						chunk.stream_pending = false
						terrain_cancel_mesh_key(service, chunk.key)
						terrain_destroy_chunk_meshes(chunk, service.renderer)
					}
				}
			}
		}
	}
	for key in stream.loose {
		if column := stream.columns[key]; column != nil && column.refs == 0 {
			terrain_stream_unload_column(service, key)
		}
	}
	clear(&stream.loose)

	chunk_span := f64(service.voxel_size) * TERRAIN_CHUNK_SIZE
	clear(&stream.wanted)
	stream.wanted_cursor = 0
	for key, column in stream.columns {
		if column.loaded || column.job != nil {continue}
		nearest := math.INF_F64
		for focus in stream.focuses {
			nearest = min(
				nearest,
				terrain_stream_square_distance(
					focus,
					f64(key.x) * chunk_span,
					f64(key.y) * chunk_span,
					chunk_span,
					ceiling,
				),
			)
		}
		append(&stream.wanted, Terrain_Stream_Wanted{key, nearest})
	}
	slice.sort_by(stream.wanted[:], proc(a, b: Terrain_Stream_Wanted) -> bool {
		return a.distance < b.distance
	})
}

terrain_stream_collect_results :: proc(
	service: ^Terrain,
	renderer: ^classes.Renderer_Object,
) {
	stream := service.stream
	if stream.results_cursor == len(stream.results) {
		clear(&stream.results)
		stream.results_cursor = 0
		sync.mutex_lock(&stream.mutex)
		stream.done, stream.results = stream.results, stream.done
		sync.mutex_unlock(&stream.mutex)
	}
	processed := 0
	for stream.results_cursor < len(stream.results) &&
	    processed < TERRAIN_STREAM_COMMITS_PER_FRAME &&
	    (processed == 0 || terrain_frame_has_budget(service)) {
		job := stream.results[stream.results_cursor]
		stream.results_cursor += 1
		stream.outstanding -= 1
		if job.is_far {
			if terrain_far_commit(service, &job.far, renderer) {processed += 1}
		} else {
			key := Terrain_Column_Key{job.column.cx, job.column.cz}
			column := stream.columns[key]
			if column != nil && column.job == job {
				column.job = nil
				terrain_stream_commit_column(service, key, &job.column)
				processed += 1
			}
		}
		terrain_stream_free_job(job)
	}
}

terrain_stream_submit_jobs :: proc(service: ^Terrain, renderer: ^classes.Renderer_Object) {
	stream := service.stream
	limit := len(stream.workers) * 2
	if len(stream.workers) == 0 {
		if renderer != nil &&
		   renderer.Filament != nil &&
		   service.dirty_head < len(service.dirty_queue) {return}
		limit = TERRAIN_STREAM_COMMITS_PER_FRAME
	}
	prefer_far := true
	for stream.outstanding < limit {
		if len(stream.workers) == 0 && !terrain_frame_has_budget(service) {break}
		columns_left := stream.wanted_cursor < len(stream.wanted)
		if (prefer_far || !columns_left) && terrain_far_submit(stream, service.flat_shading) {
			prefer_far = false
			continue
		}
		prefer_far = true
		if !columns_left {break}
		wanted := stream.wanted[stream.wanted_cursor]
		stream.wanted_cursor += 1
		column := stream.columns[wanted.key]
		if column == nil || column.loaded || column.job != nil {continue}
		job := new(Terrain_Stream_Job)
		job.gen = stream.config.gen
		job.column.cx, job.column.cz = wanted.key.x, wanted.key.y
		column.job = job
		terrain_stream_submit(stream, job)
	}
}

terrain_stream_step :: proc(service: ^Terrain, renderer: ^classes.Renderer_Object) {
	stream := service.stream
	if stream == nil {return}
	tracy.ZoneNC("Terrain Stream Step", 0xC678DD)
	stream.tick += 1
	terrain_stream_collect_results(service, renderer)
	camera := terrain_camera(renderer)
	if stream.refresh || stream.tick % TERRAIN_STREAM_UPDATE_TICKS == 1 {
		stream.refresh = false
		stream_collect_focuses(service.data_model, camera, &stream.focuses)
		terrain_stream_update_regions(service)
		terrain_stream_reveal_deferred(service)
	}
	if camera != nil && renderer.Filament != nil {
		camera.minimum_far_plane = terrain_far_plane(stream)
		terrain_far_select(service, datatypes.CFrame_Position(camera.CFrame))
	}
	terrain_stream_submit_jobs(service, renderer)
}

terrain_stream_queued :: proc(service: ^Terrain) -> int {
	if service.stream == nil {return 0}
	return(
		service.stream.outstanding +
		len(service.stream.wanted) -
		service.stream.wanted_cursor \
	)
}

Terrain_Stream_Is_Ready :: proc(service: ^Terrain, position: datatypes.Vector3) -> bool {
	if service == nil || service.stream == nil {return false}
	x, _, z := terrain_cell_from_world(service, position)
	region := service.stream.regions[terrain_stream_region_of(
		terrain_floor_div(x, TERRAIN_CHUNK_SIZE),
		terrain_floor_div(z, TERRAIN_CHUNK_SIZE),
	)]
	return region != nil && region.populated
}

Terrain_Stream_Height :: proc(service: ^Terrain, x, z: f32) -> (f32, bool) {
	if service == nil || service.stream == nil {return 0, false}
	column := terrain_gen_sample_column(&service.stream.config.gen, x, z)
	return column.height * TERRAIN_GEN_REF, true
}
