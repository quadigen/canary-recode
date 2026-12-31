package services

import "core:fmt"
import "core:image/png"
import "core:math"
import "core:slice"
import "core:strings"
import "core:sync"

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import imagecodec "../imagecodec"
import tracy "../util/odin-tracy"
import vm "../vm"

TERRAIN_HEIGHTMAP_MAX_SIZE :: 8192
TERRAIN_HEIGHTMAP_CACHE :: 4
TERRAIN_PAINT_RULES :: 8
TERRAIN_MACRO_MAX :: 2048

Terrain_Heightmap_Level :: struct {
	width, depth: int,
	heights:      []f32,
}

Terrain_Heightmap :: struct {
	id:     string,
	serial: u64,
	refs:   int,
	border: f32,
	levels: [dynamic]Terrain_Heightmap_Level,
}

Terrain_Paint_Rule :: struct {
	material:             enums.Material,
	min_slope, max_slope: f32,
	min_y, max_y:         f32,
	amount:               f32,
	patch_size:           f32,
}

Terrain_Heightmap_Placement :: struct {
	source:     ^Terrain_Heightmap,
	serial:     u64,
	position:   [3]f32,
	size:       [3]f32,
	detail:     f32,
	rules:      [TERRAIN_PAINT_RULES]Terrain_Paint_Rule,
	rule_count: int,
	strata:     f32,
	ripples:    f32,
}

terrain_heightmaps: [dynamic]^Terrain_Heightmap
terrain_heightmap_serial: u64

terrain_heightmap_destroy :: proc(source: ^Terrain_Heightmap) {
	if source == nil {return}
	for level in source.levels {delete(level.heights)}
	delete(source.levels)
	delete(source.id)
	free(source)
}

terrain_heightmap_acquire :: proc(source: ^Terrain_Heightmap) {
	if source != nil {sync.atomic_add(&source.refs, 1)}
}

terrain_heightmap_release :: proc(source: ^Terrain_Heightmap) {
	if source != nil {sync.atomic_sub(&source.refs, 1)}
}

terrain_heightmap_decode :: proc(
	data: []u8,
	extension: string,
) -> (
	heights: []f32,
	width, depth: int,
	message: string,
) {
	switch extension {
	case "raw", "r16", "r32":
		bytes_each := 4 if extension == "r32" else 2
		side := int(math.round(math.sqrt(f64(len(data) / bytes_each))))
		if side < 2 || side > TERRAIN_HEIGHTMAP_MAX_SIZE || side * side * bytes_each != len(data) {
			return nil, 0, 0, "a RAW height map must be square, with 16-bit values"
		}
		heights = make([]f32, side * side)
		for &height, index in heights {
			if bytes_each == 2 {
				height = f32(u16(data[index * 2]) | u16(data[index * 2 + 1]) << 8) / 65535
			} else {
				bits: u32
				for offset in 0 ..< 4 {bits |= u32(data[index * 4 + offset]) << uint(offset * 8)}
				height = transmute(f32)bits
			}
		}
		return heights, side, side, ""
	case "exr":
		w, h: i32
		pixels := kineffi.Kine_Image_DecodeExrHeights(raw_data(data), len(data), &w, &h)
		if pixels == nil {return nil, 0, 0, "the EXR image could not be read"}
		defer kineffi.Kine_Image_FreeHeights(pixels)
		if w < 2 ||
		   h < 2 ||
		   w > TERRAIN_HEIGHTMAP_MAX_SIZE ||
		   h > TERRAIN_HEIGHTMAP_MAX_SIZE {return nil, 0, 0, "the image must be 2 to 8192 pixels wide"}
		return slice.clone(pixels[:int(w) * int(h)]), int(w), int(h), ""
	case "png":
		info, info_err := png.load_from_bytes(data, {.return_metadata, .do_not_decompress_image})
		wide := info_err == nil && info != nil && info.depth == 16
		if info != nil {
			fits :=
				info.width >= 2 &&
				info.height >= 2 &&
				info.width <= TERRAIN_HEIGHTMAP_MAX_SIZE &&
				info.height <= TERRAIN_HEIGHTMAP_MAX_SIZE
			png.destroy(info)
			if info_err == nil && !fits {return nil, 0, 0, "the image must be 2 to 8192 pixels wide"}
		}
		if !wide {break}
		picture, err := png.load_from_bytes(data)
		if err != nil || picture == nil {return nil, 0, 0, "the PNG image could not be read"}
		defer png.destroy(picture)
		raw := picture.pixels[:]
		stride := picture.channels * 2
		if picture.depth != 16 || len(raw) < picture.width * picture.height * stride {
			return nil, 0, 0, "the PNG image could not be read"
		}
		heights = make([]f32, picture.width * picture.height)
		for &height, index in heights {
			height = f32((^u16)(&raw[index * stride])^) / 65535
		}
		return heights, picture.width, picture.height, ""
	}
	w, h, channels: i32
	if imagecodec.info_from_memory(raw_data(data), i32(len(data)), &w, &h, &channels) == 0 ||
	   w < 2 ||
	   h < 2 ||
	   w > TERRAIN_HEIGHTMAP_MAX_SIZE ||
	   h > TERRAIN_HEIGHTMAP_MAX_SIZE {
		return nil, 0, 0, "the image could not be read, or isn't 2 to 8192 pixels wide"
	}
	pixels := imagecodec.load_from_memory(raw_data(data), i32(len(data)), &w, &h, &channels, 4)
	if pixels == nil {return nil, 0, 0, "the image could not be read"}
	defer imagecodec.image_free(pixels)
	heights = make([]f32, int(w) * int(h))
	for &height, index in heights {height = f32(pixels[index * 4]) / 255}
	smooth := make([]f32, len(heights))
	defer delete(smooth)
	for _ in 0 ..< 2 {
		copy(smooth, heights)
		for z in 0 ..< int(h) {
			for x in 0 ..< int(w) {
				sum, total: f32
				for dz in max(z - 1, 0) ..= min(z + 1, int(h) - 1) {
					for dx in max(x - 1, 0) ..= min(x + 1, int(w) - 1) {
						weight := f32((2 - abs(dx - x)) * (2 - abs(dz - z)))
						sum += smooth[dz * int(w) + dx] * weight
						total += weight
					}
				}
				heights[z * int(w) + x] = sum / total
			}
		}
	}
	return heights, int(w), int(h), ""
}

