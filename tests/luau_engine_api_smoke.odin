#+build !js
package main

import packages "../src/engine/packages"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

main :: proc() {
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	assert(len(os.args) > 1)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, os.args[1]))
	ok, err := vm.RunInternal(
		&v,
		`
local service = game:GetService("LuauService")
local definitions = service:GetApiDefinitions()
assert(definitions:find("declare extern type ModuleScript", 1, true))
assert(definitions:find("declare Classes:", 1, true), "Classes global is missing from analyzer definitions")
local function check(source, count)
	local results = service:TypeCheck(source)
	assert(type(results) == "table", "API definitions failed to load")
	local errors = {}
	for _, diagnostic in ipairs(results) do
		if diagnostic.Kind ~= "Lint warning" then
			table.insert(errors, diagnostic.Message)
		end
	end
	assert(#errors == count, ("Expected %d errors, got %d for %s: %s"):format(count, #errors, source, table.concat(errors, "; ")))
end
check([=[
Classes.define("AnalyzerBase", {
    Extends = "Folder",
    Properties = { Enabled = { Type = "boolean", Default = true } },
    Methods = {
        Activate = function(self, amount: number): number
            self.Enabled = amount > 0
            return amount
        end,
    },
})
Classes.define("AnalyzerChild", {
    Extends = "AnalyzerBase",
    Methods = {
        Activate = function(self, amount: number): number
            return amount * 2
        end,
    },
})
local definition = Classes.get("AnalyzerChild")
if definition then
    local base: string = definition.Extends
    local property: string = definition.Properties[1].Type
end
local allClasses: {string} = Classes.list()
Classes.undefine("AnalyzerChild")
Classes.undefine("AnalyzerBase")
]=], 0)
check([=[local m: ModuleScript = Instance.new("ModuleScript")
local source: string = m.Source
local n: string = m.Name]=], 0)
check([=[local m = Instance.new("ModuleScript")
local source: number = m.Source]=], 1)
check([=[local m: ModuleScript = Instance.new("Part")]=], 1)
check([=[local part = Instance.new("Part2D")
local position: UDim2 = part.Position]=], 0)
check([=[local compute: GPUCompute = Instance.new("GPUCompute")
local body: CharacterPhysicsSolver = Instance.new("CharacterPhysicsSolver")]=], 0)
check([=[local players: Players = game:GetService("Players")
local list: {Player} = players:GetPlayers()]=], 0)
check([=[local player: Player = game:GetService("Players"):GetPlayers()[1]
local team: Team = Instance.new("Team")
player.Team = team
local assigned: Team? = player.Team
local color: Color3 = player.TeamColor
local neutral: boolean = player.Neutral
player:LoadCharacterAsync()]=], 0)
check([=[local player: Player = game:GetService("Players"):GetPlayers()[1]
player.Team = "not a Team"]=], 1)
check([=[local players = game:GetService("Players")
local n: number = players:GetPlayers()]=], 1)
check([=[local module: ModuleScript? = workspace:FindFirstChildOfClass("ModuleScript")]=], 0)
check([=[local part: Part = workspace:FindFirstChildOfClass("ModuleScript")]=], 1)
check([=[local v: Vector3 = Vector3.new(1, 2, 3)
local x: number = v.X]=], 0)
check([=[local t: TextBox = Instance.new("TextBox")
local smooth: boolean = t.SmoothCaret]=], 0)
check([=[local storage: ReplicatedStorage = game.ReplicatedStorage
local material: Enum.Material = Enum.Material.SmoothPlastic]=], 0)
check([=[local material: Enum.Material = Enum.PartType.Block]=], 1)
check([=[plugin:NewTheme({ Name = "Ocean", BasedOn = "Dark", Accent = Color3.fromRGB(0, 120, 200) })
local changed: boolean, message: string? = plugin:SetTheme("Light")
local current: string = plugin:GetTheme()
local names: {string} = plugin:GetThemes()
local button: PluginToolbarButton = plugin:CreateToolbar("Tools"):CreateButton("run", "Run")
button.Click:Connect(function() end)
local menu = plugin:CreatePluginMenu("menu", "Menu")
menu:AddAction(plugin:CreatePluginAction("action", "Action"))]=], 0)
check([=[plugin:SetTheme(1)]=], 1)
local CodeEditor = require("@internal/code_editor")
local function candidate(source, member, expected)
	local editor = setmetatable({TextBox = {Text = source, CursorPosition = #source + 1}}, CodeEditor)
	local chain = editor:chainAtCursor(true)
	assert(chain, "no completion chain: " .. source)
	for _, entry in ipairs(editor:collectCandidates(chain)) do
		if entry.name == member then
			assert(not expected or entry.detail == expected, member .. " has type " .. tostring(entry.detail))
			return
		end
	end
	error("missing completion " .. member .. " for " .. source)
end
candidate("local m: Module", "ModuleScript")
candidate("local m: ModuleScript\nm.", "Source", "string")
candidate("local m: ModuleScript\nm.", "Name", "string")
candidate("local m = Instance.new('ModuleScript')\nm.", "Source", "string")
candidate("local p = Instance.new('Part2D')\np.", "Position", "UDim2")
candidate("local function f(m: ModuleScript)\n m.", "Source", "string")
candidate("local p = game:GetService('Players')\np.", "LocalPlayer", "Player?")
candidate("local p: Player\np.", "Team", "Team?")
candidate("local p: Player\np.", "TeamColor", "Color3")
candidate("local p: Player\np.", "Neutral", "boolean")
candidate("local p: Player\np.", "LoadCharacterAsync")
candidate("local v: Vector3\nv.", "X", "number")
candidate("local t: TextBox\nt.", "SmoothCaret", "boolean")
candidate("local c: GPUCompute\nc:", "GetCapabilities")
candidate("Classes.", "define")
candidate("plug", "plugin")
candidate("plugin:", "SetTheme", "-> (boolean, string?)")
candidate("plugin.", "ThemeChanged")
candidate("local plugin = game:GetService('Plugin')\nplugin:", "CreateToolbar", "-> PluginToolbar")
candidate("local bar = plugin:CreateToolbar('Tools')\nbar:", "CreateButton", "-> PluginToolbarButton")
candidate("local button = plugin:CreateToolbar('Tools'):CreateButton('a')\nbutton.", "Click", "KinemiumSignal")
candidate("local action = plugin:CreatePluginAction('a')\naction.", "Shortcut", "string")
candidate("local menu = plugin:CreatePluginMenu('a')\nmenu:", "AddAction")
candidate("local info: DockWidgetPluginGuiInfo\nlocal dock = plugin:CreateDockWidgetPluginGui('a', info)\ndock:", "BindToClose")
local function themeNames(source)
	local editor = setmetatable({TextBox = {Text = source, CursorPosition = #source + 1}}, CodeEditor)
	local info = editor:stringArgumentAt(true)
	local shown = {}
	editor.showRanked = function(_, ranked)
		for _, entry in ipairs(ranked) do shown[entry.name] = true end
	end
	if info then editor:showStringList(info) end
	return shown
end
assert(themeNames('plugin:SetTheme("')["Catppuccin Mocha"], "SetTheme does not complete theme names")
assert(not themeNames('game:GetService("StudioThemeService"):SetTheme("')["Dark"], "theme names leaked to another SetTheme")
candidate(
	'Classes.define("AnalyzerDoor", { Extends = "Model", Properties = { Open = { Type = "boolean", Default = false } } })\nlocal door = Instance.new("AnalyzerDoor")\ndoor.',
	"Open",
	"boolean"
)
print("API completions verified")
`,
		"luau_engine_api_smoke",
	)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("Luau engine API test failed")
	}
	fmt.println("LUAU_ENGINE_API_SMOKE_PASSED")
}
