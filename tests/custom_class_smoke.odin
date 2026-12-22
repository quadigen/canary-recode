package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:strings"

DEFINE_DOOR :: `
Classes.define("Door", {
    Extends = "Model",
    Properties = {
        Open = { Type = "boolean", Default = false },
        Speed = { Type = "number", Default = 4 },
        Label = { Type = "string", Default = "door" },
        Tint = { Type = "Color3", Default = Color3.new(1, 0, 0) },
        Hinge = { Type = "Instance", Class = "BasePart" },
        Secret = { Type = "string", Default = "", Replicate = false },
        Mode = { Type = "Enum.Material", Default = Enum.Material.Wood },
    },
    Events = { "Opened" },
    Methods = {
        Toggle = function(self, by)
            self.Open = not self.Open
            if self.Open then Classes.fire(self, "Opened", by) end
            return self.Open, by
        end,
    },
})
`

FIRST ::
	DEFINE_DOOR +
	`
local door = Instance.new("Door")
assert(door.ClassName == "Door", "ClassName")
assert(door:IsA("Door") and door:IsA("Model") and door:IsA("Instance"), "IsA chain")
assert(typeof(door) == "Instance", "typeof")
assert(door.Name == "Door", "default name")
assert(door.Open == false and door.Speed == 4 and door.Label == "door", "defaults")
assert(door.Hinge == nil, "instance default is nil")
assert(door.Mode == Enum.Material.Wood, "enum default")

local changes = {}
door:GetPropertyChangedSignal("Speed"):Connect(function() table.insert(changes, door.Speed) end)
door.Speed = 9
assert(door.Speed == 9 and changes[1] == 9, "set and changed signal")
assert(not pcall(function() door.Speed = "fast" end), "type checked")
assert(not pcall(function() door.Mode = Enum.Font.Arial end), "enum type checked")
local part = Instance.new("Part")
door.Hinge = part
assert(door.Hinge == part, "instance property")
assert(not pcall(function() door.Hinge = Instance.new("Folder") end), "instance class filter")
assert(not pcall(function() door.Opened = 1 end), "events are not assignable")

local fired = nil
door.Opened:Connect(function(by) fired = by end)
local open, echoed = door:Toggle("alice")
assert(open == true and echoed == "alice" and door.Open == true, "method call")
assert(fired == "alice", "custom event fired")
assert(not pcall(function() Classes.fire(door, "Missing") end), "unknown event")

part.Parent = door

local copy = door:Clone()
assert(copy.ClassName == "Door" and copy.Speed == 9 and copy.Label == "door", "clone keeps custom values")
assert(copy:FindFirstChildOfClass("Part") and copy.Hinge == copy:FindFirstChildOfClass("Part"), "clone remaps internal references")
local lone = Instance.new("Door")
lone.Hinge = part
assert(lone:Clone().Hinge == part, "clone keeps external references")

local inst = Instance.new("Door")
assert(inst.Speed == 4, "new instances keep defaults")

Classes.define("CustomPart2D", {
    Extends = "Part2D",
    Properties = {
        Layer = { Type = "number", Default = 3 },
        Tint2D = { Type = "Color3", Default = Color3.new(0, 1, 0) },
    },
    Methods = {
        MoveBy = function(self, offset)
            self.Position = UDim2.fromOffset(self.Position.X.Offset + offset.X, self.Position.Y.Offset + offset.Y)
        end,
    },
})
local custom2d = Instance.new("CustomPart2D")
assert(custom2d:IsA("CustomPart2D") and custom2d:IsA("Part2D") and custom2d:IsA("GuiObject"), "2D custom class inheritance")
assert(custom2d.Layer == 3 and custom2d.Tint2D == Color3.new(0, 1, 0), "2D custom defaults")
custom2d.Position = UDim2.fromOffset(10, 20)
custom2d.Size = UDim2.fromOffset(30, 40)
custom2d:MoveBy(Vector2.new(5, 7))
assert(custom2d.Position == UDim2.fromOffset(15, 27), "2D custom methods preserve base behavior")
assert(custom2d.Position == UDim2.fromOffset(15, 27) and custom2d.Size == UDim2.fromOffset(30, 40), "2D custom instance preserves GuiObject properties")
local custom2dClone = custom2d:Clone()
assert(custom2dClone:IsA("Part2D") and custom2dClone.Layer == 3 and custom2dClone.Size == custom2d.Size, "2D custom clone")

assert(not pcall(Classes.define, "Script2", { Extends = "Script" }), "script base rejected")
assert(not pcall(Classes.define, "Bad", { Extends = "Model", Properties = { Name = { Type = "string", Default = "" } } }), "member clash")
assert(not pcall(Classes.define, "lower", {}), "lowercase name rejected")
assert(not pcall(Classes.define, "Part", {}), "built-in redefinition rejected")
assert(not pcall(Classes.define, "Bad2", { Properties = { X = { Type = "number", Default = "no" } } }), "default type checked")
assert(not pcall(Classes.define, "Bad3", { Properties = { X = { Type = "function", Default = 1 } } }), "unsupported type")
assert(not pcall(Classes.define, "BadMethod", {
    Extends = "Model",
    Methods = { Destroy = function(self) end },
}), "built-in methods remain protected")
assert(not pcall(Classes.define, "BadPropertyMethod", {
    Extends = "Door",
    Methods = { Open = function(self) end },
}), "inherited properties can't be replaced with methods")
assert(not pcall(Classes.define, "Door", { Extends = "Model" }), "conflicting redefinition rejected")
assert(Classes.get("Bad") == nil and Classes.get("Bad2") == nil, "failed definitions leave nothing behind")

local baseDoor = Instance.new("Door")
assert(baseDoor:Toggle() == true, "base method is available before subclass override")

Classes.define("SlidingDoor", {
    Extends = "Door",
    Properties = { Distance = { Type = "number", Default = 2 } },
    Methods = {
        Toggle = function(self, by)
            self.Open = true
            return "sliding:" .. tostring(by)
        end,
    },
})
local sliding = Instance.new("SlidingDoor")
assert(sliding:IsA("Door") and sliding.Speed == 4 and sliding.Distance == 2, "custom inheritance")
assert(sliding:Toggle("alice") == "sliding:alice", "subclass overrides inherited custom method")
assert(baseDoor:Toggle() == false, "overriding a method doesn't modify the parent class")

local schema = Classes.get("Door")
assert(schema.Extends == "Model" and #schema.Properties == 7 and schema.Events[1] == "Opened", "schema")
assert(schema.Methods[1] == "Toggle", "schema methods")
local names = Classes.list()
assert(#names == 3 and names[1] == "CustomPart2D" and names[2] == "Door" and names[3] == "SlidingDoor", "list")

local holder = Instance.new("Folder")
door.Parent = holder
door.Secret = "hidden"
local serializer = game:GetService("SerializationService")
local data = serializer:SerializeInstancesAsync({ holder })
SAVED = buffer.tostring(data)
local loaded = serializer:DeserializeInstancesAsync(data)[1]:FindFirstChild("Door")
assert(loaded.ClassName == "Door" and loaded.Speed == 9 and loaded.Open == true, "serialization round trip")
assert(loaded.Hinge and loaded.Hinge.Parent == loaded, "instance reference survives")
assert(loaded.Secret == "hidden", "non-replicated values still save")
`

