package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	model, model_ok := classes.Push_New(&source.classes, &source_vm, "Model")
	assert(model_ok && model != nil)
	classes.Set_Name(model, "KineMapSmoke")
	vm.Pop(source_vm.L)
	part, part_ok := classes.Push_New(&source.classes, &source_vm, "Part")
	assert(part_ok && part != nil)
	classes.Set_Name(part, "MapMarker")
	(cast(^classes.Part)part).cframe.x = 17
	classes.Set_Parent(part, model)
	vm.Pop(source_vm.L)
	workspace_source := services.Ensure_Service(&source.services, "Workspace")
	classes.Set_Parent(model, workspace_source)
	classes.Object_Add_Tag(part, "MapMarker")
	classes.Object_Add_Tag(part, "SecondTag")
	classes.Object_Add_Tag(workspace_source, "MapWorkspace")
	ok, err := vm.Run(
		&source_vm,
		`workspace:SetAttribute("MapMode", "Playtest")`,
		"map metadata setup",
	)
	assert(ok, err)
	replicated_storage_source := services.Ensure_Service(&source.services, "ReplicatedStorage")
	value, value_ok := classes.Push_New(&source.classes, &source_vm, "NumberValue")
	assert(value_ok && value != nil)
	classes.Set_Name(value, "SharedScore")
	(cast(^classes.NumberValue)value).value = 42
	classes.Set_Parent(value, replicated_storage_source)
	vm.Pop(source_vm.L)
	replicated_first_source := services.Ensure_Service(&source.services, "ReplicatedFirst")
	first_folder, first_ok := classes.Push_New(&source.classes, &source_vm, "Folder")
	assert(first_ok && first_folder != nil)
	classes.Set_Name(first_folder, "Bootstrap")
	classes.Set_Parent(first_folder, replicated_first_source)
	vm.Pop(source_vm.L)
	server_storage_source := services.Ensure_Service(&source.services, "ServerStorage")
	secret_folder, secret_ok := classes.Push_New(&source.classes, &source_vm, "Folder")
	assert(secret_ok && secret_folder != nil)
	classes.Set_Name(secret_folder, "ServerSecret")
	classes.Set_Parent(secret_folder, server_storage_source)
	vm.Pop(source_vm.L)
	internal_folder, internal_ok := classes.Push_New(&source.classes, &source_vm, "Folder")
	assert(internal_ok && internal_folder != nil)
	classes.Set_Name(internal_folder, "__KinemiumUnionSources_smoke")
	classes.Set_Parent(internal_folder, server_storage_source)
	vm.Pop(source_vm.L)
	internal_part, internal_part_ok := classes.Push_New(&source.classes, &source_vm, "Part")
	assert(internal_part_ok && internal_part != nil)
	classes.Set_Name(internal_part, "OriginalUnionPart")
	classes.Set_Parent(internal_part, internal_folder)
	vm.Pop(source_vm.L)
	ok, err = vm.Run(
		&source_vm,
		"workspace.KineMapSmoke.MapMarker:SetAttribute(\"KinemiumUnionSourceFolder\", \"__KinemiumUnionSources_smoke\")",
		"union source metadata",
	)
	assert(ok, err)
	ok, err = vm.Run(
		&source_vm,
		"game.ServerStorage.__KinemiumUnionSources_smoke:SetAttribute(\"KinemiumInternal\", true)",
		"union source folder marker",
	)
	assert(ok, err)
	map_err := serializer.Serialize_To_File(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		"build/kine-map-smoke.kine",
	)
	serializer.Error_Print(map_err, "could not save the map: ")
	serializer.Error_Delete(&map_err)
	assert(serializer.Error_Is_None(map_err), "the map should save")

	client_vm := vm.New()
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&client, &client_vm)
	assert(!engine_runtime.Load_Map_From_Data(&client, &client_vm, nil, "empty.kine"))
	assert(engine_runtime.Load_Map(&client, &client_vm, "build/kine-map-smoke.kine"))
	workspace := services.Ensure_Service(&client.services, "Workspace")
	loaded_model := classes.Find_First_Child(workspace, "KineMapSmoke")
	assert(loaded_model != nil)
	loaded_part := classes.Find_First_Child(loaded_model, "MapMarker")
	assert(loaded_part != nil && (cast(^classes.Part)loaded_part).cframe.x == 17)
	assert(classes.Object_Has_Tag(loaded_part, "MapMarker"))
	assert(classes.Object_Has_Tag(loaded_part, "SecondTag"))
	assert(classes.Object_Has_Tag(workspace, "MapWorkspace"))
	ok, err = vm.Run(
		&client_vm,
		`
assert(workspace:GetAttribute("MapMode") == "Playtest")
local marker = workspace.KineMapSmoke.MapMarker
assert(game:GetService("CollectionService"):GetTagged("MapMarker")[1] == marker)
assert(marker:Clone():HasTag("SecondTag"))

local model = Instance.new("Model")
model:PivotTo(CFrame.new(10, 20, 30))
local part = Instance.new("Part", model)
part.Size = Vector3.new(2, 4, 6)
part.Position = Vector3.new(13, 20, 30)
local attachment = Instance.new("Attachment", part)
attachment.Position = Vector3.new(1, 0, 0)
model:ScaleTo(2)
assert(model:GetScale() == 2)
assert(model:GetPivot().Position == Vector3.new(10, 20, 30))
assert(model:GetExtentsSize() == Vector3.new(4, 8, 12))
assert(part.Position == Vector3.new(16, 20, 30))
assert(attachment.Position == Vector3.new(2, 0, 0))
local clone = model:Clone()
clone:ScaleTo(1)
assert(clone.Part.Size == Vector3.new(2, 4, 6))
assert(part.Size == Vector3.new(4, 8, 12))
`,
		"map metadata verify",
	)
	assert(ok, err)
	replicated_storage := services.Ensure_Service(&client.services, "ReplicatedStorage")
	shared_score := classes.Find_First_Child(replicated_storage, "SharedScore")
	assert(shared_score != nil && (cast(^classes.NumberValue)shared_score).value == 42)
	replicated_first := services.Ensure_Service(&client.services, "ReplicatedFirst")
	assert(classes.Find_First_Child(replicated_first, "Bootstrap") != nil)
	server_storage := services.Ensure_Service(&client.services, "ServerStorage")
	assert(classes.Find_First_Child(server_storage, "ServerSecret") != nil)
	loaded_internal := classes.Find_First_Child(server_storage, "__KinemiumUnionSources_smoke")
	assert(loaded_internal != nil)
	assert(classes.Find_First_Child(loaded_internal, "OriginalUnionPart") != nil)
	ok, err = vm.Run(
		&client_vm,
		"assert(workspace.KineMapSmoke.MapMarker:GetAttribute(\"KinemiumUnionSourceFolder\") == \"__KinemiumUnionSources_smoke\")",
		"union source attribute load",
	)
	assert(ok, err)
	fmt.println("KINE_MAP_SMOKE_PASSED")
}
