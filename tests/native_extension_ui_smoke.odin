#+build linux
package main

import kineffi "../src/engine/bindings"
import packages "../src/engine/packages"
import sdl "../src/engine/platform"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

WIDTH :: 1100
HEIGHT :: 1000
ID :: "smoke.thing"

data_dir: string

expect :: proc(ok: bool, message: string, location := #caller_location) {
	if !ok {
		fmt.eprintln(message)
		panic(message, location)
	}
}

manifest :: proc(id, version, capabilities: string) -> string {
	return fmt.tprintf(
		`{{"schemaVersion":1,"id":"%s","name":"Smoke Thing","version":"%s","description":"","author":"Tests","type":"native-plugin","execution":"trusted-in-process","libraries":{{"windows":"native/p.dll","macos":"native/p.dylib","linux":"native/p.so"}},"capabilities":[%s],"classes":["SmokeThing"]}}`,
		id,
		version,
		capabilities,
	)
}

write_package :: proc(path, id, version, capabilities, library_path: string) {
	archive, opened := kineffi.Zip_Create(path)
	expect(opened, "could not create the package")
	expect(kineffi.Zip_Add_String(archive, "extension.json", manifest(id, version, capabilities)), "manifest")
	expect(kineffi.Zip_Add_File(archive, "native/p.so", library_path), "library")
	expect(kineffi.Zip_Close(archive), "could not finish the package")
}

install :: proc(id, version, capabilities, library_path: string) {
	path := fmt.tprintf("%s/package.zip", data_dir)
	_ = os.remove(path)
	write_package(path, id, version, capabilities, library_path)
	ok, message := services.NativePluginLoader_Install_Archive(path)
	expect(ok, message)
}

run :: proc(v: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(v, source, name)
	if !ok {
		fmt.eprintln(err)
		panic(name)
	}
	delete(err)
}

tick :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, count: int) {
	for _ in 0 ..< count {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
		runtime.Environment_Update_Step(env, v, 1.0 / 60.0)
		runtime.Environment_Render_2D(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		sdl.Delay(5)
	}
}

screenshot :: proc(surface: ^kineffi.KineSkiaSurface, name: string) {
	if len(os.args) < 3 {return}
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(surface, 0, 0, WIDTH, HEIGHT, raw_data(pixels), WIDTH * 4) != 0)
	output: [dynamic]u8
	defer delete(output)
	append(&output, fmt.tprintf("P6\n%d %d\n255\n", WIDTH, HEIGHT))
	for i := 0; i < len(pixels); i += 4 {append(&output, ..pixels[i:i + 3])}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", os.args[2], name), output[:])
}

click :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, target: string, button: u8 = 1) {
	run(v, fmt.tprintf("local item = %s; local p = item.AbsolutePosition + item.AbsoluteSize / 2; ClickX, ClickY = p.X, p.Y", target), "click target")
	x := number(v, "ClickX")
	y := number(v, "ClickY")
	motion: sdl.Event
	motion.type = .MOUSE_MOTION
	motion.motion.x, motion.motion.y = x, y
	runtime.Environment_SetEvent(env, v, motion)
	tick(env, v, surface, 3)
	for down in ([]bool{true, false}) {
		event: sdl.Event
		event.type = .MOUSE_BUTTON_DOWN if down else .MOUSE_BUTTON_UP
		event.button.button = button
		event.button.down = down
		event.button.clicks = 1
		event.button.x, event.button.y = x, y
		runtime.Environment_SetEvent(env, v, event)
		tick(env, v, surface, 3)
	}
	tick(env, v, surface, 20)
}

number :: proc(v: ^vm.VM, name: string) -> f32 {
	value, ok := vm.GetGlobalNumber(v, name)
	assert(ok)
	return f32(value)
}

