package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import jolt "../physics"
import "core:c"
import "core:math"
import "core:math/rand"
import image "vendor:stb/image"

PARTICLE_EMITTER_LIMIT :: 2048
PARTICLE_DEGREES :: f32(math.PI / 180)

Emitter_Particle :: struct {
	position, velocity: datatypes.Vector3,
	age, lifetime:      f32,
	rotation, spin:     f32,
	size_variation:     f32,
	alpha_variation:    f32,
	flipbook_fps:       f32,
	flipbook_offset:    int,
}

particle_emitter_frame :: proc(
	emitter: ^ParticleEmitter,
) -> (
	datatypes.CFrame,
	datatypes.Vector3,
	bool,
) {
	parent := emitter.parent
	if parent == nil || parent.destroyed {return {}, {}, false}
	part := parent
	local_frame := datatypes.CFrame_Identity
	attached := Is_A_Class(parent, &Attachment_Class)
	if attached {
		attachment := cast(^Attachment)parent
		rotation := attachment.orientation
		local_frame = datatypes.CFrame_FromOrientation(
			rotation.x * f64(PARTICLE_DEGREES),
			rotation.y * f64(PARTICLE_DEGREES),
			rotation.z * f64(PARTICLE_DEGREES),
		)
		local_frame = datatypes.CFrame_Add_Vector3(local_frame, attachment.position)
		part = parent.parent
	}
	if part == nil || part.destroyed || !Is_A_Class(part, &Part_Class) {return {}, {}, false}
	for ancestor := part.parent; ancestor != nil; ancestor = ancestor.parent {
		if Is_A(ancestor, "Workspace") {
			body := cast(^Part)part
			if attached {return datatypes.CFrame_Mul_CFrame(body.cframe, local_frame), {}, true}
			return body.cframe, body.size, true
		}
	}
	return {}, {}, false
}

particle_emitter_direction :: proc(
	face: enums.NormalId,
	spread: datatypes.Vector2,
) -> datatypes.Vector3 {
	directions := [enums.NormalId]datatypes.Vector3 {
		.Right  = {1, 0, 0},
		.Left   = {-1, 0, 0},
		.Top    = {0, 1, 0},
		.Bottom = {0, -1, 0},
		.Back   = {0, 0, 1},
		.Front  = {0, 0, -1},
	}
	forward := directions[face]
	reference := datatypes.Vector3_YAxis if forward.y == 0 else datatypes.Vector3_ZAxis
	right := datatypes.Vec3_Cross(reference, forward)
	up := datatypes.Vec3_Cross(forward, right)
	yaw := (rand.float32() - 0.5) * spread.X * PARTICLE_DEGREES
	pitch := (rand.float32() - 0.5) * spread.Y * PARTICLE_DEGREES
	return datatypes.Vec3_Add(
		datatypes.Vec3_Multiply(forward, f64(math.cos(yaw) * math.cos(pitch))),
		datatypes.Vec3_Add(
			datatypes.Vec3_Multiply(right, f64(math.sin(yaw) * math.cos(pitch))),
			datatypes.Vec3_Multiply(up, f64(math.sin(pitch))),
		),
	)
}

particle_emitter_sample :: proc(range: datatypes.NumberRange) -> f32 {
	return range.Min + rand.float32() * (range.Max - range.Min)
}

particle_emitter_emit :: proc(emitter: ^ParticleEmitter, count: int) {
	frame, size, in_world := particle_emitter_frame(emitter)
	if !in_world {return}
	particle_emitter_spawn(emitter, frame, size, count)
}


