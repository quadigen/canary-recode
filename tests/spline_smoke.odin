package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	source := `
local function near(a, b, eps, label)
    local d = if typeof(a) == "number" then math.abs(a - b) else (a - b).Magnitude
    assert(d <= (eps or 1e-6), label .. ": expected " .. tostring(b) .. " got " .. tostring(a))
end

local line = Spline.linear({ vector.create(0, 0, 0), vector.create(10, 0, 0), vector.create(10, 0, 10) })
assert(typeof(line) == "Spline", "typeof Spline")
assert(line.SegmentCount == 2 and not line.Closed and line.Linear, "linear flags")
near(line.Length, 20, 1e-9, "linear length")
near(line:GetPosition(0), vector.create(0, 0, 0), 1e-9, "start")
near(line:GetPosition(1), vector.create(10, 0, 10), 1e-9, "end")
near(line:GetPosition(0.25), vector.create(5, 0, 0), 1e-9, "quarter")
near(line:GetPositionAtDistance(15), vector.create(10, 0, 5), 1e-6, "distance 15")
near(line:GetPositionAtDistance(-5), vector.create(0, 0, 0), 1e-9, "open clamps below")
near(line:GetPositionAtDistance(99), vector.create(10, 0, 10), 1e-9, "open clamps above")
near(line:GetTangent(0.1), vector.create(1, 0, 0), 1e-6, "tangent first segment")
near(line:GetTangentAtDistance(12), vector.create(0, 0, 1), 1e-6, "tangent second segment")
near(line:GetDistanceAtT(0.5), 10, 1e-9, "distance at t")
near(line:GetTAtDistance(10), 0.5, 1e-9, "t at distance")

local cf = line:GetCFrameAtDistance(5)
near(cf.Position, vector.create(5, 0, 0), 1e-6, "cframe position")
near(cf.LookVector, vector.create(1, 0, 0), 1e-6, "cframe faces along the curve")
near(cf.UpVector, vector.create(0, 1, 0), 1e-6, "cframe keeps up")

local pos, t, dist = line:GetClosestPoint(vector.create(4, 3, -2))
near(pos, vector.create(4, 0, 0), 1e-4, "closest point")
near(dist, 4, 1e-4, "closest distance along")
near(t, line:GetTAtDistance(4), 1e-4, "closest t")

local samples = line:Sample(5)
assert(#samples == 5, "sample count")
for i, p in samples do
    near(p, line:GetPositionAtDistance((i - 1) * 5), 1e-6, "even sample " .. i)
end

local pts = { vector.create(0, 0, 0), vector.create(10, 5, 0), vector.create(20, 0, 0), vector.create(30, 5, 0) }
local curve = Spline.new(pts)
for i, p in pts do
    near(curve:GetPosition((i - 1) / 3), p, 1e-9, "catmull-rom passes through point " .. i)
end
assert(curve.Length > 30, "curve is longer than the straight line")
local steps, previous, total = 2000, curve:GetPosition(0), 0
for i = 1, steps do
    local p = curve:GetPosition(i / steps)
    total += (p - previous).Magnitude
    previous = p
end
near(curve.Length, total, 0.05, "arc length table matches dense sampling")

local ring = Spline.new({ vector.create(10, 0, 0), vector.create(0, 0, 10), vector.create(-10, 0, 0), vector.create(0, 0, -10) }, true)
assert(ring.Closed and ring.SegmentCount == 4, "closed ring")
near(ring:GetPosition(0), ring:GetPosition(1), 1e-9, "closed ring returns to start")
near(ring:GetPositionAtDistance(ring.Length + 1), ring:GetPositionAtDistance(1), 1e-6, "closed distance wraps")
near(ring:GetPosition(1.25), ring:GetPosition(0.25), 1e-9, "closed t wraps")
assert(#ring:Sample(8) == 8, "closed sample count")

assert(Spline.new(pts) == curve, "equal splines compare equal")
assert(Spline.linear(pts) ~= curve, "linear differs from curve")
assert(not pcall(Spline.new, { vector.create(0, 0, 0) }), "one point is rejected")
assert(not pcall(Spline.new, { vector.create(0, 0, 0), vector.create(1, 0, 0) }, true), "closed needs three points")
assert(not pcall(Spline.new, { vector.create(0, 0, 0), 5 }), "non-vector point is rejected")
assert(not pcall(Spline.new, { vector.create(0, 0, 0), vector.create(0 / 0, 0, 0) }), "NaN point is rejected")
assert(not pcall(function() return line:Sample(1) end), "sample needs two points")
assert(tostring(line):find("Spline%(3 points"), "tostring")
assert(#line.Points == 3 and line.Points[2] == vector.create(10, 0, 0), "points read back")
assert(not pcall(function() line.Points[1] = vector.zero end), "points table is read only")

local value = Instance.new("SplineValue")
assert(typeof(value.Value) == "Spline", "SplineValue default")
local seen, latest = 0, nil
value.Changed:Connect(function(v) seen += 1; latest = v end)
value.Value = curve
assert(seen == 1 and latest == curve, "SplineValue Changed")
value.Value = Spline.new(pts)
assert(seen == 1, "equal spline does not fire Changed")
local cloned = value:Clone()
assert(cloned.Value == curve, "clone keeps spline")
value.Name = "Track"
value:SetAttribute("Ring", ring)
assert(value:GetAttribute("Ring") == ring, "spline attribute")

local folder = Instance.new("Folder")
value.Parent = folder
local serializer = game:GetService("SerializationService")
local data = serializer:SerializeInstancesAsync({ folder })
local copy = serializer:DeserializeInstancesAsync(data)[1]
local track = copy:FindFirstChild("Track")
assert(track and track.Value == curve, "SplineValue survives serialization")
assert(track:GetAttribute("Ring") == ring, "spline attribute survives serialization")
`
	ok, err := vm.Run(&script_vm, source, "spline_smoke")
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("spline smoke failed")
	}
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("SPLINE_SMOKE_PASSED")
}
