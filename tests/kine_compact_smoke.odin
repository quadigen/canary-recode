package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:path/filepath"

run_script :: proc(script_vm: ^vm.VM, source: string, label: string) {
	ok, err := vm.Run(script_vm, source, label)
	if !ok {
		fmt.eprintln(label, "failed:", err)
		panic(label)
	}
	delete(err)
}

build_scene :: proc(script_vm: ^vm.VM) -> ^classes.Object {
	run_script(
		script_vm,
		`
local root = Instance.new("Model")
root.Name = "ProbeRoot"
local camera = Instance.new("Camera", root)
camera.Name = "ReferenceCamera"
local part = Instance.new("Part", root)
part.Name = "ProbePart"
part.CFrame = CFrame.new(10.5, -3.25, 0.1, 0, 1, 0, -1, 0, 0, 0, 0, 1)
part.Size = Vector3.new(4, 1, 2)
part.Color = Color3.fromRGB(255, 128, 0)
part:SetAttribute("Count", 42)
part:SetAttribute("Test", camera)
part:SetAttribute("Negative", -7)
part:SetAttribute("Ratio", 0.25)
part:SetAttribute("Whole", 5.0)
part:SetAttribute("Label", "repeated label")
part:SetAttribute("Flag", true)
part:SetAttribute("When", DateTime.fromUnixTimestampMillis(1700000000123))
part:SetAttribute("Tween", TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 3, true, 0.25))
part:SetAttribute("Faces", Faces.new(Enum.NormalId.Top, Enum.NormalId.Front))
part:SetAttribute("Axes", Axes.new(Enum.Axis.X, Enum.Axis.Z))
part:SetAttribute("Range", NumberRange.new(1, 9))
part:SetAttribute("Brick", BrickColor.new("Bright red"))
part:SetAttribute("Waypoint", PathWaypoint.new(Vector3.new(1, 2, 3), Enum.PathWaypointAction.Walk, "gate"))
local other = Instance.new("Part", root)
other.Name = "OtherPart"
other:SetAttribute("Label", "repeated label")
part:AddTag("ProbeTag")
part:AddTag("Shared")
other:AddTag("Shared")
local script = Instance.new("Script", root)
script.Name = "ProbeScript"
ProbeRoot = root
`,
		"build_probe",
	)
	vm.GetGlobal(script_vm.L, "ProbeRoot")
	root := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L)
	assert(root != nil)
	for child in root.children {
		if child.name == "ProbeScript" {
			classes.Script_Set_Source(cast(^classes.Script)child, "local x = 1 -- probe marker v1")
		}
	}
	return root
}

verify_loaded :: proc(script_vm: ^vm.VM, loaded: ^classes.Object, label: string) {
	assert(loaded != nil)
	vm.PushRegistryReference(script_vm.L, loaded.lua_ref)
	vm.SetGlobalFromStack(script_vm, "LoadedRoot")
	for child in loaded.children {
		if child.name == "ProbeScript" {
			common := classes.Script_Common_Of(child)
			assert(common != nil)
			assert(
				common.source == "local x = 1 -- probe marker v1",
				fmt.tprintf("%s: source mismatch: %q", label, common.source),
			)
		}
	}
	run_script(
		script_vm,
		`
local part = LoadedRoot:FindFirstChild("ProbePart")
assert(part ~= nil, "part missing")
local camera = LoadedRoot:FindFirstChild("ReferenceCamera")
assert(camera ~= nil, "camera missing")
local cameraHandle = part:GetAttribute("Test")
assert(typeof(cameraHandle) == "InstanceHandle", "Test did not deserialize as an InstanceHandle")
assert(cameraHandle:Get() == camera, "Test InstanceHandle did not resolve to the restored Camera")
assert(part:GetAttribute("Count") == 42, "Count")
assert(part:GetAttribute("Negative") == -7, "Negative")
assert(part:GetAttribute("Ratio") == 0.25, "Ratio")
assert(part:GetAttribute("Whole") == 5, "Whole")
assert(part:GetAttribute("Label") == "repeated label", "Label")
assert(part:GetAttribute("Flag") == true, "Flag")
assert(part:GetAttribute("When").UnixTimestampMillis == 1700000000123, "When")
local tween = part:GetAttribute("Tween")
assert(tween.Time == 1.5 and tween.RepeatCount == 3 and tween.Reverses == true, "Tween")
assert(part:GetAttribute("Faces").Top and part:GetAttribute("Faces").Front, "Faces")
assert(part:GetAttribute("Axes").X and part:GetAttribute("Axes").Z, "Axes")
assert(part:GetAttribute("Range").Min == 1 and part:GetAttribute("Range").Max == 9, "Range")
assert(part.Position.X == 10.5 and math.abs(part.Position.Z - 0.1) < 1e-9, "CFrame")
assert(part.Size.X == 4 and part.Size.Y == 1, "Size")
assert(part:HasTag("ProbeTag") and part:HasTag("Shared"), "Tags")
assert(LoadedRoot:FindFirstChild("ProbeScript") ~= nil, "script missing")
`,
		label,
	)
}

main :: proc() {
	script_vm := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &script_vm)
	defer engine_runtime.Environment_Destroy(&env)
	defer vm.Close(&script_vm)

	root := build_scene(&script_vm)

	sizes: [2]int
	for version, index in ([2]u8{14, u8(serializer.KINE_VERSION)}) {
		data, err := serializer.Serialize(
			&env.classes,
			script_vm.L,
			root,
			format_version = version,
		)
		if !serializer.Error_Is_None(err) {
			serializer.Error_Print(err, "serialize: ")
			panic("serialize failed")
		}
		defer delete(data)
		assert(data[4] == version)
		sizes[index] = len(data)
		loaded, load_err := serializer.Deserialize_From_Data(&env.classes, script_vm.L, nil, data)
		if !serializer.Error_Is_None(load_err) {
			serializer.Error_Print(load_err, "load: ")
			panic("load failed")
		}
		defer classes.Destroy_Hierarchy(loaded)
		verify_loaded(&script_vm, loaded, fmt.tprintf("verify v%d", version))
	}
	fmt.printf(
		"v14: %d bytes; compact v%d: %d bytes\n",
		sizes[0],
		serializer.KINE_VERSION,
		sizes[1],
	)
	assert(sizes[1] < sizes[0], "the compact format should be smaller")

	temp_dir, temp_err := os.make_directory_temp("", "kine-compact-*", context.allocator)
	assert(temp_err == nil)
	defer {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
	}
	file_path, path_err := filepath.join([]string{temp_dir, "probe.kine"}, context.allocator)
	assert(path_err == nil)
	defer delete(file_path)
	data, err := serializer.Serialize(&env.classes, script_vm.L, root)
	assert(serializer.Error_Is_None(err))
	defer delete(data)
	write_err := serializer.Write_File_Data(file_path, data)
	assert(serializer.Error_Is_None(write_err))
	serializer.Error_Delete(&write_err)
	loaded, load_err := serializer.Deserialize_From_File(&env.classes, script_vm.L, nil, file_path)
	assert(serializer.Error_Is_None(load_err))
	defer classes.Destroy_Hierarchy(loaded)
	verify_loaded(&script_vm, loaded, "verify compact file")

	fmt.println("KINE_COMPACT_SMOKE_PASSED")
}
