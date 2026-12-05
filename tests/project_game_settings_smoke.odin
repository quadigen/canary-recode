package main

import "core:fmt"
import "core:os"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"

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
    assert(services.Project_Add(project, services.KinemiumProject{
        name = "Game Settings Smoke",
        engine_version = "1.19.0-dev",
        path = project_dir,
        description = "Temporary project metadata test",
        dimension = "1",
    }), "could not add the temporary project")
    assert(services.Project_Set_Active(project, project_dir), "could not activate the temporary project")

    source := `
local project = game:GetService("Project")
local defaults = project:GetGameSettings()
assert(defaults ~= nil, "missing default game settings")
assert(defaults.Creator == "" and defaults.Genre == "All")
assert(defaults.Website == "" and defaults.Tags == "")

assert(project:SetGameSettings(
    "Game Settings Smoke",
    "Saved description",
    "2.4.1",
    "",
    "Studio Name",
    "Adventure",
    "https://example.com/game",
    "platformer, puzzle, multiplayer"
), "valid metadata was rejected")

local saved = project:GetGameSettings()
assert(saved.Name == "Game Settings Smoke")
assert(saved.Description == "Saved description")
assert(saved.Version == "2.4.1")
assert(saved.Creator == "Studio Name")
assert(saved.Genre == "Adventure")
assert(saved.Website == "https://example.com/game")
assert(saved.Tags == "platformer, puzzle, multiplayer")

assert(not project:SetGameSettings(
    "Invalid Genre", "", "1.0.0", "", "", "UnknownGenre", "", ""
), "unknown genre was accepted")
assert(not project:SetGameSettings(
    "Invalid Website", "", "1.0.0", "", "", "All", "http://example.com", ""
), "non-HTTPS website was accepted")
assert(not project:SetGameSettings(
    "Invalid Website", "", "1.0.0", "", "", "All", "https://", ""
), "empty HTTPS host was accepted")
assert(not project:SetGameSettings(
    "Invalid Creator", "", "1.0.0", "", string.rep("x", 129), "All", "", ""
), "oversized creator was accepted")
`
    ok, run_error := vm.RunInternal(&script_vm, source, "project_game_settings_smoke")
    if !ok {
        fmt.eprintln(run_error)
        delete(run_error)
        panic("project game settings smoke test failed")
    }
    if run_error != "" {delete(run_error)}

    // Older project files only contain the original four properties.
    // Newly introduced metadata must fall back to stable defaults.
    legacy_path := fmt.aprintf("%s/.kinemium/game-settings.json", project_dir)
    defer delete(legacy_path)
    legacy_json := `{"schemaVersion":1,"name":"Legacy Game","description":"Old project","version":"1.0.0","icon":""}`
    assert(os.write_entire_file_from_string(legacy_path, legacy_json) == nil,
           "could not write legacy game settings fixture")
    legacy_ok, legacy_error := vm.RunInternal(
        &script_vm,
        `local details = game:GetService("Project"):GetGameSettings()
assert(details.Name == "Legacy Game")
assert(details.Creator == "" and details.Genre == "All")
assert(details.Website == "" and details.Tags == "")`,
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
