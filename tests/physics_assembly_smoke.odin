package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math/linalg"

World :: struct {
	env:     engine_runtime.Environment,
	state:   vm.VM,
	physics: ^services.Physics,
}

run :: proc(w: ^World, source: string) {
	ok, err := vm.Run(&w.state, source, "physics_assembly_smoke")
	assert(ok, err)
}

step :: proc(w: ^World, frames: int) {
	for _ in 0 ..< frames {services.Physics_Step(w.physics, 1.0 / 60.0)}
}

open :: proc(source: string) -> ^World {
	w := new(World)
	w.state = vm.New()
	engine_runtime.Environment_Init(&w.env, &w.state)
	run(
		w,
		`
workspace.FallHeightEnabled = false
function part(name, size, position, density)
    local p = Instance.new("Part")
    p.Name = name; p.Size = size; p.CFrame = CFrame.new(position); p.Anchored = false
    p.CustomPhysicalProperties = PhysicalProperties.new(density or 1, 0.3, 0, 1, 1)
    if floating then p.Gravity = Vector3.new(0, 0, 0) end
    p.Parent = workspace
    return p
end
function weld(a, b)
    local w = Instance.new("WeldConstraint")
    w.Part0 = a; w.Part1 = b; w.Parent = a
    return w
end
function floor() part("Floor", Vector3.new(400, 2, 400), Vector3.new(0, -1, 0)).Anchored = true end
`,
	)
	w.physics = cast(^services.Physics)services.Ensure_Service(&w.env.services, "Physics")
	run(w, source)
	return w
}

close :: proc(w: ^World) {
	vm.Close(&w.state)
	engine_runtime.Environment_Destroy(&w.env)
	free(w)
}

position :: proc(w: ^World, name: string) -> [3]f64 {
	for body in w.physics.bodies {
		if body.object.name == name {
			frame := (cast(^classes.Part)body.object).cframe
			return {frame.x, frame.y, frame.z}
		}
	}
	panic("part not found")
}

motion :: proc(w: ^World) -> (center, momentum: [3]f64) {
	interface := w.physics.system.body_interface
	total := 0.0
	for body in w.physics.bodies {
		if body.anchored {continue}
		mass := 1 / f64(k.JPH_MotionProperties_GetInverseMass(body.motion_properties))
		at: k.JPH_RVec3
		velocity: k.JPH_Vec3
		k.JPH_BodyInterface_GetCenterOfMassPosition(interface, body.body_id, &at)
		k.JPH_BodyInterface_GetLinearVelocity(interface, body.body_id, &velocity)
		center += mass * [3]f64{at.x, at.y, at.z}
		momentum += mass * [3]f64{f64(velocity.x), f64(velocity.y), f64(velocity.z)}
		total += mass
	}
	return center / total, momentum
}

awake :: proc(w: ^World) -> int {return services.Physics_Get_Num_Awake_Parts(w.physics)}

free_motion :: proc() {
	w := open(
		`floating = true
a = part("A", Vector3.new(6, 1, 1), Vector3.new(0, 50, 0))
b = part("B", Vector3.new(1, 3, 1), Vector3.new(1, 52, 0))
c = part("C", Vector3.new(1, 1, 2), Vector3.new(-2, 50, 1.5))`,
	)
	defer close(w)
	step(w, 1)
	run(w, `weld(a, b); weld(b, c); a.AssemblyAngularVelocity = Vector3.new(0.2, 6, 0.1)`)
	step(w, 1)
	run(w, `a.AssemblyLinearVelocity = Vector3.new(0, 0, 0)`)
	before, _ := motion(w)
	step(w, 360)
	after, _ := motion(w)
	fmt.println("tumble drift:", linalg.length(after - before))
	assert(linalg.length(after - before) < 0.01, "a spinning assembly must stay around its center")
	run(
		w,
		`assert(math.abs(a.AssemblyAngularVelocity.Y) > 2, "the spin given while welding was lost")
c.AssemblyLinearVelocity = Vector3.new(0, 20, 0)
assert(math.abs(a.AssemblyLinearVelocity.Y - 20) < 0.01, "velocity must apply to the whole assembly")`,
	)
}

