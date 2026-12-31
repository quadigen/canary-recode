package services

import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:strings"
import "core:sync"
import "core:thread"

import assetstore "../assetstore"
import tracy "../util/odin-tracy"
import vm "../vm"

Terrain_Heightmap_Style :: enum {
	Mountain,
	Mesa,
	Dunes,
	Hills,
}

Terrain_Heightmap_Recipe :: struct {
	resolution: int,
	style:      Terrain_Heightmap_Style,
	seed:       i64,
	scale:      f32,
	roughness:  f32,
	erosion:    f32,
}

heightmap_directions: [256][2]f32

@(init)
heightmap_directions_init :: proc "contextless" () {
	for &direction, index in heightmap_directions {
		angle := f32(index) / 256 * math.TAU
		direction = {math.cos(angle), math.sin(angle)}
	}
}

Heightmap_Shape_Job :: struct {
	recipe:  ^Terrain_Heightmap_Recipe,
	heights: []f32,
	next:    int,
}

heightmap_shape_rows :: proc(job: ^Heightmap_Shape_Job) {
	size := job.recipe.resolution
	for {
		y := sync.atomic_add(&job.next, 1)
		if y >= size {return}
		v := (f32(y) + 0.5) / f32(size)
		for x in 0 ..< size {
			job.heights[y * size + x] = heightmap_shape(job.recipe, (f32(x) + 0.5) / f32(size), v)
		}
	}
}

heightmap_shape_worker :: proc(worker: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	heightmap_shape_rows(cast(^Heightmap_Shape_Job)worker.data)
}

heightmap_shape_all :: proc(recipe: ^Terrain_Heightmap_Recipe, heights: []f32) {
	job := Heightmap_Shape_Job{recipe = recipe, heights = heights}
	workers: [7]^thread.Thread
	if thread.IS_SUPPORTED {
		for &worker in workers {
			worker = thread.create(heightmap_shape_worker)
			if worker == nil {break}
			worker.data = &job
			thread.start(worker)
		}
	}
	heightmap_shape_rows(&job)
	for worker in workers {
		if worker == nil {continue}
		thread.join(worker)
		thread.destroy(worker)
	}
}

heightmap_noise :: proc(x, y: f32, seed: i64) -> f32 {
	ix, iy := int(math.floor(x)), int(math.floor(y))
	fx, fy := x - f32(ix), y - f32(iy)
	corner :: proc(a, b: int, fx, fy: f32, seed: i64) -> f32 {
		direction := heightmap_directions[int(terrain_hash(a, 0, b, seed) * 255.99)]
		return direction.x * fx + direction.y * fy
	}
	ux := fx * fx * fx * (fx * (fx * 6 - 15) + 10)
	uy := fy * fy * fy * (fy * (fy * 6 - 15) + 10)
	top := math.lerp(corner(ix, iy, fx, fy, seed), corner(ix + 1, iy, fx - 1, fy, seed), ux)
	low := math.lerp(corner(ix, iy + 1, fx, fy - 1, seed), corner(ix + 1, iy + 1, fx - 1, fy - 1, seed), ux)
	return math.lerp(top, low, uy) * 1.5
}

heightmap_fbm :: proc(x, y: f32, octaves: int, gain: f32, seed: i64, ridged := false) -> f32 {
	x, y := x, y
	sum, total, amplitude, weight: f32 = 0, 0, 1, 1
	for octave in 0 ..< octaves {
		value := heightmap_noise(x, y, seed + i64(octave) * 17)
		if ridged {
			value = 1 - min(abs(value) * 2, 1)
			value *= value * weight
			weight = clamp(value * 1.7, 0, 1)
		}
		sum += value * amplitude
		total += amplitude
		x, y = x * 1.62 - y * 1.18 + 13.7, x * 1.18 + y * 1.62 - 7.1
		amplitude *= gain
	}
	return sum / total
}

