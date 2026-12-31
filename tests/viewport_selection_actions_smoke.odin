package main

import "core:fmt"
import "core:os"
import "core:strings"

import assetstore "../src/engine/assetstore"
import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"

main :: proc() {
	target.set_mode(.Editor)
	state := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &state, nil, .Editor)
	defer {
		vm.Close(&state)
		engine_runtime.Environment_Destroy(&environment)
		assetstore.Clear()
	}

	source, file_error := os.read_entire_file(
		"kinemium-editor/internal/viewport_selection_actions.luau",
		context.allocator,
	)
	if file_error != nil {
		source, file_error = os.read_entire_file(
			"../kinemium-editor/internal/viewport_selection_actions.luau",
			context.allocator,
		)
	}
	assert(file_error == nil, "could not locate editor viewport-selection actions")
	defer delete(source)
	prolog := `
local Selection = game:GetService("Selection")
local history = {}
local notices = {}
local editorUI = {
    isAlive = function(instance)
        return instance ~= nil and pcall(function() return instance:IsDescendantOf(instance) end)
    end,
    isEditorSceneObject = function() return false end,
    svgIcon = function(body) return "svg:" .. body end,
    toast = function(_, options) table.insert(notices, options) end,
    confirm = function(_, _, callback) callback() end,
    history = {
        record = function(label, undo, redo)
            table.insert(history, { label = label, undo = undo, redo = redo })
        end,
    },
}
local preferences = { get = function() return false end }
local require = function(name)
    if name == "@internal/editor_ui" then return editorUI end
    if name == "@internal/preferences" then return preferences end
    error("Unexpected require: " .. tostring(name))
end
local function loadActions()
`
	epilog := `
end
local Actions = loadActions()
local function makePart(position)
    local part = Instance.new("Part")
    part.Anchored = true
    part.Size = Vector3.new(4,4,4)
    part.Position = Vector3.new(position,0,0)
    part.Parent = workspace
    return part
end
local a,b = makePart(0), makePart(2)
Selection:Set({a,b})
local items = Actions.items(Selection:Get())
local enabled = {}
for _, entry in ipairs(items) do if entry.value ~= nil then enabled[entry.value] = entry.enabled end end
assert(enabled.group and enabled.union and enabled.subtract and enabled.intersect)
assert(not enabled.negate)
assert(Actions.execute("group", {a,b}))
local group = Selection:Get()[1]
assert(group and group:IsA("Model") and a.Parent == group and b.Parent == group)
history[#history].undo()
assert(a.Parent == workspace and b.Parent == workspace and group.Parent == nil)
history[#history].redo()
assert(a.Parent == group and b.Parent == group)
Actions.execute("select-parent", {a})
assert(Selection:Get()[1] == group, "Select Parent should select the containing Model")
Actions.execute("select-children", {group})
assert(#Selection:Get() == 2 and Selection:Get()[1] == a and Selection:Get()[2] == b,
    "Select Children should select direct children")
Actions.execute("ungroup", {group})
assert(a.Parent == workspace and b.Parent == workspace and group.Parent == nil)
history[#history].undo()
assert(a.Parent == group and b.Parent == group)
history[#history].redo()
assert(a.Parent == workspace and b.Parent == workspace)
Actions.execute("toggle-anchor", {a,b})
assert(not a.Anchored and not b.Anchored, "Anchor toggle should unanchor a mixed selection")
history[#history].undo()
assert(a.Anchored and b.Anchored, "Undo Anchor should restore each original Anchored value")
history[#history].redo()
assert(not a.Anchored and not b.Anchored)
Actions.execute("toggle-anchor", {a,b})
assert(a.Anchored and b.Anchored, "Anchor toggle should anchor an unanchored selection")
Actions.execute("toggle-collision", {a,b})
assert(not a.CanCollide and not b.CanCollide, "Collision toggle should disable collision")
history[#history].undo()
assert(a.CanCollide and b.CanCollide, "Undo Collision should restore CanCollide")
history[#history].redo()
assert(not a.CanCollide and not b.CanCollide)
Actions.execute("toggle-collision", {a,b})
assert(a.CanCollide and b.CanCollide, "Collision toggle should re-enable collision")
a.Name = "LeftSource"
a.Color = Color3.new(0.2, 0.4, 0.6)
a.Material = Enum.Material.Neon
b.Name = "RightSource"
b.Shape = Enum.PartType.Cylinder
b.Size = Vector3.new(3, 5, 7)
Selection:Set({a,b})
local priorHistory = #history
Actions.execute("union", {a,b})
assert(#history == priorHistory + 1, "Union must create undo history")
local union = Selection:Get()[1]
local unionHistoryIndex = #history
assert(union:IsA("UnionOperation") and union.Parent == workspace)
assert(a.Parent == nil and b.Parent == nil)
history[#history].undo()
assert(a.Parent == workspace and b.Parent == workspace and union.Parent == nil)
history[#history].redo()
assert(union.Parent == workspace and a.Parent == nil)
local separateEnabled = false
for _, entry in ipairs(Actions.items({union})) do
    if entry.value == "separate" then separateEnabled = entry.enabled end
end
assert(separateEnabled, "Separate should be enabled for unions with source data")
local sourceFolderName = union:GetAttribute("KinemiumUnionSourceFolder")
local serverStorage = game:GetService("ServerStorage")
local sourceFolder = serverStorage:FindFirstChild(sourceFolderName)
assert(type(sourceFolderName) == "string" and sourceFolder ~= nil and #sourceFolder:GetChildren() == 2,
    "Union should retain full source Instances in hidden ServerStorage data")

-- Duplicating a Model containing a union must give nested unions independent source data.
local sourceModel = Instance.new("Model")
sourceModel.Name = "UnionContainer"
sourceModel.Parent = workspace
union.Parent = sourceModel
Actions.execute("duplicate", {sourceModel})
local duplicateModel = Selection:Get()[1]
local duplicateUnion = duplicateModel:FindFirstChild(union.Name)
local duplicateFolderName = duplicateUnion:GetAttribute("KinemiumUnionSourceFolder")
local duplicateFolder = serverStorage:FindFirstChild(duplicateFolderName)
assert(duplicateModel:IsA("Model") and duplicateUnion:IsA("UnionOperation"))
assert(duplicateFolder ~= nil and duplicateFolder ~= sourceFolder
    and #duplicateFolder:GetChildren() == 2,
    "Duplicated nested union should have an independent source folder")
Actions.execute("separate", {duplicateUnion})
local duplicateParts = Selection:Get()
assert(#duplicateParts == 2 and duplicateUnion.Parent == nil
    and duplicateParts[1].Parent == duplicateModel and duplicateParts[2].Parent == duplicateModel)
assert(sourceFolder.Parent == serverStorage and #sourceFolder:GetChildren() == 2,
    "Separating a duplicate must not consume the original union source data")
history[#history].undo()
assert(duplicateUnion.Parent == duplicateModel and duplicateFolder.Parent == serverStorage,
    "Undo Separate on a duplicate should restore its union and source folder")
history[#history - 1].undo()
assert(duplicateModel.Parent == nil and duplicateFolder.Parent == nil
    and union.Parent == sourceModel and sourceFolder.Parent == serverStorage,
    "Undo Duplicate should remove only the duplicate and its source data")

-- Unioning an existing union must clone its source data recursively.
local extra = makePart(12)
extra.Parent = sourceModel
Actions.execute("union", {union, extra})
local combinedUnion = Selection:Get()[1]
local combinedUnionHistoryIndex = #history
local combinedFolderName = combinedUnion:GetAttribute("KinemiumUnionSourceFolder")
local combinedFolder = serverStorage:FindFirstChild(combinedFolderName)
local nestedUnion = combinedFolder and combinedFolder:FindFirstChild(union.Name)
local nestedFolderName = nestedUnion and nestedUnion:GetAttribute("KinemiumUnionSourceFolder")
local nestedFolder = type(nestedFolderName) == "string" and serverStorage:FindFirstChild(nestedFolderName) or nil
assert(combinedUnion:IsA("UnionOperation") and combinedFolder ~= nil)
assert(nestedUnion and nestedUnion:IsA("UnionOperation")
    and nestedFolder ~= nil and nestedFolder ~= sourceFolder,
    "A union created from another union must have independent nested source data")
Actions.execute("separate", {combinedUnion})
local combinedParts = Selection:Get()
assert(#combinedParts == 2 and combinedParts[1] == nestedUnion
    and combinedParts[2].Parent == sourceModel)
Actions.execute("separate", {nestedUnion})
local nestedParts = Selection:Get()
assert(#nestedParts == 2 and nestedParts[1].Parent == sourceModel
    and nestedParts[2].Parent == sourceModel,
    "Separating a union made from another union should preserve nested source data")
history[#history].undo()
assert(nestedUnion.Parent == sourceModel and nestedFolder.Parent == serverStorage)
history[#history - 1].undo()
assert(combinedUnion.Parent == sourceModel and combinedFolder.Parent == serverStorage
    and nestedUnion.Parent == combinedFolder)
history[combinedUnionHistoryIndex].undo()
assert(union.Parent == sourceModel and extra.Parent == sourceModel and combinedUnion.Parent == nil)
combinedUnion:Destroy()

sharedUnionForToolbar = union
Actions.execute("separate", {union})
local separated = Selection:Get()
assert(#separated == 2 and union.Parent == nil, "Separate should restore both original parts")
assert(separated[1].Name == "LeftSource" and separated[1].Material == Enum.Material.Neon,
    "Separate should restore names and material")
assert(separated[1].Color == Color3.new(0.2, 0.4, 0.6),
    "Separate should restore part color")
assert(separated[2].Name == "RightSource" and separated[2].Shape == Enum.PartType.Cylinder,
    "Separate should restore part shape")
assert(separated[2].Size == Vector3.new(3, 5, 7),
    "Separate should restore part dimensions")
assert(separated[1].Parent == sourceModel and separated[2].Parent == sourceModel)
history[#history].undo()
assert(union.Parent == sourceModel and sourceFolder.Parent == serverStorage
    and separated[1].Parent == sourceFolder and separated[2].Parent == sourceFolder,
    "Undo Separate should restore the union and its hidden source folder")
history[#history].redo()
assert(union.Parent == nil and sourceFolder.Parent == nil
    and separated[1].Parent == sourceModel and separated[2].Parent == sourceModel,
    "Redo Separate should restore the source parts")
history[#history].undo()
history[unionHistoryIndex].undo()
assert(a.Parent == workspace and b.Parent == workspace and union.Parent == nil
    and sourceModel.Parent == workspace,
    "Undo Union after undoing Separate should restore the operands")
Actions.execute("subtract", {a,b})
assert(Selection:Get()[1]:IsA("UnionOperation"))
history[#history].undo()
Actions.execute("intersect", {a,b})
assert(Selection:Get()[1]:IsA("IntersectOperation"))
history[#history].undo()
Actions.execute("negate", {a})
local negated = Selection:Get()[1]
assert(negated:IsA("NegateOperation") and a.Parent == nil)
history[#history].undo()
assert(negated.Parent == nil and a.Parent == workspace)
Actions.execute("duplicate", {a,b})
local duplicates = Selection:Get()
assert(#duplicates == 2 and duplicates[1] ~= a and duplicates[2] ~= b)
history[#history].undo()
assert(duplicates[1].Parent == nil and duplicates[2].Parent == nil)
history[#history].redo()
assert(duplicates[1].Parent == workspace and duplicates[2].Parent == workspace)
Actions.execute("delete", duplicates)
assert(duplicates[1].Parent == nil and duplicates[2].Parent == nil)
history[#history].undo()
assert(duplicates[1].Parent == workspace and duplicates[2].Parent == workspace)
assert(#notices == 0, "Valid actions must not emit errors")
print("VIEWPORT_SELECTION_ACTIONS_SMOKE_PASSED", #history)
`
	script := strings.concatenate({prolog, string(source), epilog})
	defer delete(script)
	ok, err := vm.RunInternal(&state, script, "viewport_selection_actions_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("viewport selection actions failed")
	}
	topbar_source, topbar_file_error := os.read_entire_file(
		"kinemium-editor/internal/topbar_model.luau",
		context.allocator,
	)
	if topbar_file_error != nil {
		topbar_source, topbar_file_error = os.read_entire_file(
			"../kinemium-editor/internal/topbar_model.luau",
			context.allocator,
		)
	}
	assert(topbar_file_error == nil, "could not locate editor topbar model")
	defer delete(topbar_source)
	topbar_prolog := `
local Selection = game:GetService("Selection")
local calledAction = nil
local actions = {
    ICONS = {},
    execute = function(action, selection)
        calledAction = action
    end,
}
local history = { recordParents = function() end }
local require = function(name)
    if name == "@internal/change_history" then return history end
    if name == "@internal/viewport_selection_actions" then return actions end
    error("Unexpected require: " .. tostring(name))
end
local function loadModelCategory()
`
	topbar_epilog := `
end
local category = loadModelCategory()
assert(category and category.name == "Model")
local buttons = {}
for _, button in ipairs(category.buttons) do
    if button.name ~= nil then buttons[button.name] = button end
end
assert(buttons.Union and buttons.Separate and buttons.Group and buttons.Ungroup
    and buttons["Select Parent"] and buttons["Select Children"],
    "Model toolbar is missing modeling or selection tools")
buttons.Separate.callback()
assert(calledAction == "separate", "Separate toolbar button should dispatch Separate")
buttons.Union.callback()
assert(calledAction == "union", "Union toolbar button should dispatch Union")
buttons.Group.callback()
assert(calledAction == "group", "Group toolbar button should dispatch Group")
buttons.Ungroup.callback()
assert(calledAction == "ungroup", "Ungroup toolbar button should dispatch Ungroup")
buttons["Select Parent"].callback()
assert(calledAction == "select-parent")
buttons["Select Children"].callback()
assert(calledAction == "select-children")
local separateState = { enabled = nil }
function separateState:SetEnabled(enabled)
    self.enabled = enabled
end
local separateConnection = buttons.Separate.bind(separateState)
assert(separateState.enabled == false, "Separate toolbar should start disabled without a separable union")
assert(separateConnection ~= nil)
Selection:Set({ sharedUnionForToolbar })
assert(separateState.enabled == true, "Separate toolbar should enable when a separable union is selected")
Selection:Set({})
assert(separateState.enabled == false, "Separate toolbar should disable when selection no longer contains a union")
separateConnection:Disconnect()
print("MODEL_TOPBAR_SMOKE_PASSED")
`
	topbar_script := strings.concatenate({topbar_prolog, string(topbar_source), topbar_epilog})
	defer delete(topbar_script)
	ok, err = vm.RunInternal(&state, topbar_script, "model_topbar_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("Model toolbar actions failed")
	}
	fmt.println("VIEWPORT_SELECTION_ACTIONS_SMOKE_PASSED")
	fmt.println("MODEL_TOPBAR_SMOKE_PASSED")
}
