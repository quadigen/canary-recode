package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

BUILD :: `
local AssetService = game:GetService("AssetService")
local root = Instance.new("Model")
root.Name = "Root"
local camera = Instance.new("Camera", root)
camera.Name = "Target"
local part = Instance.new("Part", root)
part.Name = "Holder"
part:SetAttribute("Inside", camera)
part:SetAttribute("Later", part)
local late = Instance.new("Folder", root)
late.Name = "Late"
part:SetAttribute("Later", late)
Outside = Instance.new("Folder")
Outside.Name = "Outside"
part:SetAttribute("Outside", Outside)

function Describe(mesh)
	local lines = {}
	local function add(...)
		for _, value in {...} do
			if type(value) == "table" then
				for key, item in value do
					if type(item) == "table" then add(tostring(item.Color), item.Alpha) else table.insert(lines, tostring(item)) end
				end
			else
				table.insert(lines, tostring(value))
			end
		end
		table.insert(lines, "|")
	end
	add(mesh.FixedSize, mesh:GetVertices(), mesh:GetNormals(), mesh:GetUVs(), mesh:GetColors(), mesh:GetBones(), #mesh:GetFaces())
	for _, vertex in mesh:GetVertices() do
		add(mesh:GetPosition(vertex), mesh:GetVertexBones(vertex), mesh:GetVertexBoneWeights(vertex), mesh:GetVertexNormals(vertex), mesh:GetVertexColors(vertex), mesh:GetVertexUVs(vertex))
	end
	for face = 0, #mesh:GetFaces() - 1 do add(mesh:GetFaceVertexIDs(face)) end
	return table.concat(lines, " ")
end
Described = {}

local function mesh(name, parent, height)
	local result = Instance.new("EditableMesh")
	result.Name = name
	if parent then result.Parent = parent end
	local a = result:AddVertex(Vector3.new(0, 0, 0))
	local b = result:AddVertex(Vector3.new(1, 0, 0))
	local c = result:AddVertex(Vector3.new(0, height, 0))
	local face = result:AddTriangle(a, b, c)
	local normal = result:AddNormal(Vector3.new(0, 0, 1))
	local uv = result:AddUV(Vector2.new(0.25, 0.75))
	local color = result:AddColor(Color3.new(1, 0.5, 0), 0.5)
	result:SetFaceNormals(face, {normal, normal, normal})
	result:SetFaceUVs(face, {uv, uv, uv})
	result:SetFaceColors(face, {color, color, color})
	local bone = result:AddBone("Root")
	result:AddBone("Tip", bone)
	result:SetVertexBones(a, {bone})
	result:SetVertexBoneWeights(a, {1})
	assert(result:GetVertexBoneWeights(a)[1] == 1 and #result:GetUVs() > 0 and #result:GetNormals() > 0)
	Described[height] = Describe(result)
	return result
end
local function meshPart(name, source)
	local result = Instance.new("MeshPart", root)
	result.Name = name
	result.MeshContent = Content.fromObject(source)
end
meshPart("BeforeTree", mesh("TreeMesh", root, 2))
local shared = mesh("Shared", nil, 3)
meshPart("SharedA", shared)
meshPart("SharedB", shared)
meshPart("TwinA", mesh("Twin", nil, 4))
meshPart("TwinB", mesh("Twin", nil, 4))
SharedMesh = shared

local function image(red)
	local result = AssetService:CreateEditableImage({Size = Vector2.new(4, 2)})
	result:DrawRectangle(Vector2.new(0, 0), Vector2.new(4, 2), Color3.new(red, 0, 0), 0, Enum.ImageCombineType.Overwrite)
	return result
end
local label = Instance.new("ImageLabel", root)
label.Name = "Label"
label.Image = image(1)
local button = Instance.new("ImageButton", root)
button.Name = "Button"
button.Image = label.Image
local sprite = Instance.new("Sprite2D", root)
sprite.Name = "Sprite"
sprite.Image = label.Image
local appearance = Instance.new("SurfaceAppearance", part)
appearance.ColorMapContent = Content.fromObject(label.Image)
local stored = image(0.2)
stored.Name = "Stored"
stored.Parent = root
local other = Instance.new("ImageLabel", root)
other.Name = "OtherLabel"
other.Image = stored

local tone = AssetService:CreateEditableSound({SampleRate = 22050, Channels = 1, FrameCount = 8})
tone:SetSample(0, 0, 0.5)
local sound = Instance.new("Sound", root)
sound.Name = "Tone"
sound.AudioContent = Content.fromObject(tone)
local direct = Instance.new("Sound", root)
direct.Name = "Direct"
direct.EditableSound = tone
OriginalRoot = root
`

