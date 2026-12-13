package services

import classes "../classes"
import datatypes "../datatypes"
import sdl3 "../platform"
import vm "../vm"

click_detector_player :: proc(service: ^UserInputService) -> ^Player {
	if service == nil || service.data_model == nil {return nil}
	players := cast(^Players)DataModel_Get_Service(service.data_model, "Players")
	if players == nil || players.destroyed {return nil}
	return players.local_player
}

click_detector_root_position :: proc(player: ^Player) -> (datatypes.Vector3, bool) {
	if player == nil || player.destroyed || player.character == nil || player.character.destroyed {
		return {}, false
	}
	root := classes.CharacterModel_Root(player.character)
	if root == nil {return {}, false}
	return datatypes.CFrame_Position(classes.Part_Get_Pivot(root)), true
}

click_detector_in_range :: proc(
	d: ^classes.ClickDetector,
	root_position: datatypes.Vector3,
	hit_part: ^classes.Object,
) -> bool {
	if d == nil || d.destroyed {return false}
	anchor, ok := classes.ClickDetector_Anchor_Position(d, hit_part)
	if !ok {return false}
	distance := datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(root_position, anchor))
	return distance <= d.max_activation_distance
}

click_detector_current :: proc(
	service: ^UserInputService,
	mouse: ^Mouse,
) -> ^classes.ClickDetector {
	if service == nil || mouse == nil || mouse.destroyed {return nil}
	player := click_detector_player(service)
	if player == nil || player.destroyed {return nil}
	if mouse.target == nil || mouse.target.destroyed {return nil}

	root_position, ok := click_detector_root_position(player)
	if !ok {return nil}

	detector := classes.ClickDetector_For_Target(mouse.target)
	if detector == nil {return nil}
	if !click_detector_in_range(detector, root_position, mouse.target) {return nil}
	return detector
}

click_detector_still_registered :: proc(mouse: ^Mouse, detector: ^classes.ClickDetector) -> bool {
	if mouse == nil || mouse.signal_registry == nil || detector == nil {return false}
	descriptor := classes.Find_Class(mouse.signal_registry, "ClickDetector")
	if descriptor == nil {return false}
	for object in descriptor.instances {
		if object == &detector.object {return true}
	}
	return false
}

click_detector_send_replicated :: proc(
	service: ^UserInputService,
	d: ^classes.ClickDetector,
	action: classes.ClickDetector_Action,
) {
	if service == nil ||
	   d == nil ||
	   service.data_model == nil ||
	   service.data_model.registry == nil {
		return
	}
	descriptor := Find_Service(service.data_model.registry, "ReplicatorService")
	if descriptor == nil || descriptor.object == nil {return}
	replicator := cast(^ReplicatorService)descriptor.object
	if replicator.mode != .Client || replicator.remote == nil || !replicator.handshake_complete {
		return
	}
	id := d.object.network_id
	if id == 0 {return}

	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, id)
	append(&bytes, u8(action))
	_ = replication_send(replicator, replicator.remote, Replication_Kind_Click_Detector, bytes[:])
}

click_detector_fire :: proc(
	service: ^UserInputService,
	L: ^vm.State,
	player: ^Player,
	d: ^classes.ClickDetector,
	action: classes.ClickDetector_Action,
) {
	if player == nil || player.destroyed {return}
	classes.ClickDetector_Fire(L, d, &player.object, action)
	click_detector_send_replicated(service, d, action)
}

click_detector_apply_cursor :: proc(
	service: ^UserInputService,
	mouse: ^Mouse,
	current: ^classes.ClickDetector,
) {
	if mouse == nil {return}

	if current != nil &&
	   current.cursor_icon != "" &&
	   classes.ClickDetector_Ensure_Cursor_Image(current) {
		if !mouse.click_cursor_hidden {
			_ = sdl3.HideCursor()
			mouse.click_cursor_hidden = true
		}
		return
	}

	if mouse.click_cursor_hidden {
		mouse.click_cursor_hidden = false
		if service == nil || service.mouse_icon_enabled {_ = sdl3.ShowCursor()}
	}

	if current != nil {sdl3.Set_GUI_Cursor(.POINTER)}
}

Click_Detector_Update_Hover :: proc(service: ^UserInputService, L: ^vm.State, mouse: ^Mouse) {
	if service == nil || L == nil || mouse == nil || mouse.destroyed {return}

	player := click_detector_player(service)
	current := click_detector_current(service, mouse)
	previous := mouse.click_hovered

	if previous != nil && !click_detector_still_registered(mouse, previous) {
		mouse.click_hovered = nil
		previous = nil
		if mouse.click_cursor_hidden {
			mouse.click_cursor_hidden = false
			if service.mouse_icon_enabled {_ = sdl3.ShowCursor()}
		}
	}

	if previous == current {
		if current != nil {click_detector_apply_cursor(service, mouse, current)}
		return
	}

	if previous != nil {
		previous.hovered = false
		click_detector_fire(service, L, player, previous, .MouseHoverLeave)
	}

	mouse.click_hovered = current

	if current != nil {
		current.hovered = true
		click_detector_fire(service, L, player, current, .MouseHoverEnter)
	}

	click_detector_apply_cursor(service, mouse, current)
}

Click_Detector_Handle_Press :: proc(
	service: ^UserInputService,
	L: ^vm.State,
	action: classes.ClickDetector_Action,
	sync_hover: bool,
) {
	if service == nil || L == nil {return}

	mouse := User_Input_Service_Mouse(service)
	if mouse == nil || mouse.destroyed {return}

	Mouse_Refresh_Ray(mouse)

	current: ^classes.ClickDetector
	if sync_hover {
		Click_Detector_Update_Hover(service, L, mouse)
		current = mouse.click_hovered
		if current != nil && !click_detector_still_registered(mouse, current) {
			current = nil
		}
	} else {
		current = click_detector_current(service, mouse)
	}
	if current == nil {return}

	player := click_detector_player(service)
	click_detector_fire(service, L, player, current, action)
}

replication_receive_click_detector :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service == nil || service.mode != .Server || peer == nil {return}

	id := replication_read_u32(reader)
	action_value := u32(replication_read_u8(reader))
	if !reader.valid || reader.offset != len(reader.data) || id == 0 || action_value > 3 {
		return
	}

	connection: ^Replication_Peer
	for &candidate in service.peers {
		if candidate.peer == peer {
			connection = &candidate
			break
		}
	}
	if connection == nil || connection.player == nil || connection.player.destroyed {return}

	object := replication_entity_object(service, id)
	if object == nil || object.destroyed || !classes.Is_A(object, "ClickDetector") {
		return
	}
	detector := cast(^classes.ClickDetector)object
	action := classes.ClickDetector_Action(u8(action_value))

	if action != .MouseHoverLeave {
		root_position, ok := click_detector_root_position(connection.player)
		if !ok || !click_detector_in_range(detector, root_position, nil) {return}
	}

	classes.ClickDetector_Fire(L, detector, &connection.player.object, action)
}