heightmap_mesa :: proc(u, v: f32, center, radius: [2]f32, turn, gain: f32, seed: i64) -> f32 {
	dx, dy := u - center.x, v - center.y
	c, s := math.cos(turn), math.sin(turn)
	a, b := (dx * c + dy * s) / radius.x, (-dx * s + dy * c) / radius.y
	distance := math.sqrt(a * a + b * b)
	if distance > 4 {return 0}
	k := 0.42 / math.sqrt(radius.x * radius.y)
	distance +=
		heightmap_fbm(u * k * 2.1, v * k * 2.1, 6, gain, seed) * 1.15 +
		(heightmap_fbm(u * k * 7, v * k * 7, 5, gain, seed + 3, true) - 0.5) * 0.4
	dome := clamp(1.32 - distance, 0, 1.3)
	raw :=
		terrain_smoothstep(0, 1, clamp(1.9 - distance, 0, 1)) * 0.27 +
		terrain_smoothstep(0, 0.42, dome) * 0.6 +
		terrain_smoothstep(0.3, 1.2, dome) * 0.18
	level := raw * 7 + heightmap_fbm(u * k * 5, v * k * 5, 4, gain, seed + 9) * 0.9
	cell := math.floor(level)
	stair := (cell + terrain_smoothstep(0.3, 0.86, level - cell)) / 7
	return math.lerp(raw, stair, terrain_smoothstep(0.24, 0.42, raw) * 0.78)
}

heightmap_shape :: proc(recipe: ^Terrain_Heightmap_Recipe, u, v: f32) -> f32 {
	seed := recipe.seed
	gain := 0.36 + recipe.roughness * 0.26
	x, y := u * recipe.scale, v * recipe.scale
	switch recipe.style {
	case .Mountain:
		warp_x := u + heightmap_fbm(x * 2.3, y * 2.3, 5, 0.5, seed + 1) * 0.11 / recipe.scale
		warp_y := v + heightmap_fbm(x * 2.3 + 9, y * 2.3, 5, 0.5, seed + 2) * 0.11 / recipe.scale
		height: f32
		peaks := clamp(int(math.round(3 * recipe.scale)), 1, 14)
		for index in 0 ..< peaks {
			main := index == 0
			center := [2]f32{0.5, 0.5}
			if !main {
				angle := (f32(index) + terrain_hash(index, 1, 3, seed) * 0.7) / f32(peaks - 1) * math.TAU
				away := 0.17 + terrain_hash(index, 2, 3, seed) * 0.22
				center += {math.cos(angle), math.sin(angle)} * away
			}
			tall := f32(1) if main else 0.35 + terrain_hash(index, 3, 3, seed) * 0.32
			reach := (f32(0.46) if main else 0.27) / math.sqrt(recipe.scale)
			dx, dy := warp_x - center.x, warp_y - center.y
			away := math.sqrt(dx * dx + dy * dy) / reach
			if away > 1 {continue}
			spokes := heightmap_fbm(
				math.atan2(dy, dx) * 1.9 + f32(index) * 11,
				away * 0.8,
				3,
				0.42,
				seed + i64(index) + 40,
				true,
			)
			cone := math.pow(1 - away, 1.2)
			ribs := (spokes - 0.35) * 0.5 * away * (1 - away) * 2.2
			height = max(height, (cone + ribs * 0.55) * tall)
		}
		ridges := heightmap_fbm(x * 5.2, y * 5.2, 8, gain, seed + 4, true) - 0.3
		foothills := heightmap_fbm(x * 3.1, y * 3.1, 6, gain, seed + 5) * 0.10 + 0.12
		return foothills + height * 0.92 + ridges * (0.04 + 0.15 * height * (1.25 - height))
	case .Mesa:
		height := heightmap_fbm(x * 3, y * 3, 6, gain, seed + 1) * 0.07 + 0.05
		count := clamp(int(3 * recipe.scale), 3, 16)
		tallest: f32
		for index in 0 ..< count {
			roll :: proc(index, slot: int, seed: i64) -> f32 {
				return terrain_hash(index, slot, 7, seed + 501)
			}
			big := index == 0
			size := (0.13 if big else 0.035 + roll(index, 1, seed) * 0.05) / math.sqrt(recipe.scale)
			center := [2]f32{0.45, 0.42} if big else [2]f32{0.08 + roll(index, 2, seed) * 0.84, 0.08 + roll(index, 3, seed) * 0.84}
			tall := f32(1) if big else 0.35 + roll(index, 4, seed) * 0.35
			tallest = max(
				tallest,
				heightmap_mesa(u, v, center, {size, size * (0.55 + roll(index, 5, seed) * 0.35)}, roll(index, 6, seed) * math.PI, gain, seed + i64(index) * 31) * tall,
			)
		}
		return height + tallest * 0.9
	case .Dunes:
		wind := x * 0.83 + y * 0.56 + heightmap_fbm(x * 3, y * 3, 4, 0.5, seed + 1) * 0.22
		phase := wind * 13
		crest := phase - math.floor(phase)
		profile := terrain_smoothstep(0, 0.74, crest) * (1 - terrain_smoothstep(0.74, 1, crest))
		tall := clamp(heightmap_fbm(x * 2.4, y * 2.4, 4, 0.5, seed + 2) + 0.55, 0.1, 1.2)
		return profile * tall * 0.6 + heightmap_fbm(x * 1.6, y * 1.6, 4, 0.5, seed + 3) * 0.35 + 0.3
	case .Hills:
		base := heightmap_fbm(x * 2.2, y * 2.2, 7, gain, seed + 1)
		return base * 0.6 + heightmap_fbm(x * 5, y * 5, 6, gain, seed + 2, true) * 0.12 + 0.4
	}
	return 0
}

