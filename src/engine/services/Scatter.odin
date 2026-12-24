package services

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import "core:math"
import "core:reflect"
import "core:slice"
import "core:strings"
import "core:thread"
import "core:time"

SCATTER_JOB_CELLS :: 8
SCATTER_JOB_LIMIT :: 3
SCATTER_STEP_TICKS :: 10
SCATTER_REBUILD_ITEMS :: 2500
SCATTER_REBUILD_BUDGET :: 2 * time.Millisecond

Scatter_Rules :: struct {
	gen:                    Terrain_Chunk_Gen_Options,
	version:                u64,
	seed:                   i64,
	density, clumping:      f64,
	min_height, max_height: f64,
	max_slope:              f64,
	min_scale, max_scale:   f64,
	sink:                   f64,
	align:                  bool,
	any_surface:            bool,
	surfaces:               [256]bool,
}

Scatter_Job :: struct {
	worker:  ^thread.Thread,
	rules:   Scatter_Rules,
	keys:    [SCATTER_JOB_CELLS]classes.Scatter_Cell_Key,
	results: [SCATTER_JOB_CELLS][dynamic]classes.Scatter_Placement,
	count:   int,
}

Scatter_Template :: struct {
	item:   kineffi.KineFilamentDrawItem,
	basis:  [9]f32,
	offset: [3]f64,
}

Scatter_Variant :: struct {
	near_first, near_count: int,
	far_first, far_count:   int,
}

Scatter_Draw_Key :: struct {
	far:  bool,
	cell: classes.Scatter_Cell_Key,
}

Scatter_Draw :: struct {
	stream:    u64,
	version:   u64,
	signature: u64,
	next:      u64,
	items:     [dynamic]kineffi.KineFilamentDrawItem,
	cells:     [dynamic]^classes.Scatter_Cell,
}

Scatter_Runtime :: struct {
	gen:           Terrain_Chunk_Gen_Options,
	streaming:     bool,
	rules_version: u64,
	edit_serial:   u64,
	jobs:          [dynamic]^Scatter_Job,
	templates:     [dynamic]Scatter_Template,
	variants:      [dynamic]Scatter_Variant,
	template_hash: u64,
	seen:          u64,
	eye:           datatypes.Vector3,
	pending:       bool,
	draws:         map[Scatter_Draw_Key]^Scatter_Draw,
	filament:      ^kineffi.KineFilamentContext,
	draw_version:  u64,
	visible:       int,
	physics:       ^Physics,
}

scatter_runtime :: proc(model: ^classes.ScatterModel) -> ^Scatter_Runtime {
	if model.runtime == nil {model.runtime = new(Scatter_Runtime)}
	return cast(^Scatter_Runtime)model.runtime
}

scatter_runtime_release :: proc(model: ^classes.ScatterModel) {
	runtime := cast(^Scatter_Runtime)model.runtime
	if runtime == nil {return}
	model.runtime = nil
	if runtime.physics != nil {physics_forget_scatter(runtime.physics, model.serial)}
	for job in runtime.jobs {scatter_job_destroy(job)}
	delete(runtime.jobs)
	delete(runtime.templates)
	delete(runtime.variants)
	for _, draw in runtime.draws {scatter_draw_destroy(draw)}
	delete(runtime.draws)
	free(runtime)
}

scatter_draw_destroy :: proc(draw: ^Scatter_Draw) {
	delete(draw.items)
	delete(draw.cells)
	free(draw)
}

scatter_job_destroy :: proc(job: ^Scatter_Job) {
	if job.worker != nil {
		thread.join(job.worker)
		thread.destroy(job.worker)
	}
	for result in job.results {delete(result)}
	free(job)
}

