#+build !js
package main

import kineffi "../src/engine/bindings"
import packages "../src/engine/packages"
import sdl "../src/engine/platform"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

WIDTH :: 1100
HEIGHT :: 800

run :: proc(v: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(v, source, name)
	if !ok {
		fmt.eprintln(err)
		panic(name)
	}
	delete(err)
}

tick :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, count: int) {
	for _ in 0 ..< count {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
		runtime.Environment_Update_Step(env, v, 1.0 / 60.0)
		runtime.Environment_Render_2D(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		runtime.Environment_Render_Overlay(env, v, surface, WIDTH, HEIGHT, 1.0 / 60.0)
		sdl.Delay(5)
	}
}

screenshot :: proc(surface: ^kineffi.KineSkiaSurface, name: string) {
	if len(os.args) < 3 {return}
	pixels := make([]u8, WIDTH * HEIGHT * 4)
	defer delete(pixels)
	assert(kineffi.Kine_Skia_Surface_ReadPixels(surface, 0, 0, WIDTH, HEIGHT, raw_data(pixels), WIDTH * 4) != 0)
	output: [dynamic]u8
	defer delete(output)
	append(&output, fmt.tprintf("P6\n%d %d\n255\n", WIDTH, HEIGHT))
	for i := 0; i < len(pixels); i += 4 {append(&output, ..pixels[i:i + 3])}
	_ = os.write_entire_file(fmt.tprintf("%s/%s.ppm", os.args[2], name), output[:])
}

click :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, target: string, button: u8 = 1) {
	run(v, fmt.tprintf("local item = %s; local p = item.AbsolutePosition + item.AbsoluteSize / 2; ClickX, ClickY = p.X, p.Y", target), "click target")
	x := number(v, "ClickX")
	y := number(v, "ClickY")
	motion: sdl.Event
	motion.type = .MOUSE_MOTION
	motion.motion.x, motion.motion.y = x, y
	runtime.Environment_SetEvent(env, v, motion)
	tick(env, v, surface, 3)
	for down in ([]bool{true, false}) {
		event: sdl.Event
		event.type = .MOUSE_BUTTON_DOWN if down else .MOUSE_BUTTON_UP
		event.button.button = button
		event.button.down = down
		event.button.clicks = 1
		event.button.x, event.button.y = x, y
		runtime.Environment_SetEvent(env, v, event)
		tick(env, v, surface, 3)
	}
	tick(env, v, surface, 20)
}

number :: proc(v: ^vm.VM, name: string) -> f32 {
	value, ok := vm.GetGlobalNumber(v, name)
	assert(ok)
	return f32(value)
}

type_text :: proc(env: ^runtime.Environment, v: ^vm.VM, surface: ^kineffi.KineSkiaSurface, placeholder, text: string) {
	run(v, fmt.tprintf("Box(%q).Text = %q", placeholder, text), "type")
	tick(env, v, surface, 5)
}

