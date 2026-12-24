package main

import assetstore "../src/engine/assetstore"
import k "../src/engine/bindings"
import image "../src/engine/imagecodec"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

FIXTURES :: #directory + "fixtures/formats/"
EDITOR_INTERNAL :: #directory + "../../kinemium-editor/internal/"

TEXTURE_EXTENSIONS := []string {
	"png", "jpg", "jpeg", "bmp", "gif", "webp", "tga", "ico", "dds", "ktx", "ktx2",
	"exr", "hdr", "qoi", "psd", "ppm", "pgm", "pnm",
}

MESH_FILES := []string {
	"cube.obj", "cube.ply", "cube.dxf", "cube.gltf", "cube_webp.glb", "cube_ktx2.glb",
	"cube_draco.glb", "cube.3ds", "cube.x", "cube.lwo", "cubes.ase", "sample.ac", "sample.amf",
	"sample.ogex", "cube.md5mesh", "triangle.smd", "spheres.ms3d", "cylinder.nff", "sample.x3d",
	"cube.dae", "box.3mf", "cube.off", "sample.fbx", "triangle.stl",
}

read :: proc(path: string) -> []u8 {
	data, err := os.read_entire_file(path, context.allocator)
	fmt.assertf(err == nil, "missing file %s", path)
	return data
}

extension :: proc(path: string) -> string {
	return path[strings.last_index_byte(path, '.') + 1:]
}

check_texture :: proc(name: string) {
	data := read(strings.concatenate({FIXTURES, name}, context.temp_allocator))
	defer delete(data)
	info_width, info_height, width, height, channels: i32
	pixels := image.load_from_memory(raw_data(data), i32(len(data)), &width, &height, &channels, 4)
	fmt.assertf(pixels != nil, "%s must decode", name)
	defer image.image_free(pixels)
	fmt.assertf(width == 16 && height == 16, "%s decoded as %dx%d", name, width, height)
	assert(image.info_from_memory(raw_data(data), i32(len(data)), &info_width, &info_height, &channels) != 0, name)
	fmt.assertf(info_width == 16 && info_height == 16, "%s info is %dx%d", name, info_width, info_height)

	expected := [4][3]int{{40, 110, 220}, {235, 120, 40}, {60, 180, 90}, {160, 30, 60}}
	for color, quadrant in expected {
		x, y := 4 + (quadrant % 2) * 8, 4 + (quadrant / 2) * 8
		pixel := pixels[(y * 16 + x) * 4:]
		if extension(name) == "pgm" {
			assert(pixel[0] == pixel[1] && pixel[1] == pixel[2], name)
		} else {
			for channel in 0 ..< 3 {
				fmt.assertf(
					abs(int(pixel[channel]) - color[channel]) <= 14,
					"%s quadrant %d is %v, expected %v",
					name, quadrant, pixel[:3], color,
				)
			}
		}
		assert(pixel[3] == 255, name)
	}

	for cut in ([]int{0, 1, 4, 13, 32, len(data) / 4, len(data) / 2, len(data) - 1}) {
		if cut >= len(data) {continue}
		partial := image.load_from_memory(raw_data(data), i32(cut), &width, &height, &channels, 4)
		if partial != nil {image.image_free(partial)}
	}
}

check_mesh :: proc(path: string, required: bool) -> bool {
	c_path := strings.clone_to_cstring(path, context.temp_allocator)
	mesh := k.Kine_Filament_LoadMeshDataFromPath(c_path)
	if mesh == nil {
		fmt.assertf(!required, "%s must load", path)
		return false
	}
	defer k.Kine_Filament_DestroyMeshData(mesh)
	vertices := k.Kine_Filament_GetMeshDataVertexCount(mesh)
	indices := k.Kine_Filament_GetMeshDataIndexCount(mesh)
	fmt.printfln("%s: %d vertices, %d triangles", path[strings.last_index_byte(path, '/') + 1:], vertices, indices / 3)
	fmt.assertf(vertices >= 3 && indices >= 3 && indices % 3 == 0, "%s has no triangles", path)
	return true
}