scatter_make_rules :: proc(
	model: ^classes.ScatterModel,
	gen: Terrain_Chunk_Gen_Options,
) -> Scatter_Rules {
	rules := Scatter_Rules {
		gen        = gen,
		version    = model.rules_version,
		seed       = model.seed,
		density    = model.density,
		clumping   = model.clumping,
		min_height = model.min_height,
		max_height = model.max_height,
		max_slope  = math.tan(math.to_radians(min(model.max_slope, 89.9))),
		min_scale  = min(model.min_scale, model.max_scale),
		max_scale  = max(model.min_scale, model.max_scale),
		sink       = model.sink,
		align      = model.align_to_slope,
	}
	rules.any_surface = len(strings.trim_space(model.surfaces)) == 0
	names := model.surfaces
	for name in strings.split_iterator(&names, ",") {
		material, ok := reflect.enum_from_name(enums.Material, strings.trim_space(name))
		if ok && int(material) >= 0 && int(material) < len(rules.surfaces) {
			rules.surfaces[int(material)] = true
		}
	}
	return rules
}

scatter_fill_cell :: proc(
	rules: ^Scatter_Rules,
	key: classes.Scatter_Cell_Key,
	out: ^[dynamic]classes.Scatter_Placement,
) {
	CELL :: classes.SCATTER_CELL
	wanted := rules.density * (CELL / 100) * (CELL / 100)
	if wanted <= 0 {return}
	grid := clamp(int(math.ceil(math.sqrt(wanted))), 1, 64)
	chance := f32(wanted / f64(grid * grid))
	spacing := CELL / f64(grid)
	x0, z0 := f64(key.x) * CELL, f64(key.y) * CELL
	o := &rules.gen
	for index in 0 ..< grid * grid {
		ix := int(key.x) * 64 + index % grid
		iz := int(key.y) * 64 + index / grid
		if terrain_hash(ix, 0, iz, rules.seed) >= chance {continue}
		x := x0 + (f64(index % grid) + f64(terrain_hash(ix, 1, iz, rules.seed))) * spacing
		z := z0 + (f64(index / grid) + f64(terrain_hash(ix, 2, iz, rules.seed))) * spacing
		if rules.clumping > 0 {
			patch := terrain_fbm2(f32(x) * 0.006, f32(z) * 0.006, 3, 1, rules.seed + 77)
			keep := 1 - f32(rules.clumping) * (1 - terrain_smoothstep(0.42, 0.58, patch))
			if terrain_hash(ix, 3, iz, rules.seed) >= keep {continue}
		}
		column := terrain_gen_sample_column(o, f32(x), f32(z))
		height := f64(column.height) * f64(TERRAIN_GEN_REF)
		if height < rules.min_height ||
		   height > rules.max_height ||
		   height <= f64(o.sea_level) + 0.5 {continue}
		east := terrain_gen_sample_column(o, f32(x) + TERRAIN_GEN_REF, f32(z))
		north := terrain_gen_sample_column(o, f32(x), f32(z) + TERRAIN_GEN_REF)
		column.gx, column.gz = east.height - column.height, north.height - column.height
		slope := math.sqrt(column.gx * column.gx + column.gz * column.gz)
		if f64(slope) > rules.max_slope {continue}
		if !rules.any_surface {
			material := o.sdf_material
			if !o.sdf_style {
				material = terrain_gen_material(terrain_gen_pick_biome(o, &column), 0, slope > 1.1)
			}
			if !rules.surfaces[int(material)] {continue}
		}

		up := [3]f32{0, 1, 0}
		if rules.align {
			length := 1 / math.sqrt(column.gx * column.gx + 1 + column.gz * column.gz)
			up = {-column.gx * length, length, -column.gz * length}
		}
		yaw := terrain_hash(ix, 4, iz, rules.seed) * math.TAU
		forward := [3]f32{math.cos(yaw), 0, math.sin(yaw)}
		along := forward.x * up.x + forward.y * up.y + forward.z * up.z
		right := forward - up * along
		right /= math.sqrt(right.x * right.x + right.y * right.y + right.z * right.z)
		back := [3]f32 {
			right.y * up.z - right.z * up.y,
			right.z * up.x - right.x * up.z,
			right.x * up.y - right.y * up.x,
		}
		scale := math.lerp(
			rules.min_scale,
			rules.max_scale,
			f64(terrain_hash(ix, 5, iz, rules.seed)),
		)
		scale = clamp(math.round(scale * 32) / 32, 1.0 / 32, classes.SCATTER_MAX_SCALE)
		append(
			out,
			classes.Scatter_Placement {
				id = classes.Scatter_Terrain_Id(key, index),
				position = {x, height - rules.sink * scale, z},
				rotation = {
					right.x,
					up.x,
					back.x,
					right.y,
					up.y,
					back.y,
					right.z,
					up.z,
					back.z,
				},
				scale = f32(scale),
			},
		)
	}
}

