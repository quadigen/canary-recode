package services

// wire:service

import "core:fmt"
import "core:math"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

PathFindingService2D_Class := classes.Class_Info {
	name   = "PathfindingService2D",
	parent = &Service_Class,
}

NavigationPath2D_Class := classes.Class_Info {
	name   = "NavigationPath2D",
	parent = &classes.Instance_Class,
}

Pathfinding2D_Obstacle :: struct {
	center:  [2]f32,
	size:    [2]f32,
	angle:   f32,
	radius:  f32,
	is_ball: bool,
	min:     [2]f32,
	max:     [2]f32,
}

PathFindingService2D :: struct {
	using service:     Service,
	obstacles:         [dynamic]Pathfinding2D_Obstacle,
	built:             bool,
	built_fingerprint: u64,
}

NavigationPath2D_Waypoint :: struct {
	position: datatypes.Vector2,
	action:   enums.PathWaypointAction,
	label:    string,
	on_mesh:  bool,
}

NavigationPath2D :: struct {
	using object:       classes.Object,
	agent_radius:       f32,
	agent_height:       f32,
	agent_can_jump:     bool,
	agent_can_climb:    bool,
	waypoint_spacing:   f32,
	status:             enums.PathStatus,
	waypoints:          [dynamic]NavigationPath2D_Waypoint,
	blocked_signal:     ^signals.Signal,
	unblocked_signal:   ^signals.Signal,
	occlusion_reported: bool,
	blocked_index:      int,
}

Pathfinding2D_Grid :: struct {
	min:     [2]f32,
	max:     [2]f32,
	cell:    f32,
	cols:    int,
	rows:    int,
	blocked: []bool,
}

Pathfinding2D_Open_Entry :: struct {
	cell: int,
	f:    f32,
	h:    f32,
}

PATHFINDING2D_DEFAULT_AGENT_RADIUS :: f32(8)
PATHFINDING2D_DEFAULT_AGENT_HEIGHT :: f32(5)
PATHFINDING2D_DEFAULT_AGENT_CAN_JUMP :: bool(true)
PATHFINDING2D_DEFAULT_AGENT_CAN_CLIMB :: bool(false)
PATHFINDING2D_DEFAULT_WAYPOINT_SPACING :: f32(16)
PATHFINDING2D_MAX_DISTANCE_LIMIT :: f64(512)
PATHFINDING2D_CELL_BUDGET :: f64(512 * 512)
PATHFINDING2D_MIN_CELL_SIZE :: f32(2)

pf2d_finite :: proc(value: f32) -> bool {
	return !math.is_nan(value) && !math.is_inf(value)
}

pf2d_finite2 :: proc(value: [2]f32) -> bool {
	return pf2d_finite(value[0]) && pf2d_finite(value[1])
}

pf2d_to2 :: proc(value: datatypes.Vector2) -> [2]f32 {
	return {value.X, value.Y}
}

pf2d_to_vector2 :: proc(value: [2]f32) -> datatypes.Vector2 {
	return {value[0], value[1]}
}

pf2d_obstacle_aabb :: proc(
	center, size: [2]f32,
	angle, radius: f32,
	is_ball: bool,
) -> (
	bounds_min, bounds_max: [2]f32,
) {
	if is_ball {
		r := radius
		return center - {r, r}, center + {r, r}
	}
	bounds_min = {max(f32), max(f32)}
	bounds_max = {min(f32), min(f32)}
	half := size * 0.5
	corners := [4][2]f32 {
		{-half[0], -half[1]},
		{half[0], -half[1]},
		{half[0], half[1]},
		{-half[0], half[1]},
	}
	for corner in corners {
		world := center + classes.world2d_rotate(corner, angle)
		bounds_min[0] = min(bounds_min[0], world[0])
		bounds_min[1] = min(bounds_min[1], world[1])
		bounds_max[0] = max(bounds_max[0], world[0])
		bounds_max[1] = max(bounds_max[1], world[1])
	}
	return
}

pf2d_part_obstacle :: proc(
	part: ^classes.Part2D,
	ctx: ^classes.Class_Step_Context,
) -> (
	Pathfinding2D_Obstacle,
	bool,
) {
	if part == nil || part.destroyed {return {}, false}
	if !part.can_collide || !part.can_query {return {}, false}
	if classes.Is_A_Class(&part.object, &classes.CharacterController2D_Class) {return {}, false}
	if pathfinding_navigation_excluded(&part.object) {return {}, false}
	center, size, angle := classes.Part2D_Resolve_Transform(part, ctx)
	size = {abs(size[0]), abs(size[1])}
	if !pf2d_finite2(center) || !pf2d_finite2(size) || !pf2d_finite(angle) {return {}, false}
	if size[0] <= 0 || size[1] <= 0 {return {}, false}
	radius: f32
	if part.is_ball {radius = min(size[0], size[1]) * 0.5}
	aabb_min, aabb_max := pf2d_obstacle_aabb(center, size, angle, radius, part.is_ball)
	return {
			center = center,
			size = size,
			angle = angle,
			radius = radius,
			is_ball = part.is_ball,
			min = aabb_min,
			max = aabb_max,
		},
		true
}

