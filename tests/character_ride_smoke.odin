package main

import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

World :: struct {
	env:   engine_runtime.Environment,
	state: vm.VM,
}

run :: proc(w: ^World, source: string) {
	ok, err := vm.RunInternal(&w.state, source, "character_ride_smoke")
	assert(ok, err)
}

step :: proc(w: ^World, frames: int) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Update_Step(&w.env, &w.state, 1.0 / 60.0)
	}
}

open :: proc(source: string) -> ^World {
	w := new(World)
	w.state = vm.New()
	engine_runtime.Environment_Init(&w.env, &w.state, nil, .Singleplayer)
	engine_runtime.Environment_Set_Mode(&w.env, .Singleplayer)
	_ = services.Ensure_Service(&w.env.services, "Physics")
	players := cast(^services.Players)services.Ensure_Service(&w.env.services, "Players")
	players.local_player = services.Players_Add(players, w.state.L, 1, "Rider")
	run(
		w,
		`
workspace.FallHeightEnabled = false
Characters = game:GetService("CharacterService")
Player = game.Players.LocalPlayer
Player:LoadCharacter()
Root = Player.Character.HumanoidRootPart
function part(name, size, position, anchored)
    local p = Instance.new("Part")
    p.Name = name; p.Size = size; p.CFrame = CFrame.new(position); p.Anchored = anchored
    p.Parent = workspace
    return p
end
function weld(a, b)
    local w = Instance.new("WeldConstraint")
    w.Part0 = a; w.Part1 = b; w.Parent = a
end
function platform(anchored)
    Deck = part("Deck", Vector3.new(60, 2, 60), Vector3.new(0, 100, 0), anchored or false)
    Wall = part("Wall", Vector3.new(1, 12, 60), Vector3.new(29, 107, 0), anchored or false)
    weld(Deck, Wall)
    if not anchored then Deck.Gravity = Vector3.zero; Wall.Gravity = Vector3.zero end
    Player.Character:PivotTo(CFrame.new(5, 104.2, 5))
end
function mark() Start = Deck.CFrame:ToObjectSpace(Root.CFrame) end
function drift() return (Deck.CFrame:ToObjectSpace(Root.CFrame).Position - Start.Position).Magnitude end
function check(ok, message, value) assert(ok, message .. ": " .. tostring(value)) end
`,
	)
	run(w, source)
	step(w, 40)
	return w
}

close :: proc(w: ^World) {
	vm.Close(&w.state)
	engine_runtime.Environment_Destroy(&w.env)
	free(w)
}

slides :: proc() {
	w := open(`platform()`)
	run(w, `mark(); Deck.AssemblyLinearVelocity = Vector3.new(40, 0, 10)`)
	step(w, 120)
	run(
		w,
		`
check(Deck.Position.X > 75, "the platform must keep its speed with a rider on it", Deck.Position)
check(drift() < 0.1, "a standing rider must stay in place on a moving platform", drift())
`,
	)
	run(w, `Characters:SetMoveDirection(Vector3.new(0, 0, -1)); mark()`)
	step(w, 60)
	run(
		w,
		`
local moved = Deck.CFrame:ToObjectSpace(Root.CFrame).Position - Start.Position
check(moved.Z < -13 and moved.Z > -17 and math.abs(moved.X) < 0.2, "walking must be relative to the platform", moved)
local v = Deck.AssemblyLinearVelocity
check(v.X > 34 and math.abs(v.X / v.Z - 4) < 0.01, "walking must not push the platform", v)
`,
	)
	close(w)
}

turns :: proc() {
	w := open(`platform()`)
	run(w, `mark(); Deck.AssemblyAngularVelocity = Vector3.new(0, 1.5, 0)`)
	step(w, 180)
	run(
		w,
		`
local now = Deck.CFrame:ToObjectSpace(Root.CFrame)
check(Deck.CFrame.LookVector:Dot(Vector3.new(0, 0, -1)) < 0, "the platform must have turned", Deck.CFrame)
check(drift() < 0.15, "a rider must follow a turning platform", drift())
check(now.LookVector:Dot(Start.LookVector) > 0.999, "a rider must turn with the platform", now)
`,
	)
	close(w)
}

