package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

// Actors have to run side by side: the same work split over several Actors must take clearly less
// time than one Actor doing it, and must give the same answers.

ACTORS :: 4

env: engine_runtime.Environment
v: vm.VM

run :: proc(code: string) {
	ok, err := vm.RunInternal(&v, code, "actor_parallel_smoke")
	if !ok {fmt.eprintln(err); delete(err); panic("Actor parallel smoke failed")}
}

frame :: proc(count := 1) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
}

timed_frame :: proc(message: string) -> f64 {
	run(message)
	start := time.tick_now()
	frame()
	taken := time.duration_milliseconds(time.tick_since(start))
	frame(4)
	return taken
}

main :: proc() {
	v = vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	defer {
		vm.Close(&v)
		engine_runtime.Environment_Destroy(&env)
	}
	run(
		`
local folder = Instance.new("Folder", workspace)
folder.Name = "Workers"
for i = 1, 4 do
	local actor = Instance.new("Actor", folder)
	actor.Name = "Worker" .. i
	local work = Instance.new("Script", actor)
	work.Source = [[
		local actor = script:GetActor()
		actor:BindToMessageParallel("work", function(rounds)
			local x, frame = 0, CFrame.new()
			for i = 1, rounds do
				x = (x * 31 + i) % 1000003
				if i % 64 == 0 then
					frame = frame * CFrame.new(0, 0, 0.5)
				end
			end
			task.synchronize()
			actor:SetAttribute("Result", x)
			actor:SetAttribute("Depth", frame.Position.Z)
		end)
		actor:SetAttribute("Ready", true)
	]]
end
`,
	)
	frame(4)
	run(
		`
for _, actor in workspace.Workers:GetChildren() do
	assert(actor:GetAttribute("Ready"), actor.Name .. " never started")
end
`,
	)

	rounds := 3_000_000
	one, all := max(f64), max(f64)
	for _ in 0 ..< 5 {
		one = min(
			one,
			timed_frame(
				fmt.tprintf("workspace.Workers.Worker1:SendMessage('work', %d)", rounds * ACTORS),
			),
		)
		all = min(
			all,
			timed_frame(
				fmt.tprintf(
					"for _, actor in workspace.Workers:GetChildren() do actor:SendMessage('work', %d) end",
					rounds,
				),
			),
		)
	}
	run(
		`
local first = workspace.Workers.Worker1
for _, actor in workspace.Workers:GetChildren() do
	assert(actor:GetAttribute("Result") == first:GetAttribute("Result"), "Actors disagree")
	assert(math.abs(actor:GetAttribute("Depth") - 3000000 / 64 * 0.5) < 2)
end
`,
	)
	cores := os.get_processor_core_count()
	fmt.printfln(
		"%d Actors: %.2f ms, one Actor with the same work: %.2f ms, %.2fx on %d cores",
		ACTORS,
		all,
		one,
		one / all,
		cores,
	)
	if cores >= 2 {assert(one / all > 1.4, "Actors did not run side by side")}
	fmt.println("PASSED: Actors run side by side")
}

_ :: services