scatter_job_run :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	tracy.ZoneNC("Scatter Worker", 0xC678DD)
	job := cast(^Scatter_Job)t.data
	for key, index in job.keys[:job.count] {scatter_fill_cell(&job.rules, key, &job.results[index])}
}

scatter_terrain :: proc(model: ^classes.ScatterModel) -> ^Terrain {
	registry := model.signal_registry
	if registry == nil {return nil}
	service := DataModel_Get_Service(cast(^DataModel)registry.data_model, "Terrain")
	return cast(^Terrain)service
}

scatter_terrain_hides :: proc(terrain: ^Terrain, placement: ^classes.Scatter_Placement, sink: f64) -> bool {
	voxel := f64(terrain.voxel_size)
	x := int(math.round(placement.position.x / voxel))
	z := int(math.round(placement.position.z / voxel))
	column := Terrain_Column_Key {
		terrain_floor_div(x, TERRAIN_CHUNK_SIZE),
		terrain_floor_div(z, TERRAIN_CHUNK_SIZE),
	}
	edits, edited := terrain.stream.edits[column]
	if !edited {return false}
	ground := int(math.floor((placement.position.y + sink * f64(placement.scale)) / voxel))
	for y in ground - 1 ..= ground {
		if cell, found := edits[{x, y, z}]; found && cell.occupancy < 0.5 {return true}
	}
	cell, found := edits[{x, ground + 2, z}]
	return found && cell.occupancy >= 0.5
}

scatter_refresh_hidden :: proc(
	model: ^classes.ScatterModel,
	terrain: ^Terrain,
	cell: ^classes.Scatter_Cell,
) -> bool {
	if cell.edit_serial == terrain.stream.edit_serial {return false}
	cell.edit_serial = terrain.stream.edit_serial
	changed := false
	touched := false
	if len(terrain.stream.edits) > 0 {
		span := f64(terrain.voxel_size) * TERRAIN_CHUNK_SIZE
		x0, z0 := f64(cell.key.x) * classes.SCATTER_CELL, f64(cell.key.y) * classes.SCATTER_CELL
		scan: for cx in int(math.floor(x0 / span)) ..= int(math.floor((x0 + classes.SCATTER_CELL) / span)) {
			for cz in int(math.floor(z0 / span)) ..= int(math.floor((z0 + classes.SCATTER_CELL) / span)) {
				if ({cx, cz} in terrain.stream.edits) {touched = true; break scan}
			}
		}
	}
	for &placement in cell.terrain {
		hidden :=
			model.removed[placement.id] ||
			(touched && scatter_terrain_hides(terrain, &placement, model.sink))
		if hidden != placement.hidden {placement.hidden, changed = hidden, true}
	}
	if changed {cell.version = classes.scatter_next_serial()}
	return changed
}

scatter_commit_cell :: proc(
	model: ^classes.ScatterModel,
	terrain: ^Terrain,
	key: classes.Scatter_Cell_Key,
	placements: ^[dynamic]classes.Scatter_Placement,
) {
	cell := classes.ScatterModel_Get_Cell(model, key)
	delete(cell.terrain)
	cell.terrain = placements^
	placements^ = nil
	cell.terrain_ready = true
	cell.queued = false
	cell.edit_serial = 0
	_ = scatter_refresh_hidden(model, terrain, cell)
	cell.version = classes.scatter_next_serial()
	classes.ScatterModel_Touch(model)
}

scatter_drop_terrain :: proc(model: ^classes.ScatterModel, cell: ^classes.Scatter_Cell) {
	if len(cell.manual) == 0 {
		classes.ScatterModel_Drop_Cell(model, cell)
		return
	}
	delete(cell.terrain)
	cell.terrain = nil
	cell.terrain_ready = false
	cell.queued = false
	cell.version = classes.scatter_next_serial()
}