pf2d_collect_obstacles :: proc(
	object: ^classes.Object,
	ctx: ^classes.Class_Step_Context,
	obstacles: ^[dynamic]Pathfinding2D_Obstacle,
) {
	if object == nil {return}
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if classes.Is_A_Class(child, &classes.World2D_Class) &&
		   !(cast(^classes.World2D)child).enabled {continue}
		if classes.Is_A_Class(child, &classes.ScreenGui_Class) ||
		   classes.Is_A_Class(child, &classes.SurfaceGui_Class) {continue}
		if classes.Is_A_Class(child, &classes.Part2D_Class) {
			if obstacle, ok := pf2d_part_obstacle(cast(^classes.Part2D)child, ctx); ok {
				append(obstacles, obstacle)
			}
		}
		pf2d_collect_obstacles(child, ctx, obstacles)
	}
}

pf2d_hash_obstacles :: proc(
	obstacles: []Pathfinding2D_Obstacle,
	viewport_width, viewport_height: i32,
) -> u64 {
	hash := Pathfinding_Hash {
		state = PATHFINDING_FNV_OFFSET,
	}
	width := viewport_width
	height := viewport_height
	pathfinding_hash_raw(&hash, &width)
	pathfinding_hash_raw(&hash, &height)
	for obstacle in obstacles {
		pathfinding_hash_f32(&hash, obstacle.center[0])
		pathfinding_hash_f32(&hash, obstacle.center[1])
		pathfinding_hash_f32(&hash, obstacle.size[0])
		pathfinding_hash_f32(&hash, obstacle.size[1])
		pathfinding_hash_f32(&hash, obstacle.angle)
		pathfinding_hash_bool(&hash, obstacle.is_ball)
	}
	return hash.state
}

pf2d_ensure_obstacles :: proc(service: ^PathFindingService2D) -> bool {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {
		return false
	}
	registry := service.data_model.registry
	workspace := Ensure_Service(registry, "Workspace")
	world2d := Ensure_Service(registry, "Workspace2D")
	if workspace == nil && world2d == nil {return false}
	viewport_width: i32 = 1280
	viewport_height: i32 = 720
	if world2d != nil {
		ws := cast(^Workspace2D)world2d
		if ws.width > 0 {viewport_width = ws.width}
		if ws.height > 0 {viewport_height = ws.height}
	}
	ctx := classes.Class_Step_Context {
		viewport_width  = viewport_width,
		viewport_height = viewport_height,
	}
	collected := make([dynamic]Pathfinding2D_Obstacle, 0, 64)
	if workspace != nil {pf2d_collect_obstacles(workspace, &ctx, &collected)}
	if world2d != nil {pf2d_collect_obstacles(world2d, &ctx, &collected)}
	fingerprint := pf2d_hash_obstacles(collected[:], viewport_width, viewport_height)
	if service.built && fingerprint == service.built_fingerprint {
		delete(collected)
		return true
	}
	delete(service.obstacles)
	service.obstacles = collected
	service.built_fingerprint = fingerprint
	service.built = true
	return true
}

pf2d_point_obstacle_distance :: proc(point: [2]f32, obstacle: ^Pathfinding2D_Obstacle) -> f32 {
	if obstacle.is_ball {
		delta := point - obstacle.center
		distance := math.sqrt(delta[0] * delta[0] + delta[1] * delta[1])
		return max(distance - obstacle.radius, 0)
	}
	local := classes.world2d_rotate(point - obstacle.center, -obstacle.angle)
	half := obstacle.size * 0.5
	dx := max(abs(local[0]) - half[0], 0)
	dy := max(abs(local[1]) - half[1], 0)
	return math.sqrt(dx * dx + dy * dy)
}

pf2d_point_blocked :: proc(
	point: [2]f32,
	obstacles: []Pathfinding2D_Obstacle,
	radius: f32,
) -> bool {
	for &obstacle in obstacles {
		if point[0] < obstacle.min[0] - radius ||
		   point[0] > obstacle.max[0] + radius ||
		   point[1] < obstacle.min[1] - radius ||
		   point[1] > obstacle.max[1] + radius {continue}
		if pf2d_point_obstacle_distance(point, &obstacle) < radius {return true}
	}
	return false
}

pf2d_point_segment_distance :: proc(point, a, b: [2]f32) -> f32 {
	segment := b - a
	length2 := segment[0] * segment[0] + segment[1] * segment[1]
	t: f32 = 0
	if length2 > 0 {
		t = clamp(
			((point[0] - a[0]) * segment[0] + (point[1] - a[1]) * segment[1]) / length2,
			0,
			1,
		)
	}
	closest := a + segment * t
	delta := point - closest
	return math.sqrt(delta[0] * delta[0] + delta[1] * delta[1])
}

