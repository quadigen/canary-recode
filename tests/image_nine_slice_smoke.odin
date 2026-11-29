package main

import "core:fmt"
import "core:os"
import kineffi "../src/engine/bindings"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

pixel :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> [4]u8 {
    rgba: [4]u8
    kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &rgba[0], &rgba[1], &rgba[2], &rgba[3])
    return rgba
}

main :: proc() {
    script_vm := vm.New()
    environment: engine_runtime.Environment
    renderer_object: renderer.RendererObject
    engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
    defer {
        vm.Close(&script_vm)
        engine_runtime.Environment_Destroy(&environment)
    }

    ok, err := vm.Run(&script_vm, `
local screen = Instance.new("ScreenGui")
local function image(class, uri, x, y, sliced)
    local gui = Instance.new(class, screen)
    gui.Image = uri
    assert(gui.IsLoaded, "cached Rojo PNG not available")
    gui.Size = UDim2.fromOffset(120, 50)
    gui.Position = UDim2.fromOffset(x, y)
    gui.BackgroundTransparency = 1
    gui.ImageColor3 = Color3.new(1, 1, 1)
    gui.ImageTransparency = 0
    if sliced then
        gui.ScaleType = Enum.ScaleType.Slice
        gui.SliceCenter = Rect.new(10, 10, 10, 10)
        gui.SliceScale = 0.5
        assert(gui.ScaleType == Enum.ScaleType.Slice)
        assert(gui.SliceCenter.Min.X == 10)
    else
        gui.ScaleType = Enum.ScaleType.Stretch
    end
    return gui
end
image("ImageLabel", "rbxassetid://5981360418", 0, 0, true)
image("ImageButton", "rbxassetid://5981360418", 0, 60, true)
image("ImageLabel", "rbxassetid://5981360418", 130, 0, false)
image("ImageLabel", "rbxassetid://5981360137", 130, 60, true)
`, "rojo_nine_slice_ui")
    if !ok {
        fmt.eprintln(err)
        delete(err)
        panic("Failed to set up Rojo nine-slice test")
    }

    surface := kineffi.Kine_Skia_Surface_Create(260, 120)
    assert(surface != nil)
    defer kineffi.Kine_Skia_Surface_Destroy(surface)
    kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
    engine_runtime.Environment_Render_2D(&environment, &script_vm, surface, 260, 120, 1.0/60.0)
    kineffi.Kine_Skia_Surface_Flush(surface)
    slice_corner := pixel(surface, 4, 4)
    button_corner := pixel(surface, 4, 64)
    stretch_corner := pixel(surface, 134, 4)
    slice_middle := pixel(surface, 60, 25)
    border_middle := pixel(surface, 190, 85)
    border_edge := pixel(surface, 131, 85)
    fmt.println("NINE_SLICE_PIXELS", slice_corner, button_corner, stretch_corner, slice_middle, border_middle, border_edge)
    assert(slice_corner[3] > 160, "Sliced ImageLabel corner must preserve round-corner radius")
    assert(button_corner[3] > 160, "Sliced ImageButton corner must preserve round-corner radius")
    assert(stretch_corner[3] < 140, "Stretch should differ from nine-slice at corner")
    assert(slice_middle[3] > 210, "Sliced rounded background must fill expanded center")
    assert(border_middle[3] < 70, "Sliced rounded border center must remain transparent")
    assert(border_edge[3] > 0, "Sliced rounded border must retain sides")
    fmt.println("ROJO_NINE_SLICE_RENDER_PASSED")
}
