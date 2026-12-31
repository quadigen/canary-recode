package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:encoding/base64"
import "core:math"
import "core:slice"
import "core:strings"

SCATTER_CELL :: f64(256)
SCATTER_CELL_LIMIT :: 1 << 19
SCATTER_TERRAIN_BIT :: u64(1) << 52
SCATTER_MAX_DENSITY :: 500
SCATTER_MAX_SCALE :: 64
SCATTER_DATA_VERSION :: u8(1)
SCATTER_RECORD_SIZE :: 33
SCATTER_MAX_QUERY_RADIUS :: 1024

ScatterModel_Class := Class_Info {
	name   = "ScatterModel",
	parent = &Model_Class,
}

Scatter_Cell_Key :: [2]i32

Scatter_Placement :: struct {
	id:       u64,
	position: [3]f64,
	rotation: [9]f32,
	scale:    f32,
	variant:  u8,
	hidden:   bool,
}

Scatter_Cell :: struct {
	key:           Scatter_Cell_Key,
	manual:        [dynamic]Scatter_Placement,
	terrain:       [dynamic]Scatter_Placement,
	terrain_ready: bool,
	queued:        bool,
	version:       u64,
	edit_serial:   u64,
}

ScatterModel :: struct {
	using model:        Model,
	serial:             u64,
	cells:              map[Scatter_Cell_Key]^Scatter_Cell,
	manual_cells:       map[u64]Scatter_Cell_Key,
	removed:            map[u64]bool,
	edit_version:       u64,
	edit_versions:      map[Scatter_Cell_Key]u64,
	next_id:            u64,
	rules_version:      u64,
	content_version:    u64,
	data:               string,
	data_valid:         bool,
	runtime:            rawptr,
	render_distance:    f64,
	far_distance:       f64,
	shadow_distance:    f64,
	collision_distance: f64,
	show_templates:     bool,
	on_terrain:         bool,
	density:            f64,
	seed:               i64,
	clumping:           f64,
	surfaces:           string,
	min_height:         f64,
	max_height:         f64,
	max_slope:          f64,
	min_scale:          f64,
	max_scale:          f64,
	align_to_slope:     bool,
	sink:               f64,
}

ScatterModel_Runtime_Release: proc(model: ^ScatterModel)
ScatterModel_Fill_Area: proc(model: ^ScatterModel, center: datatypes.Vector3, radius: f64)

scatter_serial: u64

scatter_next_serial :: proc() -> u64 {
	scatter_serial += 1
	return scatter_serial
}

Scatter_Content_Serial :: proc() -> u64 {return scatter_serial}

ScatterModel_Touch :: proc(model: ^ScatterModel) {
	model.content_version = scatter_next_serial()
}

scatter_rules_changed :: proc(model: ^ScatterModel) {
	model.rules_version = scatter_next_serial()
	model.content_version = model.rules_version
}

scatter_placements_changed :: proc(model: ^ScatterModel) {
	model.data_valid = false
	ScatterModel_Touch(model)
}

scatter_model_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	scatter := new(ScatterModel)
	scatter.model = Model_Init()
	scatter.object = Object_Init(&ScatterModel_Class, "ScatterModel")
	scatter.streaming_mode = .Persistent
	scatter.serial = scatter_next_serial()
	scatter.render_distance = 2048
	scatter.far_distance = 400
	scatter.shadow_distance = 256
	scatter.collision_distance = 96
	scatter.density = 4
	scatter.seed = 1
	scatter.clumping = 0.5
	scatter.surfaces = strings.clone("Grass, LeafyGrass")
	scatter.min_height = -8192
	scatter.max_height = 8192
	scatter.max_slope = 35
	scatter.min_scale = 0.8
	scatter.max_scale = 1.3
	scatter.sink = 0.5
	scatter_rules_changed(scatter)
	return &scatter.object
}

scatter_clear_cells :: proc(model: ^ScatterModel) {
	for _, cell in model.cells {
		delete(cell.manual)
		delete(cell.terrain)
		free(cell)
	}
	clear(&model.cells)
	clear(&model.manual_cells)
}

