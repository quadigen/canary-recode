package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import jolt "../src/engine/physics"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math/rand"
import "core:time"

reference_cast :: proc(
	physics: ^services.Physics,
	origin, direction: datatypes.Vector3,
	params: ^datatypes.RaycastParams,
) -> (
	rawptr,
	f32,
) {
	candidates: [dynamic]kineffi.JPH_BodyID
	defer delete(candidates)
	for body in physics.bodies {
		if services.physics_is_query_candidate(cast(^classes.Part)body.object, params) {
			append(&candidates, body.body_id)
		}
	}
	if len(candidates) == 0 {return nil, 0}
	result, hit := jolt.System_Cast_Ray(
		&physics.system,
		{origin.x, origin.y, origin.z},
		{f32(direction.x), f32(direction.y), f32(direction.z)},
		candidates[:],
		.Include,
	)
	if !hit {return nil, 0}
	return rawptr(services.physics_part_for_body(physics, result.bodyID)), result.fraction
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	view: renderer.RendererObject
	engine_runtime.Environment_Init(&environment, &script_vm, &view)
	ok, err := vm.Run(
		&script_vm,
		`
local random = Random.new(7)
for m = 1, 40 do
	local model = Instance.new("Model")
	model.Name = "M" .. m
	model.Parent = workspace
	for p = 1, 30 do
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanQuery = p % 7 ~= 0
		part.CanCollide = p % 5 ~= 0
		part.Size = Vector3.new(3, 3, 3)
		part.Position = Vector3.new(random:NextNumber(-20, 20), random:NextNumber(-20, 20), random:NextNumber(-20, 20))
		part.Parent = model
	end
end
`,
		"raycast_equivalence",
	)
	if !ok {fmt.panicf("%s", err)}

	physics := cast(^services.Physics)services.Find_Service(&environment.services, "Physics").object
	workspace := services.Find_Service(&environment.services, "Workspace").object
	services.Physics_Synchronize(physics, workspace)
	assert(len(physics.bodies) >= 1200)

	models: [dynamic]^classes.Object
	for child in workspace.children {
		if classes.Get_Class_Name(child) == "Model" {append(&models, child)}
	}
	hits, misses, deep: int
	fast_time, reference_time: time.Duration
	for index in 0 ..< 4000 {
		at :: proc() -> datatypes.Vector3 {
			return {
				rand.float64_range(-28, 28),
				rand.float64_range(-28, 28),
				rand.float64_range(-28, 28),
			}
		}
		origin := at()
		direction := datatypes.Vec3_Subtract(at(), origin)
		params: datatypes.RaycastParams
		defer {delete(params.ExcludeInstances);delete(params.IncludeInstances)}
		excluded := index % 4 == 0 ? 0 : index % 4 == 1 ? 1 : index % 4 == 2 ? 12 : 38
		for i in 0 ..< excluded {
			append(
				&params.ExcludeInstances,
				datatypes.Raycast_Instance_Reference{object = rawptr(models[i])},
			)
		}
		params.ExcludeFilterSet = excluded > 0
		params.RespectCanCollide = index % 3 == 0
		params.BruteForceAllSlow = index % 11 == 0
		if index % 13 == 0 {
			params.IncludeFilterSet = true
			append(
				&params.IncludeInstances,
				datatypes.Raycast_Instance_Reference{object = rawptr(models[39])},
			)
		}
		if excluded == 38 || params.IncludeFilterSet {deep += 1}

		started := time.tick_now()
		result, hit := services.Physics_Raycast(
			physics,
			workspace,
			origin,
			direction,
			&params,
			false,
		)
		fast_time += time.tick_since(started)
		started = time.tick_now()
		want, fraction := reference_cast(physics, origin, direction, &params)
		reference_time += time.tick_since(started)

		assert(hit == (want != nil), "hit state differs from the full candidate scan")
		if hit {
			hits += 1
			distance := f32(datatypes.Vec3_Magnitude(direction)) * fraction
			assert(abs(result.Distance - distance) < 0.001, "distance differs")
			assert(
				rawptr(result.ObjectRef) == want || fraction == 0,
				"a different part was returned",
			)
		} else {
			misses += 1
		}
	}
	assert(hits > 500 && misses > 100 && deep > 500)
	fmt.printf(
		"RAYCAST_FILTER_EQUIVALENCE_PASSED hits=%d misses=%d new=%.2fus old=%.2fus\n",
		hits,
		misses,
		time.duration_microseconds(fast_time) / 4000,
		time.duration_microseconds(reference_time) / 4000,
	)
}
