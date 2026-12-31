package main

import assetstore "../src/engine/assetstore"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

FOLDER :: "build/embedded-assets-smoke"

World :: struct {
	env:       engine_runtime.Environment,
	script_vm: vm.VM,
}

open_world :: proc(world: ^World) {
	world.script_vm = vm.New()
	engine_runtime.Environment_Init(&world.env, &world.script_vm, nil)
}

close_world :: proc(world: ^World) {
	vm.Close(&world.script_vm)
	engine_runtime.Environment_Destroy(&world.env)
	assetstore.Clear()
}

run :: proc(world: ^World, source, name: string) {
	previous := vm.GetThreadSecurityCapabilities(world.script_vm.L)
	vm.SetThreadSecurityCapabilities(world.script_vm.L, vm.THREAD_SECURITY_ALL)
	defer vm.SetThreadSecurityCapabilities(world.script_vm.L, previous)
	ok, err := vm.Run(&world.script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("embedded assets smoke failed")
	}
}

write :: proc(name, data: string) {
	assert(os.write_entire_file(fmt.tprintf("%s/%s", FOLDER, name), transmute([]u8)data) == nil)
}

load :: proc(world: ^World, name: string) {
	data, err := serializer.Read_File_Data(fmt.tprintf("%s/%s", FOLDER, name))
	assert(serializer.Error_Is_None(err))
	defer delete(data)
	assert(services.Restore_Map(&world.env.services, world.script_vm.L, data, name))
}

open_project :: proc(world: ^World, path: string) {
	project := cast(^services.ProjectService)services.Ensure_Service(&world.env.services, "Project")
	append(
		&project.projects,
		services.KinemiumProject{name = strings.clone("smoke"), path = strings.clone(path)},
	)
	project.active_project_path = strings.clone(path)
}

uploads :: proc() {
	write("kept.svg", "<svg xmlns='http://www.w3.org/2000/svg'/>")
	write("model.gltf", `{"asset":{"version":"2.0"},"buffers":[{"uri":"model.bin","byteLength":4}]}`)
	write("model.bin", "abcd")
	write("notes.exe", "nope")
	first: World
	open_world(&first)
	run(
		&first,
		`
local assets = game:GetService("AssetService")
local folder = "build/embedded-assets-smoke/"
local uri = assets:UploadEmbeddedAsset(folder .. "kept.svg")
assert(uri == assets:UploadEmbeddedAsset(folder .. "kept.svg"))
assets:UploadEmbeddedAsset(folder .. "model.gltf")
for _, name in { "notes.exe", "missing.png" } do
	assert(not pcall(function() assets:UploadEmbeddedAsset(folder .. name) end), name .. " was accepted")
end
local list = assets:GetEmbeddedAssets()
assert(#list == 2 and list[1].Kept and list[2].Kept and list[1].Path == "kept.svg")
assert(game:GetService("ExportService"):ExportToFileSync(folder .. "kept.kine"))
assert(game:GetService("ExportService"):ExportToFileSync(folder .. "game.kine", "", { exported = true }))
`,
		"upload",
	)
	close_world(&first)

	second: World
	open_world(&second)
	load(&second, "kept.kine")
	run(
		&second,
		`
local assets = game:GetService("AssetService")
local folder = "build/embedded-assets-smoke/"
local list = assets:GetEmbeddedAssets()
assert(#list == 2 and list[1].Kept and list[2].Kept, "unused uploads did not survive a save")
assert(#assets:GetEmbeddedAssets(folder .. "game.kine") == 2, "the exported game lost an upload")
for _, asset in list do
	if asset.Path == "kept.svg" then assert(assets:SetEmbeddedAssetKept(asset.Uri, false)) end
end
assert(game:GetService("ExportService"):ExportToFileSync(folder .. "removed.kine"))
local left = assets:GetEmbeddedAssets(folder .. "removed.kine")
assert(#left == 1 and left[1].Path == "model.gltf", "a removed upload was saved again")
`,
		"reload uploads",
	)
	close_world(&second)
}

saves :: proc() {
	project := fmt.tprintf("%s/project", FOLDER)
	_ = os.make_directory(project)
	world: World
	open_world(&world)
	open_project(&world, project)
	run(
		&world,
		`
local assets = game:GetService("AssetService")
local path = "build/embedded-assets-smoke/source.kine"
local saved = {}
for _, asset in assets:GetEmbeddedAssets(path) do
	local uri, new = assets:SaveEmbeddedAsset(path, asset.Id, "assets/imported")
	assert(new and string.sub(uri, 1, 26) == "project://assets/imported/", uri)
	local again, fresh = assets:SaveEmbeddedAsset(path, asset.Id, "assets/imported")
	assert(again == uri and not fresh, "saving twice made a copy")
	saved[uri] = asset.Id
end
assert(saved["project://assets/imported/shape.obj"] and saved["project://assets/imported/model/model.gltf"])
assert(#assets:GetEmbeddedAssets() == 0, "saving files loaded them into the game")
for _, folder in { "", "../out", "/tmp", ".git", "a/../../b", "C:/x" } do
	assert(not pcall(function() assets:SaveEmbeddedAsset(path, saved["project://assets/imported/shape.obj"], folder) end), folder)
end
`,
		"save files",
	)
	write("project/assets/imported/shape.obj", "changed by the user")
	run(
		&world,
		`
local assets = game:GetService("AssetService")
local path = "build/embedded-assets-smoke/source.kine"
for _, asset in assets:GetEmbeddedAssets(path) do
	if string.find(asset.Path, "shape.obj", 1, true) then
		assert(assets:SaveEmbeddedAsset(path, asset.Id, "assets/imported") == "project://assets/imported/shape-2.obj")
	end
end
`,
		"keep changed files",
	)
	kept, kept_err := os.read_entire_file(fmt.tprintf("%s/project/assets/imported/shape.obj", FOLDER), context.allocator)
	assert(kept_err == nil && string(kept) == "changed by the user", "a project file was overwritten")
	buffer, buffer_err := os.read_entire_file(fmt.tprintf("%s/project/assets/imported/model/model.bin", FOLDER), context.allocator)
	assert(buffer_err == nil && string(buffer) == "abcd", "the model's buffer was not saved")
	for name in ([]string{"a/../..\\evil?.png", "nul.png", ".hidden.png", "asset.png", ""}) {
		clean := services.embedded_saved_name({id = "0123456789abcdef", path = name, kind = .Texture})
		assert(clean != "" && clean[0] != '.' && !strings.contains_any(clean, "/\\?"), clean)
		assert(clean != "nul.png")
	}
	close_world(&world)
}