pf2d_cross :: proc(a, b, c: [2]f32) -> f32 {
	return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
}

pf2d_on_segment :: proc(a, b, p: [2]f32) -> bool {
	return(
		p[0] >= min(a[0], b[0]) &&
		p[0] <= max(a[0], b[0]) &&
		p[1] >= min(a[1], b[1]) &&
		p[1] <= max(a[1], b[1]) \
	)
}

pf2d_segments_intersect :: proc(a, b, c, d: [2]f32) -> bool {
	d1 := pf2d_cross(c, d, a)
	d2 := pf2d_cross(c, d, b)
	d3 := pf2d_cross(a, b, c)
	d4 := pf2d_cross(a, b, d)
	if ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) &&
	   ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0)) {return true}
	if d1 == 0 && pf2d_on_segment(c, d, a) {return true}
	if d2 == 0 && pf2d_on_segment(c, d, b) {return true}
	if d3 == 0 && pf2d_on_segment(a, b, c) {return true}
	if d4 == 0 && pf2d_on_segment(a, b, d) {return true}
	return false
}

pf2d_segment_segment_distance :: proc(a, b, c, d: [2]f32) -> f32 {
	if pf2d_segments_intersect(a, b, c, d) {return 0}
	return min(
		min(pf2d_point_segment_distance(a, c, d), pf2d_point_segment_distance(b, c, d)),
		min(pf2d_point_segment_distance(c, a, b), pf2d_point_segment_distance(d, a, b)),
	)
}

pf2d_segment_intersects_box :: proc(a, b, box_min, box_max: [2]f32) -> bool {
	tmin: f32 = 0
	tmax: f32 = 1
	for axis in 0 ..< 2 {
		direction := b[axis] - a[axis]
		if abs(direction) < 1e-12 {
			if a[axis] < box_min[axis] || a[axis] > box_max[axis] {return false}
			continue
		}
		t1 := (box_min[axis] - a[axis]) / direction
		t2 := (box_max[axis] - a[axis]) / direction
		if t1 > t2 {
			tmp := t1
			t1 = t2
			t2 = tmp
		}
		tmin = max(tmin, t1)
		tmax = min(tmax, t2)
		if tmax < tmin {return false}
	}
	return true
}

pf2d_segment_obstacle_distance :: proc(a, b: [2]f32, obstacle: ^Pathfinding2D_Obstacle) -> f32 {
	if obstacle.is_ball {
		return max(pf2d_point_segment_distance(obstacle.center, a, b) - obstacle.radius, 0)
	}
	half := obstacle.size * 0.5
	local_a := classes.world2d_rotate(a - obstacle.center, -obstacle.angle)
	local_b := classes.world2d_rotate(b - obstacle.center, -obstacle.angle)
	box_min := [2]f32{-half[0], -half[1]}
	box_max := [2]f32{half[0], half[1]}
	if pf2d_segment_intersects_box(local_a, local_b, box_min, box_max) {return 0}
	corners := [4][2]f32 {
		{-half[0], -half[1]},
		{half[0], -half[1]},
		{half[0], half[1]},
		{-half[0], half[1]},
	}
	distance := max(f32)
	for index in 0 ..< 4 {
		distance = min(
			distance,
			pf2d_segment_segment_distance(
				local_a,
				local_b,
				corners[index],
				corners[(index + 1) % 4],
			),
		)
	}
	return distance
}

pf2d_segment_blocked :: proc(
	a, b: [2]f32,
	obstacles: []Pathfinding2D_Obstacle,
	radius: f32,
) -> bool {
	segment_min := [2]f32{min(a[0], b[0]), min(a[1], b[1])}
	segment_max := [2]f32{max(a[0], b[0]), max(a[1], b[1])}
	for &obstacle in obstacles {
		if segment_max[0] < obstacle.min[0] - radius ||
		   segment_min[0] > obstacle.max[0] + radius ||
		   segment_max[1] < obstacle.min[1] - radius ||
		   segment_min[1] > obstacle.max[1] + radius {continue}
		if pf2d_segment_obstacle_distance(a, b, &obstacle) < radius {return true}
	}
	return false
}

pf2d_cell_center :: proc(grid: ^Pathfinding2D_Grid, x, y: int) -> [2]f32 {
	return {grid.min[0] + (f32(x) + 0.5) * grid.cell, grid.min[1] + (f32(y) + 0.5) * grid.cell}
}

