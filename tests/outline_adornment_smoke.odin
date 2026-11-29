package main

import "core:fmt"
import k "../src/engine/bindings"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import enums "../src/engine/enum"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"

expect_close :: proc(value, expected: f32, label: string) {
    assert(abs(value - expected) < 0.0001, label)
}

test_outline_draw_path :: proc() {
    highlight := classes.Highlight_Init()
    part := classes.Part {
        cframe = datatypes.CFrame_Identity,
        size = datatypes.Vector3{4, 2, 6},
    }
    mesh: k.KineFilamentMesh
    ctx := classes.Class_Step_Context{viewport_height = 720}
    camera := datatypes.Vector3{0, 0, 10}
    items: [dynamic]k.KineFilamentDrawItem
    defer delete(items)

    highlight.fill_transparency = 1
    highlight.outline_transparency = 0.25
    highlight.outline_color = datatypes.Color3{0.2, 0.7, 0.9}
    highlight.depth_mode = enums.HighlightDepthMode.Occluded

    classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
    assert(len(items) == 1, "outline-only highlight should queue one draw")
    assert(items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE, "occluded outline must use the native outline path")
    expect_close(items[0].r, 0.2, "outline red")
    expect_close(items[0].g, 0.7, "outline green")
    expect_close(items[0].b, 0.9, "outline blue")
    expect_close(items[0].transmission, 0.75, "outline alpha")
    assert(items[0].param1 > 0, "outline must have positive width")

    clear(&items)
    highlight.depth_mode = .AlwaysOnTop
    classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
    assert(len(items) == 1 && items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE_TOP,
        "always-on-top outline must use the top-depth outline material")

    clear(&items)
    highlight.outline_transparency = 1
    highlight.fill_transparency = 0.5
    classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
    assert(len(items) == 1 && items[0].materialKind == k.KINE_MAT_HIGHLIGHT_FILL_TOP,
        "invisible outline should leave fill-only rendering unchanged")

    clear(&items)
    highlight.outline_transparency = 0
    classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
    assert(len(items) == 2 && items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE_TOP &&
        items[1].materialKind == k.KINE_MAT_HIGHLIGHT_FILL_TOP,
        "visible fill and outline must use separate render paths")
}

test_script_properties :: proc() {
    script_vm := vm.New()
    env: runtime.Environment
    view: renderer.RendererObject
    runtime.Environment_Init(&env, &script_vm, &view)
    defer {
        vm.Close(&script_vm)
        runtime.Environment_Destroy(&env)
    }

    source := `
local reflection = game:GetService("ReflectionService")
local reflected = {}
for _, property in reflection:GetPropertiesOfClass("BoxHandleAdornment") do
    reflected[property.Name] = true
end
assert(reflected.Color3 and reflected.Color, "Color3 and Color must be reflected")

local box = Instance.new("BoxHandleAdornment")
assert(box.Color3 == Color3.new(0, 1, 0), "default wire color must stay green")
box.Color3 = Color3.new(0.2, 0.3, 0.8)
assert(box.Color == box.Color3, "Color must alias Color3")
box.Color = Color3.new(0.8, 0.1, 0.4)
assert(box.Color3 == Color3.new(0.8, 0.1, 0.4), "Color alias must write")
local clone = box:Clone()
assert(clone.Color3 == box.Color3, "box clone must preserve color")

local boxShape = Instance.new("Part")
boxShape.Anchored = true
boxShape.Size = Vector3.new(3, 4, 5)
boxShape.CFrame = CFrame.new(4, 2, 5) * CFrame.Angles(0.1, 0.6, 0.2)
boxShape.Parent = workspace
box.Adornee = boxShape
box.Parent = workspace
assert(box.Adornee == boxShape, "box Adornee must round-trip")

local selectionBox = Instance.new("SelectionBox")
assert(selectionBox.SurfaceTransparency == 1, "SelectionBox fill defaults invisible")
selectionBox.Color3 = Color3.new(0.1, 0.4, 0.8)
selectionBox.Transparency = 0.35
assert(selectionBox.OutlineColor == selectionBox.Color3, "selection color must alias outline color")
assert(selectionBox.OutlineTransparency == 0.35, "selection transparency must alias outline alpha")
selectionBox.SurfaceTransparency = 0.5
assert(selectionBox.FillTransparency == 0.5, "surface alpha must alias fill alpha")
selectionBox.DepthMode = Enum.HighlightDepthMode.Occluded
assert(selectionBox.DepthMode == Enum.HighlightDepthMode.Occluded)
selectionBox.Parent = workspace
selectionBox.Adornee = boxShape
print("OUTLINE_ADORNMENT_SCRIPT_PROPERTIES_PASSED")
`
    ok, err := vm.Run(&script_vm, source, "outline_adornment_smoke")
    assert(ok, err)
}

main :: proc() {
    test_outline_draw_path()
    test_script_properties()
    fmt.println("OUTLINE_ADORNMENT_SMOKE_PASSED")
}