scatter_model_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	model := cast(^ScatterModel)object
	if model.runtime != nil && ScatterModel_Runtime_Release != nil {
		ScatterModel_Runtime_Release(model)
	}
	scatter_clear_cells(model)
	delete(model.cells)
	delete(model.manual_cells)
	delete(model.removed)
	delete(model.edit_versions)
	delete(model.data)
	delete(model.surfaces)
	Object_Destroy(object)
	free(model)
}

scatter_model_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^ScatterModel)source, cast(^ScatterModel)destination
	Model_clone(source, destination)
	dst.render_distance = src.render_distance
	dst.far_distance = src.far_distance
	dst.shadow_distance = src.shadow_distance
	dst.collision_distance = src.collision_distance
	dst.show_templates = src.show_templates
	dst.on_terrain = src.on_terrain
	dst.density = src.density
	dst.seed = src.seed
	dst.clumping = src.clumping
	delete(dst.surfaces)
	dst.surfaces = strings.clone(src.surfaces)
	dst.min_height, dst.max_height = src.min_height, src.max_height
	dst.max_slope = src.max_slope
	dst.min_scale, dst.max_scale = src.min_scale, src.max_scale
	dst.align_to_slope = src.align_to_slope
	dst.sink = src.sink
	_ = ScatterModel_Decode(dst, ScatterModel_Encode(src))
	scatter_rules_changed(dst)
}

Scatter_Cell_Of :: proc(x, z: f64) -> Scatter_Cell_Key {
	LIMIT :: f64(SCATTER_CELL_LIMIT - 1)
	return {
		i32(clamp(math.floor(x / SCATTER_CELL), -LIMIT, LIMIT)),
		i32(clamp(math.floor(z / SCATTER_CELL), -LIMIT, LIMIT)),
	}
}

Scatter_Terrain_Id :: proc(key: Scatter_Cell_Key, index: int) -> u64 {
	return(
		SCATTER_TERRAIN_BIT |
		u64(int(key.x) + SCATTER_CELL_LIMIT) << 32 |
		u64(int(key.y) + SCATTER_CELL_LIMIT) << 12 |
		u64(index) \
	)
}

Scatter_Terrain_Cell :: proc(id: u64) -> Scatter_Cell_Key {
	return {
		i32(int(id >> 32 & 0xFFFFF) - SCATTER_CELL_LIMIT),
		i32(int(id >> 12 & 0xFFFFF) - SCATTER_CELL_LIMIT),
	}
}

ScatterModel_Get_Cell :: proc(model: ^ScatterModel, key: Scatter_Cell_Key) -> ^Scatter_Cell {
	if cell := model.cells[key]; cell != nil {return cell}
	cell := new(Scatter_Cell)
	cell.key = key
	cell.version = scatter_next_serial()
	model.cells[key] = cell
	return cell
}

ScatterModel_Drop_Cell :: proc(model: ^ScatterModel, cell: ^Scatter_Cell) {
	delete_key(&model.cells, cell.key)
	delete(cell.manual)
	delete(cell.terrain)
	free(cell)
}

scatter_mark_edit :: proc(model: ^ScatterModel, key: Scatter_Cell_Key) {
	model.edit_version = scatter_next_serial()
	model.edit_versions[key] = model.edit_version
}

scatter_store :: proc(model: ^ScatterModel, placement: Scatter_Placement) {
	key := Scatter_Cell_Of(placement.position.x, placement.position.z)
	cell := ScatterModel_Get_Cell(model, key)
	append(&cell.manual, placement)
	cell.version = scatter_next_serial()
	model.manual_cells[placement.id] = key
	scatter_mark_edit(model, key)
}

ScatterModel_Add :: proc(
	model: ^ScatterModel,
	frame: datatypes.CFrame,
	scale: f32,
	variant: u8,
) -> u64 {
	model.next_id += 1
	scatter_store(
		model,
		{
			id = model.next_id,
			position = {frame.x, frame.y, frame.z},
			rotation = {
				f32(frame.r00),
				f32(frame.r01),
				f32(frame.r02),
				f32(frame.r10),
				f32(frame.r11),
				f32(frame.r12),
				f32(frame.r20),
				f32(frame.r21),
				f32(frame.r22),
			},
			scale = scale,
			variant = variant,
		},
	)
	scatter_placements_changed(model)
	return model.next_id
}