particle_emitter_shape_sample :: proc(
	emitter: ^ParticleEmitter,
	size: datatypes.Vector3,
) -> (
	datatypes.Vector3,
	datatypes.Vector3,
) {
	if datatypes.Vec3_Magnitude(size) < 0.000001 {return {}, {}}
	half := datatypes.Vec3_Multiply(size, 0.5)
	theta := f64(rand.float32()) * 2 * math.PI
	y := f64(rand.float32()) * 2 - 1
	radial := math.sqrt(max(0.0, 1 - y * y))
	surface := emitter.shape_style == .Surface
	radius := f64(1)
	switch emitter.shape {
	case .Sphere:
		if !surface {radius = math.pow(f64(rand.float32()), 1.0 / 3.0)}
		normal := datatypes.Vector3{radial * math.cos(theta), y, radial * math.sin(theta)}
		return {
				normal.x * half.x * radius,
				normal.y * half.y * radius,
				normal.z * half.z * radius,
			},
			normal
	case .Cylinder, .Disc:
		if !surface {radius = math.sqrt(f64(rand.float32()))}
		normal := datatypes.Vector3{math.cos(theta), 0, math.sin(theta)}
		point := datatypes.Vector3 {
			normal.x * half.x * radius,
			y * half.y,
			normal.z * half.z * radius,
		}
		if emitter.shape == .Disc {point.y = 0}
		return point, normal
	case .Box:
		point := datatypes.Vector3 {
			(f64(rand.float32()) * 2 - 1) * half.x,
			y * half.y,
			(f64(rand.float32()) * 2 - 1) * half.z,
		}
		if surface {
			axis := rand.int_max(3)
			sign := f64(1) if rand.float32() >= 0.5 else f64(-1)
			normal: datatypes.Vector3
			switch axis {
			case 0:
				point.x = half.x * sign; normal.x = sign
			case 1:
				point.y = half.y * sign; normal.y = sign
			case:
				point.z = half.z * sign; normal.z = sign
			}
			return point, normal
		}
		return point, {}
	}
	return {}, {}
}

particle_emitter_spawn :: proc(
	emitter: ^ParticleEmitter,
	frame: datatypes.CFrame,
	size: datatypes.Vector3,
	count: int,
) {
	for _ in 0 ..< min(count, PARTICLE_EMITTER_LIMIT - len(emitter.particles)) {
		lifetime := particle_emitter_sample(emitter.lifetime)
		if lifetime <= 0 {continue}
		local_position, normal := particle_emitter_shape_sample(emitter, size)
		direction := particle_emitter_direction(emitter.emission_direction, emitter.spread_angle)


		if emitter.shape != .Box || emitter.shape_style == .Surface {
			if datatypes.Vec3_Magnitude(normal) > 0.000001 {
				if emitter.shape_in_out == .Inward ||
				   (emitter.shape_in_out == .InAndOut && rand.float32() < 0.5) {
					normal = datatypes.Vec3_Multiply(normal, -1)
				}
				direction = normal
			}
		}
		append(
			&emitter.particles,
			Emitter_Particle {
				position = datatypes.CFrame_PointToWorldSpace(frame, local_position),
				velocity = datatypes.Vec3_Multiply(
					datatypes.CFrame_VectorToWorldSpace(frame, direction),
					f64(particle_emitter_sample(emitter.speed)),
				),
				lifetime = lifetime,
				rotation = particle_emitter_sample(emitter.rotation) * PARTICLE_DEGREES,
				spin = particle_emitter_sample(emitter.rot_speed) * PARTICLE_DEGREES,
				size_variation = rand.float32() * 2 - 1,
				alpha_variation = rand.float32() * 2 - 1,
				flipbook_fps = particle_emitter_sample(emitter.flipbook_framerate),
				flipbook_offset = int(rand.float32() * 64),
			},
		)
	}
	if len(emitter.particles) > 0 {Render_3D_Mark_Dirty()}
}

particle_emitter_turbulence_acceleration :: proc(
	emitter: ^ParticleEmitter,
	position: datatypes.Vector3,
) -> datatypes.Vector3 {
	if emitter.turbulence <= 0 {return {}}
	frequency := f64(emitter.turbulence_frequency)
	time := f64(emitter.simulation_time) * frequency
	field := datatypes.Vector3 {
		math.sin((position.y + position.z * 0.37) * frequency + time) *
		math.cos((position.z - position.x * 0.19) * frequency - time * 0.5),
		math.sin((position.z + position.x * 0.31) * frequency + time * 1.3 + 2.1) *
		math.cos((position.x - position.y * 0.23) * frequency - time * 0.7),
		math.sin((position.x + position.y * 0.29) * frequency + time * 0.7 + 4.2) *
		math.cos((position.y - position.z * 0.17) * frequency - time * 1.1),
	}
	magnitude := datatypes.Vec3_Magnitude(field)
	if !(magnitude > 0.000001) {return {}}
	return datatypes.Vec3_Multiply(field, f64(emitter.turbulence) / magnitude)
}

