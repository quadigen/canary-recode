package services

import classes "../classes"
import "core:slice"

Replication_Kind_Scatter :: u8(51)
REPLICATION_SCATTER_HEADER :: 18
REPLICATION_SCATTER_CHUNK :: 32 * 1024
REPLICATION_SCATTER_RESET :: u8(1)
REPLICATION_SCATTER_CELL :: u8(2)
REPLICATION_SCATTER_FIRST :: u8(4)

Replication_Scatter_Send :: struct {
	started: bool,
	synced:  u64,
	cells:   map[classes.Scatter_Cell_Key]u64,
	partial: bool,
	key:     classes.Scatter_Cell_Key,
	version: u64,
	offset:  int,
}

replication_clear_scatter_send :: proc(connection: ^Replication_Peer, id: u32) {
	state := connection.scatter[id]
	if state == nil {return}
	delete(state.cells)
	free(state)
	delete_key(&connection.scatter, id)
}

replication_clear_scatter_sends :: proc(connection: ^Replication_Peer) {
	for _, state in connection.scatter {
		delete(state.cells)
		free(state)
	}
	clear(&connection.scatter)
}

replication_send_scatter :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	item: ^Replication_Entity,
) -> bool {
	if item.object.class != &classes.ScatterModel_Class {return true}
	model := cast(^classes.ScatterModel)item.object
	state := connection.scatter[item.id]
	if state == nil {
		state = new(Replication_Scatter_Send)
		connection.scatter[item.id] = state
	}
	payload: [dynamic]u8
	defer delete(payload)
	if !state.started {
		replication_put_u32(&payload, item.id)
		append(&payload, REPLICATION_SCATTER_RESET)
		if !replication_send(service, connection.peer, Replication_Kind_Scatter, payload[:]) {
			return false
		}
		state.started = true
	}
	if state.synced == model.edit_version {return true}

	removed := make([dynamic]u64, 0, len(model.removed))
	defer delete(removed)
	for id in model.removed {append(&removed, id)}
	slice.sort(removed[:])
	if state.partial {
		if model.edit_versions[state.key] == state.version {
			if !replication_send_scatter_cell(service, connection, item, model, state, removed[:]) {
				return false
			}
		} else {
			state.partial = false
		}
	}
	for key, version in model.edit_versions {
		if state.cells[key] == version {continue}
		state.partial = true
		state.key = key
		state.version = version
		state.offset = 0
		if !replication_send_scatter_cell(service, connection, item, model, state, removed[:]) {
			return false
		}
	}
	state.synced = model.edit_version
	return true
}

replication_send_scatter_cell :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	item: ^Replication_Entity,
	model: ^classes.ScatterModel,
	state: ^Replication_Scatter_Send,
	removed: []u64,
) -> bool {
	manual: []classes.Scatter_Placement
	if cell := model.cells[state.key]; cell != nil {manual = cell.manual[:]}
	first := classes.Scatter_Terrain_Id(state.key, 0)
	start, _ := slice.binary_search(removed, first)
	stop := start
	for stop < len(removed) && removed[stop] - first < 4096 {stop += 1}
	total := len(manual) + stop - start
	payload: [dynamic]u8
	defer delete(payload)
	for {
		budget :=
			min(
				replication_remaining_budget(service, connection, Replication_Kind_Scatter) - 5,
				REPLICATION_SCATTER_CHUNK,
			) -
			REPLICATION_SCATTER_HEADER
		if budget < classes.SCATTER_RECORD_SIZE {return false}
		placed := clamp(
			len(manual) - state.offset,
			0,
			budget / classes.SCATTER_RECORD_SIZE,
		)
		cut := 0
		if state.offset + placed >= len(manual) {
			cut = min(
				total - state.offset - placed,
				(budget - placed * classes.SCATTER_RECORD_SIZE) / 2,
			)
		}
		clear(&payload)
		replication_put_u32(&payload, item.id)
		append(
			&payload,
			REPLICATION_SCATTER_CELL |
			(state.offset == 0 ? REPLICATION_SCATTER_FIRST : u8(0)),
		)
		replication_put_u32(&payload, transmute(u32)state.key.x)
		replication_put_u32(&payload, transmute(u32)state.key.y)
		classes.scatter_put(&payload, u16le(placed))
		classes.scatter_put(&payload, u16le(cut))
		for &placement in manual[min(state.offset, len(manual)):][:placed] {
			classes.scatter_put_record(&payload, &placement)
		}
		skip := start + state.offset + placed - len(manual)
		if cut > 0 {
			for id in removed[skip:skip + cut] {classes.scatter_put(&payload, u16le(id - first))}
		}
		if !replication_send(service, connection.peer, Replication_Kind_Scatter, payload[:]) {
			return false
		}
		state.offset += placed + cut
		if state.offset >= total {break}
	}
	state.cells[state.key] = state.version
	state.partial = false
	return true
}

replication_receive_scatter :: proc(
	service: ^ReplicatorService,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote || !service.handshake_complete {return}
	object := replication_entity_object(service, replication_read_u32(reader))
	if !reader.valid || reader.offset >= len(reader.data) {reader.valid = false; return}
	flags := reader.data[reader.offset]
	reader.offset += 1
	if object == nil || object.destroyed || object.class != &classes.ScatterModel_Class {
		reader.offset = len(reader.data)
		return
	}
	model := cast(^classes.ScatterModel)object
	if flags & REPLICATION_SCATTER_RESET != 0 {classes.ScatterModel_Reset(model)}
	if flags & REPLICATION_SCATTER_CELL == 0 {return}

	key: classes.Scatter_Cell_Key
	key.x = transmute(i32)replication_read_u32(reader)
	key.y = transmute(i32)replication_read_u32(reader)
	LIMIT :: i32(classes.SCATTER_CELL_LIMIT)
	if !reader.valid ||
	   key.x < -LIMIT ||
	   key.x >= LIMIT ||
	   key.y < -LIMIT ||
	   key.y >= LIMIT ||
	   len(reader.data) - reader.offset < 4 {reader.valid = false; return}
	placed := int(classes.scatter_take(reader.data, &reader.offset, u16le))
	cut := int(classes.scatter_take(reader.data, &reader.offset, u16le))
	if len(reader.data) - reader.offset != placed * classes.SCATTER_RECORD_SIZE + cut * 2 {
		reader.valid = false
		return
	}
	placements := make([dynamic]classes.Scatter_Placement, 0, placed)
	defer delete(placements)
	for _ in 0 ..< placed {
		placement, ok := classes.scatter_take_record(reader.data, &reader.offset)
		if !ok || classes.Scatter_Cell_Of(placement.position.x, placement.position.z) != key {
			reader.valid = false
			return
		}
		append(&placements, placement)
	}
	indexes := make([dynamic]int, 0, cut)
	defer delete(indexes)
	for _ in 0 ..< cut {
		index := int(classes.scatter_take(reader.data, &reader.offset, u16le))
		if index >= 4096 {reader.valid = false; return}
		append(&indexes, index)
	}
	classes.ScatterModel_Apply_Cell(
		model,
		key,
		flags & REPLICATION_SCATTER_FIRST != 0,
		placements[:],
		indexes[:],
	)
}

