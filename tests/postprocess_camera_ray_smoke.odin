package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import sdl "vendor:sdl3"
import "core:fmt"
import "core:time"

WIDTH :: 96
HEIGHT :: 64

DEBUG_SHADER :: `material {
    name : "PostProcessCameraDebug",
    shadingModel : unlit,
    requires : [uv0],
    culling : none,
    depthWrite : false,
    depthCulling : false,
    parameters : [
        {type : sampler2d, name : inputTexture},
        {type : sampler2d, name : depthTexture},
        {type : float2, name : focal},
        {type : float3, name : cameraRight},
        {type : float3, name : cameraUp},
        {type : float3, name : cameraForward}
    ]
}
fragment {
    void material(inout MaterialInputs material) {
        prepareMaterial(material);
        vec2 uv = getUV0();
        float depthSample = texture(materialParams_depthTexture, uv).r;
        vec2 rayUV = vec2(uv.x, 1.0 - uv.y);
        vec3 viewRay = vec3((rayUV * 2.0 - 1.0) / materialParams.focal, -1.0);
        vec3 rayDirection = normalize(
            materialParams.cameraRight * viewRay.x +
            materialParams.cameraUp * viewRay.y +
            materialParams.cameraForward
        );
        material.baseColor = vec4(
            clamp(rayDirection.y * 0.5 + 0.5, 0.0, 1.0),
            clamp(depthSample, 0.0, 1.0),
            clamp(0.5 + materialParams.focal.y * 0.1, 0.0, 1.0),
            1.0
        );
    }
}`

main :: proc() {
    ctx := k.Kine_Filament_Create(WIDTH, HEIGHT)
    assert(ctx != nil, "Could not create renderer")
    defer k.Kine_Filament_Destroy(ctx)
    _ = sdl.GetVersion()
    renderer_object := renderer.RendererObject{Filament = ctx}
    script_vm := vm.New()
    env: engine_runtime.Environment
    engine_runtime.Environment_Init(&env, &script_vm, &renderer_object)
    defer {vm.Close(&script_vm); engine_runtime.Environment_Destroy(&env)}

    vm.PushString(script_vm.L, DEBUG_SHADER)
    vm.SetGlobalFromStack(&script_vm, "debugSource")
    ok, err := vm.Run(&script_vm, `
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 8)
workspace.CurrentCamera.FieldOfView = 70
local blocker = Instance.new("Part", workspace)
blocker.Anchored = true
blocker.Size = Vector3.new(20, 8, 1)
blocker.CFrame = CFrame.new(0, 3, 6)
post = Instance.new("PostProcess")
post.Source = debugSource
post.Priority = -100
post.Parent = workspace
`, "postprocess_camera_debug")
    assert(ok, err)

    compiled := false
    for _ in 0 ..< 5000 {
        classes.Step(&env.classes, script_vm.L, 0, phase = .Render_3D)
        ok, err = vm.Run(&script_vm, "compiled = post.Compiled; compileError = post.LastError", "postprocess_camera_debug")
        assert(ok, err)
        _ = vm.GetGlobal(script_vm.L, "compiled")
        compiled = vm.ArgBoolean(script_vm.L, -1)
        vm.Pop(script_vm.L)
        _ = vm.GetGlobal(script_vm.L, "compileError")
        error_text := vm.ArgString(script_vm.L, -1)
        vm.Pop(script_vm.L)
        if error_text != "" { fmt.eprintln(error_text); panic("Debug shader compile failed") }
        if compiled { break }
        time.sleep(time.Millisecond)
    }
    assert(compiled)

    engine_runtime.Environment_Render_3D(&env, &script_vm, 1.0 / 60.0)
    k.Kine_Filament_RenderFrame(ctx, 1.0 / 60.0)
    stats: k.KineFilamentPassStats
    k.Kine_Filament_GetPassStats(ctx, &stats)
    fmt.println("pass stats world=", stats.world, " customDepth=", stats.customDepth, " customPost=", stats.customPost)

    pixels: [WIDTH * HEIGHT * 4]u8
    for &value in pixels { value = 0xcd }
    for _ in 0 ..< 100 {
        k.Kine_Filament_ReadPixels(ctx, &pixels[0])
        if pixels[3] != 0xcd { break }
        time.sleep(5 * time.Millisecond)
    }

    ys: [8]int = {2, 8, 16, 24, 32, 40, 48, 56}
    for i in 0 ..< len(ys) {
        y := ys[i]
        x := WIDTH / 2
        offset := (y * WIDTH + x) * 4
        fmt.println("debug y=", y, " rgba=", pixels[offset:offset+4])
    }
    topOffset := (2 * WIDTH + WIDTH / 2) * 4
    bottomOffset := (56 * WIDTH + WIDTH / 2) * 4
    assert(
        i32(pixels[topOffset]) > i32(pixels[bottomOffset]) + 60,
        "Fullscreen UV Y must map the top screen row to upward camera rays",
    )
    fmt.println("top blocker depth=", pixels[topOffset + 1],
        " bottom blocker depth=", pixels[bottomOffset + 1])
    assert(pixels[topOffset + 1] > 0, "Foreground blocker depth was not sampled")
    fmt.println("POSTPROCESS_CAMERA_RAY_SMOKE_PASSED")
}