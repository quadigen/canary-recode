package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

Humanoid_Class := Class_Info {
	name   = "Humanoid",
	parent = &Instance_Class,
}

Humanoid :: struct {
	using object:          Object,
	health:                f32,
	max_health:            f32,
	health_changed:        ^signals.Signal,
	died:                  ^signals.Signal,
	move_to_finished:      ^signals.Signal,
	state_enabled_changed: ^signals.Signal,
	seated:               ^signals.Signal,
	seat_part:            ^Object,
	sit:                  bool,
	seat_cooldown:        f32,
	walk_to_target:        datatypes.Vector3,
	walk_to_active:        bool,
	walk_elapsed:          f32,
	dead_notified:         bool,
	disabled_states:       [19]bool,
	animation_played:      ^signals.Signal,
	// Stored copies so values survive without a controller and serialize.
	walk_speed:            f32,
	jump_height:           f32,
	jump_power:            f32,
	use_jump_power:        bool,
	hip_height:            f32,
	auto_rotate:           bool,
	auto_jump_enabled:     bool,
	platform_stand:        bool,
	break_joints_on_death: bool,
	requires_neck:         bool,
	evaluate_state_machine: bool,
	rig_type:              i64,
	display_distance_type: i64,
	name_display_distance: f32,
	health_display_distance: f32,
	display_name:          string,
	camera_offset:         datatypes.Vector3,
	walk_to_part:          ^Object,
	walk_to_offset:        datatypes.Vector3,
	floor_material:        enums.Material,
	last_state:            string,
	running:               ^signals.Signal,
	jumping:               ^signals.Signal,
	free_falling:          ^signals.Signal,
	climbing:              ^signals.Signal,
	swimming:              ^signals.Signal,
	falling_down:          ^signals.Signal,
	getting_up:            ^signals.Signal,
	ragdoll_event:         ^signals.Signal,
	platform_standing:     ^signals.Signal,
	last_speed:            f32,
}

HUMANOID_DEFAULT_GRAVITY :: 196.2

humanoid_defaults :: proc(h: ^Humanoid) {
	h.walk_speed = 16
	h.jump_height = 7.2
	h.jump_power = 50
	h.hip_height = 2
	h.auto_rotate = true
	h.auto_jump_enabled = true
	h.break_joints_on_death = true
	h.requires_neck = true
	h.evaluate_state_machine = true
	h.rig_type = 1
	h.name_display_distance = 100
	h.health_display_distance = 100
	h.floor_material = .Air
}

humanoid_clear_reference :: proc(holder: ^Object, released: ^Object) {
	h := cast(^Humanoid)holder
	if h.walk_to_part == released {h.walk_to_part = nil}
	if h.seat_part == released {h.seat_part = nil}
}

humanoid_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	h := new(Humanoid)
	h.object = Object_Init(&Humanoid_Class, "Humanoid")
	h.health = 100
	h.max_health = 100
	humanoid_defaults(h)
	Physics2D_Track_References(&h.object, humanoid_clear_reference)

	return &h.object
}

humanoid_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	h := cast(^Humanoid)object
	if h.health_changed != nil {signals.Destroy(h.health_changed)}
	if h.died != nil {signals.Destroy(h.died)}
	if h.move_to_finished != nil {signals.Destroy(h.move_to_finished)}
	Humanoid_Leave_Seat(h, nil)
	if h.state_enabled_changed != nil {signals.Destroy(h.state_enabled_changed)}
	if h.seated != nil {signals.Destroy(h.seated)}
	for slot in humanoid_event_slots(h) {
		if slot^ != nil {signals.Destroy(slot^); slot^ = nil}
	}
	Physics2D_Untrack_References(object)
	delete(h.display_name)
	delete(h.last_state)
	Object_Destroy(object)
	free(h)
}