impact :: proc() {
	w := open(
		`floating = true
a = part("A", Vector3.new(4, 1, 1), Vector3.new(0, 50, 0))
b = part("B", Vector3.new(1, 4, 1), Vector3.new(4, 51, 0))
c = part("C", Vector3.new(1, 1, 3), Vector3.new(4, 53, 3))
weld(a, b); weld(b, c)
shot = part("Shot", Vector3.new(1, 1, 1), Vector3.new(4, 53, 20), 2)`,
	)
	defer close(w)
	step(w, 1)
	run(w, `shot.AssemblyLinearVelocity = Vector3.new(0, 0, -40)`)
	step(w, 60)
	_, momentum := motion(w)
	fmt.println("impact momentum:", momentum)
	assert(
		abs(momentum.x) < 0.1 && abs(momentum.y) < 0.1 && abs(momentum.z + 76) < 1,
		"an impact must conserve momentum",
	)
	assert(position(w, "A").z < -0.5, "an impact on one part must move the whole assembly")
}

anchored :: proc() {
	w := open(
		`previous = part("Root", Vector3.new(2, 1, 1), Vector3.new(0, 20, 0)); previous.Anchored = true
root = previous
for i = 1, 12 do
    local p = part("P" .. i, Vector3.new(2, 1, 1), Vector3.new(i * 2, 20, 0))
    last = weld(previous, p); previous = p
end
load = part("Load", Vector3.new(3, 3, 3), Vector3.new(24, 22.1, 0), 5)`,
	)
	defer close(w)
	step(w, 240)
	fmt.println("beam load:", position(w, "Load").y, "awake:", awake(w))
	assert(abs(position(w, "Load").y - 22) < 0.1, "a beam welded to an anchored part must carry a load")
	assert(awake(w) == 0, "an anchored assembly must not keep the load awake")
	run(w, `load:Destroy(); root.CFrame = CFrame.new(0, 30, 0) * CFrame.Angles(0, math.pi / 2, 0)`)
	step(w, 2)
	moved := position(w, "P12")
	assert(
		linalg.length(moved - [3]f64{0, 30, -24}) < 0.01,
		"parts must follow the anchored part they are welded to",
	)
	run(w, `last:Destroy()`)
	step(w, 60)
	assert(position(w, "P12").y < 20, "a part must fall once its weld is gone")
	assert(abs(position(w, "P11").y - 30) < 0.01, "the rest of the assembly must stay")
}

standing :: proc() {
	sources := [?]string {
		`floor(); local previous
for i = 0, 99 do
    local p = part("P" .. i, Vector3.new(1, 1, 1), Vector3.new(i % 10, 0.5 + math.floor(i / 10), 0))
    if previous then weld(previous, p) end
    previous = p
end`,
		`floor(); local hub
for i = 0, 99 do
    local p = part("P" .. i, Vector3.new(1, 1, 1), Vector3.new(i % 10, 0.5 + math.floor(i / 10), 0))
    if hub then weld(hub, p) else hub = p end
end`,
	}
	for source in sources {
		w := open(source)
		defer close(w)
		step(w, 180)
		bottom, top := position(w, "P0").y, position(w, "P99").y
		fmt.println("wall:", bottom, top, "awake:", awake(w))
		assert(abs(bottom - 0.5) < 0.05 && abs(top - 9.5) < 0.05, "a welded wall must stand")
		assert(awake(w) == 0, "a standing assembly must fall asleep")
	}

	w := open(
		`floor()
top = part("Top", Vector3.new(12, 4, 12), Vector3.new(0, 14, 0), 4)
for x = -1, 1, 2 do for z = -1, 1, 2 do
    weld(top, part("Leg", Vector3.new(0.4, 4, 0.4), Vector3.new(x * 5.5, 10, z * 5.5), 0.5))
end end`,
	)
	defer close(w)
	step(w, 240)
	fmt.println("table:", position(w, "Leg").y, position(w, "Top").y, "awake:", awake(w))
	assert(abs(position(w, "Leg").y - 2) < 0.05, "thin legs must carry a heavy top")
	assert(awake(w) == 0, "a table at rest must fall asleep")
}

moved_by_script :: proc() {
	w := open(
		`floating = true
a = part("A", Vector3.new(4, 1, 1), Vector3.new(0, 50, 0))
b = part("B", Vector3.new(1, 1, 1), Vector3.new(3, 50, 0))
weld(a, b)`,
	)
	defer close(w)
	step(w, 1)
	run(w, `a.AssemblyLinearVelocity = Vector3.new(0, 20, 0); b.CFrame = CFrame.new(103, 50, 0)`)
	step(w, 60)
	at := position(w, "A")
	fmt.println("moved:", at)
	assert(abs(at.x - 100) < 0.05, "moving one part must move its assembly")
	assert(abs(at.y - 69.5) < 0.6, "moving an assembly must keep its velocity")
	assert(abs(at.z) < 0.05)
}

main :: proc() {
	free_motion()
	impact()
	anchored()
	standing()
	moved_by_script()
	fmt.println("PHYSICS_ASSEMBLY_SMOKE_PASSED")
}
