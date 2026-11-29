package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

find_gui :: proc(environment: ^engine_runtime.Environment, name: string) -> ^classes.GuiObject {
    for descriptor in environment.classes.classes {
        if descriptor == nil || descriptor.info == nil ||
           !classes.Is_Class_A(descriptor.info, &classes.GuiObject_Class) {continue}
        for object in descriptor.instances {
            if object != nil && !object.destroyed && object.name == name {
                return cast(^classes.GuiObject)object
            }
        }
    }
    return nil
}

main :: proc() {
    state := vm.New()
    environment: engine_runtime.Environment
    engine_runtime.Environment_Init(&environment, &state)
    defer {
        vm.Close(&state)
        engine_runtime.Environment_Destroy(&environment)
    }
    source := `
local screen = Instance.new("ScreenGui")
local panel = Instance.new("Frame", screen)
panel.Size = UDim2.fromOffset(320, 540)

local layout = Instance.new("UIListLayout", panel)
layout.Padding = UDim.new(0, 12)

local section = Instance.new("Frame", panel)
section.Name = "PortAutoSection"
section.Size = UDim2.fromScale(1, 0)
section.AutomaticSize = Enum.AutomaticSize.Y
local sectionLayout = Instance.new("UIListLayout", section)
sectionLayout.Padding = UDim.new(0, 8)

local header = Instance.new("TextLabel", section)
header.Name = "PortAutoHeader"
header.Size = UDim2.fromScale(1, 0)
header.AutomaticSize = Enum.AutomaticSize.Y
header.TextWrapped = true
header.TextSize = 18
header.Text = "Configure the remote plugin synchronization server"

local description = Instance.new("TextLabel", section)
description.Name = "PortAutoDescription"
description.Size = UDim2.fromScale(1, 0)
description.AutomaticSize = Enum.AutomaticSize.Y
description.TextWrapped = true
description.TextSize = 16
description.Text = "Which side should be considered as up to date when connecting to the synchronization server. Additional descriptions must wrap without colliding with the next row."

local nextSection = Instance.new("TextLabel", panel)
nextSection.Name = "PortNextSection"
nextSection.Size = UDim2.fromScale(1, 0)
nextSection.AutomaticSize = Enum.AutomaticSize.Y
nextSection.Text = "Settings Scope"

local help = Instance.new("TextLabel", panel)
help.Name = "PortAutoHelpParagraph"
help.Size = UDim2.fromOffset(0, 0)
help.AutomaticSize = Enum.AutomaticSize.XY
help.TextWrapped = true
help.TextSize = 16
help.Text = "First you need to create a new Argon project. Run the initialization command in the terminal, then start the server and connect. This must occupy the available width."
`
    ok, err := vm.Run(&state, source, "plugin_gui_layout_setup")
    if !ok {fmt.eprintln(err); panic("layout fixture failed")}
    for _ in 0..<3 {classes.Update_GUI_Layout(&environment.classes, 800, 600)}
    header := find_gui(&environment, "PortAutoHeader")
    description := find_gui(&environment, "PortAutoDescription")
    next := find_gui(&environment, "PortNextSection")
    help := find_gui(&environment, "PortAutoHelpParagraph")
    assert(header != nil && description != nil && next != nil && help != nil)
    fmt.printf("header=%v description=%v next=%v help=%v\n", header.absolute_size, description.absolute_size, next.absolute_position, help.absolute_size)
    assert(description.absolute_size.Y > 30, "wrapped description must grow vertically")
    assert(description.absolute_position.Y >= header.absolute_position.Y + header.absolute_size.Y, "header/description overlap")
    assert(next.absolute_position.Y >= description.absolute_position.Y + description.absolute_size.Y, "description/next setting overlap")
    assert(help.absolute_size.X <= 320, "help text must fit its parent's width")
    assert(help.absolute_size.X > 100, "help text shouldn't shrink to a few words per line")
    assert(help.absolute_size.Y > 30, "help text must expand vertically")
    fmt.println("SYNC_PLUGIN_GUI_LAYOUT_PASSED")
}