ScatterModel_Find :: proc(model: ^ScatterModel, id: u64) -> ^Scatter_Placement {
	if id & SCATTER_TERRAIN_BIT != 0 {
		if model.removed[id] {return nil}
		cell := model.cells[Scatter_Terrain_Cell(id)]
		if cell == nil {return nil}
		for &placement in cell.terrain {
			if placement.id == id {return nil if placement.hidden else &placement}
		}
		return nil
	}
	key, found := model.manual_cells[id]
	if !found {return nil}
	for &placement in model.cells[key].manual {if placement.id == id {return &placement}}
	return nil
}

ScatterModel_Remove :: proc(model: ^ScatterModel, id: u64) -> bool {
	placement := ScatterModel_Find(model, id)
	if placement == nil {return false}
	if id & SCATTER_TERRAIN_BIT != 0 {
		model.removed[id] = true
		placement.hidden = true
		model.cells[Scatter_Terrain_Cell(id)].version = scatter_next_serial()
		scatter_mark_edit(model, Scatter_Terrain_Cell(id))
	} else {
		cell := model.cells[model.manual_cells[id]]
		scatter_mark_edit(model, cell.key)
		for entry, index in cell.manual {
			if entry.id == id {unordered_remove(&cell.manual, index); break}
		}
		cell.version = scatter_next_serial()
		delete_key(&model.manual_cells, id)
	}
	scatter_placements_changed(model)
	return true
}

ScatterModel_Clear :: proc(model: ^ScatterModel) {
	for _, cell in model.cells {
		if len(cell.manual) == 0 {continue}
		clear(&cell.manual)
		cell.version = scatter_next_serial()
		scatter_mark_edit(model, cell.key)
	}
	clear(&model.manual_cells)
	scatter_placements_changed(model)
}

scatter_restore_removed :: proc(model: ^ScatterModel) {
	for id in model.removed {scatter_mark_edit(model, Scatter_Terrain_Cell(id))}
	clear(&model.removed)
	scatter_sync_removed(model)
}

scatter_sync_removed :: proc(model: ^ScatterModel) {
	for _, cell in model.cells {scatter_sync_removed_cell(model, cell)}
}

scatter_sync_removed_cell :: proc(model: ^ScatterModel, cell: ^Scatter_Cell) {
	changed := false
	for &placement in cell.terrain {
		hidden := model.removed[placement.id]
		if hidden != placement.hidden {placement.hidden, changed = hidden, true}
	}
	if changed {cell.version = scatter_next_serial()}
	cell.edit_serial = 0
}

ScatterModel_Reset :: proc(model: ^ScatterModel) {
	ScatterModel_Clear(model)
	scatter_restore_removed(model)
}

ScatterModel_Apply_Cell :: proc(
	model: ^ScatterModel,
	key: Scatter_Cell_Key,
	first: bool,
	placements: []Scatter_Placement,
	removed: []int,
) {
	if first {
		if cell := model.cells[key]; cell != nil {
			for placement in cell.manual {delete_key(&model.manual_cells, placement.id)}
			clear(&cell.manual)
			cell.version = scatter_next_serial()
		}
		if len(model.removed) > 0 {
			for index in 0 ..< 4096 {delete_key(&model.removed, Scatter_Terrain_Id(key, index))}
		}
	}
	for placement in placements {
		if placement.id in model.manual_cells {_ = ScatterModel_Remove(model, placement.id)}
		scatter_store(model, placement)
		model.next_id = max(model.next_id, placement.id)
	}
	for index in removed {model.removed[Scatter_Terrain_Id(key, index)] = true}
	if cell := model.cells[key]; cell != nil {scatter_sync_removed_cell(model, cell)}
	scatter_placements_changed(model)
}

ScatterModel_Is_Template :: proc(object: ^Object) -> bool {
	return(
		object != nil &&
		!object.destroyed &&
		(Is_A_Class(object, &Part_Class) ||
				Is_A_Class(object, &Model_Class) ||
				Is_A_Class(object, &Folder_Class)) \
	)
}

ScatterModel_Variant_Count :: proc(model: ^ScatterModel) -> int {
	count := 0
	for child in model.children {if ScatterModel_Is_Template(child) {count += 1}}
	return count
}

ScatterModel_Variant_Of :: proc(placement: ^Scatter_Placement, count: int) -> int {
	if count <= 0 {return 0}
	if placement.variant > 0 {return (int(placement.variant) - 1) % count}
	hash := placement.id * 0x9E3779B97F4A7C15
	return int((hash >> 33) % u64(count))
}

