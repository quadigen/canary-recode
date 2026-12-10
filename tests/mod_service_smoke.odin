package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"

BUILD_PACKS :: `
local function module(parent, name, source)
    local m = Instance.new("ModuleScript")
    m.Name = name
    m.Source = source
    m.Parent = parent
    return m
end

local function pack(name, main, extra)
    local root = Instance.new("Folder")
    root.Name = name
    root:SetAttribute("ModName", name)
    root:SetAttribute("Version", "1.2.0")
    root:SetAttribute("Author", "tester")
    module(root, "Main", main)
    local lib = Instance.new("Folder")
    lib.Name = "Lib"
    lib.Parent = root
    module(lib, "Util", "return { add = function(a, b) return a + b end }")
    local evil = Instance.new("Script")
    evil.Name = "Evil"
    evil.Source = "EVIL_RAN = true"
    evil.Parent = root
    local crate = Instance.new("Part")
    crate.Name = "Crate"
    crate.Parent = root
    if extra then extra(root) end
    return buffer.tostring(game:GetService("SerializationService"):SerializeInstancesAsync({ root }))
end

COOL = pack("CoolMod", [[
local api = mod.Api
local check = api.check
check(require("Lib/Util").add(2, 3) == 5, "require works")
check(require("Lib/Util") == require("Lib/Util"), "modules are cached")
check(not pcall(require, "Missing"), "unknown module")
check(game == nil and workspace == nil and script == nil, "no game globals")
check(loadstring == nil and getfenv == nil and setfenv == nil and debug == nil, "no escape hatches")
check(_G == nil and shared == nil, "no shared globals")
check(Instance == nil and Classes == nil, "no Instance or Classes without a grant")
check(mod.Name == "CoolMod" and mod.Version == "1.2.0", "mod info")
local ws = mod.Services.Workspace
check(ws ~= nil and ws:IsA("Workspace"), "granted Workspace")
check(mod.Services.ServerStorage == nil, "ungranted service missing")
check(ws.Parent == nil, "can't climb to the DataModel")
check(mod.Content:FindFirstChild("Crate") ~= nil, "content visible")
check(mod.Content:FindFirstChild("Evil") == nil and mod.Content:FindFirstChild("Main") == nil, "scripts stripped")
check(not pcall(function() string.upper = nil end), "libraries frozen")
check(not pcall(function() math.floor = nil end), "math frozen")
check(getmetatable("") == nil, "string metatable hidden")
check(not pcall(function() return api.secret.Name end), "handed-over hidden object is unreadable")
check(not pcall(function() return api.secret:GetChildren() end), "handed-over hidden object methods blocked")
coroutine.wrap(function()
    check(not pcall(function() return api.secret.Name end), "coroutines stay sandboxed")
end)()
local target = ws:FindFirstChild("Target")
check(target ~= nil, "granted descendants visible")
check(target:IsDescendantOf(ws), "methods work on granted instances")
target.Changed:Connect(function(property)
    if property ~= "Transparency" then return end
    api.hit(pcall(function() return api.secret.Name end))
end)
task.delay(0, function()
    api.delayed(pcall(function() return api.secret.Name end))
end)
LEAKED = true
api.ready()
]])

MAKER = pack("Maker", [[
local api = mod.Api
local part = Instance.new("Part")
part.Name = "Made"
part.Parent = mod.Services.Workspace
api.check(not pcall(Instance.new, "Script"), "mods can't create scripts")
api.check(not pcall(Instance.new, "LocalScript"), "mods can't create local scripts")
Classes.define("ModGadget", {
    Extends = "Folder",
    Properties = { Power = { Type = "number", Default = 1 } },
    Methods = { Peek = function(self) return pcall(function() return api.secret.Name end) end },
})
local gadget = Instance.new("ModGadget")
api.check(gadget:Peek() == false, "mod class methods stay sandboxed")
gadget.Parent = mod.Services.Workspace
api.check(not pcall(function()
    Classes.define("GameDoor", { Extends = "Folder", Methods = { Open = function() return "hijacked" end } })
end), "mods can't replace game class methods")
local clone = mod.Services.Workspace:FindFirstChild("Scripted"):Clone()
api.check(clone:FindFirstChildOfClass("Script") == nil, "clones made by mods drop scripts")
api.ready()
]])
`

