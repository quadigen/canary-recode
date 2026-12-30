#+build linux
package main

import kineffi "../src/engine/bindings"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:bytes"
import "core:fmt"
import "core:os"

ID :: "smoke.thing"

data_dir: string
extensions_dir: string
library: string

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

project_path :: proc(name: string) -> string {
	return fmt.tprintf("%s/projects/%s", data_dir, name)
}

snapshot :: proc() -> []u8 {
	data, err := os.read_entire_file(fmt.tprintf("%s/autosave.kine", project_path("main")), context.temp_allocator)
	expect(err == nil, "the project has no saved map")
	return data
}

session :: proc(label, project, source: string, safe_mode := false) {
	before: []u8
	if os.exists(fmt.tprintf("%s/autosave.kine", project_path("main"))) {before = bytes.clone(snapshot())}
	defer delete(before)
	script_vm := vm.New()
	environment: runtime.Environment
	runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
	defer {
		vm.Close(&script_vm)
		runtime.Environment_Destroy(&environment)
	}
	service := cast(^services.ProjectService)services.Ensure_Service(&environment.services, "Project")
	services.Project_Bind_State(service, script_vm.L)
	for name in ([]string{"main", "other"}) {_ = services.Project_Register(service, project_path(name), name)}
	services.NativePluginLoader_Set_Safe_Mode(&environment.services, safe_mode)
	expect(services.Project_Open(service, project_path(project)), fmt.tprintf("%s: the project did not open", label))
	prelude := `
Loader = game:GetService("NativePluginLoader")
Project = game:GetService("Project")
function Status() return Loader:GetProjectStatus() end
function State(id)
	for _, extension in Status().Extensions do
		if extension.Id == id then return extension.State, extension.Message end
	end
end
function Count(class)
	local count = 0
	for _, object in workspace:GetDescendants() do
		if object.ClassName == class and object.Name == "Precious" then count += 1 end
	end
	return count
end
function Equal(actual, expected, what)
	assert(actual == expected, what .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
end
`
	ok, message := vm.RunInternal(&script_vm, fmt.tprintf("%s\n%s", prelude, source), label)
	expect(ok, message)
	delete(message)
	if project == "main" {
		blocked := services.Project_Save_Block(&environment.services) != ""
		services.Project_Autosave(&environment.services, script_vm.L, 0, true)
		if blocked && before != nil {
			expect(bytes.equal(before, snapshot()), fmt.tprintf("%s: a paused save changed the map", label))
		}
	}
	fmt.println("ok", label)
}