terrain_heightmap_load :: proc(uri: string) -> (^Terrain_Heightmap, string) {
	tracy.ZoneNC("Terrain Height Map Load", 0xC678DD)
	id := ""
	if embedded, ok := assetstore.Parse_Uri(uri); ok {
		id = strings.clone(embedded)
	} else {
		path := assetstore.Resolve_Path(uri)
		defer delete(path)
		data, found := assetstore.Read_Asset_File(path)
		if !found || len(data) == 0 {
			delete(data)
			return nil, "the height map file could not be read"
		}
		id = assetstore.Register(data, uri[strings.last_index_any(uri, "/\\") + 1:], .Data)
	}
	defer delete(id)
	for source in terrain_heightmaps {if source.id == id {return source, ""}}
	entry, found := assetstore.Find(id)
	if !found {return nil, "the height map is not embedded in this game"}
	extension := assetstore.Format_Hint(entry.path)
	defer delete(extension)
	heights, width, depth, message := terrain_heightmap_decode(entry.bytes, extension)
	if message != "" {return nil, message}
	low, high := max(f32), -max(f32)
	for height in heights {
		if !physics_finite_f32(height) {
			delete(heights)
			return nil, "the height map holds values that are not numbers"
		}
		low, high = min(low, height), max(high, height)
	}
	if low < 0 || high > 1 {
		span := max(high - low, 1e-9)
		for &height in heights {height = (height - low) / span}
	}

	source := new(Terrain_Heightmap)
	source.id = strings.clone(id)
	terrain_heightmap_serial += 1
	source.serial = terrain_heightmap_serial
	append(&source.levels, Terrain_Heightmap_Level{width, depth, heights})
	for {
		last := source.levels[len(source.levels) - 1]
		if last.width <= 4 || last.depth <= 4 {break}
		next := Terrain_Heightmap_Level {
			width = (last.width + 1) / 2,
			depth = (last.depth + 1) / 2,
		}
		next.heights = make([]f32, next.width * next.depth)
		for z in 0 ..< next.depth {
			for x in 0 ..< next.width {
				x1, z1 := min(x * 2 + 1, last.width - 1), min(z * 2 + 1, last.depth - 1)
				next.heights[z * next.width + x] =
					(last.heights[z * 2 * last.width + x * 2] +
						last.heights[z * 2 * last.width + x1] +
						last.heights[z1 * last.width + x * 2] +
						last.heights[z1 * last.width + x1]) *
					0.25
			}
		}
		append(&source.levels, next)
	}
	sum: f64
	for x in 0 ..< width {sum += f64(heights[x] + heights[(depth - 1) * width + x])}
	for z in 0 ..< depth {sum += f64(heights[z * width] + heights[z * width + width - 1])}
	source.border = f32(sum / f64(2 * (width + depth)))

	for index := 0; len(terrain_heightmaps) >= TERRAIN_HEIGHTMAP_CACHE && index < len(terrain_heightmaps); {
		if sync.atomic_load(&terrain_heightmaps[index].refs) > 0 {index += 1; continue}
		terrain_heightmap_destroy(terrain_heightmaps[index])
		ordered_remove(&terrain_heightmaps, index)
	}
	append(&terrain_heightmaps, source)
	return source, ""
}