main :: proc() {
	err: os.Error
	data_dir, err = os.make_directory_temp("", "kinemium-extension-ui-*", context.allocator)
	expect(err == nil, "could not create the test folder")
	defer _ = os.remove_all(data_dir)
	expect(os.set_env("XDG_DATA_HOME", data_dir) == nil, "could not isolate the settings")
	directory := "../kinemium-editor/internal"
	if len(os.args) > 1 {directory = os.args[1]}
	directory, _ = os.get_absolute_path(directory, context.allocator)
	library := fmt.aprintf("%s/smoke_thing.so", data_dir)
	state, _, stderr, build_err := os.process_exec(
		{
			command = {
				"cc", "-shared", "-fPIC", "-include", "stddef.h", "-Iinclude",
				"tests/fixtures/native_extension_class_fixture.c", "-o", library,
			},
		},
		context.allocator,
	)
	expect(build_err == nil && state.exit_code == 0, string(stderr))
	project := fmt.aprintf("%s/project", data_dir)
	expect(os.make_directory_all(project) == nil, "could not create the project")
	expect(
		os.write_entire_file(fmt.tprintf("%s/default.project.json", project), `{"name":"x","tree":{}}`) == nil,
		"could not write the project file",
	)
	install(ID, "1.0.0", `"http"`, library)
	for phase in 0 ..< 2 {
		v := vm.New()
		env: runtime.Environment
		view: renderer.RendererObject
		runtime.Environment_Init(&env, &v, &view, .Editor)
		defer {
			vm.Close(&v)
			runtime.Environment_Destroy(&env)
		}
		service := cast(^services.ProjectService)services.Ensure_Service(&env.services, "Project")
		services.Project_Bind_State(service, v.L)
		_ = services.Project_Register(service, project, "Tower Defense")
		if phase == 1 {
			install(ID, "2.0.0", `"http","filesystem"`, library)
			settings := fmt.tprintf("%s/.kinemium/native-extensions.json", project)
			data, _ := os.read_entire_file(settings, context.allocator)
			listed := strings.index(string(data), `"enabled"`)
			expect(listed >= 0, "the project does not list its extensions")
			rest, _ := strings.replace(string(data[listed:]), `"smoke.thing"`, `"smoke.thing","studio.missing"`, 1)
			updated := strings.concatenate({string(data[:listed]), rest})
			expect(os.write_entire_file(settings, updated) == nil, "could not list a missing extension")
		}
		expect(services.Project_Open(service, project), "the project did not open")
		if phase == 0 {
			run(&v, `
local loader = game:GetService("NativePluginLoader")
assert(loader:SetProjectPluginEnabled("smoke.thing", true, loader:ReviewPlugin("smoke.thing").Fingerprint))
local thing = Instance.new("SmokeThing")
thing.Name = "Precious"
thing.Parent = workspace
assert(game:GetService("Project"):SaveProject())
`, "prepare")
			continue
		}
		surface := kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
		expect(surface != nil, "could not create a surface")
		defer kineffi.Kine_Skia_Surface_Destroy(surface)
		expect(packages.Load_Internal_Modules_From_Directory(&env.packages, directory), "could not load the editor")
		run(&v, `
UI = require("@internal/editor_ui")
Loader = game:GetService("NativePluginLoader")
Extensions = require("@internal/native_extensions")
function Button(text)
	local found
	for _, item in ipairs(game:GetService("CoreGui"):GetDescendants()) do
		if (item.ClassName == "TextLabel" or item.ClassName == "TextButton") and item.Text == text then
			found = item.ClassName == "TextButton" and item or item.Parent
		end
	end
	return assert(found, "no button " .. text)
end
function State(id)
	for _, extension in Loader:GetProjectStatus().Extensions do
		if extension.Id == id then return extension.State end
	end
end
Extensions.check()
`, "check")
		tick(&env, &v, surface, 40)
		screenshot(surface, "1_not_running")
		click(&env, &v, surface, `Button("Review")`)
		tick(&env, &v, surface, 30)
		screenshot(surface, "2_settings")
		click(&env, &v, surface, `Button("Review…")`)
		screenshot(surface, "3_approve")
		click(&env, &v, surface, `Button("Not Now")`)
		run(&v, `assert(State("smoke.thing") == "NeedsApproval", "declining ran the extension")`, "declined")
		click(&env, &v, surface, `Button("Review…")`)
		click(&env, &v, surface, `Button("Approve and Reload Map")`)
		tick(&env, &v, surface, 30)
		screenshot(surface, "4_running")
		run(&v, `
assert(State("smoke.thing") == "Loaded", "approving did not run the extension")
assert(workspace.Precious.ClassName == "SmokeThing", "approving did not restore the object")
`, "approved")
		click(&env, &v, surface, `Button("Turn Off")`)
		tick(&env, &v, surface, 30)
		run(&v, `assert(State("studio.missing") == nil, "the missing extension is still listed")`, "turned off")
		click(&env, &v, surface, `Button("Uninstall")`)
		screenshot(surface, "5_uninstall")
		click(&env, &v, surface, `Button("Cancel")`)
		run(&v, `assert(State("smoke.thing") == "Loaded", "cancel uninstalled the extension")`, "cancelled")
		click(&env, &v, surface, `Button("Uninstall")`)
		click(&env, &v, surface, `Button("Uninstall")`)
		tick(&env, &v, surface, 30)
		screenshot(surface, "6_uninstalled")
		run(&v, `assert(#Loader:GetNativePlugins() == 0, "confirming did not uninstall the extension")`, "uninstalled")

		import_path := fmt.tprintf("%s/import.ZIP", data_dir)
		write_package(import_path, ID, "3.0.0", `"http"`, library)
		vm.PushString(v.L, import_path)
		vm.SetGlobal(v.L, "Package")
		run(&v, `
assert(Button("Import ZIP…"))
Refresh = function() require("@internal/game_settings").openWindow("Native Extensions") end
Extensions.importFile("/nowhere/missing.zip", Refresh)
Extensions.importFile(Package, Refresh)`, "import")
		tick(&env, &v, surface, 40)
		screenshot(surface, "7_imported")
		click(&env, &v, surface, `Button("Not Now")`)
		run(&v, `
assert(#Loader:GetNativePlugins() == 1 and State("smoke.thing") == nil, "declining turned the extension on")
Extensions.importFile(Package, Refresh)`, "import again")
		tick(&env, &v, surface, 30)
		screenshot(surface, "8_replace")
		click(&env, &v, surface, `Button("Replace")`)
		tick(&env, &v, surface, 40)
		click(&env, &v, surface, `Button("Approve and Run")`)
		tick(&env, &v, surface, 40)
		screenshot(surface, "9_running")
		run(&v, `assert(State("smoke.thing") == "Loaded", "the imported extension is not running")`, "imported")
	}
	fmt.println("PASS")
}
