package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

DEFINE :: `
local helpers = {}
function helpers.read(self) return self.Secret end
local changedKeys = {}
_G.changedKeys = changedKeys
Classes.define("Vault", {
    Extends = "Model",
    Properties = {
        Secret = { Type = "number", Default = 7, Private = true },
        Shared = { Type = "number", Default = 1, Private = true, Replicate = true },
        Public = { Type = "number", Default = 2 },
    },
    Methods = {
        Read = function(self) return self.Secret end,
        Write = function(self, value) self.Secret = value end,
        ReadOther = function(self, other) return other.Secret end,
        ReadNested = function(self)
            local result
            local function inner() result = self.Secret end
            inner()
            return result
        end,
        ReadCoroutine = function(self)
            local result
            task.spawn(function() result = self.Secret end)
            return result
        end,
        ReadThroughHelper = function(self) return helpers.read(self) end,
        Raise = function(self) self.Public += 1 end,
    },
    Hooks = {
        Init = function(self) self.Secret += 1 end,
        Get = function(self, key) if key == "Doubled" then return self.Secret * 2 end end,
        Changed = function(self, key) table.insert(changedKeys, key) end,
    },
})
Classes.define("BigVault", {
    Extends = "Vault",
    Methods = { Peek = function(self) return self.Secret end },
})
`

SOURCE :: `
local vault = Instance.new("Vault")
local function denied(callback)
    local ok, err = pcall(callback)
    assert(not ok, "expected a private property error")
    assert(string.find(tostring(err), "private property of Vault", 1, true), tostring(err))
end

assert(vault:Read() == 8, "Init and methods use the private property")
denied(function() return vault.Secret end)
denied(function() vault.Secret = 1 end)
denied(function() vault.Shared = 1 end)
assert(vault:Read() == 8, "a rejected write changes nothing")

vault:Write(20)
assert(vault:Read() == 20)
assert(vault:ReadNested() == 20, "functions inside a method count")
assert(vault:ReadCoroutine() == 20, "a task started inside a method counts")
assert(vault.Doubled == 40, "a Get hook can share a value made from it")
denied(function() vault:ReadThroughHelper() end)

local other = Instance.new("Vault")
other:Write(55)
assert(vault:ReadOther(other) == 55, "methods reach other instances of the class")

local big = Instance.new("BigVault")
big:Write(3)
assert(big:Read() == 3, "inherited methods work on a subclass")
denied(function() big:Peek() end)
denied(function() return big.Secret end)

for index = 1, 3 do denied(function() vault:Write(index); return vault.Secret end) end

local leaked
vault:GetPropertyChangedSignal("Public"):Connect(function()
    leaked = pcall(function() return vault.Secret end)
end)
vault:Raise()
assert(leaked == false, "an event fired by a method does not share its access")

local fired = {}
vault.Changed:Connect(function(key) table.insert(fired, key) end)
vault:Write(99)
vault.Public = 9
assert(#fired == 1 and fired[1] == "Public", "private changes are not announced")

for _, name in vault:GetProperties() do
    assert(name ~= "Secret" and name ~= "Shared", "private properties are not listed")
end

local copy = vault:Clone()
assert(copy:Read() == 100, "Clone keeps the value, then Init runs")

local flags = {}
for _, property in Classes.get("Vault").Properties do flags[property.Name] = property end
assert(flags.Secret.Private and not flags.Secret.Replicate)
assert(flags.Shared.Private and flags.Shared.Replicate)
assert(not flags.Public.Private and flags.Public.Replicate)

vault.Parent = workspace
vault.Name = "Saved"
`

run :: proc(v: ^vm.VM, name, source: string) {
	ok, err := vm.Run(v, source, name)
	if !ok {fmt.eprintln(name, err); panic("custom class private smoke failed")}
}

main :: proc() {
	state := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &state, nil)
	run(&state, "define", DEFINE)
	run(&state, "private", SOURCE)

	run(
		&state,
		"round trip",
		`
local service = game:GetService("SerializationService")
local folder = Instance.new("Folder", workspace)
workspace.Saved.Parent = folder
local data = service:SerializeInstancesAsync({ folder })
local loaded = service:DeserializeInstancesAsync(data)[1]
assert(loaded.Saved:Read() == 100, "saving and loading keeps the value, then Init runs")
SavedVault = folder.Saved
`,
	)
	vm.GetGlobal(state.L, "SavedVault")
	vault := classes.object_from_argument(state.L, -1)
	vm.Pop(state.L)

	registry := &environment.classes
	names := classes.Get_Properties(registry, vault)
	found := false
	for name in names {found ||= name == "Secret"}
	assert(found, "the engine still saves private properties")
	delete(names)

	value_ref, stored := classes.object_imported_value(vault, "Secret")
	assert(stored)
	vm.PushRegistryReference(state.L, value_ref)
	assert(vm.ArgNumber(state.L, -1) == 99)
	vm.Pop(state.L)

	fmt.println("CUSTOM_CLASS_PRIVATE_SMOKE_PASSED")
}