terrain_heightmap_cubic :: proc(a, b, c, d, t: f32) -> f32 {
	return(
		b +
		0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - d + t * (3 * (b - c) + d - a))) \
	)
}

terrain_heightmap_level_sample :: proc(level: ^Terrain_Heightmap_Level, u, v: f32) -> f32 {
	x := u * f32(level.width) - 0.5
	z := v * f32(level.depth) - 0.5
	ix, iz := int(math.floor(x)), int(math.floor(z))
	fx, fz := x - f32(ix), z - f32(iz)
	rows: [4]f32
	for &row, dz in rows {
		line := clamp(iz + dz - 1, 0, level.depth - 1) * level.width
		p: [4]f32
		for &value, dx in p {value = level.heights[line + clamp(ix + dx - 1, 0, level.width - 1)]}
		row = terrain_heightmap_cubic(p[0], p[1], p[2], p[3], fx)
	}
	return terrain_heightmap_cubic(rows[0], rows[1], rows[2], rows[3], fz)
}

terrain_heightmap_height :: proc(
	placement: ^Terrain_Heightmap_Placement,
	world_x, world_z, spacing: f32,
	seed: i64,
) -> f32 {
	source := placement.source
	base := &source.levels[0]
	u := (world_x - placement.position.x) / placement.size.x + 0.5
	v := (world_z - placement.position.z) / placement.size.z + 0.5
	texel := min(placement.size.x / f32(base.width), placement.size.z / f32(base.depth))
	exact := clamp(
		math.log2(max(spacing / max(texel, 1e-4), 1)),
		0,
		f32(len(source.levels) - 1),
	)
	index := int(exact)
	cu, cv := clamp(u, 0, 1), clamp(v, 0, 1)
	height := terrain_heightmap_level_sample(&source.levels[index], cu, cv)
	if blend := exact - f32(index); blend > 0.01 && index + 1 < len(source.levels) {
		height = math.lerp(
			height,
			terrain_heightmap_level_sample(&source.levels[index + 1], cu, cv),
			blend,
		)
	}
	height *= placement.size.y

	outside_x := max(abs(u - 0.5) - 0.5, 0) * placement.size.x
	outside_z := max(abs(v - 0.5) - 0.5, 0) * placement.size.z
	outside := math.sqrt(outside_x * outside_x + outside_z * outside_z)
	if outside > 0 {
		reach := min(placement.size.x, placement.size.z) * 0.35
		dunes :=
			(terrain_fbm2(world_x, world_z, 4, 0.0011, seed + 61) - 0.5) *
			placement.size.y *
			0.22
		height = math.lerp(
			height,
			source.border * placement.size.y + dunes,
			terrain_smoothstep(0, reach, outside),
		)
	}
	if placement.detail > 0 {
		wave := max(texel * 3, 6)
		if spacing < wave {
			fade := 1 - terrain_smoothstep(wave * 0.25, wave, spacing)
			octaves := 4 if spacing <= 4 else 2
			broken := terrain_ridged2(world_x, world_z, octaves, 1 / wave, seed + 71) - 0.4
			mask := terrain_fbm2(world_x, world_z, 2, 0.35 / wave, seed + 72)
			height += broken * mask * placement.detail * fade
		}
	}
	return height + placement.position.y
}

