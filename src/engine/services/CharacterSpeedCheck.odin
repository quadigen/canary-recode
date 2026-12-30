package services

import "core:math"

import classes "../classes"
import datatypes "../datatypes"

// A player's own computer moves their character and sends the result, so the
// server has to judge whether that movement is possible. This compares the
// ground covered with the WalkSpeed the server knows, over a short budget that
// absorbs uneven network timing. A changed client can then arrive no sooner
// than an honest one.

CHARACTER_SPEED_BUDGET_SECONDS :: 1.0
CHARACTER_SPEED_BUDGET_MARGIN :: 4.0
CHARACTER_SPEED_CHANGE_GRACE_MS :: 1000
CHARACTER_CARRY_GRACE_MS :: 3000
CHARACTER_CARRY_WINDOW_MS :: 250

Character_Speed_Check :: struct {
	budget:       f64,
	budget_ms:    u32,
	speed:        f64, // Highest WalkSpeed of the last second, so slowing down is not punished.
	speed_ms:     u32,
	carry_speed:  f64, // How fast the ground under the character last carried it.
	carry_ms:     u32,
	carry_origin: datatypes.Vector3,
	carry_walked: datatypes.Vector3, // What the rider did itself since carry_start.
	carry_start:  u32,
}

@(private = "file")
horizontal :: proc(a, b: datatypes.Vector3) -> f64 {
	return math.hypot(a.x - b.x, a.z - b.z)
}

character_speed_controller :: proc(part: ^classes.Part) -> ^classes.CharacterController {
	if part.parent == nil || !classes.Is_A(part.parent, "CharacterModel") {return nil}
	cc := classes.CharacterController_From_Model(cast(^classes.CharacterModel)part.parent)
	if cc == nil || classes.CharacterController_Root(cc) != part {return nil}
	return cc
}

// Takes the move out of the budget, or returns false when it does not fit.
character_speed_allowed :: proc(
	service: ^ReplicatorService,
	entity: ^Replication_Entity,
	part: ^classes.Part,
	position: datatypes.Vector3,
	now: u32,
	riding := false,
) -> bool {
	if !service.check_character_speed {return true}
	cc := character_speed_controller(part)
	if cc == nil || cc.ragdoll {return true}
	check := &entity.speed_check

	speed := f64(cc.walk_speed)
	if movement := cast(^classes.MovementController)classes.CharacterController_Find(
		   cc,
		   "MovementController",
	   ); movement != nil {speed *= f64(movement.speed_multiplier)}
	if speed >= check.speed || now - check.speed_ms > CHARACTER_SPEED_CHANGE_GRACE_MS {
		check.speed = speed
		check.speed_ms = now
	}
	allowed := check.speed
	if !riding && now - check.carry_ms < CHARACTER_CARRY_GRACE_MS {allowed += check.carry_speed}
	allowed *= f64(service.character_speed_tolerance)

	limit := allowed * CHARACTER_SPEED_BUDGET_SECONDS + CHARACTER_SPEED_BUDGET_MARGIN
	if check.budget_ms == 0 {
		check.budget = limit
	} else {
		check.budget += allowed * f64(now - check.budget_ms) / 1000
	}
	check.budget = min(check.budget, limit)
	check.budget_ms = now
	from := datatypes.CFrame_Position(part.cframe)
	moved := horizontal(position, from)
	if moved > check.budget {return false}
	check.budget -= moved
	check.carry_walked = datatypes.Vec3_Add(
		check.carry_walked,
		datatypes.Vec3_Subtract(position, from),
	)
	return true
}

// Remembers how fast a platform moved its rider, for when the rider jumps off.
character_speed_note_ride :: proc(
	entity: ^Replication_Entity,
	position: datatypes.Vector3,
	now: u32,
) {
	check := &entity.speed_check
	elapsed := now - check.carry_start
	if check.carry_start != 0 && elapsed < CHARACTER_CARRY_WINDOW_MS {return}
	if check.carry_start != 0 && elapsed < 2 * CHARACTER_CARRY_WINDOW_MS {
		walked_to := datatypes.Vec3_Add(check.carry_origin, check.carry_walked)
		check.carry_speed = horizontal(position, walked_to) * 1000 / f64(elapsed)
		check.carry_ms = now
	}
	check.carry_origin = position
	check.carry_walked = {}
	check.carry_start = now
}

// Sitting down moves a character to its seat at once.
character_speed_seated_on :: proc(part, ground: ^classes.Part) -> bool {
	if part.parent == nil || !classes.Is_A_Class(&ground.object, &classes.Seat_Class) {return false}
	occupant := (cast(^classes.Seat)ground).occupant
	return occupant != nil && occupant.parent == part.parent
}
