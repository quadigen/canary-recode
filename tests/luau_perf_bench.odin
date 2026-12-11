package main

// Luau execution benchmark. Each workload runs on a script thread with its own
// environment, the same way ScriptContext runs scripts.
//   odin run tests/luau_perf_bench.odin -file <linker flags>

import datatypes "../src/engine/datatypes"
import vm "../src/engine/vm"
import luauh "../src/engine/vm/luauh"
import "core:fmt"
import "core:time"

Workload :: struct {
	name:   string,
	source: string,
}

WORKLOADS := [?]Workload {
	{
		"math builtins",
		`
local acc = 0
for i = 1, 3000000 do
	acc += math.floor(math.sqrt(i) * 1.5) + math.abs(math.sin(i)) + math.max(i % 7, 3)
end
assert(acc > 0)
`,
	},
	{
		"table array",
		`
local t = table.create(200000)
for round = 1, 15 do
	for i = 1, 200000 do t[i] = i * round end
	local sum = 0
	for i = 1, #t do sum += t[i] end
	assert(sum > 0)
end
`,
	},
	{
		"function calls",
		`
local function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end
assert(fib(30) == 832040)
`,
	},
	{
		"Vector3 math",
		`
local acc = Vector3.new(0, 0, 0)
for i = 1, 2000000 do
	local a = Vector3.new(i, 1, 2)
	local b = Vector3.new(1, i, 2)
	acc += (a + b) * 0.5 - a
end
assert(acc.X ~= 0)
`,
	},
	{
		"string building",
		`
local parts = table.create(100000)
for round = 1, 8 do
	for i = 1, 100000 do parts[i] = string.format("%d:%s", i, tostring(i * round)) end
	assert(#table.concat(parts, ",") > 0)
end
`,
	},
	{
		"field access",
		`
local points = {}
for i = 1, 1000 do points[i] = { x = i, y = i * 2, z = i * 3 } end
local total = 0
for round = 1, 1500 do
	for i = 1, #points do
		local p = points[i]
		total += p.x * p.y - p.z
	end
end
assert(total ~= 0)
`,
	},
}

main :: proc() {
	script_vm := vm.New()
	defer vm.Close(&script_vm)
	registry: datatypes.Registry
	datatypes.Registry_Init(&registry)
	datatypes.Install(&registry, &script_vm)

	runs := 5
	total: f64
	for workload in WORKLOADS {
		best := max(f64)
		for _ in 0 ..< runs {
			thread := vm.NewThread(script_vm.L)
			ok, err := vm.LoadSource(&script_vm, thread, workload.source, workload.name)
			if !ok {
				fmt.eprintln(workload.name, err)
				panic("benchmark load failed")
			}
			start := time.tick_now()
			if luauh.lua_pcall(thread, 0, 0, 0) != 0 {
				fmt.eprintln(workload.name, luauh.lua_tolstring(thread, -1, nil))
				panic("benchmark failed")
			}
			elapsed := time.duration_milliseconds(time.tick_since(start))
			best = min(best, elapsed)
			vm.Pop(script_vm.L)
		}
		total += best
		fmt.printfln("%-16s %8.1f ms", workload.name, best)
	}
	fmt.printfln("%-16s %8.1f ms", "total", total)
}