GAME :: `
local ModService = game:GetService("ModService")
ModService.ModsFolder = MODS_FOLDER
local failures = {}
local function check(ok, label) if not ok then table.insert(failures, label) end end

local available = ModService:GetAvailableMods()
assert(#available == 1 and available[1].Id == "cool_mod" and available[1].Name == "CoolMod", "available mods")
assert(available[1].Version == "1.2.0" and available[1].Author == "tester", "mod metadata")

local secret = Instance.new("Part")
secret.Name = "Secret"
secret.Parent = game:GetService("ServerStorage")
local target = Instance.new("Part")
target.Name = "Target"
target.Parent = workspace

Classes.define("GameDoor", { Extends = "Folder", Methods = { Open = function() return "game" end } })
local scripted = Instance.new("Model")
scripted.Name = "Scripted"
local inner = Instance.new("Script")
inner.Parent = scripted
scripted.Parent = workspace

local ready, hits, delayed = false, {}, nil
local api = table.freeze({
    check = check,
    secret = secret,
    ready = function() ready = true end,
    hit = function(ok) table.insert(hits, ok) end,
    delayed = function(ok) delayed = ok end,
})

assert(not pcall(function() ModService:LoadMod("../escape", {}) end), "path ids rejected")
local content = ModService:LoadMod("cool_mod", { Grants = { "Workspace" }, Api = api })
assert(ready, "mod Main ran: " .. table.concat(failures, ", "))
assert(content.Name == "CoolMod" and content:FindFirstChild("Crate"), "content returned")
assert(content:FindFirstChild("Evil") == nil and EVIL_RAN == nil, "pack scripts never run")
assert(LEAKED == nil, "mod globals don't leak")
assert(string.upper("a") == "A" and math.floor(1.5) == 1, "game libraries untouched")
assert(not pcall(function() ModService:LoadMod("cool_mod", {}) end), "double load rejected")
local loaded = ModService:GetLoadedMods()
assert(#loaded == 1 and loaded[1].Id == "cool_mod", "loaded list")

target.Transparency = 0.5
assert(#hits == 1 and hits[1] == false, "mod handler ran sandboxed")

ready = false
ModService:LoadModFromBuffer("maker", buffer.fromstring(MAKER), {
    Grants = { "Workspace" }, CreateInstances = true, DefineClasses = true, Api = api,
})
assert(ready, "maker ran: " .. table.concat(failures, ", "))
assert(workspace:FindFirstChild("Made") and workspace:FindFirstChildOfClass("ModGadget"), "mod-created instances")
assert(Instance.new("GameDoor"):Open() == "game", "game class untouched")
assert(#failures == 0, table.concat(failures, ", "))
MAKER_SOURCE_PACK = MAKER
MAKER_API = api
TARGET = target
API_HITS = hits
GET_DELAYED = function() return delayed end
`

AFTER_STEP :: `
assert(GET_DELAYED() == false, "task.delay callback ran sandboxed")
local ModService = game:GetService("ModService")
assert(ModService:UnloadMod("cool_mod"), "unload")
assert(not ModService:UnloadMod("cool_mod"), "second unload is a no-op")
TARGET.Transparency = 0.25
assert(#API_HITS == 1, "handlers stop after unload")
assert(#ModService:GetLoadedMods() == 1, "maker still loaded")

local gadget = workspace:FindFirstChildOfClass("ModGadget")
assert(gadget and gadget.Power == 1, "mod class instance in the world")
Classes.define("Probe", { Extends = "Folder", Properties = { Level = { Type = "number", Default = 3 } } })
local probe = Instance.new("Probe")
assert(ModService:UnloadMod("maker"), "unload maker")
assert(Classes.get("ModGadget") == nil, "unloading a mod undefines its classes")
assert(gadget.ClassName == "Folder" and gadget.Parent == workspace, "its instances become the base class")
assert(gadget.Power == nil, "the mod's properties are gone")
assert(not pcall(function() return gadget:Peek() end), "the mod's methods are gone")
assert(probe.Level == 3 and Classes.get("Probe"), "other classes stay")

ModService:LoadModFromBuffer("maker", buffer.fromstring(MAKER_SOURCE_PACK), {
    Grants = { "Workspace" }, CreateInstances = true, DefineClasses = true, Api = MAKER_API,
})
assert(Classes.get("ModGadget"), "a reloaded mod can define its class again")
Classes.define("GameGadget", { Extends = "ModGadget" })
local held = Instance.new("GameGadget")
assert(ModService:UnloadMod("maker"), "unload maker again")
assert(Classes.get("ModGadget"), "a class a game subclass extends stays defined")
local ok, err = pcall(function() return held:Peek() end)
assert(not ok and string.find(err, "was unloaded"), "methods of an unloaded mod's class refuse to run")
assert(not pcall(Classes.undefine, "ModGadget"), "undefine refuses while a subclass exists")
Classes.undefine("GameGadget")
Classes.undefine("ModGadget")
assert(held.ClassName == "Folder", "undefining down the chain reaches the root base")
`

run :: proc(script_vm: ^vm.VM, source, label: string) {
	ok, err := vm.Run(script_vm, source, label)
	if !ok {
		fmt.eprintln(label)
		fmt.eprintln(err)
		delete(err)
		panic("mod service smoke failed")
	}
}

global_string :: proc(script_vm: ^vm.VM, name: string) -> string {
	_ = vm.GetGlobal(script_vm.L, name)
	text, _ := vm.ToString(script_vm.L, -1)
	result := strings.clone(text)
	vm.Pop(script_vm.L)
	return result
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	vm.SetThreadSecurityCapabilities(script_vm.L, vm.THREAD_SECURITY_ALL)
	run(&script_vm, BUILD_PACKS, "mod_build")
	vm.SetThreadSecurityCapabilities(script_vm.L, vm.THREAD_SECURITY_NONE)

	folder :: "build/claude-test/mods"
	_ = os.make_directory(folder)
	cool := global_string(&script_vm, "COOL")
	defer delete(cool)
	assert(os.write_entire_file(folder + "/cool_mod.kine", transmute([]u8)cool) == nil)
	defer os.remove(folder + "/cool_mod.kine")
	absolute, _ := os.get_absolute_path(folder, context.allocator)
	vm.PushString(script_vm.L, absolute)
	vm.SetGlobalFromStack(&script_vm, "MODS_FOLDER")

	run(&script_vm, GAME, "mod_game")
	for _ in 0 ..< 5 {
		engine_runtime.Environment_Render_Step(&environment, &script_vm, 1.0 / 60.0)
	}
	run(&script_vm, AFTER_STEP, "mod_after")

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("MOD_SERVICE_SMOKE_PASSED")
}