pf2d_build_grid :: proc(
	service: ^PathFindingService2D,
	radius: f32,
	start, finish: [2]f32,
) -> (
	Pathfinding2D_Grid,
	bool,
) {
	grid: Pathfinding2D_Grid
	cell := max(radius * 0.5, PATHFINDING2D_MIN_CELL_SIZE)
	margin := radius + cell * 2
	grid.min = {min(start[0], finish[0]) - margin, min(start[1], finish[1]) - margin}
	grid.max = {max(start[0], finish[0]) + margin, max(start[1], finish[1]) + margin}
	for _ in 0 ..= len(service.obstacles) {
		changed := false
		for obstacle in service.obstacles {
			if obstacle.max[0] < grid.min[0] ||
			   obstacle.min[0] > grid.max[0] ||
			   obstacle.max[1] < grid.min[1] ||
			   obstacle.min[1] > grid.max[1] {continue}
			expanded_min := obstacle.min - {margin, margin}
			expanded_max := obstacle.max + {margin, margin}
			if expanded_min[0] < grid.min[0] {grid.min[0] = expanded_min[0]; changed = true}
			if expanded_min[1] < grid.min[1] {grid.min[1] = expanded_min[1]; changed = true}
			if expanded_max[0] > grid.max[0] {grid.max[0] = expanded_max[0]; changed = true}
			if expanded_max[1] > grid.max[1] {grid.max[1] = expanded_max[1]; changed = true}
		}
		if !changed {break}
	}
	width := grid.max[0] - grid.min[0]
	height := grid.max[1] - grid.min[1]
	if width <= 0 || height <= 0 {return {}, false}
	budget_cell := f32(math.sqrt(f64(width) * f64(height) / PATHFINDING2D_CELL_BUDGET))
	if budget_cell > cell {cell = budget_cell}
	grid.cell = cell
	grid.cols = max(int(math.ceil(f64(width) / f64(cell))), 1)
	grid.rows = max(int(math.ceil(f64(height) / f64(cell))), 1)
	grid.blocked = make([]bool, grid.cols * grid.rows)
	for &obstacle in service.obstacles {
		x0 := int(math.floor(f64(obstacle.min[0] - radius - grid.min[0]) / f64(cell)))
		x1 := int(math.floor(f64(obstacle.max[0] + radius - grid.min[0]) / f64(cell)))
		y0 := int(math.floor(f64(obstacle.min[1] - radius - grid.min[1]) / f64(cell)))
		y1 := int(math.floor(f64(obstacle.max[1] + radius - grid.min[1]) / f64(cell)))
		x0 = clamp(x0, 0, grid.cols - 1)
		x1 = clamp(x1, 0, grid.cols - 1)
		y0 = clamp(y0, 0, grid.rows - 1)
		y1 = clamp(y1, 0, grid.rows - 1)
		if obstacle.max[0] + radius < grid.min[0] ||
		   obstacle.min[0] - radius > grid.max[0] ||
		   obstacle.max[1] + radius < grid.min[1] ||
		   obstacle.min[1] - radius > grid.max[1] {continue}
		for y in y0 ..= y1 {
			for x in x0 ..= x1 {
				index := y * grid.cols + x
				if grid.blocked[index] {continue}
				center := pf2d_cell_center(&grid, x, y)
				if pf2d_point_obstacle_distance(center, &obstacle) < radius {
					grid.blocked[index] = true
				}
			}
		}
	}
	return grid, true
}

pf2d_snap_cell :: proc(grid: ^Pathfinding2D_Grid, point: [2]f32, radius: f32) -> (int, bool) {
	best := -1
	best_distance := max(f32)
	for y in 0 ..< grid.rows {
		for x in 0 ..< grid.cols {
			index := y * grid.cols + x
			if grid.blocked[index] {continue}
			center := pf2d_cell_center(grid, x, y)
			delta := center - point
			distance := delta[0] * delta[0] + delta[1] * delta[1]
			if distance < best_distance {
				best_distance = distance
				best = index
			}
		}
	}
	if best < 0 {return -1, false}
	limit := max(radius * 2, grid.cell * 2)
	if math.sqrt(best_distance) > limit {return -1, false}
	return best, true
}

pf2d_heap_less :: proc(a, b: Pathfinding2D_Open_Entry) -> bool {
	if a.f != b.f {return a.f < b.f}
	return a.h < b.h
}

pf2d_heap_push :: proc(heap: ^[dynamic]Pathfinding2D_Open_Entry, entry: Pathfinding2D_Open_Entry) {
	append(heap, entry)
	index := len(heap^) - 1
	for index > 0 {
		parent := (index - 1) / 2
		if !pf2d_heap_less(heap^[index], heap^[parent]) {break}
		tmp := heap^[index]
		heap^[index] = heap^[parent]
		heap^[parent] = tmp
		index = parent
	}
}

