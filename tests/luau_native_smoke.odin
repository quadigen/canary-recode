package main

// Native codegen, safe environments and Vector3 builtins must not change what
// scripts compute.

import datatypes "../src/engine/datatypes"
import vm "../src/engine/vm"
import luauh "../src/engine/vm/luauh"
import "core:fmt"

run_thread :: proc(script_vm: ^vm.VM, source: string, name: string) {
	thread := vm.NewThread(script_vm.L)
	ok, err := vm.LoadSource(script_vm, thread, source, name)
	if !ok {
		fmt.eprintln(err)
		panic(fmt.tprintf("load failed: %s", name))
	}
	if luauh.lua_pcall(thread, 0, 0, 0) != 0 {
		fmt.eprintln(luauh.lua_tolstring(thread, -1, nil))
		panic(fmt.tprintf("run failed: %s", name))
	}
	vm.Pop(script_vm.L)
}

main :: proc() {
	script_vm := vm.New()
	defer vm.Close(&script_vm)
	registry: datatypes.Registry
	datatypes.Registry_Init(&registry)
	datatypes.Install(&registry, &script_vm)

	when ODIN_OS != .JS {
		assert(script_vm.native_code_available, "native codegen should be available on this platform")
	}
	assert(script_vm.compile_options.native_code)

	run_thread(
		&script_vm,
		`
-- Vector3 keeps 64-bit components through the constructor builtin.
local big = Vector3.new(2^53, 1e15 + 1, -0.1)
assert(big.X == 2^53 and big.Y == 1e15 + 1 and big.Z == -0.1, tostring(big))
assert(typeof(Vector3.new()) == "Vector3")
assert(Vector3.new() == Vector3.new(0, 0, 0))
assert(Vector3.new(1, 2) == Vector3.new(1, 2, 0))
assert(Vector3.new("3", 4, 5).X == 3, "string arguments fall back to the library")
local function lerp(a: Vector3, b: Vector3, t: number): Vector3
	return a + (b - a) * t
end
local acc = Vector3.new(0, 0, 0)
for i = 1, 1000 do
	acc += lerp(Vector3.new(i, 0, 0), Vector3.new(i, 2 * i, 4), 0.5)
end
assert(acc == Vector3.new(500500, 500500, 2000), tostring(acc))
assert(math.abs(Vector3.new(3, 4, 0).Magnitude - 5) < 1e-12)

-- Builtins in hot loops.
local s = 0
for i = 1, 10000 do s += math.floor(i / 3) + math.max(i, 5000) - bit32.band(i, 7) end
assert(s == 79132500, tostring(s))
assert(string.rep("ab", 3) == "ababab")
assert(select("#", 1, 2, 3) == 3)

-- Integer-valued doubles, NaN and infinity behave the same natively.
local nan = 0 / 0
assert(nan ~= nan)
assert(math.huge > 1e308 and -math.huge < -1e308)
assert(7 // 2 == 3 and -7 // 2 == -4 and 7 % -3 == -2)
`,
		"native_values",
	)

	run_thread(
		&script_vm,
		`
-- A chunk that assigns a library global must not use the cached builtin.
local function before() return math.floor(2.5) end
assert(before() == 2)
math = { floor = function() return 42 end }
assert(math.floor(2.5) == 42)
assert(before() == 42, "reads after reassignment see the new table")
`,
		"override_assigned",
	)

	run_thread(
		&script_vm,
		`
-- setfenv/getfenv drop the safe environment, so later lookups are live.
local function call() return tostring(1) end
assert(call() == "1")
getfenv(1).tostring = function() return "patched" end
assert(call() == "patched", call())
`,
		"override_fenv",
	)

	run_thread(
		&script_vm,
		`
-- The math override above stayed in its own thread's environment.
assert(math.floor(2.5) == 2)
assert(tostring(1) == "1")
-- Globals a script defines after load are visible to its functions.
local function read() return counter end
assert(read() == nil)
counter = 5
assert(read() == 5)
`,
		"isolation",
	)

	// Host globals that change after a script loads are read live.
	ok_run, run_err := vm.Run(
		&script_vm,
		`
state = { value = 1, nested = { count = 0 } }
counter = 0
label = "before"
function bump() counter += 1 label = "after" end
`,
		"host_globals",
	)
	assert(ok_run, run_err)
	run_thread(
		&script_vm,
		`
assert(state.value == 1)
state.value = 2
assert(state.value == 2, "field write is visible to a later read")
state.nested.count += 5
assert(state.nested.count == 5, tostring(state.nested.count))
assert(counter == 0 and label == "before")
bump()
assert(counter == 1, "host number changed during the script: " .. tostring(counter))
assert(label == "after", label)
-- Stable globals still take the fast path and stay correct.
assert(math.pi > 3.14 and Vector3.new(1, 2, 3).Y == 2 and typeof(print) == "function")
`,
		"host_reads",
	)
	ok_run, run_err = vm.Run(&script_vm, `assert(state.value == 2 and counter == 1)`, "host_after")
	assert(ok_run, run_err)

	// Debugging keeps code interpreted so stepping works.
	assert(vm.Debugger_Enable(script_vm.L, true))
	thread := vm.NewThread(script_vm.L)
	ok, err := vm.LoadSource(&script_vm, thread, "local x = 1 for i = 1, 10 do x += i end", "debug_load")
	assert(ok, err)
	vm.Pop(thread)
	vm.Pop(script_vm.L)
	assert(vm.Debugger_Enable(script_vm.L, false))

	fmt.println("Luau native smoke passed")
}
