package main

import "core:fmt"

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	ok, err := vm.RunInternal(
		&script_vm,
		`
	local PathfindingService2D = game:GetService("PathfindingService2D")
	assert(PathfindingService2D ~= nil)
	assert(PathfindingService2D:IsA("Service"))
	assert(game:GetService("PathfindingService2D") == PathfindingService2D)

	local wall = Instance.new("Part2D")
	wall.Name = "Wall"
	wall.Size = UDim2.fromOffset(20, 200)
	wall.Position = UDim2.fromOffset(290, 100)
	wall.Parent = workspace

	local agentParams = {
		AgentRadius = 8,
		WaypointSpacing = 16,
	}

	local path = PathfindingService2D:CreatePath(agentParams)
	assert(path ~= nil)
	assert(path:IsA("Instance"))
	assert(path.ClassName == "NavigationPath2D", path.ClassName)

	assert(path.Status ~= Enum.PathStatus.Success)
	assert(#path:GetWaypoints() == 0)

	path:ComputeAsync(Vector2.new(200, 200), Vector2.new(400, 200))
	assert(path.Status == Enum.PathStatus.Success, tostring(path.Status))

	local waypoints = path:GetWaypoints()
	assert(#waypoints > 2, "expected a detour around the wall, got " .. #waypoints)

	assert((waypoints[1].Position - Vector2.new(200, 200)).Magnitude < 0.001,
		"first waypoint is not the start: " .. tostring(waypoints[1].Position))
	assert((waypoints[#waypoints].Position - Vector2.new(400, 200)).Magnitude < 0.001,
		"last waypoint is not the finish: " .. tostring(waypoints[#waypoints].Position))

	local detoured = false
	for _, waypoint in ipairs(waypoints) do
		assert(typeof(waypoint.Position) == "Vector2", "position not a vector")
		assert(waypoint.Action == Enum.PathWaypointAction.Walk, "bad action")
		assert(waypoint.Label == nil, "label not nil")
		local x = waypoint.Position.X
		local y = waypoint.Position.Y
		assert(not (x > 282 and x < 318 and y > 92 and y < 308),
			"waypoint inside the expanded wall: " .. tostring(waypoint.Position))
		if y < 92 or y > 308 then
			detoured = true
		end
	end
	assert(detoured, "path did not go around the wall")

	local points = path:GetPointCoordinates()
	assert(#points == #waypoints, "point count mismatch")
	assert(typeof(points[1]) == "Vector2", "point not a vector")

	assert(path:CheckOcclusionAsync(1) == -1, "occlusion should be -1")
	assert(path.Blocked ~= nil, "Blocked is nil")
	assert(path.Unblocked ~= nil, "Unblocked is nil")

	local direct = PathfindingService2D:FindPathAsync(
		Vector2.new(100, 100),
		Vector2.new(200, 100)
	)
	assert(direct ~= nil)
	assert(direct.Status == Enum.PathStatus.Success)
	assert(#direct:GetWaypoints() > 1)

	local raw = PathfindingService2D:ComputeRawPathAsync(
		Vector2.new(200, 200),
		Vector2.new(400, 200),
		100
	)
	assert(raw ~= nil)
	assert(raw.Status == Enum.PathStatus.Success)

	local smooth = PathfindingService2D:ComputeSmoothPathAsync(
		Vector2.new(200, 200),
		Vector2.new(400, 200),
		100
	)
	assert(smooth ~= nil)
	assert(smooth.Status == Enum.PathStatus.Success)

	assert(not pcall(function()
		PathfindingService2D:ComputeRawPathAsync(
			Vector2.new(0, 200),
			Vector2.new(10, 200),
			1000
		)
	end))

	assert(PathfindingService2D.EmptyCutoff ~= nil)
	PathfindingService2D:InvalidateNavigation()

	local stranded = PathfindingService2D:CreatePath(agentParams)
	stranded:ComputeAsync(Vector2.new(300, 200), Vector2.new(400, 200))
	assert(stranded.Status == Enum.PathStatus.FailStartNotEmpty,
		"start inside the wall must fail, got " .. tostring(stranded.Status))
	assert(#stranded:GetWaypoints() == 0)

	local finishInside = PathfindingService2D:CreatePath(agentParams)
	finishInside:ComputeAsync(Vector2.new(200, 200), Vector2.new(300, 200))
	assert(finishInside.Status == Enum.PathStatus.FailFinishNotEmpty,
		"finish inside the wall must fail, got " .. tostring(finishInside.Status))
	assert(#finishInside:GetWaypoints() == 0)

	local boxParts = {}
	local function boxWall(x, y, w, h)
		local part = Instance.new("Part2D")
		part.Size = UDim2.fromOffset(w, h)
		part.Position = UDim2.fromOffset(x, y)
		part.Parent = workspace
		table.insert(boxParts, part)
		return part
	end
	boxWall(580, 180, 20, 80)
	boxWall(640, 180, 20, 80)
	boxWall(580, 180, 80, 20)
	boxWall(580, 240, 80, 20)

	local enclosed = PathfindingService2D:CreatePath(agentParams)
	enclosed:ComputeAsync(Vector2.new(200, 200), Vector2.new(620, 220))
	assert(enclosed.Status ~= Enum.PathStatus.Success,
		"enclosed finish must not succeed, got " .. tostring(enclosed.Status))
	assert(#enclosed:GetWaypoints() == 0)
	for _, part in ipairs(boxParts) do
		part:Destroy()
	end

	wall.CanQuery = false
	local ghost = PathfindingService2D:CreatePath(agentParams)
	ghost:ComputeAsync(Vector2.new(200, 200), Vector2.new(400, 200))
	assert(ghost.Status == Enum.PathStatus.Success)
	local throughWall = false
	for _, waypoint in ipairs(ghost:GetWaypoints()) do
		if math.abs(waypoint.Position.X - 300) <= 18 and math.abs(waypoint.Position.Y - 200) <= 8 then
			throughWall = true
		end
	end
	assert(throughWall, "a non-queryable wall must not be an obstacle")
	wall.CanQuery = true

	local blockedPath = PathfindingService2D:CreatePath(agentParams)
	blockedPath:ComputeAsync(Vector2.new(200, 200), Vector2.new(400, 200))
	assert(blockedPath.Status == Enum.PathStatus.Success)
	local blockedCount = 0
	local unblockedCount = 0
	local blockedAt = -1
	blockedPath.Blocked:Connect(function(index)
		blockedCount += 1
		blockedAt = index
	end)
	blockedPath.Unblocked:Connect(function()
		unblockedCount += 1
	end)

	wall.Position = UDim2.fromOffset(390, 100)
	local occ = blockedPath:CheckOcclusionAsync(1)
	assert(occ == #blockedPath:GetWaypoints(),
		"moved wall over the finish must occlude the last waypoint, got " .. tostring(occ))
	assert(blockedCount == 1, "Blocked must fire once")
	assert(tostring(blockedAt) == tostring(occ), "Blocked argument mismatch: " .. tostring(blockedAt) .. " vs " .. tostring(occ))
	assert(blockedPath:CheckOcclusionAsync(1) == occ, "second occlusion check changed")
	assert(blockedCount == 1, "Blocked must not fire again while still blocked")

	wall.Position = UDim2.fromOffset(290, 500)
	assert(blockedPath:CheckOcclusionAsync(1) == -1, "cleared wall must occlude nothing")
	assert(unblockedCount == 1, "Unblocked must fire once")

	wall:Destroy()
	local cleared = PathfindingService2D:CreatePath(agentParams)
	cleared:ComputeAsync(Vector2.new(200, 200), Vector2.new(400, 200))
	assert(cleared.Status == Enum.PathStatus.Success)
	`,
		"pathfinding_service2d_smoke",
	)

	if !ok {
		fmt.eprintln(err)
		delete(err)
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
		panic("PathfindingService2D smoke test failed")
	}

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("PATHFINDING_SERVICE2D_SMOKE_PASSED")
}
