package main

import "core:fmt"
import "core:math"
import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

expect_exact :: proc(actual, expected, epsilon: f64, message: string) {
    if abs(actual - expected) > epsilon {
        fmt.eprintln(message, ": got ", actual, " wanted ", expected)
        panic(message)
    }
}

spawn_part :: proc(reg: ^classes.Registry, script_vm: ^vm.VM, parent: ^classes.Object, center, size: datatypes.Vector3) -> ^classes.Part {
    object, ok := classes.Push_New(reg, script_vm, "Part")
    assert(ok && object != nil)
    vm.Pop(script_vm.L)
    part := cast(^classes.Part)object
    part.cframe = datatypes.CFrame_New_Position(center)
    part.position = center
    part.size = size
    classes.Set_Parent(object, parent)
    return part
}

main :: proc() {
    script_vm := vm.New()
    env: engine_runtime.Environment
    view: renderer.RendererObject
    engine_runtime.Environment_Init(&env, &script_vm, &view)

    root, ok := classes.Push_New(&env.classes, &script_vm, "Model")
    assert(ok && root != nil)
    vm.Pop(script_vm.L)

    moving := spawn_part(&env.classes, &script_vm, root, {0, 0, 0}, {2, 2, 2})
    target := spawn_part(&env.classes, &script_vm, root, {5.00000013, 0, 0}, {2, 2, 2})
    selection, valid := classes.handles_resolve_selection(&moving.object)
    assert(valid)
    state: classes.handles_snap_state
    classes.handles_snap_begin(&state, root, &moving.object, selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_X)

    snapped, found := classes.handles_snap_nearest(&state, false, 3.04, 0, 0.1)
    assert(found)
    expect_exact(snapped, 3.00000013, 1e-9, "exact face-to-face contact")
    classes.handles_snap_translate(selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_X, snapped)
    expect_exact(moving.cframe.x + 1, target.cframe.x - 1, 1e-9, "moving part must become flush")
    classes.handles_snap_clear(&state)

    // A nonoverlapping part must not attract an axis drag.
    moving.cframe = datatypes.CFrame_Identity
    target.cframe = datatypes.CFrame_New_XYZ(5, 100, 0)
    selection, _ = classes.handles_resolve_selection(&moving.object)
    classes.handles_snap_begin(&state, root, &moving.object, selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_X)
    _, found = classes.handles_snap_nearest(&state, false, 3.03, 0, 0.1)
    assert(!found)
    classes.handles_snap_clear(&state)

    // Rotated target uses its oriented extent, not an axis-unaware size.
    target.cframe = datatypes.CFrame_Add_Vector3(
        datatypes.CFrame_Angles(0, math.PI / 2, 0), {5, 0, 0},
    )
    target.size = {4, 2, 1}
    classes.handles_snap_begin(&state, root, &moving.object, selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_X)
    snapped, found = classes.handles_snap_nearest(&state, false, 3.48, 0, 0.1)
    assert(found)
    expect_exact(snapped, 3.5, 1e-9, "rotated OBB target")
    classes.handles_snap_clear(&state)

    // Planar XY drags must validate the other moving coordinate.
    target.cframe = datatypes.CFrame_New_XYZ(5, 5, 0)
    target.size = {2, 2, 2}
    classes.handles_snap_begin(&state, root, &moving.object, selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_XY)
    _, found = classes.handles_snap_nearest(&state, false, 3.02, 0, 0.1)
    assert(!found)
    snapped, found = classes.handles_snap_nearest(&state, false, 3.02, 3, 0.1)
    assert(found)
    expect_exact(snapped, 3, 1e-9, "planar contact when aligned")
    classes.handles_snap_clear(&state)

    // Large world coordinates must not quantize the exact surface offset to f32.
    moving.cframe = datatypes.CFrame_New_XYZ(1e9, 0, 0)
    target.cframe = datatypes.CFrame_New_XYZ(1e9 + 5.00000024, 0, 0)
    selection, _ = classes.handles_resolve_selection(&moving.object)
    classes.handles_snap_begin(&state, root, &moving.object, selection, selection.pivot, kineffi.KINE_GIZMO_AXIS_X)
    snapped, found = classes.handles_snap_nearest(&state, false, 3.03, 0, 0.1)
    assert(found)
    expect_exact(snapped, 3.000000238418579, 1e-7, "large world sub-micro precision")
    classes.handles_snap_clear(&state)

    vm.Close(&script_vm)
    engine_runtime.Environment_Destroy(&env)
    fmt.println("HANDLES_SURFACE_SNAP_SMOKE_PASSED")
}
