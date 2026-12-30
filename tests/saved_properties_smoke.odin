package main

import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

run :: proc(state: ^vm.VM, source, label: string) {
	ok, err := vm.RunInternal(state, source, label)
	if !ok {
		fmt.eprintln(label, err)
		panic("script failed")
	}
}

SETUP :: `
local color = Color3.new(0.2, 0.7, 0.4)
VALUES = {
	{"Frame", "Interactable", false}, {"Frame", "SelectionOrder", 3}, {"Frame", "AutoLocalize", false},
	{"TextLabel", "AutoLocalize", false}, {"ImageLabel", "SliceScale", 2}, {"ImageButton", "SliceScale", 2},
	{"ScreenGui", "ZIndexBehavior", Enum.ZIndexBehavior.Global},
	{"SurfaceGui", "SizingMode", Enum.SurfaceGuiSizingMode.PixelsPerStud, Enum.SurfaceGuiSizingMode.FixedSize},
	{"Seat", "Disabled", true}, {"Actor", "ModelStreamingMode", Enum.ModelStreamingMode.Atomic},
	{"ConeHandleAdornment", "Shading", Enum.AdornShading.Shaded},
	{"SelectionBox", "Color3", color},
	{"Highlight", "Adornee", "part"}, {"SurfaceGui", "Adornee", "part"}, {"BoxHandleAdornment", "Adornee", "part"},
	{"SelectionBox", "Adornee", "part"}, {"BillboardGui", "Adornee", "part"},
	{"ViewportFrame", "CurrentCamera", "camera"}, {"Animator", "MeshPart", "mesh"},
}
ROOT = game:GetService("ReplicatedStorage")
`

main :: proc() {
	first_vm, second_vm := vm.New(), vm.New()
	first, second: engine_runtime.Environment
	engine_runtime.Environment_Init(&first, &first_vm, nil, .Editor)
	engine_runtime.Environment_Init(&second, &second_vm, nil, .Editor)

	run(
		&first_vm,
		SETUP +
		`
local targets = {part = Instance.new("Part"), camera = Instance.new("Camera"), mesh = Instance.new("MeshPart")}
for name, target in targets do target.Name = name target.Parent = ROOT end
for i, value in VALUES do
	for j = 3, #value do
		local object = Instance.new(value[1])
		object.Name = "object" .. i
		object[value[2]] = targets[value[j]] or value[j]
		object.Parent = ROOT
		if not targets[value[j]] then
			assert(object[value[2]] == value[j], value[1] .. "." .. value[2] .. " was not set")
		end
		if j < #value then object:Destroy() end
	end
end
`,
		"make",
	)

	exporter := cast(^services.ExportService)services.Ensure_Service(
		&first.services,
		"ExportService",
	)
	data, err := services.export_datamodel_snapshot(exporter, first_vm.L)
	assert(serializer.Error_Is_None(err))
	assert(services.Restore_Map(&second.services, second_vm.L, data, "saved_properties.kine"))

	run(
		&second_vm,
		SETUP +
		`
local lost = {}
for i, value in VALUES do
	local object = ROOT:FindFirstChild("object" .. i)
	assert(object and object.ClassName == value[1])
	local now, want = object[value[2]], value[#value]
	if type(want) == "string" then
		if now ~= ROOT:FindFirstChild(want) then table.insert(lost, value[1] .. "." .. value[2]) end
	elseif typeof(want) == "Color3" then
		if math.abs(now.R - want.R) + math.abs(now.G - want.G) + math.abs(now.B - want.B) > 0.01 then table.insert(lost, value[1] .. "." .. value[2]) end
	elseif now ~= want then table.insert(lost, value[1] .. "." .. value[2]) end
end
assert(#lost == 0, "saving and opening lost " .. table.concat(lost, ", "))
`,
		"check",
	)
	run(
		&first_vm,
		`
-- Clones have to look like the original too.
local frame = Instance.new("Frame")
frame.BorderColor3 = Color3.new(0.1, 0.9, 0.3)
assert(frame:Clone().BorderColor3 == frame.BorderColor3, "a cloned Frame lost its BorderColor3")
local shadow = Instance.new("UIShadow")
shadow.ShowForText = not shadow.ShowForText
assert(shadow:Clone().ShowForText == shadow.ShowForText, "a cloned UIShadow lost ShowForText")
local team = Instance.new("Team")
team.TeamColor = Color3.new(1, 0.25, 0) team.AutoAssignable = not team.AutoAssignable
assert(team:Clone().TeamColor == team.TeamColor and team:Clone().AutoAssignable == team.AutoAssignable, "a cloned Team lost its settings")
`,
		"clone",
	)
	fmt.println("SAVED_PROPERTIES_SMOKE_PASSED")
	os.exit(0)
}
