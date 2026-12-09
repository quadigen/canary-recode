package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, code: string) {
	ok, err := vm.Run(script_vm, code, "seat_contact_smoke")
	if !ok {fmt.eprintln(err); delete(err); panic("seat contact smoke failed")}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	engine_runtime.Environment_Set_Mode(&environment, .Singleplayer)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}
	players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
	players.local_player = services.Players_Add(players, script_vm.L, 1, "ContactTester")
	run(
		&script_vm,
		`
seat = Instance.new("Seat", workspace)
seat.Anchored = true
seat.Size = Vector3.new(9, 1, 9)
seat.Position = Vector3.new(0, 0, 0)
local player = game:GetService("Players").LocalPlayer
local character = assert(game:GetService("CharacterService"):LoadCharacter(player))
humanoid = assert(character:FindFirstChildOfClass("Humanoid"))
assert(humanoid.SeatPart == nil)
sitCount = 0
humanoid.Seated:Connect(function(active, part)
	if active then
		assert(part == seat)
		sitCount += 1
	end
end)
`,
	)
	for i in 0 ..< 280 {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
	}
	run(
		&script_vm,
		`
print("AUTO_SEAT_STATE", humanoid:GetState(), humanoid.Sit, seat.Occupant, sitCount, humanoid.Parent.HumanoidRootPart.Position)
assert(seat.Occupant == humanoid, "seat contact should automatically set occupant")
assert(humanoid.Sit and humanoid.SeatPart == seat)
assert(humanoid:GetState() == "Seated")
assert(sitCount == 1)
humanoid:Jump()
`,
	)
	for i in 0 ..< 12 {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
	}
	run(
		&script_vm,
		`
assert(humanoid.Sit == false and humanoid.SeatPart == nil, "jump must exit seat")
assert(seat.Occupant == nil)
seat:Destroy()
print("SEAT_CONTACT_LUAU_PASSED")
`,
	)
	fmt.println("SEAT_CONTACT_SMOKE_PASSED")
}
