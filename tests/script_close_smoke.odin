package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:c"
import "core:fmt"

when ODIN_OS == .Linux {
	foreign import libc "system:c"

	@(default_calling_convention = "c")
	foreign libc {
		mallopt :: proc(param: c.int, value: c.int) -> c.int ---
	}
}

close_with_running_scripts :: proc(name, source: string) {
	env: engine_runtime.Environment
	v := vm.New()
	engine_runtime.Environment_Init(&env, &v, nil, .Server)
	ok, err := vm.RunInternal(&v, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("script close smoke failed")
	}
	for _ in 0 ..< 10 {
		engine_runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
	}
	ok, err = vm.RunInternal(&v, `assert(workspace:GetAttribute("Started") == 40, "scripts did not start")`, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("script close smoke failed")
	}
	vm.Close(&v)
	engine_runtime.Environment_Destroy(&env)
	fmt.println("closed", name)
}

main :: proc() {
	when ODIN_OS == .Linux {
		M_PERTURB :: -6
		assert(mallopt(M_PERTURB, 0x5a) == 1)
	}
	SCRIPTS :: `
workspace:SetAttribute("Started", 0)
for index = 1, 40 do
	local script = Instance.new("Script")
	script.Source = [[
		workspace:SetAttribute("Started", workspace:GetAttribute("Started") + 1)
		task.spawn(function() workspace:WaitForChild("Never") end)
		task.delay(1000, function() end)
		while true do task.wait(0.01) end
	]]
	script.Parent = workspace
end
`
	close_with_running_scripts("scripts", SCRIPTS)
	close_with_running_scripts(
		"scripts_and_actors",
		SCRIPTS +
		`
for index = 1, 4 do
	local actor = Instance.new("Actor")
	local script = Instance.new("Script")
	script.Source = [[
		script.Parent:SetAttribute("Running", true)
		task.spawn(function() script.Parent:WaitForChild("Never") end)
		while true do task.wait(0.01) end
	]]
	script.Parent = actor
	actor.Parent = workspace
end
`,
	)
	fmt.println("SCRIPT_CLOSE_SMOKE_PASSED")
}
