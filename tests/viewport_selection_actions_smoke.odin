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
		"../kinemium-editor/internal/viewport_selection_actions.luau",
		context.allocator,
	)
	assert(file_error == nil)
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
Actions.execute("ungroup", {group})
assert(a.Parent == workspace and b.Parent == workspace and group.Parent == nil)
history[#history].undo()
assert(a.Parent == group and b.Parent == group)
history[#history].redo()
assert(a.Parent == workspace and b.Parent == workspace)
Selection:Set({a,b})
local priorHistory = #history
Actions.execute("union", {a,b})
assert(#history == priorHistory + 1, "Union must create undo history")
local union = Selection:Get()[1]
assert(union:IsA("UnionOperation") and union.Parent == workspace)
assert(a.Parent == nil and b.Parent == nil)
history[#history].undo()
assert(a.Parent == workspace and b.Parent == workspace and union.Parent == nil)
history[#history].redo()
assert(union.Parent == workspace and a.Parent == nil)
history[#history].undo()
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
	fmt.println("VIEWPORT_SELECTION_ACTIONS_SMOKE_PASSED")
}