humanoid_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Humanoid)source
	dst := cast(^Humanoid)destination
	dst.health = src.health
	dst.max_health = src.max_health
	dst.walk_to_target = src.walk_to_target
	dst.walk_to_active = false
	dst.walk_elapsed = 0
	dst.dead_notified = src.health <= 0
	dst.disabled_states = src.disabled_states
	dst.health_changed = nil
	dst.died = nil
	dst.move_to_finished = nil
	dst.state_enabled_changed = nil
	dst.seated = nil
	dst.seat_part = nil
	dst.sit = false
	dst.seat_cooldown = 0
	dst.walk_speed, dst.jump_height, dst.jump_power = src.walk_speed, src.jump_height, src.jump_power
	dst.use_jump_power, dst.hip_height, dst.auto_rotate = src.use_jump_power, src.hip_height, src.auto_rotate
	dst.auto_jump_enabled, dst.platform_stand = src.auto_jump_enabled, src.platform_stand
	dst.break_joints_on_death, dst.requires_neck = src.break_joints_on_death, src.requires_neck
	dst.evaluate_state_machine, dst.rig_type = src.evaluate_state_machine, src.rig_type
	dst.display_distance_type = src.display_distance_type
	dst.name_display_distance, dst.health_display_distance = src.name_display_distance, src.health_display_distance
	dst.display_name = strings.clone(src.display_name)
	dst.camera_offset = src.camera_offset
	dst.walk_to_part = nil
	dst.walk_to_offset = src.walk_to_offset
	dst.floor_material = .Air
	dst.last_state = ""
	dst.last_speed = 0
	for slot in humanoid_event_slots(dst) {slot^ = nil}
}

humanoid_event_slots :: proc(h: ^Humanoid) -> [9]^^signals.Signal {
	return {
		&h.running,
		&h.jumping,
		&h.free_falling,
		&h.climbing,
		&h.swimming,
		&h.falling_down,
		&h.getting_up,
		&h.ragdoll_event,
		&h.platform_standing,
	}
}

humanoid_event_slot :: proc(h: ^Humanoid, name: string) -> ^^signals.Signal {
	switch name {
	case "Running":
		return &h.running
	case "Jumping":
		return &h.jumping
	case "FreeFalling":
		return &h.free_falling
	case "Climbing":
		return &h.climbing
	case "Swimming":
		return &h.swimming
	case "FallingDown":
		return &h.falling_down
	case "GettingUp":
		return &h.getting_up
	case "Ragdoll":
		return &h.ragdoll_event
	case "PlatformStanding":
		return &h.platform_standing
	}
	return nil
}