main :: proc() {
	_ = os.make_directory(FOLDER)
	defer os.remove_all(FOLDER)
	write("shape.obj", "o Shape\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
	write("icon.svg", `<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"><rect width="8" height="8"/></svg>`)
	write("beep.wav", "RIFF____WAVEdata")
	write("model.gltf", `{"asset":{"version":"2.0"},"buffers":[{"uri":"model.bin","byteLength":4}]}`)
	write("model.bin", "abcd")

	source: World
	open_world(&source)
	run(
		&source,
		`
local folder = "build/embedded-assets-smoke/"
for name, file in { Shape = "shape.obj", Model = "model.gltf" } do
	local part = Instance.new("MeshPart")
	part.Name = name
	part.MeshId = folder .. file
	part.Parent = workspace
end
local image = Instance.new("ImageLabel")
image.Image = folder .. "icon.svg"
image.Parent = game:GetService("StarterGui")
local sound = Instance.new("Sound")
sound.SoundId = folder .. "beep.wav"
sound.Parent = workspace
assert(game:GetService("ExportService"):ExportToFileSync(folder .. "source.kine"))
`,
		"save",
	)
	close_world(&source)
	for name in ([]string{"shape.obj", "icon.svg", "beep.wav", "model.gltf", "model.bin"}) {
		_ = os.remove(fmt.tprintf("%s/%s", FOLDER, name))
	}

	game: World
	open_world(&game)
	run(
		&game,
		`
local assets = game:GetService("AssetService")
local path = "build/embedded-assets-smoke/source.kine"
assert(#assets:GetEmbeddedAssets() == 0, "a new game already has assets")
local list = assets:GetEmbeddedAssets(path)
assert(#list == 4, "expected 4 assets, found " .. #list)
local kinds = {}
for _, asset in list do
	assert(asset.Size > 0 and #asset.Id >= 16 and asset.Uri == "")
	kinds[string.match(asset.Path, "[^/]+$")] = asset
end
assert(kinds["shape.obj"].Kind == "Mesh" and kinds["model.gltf"].Kind == "Mesh")
assert(kinds["icon.svg"].Kind == "Image" and kinds["beep.wav"].Kind == "Sound")
assert(#assets:GetEmbeddedAssets() == 0, "listing a file loaded its assets")

local uri = assets:ImportEmbeddedAsset(path, kinds["shape.obj"].Id)
assert(uri == assets:ImportEmbeddedAsset(path, kinds["shape.obj"].Id), "importing twice made two assets")
local gltf = assets:ImportEmbeddedAsset(path, kinds["model.gltf"].Id)
local loaded = assets:GetEmbeddedAssets()
assert(#loaded == 2 and loaded[1].Uri == uri and loaded[1].Kind == "Mesh")

local model = game:GetService("ExportService"):ImportFile(uri)
local part = model:FindFirstChildWhichIsA("MeshPart")
assert(part.MeshId == uri, "the imported part points at " .. part.MeshId)
model.Parent = workspace
local other = Instance.new("MeshPart")
other.MeshId = gltf
other.Parent = workspace

for _, call in {
	function() assets:ImportEmbeddedAsset(path, "0000000000000000") end,
	function() assets:GetEmbeddedAssets("build/embedded-assets-smoke/missing.kine") end,
} do
	assert(not pcall(call), "a bad request was accepted")
end
assets:ReleaseEmbeddedAssets()
assert(game:GetService("ExportService"):ExportToFileSync("build/embedded-assets-smoke/copy.kine"))
`,
		"import",
	)
	close_world(&game)

	write("broken.kine", "KINE\x0c\xff\xff\xff\xff")
	saved: World
	open_world(&saved)
	run(
		&saved,
		`
local assets = game:GetService("AssetService")
local list = assets:GetEmbeddedAssets("build/embedded-assets-smoke/copy.kine")
assert(#list == 2, "the saved game holds " .. #list .. " assets")
assert(not pcall(function() assets:GetEmbeddedAssets("build/embedded-assets-smoke/broken.kine") end))
`,
		"reload",
	)
	loaded := 0
	run(&saved, `for _, a in game:GetService("AssetService"):GetEmbeddedAssets("build/embedded-assets-smoke/copy.kine") do game:GetService("AssetService"):ImportEmbeddedAsset("build/embedded-assets-smoke/copy.kine", a.Id) end`, "import all")
	for index in 0 ..< assetstore.Count() {
		entry, _ := assetstore.At(index)
		if entry.kind == .Path_File {
			assert(string(entry.bytes) == "abcd", "the model lost its buffer")
			loaded += 1
		}
	}
	assert(loaded == 1, "the model's buffer did not come along")
	close_world(&saved)
	uploads()
	saves()
	fmt.println("EMBEDDED_ASSETS_SMOKE_PASSED")
}