heightmap_erode :: proc(heights: []f32, size: int, strength: f32, seed: i64) {
	tracy.ZoneNC("Height Map Erosion", 0xC678DD)
	drops := int(f32(size * size) * 0.22 * strength)
	steps := clamp(size / 12, 24, 90)
	state := rand.create(u64(seed) + 977)
	context.random_generator = rand.default_random_generator(&state)
	limit := f32(size) - 3
	height_at :: proc(heights: []f32, size: int, p: [2]f32) -> (height: f32, slope: [2]f32) {
		x, y := int(p.x), int(p.y)
		u, v := p.x - f32(x), p.y - f32(y)
		index := y * size + x
		a, b, c, d := heights[index], heights[index + 1], heights[index + size], heights[index + size + 1]
		return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v,
			{(b - a) * (1 - v) + (d - c) * v, (c - a) * (1 - u) + (d - b) * u}
	}
	deposit :: proc(heights: []f32, size: int, p: [2]f32, amount: f32) {
		x, y := int(p.x), int(p.y)
		u, v := p.x - f32(x), p.y - f32(y)
		index := y * size + x
		heights[index] += amount * (1 - u) * (1 - v)
		heights[index + 1] += amount * u * (1 - v)
		heights[index + size] += amount * (1 - u) * v
		heights[index + size + 1] += amount * u * v
	}
	dig :: proc(heights: []f32, size: int, p: [2]f32, amount: f32) {
		x, y := int(p.x + 0.5), int(p.y + 0.5)
		for dy in -1 ..= 1 {
			for dx in -1 ..= 1 {
				weight := f32(4) if dx == 0 && dy == 0 else 2 if dx == 0 || dy == 0 else 1
				heights[clamp(y + dy, 0, size - 1) * size + clamp(x + dx, 0, size - 1)] -= amount * weight / 16
			}
		}
	}
	for _ in 0 ..< drops {
		p := [2]f32{rand.float32_range(2, limit), rand.float32_range(2, limit)}
		direction: [2]f32
		speed, water, load: f32 = 1, 1, 0
		for _ in 0 ..< steps {
			here, slope := height_at(heights, size, p)
			direction = direction * 0.1 - slope * 0.9
			length := math.sqrt(direction.x * direction.x + direction.y * direction.y)
			if length < 1e-6 {break}
			direction /= length
			next := p + direction
			if next.x < 2 || next.y < 2 || next.x > limit || next.y > limit {break}
			there, _ := height_at(heights, size, next)
			rise := there - here
			capacity := max(-rise, 0.01) * speed * water * 5
			if rise > 0 || load > capacity {
				drop := min(rise, load) if rise > 0 else (load - capacity) * 0.3
				deposit(heights, size, p, drop)
				load -= drop
			} else {
				taken := min((capacity - load) * 0.3, -rise)
				dig(heights, size, p, taken)
				load += taken
			}
			speed = min(math.sqrt(max(speed * speed - rise * 2, 0.02)), 5)
			water *= 0.975
			p = next
		}
	}
}

heightmap_slump :: proc(heights: []f32, size: int, steepest: f32, rounds: int) {
	for _ in 0 ..< rounds {
		for y in 1 ..< size - 1 {
			for x in 1 ..< size - 1 {
				index := y * size + x
				for step in ([4]int{1, -1, size, -size}) {
					extra := heights[index] - heights[index + step] - steepest
					if extra > 0 {
						heights[index] -= extra * 0.2
						heights[index + step] += extra * 0.2
					}
				}
			}
		}
	}
}