humanoid_fire_bool :: proc(L: ^vm.State, signal: ^signals.Signal, active: bool) {
	if L == nil || signal == nil {return}
	vm.PushBoolean(L, active)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

humanoid_fire_number :: proc(L: ^vm.State, signal: ^signals.Signal, value: f32) {
	if L == nil || signal == nil {return}
	vm.PushNumber(L, f64(value))
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

// The boolean state events fire true on entering their state and false on leaving it.
humanoid_state_signal :: proc(h: ^Humanoid, state: string) -> ^signals.Signal {
	switch state {
	case "Jumping":
		return h.jumping
	case "Freefall", "Falling":
		return h.free_falling
	case "FallingDown":
		return h.falling_down
	case "GettingUp":
		return h.getting_up
	case "Ragdoll":
		return h.ragdoll_event
	case "PlatformStanding":
		return h.platform_standing
	}
	return nil
}

humanoid_walk_speed :: proc(h: ^Humanoid) -> f32 {
	if cc := humanoid_controller(h); cc != nil {return cc.walk_speed}
	return h.walk_speed
}

Humanoid_Root_Part :: proc(h: ^Humanoid) -> ^Part {
	if h == nil || h.destroyed || h.object.parent == nil {return nil}
	if Is_A(h.object.parent, "CharacterModel") {
		return CharacterModel_Root(cast(^CharacterModel)h.object.parent)
	}
	if root := Find_Child(h.object.parent, "HumanoidRootPart"); root != nil && Is_A_Class(root, &Part_Class) {
		return cast(^Part)root
	}
	return nil
}

Humanoid_Move_Direction :: proc(h: ^Humanoid) -> datatypes.Vector3 {
	movement := cast(^MovementController)CharacterController_Find(humanoid_controller(h), "MovementController")
	if movement == nil {return {}}
	d := movement.input_direction
	d.y = 0
	length := math.sqrt(d.x * d.x + d.z * d.z)
	if length <= 1e-6 {return {}}
	if length > 1 {d.x /= length; d.z /= length}
	return d
}

// Installed by the services package: casts below the root part so every
// peer, not only the one simulating the character, sees the floor.
humanoid_floor_probe: proc(h: ^Humanoid, root: ^Part) -> (enums.Material, bool)

Humanoid_Floor_Material :: proc(h: ^Humanoid) -> enums.Material {
	if humanoid_floor_probe != nil {
		if root := Humanoid_Root_Part(h); root != nil {
			if material, ok := humanoid_floor_probe(h, root); ok {return material}
		}
	}
	return h.floor_material
}

// Reported by the character tick after its ground probe.
Humanoid_Set_Floor :: proc(h: ^Humanoid, floor: ^Part) {
	if h == nil {return}
	h.floor_material = floor == nil ? .Air : floor.material
}

Humanoid_Find_Animator :: proc(h: ^Humanoid, L: ^vm.State, create: bool) -> ^Object {
	for child in h.children {
		if child != nil && !child.destroyed && Is_A_Class(child, &Animator_Class) {return child}
	}
	if !create || h.signal_registry == nil || h.signal_registry.vm_state == nil {return nil}
	animator, ok := Push_New(h.signal_registry, h.signal_registry.vm_state, "Animator")
	if !ok || animator == nil {return nil}
	vm.Pop(h.signal_registry.vm_state.L)
	Set_Parent(animator, &h.object)
	return animator
}


humanoid_state_index :: proc(name: string) -> int {
	switch name {
	case "FallingDown":
		return 0
	case "Ragdoll":
		return 1
	case "GettingUp":
		return 2
	case "Jumping":
		return 3
	case "Swimming":
		return 4
	case "Falling", "Freefall":
		return 5
	case "Flying":
		return 6
	case "Landed":
		return 7
	case "Idle", "Running":
		return 8
	case "RunningNoPhysics":
		return 10
	case "StrafingNoPhysics":
		return 11
	case "Climbing":
		return 12
	case "Seated":
		return 13
	case "PlatformStanding":
		return 14
	case "Dead":
		return 15
	case "Physics":
		return 16
	case "None":
		return 18
	}
	return -1
}

Humanoid_State_Enabled_Name :: proc(h: ^Humanoid, state: string) -> bool {
	if h == nil || state == "Idle" {return true}
	index := humanoid_state_index(state)
	return index < 0 || !h.disabled_states[index]
}

humanoid_arg_state :: proc(L: ^vm.State, index: int, registry: ^enums.Registry) -> string {


	if vm.IsString(L, index) {return vm.ArgString(L, index)}
	if registry == nil {
		_ = vm.RaiseError(L, "Humanoid state requires Enum.HumanoidStateType")
		return ""
	}
	item := enums.Arg_Item(L, index, registry, "HumanoidStateType")
	return enums.Item_Name(item)
}

humanoid_signal :: proc(h: ^Humanoid, slot: ^^signals.Signal) -> ^signals.Signal {
	if slot^ == nil &&
	   h.object.signal_registry != nil &&
	   h.object.signal_registry.signal_registry != nil {
		slot^ = signals.Create(h.object.signal_registry.signal_registry)
	}
	return slot^
}

humanoid_finish_walk :: proc(h: ^Humanoid, L: ^vm.State, reached: bool) {
	if h == nil || !h.walk_to_active {return}
	h.walk_to_active = false
	h.walk_elapsed = 0
	if L != nil && h.move_to_finished != nil {
		vm.PushBoolean(L, reached)
		signals.Fire(L, h.move_to_finished, 1)
		vm.Pop(L)
	}
}

humanoid_set_health :: proc(h: ^Humanoid, L: ^vm.State, value: f32) {
	if h == nil {return}
	old := h.health
	h.health = clamp(value, 0, h.max_health)
	if h.health != old && L != nil && h.health_changed != nil {
		vm.PushNumber(L, f64(h.health))
		signals.Fire(L, h.health_changed, 1)
		vm.Pop(L)
	}
	if h.health > 0 {
		h.dead_notified = false
		return
	}
	if old > 0 {
		humanoid_finish_walk(h, L, false)
		cc := humanoid_controller(h)
		if sm := Humanoid_StateMachine(h, cc); sm != nil {
			StateMachine_Set_State(sm, L, "Dead")
		}
	}
	if !h.dead_notified {
		h.dead_notified = true
		if L != nil && h.died != nil {
			signals.Fire(L, h.died, 0)
		}
	}
}

Humanoid_Take_Damage :: proc(h: ^Humanoid, L: ^vm.State, amount: f32) {
	if h == nil {return}
	humanoid_set_health(h, L, h.health - amount)
}

humanoid_controller :: proc(h: ^Humanoid) -> ^CharacterController {
	if h == nil || h.destroyed || h.object.parent == nil {return nil}
	for child in h.object.parent.children {
		if child != nil && !child.destroyed && Is_A(child, "CharacterController") {
			return cast(^CharacterController)child
		}
	}
	return nil
}

Humanoid_StateMachine :: proc(h: ^Humanoid, cc: ^CharacterController) -> ^StateMachine {
	if h == nil ||
	   h.destroyed ||
	   h.object.parent == nil ||
	   !Is_A(h.object.parent, "CharacterModel") {
		return nil
	}
	return cast(^StateMachine)CharacterController_Find(cc, "StateMachine")
}


humanoid_sync_events :: proc(h: ^Humanoid, sm: ^StateMachine, L: ^vm.State) {
	state := sm != nil ? sm.state : ""
	if state != h.last_state {
		humanoid_fire_bool(L, humanoid_state_signal(h, h.last_state), false)
		humanoid_fire_bool(L, humanoid_state_signal(h, state), true)
		delete(h.last_state)
		h.last_state = strings.clone(state)
	}
	// The controller moves the root kinematically, so the requested
	// movement is the character's ground speed.
	d := Humanoid_Move_Direction(h)
	speed := f32(math.sqrt(d.x * d.x + d.z * d.z)) * humanoid_walk_speed(h)
	if math.abs(speed - h.last_speed) > 0.05 {
		h.last_speed = speed
		switch state {
		case "Climbing":
			humanoid_fire_number(L, h.climbing, speed)
		case "Swimming":
			humanoid_fire_number(L, h.swimming, speed)
		case "Running", "Idle", "RunningNoPhysics", "Landed", "":
			humanoid_fire_number(L, h.running, speed)
		}
	}
}

Humanoid_Sync :: proc(h: ^Humanoid, cc: ^CharacterController, L: ^vm.State, dt: f32) {
	if h == nil || cc == nil {return}
	if h.seat_cooldown > 0 {h.seat_cooldown = max(0, h.seat_cooldown - dt)}
	sm := Humanoid_StateMachine(h, cc)
	if h.use_jump_power {
		gravity := cc.gravity > 0 ? cc.gravity : HUMANOID_DEFAULT_GRAVITY
		cc.jump_height = h.jump_power * h.jump_power / (2 * gravity)
	}
	humanoid_sync_events(h, sm, L)
	if h.platform_stand && h.health > 0 {
		if movement := cast(^MovementController)CharacterController_Find(cc, "MovementController"); movement != nil {
			movement.input_direction = {}
			movement.jump_buffered = false
		}
		if sm != nil && sm.state != "PlatformStanding" {StateMachine_Set_State(sm, L, "PlatformStanding")}
	}
	if h.walk_to_active && h.walk_to_part != nil {
		if h.walk_to_part.destroyed || !Is_A_Class(h.walk_to_part, &Part_Class) {
			h.walk_to_part = nil
			humanoid_finish_walk(h, L, false)
		} else {
			part := cast(^Part)h.walk_to_part
			h.walk_to_target = datatypes.CFrame_PointToWorldSpace(part.cframe, h.walk_to_offset)
		}
	}
	if h.health <= 0 {
		if h.sit {Humanoid_Leave_Seat(h, L)}
		humanoid_set_health(h, L, h.health)
		if sm != nil {StateMachine_Set_State(sm, L, "Dead")}
	}
	if sm != nil && sm.state == "Dead" {
		humanoid_finish_walk(h, L, false)
		return
	}
	if !h.walk_to_active {return}
	root := CharacterController_Root(cc)
	movement := cast(^MovementController)CharacterController_Find(cc, "MovementController")
	h.walk_elapsed += max(dt, 0)
	if root != nil && movement != nil {
		dx := h.walk_to_target.x - root.cframe.x
		dz := h.walk_to_target.z - root.cframe.z
		dist := math.sqrt(dx * dx + dz * dz)
		if dist < 1.5 {
			movement.input_direction = datatypes.Vector3{}
			humanoid_finish_walk(h, L, true)
			return
		}
		if h.walk_elapsed < 8 {
			movement.input_direction = datatypes.Vector3{dx / dist, 0, dz / dist}
		}
	}
	if h.walk_elapsed >= 8 {
		if movement != nil {movement.input_direction = datatypes.Vector3{}}
		humanoid_finish_walk(h, L, false)
	}
}

humanoid_get :: proc(
	L: ^vm.State,
	object: ^Object,
	_: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	h := cast(^Humanoid)object
	if slot := humanoid_event_slot(h, key); slot != nil {
		if humanoid_signal(h, slot) == nil {return false}
		signals.Push(L, slot^)
		return true
	}
	switch key {
	case "JumpPower":
		vm.PushNumber(L, f64(h.jump_power))
	case "UseJumpPower":
		vm.PushBoolean(L, h.use_jump_power)
	case "HipHeight":
		vm.PushNumber(L, f64(h.hip_height))
	case "AutoJumpEnabled":
		vm.PushBoolean(L, h.auto_jump_enabled)
	case "PlatformStand":
		vm.PushBoolean(L, h.platform_stand)
	case "BreakJointsOnDeath":
		vm.PushBoolean(L, h.break_joints_on_death)
	case "RequiresNeck":
		vm.PushBoolean(L, h.requires_neck)
	case "EvaluateStateMachine":
		vm.PushBoolean(L, h.evaluate_state_machine)
	case "RigType":
		_ = enums.Push_Item_By_Value(L, enum_registry, "HumanoidRigType", h.rig_type)
	case "DisplayDistanceType":
		_ = enums.Push_Item_By_Value(L, enum_registry, "HumanoidDisplayDistanceType", h.display_distance_type)
	case "NameDisplayDistance":
		vm.PushNumber(L, f64(h.name_display_distance))
	case "HealthDisplayDistance":
		vm.PushNumber(L, f64(h.health_display_distance))
	case "DisplayName":
		vm.PushString(L, h.display_name)
	case "CameraOffset":
		datatypes.push_vector3(L, h.camera_offset)
	case "MoveDirection":
		datatypes.push_vector3(L, Humanoid_Move_Direction(h))
	case "RootPart":
		if root := Humanoid_Root_Part(h); root != nil {Push_Object(L, &root.object)} else {vm.PushNil(L)}
	case "FloorMaterial":
		_ = enums.Push_Item_By_Value(L, enum_registry, "Material", i64(Humanoid_Floor_Material(h)))
	case "WalkToPoint":
		datatypes.push_vector3(L, h.walk_to_part != nil ? h.walk_to_offset : h.walk_to_target)
	case "WalkToPart":
		if h.walk_to_part == nil || h.walk_to_part.destroyed {vm.PushNil(L)} else {Push_Object(L, h.walk_to_part)}
	case "Sit":
		vm.PushBoolean(L, h.sit)
	case "SeatPart":
		if h.seat_part == nil || h.seat_part.destroyed {
			vm.PushNil(L)
		} else {
			Push_Object(L, h.seat_part)
		}
	case "Seated":
		if humanoid_signal(h, &h.seated) == nil {return false}
		signals.Push(L, h.seated)
	case "Health":
		vm.PushNumber(L, f64(h.health))
	case "MaxHealth":
		vm.PushNumber(L, f64(h.max_health))
	case "HealthChanged":
		if humanoid_signal(h, &h.health_changed) == nil {return false}
		signals.Push(L, h.health_changed)
	case "Died":
		if humanoid_signal(h, &h.died) == nil {return false}
		signals.Push(L, h.died)
	case "MoveToFinished":
		if humanoid_signal(h, &h.move_to_finished) == nil {return false}
		signals.Push(L, h.move_to_finished)
	case "StateEnabledChanged":
		if humanoid_signal(h, &h.state_enabled_changed) == nil {return false}
		signals.Push(L, h.state_enabled_changed)
	case "HumanoidStateType":
		cc := humanoid_controller(h)
		sm := Humanoid_StateMachine(h, cc)
		if sm == nil {
			vm.PushNil(L)
		} else {
			vm.PushString(L, sm.state)
		}
	case "StateChanged":
		cc := humanoid_controller(h)
		sm := Humanoid_StateMachine(h, cc)
		if sm == nil {return false}
		if sm.state_changed == nil &&
		   sm.object.signal_registry != nil &&
		   sm.object.signal_registry.signal_registry != nil {
			sm.state_changed = signals.Create(sm.object.signal_registry.signal_registry)
		}
		if sm.state_changed == nil {return false}
		signals.Push(L, sm.state_changed)
	case "WalkSpeed":
		vm.PushNumber(L, f64(humanoid_walk_speed(h)))
	case "JumpHeight":
		cc := humanoid_controller(h)
		vm.PushNumber(L, f64(cc != nil ? cc.jump_height : h.jump_height))
	case "AutoRotate":
		cc := humanoid_controller(h)
		vm.PushBoolean(L, cc != nil ? cc.auto_rotate : h.auto_rotate)
	case:
		return false
	}
	return true
}

humanoid_set :: proc(
	L: ^vm.State,
	object: ^Object,
	_: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	h := cast(^Humanoid)object
	switch key {
	case "JumpPower":
		h.jump_power = max(f32(vm.ArgNumber(L, value_index)), 0)
	case "UseJumpPower":
		h.use_jump_power = vm.ArgBoolean(L, value_index)
		if !h.use_jump_power {
			if cc := humanoid_controller(h); cc != nil {cc.jump_height = h.jump_height}
		}
	case "HipHeight":
		h.hip_height = max(f32(vm.ArgNumber(L, value_index)), 0)
	case "AutoJumpEnabled":
		h.auto_jump_enabled = vm.ArgBoolean(L, value_index)
	case "PlatformStand":
		h.platform_stand = vm.ArgBoolean(L, value_index)
		if !h.platform_stand {
			if sm := Humanoid_StateMachine(h, humanoid_controller(h)); sm != nil && sm.state == "PlatformStanding" {
				StateMachine_Set_State(sm, L, "GettingUp")
			}
		}
	case "BreakJointsOnDeath":
		h.break_joints_on_death = vm.ArgBoolean(L, value_index)
	case "RequiresNeck":
		h.requires_neck = vm.ArgBoolean(L, value_index)
	case "EvaluateStateMachine":
		h.evaluate_state_machine = vm.ArgBoolean(L, value_index)
	case "RigType":
		if item := enums.Arg_Item(L, value_index, enum_registry, "HumanoidRigType"); item != nil {h.rig_type = item.value}
	case "DisplayDistanceType":
		if item := enums.Arg_Item(L, value_index, enum_registry, "HumanoidDisplayDistanceType"); item != nil {
			h.display_distance_type = item.value
		}
	case "NameDisplayDistance":
		h.name_display_distance = f32(vm.ArgNumber(L, value_index))
	case "HealthDisplayDistance":
		h.health_display_distance = f32(vm.ArgNumber(L, value_index))
	case "DisplayName":
		delete(h.display_name)
		h.display_name = strings.clone(vm.ArgString(L, value_index))
	case "CameraOffset":
		h.camera_offset = datatypes.Arg_Vector3(L, value_index)
	case "WalkToPoint":
		point := datatypes.Arg_Vector3(L, value_index)
		if h.walk_to_part != nil {
			h.walk_to_offset = point
		} else {
			h.walk_to_target = point
			h.walk_to_active = true
			h.walk_elapsed = 0
		}
	case "WalkToPart":
		if vm.IsNil(L, value_index) {
			h.walk_to_part = nil
			return true
		}
		part := Object_From_Argument(L, value_index)
		if part == nil || !Is_A_Class(part, &Part_Class) {
			_ = vm.RaiseError(L, "WalkToPart must be a BasePart")
			return true
		}
		h.walk_to_part = part
		h.walk_to_active = true
		h.walk_elapsed = 0
	case "MoveDirection", "RootPart", "FloorMaterial":
		_ = vm.RaiseError(L, fmt.tprintf("%s is read-only", key))
	case "Sit":
		want_sit := vm.ArgBoolean(L, value_index)
		if !want_sit {
			Humanoid_Leave_Seat(h, L)
		} else if !h.sit && h.health > 0 && Humanoid_State_Enabled_Name(h, "Seated") {
			h.sit = true
			if sm := Humanoid_StateMachine(h, humanoid_controller(h)); sm != nil {
				StateMachine_Set_State(sm, L, "Seated")
			}
			Object_Fire_Property_Changed(object, "Sit")
		}
	case "SeatPart":
		_ = vm.RaiseError(L, "SeatPart is read-only")
	case "Health":
		humanoid_set_health(h, L, f32(vm.ArgNumber(L, value_index)))
	case "MaxHealth":
		h.max_health = max(f32(vm.ArgNumber(L, value_index)), 0)
		if h.health > h.max_health {humanoid_set_health(h, L, h.max_health)}
	case "WalkSpeed":
		h.walk_speed = max(f32(vm.ArgNumber(L, value_index)), 0)
		if cc := humanoid_controller(h); cc != nil {cc.walk_speed = h.walk_speed}
	case "JumpHeight":
		h.jump_height = max(f32(vm.ArgNumber(L, value_index)), 0)
		if cc := humanoid_controller(h); cc != nil && !h.use_jump_power {cc.jump_height = h.jump_height}
	case "AutoRotate":
		h.auto_rotate = vm.ArgBoolean(L, value_index)
		if cc := humanoid_controller(h); cc != nil {cc.auto_rotate = h.auto_rotate}
	case:
		return false
	}
	return true
}

Humanoid_Unequip_Tools :: proc(h: ^Humanoid) {
	if h == nil || h.parent == nil || !Is_A_Class(h.parent, &CharacterModel_Class) {return}
	model := cast(^CharacterModel)h.parent
	if model.backpack == nil || model.backpack.destroyed {return}
	for len(model.children) > 0 {
		found := false
		for child in model.children {
			if child == nil || child.destroyed || !Is_A_Class(child, &Tool_Class) {continue}
			Set_Parent(child, model.backpack)
			found = true
			break
		}
		if !found {break}
	}
}

humanoid_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	_: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	h := cast(^Humanoid)object
	switch method {
	case "EquipTool":
		tool := Object_From_Argument(L, 2)
		if tool == nil || !Is_A_Class(tool, &Tool_Class) {
			return vm.RaiseError(L, "Humanoid:EquipTool expects a Tool"), true
		}
		if h.parent == nil || !Is_A_Class(h.parent, &CharacterModel_Class) {
			return 0, true
		}
		if tool.parent == h.parent {return 0, true}
		Humanoid_Unequip_Tools(h)
		Set_Parent(tool, h.parent)
		return 0, true
	case "UnequipTools":
		Humanoid_Unequip_Tools(h)
		return 0, true
	case "TakeDamage":
		Humanoid_Take_Damage(h, L, f32(vm.ArgNumber(L, 2)))
		return 0, true
	case "Move":
		h.walk_to_active = false
		h.walk_elapsed = 0
		movement := cast(^MovementController)CharacterController_Find(
			humanoid_controller(h),
			"MovementController",
		)
		if movement != nil {movement.input_direction = datatypes.Arg_Vector3(L, 2)}
		vm.PushBoolean(L, true)
		return 1, true
	case "Jump":
		movement := cast(^MovementController)CharacterController_Find(
			humanoid_controller(h),
			"MovementController",
		)
		MovementController_Queue_Jump(movement)
		vm.PushBoolean(L, true)
		return 1, true
	case "WalkTo", "MoveTo":
		h.walk_to_target = datatypes.Arg_Vector3(L, 2)
		h.walk_to_part = nil
		if vm.StackTop(L) >= 3 && !vm.IsNil(L, 3) {
			part := Object_From_Argument(L, 3)
			if part == nil || !Is_A_Class(part, &Part_Class) {
				return vm.RaiseError(L, "Humanoid:MoveTo part must be a BasePart"), true
			}
			h.walk_to_part = part
			h.walk_to_offset = datatypes.CFrame_PointToObjectSpace((cast(^Part)part).cframe, h.walk_to_target)
		}
		h.walk_to_active = true
		h.walk_elapsed = 0
		vm.PushBoolean(L, true)
		return 1, true
	case "ChangeState":
		state := humanoid_arg_state(L, 2, enum_registry)
		if humanoid_state_index(state) < 0 {
			return vm.RaiseError(L, "unknown Humanoid state"), true
		}
		if !Humanoid_State_Enabled_Name(h, state) {return 0, true}
		if state != "Seated" && h.sit {Humanoid_Leave_Seat(h, L)}
		if state == "Seated" && !h.sit {h.sit = true; Object_Fire_Property_Changed(object, "Sit")}
		sm := Humanoid_StateMachine(h, humanoid_controller(h))
		if sm != nil {StateMachine_Set_State(sm, L, state)}
		return 0, true
	case "GetStateEnabled":
		state := humanoid_arg_state(L, 2, enum_registry)
		if humanoid_state_index(state) < 0 {
			return vm.RaiseError(L, "unknown Humanoid state"), true
		}
		vm.PushBoolean(L, Humanoid_State_Enabled_Name(h, state))
		return 1, true
	case "SetStateEnabled":
		state := humanoid_arg_state(L, 2, enum_registry)
		index := humanoid_state_index(state)
		if index < 0 {return vm.RaiseError(L, "unknown Humanoid state"), true}
		enabled := vm.ArgBoolean(L, 3)
		if h.disabled_states[index] == !enabled {return 0, true}
		h.disabled_states[index] = !enabled
		if index == 3 {
			if cc := humanoid_controller(h); cc != nil {cc.jump_enabled = enabled}
		}
		if L != nil && h.state_enabled_changed != nil {
			if enum_registry != nil {
				_ = enums.Push_Item_By_Value(L, enum_registry, "HumanoidStateType", i64(index))
			} else {
				vm.PushString(L, state)
			}
			vm.PushBoolean(L, enabled)
			signals.Fire(L, h.state_enabled_changed, 2)
			vm.Pop(L, 2)
		}
		return 0, true
	case "LoadAnimation", "GetPlayingAnimationTracks":
		animator := Humanoid_Find_Animator(h, L, method == "LoadAnimation")
		if animator == nil {
			if method == "LoadAnimation" {return vm.RaiseError(L, "Humanoid has no Animator"), true}
			vm.NewTable(L)
			return 1, true
		}
		return animator_namecall(L, animator, nil, enum_registry, method)
	case "GetMoveVelocity":
		d := Humanoid_Move_Direction(h)
		speed := f64(humanoid_walk_speed(h))
		datatypes.push_vector3(L, datatypes.Vector3{d.x * speed, 0, d.z * speed})
		return 1, true
	case "GetState":
		sm := Humanoid_StateMachine(h, humanoid_controller(h))
		if sm == nil {
			vm.PushNil(L)
		} else {
			vm.PushString(L, sm.state)
		}
		return 1, true
	}
	return 0, false
}

Register_Humanoid :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Humanoid_Class,
		humanoid_construct,
		humanoid_destroy,
		clone = humanoid_clone,
		get = humanoid_get,
		set = humanoid_set,
		namecall = humanoid_namecall,
		properties = HUMANOID_PROPERTIES[:],
		methods = []string {
			"TakeDamage",
			"EquipTool",
			"UnequipTools",
			"Move",
			"Jump",
			"WalkTo",
			"MoveTo",
			"GetState",
			"ChangeState",
			"GetStateEnabled",
			"SetStateEnabled",
			"LoadAnimation",
			"GetPlayingAnimationTracks",
			"GetMoveVelocity",
		},
		events = []string {
			"HealthChanged",
			"StateChanged",
			"Died",
			"MoveToFinished",
			"StateEnabledChanged",
			"Seated",
			"Running",
			"Jumping",
			"FreeFalling",
			"Climbing",
			"Swimming",
			"FallingDown",
			"GettingUp",
			"Ragdoll",
			"PlatformStanding",
		},
	)
}

// Saved and listed properties; derived values such as MoveDirection stay out.
HUMANOID_PROPERTIES := [?]string {
	"Health",
	"MaxHealth",
	"Sit",
	"WalkSpeed",
	"JumpHeight",
	"JumpPower",
	"UseJumpPower",
	"HipHeight",
	"AutoRotate",
	"AutoJumpEnabled",
	"PlatformStand",
	"BreakJointsOnDeath",
	"RequiresNeck",
	"EvaluateStateMachine",
	"RigType",
	"DisplayDistanceType",
	"NameDisplayDistance",
	"HealthDisplayDistance",
	"DisplayName",
	"CameraOffset",
}