scatter_sync_rules :: proc(model: ^classes.ScatterModel, terrain: ^Terrain) -> bool {
	runtime := scatter_runtime(model)
	streaming := model.on_terrain && terrain != nil && terrain.stream != nil
	if streaming == runtime.streaming &&
	   (!streaming ||
			   (runtime.rules_version == model.rules_version &&
					   runtime.gen == terrain.stream.config.gen)) {return streaming}
	runtime.streaming = streaming
	runtime.rules_version = model.rules_version
	if streaming {runtime.gen = terrain.stream.config.gen}
	stale: [dynamic]^classes.Scatter_Cell
	defer delete(stale)
	for _, cell in model.cells {if cell.terrain_ready || cell.queued {append(&stale, cell)}}
	for cell in stale {scatter_drop_terrain(model, cell)}
	classes.ScatterModel_Touch(model)
	return streaming
}

scatter_fill_area :: proc(model: ^classes.ScatterModel, center: datatypes.Vector3, radius: f64) {
	terrain := scatter_terrain(model)
	if !scatter_sync_rules(model, terrain) {return}
	rules := scatter_make_rules(model, terrain.stream.config.gen)
	low := classes.Scatter_Cell_Of(center.x - radius, center.z - radius)
	high := classes.Scatter_Cell_Of(center.x + radius, center.z + radius)
	for x in low.x ..= high.x {
		for z in low.y ..= high.y {
			cell := model.cells[{x, z}]
			if cell != nil && cell.terrain_ready {
				if scatter_refresh_hidden(model, terrain, cell) {classes.ScatterModel_Touch(model)}
				continue
			}
			placements: [dynamic]classes.Scatter_Placement
			scatter_fill_cell(&rules, {x, z}, &placements)
			scatter_commit_cell(model, terrain, {x, z}, &placements)
		}
	}
}

scatter_cell_distance :: proc(key: classes.Scatter_Cell_Key, point: datatypes.Vector3) -> f64 {
	CELL :: classes.SCATTER_CELL
	x, z := f64(key.x) * CELL, f64(key.y) * CELL
	dx := max(x - point.x, 0, point.x - x - CELL)
	dz := max(z - point.z, 0, point.z - z - CELL)
	return math.sqrt(dx * dx + dz * dz)
}

scatter_model_live :: proc(model: ^classes.ScatterModel, workspace: ^classes.Object) -> bool {
	return !model.destroyed && classes.Is_Descendant_Of(&model.object, workspace)
}

Scatter_Step :: proc(workspace: ^Workspace, renderer: ^classes.Renderer_Object) {
	workspace.scatter_tick += 1
	descriptor := classes.Find_Class(workspace.signal_registry, "ScatterModel")
	if descriptor == nil || len(descriptor.instances) == 0 {return}
	tracy.ZoneNC("Scatter Step", 0xC678DD)
	camera := terrain_camera(renderer)
	focuses: [dynamic]datatypes.Vector3
	defer delete(focuses)
	stream_collect_focuses(workspace.data_model, camera, &focuses)
	for object in descriptor.instances {
		model := cast(^classes.ScatterModel)object
		if !scatter_model_live(model, &workspace.object) {continue}
		terrain := scatter_terrain(model)
		streaming := scatter_sync_rules(model, terrain)
		runtime := scatter_runtime(model)
		scatter_poll_jobs(model, terrain, streaming)
		if streaming && (workspace.scatter_tick % SCATTER_STEP_TICKS == 1 || len(runtime.jobs) == 0) {
			scatter_request_cells(model, terrain, focuses[:], camera != nil)
		}
	}
}

scatter_poll_jobs :: proc(model: ^classes.ScatterModel, terrain: ^Terrain, streaming: bool) {
	runtime := scatter_runtime(model)
	#reverse for job, index in runtime.jobs {
		if job.worker != nil && !thread.is_done(job.worker) {continue}
		current :=
			streaming && job.rules.version == model.rules_version && job.rules.gen == runtime.gen
		for key, slot in job.keys[:job.count] {
			cell := model.cells[key]
			if !current || cell == nil || cell.terrain_ready {continue}
			scatter_commit_cell(model, terrain, key, &job.results[slot])
		}
		unordered_remove(&runtime.jobs, index)
		scatter_job_destroy(job)
	}
}