VERIFY :: `
local original = OriginalRoot
local root = LoadedRoot
local holder = root:FindFirstChild("Holder")
assert(root ~= original)
assert(holder:GetAttribute("Inside"):Get() == root:FindFirstChild("Target"), "handle inside")
assert(holder:GetAttribute("Later"):Get() == root:FindFirstChild("Late"), "handle to a later instance")
assert(holder:GetAttribute("Outside"):Get() == Outside, "handle outside the saved tree")

local function meshOf(name)
	local result = root:FindFirstChild(name).MeshContent.GetObject
	assert(result, name .. " lost its mesh")
	return result
end
local treeMesh = root:FindFirstChild("TreeMesh")
assert(meshOf("BeforeTree") == treeMesh, "tree mesh identity")
assert(meshOf("SharedA") == meshOf("SharedB"), "shared mesh identity")
assert(meshOf("SharedA") ~= SharedMesh, "the loaded mesh must be its own copy")
assert(meshOf("TwinA") ~= meshOf("TwinB"), "equal meshes stay separate")
for name, height in {BeforeTree = 2, SharedA = 3, TwinA = 4, TwinB = 4} do
	local mesh = meshOf(name)
	assert(#mesh:GetVertices() == 3 and #mesh:GetFaces() == 1, name .. " topology")
	assert(mesh:GetPosition(mesh:GetVertices()[3]).Y == height, name .. " position")
	assert(Describe(mesh) == Described[height], name .. " differs:\n" .. Describe(mesh) .. "\n" .. Described[height])
	mesh:AddVertex(Vector3.new(9, 9, 9))
end

local label = root:FindFirstChild("Label").Image
assert(typeof(label) == "Instance" and label.Size == Vector2.new(4, 2), "label image")
assert(buffer.readu8(label:ReadPixelsBuffer(Vector2.zero, Vector2.new(4, 2)), 0) == 255, "label pixels")
assert(root:FindFirstChild("Button").Image == label, "shared image identity")
assert(root:FindFirstChild("Sprite").Image == label, "sprite image")
assert(holder:FindFirstChildOfClass("SurfaceAppearance").ColorMapContent.GetObject == label, "appearance image")
local stored = root:FindFirstChild("Stored")
assert(root:FindFirstChild("OtherLabel").Image == stored, "tree image identity")
assert(buffer.readu8(stored:ReadPixelsBuffer(Vector2.zero, Vector2.new(4, 2)), 0) == 51, "tree image pixels")
local tone = root:FindFirstChild("Tone").AudioContent.GetObject
assert(tone and tone.SampleRate == 22050 and tone.FrameCount == 8, "sound format")
assert(tone:GetSample(0, 0) == 0.5, "sound samples")
assert(root:FindFirstChild("Direct").AudioContent.GetObject == tone, "shared sound identity")
`

run :: proc(script_vm: ^vm.VM, source, label: string) {
	ok, err := vm.Run(script_vm, source, label)
	if !ok {
		fmt.eprintln(label, "failed:", err)
		panic(label)
	}
	delete(err)
}

object_global :: proc(script_vm: ^vm.VM, name: string) -> ^classes.Object {
	vm.GetGlobal(script_vm.L, name)
	object := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(object != nil, name)
	return object
}

load :: proc(env: ^engine_runtime.Environment, script_vm: ^vm.VM, data: []u8, label: string) {
	loaded, err := serializer.Deserialize_From_Data(&env.classes, script_vm.L, nil, data)
	if !serializer.Error_Is_None(err) {
		serializer.Error_Print(err, label)
		panic(label)
	}
	vm.PushRegistryReference(script_vm.L, loaded.lua_ref)
	vm.SetGlobalFromStack(script_vm, "LoadedRoot")
	run(script_vm, VERIFY, label)
}

