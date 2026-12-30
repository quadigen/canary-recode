package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	ok, err := vm.RunInternal(
		&script_vm,
		`
local service = game:GetService("PathfindingService")
local terrain = game:GetService("Terrain")
local agent = {AgentRadius = 2, AgentHeight = 5, AgentCanJump = false}
local jumper = {AgentRadius = 2, AgentHeight = 5, AgentCanJump = true}

local function find(from, to, params)
    service:InvalidateNavigation()
    local path = service:CreatePath(params or agent)
    path:ComputeAsync(from, to)
    return path
end
local function success(path) return path.Status == Enum.PathStatus.Success end
-- The last waypoint is always the goal, also when the path stops short of it, and a straight
-- path has no other. The cases below make the path turn, so the waypoint before the goal
-- shows how far it got.
local function reached(path)
    local points = path:GetWaypoints()
    return points[#points - 1].Position
end

-- Terrain on its own is walkable.
terrain:Clear()
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(160, 8, 160), Enum.Material.Grass)
local flat = find(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))
assert(success(flat), "a path across flat terrain must succeed")
for _, waypoint in flat:GetWaypoints() do
    assert(math.abs(waypoint.Position.Y - 4) < 4, "waypoint off the surface: " .. tostring(waypoint.Position))
end

-- A terrain wall has to be walked around.
terrain:FillBlock(CFrame.new(0, 14, -20), Vector3.new(16, 20, 112), Enum.Material.Rock)
local around = find(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0),
    {AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 1})
assert(success(around), "a gap beside the terrain wall must be used")
local widest = -math.huge
for _, waypoint in around:GetWaypoints() do widest = math.max(widest, waypoint.Position.Z) end
assert(widest > 34, "the path went through the terrain wall, widest z was " .. widest)

-- Digging a trench takes the ground away.
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(24, 60, 200), Enum.Material.Air)
local cut = find(Vector3.new(-60, 6, 60), Vector3.new(60, 6, 60))
assert(not success(cut) or reached(cut).X < 0, "a trench must not be crossed")

-- A part bridges the two banks.
local bridge = Instance.new("Part")
bridge.Anchored = true
bridge.Size = Vector3.new(60, 2, 20)
bridge.Position = Vector3.new(0, 4, 60)
bridge.Parent = workspace
local crossed = find(Vector3.new(-60, 6, -60), Vector3.new(60, 6, -60), jumper)
assert(success(crossed) and reached(crossed).X > 0, "a part must connect to the terrain beside it")
bridge:Destroy()
local gone = find(Vector3.new(-60, 6, -60), Vector3.new(60, 6, -60), jumper)
assert(not success(gone) or reached(gone).X < 0, "the way must close again without the bridge")

-- A hill is climbed.
terrain:Clear()
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(200, 8, 200), Enum.Material.Grass)
terrain:FillBall(Vector3.new(0, -40, 0), 70, Enum.Material.Grass)
local fence = Instance.new("Part")
fence.Anchored = true
fence.Size = Vector3.new(4, 60, 40)
fence.Position = Vector3.new(-30, 20, 0)
fence.Parent = workspace
for _, params in {jumper, agent} do
    local hill = find(Vector3.new(-80, 6, 0), Vector3.new(0, 31, 0), params)
    assert(success(hill), "the hill must be reachable")
    assert(reached(hill).Y > 15, "the path must climb the hill, it reached " .. tostring(reached(hill)))
end
fence:Destroy()

-- Water is not ground, and the opt-out works for terrain too.
terrain:Clear()
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(160, 8, 160), Enum.Material.Water)
assert(not success(find(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))), "water must not be walkable")
terrain:Clear()
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(160, 8, 160), Enum.Material.Grass)
terrain:SetAttribute("NavigationExcluded", true)
assert(not success(find(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))), "excluded terrain must not be walkable")
terrain:SetAttribute("NavigationExcluded", false)
assert(success(find(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))))

-- Edits are noticed without InvalidateNavigation.
local live = service:CreatePath(agent)
live:ComputeAsync(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))
assert(success(live))
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(24, 60, 200), Enum.Material.Air)
local wait_until = os.clock() + 0.6
while os.clock() < wait_until do end
live:ComputeAsync(Vector3.new(-60, 6, 0), Vector3.new(60, 6, 0))
assert(not success(live) or reached(live).X < 0, "a terrain edit must rebuild the navmesh")

-- The navmesh lies where the world is: a part wall is cleared on both of its ends.
terrain:Clear()
local floor = Instance.new("Part")
floor.Anchored = true
floor.Size = Vector3.new(200, 2, 200)
floor.Position = Vector3.new(0, 1, 0)
floor.Parent = workspace
local wall = Instance.new("Part")
wall.Anchored = true
wall.Size = Vector3.new(10, 20, 80)
wall.Position = Vector3.new(0, 12, 0)
wall.Parent = workspace
for _, side in {1, -1} do
    local detour = find(Vector3.new(-60, 3, 30 * side), Vector3.new(60, 3, 30 * side),
        {AgentRadius = 2, AgentHeight = 5, AgentCanJump = false, WaypointSpacing = 1})
    assert(success(detour))
    for _, waypoint in detour:GetWaypoints() do
        local at = waypoint.Position
        assert(math.abs(at.X) > 5 or at.Z * side > 40, "the path runs through the wall at " .. tostring(at))
    end
end
wall:Destroy()

-- A ledge within jumping height is reached, whatever its height.
for _, height in {2, 4, 6} do
    local ledge = Instance.new("Part")
    ledge.Anchored = true
    ledge.Size = Vector3.new(20, height, 200)
    ledge.Position = Vector3.new(60, 2 + height / 2, 0)
    ledge.Parent = workspace
    assert(success(find(Vector3.new(30, 3, 0), Vector3.new(60, 3 + height, 0), jumper)),
        "a ledge of " .. height .. " studs must be reachable")
    ledge:Destroy()
end
floor:Destroy()

-- A large map still builds.
terrain:Clear()
terrain:FillBlock(CFrame.new(0, 0, 0), Vector3.new(1024, 8, 1024), Enum.Material.Grass)
local gate = Instance.new("Part")
gate.Anchored = true
gate.Size = Vector3.new(4, 40, 120)
gate.Position = Vector3.new(420, 10, 420)
gate.Parent = workspace
local filled = os.clock()
local far = find(Vector3.new(-480, 6, -480), Vector3.new(480, 6, 480))
assert(success(far) and reached(far).X > 410, "a large terrain must be navigable")
print(string.format("1024 stud terrain: navmesh and path in %.2fs", os.clock() - filled))
`,
		"pathfinding_terrain",
	)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("pathfinding terrain smoke failed")
	}
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("PATHFINDING_TERRAIN_SMOKE_PASSED")
}