scatter_request_cells :: proc(
	model: ^classes.ScatterModel,
	terrain: ^Terrain,
	focuses: []datatypes.Vector3,
	has_camera: bool,
) {
	runtime := scatter_runtime(model)
	Wanted :: struct {
		key:      classes.Scatter_Cell_Key,
		distance: f64,
	}
	reach_of :: proc(model: ^classes.ScatterModel, index: int, has_camera: bool) -> f64 {
		near := max(model.collision_distance * 1.25, 64)
		return max(model.render_distance, near) if index == 0 && has_camera else near
	}

	stale: [dynamic]^classes.Scatter_Cell
	defer delete(stale)
	changed := false
	for key, cell in model.cells {
		if !cell.terrain_ready {continue}
		keep := false
		for focus, index in focuses {
			if scatter_cell_distance(key, focus) <=
			   reach_of(model, index, has_camera) + classes.SCATTER_CELL * 2 {keep = true; break}
		}
		if !keep {
			append(&stale, cell)
		} else if scatter_refresh_hidden(model, terrain, cell) {changed = true}
	}
	for cell in stale {scatter_drop_terrain(model, cell)}
	if changed || len(stale) > 0 {classes.ScatterModel_Touch(model)}
	if len(runtime.jobs) >= SCATTER_JOB_LIMIT {return}

	wanted: [dynamic]Wanted
	defer delete(wanted)
	for focus, index in focuses {
		reach := reach_of(model, index, has_camera)
		low := classes.Scatter_Cell_Of(focus.x - reach, focus.z - reach)
		high := classes.Scatter_Cell_Of(focus.x + reach, focus.z + reach)
		for x in low.x ..= high.x {
			for z in low.y ..= high.y {
				key := classes.Scatter_Cell_Key{x, z}
				distance := scatter_cell_distance(key, focus)
				if distance > reach {continue}
				if cell := model.cells[key];
				   cell != nil && (cell.terrain_ready || cell.queued) {continue}
				append(&wanted, Wanted{key, distance})
			}
		}
	}
	if len(wanted) == 0 {return}
	slice.sort_by(wanted[:], proc(a, b: Wanted) -> bool {return a.distance < b.distance})
	rules := scatter_make_rules(model, terrain.stream.config.gen)
	next := 0
	for next < len(wanted) && len(runtime.jobs) < SCATTER_JOB_LIMIT {
		job := new(Scatter_Job)
		job.rules = rules
		for next < len(wanted) && job.count < SCATTER_JOB_CELLS {
			cell := classes.ScatterModel_Get_Cell(model, wanted[next].key)
			next += 1
			if cell.queued {continue}
			cell.queued = true
			job.keys[job.count] = cell.key
			job.count += 1
		}
		if job.count == 0 {free(job); break}
		if thread.IS_SUPPORTED {job.worker = thread.create(scatter_job_run)}
		if job.worker == nil {
			for key, index in job.keys[:job.count] {
				scatter_fill_cell(&job.rules, key, &job.results[index])
			}
			append(&runtime.jobs, job)
			break
		}
		job.worker.data = job
		append(&runtime.jobs, job)
		thread.start(job.worker)
	}
}