ParticleEmitter_Step :: proc(
	registry: ^Registry,
	delta_time: f32,
	wind: datatypes.Vector3,
	system: ^jolt.System = nil,
	body_ids: []kineffi.JPH_BodyID = nil,
	exclusions: []kineffi.JPH_BodyID = nil,
	gravity: f32 = 196.2,
) {
	descriptor := Find_Class(registry, "ParticleEmitter")
	if descriptor == nil || !(delta_time > 0) {return}
	dt := min(delta_time, 0.1)
	excluded: [dynamic]kineffi.JPH_BodyID
	defer delete(excluded)
	for id in exclusions {append(&excluded, id)}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		emitter := cast(^ParticleEmitter)object
		if len(emitter.particles) > 0 {
			Render_3D_Mark_Dirty()
			emitter.simulation_time += dt
			if emitter.simulation_time >= 3600 {emitter.simulation_time -= 3600}
			particle_emitter_fluid_step(emitter, dt)
			target := datatypes.Vec3_Multiply(emitter.flow_velocity, f64(emitter.flow_influence))
			if emitter.wind_affects_drag {target = datatypes.Vec3_Add(target, wind)}
			gravity_acceleration := datatypes.Vector3 {
				0,
				-f64(gravity) * f64(emitter.gravity_scale - emitter.buoyancy),
				0,
			}
			retention := math.exp(-emitter.drag * dt)
			sphere: kineffi.JPH_ShapeRef
			if system != nil && system.handle != nil && emitter.collision_enabled {
				_, _, in_world := particle_emitter_frame(emitter)
				if in_world {
					sphere = kineffi.JPH_SphereShape_Create(emitter.collision_radius)
					source := emitter.parent
					if Is_A_Class(source, &Attachment_Class) {source = source.parent}
					if source != nil && Is_A_Class(source, &Part_Class) {
						part := cast(^Part)source
						if part.can_collide &&
						   part.part_index >= 0 &&
						   part.part_index < len(body_ids) {
							id := body_ids[part.part_index]
							if id != kineffi.JPH_BODY_ID_INVALID {append(&excluded, id)}
						}
					}
				}
			}
			survivors := 0
			for current in emitter.particles {
				particle := current
				particle.age += dt
				if particle.age >= particle.lifetime {continue}
				acceleration := datatypes.Vec3_Add(emitter.acceleration, gravity_acceleration)
				if emitter.turbulence > 0 {
					acceleration = datatypes.Vec3_Add(
						acceleration,
						particle_emitter_turbulence_acceleration(emitter, particle.position),
					)
				}
				particle.velocity = datatypes.Vec3_Add(
					particle.velocity,
					datatypes.Vec3_Multiply(acceleration, f64(dt)),
				)
				particle.velocity = datatypes.Vec3_Add(
					target,
					datatypes.Vec3_Multiply(
						datatypes.Vec3_Subtract(particle.velocity, target),
						f64(retention),
					),
				)
				if sphere != nil {
					particle_emitter_collide(emitter, &particle, system, sphere, excluded[:], dt)
				} else {
					particle.position = datatypes.Vec3_Add(
						particle.position,
						datatypes.Vec3_Multiply(particle.velocity, f64(dt)),
					)
				}
				emitter.particles[survivors] = particle
				survivors += 1
			}
			resize(&emitter.particles, survivors)
			if sphere != nil {kineffi.JPH_Shape_Destroy(sphere)}
			resize(&excluded, len(exclusions))
		}
		if !emitter.enabled || emitter.rate <= 0 {continue}
		frame, size, in_world := particle_emitter_frame(emitter)
		if !in_world {continue}
		emitter.emission_credit += emitter.rate * dt
		count := int(emitter.emission_credit)
		emitter.emission_credit -= f32(count)
		if count > 0 {particle_emitter_spawn(emitter, frame, size, count)}
	}
}

particle_emitter_release_texture :: proc(emitter: ^ParticleEmitter, renderer: ^Renderer_Object) {
	if emitter.native_texture != nil &&
	   renderer != nil &&
	   renderer.Filament != nil &&
	   renderer.Filament == emitter.texture_context {
		kineffi.Kine_Filament_DestroyTex(renderer.Filament, emitter.native_texture)
	}
	emitter.native_texture = nil
	emitter.texture_context = nil
}