pf2d_heap_pop :: proc(heap: ^[dynamic]Pathfinding2D_Open_Entry) -> Pathfinding2D_Open_Entry {
	top := heap^[0]
	last := heap^[len(heap^) - 1]
	ordered_remove(heap, len(heap^) - 1)
	if len(heap^) == 0 {return top}
	heap^[0] = last
	index := 0
	for {
		left := index * 2 + 1
		right := left + 1
		smallest := index
		if left < len(heap^) && pf2d_heap_less(heap^[left], heap^[smallest]) {smallest = left}
		if right < len(heap^) && pf2d_heap_less(heap^[right], heap^[smallest]) {smallest = right}
		if smallest == index {break}
		tmp := heap^[index]
		heap^[index] = heap^[smallest]
		heap^[smallest] = tmp
		index = smallest
	}
	return top
}

pf2d_heuristic :: proc(a, b: int, cols: int) -> f32 {
	ax := a % cols
	ay := a / cols
	bx := b % cols
	by := b / cols
	dx := abs(ax - bx)
	dy := abs(ay - by)
	return f32(dx + dy) + (1.41421356237 - 2) * f32(min(dx, dy))
}

pf2d_astar :: proc(grid: ^Pathfinding2D_Grid, start, goal: int) -> [dynamic][2]f32 {
	points := make([dynamic][2]f32, 0, 64)
	count := grid.cols * grid.rows
	g_score := make([]f32, count)
	defer delete(g_score)
	came_from := make([]i32, count)
	defer delete(came_from)
	closed := make([]bool, count)
	defer delete(closed)
	for index in 0 ..< count {
		g_score[index] = max(f32)
		came_from[index] = -1
	}
	open := make([dynamic]Pathfinding2D_Open_Entry, 0, 256)
	defer delete(open)
	g_score[start] = 0
	start_h := pf2d_heuristic(start, goal, grid.cols)
	pf2d_heap_push(&open, {cell = start, f = start_h, h = start_h})
	offsets := [8][2]int{{1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}}
	found := false
	for len(open) > 0 {
		entry := pf2d_heap_pop(&open)
		if closed[entry.cell] {continue}
		closed[entry.cell] = true
		if entry.cell == goal {
			found = true
			break
		}
		x := entry.cell % grid.cols
		y := entry.cell / grid.cols
		for offset in offsets {
			nx := x + offset[0]
			ny := y + offset[1]
			if nx < 0 || nx >= grid.cols || ny < 0 || ny >= grid.rows {continue}
			neighbor := ny * grid.cols + nx
			if grid.blocked[neighbor] {continue}
			diagonal := offset[0] != 0 && offset[1] != 0
			if diagonal {
				if grid.blocked[y * grid.cols + nx] || grid.blocked[ny * grid.cols + x] {continue}
			}
			cost: f32 = diagonal ? 1.41421356237 : 1
			tentative := g_score[entry.cell] + cost
			if tentative >= g_score[neighbor] {continue}
			g_score[neighbor] = tentative
			came_from[neighbor] = i32(entry.cell)
			h := pf2d_heuristic(neighbor, goal, grid.cols)
			pf2d_heap_push(&open, {cell = neighbor, f = tentative + h, h = h})
		}
	}
	if !found && goal != start {return points}
	cells := make([dynamic]int, 0, 64)
	defer delete(cells)
	current := goal
	for {
		append(&cells, current)
		if current == start {break}
		next := int(came_from[current])
		if next < 0 {
			clear(&points)
			return points
		}
		current = next
	}
	for index := len(cells) - 1; index >= 0; index -= 1 {
		cell := cells[index]
		append(&points, pf2d_cell_center(grid, cell % grid.cols, cell / grid.cols))
	}
	return points
}

pf2d_smooth_path :: proc(
	points: [][2]f32,
	obstacles: []Pathfinding2D_Obstacle,
	radius: f32,
) -> [dynamic][2]f32 {
	smoothed := make([dynamic][2]f32, 0, len(points))
	if len(points) == 0 {return smoothed}
	append(&smoothed, points[0])
	anchor := 0
	for anchor < len(points) - 1 {
		next := anchor + 1
		for candidate := len(points) - 1; candidate > anchor + 1; candidate -= 1 {
			if !pf2d_segment_blocked(points[anchor], points[candidate], obstacles, radius) {
				next = candidate
				break
			}
		}
		append(&smoothed, points[next])
		anchor = next
	}
	return smoothed
}

pf2d_clear_waypoints :: proc(path: ^NavigationPath2D) {
	for waypoint in path.waypoints {
		delete(waypoint.label)
	}
	delete(path.waypoints)
	path.waypoints = nil
}

pf2d_service_for_path :: proc(path: ^NavigationPath2D) -> ^PathFindingService2D {
	if path == nil || path.signal_registry == nil {return nil}
	registry := find_pathfinding_service(path.signal_registry)
	if registry == nil {return nil}
	descriptor := Find_Service(registry, "PathfindingService2D")
	if descriptor == nil || descriptor.object == nil {return nil}
	return cast(^PathFindingService2D)descriptor.object
}

