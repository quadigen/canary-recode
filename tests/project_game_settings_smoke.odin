package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:time"

wait_filesystem_job :: proc(
	filesystem: ^services.Filesystem,
	request_id: i64,
) -> ^services.Filesystem_Async_Job {
	for attempt in 0 ..< 200 {
		job, found := services.Filesystem_Poll_Async(filesystem, request_id)
		if found && job != nil && job.complete {
			return job
		}
		time.sleep(5 * time.Millisecond)
	}
	panic("filesystem worker request timed out")
}

main :: proc() {
	project_dir, dir_err := os.make_directory_temp(
		"",
		"kinemium-project-game-settings-*",
		context.allocator,
	)
	assert(dir_err == nil, "could not create temporary game settings project")
	defer {
		_ = os.remove_all(project_dir)
		delete(project_dir)
	}

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
	defer {
		engine_runtime.Environment_Destroy(&environment)
		vm.Close(&script_vm)
	}

	project_object := services.Ensure_Service(&environment.services, "Project")
	assert(project_object != nil, "Project service is unavailable")
	project := cast(^services.ProjectService)project_object
	assert(
		services.Project_Add(
			project,
			services.KinemiumProject {
				name = "Game Settings Smoke",
				engine_version = "1.19.0-dev",
				path = project_dir,
				description = "Temporary project metadata test",
				dimension = "1",
			},
		),
		"could not add the temporary project",
	)
	assert(
		services.Project_Set_Active(project, project_dir),
		"could not activate the temporary project",
	)

	filesystem_object := services.Ensure_Service(&environment.services, "Filesystem")
	assert(filesystem_object != nil, "Filesystem service is unavailable")
	filesystem := cast(^services.Filesystem)filesystem_object


	queued_ids: [dynamic]i64
	for index in 0 ..< services.FILESYSTEM_ASYNC_MAX_WORKERS + 2 {
		request_id, request_ok := services.Filesystem_Request_Async(
			filesystem,
			"PathExists",
			project_dir,
			"",
			"",
		)
		assert(request_ok && request_id > 0, "could not queue async PathExists")
		append(&queued_ids, request_id)
	}
	for request_id in queued_ids {
		job := wait_filesystem_job(filesystem, request_id)
		assert(job.result_bool, "queued async PathExists returned false for the project root")
		services.Filesystem_Consume_Async(filesystem, job)
	}
	delete(queued_ids)


	request_id, request_ok := services.Filesystem_Request_Async(
		filesystem,
		"PathExists",
		project_dir,
		"",
		"",
	)
	assert(request_ok && request_id > 0, "could not queue async PathExists")
	job := wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async PathExists returned false for the project root")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFolder",
		project_dir,
		"async-filesystem",
		"",
	)
	assert(request_ok, "could not queue async CreateFolder")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "async CreateFolder failed")
	services.Filesystem_Consume_Async(filesystem, job)

	async_dir := fmt.aprintf("%s/async-filesystem", project_dir)
	defer delete(async_dir)
	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"IsDirectory",
		async_dir,
		"",
		"",
	)
	assert(request_ok, "could not queue async IsDirectory")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async IsDirectory returned false for a created folder")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFile",
		async_dir,
		"payload.txt",
		"",
	)
	assert(request_ok, "could not queue async CreateFile")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "async CreateFile failed")
	services.Filesystem_Consume_Async(filesystem, job)

	async_file := fmt.aprintf("%s/payload.txt", async_dir)
	defer delete(async_file)
	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"WriteFile",
		async_file,
		"",
		"async payload",
	)
	assert(request_ok, "could not queue async WriteFile")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async WriteFile failed")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"ReadFile",
		async_file,
		"",
		"",
	)
	assert(request_ok, "could not queue async ReadFile")
	job = wait_filesystem_job(filesystem, request_id)
	assert(
		!job.result_nil && string(job.result_bytes) == "async payload",
		"async ReadFile returned incorrect data",
	)
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"WriteFileAtomic",
		async_file,
		"",
		"atomic payload",
	)
	assert(request_ok, "could not queue async WriteFileAtomic")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async WriteFileAtomic failed")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"ReadFile",
		async_file,
		"",
		"",
	)
	assert(request_ok, "could not queue async ReadFile after atomic write")
	job = wait_filesystem_job(filesystem, request_id)
	assert(
		!job.result_nil && string(job.result_bytes) == "atomic payload",
		"async WriteFileAtomic produced incorrect data",
	)
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"GetFileVersion",
		async_file,
		"",
		"",
	)
	assert(request_ok, "could not queue async GetFileVersion")
	job = wait_filesystem_job(filesystem, request_id)
	assert(!job.result_nil && job.result_string != "", "async GetFileVersion returned no version")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"DeleteFile",
		async_file,
		"",
		"",
	)
	assert(request_ok, "could not queue async DeleteFile")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async DeleteFile failed")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"DeletePath",
		async_dir,
		"",
		"",
	)
	assert(request_ok, "could not queue async DeletePath")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async DeletePath failed")
	services.Filesystem_Consume_Async(filesystem, job)


	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFolder",
		project_dir,
		"tree-source",
		"",
	)
	assert(request_ok, "could not queue source directory")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "could not create source directory")
	services.Filesystem_Consume_Async(filesystem, job)
	tree_source := fmt.aprintf("%s/tree-source", project_dir)
	defer delete(tree_source)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFile",
		tree_source,
		"nested.txt",
		"",
	)
	assert(request_ok, "could not queue nested file")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "could not create nested file")
	services.Filesystem_Consume_Async(filesystem, job)
	tree_file := fmt.aprintf("%s/nested.txt", tree_source)
	defer delete(tree_file)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"WriteFile",
		tree_file,
		"",
		"copy test",
	)
	assert(request_ok, "could not queue nested write")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "could not write nested file")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFolder",
		project_dir,
		"copy-target",
		"",
	)
	assert(request_ok, "could not queue copy destination")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "could not create copy destination")
	services.Filesystem_Consume_Async(filesystem, job)
	copy_target := fmt.aprintf("%s/copy-target", project_dir)
	defer delete(copy_target)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CopyPath",
		tree_source,
		copy_target,
		"",
	)
	assert(request_ok, "could not queue recursive copy")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "async recursive copy failed")
	copied_tree := fmt.aprintf("%s/tree-source", copy_target)
	services.Filesystem_Consume_Async(filesystem, job)
	defer delete(copied_tree)
	copied_file := fmt.aprintf("%s/nested.txt", copied_tree)
	defer delete(copied_file)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"PathExists",
		copied_file,
		"",
		"",
	)
	assert(request_ok, "could not queue copied child check")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "recursive copy did not copy child file")
	services.Filesystem_Consume_Async(filesystem, job)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"CreateFolder",
		project_dir,
		"move-target",
		"",
	)
	assert(request_ok, "could not queue move destination")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_string != "", "could not create move destination")
	services.Filesystem_Consume_Async(filesystem, job)
	move_target := fmt.aprintf("%s/move-target", project_dir)
	defer delete(move_target)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"MovePath",
		copied_tree,
		move_target,
		"",
	)
	assert(request_ok, "could not queue recursive move")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async recursive move failed")
	services.Filesystem_Consume_Async(filesystem, job)
	moved_tree := fmt.aprintf("%s/tree-source", move_target)
	defer delete(moved_tree)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"RenamePath",
		moved_tree,
		"renamed-tree",
		"",
	)
	assert(request_ok, "could not queue directory rename")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "async directory rename failed")
	services.Filesystem_Consume_Async(filesystem, job)
	renamed_tree := fmt.aprintf("%s/renamed-tree", move_target)
	defer delete(renamed_tree)

	request_id, request_ok = services.Filesystem_Request_Async(
		filesystem,
		"PathExists",
		renamed_tree,
		"",
		"",
	)
	assert(request_ok, "could not queue renamed directory check")
	job = wait_filesystem_job(filesystem, request_id)
	assert(job.result_bool, "renamed directory does not exist")
	services.Filesystem_Consume_Async(filesystem, job)


	entries, ready := services.Project_Get_Cached_Entries(project, project_dir)
	assert(!ready && entries == nil, "project directory scan did not start asynchronously")
	for attempt in 0 ..< 100 {
		time.sleep(5 * time.Millisecond)
		entries, ready = services.Project_Get_Cached_Entries(project, project_dir)
		if ready {break}
	}
	assert(ready, "background project directory scan did not finish")
	assert(
		len(entries) >= 3,
		"background scan omitted directories created by async filesystem jobs",
	)


	assets_dir := fmt.aprintf("%s/assets", project_dir)
	defer delete(assets_dir)
	assert(os.make_directory(assets_dir, {.Read_User, .Write_User, .Execute_User}) == nil)
	png_path := fmt.aprintf("%s/icon.png", assets_dir)
	defer delete(png_path)
	png_bytes := []u8{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0}
	assert(os.write_entire_file(png_path, png_bytes) == nil)

	source := `
local project = game:GetService("Project")
local root = project:GetActiveProject().Path
assert(type(project:GetProjectEntries(root)) == "table", "sync Project:GetProjectEntries compatibility broke")
assert(type(project:GetProjectEntriesAsync(root)) == "table", "async Project:GetProjectEntriesAsync did not return cached entries")
local defaults = project:GetGameSettings()
assert(defaults ~= nil, "missing default game settings")
assert(defaults.Icon == "")
assert(defaults.VSync == true and defaults.MaxFPS == 0)
assert(defaults.Backend == "Vulkan")
assert(defaults.Potato == false)
assert(defaults.Description == nil and defaults.Creator == nil and defaults.Genre == nil)
assert(defaults.Website == nil and defaults.Tags == nil)

assert(project:SetGameSettings(
    "Game Settings Smoke",
    "2.4.1",
    "assets/icon.png"
), "valid metadata was rejected")

local saved = project:GetGameSettings()
assert(saved.Name == "Game Settings Smoke")
assert(saved.Version == "2.4.1")
assert(saved.Icon == "assets/icon.png")
assert(saved.VSync == true and saved.MaxFPS == 0)
assert(saved.Backend == "Vulkan" and saved.Potato == false)

assert(project:SetGameSettings(
    "Game Settings Smoke",
    "2.4.1",
    "assets/icon.png",
    false,
    144,
    "OpenGL",
    true
), "valid render settings were rejected")
local rendered = project:GetGameSettings()
assert(rendered.VSync == false and rendered.MaxFPS == 144)
assert(rendered.Backend == "OpenGL")
assert(rendered.Potato == true)

assert(not project:SetGameSettings(
    "Game Settings Smoke", "1.0.0", "assets/icon.png", true, 2000
), "oversized max FPS was accepted")
assert(project:GetGameSettings().MaxFPS == 144)
assert(not project:SetGameSettings(
    "Game Settings Smoke", "1.0.0", "assets/icon.png", true, 60, "Metal"
), "unknown renderer backend was accepted")
assert(project:GetGameSettings().Backend == "OpenGL")
assert(not project:SetGameSettings(
    "Game Settings Smoke", "1.0.0", "assets/missing.png"
), "missing icon file was accepted")
assert(not project:SetGameSettings(
    "Game Settings Smoke", "1.0", ""
), "malformed version was accepted")
assert(project:GetGameSettings().Version == "2.4.1")
`
	ok, run_error := vm.RunInternal(&script_vm, source, "project_game_settings_smoke")
	if !ok {
		fmt.eprintln(run_error)
		delete(run_error)
		panic("project game settings smoke test failed")
	}
	if run_error != "" {delete(run_error)}


	legacy_path := fmt.aprintf("%s/.kinemium/game-settings.json", project_dir)
	defer delete(legacy_path)
	legacy_json := `{"schemaVersion":1,"name":"Legacy Game","description":"Old project","creator":"Old Studio","genre":"Adventure","website":"https://example.com","tags":"a, b","version":"1.0.0","icon":""}`
	assert(
		os.write_entire_file_from_string(legacy_path, legacy_json) == nil,
		"could not write legacy game settings fixture",
	)
	legacy_ok, legacy_error := vm.RunInternal(
		&script_vm,
		`local details = game:GetService("Project"):GetGameSettings()
assert(details.Name == "Legacy Game")
assert(details.Description == nil and details.Creator == nil and details.Genre == nil)
assert(details.Website == nil and details.Tags == nil)
assert(details.VSync == true and details.MaxFPS == 0)
assert(details.Backend == "Vulkan")
assert(details.Potato == false)`,
		"project_game_settings_legacy",
	)
	if !legacy_ok {
		fmt.eprintln(legacy_error)
		delete(legacy_error)
		panic("legacy game settings compatibility test failed")
	}
	if legacy_error != "" {delete(legacy_error)}

	fmt.println("PROJECT_GAME_SETTINGS_SMOKE_PASSED")
}