particle_emitter_load_texture :: proc(emitter: ^ParticleEmitter, renderer: ^Renderer_Object) {
	particle_emitter_release_texture(emitter, renderer)
	emitter.texture_context = renderer.Filament
	when ODIN_OS != .JS {
		width, height, channels: c.int
		pixels: [^]u8
		if data, found := Texture_Resolve_Bytes(emitter.texture); found && len(data) > 0 {
			if len(data) <= int(max(c.int)) {
				pixels = image.load_from_memory(
					raw_data(data),
					c.int(len(data)),
					&width,
					&height,
					&channels,
					4,
				)
			}
		} else {
			path := assetstore.Resolve_C_Path(emitter.texture)
			defer delete(path)
			if path != nil {pixels = image.load(path, &width, &height, &channels, 4)}
		}
		if pixels == nil {
			assetstore.Report_Missing_Asset(emitter.texture, "ParticleEmitter texture")
			return
		}
		defer image.image_free(pixels)
		emitter.native_texture = kineffi.Kine_Filament_CreateTexFromPixels(
			renderer.Filament,
			i32(width),
			i32(height),
			i32(width) * 4,
			pixels,
		)
	}
}

particle_emitter_grid :: proc(layout: enums.ParticleFlipbookLayout) -> int {
	#partial switch layout {
	case .Grid2x2:
		return 2
	case .Grid4x4:
		return 4
	case .Grid8x8:
		return 8
	}
	return 1
}

particle_emitter_flipbook_frame :: proc(
	emitter: ^ParticleEmitter,
	particle: Emitter_Particle,
	frames: int,
) -> int {
	step := int(particle.age * particle.flipbook_fps)
	switch emitter.flipbook_mode {
	case .Loop:
		return step % frames
	case .OneShot:
		return min(int(particle.age / particle.lifetime * f32(frames)), frames - 1)
	case .PingPong:
		period := (frames - 1) * 2
		position := step % period
		return min(position, period - position)
	case .Random:
		return (particle.flipbook_offset + step * 17) % frames
	}
	return 0
}

particle_emitter_channel :: proc(value: f32) -> u8 {
	if math.is_nan(value) {return 0}
	return u8(clamp(value, 0, 1) * 255 + 0.5)
}

ParticleEmitter_Uses_3D_Meshes :: proc(registry: ^Registry) -> bool {
	if registry == nil {return false}
	descriptor := Find_Class(registry, "ParticleEmitter")
	if descriptor == nil {return false}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		emitter := cast(^ParticleEmitter)object
		if emitter.is_3d && len(emitter.particles) > 0 {return true}
	}
	return false
}