scatter_build_templates :: proc(
	workspace: ^Workspace,
	model: ^classes.ScatterModel,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) -> u64 {
	runtime := scatter_runtime(model)
	clear(&runtime.templates)
	clear(&runtime.variants)
	near, far: [dynamic]^classes.Part
	defer delete(near)
	defer delete(far)
	hash := WORKSPACE_HASH_SEED
	for child in model.children {
		if !classes.ScatterModel_Is_Template(child) {continue}
		clear(&near)
		clear(&far)
		classes.ScatterModel_Collect_Parts(child, &near, &far)
		low, high := classes.ScatterModel_Part_Bounds(near[:])
		origin := [3]f64{(low.x + high.x) * 0.5, low.y, (low.z + high.z) * 0.5}
		variant: Scatter_Variant
		for list, level in ([2][]^classes.Part{near[:], far[:]}) {
			first := len(runtime.templates)
			for part in list {
				clear(&workspace.scratch_surfaces)
				entry := workspace_build_part(
					workspace,
					part,
					workspace_render_kind(&part.object) == .MeshPart,
					renderer,
					params,
					&workspace.scratch_surfaces,
				)
				if !entry.has_item || entry.item.mesh == nil {continue}
				hash = workspace_hash_u64(hash, entry.hash)
				t := entry.item.transform
				append(
					&runtime.templates,
					Scatter_Template {
						item = entry.item,
						basis = {t[0], t[1], t[2], t[4], t[5], t[6], t[8], t[9], t[10]},
						offset = entry.item.worldPosition - origin,
					},
				)
			}
			count := len(runtime.templates) - first
			if level == 0 {
				variant.near_first, variant.near_count = first, count
			} else {
				variant.far_first, variant.far_count = first, count
			}
		}
		for axis in origin {hash = workspace_hash_f64(hash, axis)}
		if len(far) == 0 {
			variant.far_first, variant.far_count = variant.near_first, variant.near_count
		}
		hash = workspace_hash_u64(hash, u64(variant.near_count) << 32 | u64(variant.far_count))
		append(&runtime.variants, variant)
	}
	clear(&workspace.scratch_surfaces)
	return hash
}

scatter_append_items :: proc(
	runtime: ^Scatter_Runtime,
	placement: ^classes.Scatter_Placement,
	far, shadows: bool,
	items: ^[dynamic]kineffi.KineFilamentDrawItem,
) {
	if placement.hidden || len(runtime.variants) == 0 {return}
	variant := runtime.variants[classes.ScatterModel_Variant_Of(placement, len(runtime.variants))]
	first, count := variant.near_first, variant.near_count
	if far {first, count = variant.far_first, variant.far_count}
	r, s := placement.rotation, placement.scale
	for &template in runtime.templates[first:first + count] {
		item := template.item
		b, o := template.basis, template.offset
		for row in 0 ..< 3 {
			x, y, z := r[row * 3], r[row * 3 + 1], r[row * 3 + 2]
			for col in 0 ..< 3 {
				item.transform[row * 4 + col] = (x * b[col] + y * b[3 + col] + z * b[6 + col]) * s
			}
			item.worldPosition[row] =
				placement.position[row] +
				(f64(x) * o.x + f64(y) * o.y + f64(z) * o.z) * f64(s)
			item.transform[row * 4 + 3] = f32(item.worldPosition[row])
		}
		if !shadows {item.flags &~= u32(kineffi.KINE_FILAMENT_DRAW_CAST_SHADOWS)}
		append(items, item)
	}
}

scatter_hide_draws :: proc(runtime: ^Scatter_Runtime, filament: ^kineffi.KineFilamentContext) {
	for _, draw in runtime.draws {
		if filament != nil && draw.version != 0 {
			kineffi.Kine_Filament_DrawMeshListVersioned(filament, nil, 0, draw.stream, max(u64))
		}
		scatter_draw_destroy(draw)
	}
	clear(&runtime.draws)
	runtime.visible = 0
	runtime.seen = 0
}

