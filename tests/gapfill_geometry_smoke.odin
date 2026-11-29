package main

import "core:fmt"
import "core:os"
import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"

main :: proc() {
    if len(os.args) < 2 {panic("pass installed GapFill package directory")}
    target.set_mode(.Editor)
    state := vm.New()
    environment: engine_runtime.Environment
    engine_runtime.Environment_Init(&environment, &state, nil, .Editor)
    defer {
        vm.Close(&state)
        engine_runtime.Environment_Destroy(&environment)
    }
    packages_object := services.Ensure_Service(&environment.services, "Packages")
    assert(packages_object != nil)
    packages := cast(^services.Packages)packages_object
    assert(services.Packages_Run_Plugin_Directory(packages, os.args[1]))
    for _ in 0..<50 {
        engine_runtime.Environment_Update_Step(&environment, &state, 1.0/60.0)
    }
    assert(len(packages.plugin_roots) > 0)
    root := packages.plugin_roots[0]
    fmt.printf("GapFill root=%s children=%d\n", root.name, len(root.children))
    src := classes.Find_First_Child(root, "Src")
    assert(src != nil)
    module := classes.Find_First_Child(src, "doFill")
    assert(module != nil)
    classes.Push_Object(state.L, module)
    vm.SetGlobal(state.L, "GapFillDoFill")
    code := `
local partA = Instance.new("Part")
partA.Name = "SourceEdgeA"
partA.Size = Vector3.new(2, 1, 2)
partA.CFrame = CFrame.new(-4, 0, -20)
partA.Anchored = true
assert(partA.CustomPhysicalProperties == nil)
partA.CustomPhysicalProperties = PhysicalProperties.new(2, 0.6, 0.1, 75, 50)
assert(partA.CustomPhysicalProperties.Density == 2)
assert(partA:Clone().CustomPhysicalProperties.Density == 2)
partA.Parent = workspace
local partB = Instance.new("Part")
partB.Name = "SourceEdgeB"
partB.Size = Vector3.new(2, 1, 2)
partB.CFrame = CFrame.new(4, 0, -20)
partB.Anchored = true
partB.Parent = workspace
local function edge(a, b, part)
    return {a = a, b = b, length = (b - a).Magnitude, direction = (b - a).Unit,
        part = part, click = (a + b) * 0.5, inferred = false}
end
local first = edge(Vector3.new(-3, 0.5, -21), Vector3.new(-3, 0.5, -19), partA)
local second = edge(Vector3.new(3, 0.5, -21), Vector3.new(3, 0.5, -19), partB)
local doFill = require(GapFillDoFill)
local result = doFill(first, second, 1, 1, 1, Vector3.new(0, 1, 0))
assert(result and #result > 0, "GapFill failed to create parts")
for _, item in result do
    assert(item.Parent == workspace, "result must be parented")
    assert(item.Size.X > 0 and item.Size.Y > 0 and item.Size.Z > 0,
        "result part dimensions must be positive")
    assert(item:IsA("BasePart"))
    assert(item.CustomPhysicalProperties and item.CustomPhysicalProperties.Density == 2,
        "GapFill must preserve physical properties")
end
local firstTriangle = edge(Vector3.new(0, 1, -20), Vector3.new(4, 1, -20), partA)
local secondTriangle = edge(Vector3.new(0, 1, -20), Vector3.new(0, 1, -16), partB)
local triangles = doFill(firstTriangle, secondTriangle, 1, 1, 1, Vector3.new(0, 1, 0))
assert(triangles and #triangles > 0, "GapFill triangle fill must produce wedge parts")
local hasWedge = false
for _, item in triangles do
    assert(item.Parent == workspace, "wedge must be parented")
    hasWedge = hasWedge or item.Shape == Enum.PartType.Wedge
end
assert(hasWedge, "GapFill triangle result must contain wedge geometry")
partA.CustomPhysicalProperties = nil
assert(partA.CustomPhysicalProperties == nil)
print("GAPFILL_GEOMETRY_TEST_PASSED", #result, #triangles)
`
    ok, err := vm.RunInternal(&state, code, "gapfill_geometry_smoke")
    if !ok {
        fmt.eprintln(err)
        delete(err)
        panic("GapFill geometry failed")
    }
    fmt.println("GAPFILL_GEOMETRY_SMOKE_PASSED")
}