ScatterModel_Collect_Parts :: proc(object: ^Object, near, far: ^[dynamic]^Part, inside_far := false) {
	if object == nil || object.destroyed {return}
	if Is_A_Class(object, &Part_Class) {append(far if inside_far else near, cast(^Part)object)}
	for child in object.children {
		if child == nil || child.destroyed {continue}
		ScatterModel_Collect_Parts(child, near, far, inside_far || child.name == "Far")
	}
}

ScatterModel_Part_Bounds :: proc(parts: []^Part) -> (low, high: datatypes.Vector3) {
	for part, index in parts {
		cf, size := part.cframe, part.size
		extent := datatypes.Vector3 {
			(abs(cf.r00) * size.x + abs(cf.r01) * size.y + abs(cf.r02) * size.z) / 2,
			(abs(cf.r10) * size.x + abs(cf.r11) * size.y + abs(cf.r12) * size.z) / 2,
			(abs(cf.r20) * size.x + abs(cf.r21) * size.y + abs(cf.r22) * size.z) / 2,
		}
		a := datatypes.Vector3{cf.x - extent.x, cf.y - extent.y, cf.z - extent.z}
		b := datatypes.Vector3{cf.x + extent.x, cf.y + extent.y, cf.z + extent.z}
		if index == 0 {low, high = a, b; continue}
		low = {min(low.x, a.x), min(low.y, a.y), min(low.z, a.z)}
		high = {max(high.x, b.x), max(high.y, b.y), max(high.z, b.z)}
	}
	return
}

scatter_variant_heights :: proc(model: ^ScatterModel) -> [dynamic]f64 {
	heights: [dynamic]f64
	near, far: [dynamic]^Part
	defer delete(near)
	defer delete(far)
	for child in model.children {
		if !ScatterModel_Is_Template(child) {continue}
		clear(&near)
		clear(&far)
		ScatterModel_Collect_Parts(child, &near, &far)
		low, high := ScatterModel_Part_Bounds(near[:])
		append(&heights, high.y - low.y)
	}
	return heights
}

Scatter_Hit :: struct {
	id:       u64,
	distance: f64,
}

ScatterModel_Query :: proc(
	model: ^ScatterModel,
	center: datatypes.Vector3,
	radius: f64,
) -> [dynamic]Scatter_Hit {
	hits: [dynamic]Scatter_Hit
	if model.on_terrain && ScatterModel_Fill_Area != nil {ScatterModel_Fill_Area(model, center, radius)}
	heights := scatter_variant_heights(model)
	defer delete(heights)
	low := Scatter_Cell_Of(center.x - radius, center.z - radius)
	high := Scatter_Cell_Of(center.x + radius, center.z + radius)
	for x in low.x ..= high.x {
		for z in low.y ..= high.y {
			cell := model.cells[{x, z}]
			if cell == nil {continue}
			for list in ([2][]Scatter_Placement{cell.manual[:], cell.terrain[:]}) {
				for &placement in list {
					if placement.hidden {continue}
					height: f64
					if len(heights) > 0 {
						height =
							heights[ScatterModel_Variant_Of(&placement, len(heights))] *
							f64(placement.scale)
					}
					up := [3]f64 {
						f64(placement.rotation[1]),
						f64(placement.rotation[4]),
						f64(placement.rotation[7]),
					}
					offset := [3]f64{center.x, center.y, center.z} - placement.position
					along := clamp(
						offset.x * up.x + offset.y * up.y + offset.z * up.z,
						0,
						max(height, 0),
					)
					rest := offset - up * along
					distance := math.sqrt(rest.x * rest.x + rest.y * rest.y + rest.z * rest.z)
					if distance <= radius {append(&hits, Scatter_Hit{placement.id, distance})}
				}
			}
		}
	}
	slice.sort_by(hits[:], proc(a, b: Scatter_Hit) -> bool {
		return a.distance < b.distance || (a.distance == b.distance && a.id < b.id)
	})
	return hits
}

scatter_put :: proc(bytes: ^[dynamic]u8, value: $T) {
	raw := transmute([size_of(T)]u8)value
	append(bytes, ..raw[:])
}

