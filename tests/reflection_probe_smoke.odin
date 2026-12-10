package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}
	ok, err := vm.Run(
		&script_vm,
		`
local room = Instance.new("Part", workspace)
room.Size = Vector3.new(20, 8, 20)
room.Transparency = 1
local probe = Instance.new("ReflectionProbe", room)
assert(probe.Enabled and probe.BoxProjection)
assert(probe.Resolution == 256 and probe.Intensity == 1)
assert(probe.BlendDistance == 2 and probe.RefreshInterval == 0)
probe.Resolution = 100
assert(probe.Resolution == 128)
probe.Resolution = 4096
assert(probe.Resolution == 512)
probe.Resolution = 1
assert(probe.Resolution == 32)
probe.Intensity = -3
assert(probe.Intensity == 0)
probe.Intensity = 1.5
probe.BlendDistance = 0.5
probe.RefreshInterval = 2
probe.BoxProjection = false
assert(not pcall(function() probe.Intensity = 0/0 end))
assert(not pcall(function() probe.BlendDistance = math.huge end))
probe:Refresh()
local copy = probe:Clone()
assert(copy.Intensity == 1.5 and copy.BlendDistance == 0.5 and copy.RefreshInterval == 2)
assert(copy.Resolution == 32 and not copy.BoxProjection and copy.Enabled)
local cloned = room:Clone()
local inner = cloned:FindFirstChildOfClass("ReflectionProbe")
assert(inner and inner.Intensity == 1.5)
cloned:Destroy()
copy:Destroy()
room:Destroy()
`,
		"reflection_probe_smoke",
	)
	assert(ok, err)
	fmt.println("REFLECTION_PROBE_SMOKE_PASSED")
}