terrain_surface_material :: proc(
	o: ^Terrain_Chunk_Gen_Options,
	column: ^Terrain_Gen_Column,
	world_x, world_z, depth: f32,
	steep: bool,
) -> enums.Material {
	placement := &o.height_map
	if o.natural && placement.source == nil {return terrain_landscape_material(o, column, world_x, world_z, depth)}
	if placement.source == nil {return terrain_gen_material(column.biome, depth, steep)}
	slope := math.sqrt(column.gx * column.gx + column.gz * column.gz)
	height := column.height * TERRAIN_GEN_REF
	wobble := terrain_fbm2(world_x, world_z, 3, 0.021, o.seed + 81) - 0.5
	slope *= 1 + wobble * 0.7
	height += wobble * 40
	last := enums.Material.Rock
	for &rule, index in placement.rules[:placement.rule_count] {
		last = rule.material
		if slope < rule.min_slope || slope > rule.max_slope {continue}
		if height < rule.min_y || height > rule.max_y {continue}
		if rule.amount < 1 {
			speckle := terrain_fbm2(
				world_x,
				world_z,
				3,
				1 / max(rule.patch_size, 1),
				o.seed + 91 + i64(index),
			)
			if terrain_stretch(speckle, 2.2) > rule.amount {continue}
		}
		return rule.material
	}
	return last
}

terrain_paint_slope :: proc(degrees: f32) -> f32 {
	return math.tan(math.to_radians(clamp(degrees, 0, 89.9)))
}

terrain_paint_add :: proc(
	placement: ^Terrain_Heightmap_Placement,
	material: enums.Material,
	min_slope: f32 = 0,
	max_slope: f32 = 90,
	min_y: f32 = -1e6,
	max_y: f32 = 1e6,
	amount: f32 = 1,
	patch_size: f32 = 60,
) {
	if placement.rule_count >= TERRAIN_PAINT_RULES {return}
	placement.rules[placement.rule_count] = {
		material   = material,
		min_slope  = terrain_paint_slope(min_slope),
		max_slope  = 1e6 if max_slope >= 90 else terrain_paint_slope(max_slope),
		min_y      = min_y,
		max_y      = max_y,
		amount     = amount,
		patch_size = patch_size,
	}
	placement.rule_count += 1
}

terrain_paint_preset :: proc(placement: ^Terrain_Heightmap_Placement, name: string) -> bool {
	placement.rule_count = 0
	base, tall := placement.position.y, placement.size.y
	switch {
	case terrain_equal_fold(name, "desert"):
		placement.strata, placement.ripples = 0.85, 1
		terrain_paint_add(placement, .Sandstone, min_slope = 40)
		terrain_paint_add(placement, .Rock, min_slope = 31, amount = 0.62, patch_size = 45)
		terrain_paint_add(placement, .Pebble, min_slope = 21, amount = 0.7, patch_size = 70)
		terrain_paint_add(placement, .Pebble, amount = 0.24, patch_size = 26)
		terrain_paint_add(placement, .Sand)
	case terrain_equal_fold(name, "mountain"):
		placement.strata, placement.ripples = 0.25, 0
		terrain_paint_add(placement, .Rock, min_slope = 46)
		terrain_paint_add(placement, .Snow, max_slope = 46, min_y = base + tall * 0.62)
		terrain_paint_add(placement, .Rock, min_slope = 33, amount = 0.7)
		terrain_paint_add(placement, .Pebble, min_y = base + tall * 0.42, amount = 0.6)
		terrain_paint_add(placement, .Ground, min_slope = 22, amount = 0.6)
		terrain_paint_add(placement, .LeafyGrass, amount = 0.45, patch_size = 90)
		terrain_paint_add(placement, .Grass)
	case terrain_equal_fold(name, "snow"):
		placement.strata, placement.ripples = 0.15, 0
		terrain_paint_add(placement, .Rock, min_slope = 44)
		terrain_paint_add(placement, .Rock, min_slope = 32, amount = 0.45)
		terrain_paint_add(placement, .Snow)
	case:
		return false
	}
	return true
}

