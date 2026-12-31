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
TERRAIN_STREAM_UPDATE_TICKS :: 8
TERRAIN_STREAM_COMMITS_PER_FRAME :: 6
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
	detailed:         bool,
}

Terrain_Stream_Job :: struct {
	gen:    Terrain_Chunk_Gen_Options,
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
	edit_serial:    u64,
	edits:          map[Terrain_Column_Key]map[[2]int]Terrain_Ground_Edit,
	samples:        map[[2]int]Terrain_Gen_Column,
	samples_mutex:  sync.Mutex,
	patches:        map[Terrain_Column_Key]^Terrain_Ground_Patch,
	patch_queue:    [dynamic]Terrain_Stream_Wanted,
	patch_cursor:   int,
	focuses:        [dynamic]datatypes.Vector3,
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
	config := Terrain_Stream_Config{gen = terrain_default_chunk_gen_options(), detailed = true}
	config.gen.mountain_height = 620
	config.gen.snow_line = 400
	return config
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
	if !terrain_heightmap_sanitize(o) {o.height_map = {}}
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
	terrain_ground_sanitize(&config)
	terrain_clear(service, service.renderer)
	terrain_gen_apply_resolution(service, &config.gen)
	terrain_stream_sanitize_distances(&config, config.gen.voxel_size)

	terrain_set_detailed(service, config.detailed)
	stream := new(Terrain_Stream)
	stream.config = config
	terrain_heightmap_acquire(config.gen.height_map.source)
	terrain_heightmap_keep(&config, true)
	terrain_set_raymarching(service, false)
	if service.detailed {terrain_drop_texture_set(service)}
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
	terrain_far_build(&job.gen, &job.far)
}

terrain_stream_free_job :: proc(job: ^Terrain_Stream_Job) {
	delete(job.far.vertex_data)
	delete(job.far.material_weights)
	delete(job.far.indices)
	delete(job.far.edits)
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
	for _, &cells in stream.edits {delete(cells)}
	delete(stream.samples)
	delete(stream.edits)
	for _, patch in stream.patches {free(patch)}
	delete(stream.patches)
	delete(stream.patch_queue)
	delete(stream.focuses)
	terrain_heightmap_release(stream.config.gen.height_map.source)
	terrain_heightmap_keep(&stream.config, false)
	terrain_far_release(&stream.far, renderer)
	if camera := terrain_camera(renderer); camera != nil {camera.minimum_far_plane = 0}
	free(stream)
	service.draw_dirty = true
}

terrain_stream_height_ceiling :: proc(o: ^Terrain_Chunk_Gen_Options) -> f64 {
	if o.height_map.source != nil {return f64(o.max_y)}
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
		if terrain_far_commit(service, &job.far, renderer) {processed += 1}
		terrain_stream_free_job(job)
	}
}

terrain_stream_submit_jobs :: proc(service: ^Terrain, renderer: ^classes.Renderer_Object) {
	stream := service.stream
	limit := len(stream.workers) * 2 if len(stream.workers) > 0 else 1
	for stream.outstanding < limit {
		if len(stream.workers) == 0 && !terrain_frame_has_budget(service) {break}
		if !terrain_far_submit(stream, service.flat_shading, service.detailed) {break}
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
		terrain_update_patches(stream)
	}
	terrain_step_patches(stream)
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
		len(service.stream.patch_queue) -
		service.stream.patch_cursor \
	)
}

Terrain_Stream_Is_Ready :: proc(service: ^Terrain, position: datatypes.Vector3) -> bool {
	if service == nil || service.stream == nil {return false}
	x, _, z := terrain_cell_from_world(service, position)
	key := Terrain_Column_Key {
		terrain_floor_div(x, TERRAIN_CHUNK_SIZE),
		terrain_floor_div(z, TERRAIN_CHUNK_SIZE),
	}
	return key in service.stream.patches
}

Terrain_Stream_Height :: proc(service: ^Terrain, x, z: f32) -> (f32, bool) {
	if service == nil || service.stream == nil {return 0, false}
	return terrain_ground_height(service, x, z), true
}
