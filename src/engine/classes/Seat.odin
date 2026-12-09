package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

Seat_Class := Class_Info {
	name   = "Seat",
	parent = &Part_Class,
}

VehicleSeat_Class := Class_Info {
	name   = "VehicleSeat",
	parent = &Seat_Class,
}

Seat :: struct {
	using part: Part,
	disabled:   bool,
	occupant:   ^Object,
}

VehicleSeat :: struct {
	using seat:          Seat,
	are_hinges_detected: bool,
	heads_up_display:    bool,
	max_speed:           f32,
	torque:              f32,
	turn_speed:          f32,
	throttle:            i32,
	steer:               i32,
}

seat_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	seat := new(Seat)
	seat.part = Part_Init()
	seat.object.class = &Seat_Class
	seat.name = "Seat"
	return &seat.object
}

vehicle_seat_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	seat := new(VehicleSeat)
	seat.part = Part_Init()
	seat.object.class = &VehicleSeat_Class
	seat.name = "VehicleSeat"
	seat.heads_up_display = true
	seat.max_speed = 25
	seat.torque = 10
	seat.turn_speed = 1
	return &seat.object
}

Humanoid_Leave_Seat :: proc(h: ^Humanoid, L: ^vm.State) {
	if h == nil {return}
	seat_object := h.seat_part
	was_sitting := h.sit || seat_object != nil
	if seat_object != nil && !seat_object.destroyed && Is_A_Class(seat_object, &Seat_Class) {
		seat := cast(^Seat)seat_object
		if seat.occupant == &h.object {
			seat.occupant = nil
			Object_Fire_Property_Changed(seat_object, "Occupant")
		}
	}
	h.seat_part = nil
	h.sit = false
	h.seat_cooldown = 0.6
	if was_sitting {
		Object_Fire_Property_Changed(&h.object, "Sit")
		Object_Fire_Property_Changed(&h.object, "SeatPart")
		if L != nil && h.seated != nil {
			vm.PushBoolean(L, false)
			vm.PushNil(L)
			signals.Fire(L, h.seated, 2)
			vm.Pop(L, 2)
		}
	}
	if sm := Humanoid_StateMachine(h, humanoid_controller(h)); sm != nil && sm.state == "Seated" {
		StateMachine_Set_State(sm, L, "Idle")
	}
}

Seat_Sit :: proc(seat: ^Seat, h: ^Humanoid, L: ^vm.State, automatic := false) -> bool {
	if seat == nil ||
	   h == nil ||
	   seat.destroyed ||
	   h.destroyed ||
	   seat.disabled ||
	   h.health <= 0 ||
	   (automatic && h.seat_cooldown > 0) ||
	   !Humanoid_State_Enabled_Name(h, "Seated") ||
	   h.parent == nil ||
	   !Is_A(h.parent, "CharacterModel") {return false}
	cc := humanoid_controller(h)
	sm := Humanoid_StateMachine(h, cc)
	if sm == nil || CharacterController_Root(cc) == nil {return false}
	if seat.occupant != nil && seat.occupant != &h.object {return false}
	if h.seat_part == &seat.object && h.sit {return true}
	if h.seat_part != nil {Humanoid_Leave_Seat(h, L)}
	if sm.state != "Seated" && !StateMachine_Set_State(sm, L, "Seated") {return false}
	seat.occupant = &h.object
	h.seat_part = &seat.object
	h.sit = true
	h.seat_cooldown = 0
	h.walk_to_active = false
	Object_Fire_Property_Changed(&seat.object, "Occupant")
	Object_Fire_Property_Changed(&h.object, "SeatPart")
	Object_Fire_Property_Changed(&h.object, "Sit")
	if L != nil && h.seated != nil {
		vm.PushBoolean(L, true)
		Push_Object(L, &seat.object)
		signals.Fire(L, h.seated, 2)
		vm.Pop(L, 2)
	}
	return true
}

Seat_Touch_Character :: proc(seat_object, root: ^Object, L: ^vm.State) {
	if seat_object == nil || root == nil || !Is_A_Class(seat_object, &Seat_Class) {return}
	model := root.parent
	for model != nil && !Is_A(model, "CharacterModel") {model = model.parent}
	if model == nil {return}
	for child in model.children {
		if child != nil && !child.destroyed && Is_A_Class(child, &Humanoid_Class) {
			_ = Seat_Sit(cast(^Seat)seat_object, cast(^Humanoid)child, L, true)
			return
		}
	}
}

