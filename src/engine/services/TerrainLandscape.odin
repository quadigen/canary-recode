package services

import enums "../enum"
import "core:math"

terrain_slope_noise :: proc(x, z: f32, seed: i64) -> (value: f32, slope: [2]f32) {
	cell := [2]f32{math.floor(x), math.floor(z)}
	ix, iz := int(cell.x), int(cell.y)
	p := [2]f32{x, z} - cell
	u := p * p * p * (p * (p * 6 - 15) + 10)
	du := 30 * p * p * (p * (p - 2) + 1)
	corners: [4][2]f32
	dots: [4]f32
	for &corner, index in corners {
		cx, cz := index % 2, index / 2
		angle := terrain_hash(ix + cx, 0, iz + cz, seed) * math.TAU
		corner = {math.cos(angle), math.sin(angle)}
		offset := p - [2]f32{f32(cx), f32(cz)}
		dots[index] = corner.x * offset.x + corner.y * offset.y
	}
	twist := dots[0] - dots[1] - dots[2] + dots[3]
	value = dots[0] + u.x * (dots[1] - dots[0]) + u.y * (dots[2] - dots[0]) + u.x * u.y * twist
	slope =
		corners[0] +
		u.x * (corners[1] - corners[0]) +
		u.y * (corners[2] - corners[0]) +
		u.x * u.y * (corners[0] - corners[1] - corners[2] + corners[3]) +
		du * ([2]f32{u.y, u.x} * twist + [2]f32{dots[1] - dots[0], dots[2] - dots[0]})
	return value * 1.5, slope * 1.5
}

terrain_landscape_noise :: proc(point: [2]f32, size: f32, octaves: int, seed: i64) -> f32 {
	p := point / size
	sum, total: f32
	amplitude: f32 = 1
	for octave in 0 ..< octaves {
		value, _ := terrain_slope_noise(p.x, p.y, seed + i64(octave) * 7919)
		sum += value * amplitude
		total += amplitude
		p = {p.x * 1.6 + p.y * 1.2, p.y * 1.6 - p.x * 1.2}
		amplitude *= 0.5
	}
	return sum / total
}

terrain_landscape_eroded :: proc(point: [2]f32, size: f32, octaves: int, seed: i64, ridged: bool) -> f32 {
	p := point / size
	sum, total: f32
	slope: [2]f32
	amplitude, weight: f32 = 1, 1
	for octave in 0 ..< octaves {
		value, grade := terrain_slope_noise(p.x, p.y, seed + i64(octave) * 104729)
		if ridged {
			fold := math.sqrt(value * value + 0.0016)
			grade *= -value / fold
			value = clamp(1.04 - fold * 1.25, 0, 1)
		} else {
			value = value * 0.5 + 0.5
		}
		slope += grade * amplitude * (0.42 if ridged else 0.7)
		sum += amplitude * weight * value / (1 + slope.x * slope.x + slope.y * slope.y)
		total += amplitude
		if ridged {weight = clamp(value * 1.7, 0.15, 1)}
		p = {p.x * 1.6 + p.y * 1.2, p.y * 1.6 - p.x * 1.2}
		amplitude *= 0.5 if ridged else 0.47
	}
	return sum / total
}

terrain_landscape_column :: proc(o: ^Terrain_Chunk_Gen_Options, world_x, world_z: f32) -> Terrain_Gen_Column {
	seed := o.seed
	p := [2]f32{world_x, world_z} * o.feature_scale
	home := 1 - terrain_smoothstep(350, 1700, math.sqrt(p.x * p.x + p.y * p.y))
	warp := [2]f32{terrain_landscape_noise(p, 1300, 3, seed + 11), terrain_landscape_noise(p, 1300, 3, seed + 12)}
	q := p + warp * 240

	continent := terrain_landscape_noise(q, 5200, 4, seed + 1) + 0.12
	continent = terrain_lerp(continent, max(continent, 0.15), home)
	land := terrain_smoothstep(-0.08, 0.1, continent)
	mountain :=
		terrain_smoothstep(-0.05, 0.42, terrain_landscape_noise(q, 3400, 3, seed + 2)) *
		terrain_smoothstep(0.02, 0.22, continent) *
		(1 - 0.85 * home)

	base := clamp(continent, -0.5, 0.5) * o.base_height * 0.8
	hills := terrain_landscape_eroded(q, 760, 6, seed + 3, false) * o.hill_height * 1.9 * land * (1 - 0.5 * mountain)
	crests := terrain_landscape_eroded(q, 1500, 8, seed + 4, true)
	peaks := mountain * terrain_smoothstep(-0.12, 0.62, crests) * o.mountain_height
	height := base + hills + peaks

	stream := math.abs(terrain_landscape_noise(q, 2700, 4, seed + 6))
	lowland := land * (1 - terrain_smoothstep(0.1, 0.5, mountain)) * (1 - home)
	height *= 1 - 0.7 * (1 - terrain_smoothstep(0.02, 0.16, stream)) * lowland
	bed := (1 - terrain_smoothstep(0.012, 0.045, stream)) * lowland
	height = terrain_lerp(height, min(height, -9), bed)
	if height > 0 && height < 36 {height *= 0.3 + 0.7 * terrain_smoothstep(0, 36, height)}

	temp := 0.52 + terrain_landscape_noise(q, 6200, 3, seed + 7) * 1.1
	temp = clamp(temp - max(height, 0) * 0.0006, 0, 1)
	moist := clamp(0.52 + terrain_landscape_noise(q, 4300, 3, seed + 8) * 1.1, 0, 1)
	return {height = (o.sea_level + height) / TERRAIN_GEN_REF, mountain = mountain, temp = temp, moist = moist}
}

terrain_landscape_material :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	column: ^Terrain_Gen_Column,
	world_x, world_z, depth: f32,
) -> enums.Material {
	if depth > 3 {return terrain_gen_material(column.biome, depth, false)}
	grain := terrain_fbm2(world_x, world_z, 2, 0.17, o.seed + 83) - 0.5
	wobble := (terrain_fbm2(world_x, world_z, 3, 0.013, o.seed + 81) - 0.5) * 0.8 + grain * 0.2
	slope := math.sqrt(column.gx * column.gx + column.gz * column.gz) * (1 + wobble * 0.6)
	height := column.height * TERRAIN_GEN_REF
	above := height - o.sea_level
	if above < 7 + wobble * 8 {return .Rock if slope > 0.9 else .Sand}
	if o.biomes && height + wobble * 90 > o.snow_line + (column.temp - 0.5) * 160 {
		return .Rock if slope > 0.74 else .Snow
	}
	if slope > 0.7 {return .Rock}
	desert := o.biomes && column.temp > 0.62 && column.moist < 0.45
	if desert {return .Pebble if slope > 0.5 else .Sand}
	if slope > 0.58 {return .Ground}
	if !o.biomes {return .Grass}
	if height > o.snow_line * 0.82 + wobble * 160 {return .Pebble if slope > 0.3 + grain else .Grass}
	if column.moist > 0.72 && above < 20 {return .Mud}
	return .LeafyGrass if column.moist + wobble * 0.4 > 0.56 else .Grass
}
