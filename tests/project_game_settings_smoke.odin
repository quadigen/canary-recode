package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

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

	// A minimal PNG-header file so the cross-platform icon path is exercised.
	assets_dir := fmt.aprintf("%s/assets", project_dir)
	defer delete(assets_dir)
	assert(os.make_directory(assets_dir, {.Read_User, .Write_User, .Execute_User}) == nil)
	png_path := fmt.aprintf("%s/icon.png", assets_dir)
	defer delete(png_path)
	png_bytes := []u8{0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0}
	assert(os.write_entire_file(png_path, png_bytes) == nil)

	source := `
local project = game:GetService("Project")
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

	// Older project files carry removed metadata keys; they are ignored
	// and missing render settings fall back to stable defaults.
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