seat_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	seat := cast(^Seat)object
	if seat.occupant != nil {
		h := cast(^Humanoid)seat.occupant
		if !h.destroyed && h.seat_part == object {
			L: ^vm.State
			if object.signal_registry != nil && object.signal_registry.vm_state != nil {
				L = object.signal_registry.vm_state.L
			}
			Humanoid_Leave_Seat(h, L)
		}
		seat.occupant = nil
	}
	part_destroy(object, renderer)
}

seat_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	seat := cast(^Seat)object
	switch key {
	case "Disabled":
		vm.PushBoolean(L, seat.disabled)
	case "Occupant":
		if seat.occupant == nil || seat.occupant.destroyed {
			vm.PushNil(L)
		} else {
			Push_Object(L, seat.occupant)
		}
	case:
		return part_get(L, object, d, e, key)
	}
	return true
}

seat_set :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	seat := cast(^Seat)object
	switch key {
	case "Disabled":
		seat.disabled = vm.ArgBoolean(L, value_index)
		if seat.disabled && seat.occupant != nil {
			Humanoid_Leave_Seat(cast(^Humanoid)seat.occupant, L)
		}
		Object_Fire_Property_Changed(object, key)
		return true
	case "Occupant":
		_ = vm.RaiseError(L, "Occupant is read-only")
		return true
	}
	return part_set(L, object, d, e, key, value_index)
}

seat_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if method == "Sit" {
		humanoid := Object_From_Argument(L, 2)
		if humanoid == nil || !Is_A_Class(humanoid, &Humanoid_Class) {
			return vm.RaiseError(L, "Seat:Sit expects a Humanoid"), true
		}
		_ = Seat_Sit(cast(^Seat)object, cast(^Humanoid)humanoid, L)
		return 0, true
	}
	return part_namecall(L, object, d, e, method)
}

seat_clone :: proc(source, destination: ^Object) {
	part_clone(source, destination)
	src := cast(^Seat)source
	dst := cast(^Seat)destination
	dst.disabled = src.disabled
	dst.occupant = nil
}

vehicle_seat_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	seat := cast(^VehicleSeat)object
	switch key {
	case "HeadsUpDisplay":
		vm.PushBoolean(L, seat.heads_up_display)
	case "MaxSpeed":
		vm.PushNumber(L, f64(seat.max_speed))
	case "Torque":
		vm.PushNumber(L, f64(seat.torque))
	case "TurnSpeed":
		vm.PushNumber(L, f64(seat.turn_speed))
	case "Throttle", "ThrottleFloat":
		vm.PushNumber(L, f64(seat.throttle))
	case "Steer", "SteerFloat":
		vm.PushNumber(L, f64(seat.steer))
	case "AreHingesDetected":
		vm.PushBoolean(L, seat.are_hinges_detected)
	case:
		return seat_get(L, object, d, e, key)
	}
	return true
}

vehicle_seat_set :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	seat := cast(^VehicleSeat)object
	switch key {
	case "HeadsUpDisplay":
		seat.heads_up_display = vm.ArgBoolean(L, value_index)
	case "MaxSpeed":
		seat.max_speed = max(0, f32(vm.ArgNumber(L, value_index)))
	case "Torque":
		seat.torque = max(0, f32(vm.ArgNumber(L, value_index)))
	case "TurnSpeed":
		seat.turn_speed = max(0, f32(vm.ArgNumber(L, value_index)))
	case "Throttle", "Steer", "ThrottleFloat", "SteerFloat", "AreHingesDetected":
		_ = vm.RaiseError(L, "VehicleSeat input is read-only")
		return true
	case:
		return seat_set(L, object, d, e, key, value_index)
	}
	Object_Fire_Property_Changed(object, key)
	return true
}

vehicle_seat_clone :: proc(source, destination: ^Object) {
	seat_clone(source, destination)
	src := cast(^VehicleSeat)source
	dst := cast(^VehicleSeat)destination
	dst.heads_up_display = src.heads_up_display
	dst.max_speed = src.max_speed
	dst.torque = src.torque
	dst.turn_speed = src.turn_speed
}

Register_Seat :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Seat_Class,
		seat_construct,
		seat_destroy,
		get = seat_get,
		set = seat_set,
		namecall = seat_namecall,
		clone = seat_clone,
		properties = []string{"Disabled", "Occupant"},
		methods = []string{"Sit"},
	)
	Register_Class(
		registry,
		&VehicleSeat_Class,
		vehicle_seat_construct,
		seat_destroy,
		get = vehicle_seat_get,
		set = vehicle_seat_set,
		namecall = seat_namecall,
		clone = vehicle_seat_clone,
		properties = []string {
			"HeadsUpDisplay",
			"MaxSpeed",
			"Torque",
			"TurnSpeed",
			"Throttle",
			"ThrottleFloat",
			"Steer",
			"SteerFloat",
			"AreHingesDetected",
		},
	)
}