SOURCE_CHECKS :: `
local Source = require("@internal/custom_class_source")
local function load(source)
	local module = Instance.new("ModuleScript")
	module.Source = string.find(source, "return true", 1, true) and source or source .. "\nreturn true"
	module.Parent = game:GetService("ReplicatedStorage")
	assert(require(module) == true)
	module:Destroy()
end
local function same(actual, expected)
	assert(actual == expected, "expected:\n" .. tostring(expected) .. "\ngot:\n" .. tostring(actual))
end
local source = Source.module("Door", "Model")
same(Source.find(source, "Door").extends, "Model")
source = assert(Source.addProperty(source, "Door", { name = "Speed", type = "number", default = "4" }))
source = assert(Source.addProperty(source, "Door", { name = "Code", type = "string", default = 'a "b" }', private = true }))
source = assert(Source.addProperty(source, "Door", { name = "Look", type = "Enum", enum = "Material", default = "Wood", replicate = false }))
source = assert(Source.addProperty(source, "Door", { name = "Hinge", type = "Instance", class = "BasePart" }))
source = assert(Source.addEvent(source, "Door", "Opened"))
source = assert(Source.addEvent(source, "Door", "Closed"))
same(source, [[
Classes.define("Door", {
	Extends = "Model",
	Properties = {
		Speed = { Type = "number", Default = 4 },
		Code = { Type = "string", Default = "a \"b\" }", Private = true },
		Look = { Type = "Enum.Material", Default = Enum.Material.Wood, Replicate = false },
		Hinge = { Type = "Instance", Class = "BasePart" },
	},
	Events = {
		"Opened",
		"Closed",
	},
	Methods = {},
})

return true
]])
local door = Source.find(source, "Door")
same(#door.properties, 4)
same(door.properties[3].line, 6)
same(door.properties[2].private, true)
same(door.properties[1].default, "4")
same(door.events[2].name, "Closed")
load(source)
local made = Instance.new("Door")
same(made.Speed, 4)
made:Destroy()
Classes.undefine("Door")

local messy = [==[
local a = 1 -- Classes.define("Fake", {})
Classes . define ( 'Crate' , {
    Properties = {
        Health = { Default = 100, Type = "number" } -- last, no comma
    },
    Events = { "Broke" },
    Methods = {
        Hit = function(self, amount, by)
            local list = { 1, 2 }
            return list, amount
        end,
    },
    Hooks = { Init = function(self) end }
})
Classes.define("Bare", {})
Classes.define("Built", build())
]==]
local found = Source.parse(messy)
same(#found, 3)
same(found[1].name, "Crate")
same(found[1].line, 2)
same(found[1].extends, "Folder")
same(table.concat(found[1].methods[1].params, "|"), "amount|by")
same(found[1].hooks[1].name, "Init")
same(found[3].editable, false)
assert(Source.addProperty(messy, "Built", { name = "X", type = "number", default = "1" }) == nil)
messy = assert(Source.addProperty(messy, "Crate", { name = "Open", type = "boolean", default = "false" }))
messy = assert(Source.addEvent(messy, "Crate", "Fixed"))
messy = assert(Source.addEvent(messy, "Bare", "Ping"))
messy = assert(Source.addProperty(messy, "Bare", { name = "X", type = "number", default = "1" }))
assert(string.find(messy, [[{ Default = 100, Type = "number" }, -- last, no comma
        Open = { Type = "boolean", Default = false },
    },]], 1, true), messy)
assert(string.find(messy, [[Events = { "Broke", "Fixed" },]], 1, true), messy)
assert(string.find(messy, [[
Classes.define("Bare", {
    Events = { "Ping" },
    Properties = {
        X = { Type = "number", Default = 1 },
    },
})]], 1, true), messy)
load((string.gsub(messy, 'Classes.define%("Built".-\n', "")))

local function lookup(name) return Source.find(messy, name) end
assert(Source.memberProblem(found[1], "Health", lookup))
assert(Source.memberProblem(found[1], "Name", lookup))
assert(Source.memberProblem(found[1], "Destroy", lookup))
assert(Source.memberProblem(found[1], "Weight", lookup) == nil)
assert(Source.nameProblem("door", "Class") and Source.nameProblem("A b", "Class") and Source.nameProblem("Door", "Class") == nil)
same(Source.defaultProblem("Vector3", "Vector3.new(1, 2, 3)"), nil)
same(Source.defaultProblem("Vector3", "Vector3.zero"), nil)
assert(Source.defaultProblem("Vector3", "1, 2, 3"))
for _, entry in Source.TYPES do
	if entry.value ~= "Enum" and entry.value ~= "Instance" then
		same(Source.defaultProblem(entry.value, entry.default), nil)
		local text = Source.addProperty(Source.module("Probe", "Part"), "Probe", { name = "Value", type = entry.value, default = entry.default })
		load(text)
		Classes.undefine("Probe")
	end
end
for _, base in Source.BASES do
	load(Source.module("Probe", base))
	Classes.undefine("Probe")
end
`

