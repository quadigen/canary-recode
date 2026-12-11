package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, script: string, name: string) {
	ok, err := vm.Run(v, script, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic(fmt.tprintf("Path2D smoke failed in %s", name))
	}
}

pixel :: proc(surface: ^kineffi.KineSkiaSurface, x, y: i32) -> [4]u8 {
	p: [4]u8
	kineffi.Kine_Skia_Surface_GetPixel(surface, x, y, &p[0], &p[1], &p[2], &p[3])
	return p
}

render :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	surface: ^kineffi.KineSkiaSurface,
) {
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
	engine_runtime.Environment_Render_2D(environment, script_vm, surface, 200, 200, 1.0 / 60.0)
	engine_runtime.Environment_Render_Overlay(environment, script_vm, surface, 200, 200, 1.0 / 60.0)
	kineffi.Kine_Skia_Surface_Flush(surface)
}

main :: proc() {
	script_vm := vm.New()
	renderer_object: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	surface := kineffi.Kine_Skia_Surface_Create(200, 200)
	if surface == nil {panic("Skia surface creation failed")}
	defer kineffi.Kine_Skia_Surface_Destroy(surface)

	run(
		&script_vm,
		`
-- Path2DControlPoint
local zero = Path2DControlPoint.new()
assert(typeof(zero) == "Path2DControlPoint", typeof(zero))
assert(zero.Position == UDim2.new() and zero.LeftTangent == UDim2.new() and zero.RightTangent == UDim2.new())
local cp = Path2DControlPoint.new(UDim2.new(0.5, 1, 0.25, 2), UDim2.fromOffset(-3, 0), UDim2.fromOffset(3, 0))
assert(cp.Position == UDim2.new(0.5, 1, 0.25, 2))
assert(cp.LeftTangent == UDim2.fromOffset(-3, 0) and cp.RightTangent == UDim2.fromOffset(3, 0))
assert(cp == Path2DControlPoint.new(UDim2.new(0.5, 1, 0.25, 2), UDim2.fromOffset(-3, 0), UDim2.fromOffset(3, 0)))
assert(cp ~= zero)
assert(not pcall(Path2DControlPoint.new, 5))
assert(not pcall(function() cp.Position = UDim2.new() end), "control points are immutable")

-- Defaults
screen = Instance.new("ScreenGui", game.StarterGui)
holder = Instance.new("Frame", screen)
holder.Position = UDim2.fromOffset(0, 0)
holder.Size = UDim2.fromOffset(100, 100)
holder.BackgroundTransparency = 1

path = Instance.new("Path2D")
assert(path:IsA("GuiBase") and not path:IsA("GuiObject"))
assert(path.Closed == false and path.Visible == true)
assert(path.Thickness == 1 and path.ZIndex == 1)
assert(path.Color3 == Color3.new(1, 1, 1))
assert(path:GetMaxControlPoints() == 100)
assert(#path:GetControlPoints() == 0)
assert(not pcall(function() return path:GetPositionOnCurve(0.5) end), "needs two points")

changes = 0
path.ControlPointChanged:Connect(function() changes += 1 end)

path:SetControlPoints({
	Path2DControlPoint.new(UDim2.fromOffset(10, 40)),
	Path2DControlPoint.new(UDim2.fromOffset(90, 40)),
})
assert(changes == 1, tostring(changes))
assert(#path:GetControlPoints() == 2)
assert(path:GetControlPoint(2).Position == UDim2.fromOffset(90, 40))
assert(not pcall(function() return path:GetControlPoint(3) end))
assert(not pcall(function() return path:GetControlPoint(0) end))
assert(not pcall(function() path:SetControlPoints({1, 2}) end))

path:InsertControlPoint(2, Path2DControlPoint.new(UDim2.fromOffset(50, 40)))
assert(changes == 2 and #path:GetControlPoints() == 3)
assert(path:GetControlPoint(2).Position == UDim2.fromOffset(50, 40))
path:RemoveControlPoint(2)
assert(changes == 3 and #path:GetControlPoints() == 2)
path:UpdateControlPoint(1, Path2DControlPoint.new(UDim2.fromOffset(10, 40)))
assert(changes == 4)

local many = {}
for i = 1, 101 do many[i] = Path2DControlPoint.new() end
assert(not pcall(function() path:SetControlPoints(many) end), "over max")
assert(#path:GetControlPoints() == 2, "failed set must not modify")

path.Color3 = Color3.new(1, 0, 0)
path.Thickness = 4
path.Parent = holder
`,
		"path2d_setup",
	)

	render(&environment, &script_vm, surface)
	assert(pixel(surface, 50, 40) == [4]u8{255, 0, 0, 255}, "line centre is drawn")
	assert(pixel(surface, 50, 50)[3] == 0, "pixels off the line stay empty")
	assert(pixel(surface, 5, 40)[3] == 0, "line does not extend past its first point")

	run(
		&script_vm,
		`
-- Geometry, resolved against the parent's 100x100 absolute size.
assert(math.abs(path:GetLength() - 80) < 0.01, tostring(path:GetLength()))
assert(path:GetPositionOnCurve(0.5) == UDim2.fromOffset(50, 40), tostring(path:GetPositionOnCurve(0.5)))
assert(path:GetPositionOnCurve(0) == UDim2.fromOffset(10, 40))
assert(path:GetPositionOnCurve(1) == UDim2.fromOffset(90, 40))
local tangent = path:GetTangentOnCurve(0.5)
assert(math.abs(tangent.X - 1) < 1e-4 and math.abs(tangent.Y) < 1e-4, tostring(tangent))
assert(not pcall(function() return path:GetPositionOnCurve(1.5) end))
assert(not pcall(function() return path:GetTangentOnCurve(-0.1) end))
local bounds = path:GetBoundingRect()
assert(bounds.Min == Vector2.new(8, 38) and bounds.Max == Vector2.new(92, 42), tostring(bounds.Min) .. " " .. tostring(bounds.Max))

-- Scale components follow the parent size.
local scaled = Instance.new("Path2D", holder)
scaled:SetControlPoints({
	Path2DControlPoint.new(UDim2.fromScale(0, 0)),
	Path2DControlPoint.new(UDim2.fromScale(1, 0)),
})
assert(math.abs(scaled:GetLength() - 100) < 0.01, tostring(scaled:GetLength()))
assert(scaled:GetPositionOnCurve(0.5) == UDim2.fromScale(0.5, 0))
scaled:Destroy()

-- Arc length re-parameterises a straight cubic with uneven handles.
local uneven = Instance.new("Path2D", holder)
uneven:SetControlPoints({
	Path2DControlPoint.new(UDim2.fromOffset(0, 0), UDim2.new(), UDim2.fromOffset(90, 0)),
	Path2DControlPoint.new(UDim2.fromOffset(100, 0)),
})
local raw = uneven:GetPositionOnCurve(0.5).X.Offset
local even = uneven:GetPositionOnCurveArcLength(0.5).X.Offset
assert(raw > 60, tostring(raw))
assert(math.abs(even - 50) <= 1, tostring(even))
uneven:Destroy()

-- Closed adds the last-to-first segment.
local square = Instance.new("Path2D", holder)
square:SetControlPoints({
	Path2DControlPoint.new(UDim2.fromOffset(0, 0)),
	Path2DControlPoint.new(UDim2.fromOffset(10, 0)),
	Path2DControlPoint.new(UDim2.fromOffset(10, 10)),
	Path2DControlPoint.new(UDim2.fromOffset(0, 10)),
})
assert(math.abs(square:GetLength() - 30) < 0.01)
square.Closed = true
assert(math.abs(square:GetLength() - 40) < 0.01, tostring(square:GetLength()))
square:Destroy()

-- Selection (plugin-facing) properties.
path.SelectedControlPoint = 2
assert(path.SelectedControlPointData.Position == UDim2.fromOffset(90, 40))

-- Clone keeps the curve.
local copy = path:Clone()
assert(#copy:GetControlPoints() == 2 and copy.Thickness == 4 and copy.Color3 == Color3.new(1, 0, 0))
copy:Destroy()

-- Kinemium extension: Transparency.
path.Transparency = 0.5
`,
		"path2d_geometry",
	)

	render(&environment, &script_vm, surface)
	half := pixel(surface, 50, 40)
	assert(half[3] > 100 && half[3] < 160, fmt.tprintf("half transparent alpha %v", half))

	run(
		&script_vm,
		`
path.Transparency = 0
-- A sibling Frame at a lower ZIndex is covered by the path.
cover = Instance.new("Frame", holder)
cover.Position = UDim2.fromOffset(40, 30)
cover.Size = UDim2.fromOffset(20, 20)
cover.BackgroundColor3 = Color3.new(0, 0, 1)
cover.BackgroundTransparency = 0
cover.ZIndex = 1
path.ZIndex = 2
`,
		"path2d_zindex_above",
	)
	render(&environment, &script_vm, surface)
	assert(pixel(surface, 50, 40) == [4]u8{255, 0, 0, 255}, "path above frame")
	run(&script_vm, `path.ZIndex = 0`, "path2d_zindex_below")
	render(&environment, &script_vm, surface)
	assert(pixel(surface, 50, 40) == [4]u8{0, 0, 255, 255}, "frame above path")
	run(&script_vm, `cover:Destroy() path.Visible = false`, "path2d_hidden")
	render(&environment, &script_vm, surface)
	assert(pixel(surface, 50, 40)[3] == 0, "invisible path is not drawn")
	run(&script_vm, `path.Visible = true`, "path2d_visible")

	// Control points survive a .kine round trip.
	vm.GetGlobal(script_vm.L, "holder")
	holder := cast(^classes.Object)vm.UserdataValue(script_vm.L, -1)
	vm.Pop(script_vm.L)
	data, save_error := serializer.Serialize(&environment.classes, script_vm.L, holder)
	if !serializer.Error_Is_None(save_error) {
		fmt.eprintln(serializer.Error_String(save_error))
		panic("Path2D serialize")
	}
	defer delete(data)
	loaded, load_error := serializer.Deserialize(&environment.classes, script_vm.L, nil, data)
	if !serializer.Error_Is_None(load_error) {
		fmt.eprintln(serializer.Error_String(load_error))
		panic("Path2D deserialize")
	}
	classes.Push_Object(script_vm.L, loaded)
	vm.SetGlobal(script_vm.L, "loaded")
	run(
		&script_vm,
		`
local restored = loaded:FindFirstChildWhichIsA("Path2D")
assert(restored, "Path2D was not serialized")
local points = restored:GetControlPoints()
assert(#points == 2, tostring(#points))
assert(points[1].Position == UDim2.fromOffset(10, 40) and points[2].Position == UDim2.fromOffset(90, 40))
assert(restored.Thickness == 4 and restored.Color3 == Color3.new(1, 0, 0) and restored.ZIndex == 0)
`,
		"path2d_roundtrip",
	)

	fmt.println("Path2D smoke passed")
}