check_mesh_fixture :: proc(name: string) {
	path := strings.concatenate({FIXTURES, name}, context.temp_allocator)
	check_mesh(path, true)
	hint := strings.clone_to_cstring(extension(name), context.temp_allocator)
	data := read(path)
	defer delete(data)
	if extension(name) != "gltf" {
		mesh := k.Kine_Filament_LoadMeshDataFromMemoryIndexed(raw_data(data), uintptr(len(data)), hint, 0)
		fmt.assertf(mesh != nil, "%s must load from memory", name)
		k.Kine_Filament_DestroyMeshData(mesh)
	}
	for cut in ([]int{1, 16, len(data) / 4, len(data) / 2, len(data) - 1}) {
		if cut >= len(data) {continue}
		partial := k.Kine_Filament_LoadMeshDataFromMemoryIndexed(raw_data(data), uintptr(cut), hint, 0)
		if partial != nil {k.Kine_Filament_DestroyMeshData(partial)}
	}
}

check_editor :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}
	source := strings.builder_make()
	defer strings.builder_destroy(&source)
	strings.write_string(&source, "local Formats = (function()\n")
	strings.write_string(&source, string(read(EDITOR_INTERNAL + "image_formats.luau")))
	strings.write_string(&source, "\nend)()\nlocal Gltf = (function()\n")
	strings.write_string(&source, string(read(EDITOR_INTERNAL + "path_tracer/gltf.luau")))
	strings.write_string(&source, "\nend)()\nlocal listed = {}\nfor _, name in ipairs(Formats.extensions) do listed[name] = true end\n")
	for name in TEXTURE_EXTENSIONS {
		fmt.sbprintf(&source, "assert(listed.%s and Formats.supports('A.%s'), '%s')\nlisted.%s = nil\n", name, strings.to_upper(name, context.temp_allocator), name, name)
	}
	strings.write_string(&source, `
assert(next(listed) == nil, "the editor lists an extension the engine does not")
assert(not Formats.supports("a.luau") and not Formats.supports("png"))
local filesystem = game:GetService("Filesystem")
`)
	fmt.sbprintf(&source, "local folder = %q\n", FIXTURES)
	strings.write_string(&source, `
for file, magic in pairs({ ["cube_webp.glb"] = "RIFF", ["cube_ktx2.glb"] = "\171KTX", ["cube.gltf"] = "path" }) do
	local meshes = Gltf.parse(filesystem:ReadFile(folder .. file), file, folder, function(path)
		return filesystem:ReadFile(path)
	end, 0)
	assert(#meshes == 1, file)
	local material = meshes[1].Material
	local found = nil
	for _, value in pairs(material) do
		if type(value) == "table" and value.Key then found = value end
	end
	assert(found, file .. " must keep its texture")
	if magic ~= "path" then
		assert(string.sub(buffer.tostring(found.Load()), 1, 4) == magic, file .. " must use the extension image")
	end
end
`)
	ok, err := vm.RunInternal(&script_vm, strings.to_string(source), "asset_formats_editor")
	assert(ok, err)
	fmt.println("ASSET_FORMATS_EDITOR_PASSED")
}

main :: proc() {
	if len(os.args) > 1 {
		loaded := 0
		for path in os.args[1:] {
			if check_mesh(path, false) {loaded += 1} else {fmt.println("NOT LOADED", path)}
		}
		fmt.printfln("%d of %d loaded", loaded, len(os.args) - 1)
		return
	}
	for name in TEXTURE_EXTENSIONS {
		fmt.assertf(assetstore.Is_Texture_Extension(name), "%s must be importable", name)
		switch name {
		case "jpeg":
		case "dds":
			check_texture("quadrants_bc1.dds")
			check_texture("quadrants_bc7.dds")
		case "ktx":
			check_texture("quadrants_bc1.ktx")
			check_texture("quadrants_etc2.ktx")
		case "ktx2":
			check_texture("quadrants_uastc.ktx2")
			check_texture("quadrants_etc1s.ktx2")
		case:
			check_texture(strings.concatenate({"quadrants.", name}, context.temp_allocator))
		}
	}
	fmt.println("ASSET_FORMATS_TEXTURES_PASSED")
	for name in MESH_FILES {
		fmt.assertf(assetstore.Is_Mesh_Extension(extension(name)), "%s must be importable", name)
		check_mesh_fixture(name)
	}
	fmt.println("ASSET_FORMATS_MESHES_PASSED")
	if os.exists(EDITOR_INTERNAL + "image_formats.luau") {check_editor()}
	fmt.println("ASSET_FORMATS_SMOKE_PASSED")
}
