package main

import assetstore "../src/engine/assetstore"
import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "surface_appearance_smoke")
	assert(ok, err)
}

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}
	tga: [18 + 3]u8
	tga[2] = 2; tga[12] = 1; tga[14] = 1; tga[16] = 24; tga[17] = 32
	tga[18] = 30; tga[19] = 20; tga[20] = 10
	texture_id := assetstore.Register(tga[:], "surface-color.tga", .Texture)
	assert(texture_id != "")
	defer delete(texture_id)
	texture_uri := assetstore.Make_Uri(texture_id)
	defer delete(texture_uri)
	run(
		&script_vm,
		`
root = Instance.new("Model", workspace)
appearance = Instance.new("SurfaceAppearance", root)
assert(appearance:IsA("SurfaceAppearance") and appearance.ClassName == "SurfaceAppearance")
assert(appearance.AlphaMode == Enum.AlphaMode.Overlay)
assert(appearance.Color == Color3.new(1, 1, 1))
assert(appearance.EmissiveTint == Color3.new(1, 1, 1))
assert(appearance.EmissiveStrength == 1)
assert(appearance.ResampleMode == Enum.ResamplerMode.Default)
assert(appearance.ColorMap == "" and appearance.NormalMap == "")
assert(appearance.RoughnessMap == "" and appearance.MetalnessMap == "")
assert(appearance.EmissiveMap == "" and appearance.EmissiveMask == "")
assert(appearance.ColorMapContent.Uri == "" and not appearance.ColorMapContent.IsObject)
assert(appearance.TexturePackContent.Uri == "")
appearance.AlphaMode = Enum.AlphaMode.Transparency
assert(appearance.AlphaMode == Enum.AlphaMode.Transparency)
appearance.AlphaMode = Enum.AlphaMode.TintMask
assert(appearance.AlphaMode == Enum.AlphaMode.TintMask)
appearance.AlphaMode = Enum.AlphaMode.Opaque
assert(appearance.AlphaMode == Enum.AlphaMode.Opaque)
appearance.ResampleMode = Enum.ResamplerMode.Pixelated
assert(appearance.ResampleMode == Enum.ResamplerMode.Pixelated)
appearance.ResampleMode = Enum.ResampleMode.Nearest
assert(appearance.ResampleMode == Enum.ResamplerMode.Pixelated)
appearance.ResampleMode = Enum.ResampleMode.Linear
assert(appearance.ResampleMode == Enum.ResamplerMode.Default)
appearance.ResampleMode = Enum.ResamplerMode.Default
appearance.Color = Color3.new(0.25, 0.5, 0.75)
appearance.EmissiveTint = Color3.new(1, 0.5, 0.25)
appearance.EmissiveStrength = 2.5
appearance.EmissiveStrength = -1
assert(appearance.EmissiveStrength == 0)
appearance.EmissiveStrength = 2.5
assert(not pcall(function() appearance.EmissiveStrength = 0/0 end))
assert(not pcall(function() appearance.AlphaMode = Enum.Material.Plastic end))
appearance.ColorMap = "build/sa-color.tga"
assert(appearance.ColorMapContent.Uri == "build/sa-color.tga")
appearance.NormalMapContent = Content.fromUri("build/sa-normal.tga")
assert(appearance.NormalMap == "build/sa-normal.tga")
appearance.RoughnessMap = "build/sa-rough.tga"
appearance.MetalnessMapContent = Content.fromAssetId(12345)
assert(appearance.MetalnessMap == "rbxassetid://12345")
appearance.EmissiveMask = "build/sa-emissive.tga"
assert(appearance.EmissiveMap == "build/sa-emissive.tga")
assert(appearance.EmissiveMaskContent.Uri == "build/sa-emissive.tga")
appearance.EmissiveMap = "build/sa-emissive2.tga"
assert(appearance.EmissiveMask == "build/sa-emissive2.tga")
appearance.TexturePackContent = Content.fromUri("build/sa-pack.tga")
assert(appearance.TexturePackContent.Uri == "build/sa-pack.tga")
mesh = Instance.new("MeshPart", root)
mesh.Name = "Subject"
appearance.Parent = mesh
plain = Instance.new("Part", root)
plain.Name = "Plain"
copy = appearance:Clone()
assert(copy.AlphaMode == appearance.AlphaMode and copy.Color == appearance.Color)
assert(copy.ColorMap == appearance.ColorMap and copy.NormalMap == appearance.NormalMap)
assert(copy.EmissiveTint == appearance.EmissiveTint and copy.EmissiveStrength == 2.5)
assert(copy.TexturePackContent.Uri == "build/sa-pack.tga")
copy.Parent = mesh
copy:Destroy()
local assets = game:GetService("AssetService")
local created = assets:CreateSurfaceAppearanceAsync({
	ColorMap = Content.fromUri("build/sa-created.tga"),
	MetalnessMap = Content.fromAssetId(678),
})
assert(created:IsA("SurfaceAppearance"))
assert(created.ColorMap == "build/sa-created.tga")
assert(created.MetalnessMap == "rbxassetid://678")
created.EmissiveStrength = 20
assert(created.EmissiveStrength == 20)
created:Destroy()
local image = assets:CreateEditableImage({Size = Vector2.new(2, 2)})
appearance.ColorMapContent = Content.fromObject(image)
assert(appearance.ColorMapContent.IsObject)
assert(appearance.ColorMapContent.ObjectId > 0)
assert(appearance.ColorMap == "")
appearance.ColorMap = "build/sa-color.tga"
assert(not appearance.ColorMapContent.IsObject)
`,
	)
	vm.GetGlobal(script_vm.L, "root")
	root := classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	vm.GetGlobal(script_vm.L, "mesh")
	mesh_object := classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(classes.SurfaceAppearance_Find(mesh_object) != nil)
	vm.GetGlobal(script_vm.L, "plain")
	plain_object := classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(classes.SurfaceAppearance_Find(plain_object) == nil)
	run(
		&script_vm,
		fmt.tprintf("appearance.ColorMap = %q", texture_uri),
	)
	data, err := serializer.Serialize(&env.classes, script_vm.L, root)
	assert(serializer.Error_Is_None(err), "surface appearance serialization failed")
	defer delete(data)
	loaded, load_err := serializer.Deserialize(&env.classes, script_vm.L, nil, data)
	assert(serializer.Error_Is_None(load_err), "surface appearance deserialization failed")
	classes.Push_Object(script_vm.L, loaded)
	vm.SetGlobalFromStack(&script_vm, "loaded")
	run(
		&script_vm,
		`
root:Destroy()
loaded.Parent = workspace
local restored_mesh = loaded:FindFirstChild("Subject")
assert(restored_mesh ~= nil and restored_mesh:IsA("MeshPart"))
local restored = restored_mesh:FindFirstChildOfClass("SurfaceAppearance")
assert(restored ~= nil, "SurfaceAppearance did not round-trip")
assert(restored.AlphaMode == Enum.AlphaMode.Opaque)
assert(restored.Color == Color3.new(0.25, 0.5, 0.75))
assert(restored.EmissiveTint == Color3.new(1, 0.5, 0.25))
assert(restored.EmissiveStrength == 2.5)
assert(string.sub(restored.ColorMap, 1, 12) == "kineasset://", restored.ColorMap)
assert(string.sub(restored.ColorMapContent.Uri, 1, 12) == "kineasset://")
assert(restored.NormalMap == "build/sa-normal.tga")
assert(restored.RoughnessMap == "build/sa-rough.tga")
assert(restored.EmissiveMask == "build/sa-emissive2.tga")
assert(restored.TexturePackContent.Uri == "build/sa-pack.tga")
loaded:Destroy()
`,
	)
	classes.Step(&env.classes, script_vm.L, 0, phase = .Render_3D)
	fmt.println("SURFACE_APPEARANCE_SMOKE_PASSED")
}