scatter_take :: proc(bytes: []u8, offset: ^int, $T: typeid) -> T {
	raw: [size_of(T)]u8
	copy(raw[:], bytes[offset^:][:size_of(T)])
	offset^ += size_of(T)
	return transmute(T)raw
}

scatter_put_record :: proc(bytes: ^[dynamic]u8, placement: ^Scatter_Placement) {
	scatter_put(bytes, u32le(placement.id))
	for axis in placement.position {scatter_put(bytes, f32le(axis))}
	for slot in ([6]int{0, 3, 6, 1, 4, 7}) {
		scatter_put(bytes, i16le(math.round(clamp(placement.rotation[slot], -1, 1) * 32767)))
	}
	scatter_put(bytes, f32le(placement.scale))
	append(bytes, placement.variant)
}

scatter_take_record :: proc(
	bytes: []u8,
	offset: ^int,
) -> (
	placement: Scatter_Placement,
	ok: bool,
) {
	placement.id = u64(scatter_take(bytes, offset, u32le))
	for &axis in placement.position {
		axis = f64(scatter_take(bytes, offset, f32le))
		if math.is_nan(axis) || math.is_inf(axis) {return}
	}
	right, up: [3]f32
	for &axis in right {axis = f32(scatter_take(bytes, offset, i16le)) / 32767}
	for &axis in up {axis = f32(scatter_take(bytes, offset, i16le)) / 32767}
	back := [3]f32 {
		right.y * up.z - right.z * up.y,
		right.z * up.x - right.x * up.z,
		right.x * up.y - right.y * up.x,
	}
	placement.rotation = {
		right.x,
		up.x,
		back.x,
		right.y,
		up.y,
		back.y,
		right.z,
		up.z,
		back.z,
	}
	placement.scale = f32(scatter_take(bytes, offset, f32le))
	placement.variant = bytes[offset^]
	offset^ += 1
	ok = placement.id != 0 && placement.scale > 0 && placement.scale <= SCATTER_MAX_SCALE
	return
}

ScatterModel_Encode :: proc(model: ^ScatterModel) -> string {
	if model.data_valid {return model.data}
	delete(model.data)
	model.data = ""
	model.data_valid = true
	if len(model.manual_cells) == 0 && len(model.removed) == 0 {return ""}
	bytes := make([dynamic]u8, 0, 9 + len(model.manual_cells) * SCATTER_RECORD_SIZE)
	defer delete(bytes)
	append(&bytes, SCATTER_DATA_VERSION)
	scatter_put(&bytes, u32le(len(model.manual_cells)))
	scatter_put(&bytes, u32le(len(model.removed)))
	ids := make([dynamic]u64, 0, len(model.manual_cells))
	defer delete(ids)
	for id in model.manual_cells {append(&ids, id)}
	slice.sort(ids[:])
	for id in ids {
		placement := ScatterModel_Find(model, id)
		scatter_put_record(&bytes, placement)
	}
	clear(&ids)
	for id in model.removed {append(&ids, id)}
	slice.sort(ids[:])
	for id in ids {scatter_put(&bytes, u64le(id))}
	encoded, _ := base64.encode(bytes[:])
	model.data = encoded
	return model.data
}

ScatterModel_Decode :: proc(model: ^ScatterModel, data: string) -> bool {
	bytes: []u8
	if len(data) > 0 {
		decoded, err := base64.decode(data)
		if err != nil {return false}
		bytes = decoded
	}
	defer delete(bytes)
	count, removed := 0, 0
	offset := 0
	if len(bytes) > 0 {
		if len(bytes) < 9 || bytes[0] != SCATTER_DATA_VERSION {return false}
		offset = 1
		count = int(scatter_take(bytes, &offset, u32le))
		removed = int(scatter_take(bytes, &offset, u32le))
		if len(bytes) != 9 + count * SCATTER_RECORD_SIZE + removed * 8 {return false}
	}
	placements := make([dynamic]Scatter_Placement, 0, count)
	defer delete(placements)
	for _ in 0 ..< count {
		placement, ok := scatter_take_record(bytes, &offset)
		if !ok {return false}
		append(&placements, placement)
	}
	ScatterModel_Clear(model)
	scatter_restore_removed(model)
	for placement in placements {
		if placement.id in model.manual_cells {continue}
		scatter_store(model, placement)
		model.next_id = max(model.next_id, placement.id)
	}
	for _ in 0 ..< removed {
		id := u64(scatter_take(bytes, &offset, u64le))
		if id & SCATTER_TERRAIN_BIT == 0 {continue}
		model.removed[id] = true
		scatter_mark_edit(model, Scatter_Terrain_Cell(id))
	}
	scatter_sync_removed(model)
	scatter_placements_changed(model)
	return true
}

