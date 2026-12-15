package services

import classes "../classes"
import datatypes "../datatypes"
import vm "../vm"
import "core:math"

proximity_prompt_registry :: proc(service: ^UserInputService) -> ^classes.Registry {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {
		return nil
	}
	return service.data_model.registry.classes
}

proximity_prompt_descriptor :: proc(service: ^UserInputService) -> ^classes.Class_Descriptor {
	registry := proximity_prompt_registry(service)
	if registry == nil {return nil}
	return classes.Find_Class(registry, "ProximityPrompt")
}

proximity_prompt_still_registered :: proc(
	service: ^UserInputService,
	prompt: ^classes.ProximityPrompt,
) -> bool {
	if prompt == nil {return false}
	descriptor := proximity_prompt_descriptor(service)
	if descriptor == nil {return false}
	for object in descriptor.instances {
		if object == &prompt.object {return true}
	}
	return false
}

proximity_prompt_send_triggered :: proc(
	service: ^UserInputService,
	prompt: ^classes.ProximityPrompt,
) {
	if service == nil ||
	   prompt == nil ||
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
	id := prompt.object.network_id
	if id == 0 {return}

	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_u32(&bytes, id)
	_ = replication_send(
		replicator,
		replicator.remote,
		Replication_Kind_Proximity_Prompt,
		bytes[:],
	)
}

proximity_prompt_hide :: proc(
	service: ^UserInputService,
	L: ^vm.State,
	player: ^Player,
	prompt: ^classes.ProximityPrompt,
) {
	if prompt == nil {return}
	prompt.shown = false
	if prompt.holding {
		prompt.holding = false
		prompt.hold_progress = 0
		if player != nil && !player.destroyed {
			classes.ProximityPrompt_Fire(L, prompt, &player.object, .PromptButtonHoldEnded)
		}
	}
	prompt.key_was_down = false
	classes.ProximityPrompt_Set_UI_Visible(prompt, nil, false)
	if player != nil && !player.destroyed {
		classes.ProximityPrompt_Fire(L, prompt, &player.object, .PromptHidden)
	}
}

Proximity_Prompt_Update :: proc(service: ^UserInputService, L: ^vm.State, delta_time: f32) {
	if service == nil || L == nil {return}

	player := click_detector_player(service)
	previous := service.proximity_current
	if previous != nil && !proximity_prompt_still_registered(service, previous) {
		service.proximity_current = nil
		previous = nil
	}

	current: ^classes.ProximityPrompt
	anchor_part: ^classes.Object
	if player != nil && !player.destroyed {
		if root_position, ok := click_detector_root_position(player); ok {
			if descriptor := proximity_prompt_descriptor(service); descriptor != nil {
				best_distance := math.F64_MAX
				for object in descriptor.instances {
					if object == nil || object.destroyed {continue}
					prompt := cast(^classes.ProximityPrompt)object
					if !prompt.enabled {continue}
					anchor, part, anchor_ok := classes.ProximityPrompt_Anchor_Position(prompt)
					if !anchor_ok {continue}
					distance := datatypes.Vec3_Magnitude(
						datatypes.Vec3_Subtract(root_position, anchor),
					)
					if distance <= prompt.max_activation_distance && distance < best_distance {
						best_distance = distance
						current = prompt
						anchor_part = part
					}
				}
			}
		}
	}

	if previous != nil && previous != current {
		proximity_prompt_hide(service, L, player, previous)
	}
	service.proximity_current = current
	if current == nil {return}

	if !current.shown {
		classes.ProximityPrompt_Ensure_UI(current, proximity_prompt_registry(service), L)
		current.shown = true
		classes.ProximityPrompt_Fire(L, current, &player.object, .PromptShown)
	}
	classes.ProximityPrompt_Set_UI_Visible(current, anchor_part, true)
	classes.ProximityPrompt_Sync_UI_Text(current)

	key_down := false
	for key in service.keys_down {
		if key == current.key_code {
			key_down = true
			break
		}
	}

	if current.hold_duration <= 0 {
		if key_down && !current.key_was_down {
			classes.ProximityPrompt_Fire(L, current, &player.object, .Triggered)
			proximity_prompt_send_triggered(service, current)
		}
		current.key_was_down = key_down
		return
	}

	if key_down {
		if !current.holding && !current.key_was_down {
			current.holding = true
			current.hold_progress = 0
			classes.ProximityPrompt_Fire(L, current, &player.object, .PromptButtonHoldBegan)
		}
		if current.holding {
			current.hold_progress += f64(max(delta_time, 0))
			if current.hold_progress >= current.hold_duration {
				current.holding = false
				current.hold_progress = 0
				classes.ProximityPrompt_Fire(L, current, &player.object, .Triggered)
				proximity_prompt_send_triggered(service, current)
			}
		}
	} else if current.holding {
		current.holding = false
		current.hold_progress = 0
		classes.ProximityPrompt_Fire(L, current, &player.object, .PromptButtonHoldEnded)
	}
	current.key_was_down = key_down
}

replication_receive_proximity_prompt :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service == nil || service.mode != .Server || peer == nil {return}

	id := replication_read_u32(reader)
	if !reader.valid || reader.offset != len(reader.data) || id == 0 {return}

	connection: ^Replication_Peer
	for &candidate in service.peers {
		if candidate.peer == peer {
			connection = &candidate
			break
		}
	}
	if connection == nil || connection.player == nil || connection.player.destroyed {return}

	object := replication_entity_object(service, id)
	if object == nil || object.destroyed || !classes.Is_A(object, "ProximityPrompt") {
		return
	}
	prompt := cast(^classes.ProximityPrompt)object
	if !prompt.enabled {return}

	root_position, ok := click_detector_root_position(connection.player)
	if !ok {return}
	anchor, _, anchor_ok := classes.ProximityPrompt_Anchor_Position(prompt)
	if !anchor_ok {return}
	distance := datatypes.Vec3_Magnitude(datatypes.Vec3_Subtract(root_position, anchor))
	if distance > prompt.max_activation_distance {return}

	classes.ProximityPrompt_Fire(L, prompt, &connection.player.object, .Triggered)
}