main :: proc() {
	data_dir, err := os.make_directory_temp("", "kinemium-custom-classes-*", context.allocator)
	assert(err == nil)
	defer _ = os.remove_all(data_dir)
	assert(os.set_env("XDG_DATA_HOME", data_dir) == nil)
	directory := "../kinemium-editor/internal"
	if len(os.args) > 1 {directory = os.args[1]}
	directory, _ = os.get_absolute_path(directory, context.allocator)
	v := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	assert(os.set_env("SDL_VIDEODRIVER", "dummy") == nil)
	assert(sdl.Init({.VIDEO}))
	view.Window = sdl.CreateWindow("custom classes", WIDTH, HEIGHT, {.HIDDEN})
	assert(view.Window != nil)
	defer sdl.DestroyWindow(view.Window)
	runtime.Environment_Init(&env, &v, &view, .Editor)
	defer {
		vm.Close(&v)
		runtime.Environment_Destroy(&env)
	}
	surface := kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	assert(packages.Load_Internal_Modules_From_Directory(&env.packages, directory))
	run(&v, SOURCE_CHECKS, "source checks")
	fmt.println("ok source checks")
	run(&v, `
UI = require("@internal/editor_ui")
Panel = require("@internal/custom_classes")
local function item(test)
	local found
	for _, object in ipairs(game:GetService("CoreGui"):GetDescendants()) do
		if test(object) then found = object end
	end
	return found
end
function Button(text)
	local object = assert(item(function(o)
		return (o.ClassName == "TextLabel" or o.ClassName == "TextButton") and o.Text == text
	end), "no button " .. text)
	return object.ClassName == "TextButton" and object or object.Parent
end
function Box(text)
	return assert(item(function(o) return o.ClassName == "TextBox" and o.PlaceholderText == text end), "no box " .. text)
end
function Has(text)
	return item(function(o) return o.ClassName == "TextLabel" and o.Text == text and o.Visible end) ~= nil
end
Panel.Enable()`, "open")
	tick(&env, &v, surface, 30)
	screenshot(surface, "1_empty")
	click(&env, &v, surface, `Button("New Class…")`)
	type_text(&env, &v, surface, "Door", "door")
	run(&v, `assert(Has("Class names start with a capital letter."))`, "bad name")
	type_text(&env, &v, surface, "Door", "Part")
	run(&v, `assert(Has("Part is a built-in class."))`, "taken name")
	type_text(&env, &v, surface, "Door", "Door")
	screenshot(surface, "2_new")
	click(&env, &v, surface, `Button("Create Class")`)
	run(&v, `
local module = game:GetService("ReplicatedStorage").Door
assert(module.ClassName == "ModuleScript" and string.find(module.Source, 'Classes.define("Door"', 1, true))
assert(Has("Door"))`, "created")
	click(&env, &v, surface, `Button("Add Property…")`)
	type_text(&env, &v, surface, "Speed", "Name")
	run(&v, `assert(Has("Folder already has a member named Name."))`, "taken member")
	type_text(&env, &v, surface, "Speed", "Locked")
	screenshot(surface, "3_property")
	click(&env, &v, surface, `Button("Add Property")`)
	click(&env, &v, surface, `Button("Add Property…")`)
	type_text(&env, &v, surface, "Speed", "Look")
	click(&env, &v, surface, `Button("boolean")`)
	screenshot(surface, "3_types")
	run(&v, `
for _, object in ipairs(game:GetService("CoreGui"):GetDescendants()) do
	if object.Name == "DropdownMenu" then
		List = object:FindFirstChildWhichIsA("ScrollingFrame", true) or object
		List.CanvasPosition = Vector2.new(0, 1000)
	end
end`, "scroll types")
	tick(&env, &v, surface, 40)
	screenshot(surface, "3_scrolled")
	click(&env, &v, surface, `Button("Enum")`)
	type_text(&env, &v, surface, "Material", "Nonsense")
	run(&v, `assert(Has("Enter the name of an enum, such as Material."))`, "bad enum")
	type_text(&env, &v, surface, "Material", "Material")
	screenshot(surface, "3_enum")
	click(&env, &v, surface, `Button("Add Property")`)
	run(&v, `assert(string.find(game:GetService("ReplicatedStorage").Door.Source, 'Look = { Type = "Enum.Material"', 1, true))`, "enum property")
	click(&env, &v, surface, `Button("Add Event…")`)
	type_text(&env, &v, surface, "Opened", "Opened")
	click(&env, &v, surface, `Button("Add Event")`)
	screenshot(surface, "4_details")
	run(&v, `
local source = game:GetService("ReplicatedStorage").Door.Source
assert(string.find(source, 'Locked = { Type = "boolean", Default = false }', 1, true), source)
assert(string.find(source, '"Opened"', 1, true), source)
UI.history.undo()
assert(not string.find(game:GetService("ReplicatedStorage").Door.Source, '"Opened"', 1, true), "undo")
UI.history.redo()
assert(string.find(game:GetService("ReplicatedStorage").Door.Source, '"Opened"', 1, true), "redo")`, "edited")
	click(&env, &v, surface, `Button("Load When the Game Starts")`)
	run(&v, `
assert(game:GetService("ServerScriptService").LoadDoor.ClassName == "Script")
assert(game:GetService("StarterPlayer"):FindFirstChild("LoadDoor", true).ClassName == "LocalScript")
assert(not Has("Load When the Game Starts"), "still offered")`, "loaders")
	click(&env, &v, surface, `Button("Insert")`)
	screenshot(surface, "5_inserted")
	run(&v, `
local object = assert(workspace:FindFirstChild("Door"))
assert(object.ClassName == "Folder" and Classes.placeholder(object) == "Door")
assert(not pcall(Classes.placeholder, Instance.new("Script"), "Door"))
assert(not pcall(Classes.placeholder, Instance.new("Folder"), "Part"))
local copy = object:Clone()
assert(Classes.placeholder(copy) == "Door")
require(game:GetService("ReplicatedStorage").Door)
assert(object.ClassName == "Door" and object.Locked == false)`, "inserted")
	ok, message := vm.RunWithSecurityCapabilities(
		&v,
		`Classes.placeholder(Instance.new("Folder"), "Gate")`,
		vm.THREAD_SECURITY_NONE,
		"game script",
	)
	assert(!ok, "a game script can make placeholders")
	delete(message)
	fmt.println("PASS")
}