scatter_model_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	model := cast(^ScatterModel)object
	switch key {
	case "RenderDistance":
		vm.PushNumber(L, model.render_distance)
	case "FarDistance":
		vm.PushNumber(L, model.far_distance)
	case "ShadowDistance":
		vm.PushNumber(L, model.shadow_distance)
	case "CollisionDistance":
		vm.PushNumber(L, model.collision_distance)
	case "ShowTemplates":
		vm.PushBoolean(L, model.show_templates)
	case "OnTerrain":
		vm.PushBoolean(L, model.on_terrain)
	case "Density":
		vm.PushNumber(L, model.density)
	case "Seed":
		vm.PushNumber(L, f64(model.seed))
	case "Clumping":
		vm.PushNumber(L, model.clumping)
	case "Surfaces":
		vm.PushString(L, model.surfaces)
	case "MinHeight":
		vm.PushNumber(L, model.min_height)
	case "MaxHeight":
		vm.PushNumber(L, model.max_height)
	case "MaxSlope":
		vm.PushNumber(L, model.max_slope)
	case "MinScale":
		vm.PushNumber(L, model.min_scale)
	case "MaxScale":
		vm.PushNumber(L, model.max_scale)
	case "AlignToSlope":
		vm.PushBoolean(L, model.align_to_slope)
	case "Sink":
		vm.PushNumber(L, model.sink)
	case "PlacementData":
		vm.PushString(L, ScatterModel_Encode(model))
	case "InstanceCount":
		vm.PushNumber(L, f64(len(model.manual_cells)))
	case "AddInstance",
	     "AddInstances",
	     "RemoveInstance",
	     "RemoveInstances",
	     "SetInstance",
	     "GetInstance",
	     "FindInstances",
	     "ClearInstances":
		vm.PushUserdataMethod(L, key)
	case:
		return model_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}

scatter_model_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	model := cast(^ScatterModel)object
	switch key {
	case "RenderDistance",
	     "FarDistance",
	     "ShadowDistance",
	     "CollisionDistance",
	     "Density",
	     "Seed",
	     "Clumping",
	     "MinHeight",
	     "MaxHeight",
	     "MaxSlope",
	     "MinScale",
	     "MaxScale",
	     "Sink":
		value := vm.ArgNumber(L, index)
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "ScatterModel numbers must be finite")
			return true
		}
		switch key {
		case "RenderDistance":
			model.render_distance = clamp(value, 0, 16384)
			ScatterModel_Touch(model)
			return true
		case "FarDistance":
			model.far_distance = clamp(value, 0, 16384)
			ScatterModel_Touch(model)
			return true
		case "ShadowDistance":
			model.shadow_distance = clamp(value, 0, 4096)
			ScatterModel_Touch(model)
			return true
		case "CollisionDistance":
			model.collision_distance = clamp(value, 0, 512)
			ScatterModel_Touch(model)
			return true
		case "Density":
			model.density = clamp(value, 0, SCATTER_MAX_DENSITY)
		case "Seed":
			model.seed = i64(clamp(value, -9007199254740991, 9007199254740991))
		case "Clumping":
			model.clumping = clamp(value, 0, 1)
		case "MinHeight":
			model.min_height = value
		case "MaxHeight":
			model.max_height = value
		case "MaxSlope":
			model.max_slope = clamp(value, 0, 90)
		case "MinScale":
			model.min_scale = clamp(value, 0.01, SCATTER_MAX_SCALE)
		case "MaxScale":
			model.max_scale = clamp(value, 0.01, SCATTER_MAX_SCALE)
		case "Sink":
			model.sink = clamp(value, -1000, 1000)
		}
		scatter_rules_changed(model)
	case "ShowTemplates":
		model.show_templates = vm.ArgBoolean(L, index)
		Render_Static_Invalidate(object.signal_registry)
	case "OnTerrain":
		model.on_terrain = vm.ArgBoolean(L, index)
		scatter_rules_changed(model)
	case "AlignToSlope":
		model.align_to_slope = vm.ArgBoolean(L, index)
		scatter_rules_changed(model)
	case "Surfaces":
		surfaces := strings.clone(vm.ArgString(L, index))
		delete(model.surfaces)
		model.surfaces = surfaces
		scatter_rules_changed(model)
	case "PlacementData":
		data := vm.ArgString(L, index)
		if model.data_valid && data == model.data {return true}
		if !ScatterModel_Decode(model, data) {
			_ = vm.RaiseError(L, "PlacementData is not valid ScatterModel placement data")
		}
	case:
		return model_set(L, object, datatype_registry, enum_registry, key, index)
	}
	return true
}

