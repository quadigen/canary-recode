package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import "core:fmt"
import "core:time"
import sdl "vendor:sdl3"

WIDTH :: 320
HEIGHT :: 240

run_outline_pixels :: proc(ctx: ^k.KineFilamentContext, mesh: ^k.KineFilamentMesh, is_union: bool) {
    part := classes.MeshPart_Init()
    part.part.size = {4, 4, 4}
    part.part.cframe = datatypes.CFrame_Identity
    part.native_mesh = mesh
    part.native_context = ctx
    if is_union {
        part.part.object.class = &classes.UnionOperation_Class
        assert(classes.Is_A(&part.part.object, "MeshPart"))
    }
    green := datatypes.Color3{0, 1, 0}
    item, ready := classes.BoxHandleAdornment_Mesh_Outline_Item(&part, ctx, green)
    assert(ready && item.mesh == mesh && item.materialKind == k.KINE_MAT_OUTLINE_MASK)
    base_item := item
    base_item.materialKind = k.KINE_MAT_DEFAULT
    base_item.r, base_item.g, base_item.b = 0.42, 0.42, 0.42
    base_item.param1, base_item.param2, base_item.transmission = 0.8, 0.0, 0.0

    pixels := make([]u8, WIDTH * HEIGHT * 4)
    defer delete(pixels)
    outline_pixels, inner_pixels: int
    center: [4]u8
    received := false
    rendered := 0
    for frame in 0 ..< 90 {
        _ = k.Kine_Filament_DrawMeshList(ctx, &base_item, 1)
        _ = k.Kine_Filament_DrawMeshList(ctx, &item, 1)
        k.Kine_Filament_RenderFrame(ctx, 1.0 / 60.0)
        stats: k.KineFilamentPassStats
        k.Kine_Filament_GetPassStats(ctx, &stats)
        if stats.world > 0 {
            rendered += 1
            if rendered == 1 {
                fmt.println("Outline pass stats:", stats.world, stats.outlineMask, stats.outlineComposite)
            }
            assert(stats.outlineMask == 1 && stats.outlineComposite == 1,
                "outline mask and composite GPU passes must both run")
        }
        for &pixel in pixels {pixel = 0}
        _ = k.Kine_Filament_ReadPixels(ctx, raw_data(pixels))
        offset := ((HEIGHT / 2) * WIDTH + WIDTH / 2) * 4
        if rendered >= 2 && pixels[offset + 3] != 0 {
            received = true
            copy(center[:], pixels[offset:offset + 4])
            for y in 0 ..< HEIGHT {
                for x in 0 ..< WIDTH {
                    i := (y * WIDTH + x) * 4
                    r, g, b := pixels[i], pixels[i + 1], pixels[i + 2]
                    if int(g) > int(r) + 75 && int(g) > int(b) + 75 && g > 110 {
                        outline_pixels += 1
                        if x >= 135 && x < 185 && y >= 95 && y < 145 {
                            inner_pixels += 1
                        }
                    }
                }
            }
            break
        }
        time.sleep(5 * time.Millisecond)
    }
    assert(received, "Vulkan readback did not return any offscreen pixels")
    fmt.println("OUTLINE PIXEL TEST union:", is_union, " green:", outline_pixels,
        " green in center:", inner_pixels, " center:", center)
    assert(outline_pixels > 25, "MeshPart/Union outline did not reach the framebuffer")
    assert(outline_pixels < 5000, "outline covered entire mesh instead of contour only")
    assert(inner_pixels == 0, "mesh interior was filled by the outline")
}

main :: proc() {
    _ = sdl.GetVersion()
    ctx := k.Kine_Filament_Create(WIDTH, HEIGHT)
    assert(ctx != nil)
    defer k.Kine_Filament_Destroy(ctx)
    mesh := k.Kine_Filament_CreateMesh(ctx, k.KINE_MESH_CUBE)
    assert(mesh != nil)
    defer k.Kine_Filament_DestroyMesh(ctx, mesh)
    k.Kine_Filament_SetCameraPerspective(ctx, 60, f64(WIDTH) / HEIGHT, 0.1, 100)
    k.Kine_Filament_SetCameraLookAt(ctx, 0, 0, 8, 0, 0, 0, 0, 1, 0)
    k.Kine_Filament_SetViewport(ctx, 0, 0, WIDTH, HEIGHT)
    run_outline_pixels(ctx, mesh, false)
    run_outline_pixels(ctx, mesh, true)
    fmt.println("BOX_HANDLE_OUTLINE_PIXELS_PASSED")
}