ParticleEmitter_Render :: proc(
	registry: ^Registry,
	renderer: ^Renderer_Object,
	mesh_3d: ^kineffi.KineFilamentMesh,
) {
	if renderer == nil || renderer.Filament == nil || !renderer.HasWorldToView {return}
	descriptor := Find_Class(registry, "ParticleEmitter")
	if descriptor == nil {return}
	view := renderer.WorldToView
	right := datatypes.Vector3{f64(view[3]), f64(view[4]), f64(view[5])}
	up := datatypes.Vector3{f64(view[6]), f64(view[7]), f64(view[8])}
	back := datatypes.Vector3{f64(view[9]), f64(view[10]), f64(view[11])}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		emitter := cast(^ParticleEmitter)object
		if len(emitter.particles) == 0 {continue}
		_, _, in_world := particle_emitter_frame(emitter)
		if !in_world {continue}
		if emitter.texture != "" && emitter.texture_context != renderer.Filament {
			particle_emitter_load_texture(emitter, renderer)
		}
		if emitter.texture != "" && emitter.native_texture == nil {continue}

		grid := particle_emitter_grid(emitter.flipbook_layout)
		clear(&emitter.draw_items)
		clear(&emitter.mesh_draw_items)
		for particle in emitter.particles {
			age := particle.age / particle.lifetime
			size, size_envelope := datatypes.NumberSequence_At(emitter.size, age)
			size += size_envelope * particle.size_variation
			transparency, alpha_envelope := datatypes.NumberSequence_At(emitter.transparency, age)
			alpha := particle_emitter_channel(
				1 - transparency - alpha_envelope * particle.alpha_variation,
			)
			if !(size > 0) || math.is_inf(size) || alpha == 0 {continue}
			tint := datatypes.ColorSequence_At(emitter.color, age)
			if emitter.is_3d && mesh_3d != nil {
				position := datatypes.Vec3_Add(
					particle.position,
					datatypes.Vec3_Multiply(back, f64(emitter.z_offset)),
				)
				scale := f32(size * 0.5)
				append(
					&emitter.mesh_draw_items,
					kineffi.KineFilamentDrawItem {
						mesh = mesh_3d,
						tex = emitter.native_texture,
						transform = {
							scale,
							0,
							0,
							f32(position.x),
							0,
							scale,
							0,
							f32(position.y),
							0,
							0,
							scale,
							f32(position.z),
							0,
							0,
							0,
							1,
						},
						r = f32(particle_emitter_channel(tint.R * emitter.brightness)) / 255,
						g = f32(particle_emitter_channel(tint.G * emitter.brightness)) / 255,
						b = f32(particle_emitter_channel(tint.B * emitter.brightness)) / 255,
						param1 = 1,
						param2 = 1,
						transmission = f32(alpha) / 255,
						materialKind = kineffi.KINE_MAT_PARTICLE,
						flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
						worldPosition = {position.x, position.y, position.z},
					},
				)
				continue
			}
			billboard_right, billboard_up, billboard_back := right, up, back
			switch emitter.orientation {
			case .FacingCamera:
			case .FacingCameraWorldUp:
				horizontal := datatypes.Vector3{back.x, 0, back.z}
				if datatypes.Vec3_Magnitude(horizontal) > 0.000001 {
					billboard_back = datatypes.Vec3_Unit(horizontal)
					billboard_up = datatypes.Vector3_YAxis
					billboard_right = datatypes.Vec3_Unit(
						datatypes.Vec3_Cross(billboard_up, billboard_back),
					)
				}
			case .VelocityParallel, .VelocityPerpendicular:
				projected := datatypes.Vec3_Subtract(
					particle.velocity,
					datatypes.Vec3_Multiply(back, datatypes.Vec3_Dot(particle.velocity, back)),
				)
				if datatypes.Vec3_Magnitude(projected) > 0.000001 {
					billboard_up = datatypes.Vec3_Unit(projected)
					billboard_right = datatypes.Vec3_Unit(datatypes.Vec3_Cross(billboard_up, back))
					if emitter.orientation == .VelocityPerpendicular {
						billboard_right, billboard_up =
							billboard_up, datatypes.Vec3_Multiply(billboard_right, -1)
					}
				}
			}
			angle := particle.rotation + particle.spin * particle.age
			sin, cos := math.sin(angle) * size, math.cos(angle) * size
			x_axis := datatypes.Vec3_Add(
				datatypes.Vec3_Multiply(billboard_right, f64(cos)),
				datatypes.Vec3_Multiply(billboard_up, f64(sin)),
			)
			y_axis := datatypes.Vec3_Add(
				datatypes.Vec3_Multiply(billboard_right, f64(-sin)),
				datatypes.Vec3_Multiply(billboard_up, f64(cos)),
			)
			position := datatypes.Vec3_Add(
				particle.position,
				datatypes.Vec3_Multiply(back, f64(emitter.z_offset)),
			)
			item := kineffi.KineFilamentParticleItem {
				worldPosition = {position.x, position.y, position.z},
				transform     = {
					f32(x_axis.x),
					f32(y_axis.x),
					f32(billboard_back.x),
					0,
					f32(x_axis.y),
					f32(y_axis.y),
					f32(billboard_back.y),
					0,
					f32(x_axis.z),
					f32(y_axis.z),
					f32(billboard_back.z),
					0,
					0,
					0,
					0,
					1,
				},
				r             = particle_emitter_channel(tint.R * emitter.brightness),
				g             = particle_emitter_channel(tint.G * emitter.brightness),
				b             = particle_emitter_channel(tint.B * emitter.brightness),
				a             = alpha,
			}
			if grid == 1 {
				append(&emitter.draw_items, item)
			} else {
				frame := particle_emitter_flipbook_frame(emitter, particle, grid * grid)
				scale := 1 / f32(grid)
				kineffi.Kine_Filament_DrawParticles(
					renderer.Filament,
					emitter.native_texture,
					&item,
					1,
					scale,
					scale,
					f32(frame % grid) * scale,
					f32(frame / grid) * scale,
					false,
					false,
				)
			}
		}
		if len(emitter.draw_items) > 0 {
			kineffi.Kine_Filament_DrawParticles(
				renderer.Filament,
				emitter.native_texture,
				raw_data(emitter.draw_items),
				u32(len(emitter.draw_items)),
				1,
				1,
				0,
				0,
				false,
				false,
			)
		}
		if len(emitter.mesh_draw_items) > 0 {
			kineffi.Kine_Filament_DrawMeshList(
				renderer.Filament,
				raw_data(emitter.mesh_draw_items),
				u32(len(emitter.mesh_draw_items)),
			)
		}
	}
}