scatter_arg_frame :: proc(
	L: ^vm.State,
	index: int,
	registry: ^datatypes.Registry,
) -> (
	frame: datatypes.CFrame,
	ok: bool,
) {
	if vm.TypeOf(L, index) == .Vector {
		frame = datatypes.CFrame_New_Position(datatypes.Arg_Vector3(L, index))
	} else {
		frame = datatypes.Arg_CFrame(L, index, registry)
	}
	for value in ([12]f64 {
			frame.x,
			frame.y,
			frame.z,
			frame.r00,
			frame.r01,
			frame.r02,
			frame.r10,
			frame.r11,
			frame.r12,
			frame.r20,
			frame.r21,
			frame.r22,
		}) {
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "ScatterModel positions must be finite")
			return
		}
	}
	return frame, true
}

scatter_arg_scale :: proc(L: ^vm.State, index: int) -> (f32, bool) {
	scale := vm.ArgOptionalNumber(L, index, 1)
	if !(scale > 0 && scale <= SCATTER_MAX_SCALE) {
		_ = vm.RaiseError(L, "scale must be greater than 0 and at most 64")
		return 0, false
	}
	return f32(scale), true
}

scatter_arg_variant :: proc(L: ^vm.State, index: int) -> (u8, bool) {
	variant := vm.ArgOptionalNumber(L, index, 0)
	if !(variant >= 0 && variant <= 255) || variant != math.floor(variant) {
		_ = vm.RaiseError(L, "variant must be between 1 and 255, or nil")
		return 0, false
	}
	return u8(variant), true
}

scatter_arg_id :: proc(L: ^vm.State, index: int) -> u64 {
	value := vm.ArgNumber(L, index)
	return u64(value) if value >= 1 && value < 9007199254740992 else 0
}

scatter_arg_radius :: proc(L: ^vm.State, index: int) -> (f64, bool) {
	radius := vm.ArgNumber(L, index)
	if !(radius >= 0 && radius <= SCATTER_MAX_QUERY_RADIUS) {
		_ = vm.RaiseError(L, "radius must be between 0 and 1024")
		return 0, false
	}
	return radius, true
}