pf2d_compute :: proc(
	path: ^NavigationPath2D,
	start_value, finish_value: datatypes.Vector2,
) -> bool {
	pf2d_clear_waypoints(path)
	path.occlusion_reported = false
	path.blocked_index = -1
	service := pf2d_service_for_path(path)
	if service == nil {
		path.status = .NoPath
		return false
	}
	if !pf2d_finite(start_value.X) || !pf2d_finite(start_value.Y) {
		path.status = .FailStartNotEmpty
		return false
	}
	if !pf2d_finite(finish_value.X) || !pf2d_finite(finish_value.Y) {
		path.status = .FailFinishNotEmpty
		return false
	}
	if !pf2d_ensure_obstacles(service) {
		path.status = .NoPath
		return false
	}
	start := pf2d_to2(start_value)
	finish := pf2d_to2(finish_value)
	grid, grid_ok := pf2d_build_grid(service, path.agent_radius, start, finish)
	if !grid_ok {
		path.status = .NoPath
		return false
	}
	defer delete(grid.blocked)
	start_cell, start_ok := pf2d_snap_cell(&grid, start, path.agent_radius)
	if !start_ok {
		path.status = .FailStartNotEmpty
		return false
	}
	finish_cell, finish_ok := pf2d_snap_cell(&grid, finish, path.agent_radius)
	if !finish_ok {
		path.status = .FailFinishNotEmpty
		return false
	}
	points := pf2d_astar(&grid, start_cell, finish_cell)
	defer delete(points)
	if len(points) == 0 {
		path.status = .NoPath
		return false
	}
	points[0] = start
	if len(points) > 1 {points[len(points) - 1] = finish}
	smoothed := pf2d_smooth_path(points[:], service.obstacles[:], path.agent_radius)
	defer delete(smoothed)
	spacing := path.waypoint_spacing
	if spacing < 1 {spacing = 1}
	previous := start
	append(
		&path.waypoints,
		NavigationPath2D_Waypoint{position = start_value, action = .Walk, on_mesh = true},
	)
	for index in 1 ..< len(smoothed) {
		target := smoothed[index]
		is_finish := index == len(smoothed) - 1
		if is_finish {target = finish}
		leg := target - previous
		leg_length := math.sqrt(leg[0] * leg[0] + leg[1] * leg[1])
		if leg_length <= 0.0001 {continue}
		direction := leg / leg_length
		travelled: f32 = 0
		for leg_length - travelled > spacing {
			travelled += spacing
			point := previous + direction * travelled
			append(
				&path.waypoints,
				NavigationPath2D_Waypoint{position = pf2d_to_vector2(point), action = .Walk},
			)
		}
		remaining := target - (previous + direction * travelled)
		remaining_length := math.sqrt(remaining[0] * remaining[0] + remaining[1] * remaining[1])
		if remaining_length > 0.0001 {
			append(
				&path.waypoints,
				NavigationPath2D_Waypoint {
					position = pf2d_to_vector2(target),
					action = .Walk,
					on_mesh = is_finish,
				},
			)
		}
		previous = target
	}
	if len(path.waypoints) == 1 {
		delta := finish - previous
		if math.sqrt(delta[0] * delta[0] + delta[1] * delta[1]) > 0.0001 {
			append(
				&path.waypoints,
				NavigationPath2D_Waypoint{position = finish_value, action = .Walk, on_mesh = true},
			)
		}
	}
	path.status = .Success
	return true
}

pf2d_read_agent_params :: proc(L: ^vm.State, path: ^NavigationPath2D, index: int) {
	path.agent_radius = PATHFINDING2D_DEFAULT_AGENT_RADIUS
	path.agent_height = PATHFINDING2D_DEFAULT_AGENT_HEIGHT
	path.agent_can_jump = PATHFINDING2D_DEFAULT_AGENT_CAN_JUMP
	path.agent_can_climb = PATHFINDING2D_DEFAULT_AGENT_CAN_CLIMB
	path.waypoint_spacing = PATHFINDING2D_DEFAULT_WAYPOINT_SPACING
	if index <= 0 || !vm.IsTable(L, index) {return}
	vm.GetField(L, index, "AgentRadius")
	if vm.IsNumber(L, -1) {
		radius := f32(vm.ArgOptionalNumber(L, -1))
		if radius > 0 {path.agent_radius = radius}
	}
	vm.Pop(L)
	vm.GetField(L, index, "AgentHeight")
	if vm.IsNumber(L, -1) {
		height := f32(vm.ArgOptionalNumber(L, -1))
		if height > 0 {path.agent_height = height}
	}
	vm.Pop(L)
	vm.GetField(L, index, "AgentCanJump")
	if vm.IsBoolean(L, -1) {path.agent_can_jump = vm.ArgBoolean(L, -1)}
	vm.Pop(L)
	vm.GetField(L, index, "AgentCanClimb")
	if vm.IsBoolean(L, -1) {path.agent_can_climb = vm.ArgBoolean(L, -1)}
	vm.Pop(L)
	vm.GetField(L, index, "WaypointSpacing")
	if vm.IsNumber(L, -1) {
		spacing := f32(vm.ArgOptionalNumber(L, -1))
		if spacing > 0 {path.waypoint_spacing = spacing}
	}
	vm.Pop(L)
}

