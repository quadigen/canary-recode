package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

SOURCE :: `
local log = {}
local function record(entry) table.insert(log, entry) end

Classes.define("Crate", {
    Properties = {
        Health = { Type = "number", Default = 100 },
        Serial = { Type = "number", Default = 0 },
        Locked = { Type = "boolean", Default = false },
    },
    Methods = {
        Hit = function(self, amount) self.Health -= amount return self.Health end,
    },
    Hooks = {
        Init = function(self)
            self.Serial += 1
            record("init:" .. self.Serial)
        end,
        Get = function(self, key)
            if key == "Percent" then return self.Health / 100 end
        end,
        Set = function(self, key, value)
            if key == "Locked" then return false end
            if key == "Health" then
                self.Health = math.clamp(value, 0, 100)
                return false
            end
        end,
        Changed = function(self, key)
            record("changed:" .. key)
        end,
        Namecall = function(self, method, ...)
            record("call:" .. method)
            if method == "Ping" then return "pong", select("#", ...) end
        end,
        Destroying = function(self)
            record("destroying:" .. self.Serial)
        end,
    },
})

local crate = Instance.new("Crate")
assert(crate.Serial == 1 and log[1] == "init:1", "Init runs on Instance.new without triggering hooks")
assert(#log == 1, "writes inside Init skip Set and Changed")

assert(crate.Percent == 1, "Get adds a computed member")
assert(crate.Health == 100, "Get falls through when it returns nothing")

crate.Health = 250
assert(crate.Health == 100, "Set clamps through a nested write")
crate.Health = -5
assert(crate.Health == 0, "Set clamps low values")

crate.Locked = true
assert(crate.Locked == false, "Set returning false cancels the write")

table.clear(log)
crate.Name = "Box"
assert(crate.Name == "Box" and log[1] == "changed:Name", "Changed sees built-in properties")

table.clear(log)
local a, b = crate:Ping(1, 2, 3)
assert(a == "pong" and b == 3, "Namecall can answer a call")
assert(crate:Hit(0) == 0, "Namecall falls through to methods")
assert(#crate:GetChildren() == 0, "Namecall falls through to built-in methods")
assert(log[1] == "call:Ping" and log[2] == "call:Hit" and log[3] == "call:GetChildren", "Namecall sees every call")

table.clear(log)
crate.Health = 40
local folder = Instance.new("Folder")
crate.Parent = folder
local copy = folder:Clone()
local cloned = copy:FindFirstChild("Box")
assert(cloned and cloned.Serial == 2 and cloned.Health == 40, "Init runs on clones after values are copied")

local data = game:GetService("SerializationService"):SerializeInstancesAsync({ folder })
local loaded = game:GetService("SerializationService"):DeserializeInstancesAsync(data)[1]:FindFirstChild("Box")
assert(loaded and loaded.Serial == 2 and loaded.Health == 40, "Init runs on loaded instances")

table.clear(log)
crate:Destroy()
assert(log[1] == "call:Destroy" and log[2] == "destroying:1", "Destroying hook runs after the Destroy call is seen")

Classes.define("Bomb", {
    Extends = "Crate",
    Hooks = {
        Init = function(self) self.Serial = 99 end,
    },
})
local bomb = Instance.new("Bomb")
assert(bomb.Serial == 99, "subclass hook overrides the parent hook")
assert(bomb.Percent == 1, "subclass inherits the parent's other hooks")

Classes.define("Faulty", {
    Hooks = { Init = function() error("refused") end },
})
local ok, err = pcall(Instance.new, "Faulty")
assert(not ok and string.find(err, "Faulty.Init hook"), "Init errors fail Instance.new")

local ok2, err2 = pcall(Classes.define, "Odd", { Hooks = { Created = function() end } })
assert(not ok2 and string.find(err2, "unknown hook"), "unknown hooks are rejected")

assert(table.find(Classes.get("Crate").Hooks, "Namecall"), "Classes.get lists hooks")

local keeper = Instance.new("Crate")
keeper.Name = "Keeper"
keeper:SetAttribute("Tag", "kept")
local seen = 0
keeper.ChildAdded:Connect(function() seen += 1 end)
assert(not pcall(Classes.undefine, "Crate"), "undefine refuses while Bomb extends Crate")
Classes.undefine("Bomb")
assert(bomb.ClassName == "Crate" and bomb.Serial == 99, "Bomb instances become Crates and keep Crate values")
Classes.undefine("Crate")
assert(Classes.get("Crate") == nil and table.find(Classes.list(), "Crate") == nil, "Crate is gone")
assert(keeper.ClassName == "Folder" and keeper:IsA("Folder"), "instances become the base class")
assert(keeper.Name == "Keeper" and keeper:GetAttribute("Tag") == "kept", "built-in state survives")
Instance.new("Folder").Parent = keeper
assert(seen == 1, "built-in connections survive")
assert(not pcall(function() return keeper.Health end), "custom properties are gone")
assert(not pcall(function() return keeper:Hit(1) end), "methods are gone")
assert(not pcall(function() return keeper.Percent end), "hooks are gone")
assert(not pcall(Instance.new, "Crate"), "the class can't be created")
assert(not pcall(Classes.undefine, "Folder"), "built-in classes can't be undefined")
assert(not pcall(Classes.undefine, "Crate"), "undefining twice fails")

Classes.define("Crate", { Properties = { Weight = { Type = "number", Default = 5 } } })
assert(Instance.new("Crate").Weight == 5, "the name can be defined again with a new schema")
assert(keeper.ClassName == "Folder", "old instances stay converted")
`

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	ok, err := vm.Run(&script_vm, SOURCE, "custom_class_hooks")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("custom class hooks smoke failed")
	}
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("CUSTOM_CLASS_HOOKS_SMOKE_PASSED")
}