heightmap_store :: proc(heights: []f32, exact := false) -> string {
	low, high := max(f32), -max(f32)
	for height in heights {low, high = min(low, height), max(high, height)}
	if exact {low, high = 0, 1}
	span := max(high - low, 1e-9)
	data := make([]u8, len(heights) * 2)
	for height, index in heights {
		value := u16(clamp((height - low) / span, 0, 1) * 65535 + 0.5)
		data[index * 2] = u8(value)
		data[index * 2 + 1] = u8(value >> 8)
	}
	return assetstore.Register(data, "heightmap.r16", .Data)
}

terrain_generate_heightmap :: proc(L: ^vm.State) -> (uri: string, message: string) {
	recipe := Terrain_Heightmap_Recipe {
		resolution = 1024,
		seed       = 1,
		scale      = 1,
		roughness  = 0.5,
		erosion    = 0.5,
	}
	has_options := vm.IsTable(L, 2)
	if !has_options && !vm.IsNoneOrNil(L, 2) && !vm.IsFunction(L, 2) {
		return "", strings.clone("expected a table of options or a heightAt(x, z) function")
	}
	finite :: proc(value, low, high: f64) -> f64 {
		return low if math.is_nan(value) else clamp(value, low, high)
	}
	if has_options {
		recipe.resolution = int(finite(terrain_table_number(L, 2, "resolution", 1024), 64, 2048))
		recipe.seed = i64(finite(terrain_table_number(L, 2, "seed", 1), -1e9, 1e9))
		recipe.scale = f32(finite(terrain_table_number(L, 2, "scale", 1), 0.25, 8))
		recipe.roughness = f32(finite(terrain_table_number(L, 2, "roughness", 0.5), 0, 1))
		recipe.erosion = f32(finite(terrain_table_number(L, 2, "erosion", 0.5), 0, 1))
		if style, named := terrain_table_string(L, 2, "style"); named {
			switch {
			case terrain_equal_fold(style, "mountain"):
				recipe.style = .Mountain
			case terrain_equal_fold(style, "mesa"), terrain_equal_fold(style, "desert"):
				recipe.style = .Mesa
			case terrain_equal_fold(style, "dunes"):
				recipe.style = .Dunes
			case terrain_equal_fold(style, "hills"):
				recipe.style = .Hills
			case:
				return "", strings.clone("style must be \"mountain\", \"mesa\", \"dunes\" or \"hills\"")
			}
		}
	}
	callback := vm.StackTop(L) + 1
	if has_options {_ = vm.GetField(L, 2, "heightAt")} else {vm.PushValue(L, 2)}
	defer vm.SetStackTop(L, callback - 1)
	custom := vm.IsFunction(L, callback)
	if !custom && !vm.IsNoneOrNil(L, callback) {return "", strings.clone("heightAt must be a function")}
	if !has_options {recipe.erosion = 0; if custom {recipe.resolution = 512}}

	size := recipe.resolution
	heights := make([]f32, size * size)
	defer delete(heights)
	if !custom {heightmap_shape_all(&recipe, heights)}
	for y in 0 ..< (size if custom else 0) {
		v := (f32(y) + 0.5) / f32(size)
		for x in 0 ..< size {
			u := (f32(x) + 0.5) / f32(size)
			vm.PushValue(L, callback)
			vm.PushNumber(L, f64(u))
			vm.PushNumber(L, f64(v))
			if ok, callback_error := vm.ProtectedCall(L, 2, 1); !ok {return "", callback_error}
			height := vm.ArgNumber(L, -1) if vm.IsNumber(L, -1) else math.nan_f64()
			vm.Pop(L)
			if !physics_finite_f32(f32(height)) {
				return "", strings.clone("heightAt must return a finite number")
			}
			heights[y * size + x] = f32(height)
		}
	}
	low, high := max(f32), -max(f32)
	for height in heights {low, high = min(low, height), max(high, height)}
	if recipe.erosion > 0 {
		span := max(high - low, 1e-9)
		relief := f32(size) * 0.14
		for &height in heights {height = (height - low) / span * relief}
		heightmap_erode(heights, size, recipe.erosion, recipe.seed)
		heightmap_slump(heights, size, 2.4, 3)
		for &height in heights {height = height / relief * span + low}
	}
	id := heightmap_store(heights, custom && low >= 0 && high <= 1)
	if id == "" {return "", strings.clone("the height map could not be stored")}
	defer delete(id)
	return assetstore.Make_Uri(id), ""
}