SECOND ::
	`
local serializer = game:GetService("SerializationService")
local holder = serializer:DeserializeInstancesAsync(buffer.fromstring(SAVED))[1]
local door = holder:FindFirstChild("Door")
assert(door and door.ClassName == "Model", "loads as base class before definition")
door.Name = "Front"
local resaved = serializer:SerializeInstancesAsync({ holder })
` +
	DEFINE_DOOR +
	`
assert(door.ClassName == "Door", "placeholder adopted")
assert(door.Speed == 9 and door.Open == true and door.Secret == "hidden", "placeholder values kept")
assert(door.Hinge and door.Hinge:IsA("Part"), "placeholder instance reference kept")
assert(door:Toggle() == false, "adopted instance has methods")
local again = serializer:DeserializeInstancesAsync(resaved)[1]:FindFirstChild("Front")
assert(again.ClassName == "Door" and again.Speed == 9 and again.Label == "door", "placeholder re-save keeps custom data")

assert(pcall(function()
    Classes.define("Door", {
        Extends = "Model",
        Properties = {
            Open = { Type = "boolean", Default = false },
            Speed = { Type = "number", Default = 4 },
            Label = { Type = "string", Default = "door" },
            Tint = { Type = "Color3", Default = Color3.new(1, 0, 0) },
            Hinge = { Type = "Instance", Class = "BasePart" },
            Secret = { Type = "string", Default = "", Replicate = false },
            Mode = { Type = "Enum.Material", Default = Enum.Material.Wood },
        },
        Events = { "Opened" },
        Methods = { Toggle = function() return "hijacked" end },
    })
end), "same-trust redefinition replaces methods")
assert(door:Toggle() == "hijacked", "methods replaced")
`

run :: proc(source: string, label: string, saved: string = "") -> string {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	if saved != "" {
		vm.PushString(script_vm.L, saved)
		vm.SetGlobalFromStack(&script_vm, "SAVED")
	}
	ok, err := vm.Run(&script_vm, source, label)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("custom class smoke failed")
	}
	_ = vm.GetGlobal(script_vm.L, "SAVED")
	text, _ := vm.ToString(script_vm.L, -1)
	result := strings.clone(text)
	vm.Pop(script_vm.L)
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	return result
}

main :: proc() {
	saved := run(FIRST, "custom_class_first")
	assert(len(saved) > 0)
	second := run(SECOND, "custom_class_second", saved)
	delete(second)
	delete(saved)
	fmt.println("CUSTOM_CLASS_SMOKE_PASSED")
}