terrain_read_heightmap_options :: proc(
	L: ^vm.State,
	table_index: int,
	o: ^Terrain_Chunk_Gen_Options,
	enum_registry: ^enums.Registry,
) -> string {
	uri, wanted := terrain_table_string(L, table_index, "heightMap")
	if !wanted {return ""}
	source, message := terrain_heightmap_load(uri)
	if source == nil {return message}
	placement := &o.height_map
	placement^ = {
		source = source,
		serial = source.serial,
		size   = {4096, 600, 4096},
	}
	vector :: proc(L: ^vm.State, table_index: int, key: string, target: ^[3]f32) {
		_ = vm.GetField(L, table_index, key)
		defer vm.Pop(L)
		if vm.IsNoneOrNil(L, -1) {return}
		value := datatypes.Arg_Vector3(L, -1)
		target^ = {f32(value.x), f32(value.y), f32(value.z)}
	}
	vector(L, table_index, "heightMapSize", &placement.size)
	vector(L, table_index, "heightMapPosition", &placement.position)
	texel := placement.size.x / f32(source.levels[0].width)
	placement.detail = f32(
		terrain_table_number(L, table_index, "heightMapDetail", f64(clamp(texel * 0.6, 1, 6))),
	)
	surface, named := terrain_table_string(L, table_index, "surface")
	if !terrain_paint_preset(placement, surface if named else "mountain") {
		return "surface must be \"desert\", \"mountain\" or \"snow\""
	}
	_ = vm.GetField(L, table_index, "layers")
	if vm.IsTable(L, -1) {
		placement.rule_count = 0
		layers := vm.StackTop(L)
		count := vm.RawLen(L, layers)
		if count > TERRAIN_PAINT_RULES {
			vm.Pop(L)
			return "layers holds at most 8 entries"
		}
		for index in 1 ..= count {
			vm.RawGetIndex(L, layers, index)
			row := vm.StackTop(L)
			material, ok := terrain_table_material(L, row, enum_registry)
			if !vm.IsTable(L, row) || !ok || material == .Air || terrain_material_is_liquid(material) {
				vm.Pop(L, 2)
				return "every layer needs a solid material"
			}
			terrain_paint_add(
				placement,
				material,
				f32(terrain_table_number(L, row, "minSlope", 0)),
				f32(terrain_table_number(L, row, "maxSlope", 90)),
				f32(terrain_table_number(L, row, "minHeight", -1e6)),
				f32(terrain_table_number(L, row, "maxHeight", 1e6)),
				f32(terrain_table_number(L, row, "amount", 1)),
				f32(terrain_table_number(L, row, "patchSize", 60)),
			)
			vm.Pop(L)
		}
	}
	vm.Pop(L)
	placement.strata = f32(terrain_table_number(L, table_index, "strata", f64(placement.strata)))
	placement.ripples = f32(terrain_table_number(L, table_index, "ripples", f64(placement.ripples)))
	o.caves = terrain_table_bool(L, table_index, "caves", false)
	o.overhangs = terrain_table_bool(L, table_index, "overhangs", false)
	o.sdf_style = false
	o.flat_shading = terrain_table_bool(L, table_index, "flatShading", false)
	o.sea_level = f32(terrain_table_number(L, table_index, "seaLevel", -TERRAIN_STREAM_HEIGHT_LIMIT))
	if !terrain_heightmap_sanitize(o) {
		return "heightMapSize and heightMapPosition must fit inside the world"
	}
	return ""
}

terrain_heightmap_sanitize :: proc(o: ^Terrain_Chunk_Gen_Options) -> bool {
	placement := &o.height_map
	if placement.source == nil {return true}
	LIMIT :: TERRAIN_STREAM_HEIGHT_LIMIT
	for axis in 0 ..< 3 {
		if !physics_finite_f32(placement.size[axis]) ||
		   !physics_finite_f32(placement.position[axis]) ||
		   abs(placement.position[axis]) > 1e6 {return false}
	}
	if placement.size.x < 16 ||
	   placement.size.z < 16 ||
	   placement.size.x > 262144 ||
	   placement.size.z > 262144 ||
	   placement.size.y <= 0 ||
	   placement.position.y < -LIMIT + 256 ||
	   placement.position.y + placement.size.y > LIMIT - 256 {return false}
	placement.detail = terrain_stream_finite(placement.detail, 0, 0, 32)
	placement.strata = terrain_stream_finite(placement.strata, 0, 0, 1)
	placement.ripples = terrain_stream_finite(placement.ripples, 0, 0, 1)
	placement.rule_count = clamp(placement.rule_count, 0, TERRAIN_PAINT_RULES)
	margin := placement.size.y * 0.12 + placement.detail * 2 + 48
	o.min_y = placement.position.y - margin
	o.max_y = placement.position.y + placement.size.y + margin
	return true
}