scatter_select_draws :: proc(
	model: ^classes.ScatterModel,
	filament: ^kineffi.KineFilamentContext,
	eye: datatypes.Vector3,
) {
	tracy.ZoneNC("Scatter Select", 0xB48EAD)
	runtime := scatter_runtime(model)
	runtime.eye = eye
	runtime.seen = model.content_version
	for _, draw in runtime.draws {
		draw.next = 0
		clear(&draw.cells)
	}
	for key, cell in model.cells {
		if len(cell.manual) == 0 && len(cell.terrain) == 0 {continue}
		distance := scatter_cell_distance(key, eye)
		if distance > model.render_distance {continue}
		far := distance > model.far_distance
		draw_key := Scatter_Draw_Key{far, key}
		if far {draw_key.cell = {key.x >> 1, key.y >> 1}}
		draw := runtime.draws[draw_key]
		if draw == nil {
			draw = new(Scatter_Draw)
			stream := workspace_hash_u64(WORKSPACE_STREAM_ID ~ 0x5343415454455221, model.serial)
			stream = workspace_hash_u64(stream, u64(u32(draw_key.cell.x)))
			stream = workspace_hash_u64(stream, u64(u32(draw_key.cell.y)))
			draw.stream = workspace_hash_u64(stream, 2 if far else 1) | 1
			runtime.draws[draw_key] = draw
		}
		part := workspace_hash_u64(WORKSPACE_HASH_SEED, u64(u32(key.x)) << 32 | u64(u32(key.y)))
		part = workspace_hash_u64(part, cell.version)
		part = workspace_hash_u64(part, 1 if distance <= model.shadow_distance else 0)
		draw.next += part
		append(&draw.cells, cell)
	}

	started := time.tick_now()
	rebuilt := 0
	runtime.pending = false
	rebuild: for pass in 0 ..< 2 {
		for key, draw in runtime.draws {
			if key.far != (pass == 1) || len(draw.cells) == 0 {continue}
			signature := workspace_hash_u64(draw.next, runtime.template_hash)
			if draw.version != 0 && draw.signature == signature {continue}
			if rebuilt >= SCATTER_REBUILD_ITEMS ||
			   time.tick_since(started) > SCATTER_REBUILD_BUDGET {
				runtime.pending = true
				break rebuild
			}
			clear(&draw.items)
			for cell in draw.cells {
				shadows := scatter_cell_distance(cell.key, eye) <= model.shadow_distance
				for &placement in cell.manual {
					scatter_append_items(runtime, &placement, key.far, shadows, &draw.items)
				}
				for &placement in cell.terrain {
					scatter_append_items(runtime, &placement, key.far, shadows, &draw.items)
				}
			}
			rebuilt += len(draw.items)
			draw.signature = signature
			runtime.draw_version += 1
			draw.version = runtime.draw_version
		}
	}
	if !runtime.pending {
		empty: [dynamic]Scatter_Draw_Key
		defer delete(empty)
		for key, draw in runtime.draws {if len(draw.cells) == 0 {append(&empty, key)}}
		for key in empty {
			draw := runtime.draws[key]
			kineffi.Kine_Filament_DrawMeshListVersioned(filament, nil, 0, draw.stream, max(u64))
			scatter_draw_destroy(draw)
			delete_key(&runtime.draws, key)
		}
	}
	runtime.visible = 0
	for _, draw in runtime.draws {runtime.visible += len(draw.items)}
}

Scatter_Render :: proc(
	workspace: ^Workspace,
	renderer: ^classes.Renderer_Object,
	params: ^Workspace_Draw_Params,
) {
	descriptor := classes.Find_Class(workspace.signal_registry, "ScatterModel")
	if descriptor == nil || len(descriptor.instances) == 0 {return}
	tracy.ZoneNC("Scatter Render", 0xB48EAD)
	filament := renderer.Filament
	for object in descriptor.instances {
		model := cast(^classes.ScatterModel)object
		runtime := scatter_runtime(model)
		if runtime.filament != filament {
			scatter_hide_draws(runtime, nil)
			runtime.filament = filament
		}
		if !scatter_model_live(model, &workspace.object) || len(model.cells) == 0 {
			scatter_hide_draws(runtime, filament)
			continue
		}
		hash := scatter_build_templates(workspace, model, renderer, params)
		if hash != runtime.template_hash {
			scatter_hide_draws(runtime, filament)
			runtime.template_hash = hash
		}
		if runtime.pending ||
		   runtime.seen != model.content_version ||
		   workspace_distance_squared(runtime.eye, params.eye) > 64 {
			scatter_select_draws(model, filament, params.eye)
		}
		for _, draw in runtime.draws {
			if draw.version == 0 {continue}
			kineffi.Kine_Filament_DrawMeshListVersioned(
				filament,
				raw_data(draw.items),
				u32(len(draw.items)),
				draw.stream,
				draw.version,
			)
		}
	}
}

Scatter_Draw_Item_Count :: proc(model: ^classes.ScatterModel) -> int {
	return scatter_runtime(model).visible
}