scatter_model_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	model := cast(^ScatterModel)object
	switch method {
	case "AddInstance":
		frame, frame_ok := scatter_arg_frame(L, 2, datatype_registry)
		if !frame_ok {return 0, true}
		scale, scale_ok := scatter_arg_scale(L, 3)
		if !scale_ok {return 0, true}
		variant, variant_ok := scatter_arg_variant(L, 4)
		if !variant_ok {return 0, true}
		vm.PushNumber(L, f64(ScatterModel_Add(model, frame, scale, variant)))
		return 1, true

	case "AddInstances":
		if !vm.IsTable(L, 2) {
			return vm.RaiseError(L, "AddInstances expects an array of CFrames or positions"), true
		}
		scale, scale_ok := scatter_arg_scale(L, 3)
		if !scale_ok {return 0, true}
		variant, variant_ok := scatter_arg_variant(L, 4)
		if !variant_ok {return 0, true}
		count := vm.RawLen(L, 2)
		vm.NewTable(L, count)
		result := vm.StackTop(L)
		for index in 1 ..= count {
			_ = vm.RawGetIndex(L, 2, index)
			frame, frame_ok := scatter_arg_frame(L, vm.StackTop(L), datatype_registry)
			if !frame_ok {return 0, true}
			vm.SetStackTop(L, result)
			vm.PushNumber(L, f64(ScatterModel_Add(model, frame, scale, variant)))
			vm.RawSetIndex(L, result, index)
		}
		return 1, true

	case "SetInstance":
		id := scatter_arg_id(L, 2)
		frame, frame_ok := scatter_arg_frame(L, 3, datatype_registry)
		if !frame_ok {return 0, true}
		placement := ScatterModel_Find(model, id)
		if placement == nil || id & SCATTER_TERRAIN_BIT != 0 {
			vm.PushBoolean(L, false)
			return 1, true
		}
		scale := placement.scale
		if !vm.IsNoneOrNil(L, 4) {
			ok: bool
			scale, ok = scatter_arg_scale(L, 4)
			if !ok {return 0, true}
		}
		variant := placement.variant
		_ = ScatterModel_Remove(model, id)
		next := model.next_id
		model.next_id = id - 1
		_ = ScatterModel_Add(model, frame, scale, variant)
		model.next_id = next
		vm.PushBoolean(L, true)
		return 1, true

	case "RemoveInstance":
		vm.PushBoolean(L, ScatterModel_Remove(model, scatter_arg_id(L, 2)))
		return 1, true

	case "RemoveInstances":
		center := datatypes.Arg_Vector3(L, 2)
		radius, ok := scatter_arg_radius(L, 3)
		if !ok {return 0, true}
		hits := ScatterModel_Query(model, center, radius)
		defer delete(hits)
		for hit in hits {_ = ScatterModel_Remove(model, hit.id)}
		vm.PushNumber(L, f64(len(hits)))
		return 1, true

	case "GetInstance":
		placement := ScatterModel_Find(model, scatter_arg_id(L, 2))
		if placement == nil {
			vm.PushNil(L)
			return 1, true
		}
		r := placement.rotation
		datatypes.Push_CFrame(
			L,
			datatype_registry,
			datatypes.CFrame {
				x = placement.position.x,
				y = placement.position.y,
				z = placement.position.z,
				r00 = f64(r[0]),
				r01 = f64(r[1]),
				r02 = f64(r[2]),
				r10 = f64(r[3]),
				r11 = f64(r[4]),
				r12 = f64(r[5]),
				r20 = f64(r[6]),
				r21 = f64(r[7]),
				r22 = f64(r[8]),
			},
		)
		vm.PushNumber(L, f64(placement.scale))
		vm.PushNumber(
			L,
			f64(ScatterModel_Variant_Of(placement, ScatterModel_Variant_Count(model)) + 1),
		)
		return 3, true

	case "FindInstances":
		center := datatypes.Arg_Vector3(L, 2)
		radius, ok := scatter_arg_radius(L, 3)
		if !ok {return 0, true}
		hits := ScatterModel_Query(model, center, radius)
		defer delete(hits)
		vm.NewTable(L, len(hits))
		result := vm.StackTop(L)
		for hit, index in hits {
			vm.PushNumber(L, f64(hit.id))
			vm.RawSetIndex(L, result, index + 1)
		}
		return 1, true

	case "ClearInstances":
		ScatterModel_Clear(model)
		scatter_restore_removed(model)
		scatter_placements_changed(model)
		return 0, true
	}
	return model_namecall(L, object, datatype_registry, enum_registry, method)
}

Register_ScatterModel :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ScatterModel_Class,
		scatter_model_construct,
		scatter_model_destroy,
		clone = scatter_model_clone,
		get = scatter_model_get,
		set = scatter_model_set,
		namecall = scatter_model_namecall,
		parallel_get = model_parallel_get,
		parallel_namecall = model_parallel_namecall,
		properties = []string {
			"RenderDistance",
			"FarDistance",
			"ShadowDistance",
			"CollisionDistance",
			"ShowTemplates",
			"OnTerrain",
			"Density",
			"Seed",
			"Clumping",
			"Surfaces",
			"MinHeight",
			"MaxHeight",
			"MaxSlope",
			"MinScale",
			"MaxScale",
			"AlignToSlope",
			"Sink",
			"PlacementData",
		},
		methods = []string {
			"AddInstance",
			"AddInstances",
			"SetInstance",
			"RemoveInstance",
			"RemoveInstances",
			"GetInstance",
			"FindInstances",
			"ClearInstances",
		},
	)
}