tilts :: proc() {
	w := open(`platform()`)
	run(w, `mark(); Deck.AssemblyAngularVelocity = Vector3.new(0.2, 0, 0.35)`)
	step(w, 75)
	run(
		w,
		`
Deck.AssemblyAngularVelocity = Vector3.zero
check(Deck.CFrame.UpVector.Y < 0.92, "the platform must have tilted", Deck.CFrame.UpVector)
check(Root.CFrame.UpVector:Dot(Deck.CFrame.UpVector) > 0.9995, "a rider must tilt with the platform", Root.CFrame.UpVector)
check(drift() < 0.2, "a rider must stay on a tilting platform", drift())
`,
	)
	step(w, 60)
	run(
		w,
		`
check(Root.CFrame.UpVector:Dot(Deck.CFrame.UpVector) > 0.9995, "a rider must stay tilted", Root.CFrame.UpVector)
part("Floor", Vector3.new(200, 1, 200), Vector3.new(500, 0, 0), true)
Player.Character:PivotTo(CFrame.new(500, 4, 0))
`,
	)
	step(w, 60)
	run(
		w,
		`
check(Root.CFrame.UpVector.Y > 0.99999, "a character must stand upright after leaving", Root.CFrame.UpVector)
check((Root.Position - Vector3.new(500, Root.Position.Y, 0)).Magnitude < 0.5, "a moved character must not keep the platform's speed", Root.Position)
`,
	)
	close(w)
}

jumps :: proc() {
	w := open(`platform()`)
	run(w, `mark(); Deck.AssemblyLinearVelocity = Vector3.new(-50, 0, 0)`)
	step(w, 20)
	run(w, `Peak = 0; Player.Character:FindFirstChildOfClass("CharacterController"):Jump()`)
	for _ in 0 ..< 45 {
		step(w, 1)
		run(w, `Peak = math.max(Peak, Deck.CFrame:ToObjectSpace(Root.CFrame).Position.Y - Start.Position.Y)`)
	}
	run(
		w,
		`
check(Peak > 5, "the rider must have jumped", Peak)
check(drift() < 1, "a jump must land where it started on the platform", drift())
mark()
`,
	)
	step(w, 30)
	run(w, `check(drift() < 0.1, "a landed rider must be carried again", drift())`)
	close(w)
}

walls :: proc() {
	w := open(`platform()`)
	run(w, `Deck.AssemblyLinearVelocity = Vector3.new(0, 0, 20); Characters:SetMoveDirection(Vector3.new(1, 0, 0))`)
	step(w, 180)
	run(
		w,
		`
local x = Deck.CFrame:ToObjectSpace(Root.CFrame).Position.X
check(x > 25 and x < 28.5, "the walls of the assembly must stop a rider", x)
check(math.abs(Deck.AssemblyLinearVelocity.X) < 0.5, "a rider must not push the assembly from inside", Deck.AssemblyLinearVelocity)
`,
	)
	close(w)
}

blocked :: proc() {
	w := open(`platform(); part("Post", Vector3.new(4, 40, 4), Vector3.new(5, 121.5, -25), true); mark()`)
	run(w, `Deck.AssemblyLinearVelocity = Vector3.new(0, 0, -20)`)
	step(w, 100)
	run(
		w,
		`
check(Deck.Position.Z < -30, "the platform must pass under the post", Deck.Position)
check(Root.Position.Z > -23, "a fixed obstacle must stop a carried rider", Root.Position)
`,
	)
	close(w)
}

