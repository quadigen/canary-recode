package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

session :: proc(source: string) {
	state := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, nil, .Server)
	ok, err := vm.Run(
		&state,
		strings.concatenate(
			{
				"DONE = 0; FAILED = ''; coroutine.wrap(function() local ok, err = pcall(function() ",
				source,
				" end) if not ok then FAILED = tostring(err) print('FAILED', FAILED) end DONE = 1 end)()",
			},
		),
		"datastore_table_keys",
	)
	assert(ok, err)
	done: f64
	for _ in 0 ..< 2000 {
		engine_runtime.Environment_Update_Step(&env, &state, 1.0 / 60.0)
		done, _ = vm.GetGlobalNumber(&state, "DONE")
		if done == 1 {break}
		time.sleep(2 * time.Millisecond)
	}
	assert(done == 1, "the DataStore calls never finished")
	ok, err = vm.Run(&state, "assert(FAILED == '', FAILED)", "result")
	assert(ok, err)
	vm.Close(&state)
	engine_runtime.Environment_Destroy(&env)
}

VALUES :: `
local store = game:GetService("DataStoreService"):GetDataStore("Keys")
local packed = string.pack("<ddI4", 1.5, -2.25, 4000000000) .. "\0\255\254"
`

main :: proc() {
	root, err := os.make_directory_temp("", "kine-datastore-keys-*", context.allocator)
	assert(err == nil)
	assert(os.set_env("KINEMIUM_DATASTORE_PATH", strings.concatenate({root, "/db"})) == nil)

	// A number key used to be freed as if it were on the heap, which crashed the server.
	session(
		VALUES +
		`
store:SetAsync("scores", {[1001] = 5, [1002] = 7, [2 ^ 40] = 1})
store:SetAsync("sparse", {[1] = "a", [2] = "b", [5] = "e"})
store:SetAsync("mixed", {10, 20, name = "x", [1.5] = true})
store:SetAsync("nested", {players = {[42] = {items = {[7] = "sword"}}}})
store:UpdateAsync("scores", function(old) old["1003"] = 9 return old end)
-- Bytes that aren't text used to come back with some of them replaced.
store:SetAsync("packed", packed)
store:SetAsync("packed in a table", {save = packed, text = "\u{0645}\u{0631}\u{062D}\u{0628}\u{0627}"})
`,
	)
	session(
		VALUES +
		`
local scores = store:GetAsync("scores")
assert(scores["1001"] == 5 and scores["1002"] == 7 and scores["1003"] == 9 and scores["1099511627776"] == 1)
local sparse = store:GetAsync("sparse")
assert(sparse["1"] == "a" and sparse["2"] == "b" and sparse["5"] == "e")
local mixed = store:GetAsync("mixed")
assert(mixed["1"] == 10 and mixed["2"] == 20 and mixed.name == "x" and mixed["1.5"] == true)
assert(store:GetAsync("nested").players["42"].items["7"] == "sword")
assert(store:GetAsync("packed") == packed, "a binary string changed")
local a, b, c = string.unpack("<ddI4", (store:GetAsync("packed")))
assert(a == 1.5 and b == -2.25 and c == 4000000000)
local saved = store:GetAsync("packed in a table")
assert(saved.save == packed and saved.text == "\u{0645}\u{0631}\u{062D}\u{0628}\u{0627}")
`,
	)
	_ = os.remove_all(root)
	fmt.println("DATASTORE_TABLE_KEYS_SMOKE_PASSED")
	os.exit(0)
}
