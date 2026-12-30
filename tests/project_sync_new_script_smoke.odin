package main

import packages "../src/engine/packages"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

// A script made in the editor must stay the same object while project sync
// writes it to disk, and deleting it must not raise a sync error.

ROOT :: "/tmp/kine-project-sync-new-script"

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
		fmt.println("SKIP project_sync_new_script_smoke: no kinemium-editor checkout")
		return
	}
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))

	ok, err := vm.RunInternal(
		&v,
		`
local Sync = require("@internal/project_sync")
local FS = require("@internal/filesystem_async")
local root = "/tmp/kine-project-sync-new-script"
local server = game:GetService("ServerScriptService")
local shared = game:GetService("ReplicatedStorage")
local folder = root .. "/scenes/main/server"

local problems = {}
local function note(text)
	table.insert(problems, text)
end

-- Watch for this long while the once-a-second sync runs by itself.
local function settle(seconds, watch)
	local finish = os.clock() + seconds
	local last
	while os.clock() < finish do
		local status = Sync.status()
		if status.error and status.error ~= last then
			last = status.error
			note("sync error: " .. tostring(status.error))
		end
		if watch then watch() end
		task.wait()
	end
end

local function kept(object, parent, label)
	local lost = false
	return function()
		if not lost and object.Parent ~= parent then
			lost = true
			note(label .. " was removed")
		end
	end
end

task.spawn(function()
	local ok, err = pcall(function()
		assert(FS:WriteFileAtomic(root .. "/autosave.kine", ""))
		Sync.start({ Name = "NewScript", Path = root })
		settle(4)
		if not FS:IsDirectory(folder) then error("sync did not create the source folder") end

		for _, case in ipairs({
			{ "Script", "Made", server, folder .. "/Made.server.luau" },
			{ "ModuleScript", "Shared", shared, root .. "/scenes/main/replicated/Shared.luau" },
		}) do
			local object = Instance.new(case[1])
			object.Name = case[2]
			object.Source = "return 1"
			object.Parent = case[3]
			settle(5, kept(object, case[3], case[1]))
			if FS:ReadFile(case[4]) ~= "return 1" then note(case[1] .. " was not saved") end
			if case[3]:FindFirstChild(case[2]) ~= object then note(case[1] .. " was replaced") end
			object:Destroy()
			settle(5)
			if FS:PathExists(case[4]) then note(case[1] .. " file was not deleted") end
			if case[3]:FindFirstChild(case[2]) then note(case[1] .. " came back after deletion") end
		end

		-- Renaming moves the file.
		local renamed = Instance.new("Script")
		renamed.Name = "Before"
		renamed.Source = "return 2"
		renamed.Parent = server
		settle(2.5)
		renamed.Name = "After"
		settle(4, kept(renamed, server, "renamed Script"))
		if FS:PathExists(folder .. "/Before.server.luau") then note("the old file name stayed") end
		if FS:ReadFile(folder .. "/After.server.luau") ~= "return 2" then note("the new file name is missing") end

		-- Tools that delete and rewrite a file must not replace the script.
		local watch = kept(renamed, server, "rewritten Script")
		for attempt = 1, 6 do
			assert(FS:DeleteFile(folder .. "/After.server.luau"))
			settle(0.15, watch)
			assert(FS:WriteFileAtomic(folder .. "/After.server.luau", "return " .. attempt))
			settle(1.1, watch)
		end
		settle(2, watch)
		if renamed.Source ~= "return 6" then note("the rewritten file was not imported") end

		-- A file that stays deleted still removes its script.
		assert(FS:DeleteFile(folder .. "/After.server.luau"))
		settle(6)
		if server:FindFirstChild("After") then note("deleting the file did not remove the script") end
		Sync.stop()
	end)
	if not ok then note(tostring(err)) end
	_G.SyncResult = #problems == 0 and "ok" or table.concat(problems, "\n")
	shared:SetAttribute("SyncResult", _G.SyncResult)
end)
`,
		"project_sync_new_script_smoke",
	)
	if !ok {
		fmt.eprintln(err)
		panic("project sync setup failed")
	}

	started := time.tick_now()
	for time.tick_since(started) < 80 * time.Second {
		runtime.Environment_Update_Step(&env, &v, 1.0 / 60.0)
		time.sleep(16 * time.Millisecond)
		done, _ := vm.RunInternal(
			&v,
			`assert(game:GetService("ReplicatedStorage"):GetAttribute("SyncResult") ~= nil)`,
			"done",
		)
		if done {break}
	}
	ok, err = vm.RunInternal(
		&v,
		`
local result = game:GetService("ReplicatedStorage"):GetAttribute("SyncResult")
assert(result == "ok", result or "timed out")
`,
		"project_sync_new_script_result",
	)
	if !ok {
		fmt.eprintln(err)
		panic("a new script did not survive project sync")
	}
	fmt.println("PROJECT_SYNC_NEW_SCRIPT_SMOKE_PASSED")
}