lifts :: proc() {
	w := open(`platform()`)
	run(w, `mark(); Deck.Gravity = Vector3.new(0, 30, 0); Wall.Gravity = Vector3.new(0, 30, 0)`)
	step(w, 90)
	run(
		w,
		`
check(Deck.AssemblyLinearVelocity.Y > 40, "a rider must not hold a rising platform down", Deck.AssemblyLinearVelocity)
check(drift() < 0.7, "a rider must rise with the platform", drift())
`,
	)
	close(w)
}

scripted :: proc() {
	w := open(`platform(true); Angle = 0`)
	run(w, `mark()`)
	for _ in 0 ..< 90 {
		run(w, `Angle += 0.01; Deck.CFrame = CFrame.new(Angle * 20, 100, 0) * CFrame.Angles(0, Angle, 0)`)
		step(w, 1)
	}
	run(
		w,
		`
check(drift() < 0.5, "a rider must follow an anchored platform moved by a script", drift())
check(Root.CFrame.UpVector.Y > 0.99999, "an anchored platform must leave the rider upright", Root.CFrame.UpVector)
Deck.CFrame = CFrame.new(3000, 100, 0)
`,
	)
	step(w, 1)
	run(w, `check(Root.Position.X < 100, "a teleported platform must leave its rider behind", Root.Position)`)
	close(w)
}

dies :: proc() {
	w := open(
		`part("Floor", Vector3.new(200, 2, 200), Vector3.new(0, 98, 0), true); platform()
Deck.Gravity = Vector3.new(0, -50, 0); Wall.Gravity = Vector3.new(0, -50, 0)`,
	)
	run(w, `Player.Character:FindFirstChildOfClass("Humanoid").Health = 0`)
	step(w, 90)
	run(w, `check(Root.Position.Y > 100.5, "a fallen rider must not drop through the platform", Root.Position)`)
	close(w)
}

animates :: proc() {
	w := open(`platform()`)
	run(
		w,
		`
Animator = Instance.new("CharacterAnimator")
Animator.Parent = Player.Character:FindFirstChildOfClass("CharacterController")
Deck.AssemblyLinearVelocity = Vector3.new(30, 0, 0)`,
	)
	step(w, 2)
	players := cast(^services.Players)services.Ensure_Service(&w.env.services, "Players")
	root := classes.CharacterModel_Root(players.local_player.character)
	cc := classes.CharacterController_From_Model(players.local_player.character)
	animator := cast(^classes.CharacterAnimator)classes.CharacterController_Find(
		cc,
		"CharacterAnimator",
	)
	seen_moving :: proc(animator: ^classes.CharacterAnimator, root: ^classes.Part) -> f64 {
		return datatypes.Vec3_Magnitude(
			datatypes.Vec3_Subtract(root.position, animator.last_position),
		)
	}
	observe :: proc(w: ^World) {
		services.Character_Rides_Observe(&w.env.services)
		services.Character_Rides_Carry_Animation(&w.env.services)
	}
	animator.last_position = root.position
	start := root.position.x
	step(w, 30)
	assert(root.position.x - start > 10, "the rider must be carried")
	assert(seen_moving(animator, root) < 0.05, "being carried must not look like walking")

	deck := cast(^classes.Part)classes.Find_First_Child(
		services.Ensure_Service(&w.env.services, "Workspace"),
		"Deck",
	)
	players.local_player = nil
	w.env.services.mode = .Client
	observe(w)
	animator.last_position = root.position
	start = root.position.x
	for _ in 0 ..< 30 {
		deck.cframe.x += 0.5
		root.cframe.x += 0.5
		root.position.x += 0.5
		observe(w)
	}
	assert(root.position.x - start > 10, "the other player must have moved")
	assert(seen_moving(animator, root) < 0.6, "another player's carried character must not look like walking")
	close(w)
}

main :: proc() {
	slides()
	turns()
	tilts()
	jumps()
	walls()
	blocked()
	lifts()
	scripted()
	dies()
	animates()
	fmt.println("CHARACTER_RIDE_SMOKE_PASSED")
}
