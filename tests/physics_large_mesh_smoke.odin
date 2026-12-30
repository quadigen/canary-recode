package main

import ffi "../src/engine/bindings"
import classes "../src/engine/classes"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"
import "core:time"

// Resizing a MeshPart with many triangles must not read the mesh file and
// rebuild its collision from scratch for every new size.

MESH :: "/tmp/kine-large-collision-mesh.obj"
RINGS :: 224

write_mesh :: proc() {
	b: strings.Builder
	defer strings.builder_destroy(&b)
	for i in 0 ..< RINGS {
		for j in 0 ..< RINGS {
			a := f64(i) / RINGS * math.TAU
			c := (f64(j) + 0.5) / RINGS * math.PI
			r := 1 - 0.15 * (1 + math.sin(a * 9) * math.sin(c * 11))
			fmt.sbprintf(
				&b,
				"v %.6f %.6f %.6f\n",
				r * math.cos(a) * math.sin(c),
				r * math.cos(c),
				r * math.sin(a) * math.sin(c),
			)
		}
	}
	at :: proc(i, j: int) -> int {return (i % RINGS) * RINGS + j + 1}
	for i in 0 ..< RINGS {
		for j in 0 ..< RINGS - 1 {
			fmt.sbprintf(&b, "f %d %d %d\n", at(i, j), at(i, j + 1), at(i + 1, j))
			fmt.sbprintf(&b, "f %d %d %d\n", at(i + 1, j), at(i, j + 1), at(i + 1, j + 1))
		}
	}
	assert(os.write_entire_file(MESH, b.buf[:]) == nil)
}

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.Run(v, source, "large_mesh_collision")
	assert(ok, err)
}

main :: proc() {
	write_mesh()
	defer os.remove(MESH)
	v := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &v)
	defer {vm.Close(&v); runtime.Environment_Destroy(&env)}
	physics := cast(^services.Physics)services.Ensure_Service(&env.services, "Physics")
	workspace := services.Ensure_Service(&env.services, "Workspace")
	run(
		&v,
		`part = Instance.new("MeshPart", workspace); part.Name = "Big"; part.Anchored = true
part.MeshId = "` +
		MESH +
		`"`,
	)
	part := cast(^classes.Part)classes.Find_First_Child(workspace, "Big")
	keep_file := len(os.args) > 1
	fidelities := []string{"Default", "TriangleMesh", "PreciseConvexDecomposition"}
	slowest: f64
	decomposed := 0
	for pass in 0 ..< 2 {
		for fidelity in fidelities {
			// The precise decomposition takes seconds, so it gets one size less.
			sizes := [][3]f64{{1, 1, 1}, {5, 5, 5}, {40, 3, 12}}
			if pass == 0 {sizes = sizes[:1]}
			run(&v, fmt.tprintf("part.CollisionFidelity = Enum.CollisionFidelity.%s", fidelity))
			for size in sizes {
				run(&v, fmt.tprintf("part.Size = Vector3.new(%f, %f, %f)", size.x, size.y, size.z))
				started := time.tick_now()
				services.Physics_Synchronize(physics, workspace)
				spent := time.duration_milliseconds(time.tick_since(started))
				if pass == 1 {slowest = max(slowest, spent)}
				assert(part != nil && part.part_index >= 0)
				if len(physics.decompositions) > 0 {
					assert(spent < 2000, "the first load waited for the precise decomposition")
					waited := time.tick_now()
					for len(physics.decompositions) > 0 {
						time.sleep(5 * time.Millisecond)
						polled := time.tick_now()
						services.Physics_Synchronize(physics, workspace)
						spent = max(spent, time.duration_milliseconds(time.tick_since(polled)))
						assert(time.duration_seconds(time.tick_since(waited)) < 120)
					}
					decomposed += 1
					fmt.printf(
						"  decomposed in the background: %.0f ms, longest pause %.2f ms\n",
						time.duration_milliseconds(time.tick_since(waited)),
						spent,
					)
				}
				shape := ffi.JPH_BodyInterface_GetShape(
					physics.system.body_interface,
					physics.body_ids[part.part_index],
				)
				low, high: ffi.JPH_Vec3
				ffi.JPH_Shape_GetLocalBounds(shape, &low, &high)
				box := size.x * size.y * size.z
				volume := f64(ffi.JPH_Shape_GetVolume(shape)) / box
				fmt.printf(
					"%s %v: %.2f ms, volume %.4f of its box, extent %.4f %.4f %.4f\n",
					fidelity,
					size,
					spent,
					volume,
					f64(high.x - low.x) / size.x,
					f64(high.y - low.y) / size.y,
					f64(high.z - low.z) / size.z,
				)
				// A sphere with dents: a box would fill its bounds completely.
				if fidelity != "TriangleMesh" {assert(volume > 0.3 && volume < 0.55)}
				assert(abs(f64(high.x - low.x) / size.x - 1) < 0.05)
				assert(abs(f64(high.y - low.y) / size.y - 1) < 0.05)
				assert(abs(f64(high.z - low.z) / size.z - 1) < 0.05)
				run(
					&v,
					`
local params = RaycastParams.new()
local hits = 0
for x = -4, 4 do
	for z = -4, 4 do
		local from = Vector3.new(x / 9 * part.Size.X, part.Size.Y * 2, z / 9 * part.Size.Z)
		local hit = workspace:Raycast(from, Vector3.new(0, -part.Size.Y * 4, 0), params)
		if hit then
			hits += 1
			total = (total or 0) + hit.Position.Y / part.Size.Y
		end
	end
end
-- The corners of its box are empty.
assert(hits > 40 and hits < 75, "hits " .. hits)
print(string.format("  rays: %d hits, mean height %.4f", hits, total / hits)); total = nil
`,
				)
			}
		}
		// Every size after the first must come from what was already read.
		if !keep_file {_ = os.remove(MESH)}
	}
	fmt.printf("slowest resize %.2f ms\n", slowest)
	assert(decomposed == 1, "the precise decomposition did not run in the background")

	write_mesh()
	run(
		&v,
		`
part.CollisionFidelity = Enum.CollisionFidelity.Default
other = Instance.new("MeshPart", workspace)
other.MeshId = part.MeshId .. ""
other.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition
part:Destroy()
`,
	)
	services.physics_clear_mesh_shape_cache(physics)
	for key, base in physics.mesh_base_cache {
		delete(key.mesh_id)
		services.physics_mesh_base_destroy(base)
	}
	clear(&physics.mesh_base_cache)
	services.Physics_Synchronize(physics, workspace)
	services.Physics_Synchronize(physics, workspace)
	assert(len(physics.decompositions) == 1 && physics.decompositions[0].worker != nil)
	time.sleep(300 * time.Millisecond)
	cancelled := time.tick_now()
	services.physics_release_decompositions(physics)
	stop := time.duration_milliseconds(time.tick_since(cancelled))
	fmt.printf("stopping a running decomposition: %.0f ms\n", stop)
	assert(stop < 1500, "closing the game waited for a decomposition")
	assert(keep_file || slowest < 50)
	fmt.println("PHYSICS_LARGE_MESH_SMOKE_PASSED")
}