terrain_heightmap_macro :: proc(
	placement: ^Terrain_Heightmap_Placement,
) -> (
	pixels: []u8,
	width, depth: int,
) {
	source := placement.source
	if source == nil {return nil, 0, 0}
	index := 0
	for index + 1 < len(source.levels) &&
	    max(source.levels[index].width, source.levels[index].depth) > TERRAIN_MACRO_MAX {index += 1}
	level := &source.levels[index]
	broad := &source.levels[min(index + 3, len(source.levels) - 1)]
	width, depth = level.width, level.depth
	pixels = make([]u8, width * depth * 4)
	step_x := placement.size.x / f32(width)
	step_z := placement.size.z / f32(depth)
	scale := placement.size.y
	for z in 0 ..< depth {
		for x in 0 ..< width {
			at :: proc(level: ^Terrain_Heightmap_Level, x, z: int) -> f32 {
				return level.heights[clamp(z, 0, level.depth - 1) * level.width + clamp(x, 0, level.width - 1)]
			}
			dx := (at(level, x + 1, z) - at(level, x - 1, z)) * scale / (2 * step_x)
			dz := (at(level, x, z + 1) - at(level, x, z - 1)) * scale / (2 * step_z)
			length := 1 / math.sqrt(dx * dx + dz * dz + 1)
			around := terrain_heightmap_level_sample(
				broad,
				(f32(x) + 0.5) / f32(width),
				(f32(z) + 0.5) / f32(depth),
			)
			relief := (at(level, x, z) - around) * scale / (step_x * 7)
			pixel := pixels[(z * width + x) * 4:][:4]
			pixel[0] = u8(clamp(-dx * length * 0.5 + 0.5, 0, 1) * 255 + 0.5)
			pixel[1] = u8(clamp(-dz * length * 0.5 + 0.5, 0, 1) * 255 + 0.5)
			pixel[2] = u8(clamp(0.5 + relief * 0.5, 0, 1) * 255 + 0.5)
			pixel[3] = 255
		}
	}
	return
}

encode_terrain_heightmap :: proc(bytes: ^[dynamic]u8, placement: ^Terrain_Heightmap_Placement) {
	replication_put_string(bytes, placement.source.id)
	for value in placement.position {replication_put_f32(bytes, value)}
	for value in placement.size {replication_put_f32(bytes, value)}
	replication_put_f32(bytes, placement.detail)
	replication_put_f32(bytes, placement.strata)
	replication_put_f32(bytes, placement.ripples)
	append(bytes, u8(placement.rule_count))
	for rule in placement.rules[:placement.rule_count] {
		append(bytes, u8(rule.material))
		for value in ([]f32{rule.min_slope, rule.max_slope, rule.min_y, rule.max_y, rule.amount, rule.patch_size}) {
			replication_put_f32(bytes, value)
		}
	}
}

decode_terrain_heightmap :: proc(
	reader: ^Replication_Reader,
	o: ^Terrain_Chunk_Gen_Options,
) -> bool {
	id := replication_read_string(reader)
	placement: Terrain_Heightmap_Placement
	for &value in placement.position {value = replication_read_f32(reader)}
	for &value in placement.size {value = replication_read_f32(reader)}
	placement.detail = replication_read_f32(reader)
	placement.strata = replication_read_f32(reader)
	placement.ripples = replication_read_f32(reader)
	placement.rule_count = int(replication_read_u8(reader))
	if !reader.valid || placement.rule_count > TERRAIN_PAINT_RULES || !assetstore.Id_Is_Valid(id) {
		reader.valid = false
		return false
	}
	for &rule in placement.rules[:placement.rule_count] {
		rule.material = enums.Material(replication_read_u8(reader))
		for value in ([]^f32{&rule.min_slope, &rule.max_slope, &rule.min_y, &rule.max_y, &rule.amount, &rule.patch_size}) {
			value^ = replication_read_f32(reader)
			if !physics_finite_f32(value^) {reader.valid = false}
		}
		if !enums.Material_Is_Valid(int(rule.material)) {reader.valid = false}
	}
	if !reader.valid {return false}
	uri := assetstore.Make_Uri(id)
	defer delete(uri)
	source, message := terrain_heightmap_load(uri)
	if source == nil {
		fmt.eprintln("[Terrain] could not load the height map:", message)
		return false
	}
	placement.source = source
	placement.serial = source.serial
	o.height_map = placement
	return terrain_heightmap_sanitize(o)
}