pf2d_ensure_signals :: proc(path: ^NavigationPath2D) {
	if path == nil || path.signal_registry == nil {return}
	registry := path.signal_registry
	if registry.signal_registry == nil {return}
	if path.blocked_signal == nil {path.blocked_signal = signals.Create(registry.signal_registry)}
	if path.unblocked_signal ==
	   nil {path.unblocked_signal = signals.Create(registry.signal_registry)}
}

pf2d_signal_state :: proc(path: ^NavigationPath2D) -> ^vm.State {
	if path == nil || path.signal_registry == nil {return nil}
	registry := path.signal_registry
	if registry.signal_registry == nil {return nil}
	return registry.signal_registry.L
}

pf2d_create_path :: proc(
	service: ^PathFindingService2D,
	L: ^vm.State,
	agent_index: int,
) -> (
	^NavigationPath2D,
	bool,
) {
	class_registry := service.signal_registry
	if class_registry == nil || class_registry.vm_state == nil {return nil, false}
	vm_state := vm.VM {
		L = L,
	}
	object, ok := classes.Push_New(class_registry, &vm_state, "NavigationPath2D", false)
	if !ok || object == nil {return nil, false}
	path := cast(^NavigationPath2D)object
	path.status = .NoPath
	path.blocked_index = -1
	pf2d_read_agent_params(L, path, agent_index)
	pf2d_ensure_signals(path)
	return path, true
}

pf2d_compute_path :: proc(
	service: ^PathFindingService2D,
	L: ^vm.State,
	start, finish: datatypes.Vector2,
) -> (
	i32,
	bool,
) {
	path, ok := pf2d_create_path(service, L, 0)
	if !ok {return vm.RaiseError(L, "failed to create NavigationPath2D"), true}
	pf2d_compute(path, start, finish)
	return 1, true
}

pf2d_push_waypoints :: proc(
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	path: ^NavigationPath2D,
) {
	vm.NewTable(L, len(path.waypoints), 0)
	index := 1
	for waypoint in path.waypoints {
		vm.NewTable(L, 0, 3)
		datatypes.Push_Vector2(L, datatype_registry, waypoint.position)
		vm.SetField(L, -2, "Position")
		_ = enums.Push_Item_By_Value(L, enum_registry, "PathWaypointAction", i64(waypoint.action))
		vm.SetField(L, -2, "Action")
		vm.PushNil(L)
		vm.SetField(L, -2, "Label")
		vm.SetArrayValue(L, -2, index)
		index += 1
	}
}

pf2d_check_occlusion :: proc(path: ^NavigationPath2D, start_index: int) -> int {
	service := pf2d_service_for_path(path)
	if service == nil || len(path.waypoints) == 0 {return -1}
	if start_index < 1 || start_index > len(path.waypoints) {return -1}
	if !pf2d_ensure_obstacles(service) {return start_index}
	for index := start_index - 1; index < len(path.waypoints); index += 1 {
		waypoint := path.waypoints[index]
		if !waypoint.on_mesh {continue}
		if pf2d_point_blocked(
			pf2d_to2(waypoint.position),
			service.obstacles[:],
			path.agent_radius,
		) {
			return index + 1
		}
	}
	return -1
}

