package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

run :: proc(state: ^vm.VM, source, label: string) {
	ok, err := vm.Run(state, source, label)
	if !ok {
		fmt.eprintln(label, err)
		panic("script failed")
	}
}

step :: proc(env: ^engine_runtime.Environment, state: ^vm.VM) {
	classes.Step(&env.classes, state.L, 1.0 / 60.0)
}

main :: proc() {
	state := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, nil, .Server)
	_ = services.Ensure_Service(&env.services, "Workspace")

	// A setter that refuses a value has to leave the old one alone. These used to free it first,
	// so the next write, read or Destroy worked on freed memory and could crash the game.
	run(
		&state,
		`
local cases = {
	{"Part", "CollisionGroup"}, {"Part", "ReplicationGroup"}, {"Folder", "ReplicationGroup"},
	{"Humanoid", "DisplayName"}, {"Animation", "AnimationId"}, {"Animation", "ClipName"},
	{"BoneAttachment", "BoneName"}, {"AudioEmitter", "AudioInteractionGroup"},
	{"Wire", "SourceName"}, {"Wire", "TargetName"}, {"KeyframeMarker", "Value"},
	{"CharacterAnimator", "IdleClip"}, {"CharacterAnimator", "RigMeshName"},
}
local tried = 0
for _, case in cases do
	local class, property = case[1], case[2]
	for round = 1, 40 do
		local object = Instance.new(class)
		object[property] = "a value long enough to own its memory " .. round
		local before = object[property]
		for _, wrong in {{}, Vector3.new(1, 2, 3), function() end, true} do
			assert(not pcall(function() object[property] = wrong end), class .. "." .. property .. " took a wrong value")
			assert(object[property] == before, class .. "." .. property .. " lost its value")
		end
		object[property] = "next"
		assert(object[property] == "next")
		object:Destroy()
		tried += 1
	end
end
for _, make in {RaycastParams.new, OverlapParams.new} do
	for round = 1, 40 do
		local params = make()
		params.CollisionGroup = "a group with a long enough name " .. round
		assert(not pcall(function() params.CollisionGroup = {} end))
		assert(params.CollisionGroup == "a group with a long enough name " .. round)
		params.CollisionGroup = "Default"
	end
end
assert(tried == #cases * 40)
`,
		"wrong_values",
	)
	for _ in 0 ..< 3 {step(&env, &state)}

	// Whole numbers from the engine have to be ordinary numbers: these came back as a separate
	// integer type that can't be added, compared or used as a table index.
	run(
		&state,
		`
local random = Random.new(7)
local list = {"a", "b", "c"}
local seen = {}
for _ = 1, 200 do
	local n = random:NextInteger(1, 3)
	assert(type(n) == "number", "NextInteger returned " .. type(n))
	assert(n + 0.5 > n and n >= 1 and n <= 3)
	assert(list[n] ~= nil, "NextInteger can't index a table")
	seen[n] = true
end
assert(seen[1] and seen[2] and seen[3])
assert(random:NextInteger(-5, -5) == -5)
assert(random:NextInteger(2 ^ 53 - 1, 2 ^ 53 - 1) == 2 ^ 53 - 1)
`,
		"whole_numbers",
	)
	fmt.println("SCRIPT_WRONG_VALUE_SMOKE_PASSED")
	os.exit(0)
}
