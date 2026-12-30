package main

import packages "../src/engine/packages"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

// Opening a project twice in quick succession, or closing it while sync is
// still reading its files, must not raise an error or leave it out of sync.

ROOT :: "/tmp/kine-project-sync-overlap"

main :: proc() {
	_ = os.remove_all(ROOT)
	assert(os.make_directory_all(ROOT) == nil)
	defer os.remove_all(ROOT)

	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	directory := "../kinemium-editor/internal"
	if len(os.args) > 1 {directory = os.args[1]}
	if absolute, abs_err := os.get_absolute_path(directory, context.allocator); abs_err == nil {
		directory = absolute
	}
	if !os.is_directory(directory) {
		fmt.println("SKIP project_sync_overlap_smoke: no kinemium-editor checkout")
		return
	}
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))

	ok, err := vm.RunInternal(
		&v,
		`
local Sync = require("@internal/project_sync")
local FS = require("@internal/filesystem_async")
local root = "/tmp/kine-project-sync-overlap"
local server = game:GetService("ServerScriptService")
local shared = game:GetService("ReplicatedStorage")

local problems = {}
local function note(text)
	if not table.find(problems, text) then table.insert(problems, text) end
end

local function frames(count)
	for _ = 1, count do task.wait() end
end

local function waitFor(seconds, done)
	local finish = os.clock() + seconds
	while os.clock() < finish do
		if done() then return true end
		task.wait()
	end
	return done()
end

-- Runs a call on its own thread and records an error it raises.
local function launch(label, callback, ...)
	local arguments = table.pack(...)
	local state = {}
	task.spawn(function()
		local result = table.pack(pcall(callback, table.unpack(arguments, 1, arguments.n)))
		if not result[1] then note(label .. ": " .. tostring(result[2])) end
		state.done, state.result, state.message = true, result[2], result[3]
	end)
	return state
end

local function project(name)
	local path = root .. "/" .. name
	assert(FS:CreateFolder(root, name))
	assert(FS:WriteFileAtomic(path .. "/autosave.kine", ""))
	return { Name = name, Path = path }
end

local function synced(opened, label)
	local script = Instance.new("Script")
	script.Name = "Check"
	script.Source = "return 7"
	script.Parent = server
	local file = opened.Path .. "/scenes/main/server/Check.server.luau"
	if not waitFor(5, function() return FS:PathExists(file) end) then note(label .. ": the open project is not synced: " .. tostring(Sync.status().error)) end
	if Sync.status().projectPath ~= opened.Path then note(label .. ": the wrong project is open") end
	script:Destroy()
	waitFor(4, function() return not FS:PathExists(file) end)
	waitFor(1.5, function() return false end) -- until the sync journal has it too
end

task.spawn(function()
	local ok, err = pcall(function()
		local one, two = project("One"), project("Two")

		-- The editor opens a project started from its own window twice.
		for gap = 0, 6 do
			local first = launch("opened twice, " .. gap .. " frames apart", Sync.start, one, true)
			frames(gap)
			local second = launch("opened twice, " .. gap .. " frames apart", Sync.start, one, true)
			waitFor(3, function() return first.done and second.done end)
			if not (first.done and second.done) then note("a start never finished") end
			frames(5)
			if not Sync.status().active then note("nothing is open after two starts " .. gap .. " frames apart") end
			Sync.stop()
			frames(2)
		end

		-- The later project wins, and it is the one that syncs.
		for _, gap in ipairs({ 1, 3 }) do
			launch("another project", Sync.start, one, true)
			frames(gap)
			launch("another project", Sync.start, two, true)
			frames(12)
			synced(two, "another project after " .. gap .. " frames")
			Sync.stop()
		end

		-- Playtest and build wait for the sync, also when the start is overtaken.
		for gap = 0, 6 do
			local building = launch("build", Sync.start, one)
			frames(gap)
			launch("build", Sync.start, one, true)
			waitFor(6, function() return building.done end)
			if not building.done then note("an overtaken build start never finished") end
			if building.result ~= true then note("an overtaken build start returned " .. tostring(building.result) .. ": " .. tostring(Sync.status().error)) end
		end
		synced(one, "build")

		-- Closing the project in the middle of anything is quiet.
		local actions = {
			start = function() return Sync.start(one, true) end,
			syncNow = function() return Sync.syncNow() end,
			setPaused = function() return Sync.setPaused(true) end,
			resume = function() Sync.setPaused(true) return Sync.setPaused(false) end,
			setDisabled = function() return Sync.setDisabled(true) end,
			getMappings = function() return Sync.getMappings() end,
			migrationSummary = function() return Sync.migrationSummary() end,
			migrateToSceneFormat = function() return Sync.migrateToSceneFormat() end,
			status = function() return Sync.status() end,
		}
		for label, action in pairs(actions) do
			for gap = 0, 8 do
				Sync.start(one)
				local running = launch("closed during " .. label, action)
				frames(gap)
				Sync.stop()
				if not waitFor(3, function() return running.done end) then note(label .. " never finished after closing") end
				if string.find(tostring(running.message), "index nil", 1, true) then
					note("closed during " .. label .. ": " .. tostring(running.message))
				end
				if Sync.status().active then note("closing did not stop " .. label) end
				FS:DeleteFile(one.Path .. "/.kinemium-sync.json")
			end
		end
	end)
	if not ok then note(tostring(err)) end
	Sync.stop()
	shared:SetAttribute("SyncResult", #problems == 0 and "ok" or table.concat(problems, "\n"))
end)
`,
		"project_sync_overlap_smoke",
	)
	if !ok {
		fmt.eprintln(err)
		panic("project sync setup failed")
	}

	started := time.tick_now()
	for time.tick_since(started) < 80 * time.Second {
		runtime.Environment_Render_Step(&env, &v, 1.0 / 60.0)
		time.sleep(2 * time.Millisecond)
		done, _ := vm.RunInternal(
			&v,
			`assert(game:GetService("ReplicatedStorage"):GetAttribute("SyncResult") ~= nil)`,
			"done",
		)
		if done {break}
	}
	fmt.printfln("took %.1f s", time.duration_seconds(time.tick_since(started)))
	ok, err = vm.RunInternal(
		&v,
		`
local result = game:GetService("ReplicatedStorage"):GetAttribute("SyncResult")
assert(result == "ok", result or "timed out")
`,
		"project_sync_overlap_result",
	)
	if !ok {
		fmt.eprintln(err)
		panic("project sync did not survive being opened twice or closed early")
	}
	fmt.println("PROJECT_SYNC_OVERLAP_SMOKE_PASSED")
}