pf2d_path_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	path := cast(^NavigationPath2D)object
	switch key {
	case "Status":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(L, enum_registry, "PathStatus", i64(path.status))
	case "Blocked":
		signals.Push(L, path.blocked_signal)
	case "Unblocked":
		signals.Push(L, path.unblocked_signal)
	case "ComputeAsync", "GetWaypoints", "GetPointCoordinates", "CheckOcclusionAsync":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

pf2d_path_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	path := cast(^NavigationPath2D)object
	switch method {
	case "ComputeAsync":
		if datatype_registry == nil {return 0, false}
		start := datatypes.Arg_Vector2(L, 2, datatype_registry)
		finish := datatypes.Arg_Vector2(L, 3, datatype_registry)
		pf2d_compute(path, start, finish)
		return 0, true
	case "GetWaypoints":
		if datatype_registry == nil {return 0, false}
		pf2d_push_waypoints(L, datatype_registry, enum_registry, path)
		return 1, true
	case "GetPointCoordinates":
		if datatype_registry == nil {return 0, false}
		vm.NewTable(L, len(path.waypoints), 0)
		index := 1
		for waypoint in path.waypoints {
			datatypes.Push_Vector2(L, datatype_registry, waypoint.position)
			vm.SetArrayValue(L, -2, index)
			index += 1
		}
		return 1, true
	case "CheckOcclusionAsync":
		start_index := int(vm.ArgNumber(L, 2))
		blocked := pf2d_check_occlusion(path, start_index)
		if blocked >= 0 {
			if !path.occlusion_reported {
				path.occlusion_reported = true
				path.blocked_index = blocked
				state := pf2d_signal_state(path)
				if state != nil && path.blocked_signal != nil {
					vm.PushNumber(state, f64(blocked))
					signals.Signal_Fire_Arguments(
						state,
						path.blocked_signal,
						vm.StackTop(state),
						1,
					)
					vm.Pop(state, 1)
				}
			}
		} else if path.occlusion_reported {
			path.occlusion_reported = false
			unblocked := path.blocked_index
			path.blocked_index = -1
			state := pf2d_signal_state(path)
			if state != nil && path.unblocked_signal != nil {
				vm.PushNumber(state, f64(unblocked))
				signals.Signal_Fire_Arguments(state, path.unblocked_signal, vm.StackTop(state), 1)
				vm.Pop(state, 1)
			}
		}
		vm.PushNumber(L, f64(blocked))
		return 1, true
	}
	return 0, false
}

pf2d_path_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	path := new(NavigationPath2D)
	path.object = classes.Object_Init(&NavigationPath2D_Class, "NavigationPath2D")
	path.status = .NoPath
	path.blocked_index = -1
	return &path.object
}

pf2d_path_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	path := cast(^NavigationPath2D)object
	pf2d_clear_waypoints(path)
	registry := path.signal_registry
	if registry != nil && registry.signal_registry != nil {
		signals.Destroy(path.blocked_signal)
		signals.Destroy(path.unblocked_signal)
	}
	classes.Object_Destroy(object)
	free(path)
}

pf2d_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(PathFindingService2D)
	service.service = Service_Init(&PathFindingService2D_Class, "PathfindingService2D", data_model)
	return &service.object
}

pf2d_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "EmptyCutoff":
		vm.PushNumber(L, 0.16)
	case "CreatePath",
	     "FindPathAsync",
	     "ComputeRawPathAsync",
	     "ComputeSmoothPathAsync",
	     "InvalidateNavigation":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

pf2d_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^PathFindingService2D)object
	switch method {
	case "InvalidateNavigation":
		service.built = false
		service.built_fingerprint = 0
		clear(&service.obstacles)
		return 0, true
	case "CreatePath":
		path, ok := pf2d_create_path(service, L, 2)
		if !ok {
			return vm.RaiseError(L, "PathfindingService2D:CreatePath failed"), true
		}
		return 1, true
	case "FindPathAsync":
		if datatype_registry == nil {return 0, false}
		start := datatypes.Arg_Vector2(L, 2, datatype_registry)
		finish := datatypes.Arg_Vector2(L, 3, datatype_registry)
		return pf2d_compute_path(service, L, start, finish)
	case "ComputeRawPathAsync", "ComputeSmoothPathAsync":
		if datatype_registry == nil {return 0, false}
		start := datatypes.Arg_Vector2(L, 2, datatype_registry)
		finish := datatypes.Arg_Vector2(L, 3, datatype_registry)
		max_distance := vm.ArgOptionalNumber(L, 4, 0.0)
		if max_distance > PATHFINDING2D_MAX_DISTANCE_LIMIT {
			return vm.RaiseError(
					L,
					fmt.tprintf(
						"MaxDistance must be less than or equal to %.0f",
						PATHFINDING2D_MAX_DISTANCE_LIMIT,
					),
				),
				true
		}
		return pf2d_compute_path(service, L, start, finish)
	}
	return 0, false
}

pf2d_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^PathFindingService2D)object
	delete(service.obstacles)
	service.obstacles = nil
	service.built = false
	classes.Object_Destroy(object)
	free(service)
}

Register_PathFindingService2D_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&NavigationPath2D_Class,
		pf2d_path_construct,
		pf2d_path_destroy,
		creatable = false,
		get = pf2d_path_get,
		namecall = pf2d_path_namecall,
		properties = []string{"Status"},
		methods = []string {
			"ComputeAsync",
			"GetWaypoints",
			"GetPointCoordinates",
			"CheckOcclusionAsync",
		},
		events = []string{"Blocked", "Unblocked"},
	)
	classes.Register_Class(
		registry,
		&PathFindingService2D_Class,
		pf2d_service_construct,
		pf2d_service_destroy,
		creatable = false,
		get = pf2d_service_get,
		namecall = pf2d_service_namecall,
		properties = []string{"EmptyCutoff"},
		methods = []string {
			"CreatePath",
			"FindPathAsync",
			"ComputeRawPathAsync",
			"ComputeSmoothPathAsync",
			"InvalidateNavigation",
		},
	)
}
