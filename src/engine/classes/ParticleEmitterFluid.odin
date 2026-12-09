package classes

import datatypes "../datatypes"
import "core:math"

PARTICLE_FLUID_GRID_BUCKETS :: 4096

Particle_Fluid_Cell :: struct {
	x, y, z: i32,
}

Particle_Fluid_Node :: struct {
	cell:           Particle_Fluid_Cell,
	particle_index: int,
	next:           int,
}

particle_fluid_cell :: proc(
	position: datatypes.Vector3,
	inverse_radius: f64,
) -> Particle_Fluid_Cell {
	return {
		i32(math.floor(position.x * inverse_radius)),
		i32(math.floor(position.y * inverse_radius)),
		i32(math.floor(position.z * inverse_radius)),
	}
}

particle_fluid_hash :: proc(cell: Particle_Fluid_Cell) -> int {
	value := u32(cell.x) * 73856093 + u32(cell.y) * 19349663 + u32(cell.z) * 83492791
	return int(value % PARTICLE_FLUID_GRID_BUCKETS)
}

// Applies a local particle-fluid approximation. The uniform grid keeps the
// neighbor search close to O(n) for evenly distributed particles.
particle_emitter_fluid_step :: proc(emitter: ^ParticleEmitter, delta_time: f32) {
	if emitter == nil ||
	   !emitter.fluid_enabled ||
	   len(emitter.particles) < 2 ||
	   !(delta_time > 0) ||
	   (emitter.fluid_pressure <= 0 &&
			   emitter.fluid_viscosity <= 0 &&
			   emitter.fluid_cohesion <= 0) {
		return
	}

	radius := f64(max(emitter.fluid_radius, 0.01))
	radius_squared := radius * radius
	inverse_radius := 1 / radius
	heads: [PARTICLE_FLUID_GRID_BUCKETS]int
	for index in 0 ..< PARTICLE_FLUID_GRID_BUCKETS {
		heads[index] = -1
	}

	nodes: [dynamic]Particle_Fluid_Node
	defer delete(nodes)
	forces: [dynamic]datatypes.Vector3
	defer delete(forces)
	for _ in emitter.particles {
		append(&forces, datatypes.Vector3{})
	}

	for particle, index in emitter.particles {
		if particle.age + delta_time >= particle.lifetime {continue}
		cell := particle_fluid_cell(particle.position, inverse_radius)
		bucket := particle_fluid_hash(cell)
		append(
			&nodes,
			Particle_Fluid_Node{cell = cell, particle_index = index, next = heads[bucket]},
		)
		heads[bucket] = len(nodes) - 1
	}

	for particle, index in emitter.particles {
		if particle.age + delta_time >= particle.lifetime {continue}
		cell := particle_fluid_cell(particle.position, inverse_radius)
		force: datatypes.Vector3

		for dz in -1 ..< 2 {
			for dy in -1 ..< 2 {
				for dx in -1 ..< 2 {
					neighbor_cell := Particle_Fluid_Cell {
						cell.x + i32(dx),
						cell.y + i32(dy),
						cell.z + i32(dz),
					}
					bucket := particle_fluid_hash(neighbor_cell)
					node_index := heads[bucket]
					for node_index >= 0 {
						node := nodes[node_index]
						if node.cell.x == neighbor_cell.x &&
						   node.cell.y == neighbor_cell.y &&
						   node.cell.z == neighbor_cell.z &&
						   node.particle_index != index {
							neighbor := emitter.particles[node.particle_index]
							delta := datatypes.Vec3_Subtract(particle.position, neighbor.position)
							distance_squared := datatypes.Vec3_Dot(delta, delta)
							if distance_squared > 0.000000000001 &&
							   distance_squared < radius_squared {
								distance := math.sqrt(distance_squared)
								direction := datatypes.Vec3_Multiply(delta, 1 / distance)
								weight := 1 - distance / radius
								pressure := f64(emitter.fluid_pressure) * weight * weight
								cohesion := f64(emitter.fluid_cohesion) * weight
								viscosity := f64(emitter.fluid_viscosity) * weight
								force = datatypes.Vec3_Add(
									force,
									datatypes.Vec3_Multiply(direction, pressure - cohesion),
								)
								force = datatypes.Vec3_Add(
									force,
									datatypes.Vec3_Multiply(
										datatypes.Vec3_Subtract(
											neighbor.velocity,
											particle.velocity,
										),
										viscosity,
									),
								)
							}
						}
						node_index = node.next
					}
				}
			}
		}
		forces[index] = force
	}

	for force, index in forces {
		if datatypes.Vec3_Magnitude(force) > 0 {
			emitter.particles[index].velocity = datatypes.Vec3_Add(
				emitter.particles[index].velocity,
				datatypes.Vec3_Multiply(force, f64(delta_time)),
			)
		}
	}
}
