package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(script_vm: ^vm.VM, source: string) {
	ok, err := vm.Run(script_vm, source, "gui_modifier_cache_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("gui modifier cache smoke script failed")
	}
}

find :: proc(environment: ^engine_runtime.Environment, name: string) -> ^classes.GuiObject {
	for descriptor in environment.classes.classes {
		if descriptor == nil || !classes.Is_Class_A(descriptor.info, &classes.GuiObject_Class) {continue}
		for object in descriptor.instances {
			if object != nil && !object.destroyed && object.name == name {
				return cast(^classes.GuiObject)object
			}
		}
	}
	panic("gui not found")
}

expect_x :: proc(gui: ^classes.GuiObject, x: f32, label: string) {
	if abs(gui.absolute_position.X - x) > 0.01 {
		fmt.eprintfln("%s: expected x %v, got %v", label, x, gui.absolute_position.X)
		panic("gui modifier cache layout mismatch")
	}
}

expect_hit :: proc(environment: ^engine_runtime.Environment, x, y: f32, name: string, label: string) {
	hit := classes.GuiObject_hit_test(&environment.classes, x, y)
	got := hit.target.object.name if hit.target != nil else "<nil>"
	if got != name {
		fmt.eprintfln("%s: expected hit %s, got %s", label, name, got)
		panic("gui modifier cache hit mismatch")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run(
		&script_vm,
		`
local screen = Instance.new("ScreenGui")
local holder = Instance.new("Frame")
holder.Name = "Holder"
holder.Size = UDim2.fromOffset(400, 400)
holder.Parent = screen
for i = 1, 6 do
	local f = Instance.new("Frame")
	f.Name = "F" .. i
	f.Size = UDim2.fromOffset(100, 100)
	f.Active = true
	f.ZIndex = 7 - i
	f.Parent = holder
end
_G.holder = holder
`,
	)

	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	f1 := find(&environment, "F1")
	expect_x(f1, 0, "no padding")
	expect_hit(&environment, 50, 50, "F1", "highest zindex wins")

	run(&script_vm, `
local p = Instance.new("UIPadding")
p.Name = "Pad"
p.PaddingLeft = UDim.new(0, 25)
p.Parent = _G.holder
`)
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	expect_x(f1, 25, "padding added after children")

	run(&script_vm, `_G.holder.Pad:Destroy()`)
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	expect_x(f1, 0, "padding destroyed")

	run(&script_vm, `
local c = Instance.new("UISizeConstraint")
c.MaxSize = Vector2.new(40, 40)
c.Parent = _G.holder.F1
`)
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	if abs(f1.absolute_size.X - 40) > 0.01 {panic("size constraint added later was ignored")}
	expect_hit(&environment, 70, 70, "F2", "constrained F1 no longer covers point")

	run(&script_vm, `_G.holder.F4.ZIndex = 100`)
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	expect_hit(&environment, 50, 50, "F4", "zindex raised through property")

	f6 := find(&environment, "F6")
	f6.zindex = 200
	expect_hit(&environment, 50, 50, "F6", "zindex written directly")

	f6.zindex = 100
	expect_hit(&environment, 50, 50, "F6", "zindex tie keeps sibling order")

	run(&script_vm, `_G.holder.F6:Destroy()`)
	classes.Update_GUI_Layout(&environment.classes, 800, 600)
	expect_hit(&environment, 50, 50, "F4", "destroyed child leaves draw order")

	fmt.println("gui modifier cache smoke passed")
}
