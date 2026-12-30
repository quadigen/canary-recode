package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import luauh "../src/engine/vm/luauh"
import "core:fmt"
import "core:os"

run :: proc(state: ^vm.VM, source, label: string) {
	ok, err := vm.Run(state, source, label)
	if !ok {
		fmt.eprintln(label, err)
		panic("script failed")
	}
}

main :: proc() {
	state := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, nil, .Client)
	_ = services.Ensure_Service(&env.services, "Workspace")
	tweens := classes.Find_Class(&env.classes, "Tween")
	step :: proc(env: ^engine_runtime.Environment, state: ^vm.VM, frames: int) {
		for _ in 0 ..< frames {engine_runtime.Environment_Update_Step(env, state, 1.0 / 60.0)}
	}

	run(
		&state,
		`
TS = game:GetService("TweenService")
part = Instance.new("Part") part.Parent = workspace
completed = 0
for i = 1, 500 do
	local tween = TS:Create(part, TweenInfo.new(0.05), {Transparency = i / 500})
	tween.Completed:Connect(function() completed += 1 end)
	if i % 5 ~= 0 then tween:Play() end
	if i % 5 == 1 then tween:Cancel() end
end
-- A tween that nothing else refers to still has to finish.
loops = 0
do
	local tween = TS:Create(part, TweenInfo.new(0.03), {Reflectance = 1})
	tween.Completed:Connect(function() loops += 1 if loops < 4 then tween:Play() end end)
	tween:Play()
end
kept = TS:Create(part, TweenInfo.new(0.03), {Transparency = 0.5}) kept:Play()
paused = TS:Create(part, TweenInfo.new(0.03), {Transparency = 0.25}) paused:Play() paused:Pause()
do local tween = TS:Create(part, TweenInfo.new(0.03), {Transparency = 0.5}) tween.Name = "InTree" tween.Parent = workspace end
do local tween = TS:Create(part, TweenInfo.new(0.03), {Transparency = 0.5}) tween:Destroy() assert(not pcall(function() tween:Play() end)) end
`,
		"make",
	)
	_ = luauh.lua_gc(state.L, 2, 0)
	step(&env, &state, 60)
	for _ in 0 ..< 3 {
		_ = luauh.lua_gc(state.L, 2, 0)
		step(&env, &state, 2)
	}
	run(
		&state,
		`
assert(completed == 400, "completed fired " .. completed .. " times")
assert(loops == 4, "the repeating tween stopped after " .. loops)
assert(kept.PlaybackState == Enum.PlaybackState.Completed and paused.PlaybackState == Enum.PlaybackState.Paused)
assert(workspace:FindFirstChild("InTree") and workspace.InTree:IsA("Tween"))
kept:Play() paused:Play()
assert(kept.PlaybackState == Enum.PlaybackState.Playing)
`,
		"check",
	)
	step(&env, &state, 20)
	run(
		&state,
		`assert(kept.PlaybackState == Enum.PlaybackState.Completed and paused.PlaybackState == Enum.PlaybackState.Completed)`,
		"replayed",
	)
	// Finished tweens used to stay for the whole session, each one stepped every frame.
	fmt.println("tweens left:", len(tweens.instances))
	assert(len(tweens.instances) <= 5, "finished tweens are never freed")
	fmt.println("TWEEN_MEMORY_SMOKE_PASSED")
	os.exit(0)
}