main :: proc() {
	saved: []u8
	for version in ([5]u8{8, 14, 15, 16, 17}) {
		for closed in ([2]bool{false, true}) {
			script_vm := vm.New()
			env: engine_runtime.Environment
			engine_runtime.Environment_Init(&env, &script_vm)
			run(&script_vm, BUILD, "build")
			root := object_global(&script_vm, "OriginalRoot")
			data, err := serializer.Serialize(&env.classes, script_vm.L, root, format_version = version)
			assert(serializer.Error_Is_None(err))
			if closed {classes.Destroy_Hierarchy(root)}
			load(&env, &script_vm, data, fmt.tprintf("v%d closed=%v", version, closed))
			resaved, again_err := serializer.Serialize(
				&env.classes,
				script_vm.L,
				object_global(&script_vm, "LoadedRoot"),
			)
			assert(serializer.Error_Is_None(again_err) && len(resaved) > 0)
			delete(resaved)
			if version == 16 && !closed {
				repeat, repeat_err := serializer.Serialize(&env.classes, script_vm.L, root)
				assert(serializer.Error_Is_None(repeat_err))
				assert(string(repeat) == string(data), "saving twice must give the same bytes")
				delete(repeat)
				saved = data
				if len(os.args) > 1 {assert(os.write_entire_file(os.args[1], data) == nil)}
			} else {
				delete(data)
			}
			fmt.printf("PASS v%d closed=%v\n", version, closed)
			engine_runtime.Environment_Destroy(&env)
			vm.Close(&script_vm)
		}
	}

	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	run(&script_vm, `
local AssetService = game:GetService("AssetService")
local region = Instance.new("Model", workspace)
region.Name = "Region"
local mesh = Instance.new("EditableMesh")
mesh:AddVertex(Vector3.new(1, 2, 3))
local inner = Instance.new("EditableMesh", region)
inner.Name = "Inner"
inner:AddVertex(Vector3.new(4, 5, 6))
for name, source in {Live = mesh, Owned = inner} do
	local part = Instance.new("MeshPart", region)
	part.Name = name
	part.MeshContent = Content.fromObject(source)
end
workspace:UnloadRegion(region)
workspace:LoadRegion("Region")
local loaded = workspace:FindFirstChild("Region")
assert(loaded.Live.MeshContent.GetObject == mesh, "streaming must keep the live mesh")
assert(loaded.Owned.MeshContent.GetObject == loaded:FindFirstChild("Inner"), "streaming must relink the saved mesh")
assert(#loaded:FindFirstChild("Inner"):GetVertices() == 1, "streaming must keep the saved vertices")

local service = game:GetService("SerializationService")
local a, b = Instance.new("Folder"), Instance.new("Folder")
a:SetAttribute("Other", b)
local copies = service:DeserializeInstancesAsync(service:SerializeInstancesAsync({a, b}))
assert(copies[1]:GetAttribute("Other"):Get() == copies[2], "handles between copied instances")
`, "streaming")
	fmt.println("PASS streaming and SerializationService")

	rejected, accepted := 0, 0
	state: u64 = 0x9E3779B97F4A7C15
	for round in 0 ..< 400 {
		broken := make([]u8, len(saved))
		copy(broken, saved)
		for _ in 0 ..< 1 + round % 4 {
			state ~= state << 13
			state ~= state >> 7
			state ~= state << 17
			broken[5 + int(state % u64(len(saved) - 5))] = u8(state >> 32)
		}
		loaded, err := serializer.Deserialize(&env.classes, script_vm.L, nil, broken)
		if serializer.Error_Is_None(err) && loaded != nil {
			accepted += 1
			classes.Destroy_Hierarchy(loaded)
		} else {
			rejected += 1
			serializer.Error_Delete(&err)
		}
		delete(broken)
	}
	fmt.printf("PASS damaged files: %d rejected, %d loaded, no crash\n", rejected, accepted)
	delete(saved)
	engine_runtime.Environment_Destroy(&env)
	vm.Close(&script_vm)
	fmt.println("KINE_REFERENCES_PASSED")
}