main :: proc() {
	err: os.Error
	data_dir, err = os.make_directory_temp("", "kinemium-extension-project-*", context.allocator)
	expect(err == nil, "could not create the test folder")
	defer _ = os.remove_all(data_dir)
	expect(os.set_env("XDG_DATA_HOME", data_dir) == nil, "could not isolate the settings")
	extensions_dir, _ = services.NativePluginLoader_Extensions_Directory()

	library = fmt.aprintf("%s/smoke_thing.so", data_dir)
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

	for name in ([]string{"main", "other"}) {
		expect(os.make_directory_all(project_path(name)) == nil, "could not create a project")
		expect(
			os.write_entire_file(fmt.tprintf("%s/default.project.json", project_path(name)), `{"name":"x","tree":{}}`) == nil,
			"could not write a project file",
		)
	}
	other_settings := fmt.tprintf("%s/.kinemium", project_path("other"))
	expect(os.make_directory_all(other_settings) == nil, "could not create project settings")
	expect(
		os.write_entire_file(fmt.tprintf("%s/native-extensions.json", other_settings), `{"schemaVersion":1,"enabled":["smoke.thing"]}`) == nil,
		"could not write project settings",
	)
	install(ID, "1.0.0", `"http"`, library)
	install("smoke.bystander", "1.0.0", "", library)

	session("shared project asks first", "other", `
Equal(State("smoke.thing"), "NeedsApproval", "an installed extension in a shared project")
Equal(#Loader:GetLoadedPlugins(), 0, "loaded extensions")
`)
	session("enable", "main", `
local review = assert(Loader:ReviewPlugin("smoke.thing"))
Equal(review.Previous, nil, "previous approval")
Equal(review.Projects[1], "other", "projects using it")
local ok, message = Loader:SetProjectPluginEnabled("smoke.thing", true, "directory-sha256:wrong")
assert(not ok and #Loader:GetLoadedPlugins() == 0, "a stale review was accepted")
assert(Loader:SetProjectPluginEnabled("smoke.thing", true, review.Fingerprint))
Equal(State("smoke.thing"), "Loaded", "after enabling")
local thing = Instance.new("SmokeThing")
thing.Name = "Precious"
thing.Charge = 42
thing.Parent = workspace
Equal(Project:GetSaveBlock(), "", "save block")
assert(Project:SaveProject(), "could not save")
`)
	session("turning off", "main", `
Held = workspace.Precious
assert(Loader:SetProjectPluginEnabled("smoke.thing", false))
Equal(State("smoke.thing"), nil, "project entry")
assert(not pcall(function() return Held.Charge end), "a removed object is still usable")
assert(Loader:SetProjectPluginEnabled("smoke.thing", true, Loader:ReviewPlugin("smoke.thing").Fingerprint))
local thing = Instance.new("SmokeThing")
thing.Name = "Precious"
thing.Charge = 42
thing.Parent = workspace
assert(not pcall(function() return Held.Charge end), "a removed object came back")
`)
	session("approval is remembered", "main", `
Equal(State("smoke.thing"), "Loaded", "after approval")
Equal(workspace.Precious.Charge, 42, "saved property")
`)
	session("approval is per project", "other", `Equal(State("smoke.thing"), "NeedsApproval", "the other project")`)

	install(ID, "2.0.0", `"http","filesystem"`, library)
	session("update asks again", "main", `
Equal(State("smoke.thing"), "NeedsApproval", "after an update")
Equal(Count("Folder"), 1, "placeholder folder")
assert(Project:GetSaveBlock() ~= "", "saving was not paused")
assert(not Project:SaveProject(), "saving replaced the extension's objects")
Equal(Status().MissingClasses[1], "SmokeThing", "missing class")
local review = Loader:ReviewPlugin("smoke.thing")
Equal(review.Previous.Version, "1.0.0", "previously approved version")
Equal(#review.Previous.Capabilities, 1, "previously approved permissions")
Equal(review.Previous.Current, false, "previous approval is current")
Equal(#review.Capabilities, 2, "requested permissions")
`)
	session("safe mode", "main", `
Equal(State("smoke.thing"), "Skipped", "in safe mode")
Equal(Status().SafeMode, true, "safe mode flag")
assert(not Project:SaveProject(), "safe mode saved over the extension's objects")
`, true)
	session("approving restores objects", "main", `
local review = Loader:ReviewPlugin("smoke.thing")
local ok, message = Loader:ApproveProjectPlugin("smoke.thing", review.Fingerprint)
assert(ok, message)
Equal(State("smoke.thing"), "Loaded", "after approving")
Equal(Count("SmokeThing"), 1, "restored object")
Equal(Count("Folder"), 0, "leftover folder")
Equal(workspace.Precious.Charge, 42, "restored property")
Equal(Project:GetSaveBlock(), "", "save block")
assert(Project:SaveProject(), "could not save after approving")
`)

	settings := fmt.tprintf("%s/.kinemium/native-extensions.json", project_path("main"))
	good, _ := os.read_entire_file(settings, context.allocator)
	expect(os.write_entire_file(settings, "{broken") == nil, "could not damage the settings")
	session("damaged settings", "main", `
assert(Status().SettingsError ~= "", "no explanation")
assert(not Project:SaveProject(), "saved over the extension's objects")
Loader:GetNativePlugins()
`)
	expect(os.write_entire_file(settings, good) == nil, "could not repair the settings")

	garbage := fmt.tprintf("%s/garbage.so", data_dir)
	expect(os.write_entire_file(garbage, "not a library") == nil, "could not write the broken library")
	install(ID, "3.0.0", "", garbage)
	session("a broken extension doesn't block the project", "main", `
local ok, message = Loader:ApproveProjectPlugin("smoke.thing", Loader:ReviewPlugin("smoke.thing").Fingerprint)
assert(not ok and message ~= "", "a broken library loaded")
Equal(State("smoke.thing"), "Failed", "a broken library")
assert(not Project:SaveProject(), "saved over the extension's objects")
`)
	install(ID, "2.0.0", `"http","filesystem"`, library)
	session("retry", "main", `
Equal(State("smoke.thing"), "NeedsApproval", "after the fix")
assert(Loader:ApproveProjectPlugin("smoke.thing", Loader:ReviewPlugin("smoke.thing").Fingerprint))
Equal(Count("SmokeThing"), 1, "restored object")
`)

	newer := fmt.tprintf("%s/newer.zip", data_dir)
	archive, opened := kineffi.Zip_Create(newer)
	expect(opened, "could not create the package")
	expect(kineffi.Zip_Add_String(archive, "extension.json", manifest(ID, "4.0.0", "")), "manifest")
	expect(kineffi.Zip_Add_String(archive, "marketplace-package.txt", "famous/publisher@1.0.0"), "marker")
	expect(kineffi.Zip_Add_File(archive, "native/p.so", library), "library")
	expect(kineffi.Zip_Close(archive), "could not finish the package")
	expect(os.write_entire_file(fmt.tprintf("%s/broken.zip", data_dir), "not a zip") == nil, "broken")
	expect(os.write_entire_file(fmt.tprintf("%s/notes.txt", data_dir), "notes") == nil, "notes")
	elsewhere := fmt.tprintf("%s/elsewhere.zip", data_dir)
	archive, opened = kineffi.Zip_Create(elsewhere)
	expect(opened, "could not create the package")
	expect(kineffi.Zip_Add_String(archive, "extension.json", manifest(ID, "9.0.0", "")), "manifest")
	expect(kineffi.Zip_Add_String(archive, "native/p.dll", "windows"), "library")
	expect(kineffi.Zip_Close(archive), "could not finish the package")
	session("import over a running version", "main", fmt.tprintf("local folder = \"%s/\"\n%s", data_dir, `
for _, name in {"broken.zip", "notes.txt", "elsewhere.zip", "missing.zip"} do
	local info, problem = Loader:InspectPackage(folder .. name)
	assert(info == nil and problem ~= "", name .. " was accepted")
	local ok, message = Loader:ImportPackage(folder .. name, "smoke.thing")
	assert(ok == false and message ~= "", name .. " was imported")
end
Equal(State("smoke.thing"), "Loaded", "after bad imports")
local info = Loader:InspectPackage(folder .. "newer.zip")
Equal(info.Version, "4.0.0", "new version")
Equal(info.InstalledVersion, "2.0.0", "installed version")
Equal(Loader:ImportPackage(folder .. "newer.zip", "someone.else"), false, "a different ID")
workspace.Precious.Charge = 77
local ok, message = Loader:ImportPackage(folder .. "newer.zip", info.Id)
assert(ok, message)
Equal(State("smoke.thing"), "NeedsApproval", "after importing")
Equal(#Loader:GetLoadedPlugins(), 0, "ran before it was approved")
assert(not Project:SaveProject(), "saved without the extension's objects")
for _, plugin in Loader:GetNativePlugins() do
	assert((plugin.MarketplacePackage or "") == "", "an imported ZIP claims to be from Marketplace")
end
assert(Loader:SetProjectPluginEnabled("smoke.thing", true, Loader:ReviewPlugin("smoke.thing").Fingerprint))
Equal(Count("SmokeThing"), 1, "restored object")
Equal(workspace.Precious.Charge, 77, "unsaved change")
assert(Loader:ImportPackage(folder .. "newer.zip", info.Id))
Equal(State("smoke.thing"), "Loaded", "after importing the same file")
Equal(workspace.Precious.Charge, 77, "object after importing the same file")
assert(Project:SaveProject(), "could not save after importing")
`))

	download := fmt.tprintf("%s/Kinemium/downloaded-packages/tests/thing/2.0.0/.kinemium-package", data_dir)
	expect(os.make_directory_all(download) == nil, "could not create the download")
	write_package(fmt.tprintf("%s/package.zip", download), ID, "2.0.0", "", library)
	expect(
		os.write_entire_file(
			fmt.tprintf("%s/metadata.json", download),
			`{"namespace":"tests","name":"thing","version":"2.0.0","downloadedAt":1,"packageData":{"package":{"itemType":"plugin","native":true},"version":{"entrypoint":"extension.json","manifest":{"type":"plugin","native":true}}}}`,
		) == nil,
		"could not write the download",
	)
	session("uninstall", "main", `
game:GetService("Packages")
Equal(Loader:UninstallPlugin("../projects"), false, "an unsafe ID")
local ok, message = Loader:UninstallPlugin("smoke.thing")
assert(ok, message)
Equal(State("smoke.thing"), nil, "project entry")
Equal(#Loader:GetLoadedPlugins(), 0, "loaded extensions")
Equal(#Loader:GetNativePlugins(), 1, "remaining extensions")
Equal(Loader:GetNativePlugins()[1].Id, "smoke.bystander", "remaining extension")
Equal(Loader:UninstallPlugin("smoke.thing"), false, "uninstalling twice")
`)
	expect(!os.exists(download), "the download was kept, so the next start would reinstall it")
	approvals, _ := os.read_entire_file(fmt.tprintf("%s/Kinemium/native-extension-approvals.json", data_dir), context.allocator)
	expect(!bytes.contains(approvals, transmute([]u8)string(ID)), "the approval was kept")
	leftovers, _ := os.read_directory_by_path(extensions_dir, -1, context.allocator)
	expect(len(leftovers) == 2, "uninstalling left files behind")
	session("not installed", "other", `Equal(State("smoke.thing"), "NotInstalled", "after uninstalling")`)
	fmt.println("PASS")
}
