package services
// wire:service

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import platform "../platform"
import renderer "../renderer"
import vm "../vm"
import "core:math"
import "core:slice"
import box2d "vendor:box2d"

Workspace2D_Class := classes.Class_Info {
	name   = "Workspace2D",
	parent = &Service_Class,
}


WORLD2D_PIXELS_PER_METER :: classes.Query2D_PIXELS_PER_METER
WORLD2D_STEP :: f32(1.0 / 60.0)


WORLD2D_MAX_POSITION_PIXELS :: f32(10_000_000)
WORLD2D_MAX_SIZE_PIXELS :: f32(100_000)
WORLD2D_MAX_SPEED_PIXELS :: f32(1_000_000)
WORLD2D_MAX_ANGULAR_SPEED_DEGREES :: f32(100_000)
WORLD2D_MAX_MATERIAL_VALUE :: f32(100_000)
World2D_Body :: struct {
	id:           box2d.BodyId,
	shape:        box2d.ShapeId,
	filter:       box2d.Filter,
	weld:         box2d.JointId,
	weld_root:    box2d.BodyId,
	group_index:  i32,
	center, size: [2]f32,
	angle:        f32,
	epoch:        u64,
}
World2D_Joint :: struct {
	id:             box2d.JointId,
	revision:       u64,
	body_a, body_b: box2d.BodyId,
	epoch:          u64,
}
Workspace2D :: struct {
	using service:  Service,
	joints:         map[^classes.Constraint2D]World2D_Joint,
	constraints:    [dynamic]^classes.Constraint2D,
	movers:         [dynamic]World2D_Mover,
	group_masks:    [classes.PHYSICS2D_GROUP_COUNT]u64,
	assembly_epoch: u64,
	welds_active:   bool,
	current_camera: ^classes.Object,
	touch_scratch:  [dynamic]^classes.Part2D,
	body_map:       map[^classes.Part2D]World2D_Body,
	parts:          [dynamic]^classes.Part2D,
	part_groups:    [dynamic]i32,
	group_roots:    [dynamic]^classes.Part2D,
	groups:         [dynamic]^classes.RigidBody2D,
	stale:          [dynamic]^classes.Part2D,
	world:          box2d.WorldId,
	gravity:        [2]f32,
	accumulator:    f32,
	epoch:          u64,
	width, height:  i32,
	bounds_enabled: bool,
	bounds_body:    box2d.BodyId,
	bounds_size:    [2]i32,
}

Workspace2D_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(Workspace2D)
	service.service = Service_Init(&Workspace2D_Class, "Workspace2D", data_model)
	service.gravity = {0, 130}
	service.width, service.height = 1280, 720
	service.bounds_enabled = true
	service.body_map = make(map[^classes.Part2D]World2D_Body)
	for &mask in service.group_masks {mask = classes.PHYSICS2D_ALL_GROUPS}
	classes.Physics2D_Track_References(&service.object, workspace2d_clear_reference)
	workspace2d_active = service
	classes.part2d_touching_query = workspace2d_touching_query
	return &service.object
}

workspace2d_ensure_world :: proc(ws: ^Workspace2D) {
	if box2d.World_IsValid(ws.world) {return}
	def := box2d.DefaultWorldDef()
	def.gravity = ws.gravity / WORLD2D_PIXELS_PER_METER
	def.enableSleep = true
	ws.world = box2d.CreateWorld(def)
}

workspace2d_clear_reference :: proc(holder, target: ^classes.Object) {
	ws := cast(^Workspace2D)holder
	if ws.current_camera == target {ws.current_camera = nil}
}

workspace2d_release_joint :: proc(owner: rawptr, c: ^classes.Constraint2D) {
	ws := cast(^Workspace2D)owner
	if joint, found := ws.joints[c]; found {
		if box2d.Joint_IsValid(joint.id) {box2d.DestroyJoint(joint.id)}
		delete_key(&ws.joints, c)
	}
	c.joint_owner, c.joint_release = nil, nil
	c.active = false
}

workspace2d_release :: proc(owner: rawptr, part: ^classes.Part2D) {
	ws := cast(^Workspace2D)owner
	if body, found := ws.body_map[part]; found {
		if box2d.Body_IsValid(body.id) {box2d.DestroyBody(body.id)}
		delete_key(&ws.body_map, part)
	}
	part.physics_owner = nil
	part.physics_release = nil
}

Workspace2D_Clear :: proc(ws: ^Workspace2D) {
	if ws == nil {return}
	for part in ws.body_map {
		part.physics_owner = nil
		part.physics_release = nil
	}
	for c in ws.joints {
		c.joint_owner, c.joint_release = nil, nil
		c.active = false
	}
	clear(&ws.joints)
	clear(&ws.constraints)
	clear(&ws.movers)
	ws.assembly_epoch += 1
	ws.welds_active = false
	clear(&ws.body_map)
	clear(&ws.parts)
	clear(&ws.part_groups)
	clear(&ws.group_roots)
	clear(&ws.groups)
	clear(&ws.stale)
	if box2d.World_IsValid(ws.world) {box2d.DestroyWorld(ws.world)}
	ws.world = {}
	ws.bounds_body = {}
	ws.accumulator = 0
}

workspace2d_collect :: proc(
	ws: ^Workspace2D,
	parent: ^classes.Object,
	dt: f32,
	group_index: i32 = 0,
) {
	for child in parent.children {
		if child == nil || child.destroyed {continue}
		traits := classes.World2D_Object_Traits(child)
		if .Screen in traits {continue}
		if .World in traits && !(cast(^classes.World2D)child).enabled {continue}
		if .Trigger in traits {classes.Query2D_Set_World(child, ws.world, ws.width, ws.height)}
		if .Sprite in traits {classes.Sprite2D_Update(child, dt)}
		group := group_index

		if .Rigid_Body in traits {
			append(&ws.groups, cast(^classes.RigidBody2D)child)
			append(&ws.group_roots, nil)
			group = -i32(len(ws.group_roots))
		}
		if .Constraint in traits {append(&ws.constraints, cast(^classes.Constraint2D)child)}
		if .Part in traits {
			append(&ws.parts, cast(^classes.Part2D)child)
			append(&ws.part_groups, 0 if .Character in traits else group)
		}
		if len(child.children) > 0 {workspace2d_collect(ws, child, dt, group)}
	}
}

world2d_finite :: proc(n: f32) -> bool {
	return !math.is_nan(n) && !math.is_inf(n)
}

world2d_bounded :: proc(value, max_abs: f32) -> bool {
	return world2d_finite(value) && abs(value) <= max_abs
}

workspace2d_shape :: proc(ws: ^Workspace2D, part: ^classes.Part2D, body: ^World2D_Body) {
	def := box2d.DefaultShapeDef()
	def.density = part.density
	def.material.friction = part.friction
	def.material.restitution = part.elasticity
	def.filter = workspace2d_part_filter(ws, part, body.group_index)
	body.filter = def.filter
	def.userData = part
	if part.is_ball {
		circle := box2d.Circle {
			radius = min(body.size[0], body.size[1]) / (2 * WORLD2D_PIXELS_PER_METER),
		}
		body.shape = box2d.CreateCircleShape(body.id, def, circle)
	} else {
		polygon := box2d.MakeBox(
			body.size[0] / (2 * WORLD2D_PIXELS_PER_METER),
			body.size[1] / (2 * WORLD2D_PIXELS_PER_METER),
		)
		body.shape = box2d.CreatePolygonShape(body.id, def, polygon)
	}
	part.shape_dirty = false
}

workspace2d_sync :: proc(
	ws: ^Workspace2D,
	part: ^classes.Part2D,
	ctx: ^classes.Class_Step_Context,
	group_index: i32,
) -> bool {
	center, size, angle := classes.Part2D_Resolve_Transform(part, ctx)
	if !world2d_bounded(center[0], WORLD2D_MAX_POSITION_PIXELS) ||
	   !world2d_bounded(center[1], WORLD2D_MAX_POSITION_PIXELS) ||
	   !world2d_bounded(size[0], WORLD2D_MAX_SIZE_PIXELS) ||
	   !world2d_bounded(size[1], WORLD2D_MAX_SIZE_PIXELS) ||
	   !world2d_bounded(angle, f32(1_000_000)) ||
	   min(size[0], size[1]) < 0.1 ||
	   !world2d_bounded(part.density, WORLD2D_MAX_MATERIAL_VALUE) ||
	   !world2d_bounded(part.friction, WORLD2D_MAX_MATERIAL_VALUE) ||
	   !world2d_bounded(part.elasticity, f32(1)) ||
	   !world2d_bounded(part.velocity[0], WORLD2D_MAX_SPEED_PIXELS) ||
	   !world2d_bounded(part.velocity[1], WORLD2D_MAX_SPEED_PIXELS) ||
	   !world2d_bounded(part.angular_velocity, WORLD2D_MAX_ANGULAR_SPEED_DEGREES) {
		if part.physics_owner == ws {workspace2d_release(ws, part)}
		return false
	}
	part.absolute_position = {center[0] - size[0] * 0.5, center[1] - size[1] * 0.5}
	part.absolute_size = {size[0], size[1]}
	character := classes.Is_A_Class(&part.object, &classes.CharacterController2D_Class)
	kinematic := character
	body_type :=
		box2d.BodyType.staticBody if part.anchored else (box2d.BodyType.kinematicBody if kinematic else box2d.BodyType.dynamicBody)
	body := &ws.body_map[part]
	if body == nil {
		if part.physics_owner != nil &&
		   part.physics_release != nil {part.physics_release(part.physics_owner, part)}
		def := box2d.DefaultBodyDef()
		def.type = body_type
		def.position = center / WORLD2D_PIXELS_PER_METER
		def.rotation = box2d.MakeRot(angle * (math.PI / 180))
		if !character {
			def.linearVelocity = part.velocity / WORLD2D_PIXELS_PER_METER
			def.angularVelocity = part.angular_velocity * (math.PI / 180)
		}
		created := World2D_Body {
			id          = box2d.CreateBody(ws.world, def),
			center      = center,
			size        = size,
			angle       = angle,
			group_index = group_index,
		}
		workspace2d_shape(ws, part, &created)
		ws.body_map[part] = created
		body = &ws.body_map[part]
		part.physics_owner = ws
		part.physics_release = workspace2d_release
		if character {(cast(^classes.CharacterController2D)part).move_and_slide = workspace2d_character_move}
	} else {
		if box2d.Body_GetType(body.id) != body_type {
			box2d.Body_SetType(body.id, body_type)
		}
		if body.group_index != group_index {
			body.group_index = group_index
			part.shape_dirty = true
		}
		if body.size != size || part.shape_dirty {
			box2d.DestroyShape(body.shape, true)
			body.size = size
			workspace2d_shape(ws, part, body)
		} else if filter := workspace2d_part_filter(ws, part, body.group_index);
		   filter != body.filter {
			box2d.Shape_SetFilter(body.shape, filter)
			body.filter = filter
		}
		part.filter_dirty = false

		if abs(center[0] - body.center[0]) > 0.001 ||
		   abs(center[1] - body.center[1]) > 0.001 ||
		   abs(angle - body.angle) > 0.001 {
			box2d.Body_SetTransform(
				body.id,
				center / WORLD2D_PIXELS_PER_METER,
				box2d.MakeRot(angle * (math.PI / 180)),
			)
			if !part.anchored {box2d.Body_SetAwake(body.id, true)}
		}
	}
	if !part.anchored && !character {
		if part.velocity_dirty {box2d.Body_SetLinearVelocity(body.id, part.velocity / WORLD2D_PIXELS_PER_METER)}
		if part.angular_dirty {box2d.Body_SetAngularVelocity(body.id, part.angular_velocity * (math.PI / 180))}
		part.velocity_dirty, part.angular_dirty = false, false
	}
	body.center, body.angle, body.epoch = center, angle, ws.epoch
	return true
}

workspace2d_sync_welds :: proc(ws: ^Workspace2D) {
	if len(ws.group_roots) == 0 && !ws.welds_active {return}
	ws.welds_active = len(ws.group_roots) > 0

	for part, i in ws.parts {
		group := ws.part_groups[i]
		if group == 0 || part not_in ws.body_map {continue}
		index := int(-group - 1)
		root := ws.group_roots[index]
		if root == nil || (part.anchored && !root.anchored) {ws.group_roots[index] = part}
	}
	for part, i in ws.parts {
		body, found := ws.body_map[part]
		if !found {continue}
		group := ws.part_groups[i]
		root: ^classes.Part2D
		if group < 0 {root = ws.group_roots[int(-group - 1)]}
		root_id: box2d.BodyId
		if root != nil &&
		   root != part &&
		   !(root.anchored && part.anchored) {root_id = ws.body_map[root].id}
		if body.weld_root != root_id ||
		   (box2d.Body_IsValid(root_id) && !box2d.Joint_IsValid(body.weld)) {
			if box2d.Joint_IsValid(body.weld) {box2d.DestroyJoint(body.weld)}
			body.weld = {}
			body.weld_root = root_id
			if box2d.Body_IsValid(root_id) {
				def := box2d.DefaultWeldJointDef()
				def.bodyIdA, def.bodyIdB = root_id, body.id
				root_xf := box2d.Body_GetTransform(root_id)
				part_xf := box2d.Body_GetTransform(body.id)
				def.localFrameA = box2d.InvMulTransforms(root_xf, part_xf)
				def.localFrameB = box2d.Transform_identity
				def.collideConnected = false
				body.weld = box2d.CreateWeldJoint(ws.world, def)
			}
			ws.body_map[part] = body
		}
	}
}

Workspace2D_Step :: proc(
	ws: ^Workspace2D,
	workspace: ^Workspace,
	delta_time: f32,
	L: ^vm.State = nil,
) {
	if ws == nil || workspace == nil {return}
	workspace2d_ensure_world(ws)
	workspace2d_refresh_groups(ws)
	if ws.data_model != nil && ws.data_model.registry != nil {
		r := ws.data_model.registry.classes.renderer
		width, height := renderer.viewport_size(r)
		if width > 0 && height > 0 {
			if !r.ViewportRect_Host {
				width -= i32(platform.UI_Safe_Left + platform.UI_Safe_Right)
				height -= i32(platform.UI_Safe_Top + platform.UI_Safe_Bottom)
			}
			scale := max(platform.UI_Scale, 0.01)
			ws.width, ws.height = max(i32(f32(width) / scale), 1), max(i32(f32(height) / scale), 1)
		}
	}
	workspace2d_sync_bounds(ws)
	ws.epoch += 1
	clear(&ws.parts)
	clear(&ws.part_groups)
	clear(&ws.group_roots)
	clear(&ws.groups)
	clear(&ws.constraints)
	workspace2d_collect(ws, &workspace.object, delta_time)
	workspace2d_collect(ws, &ws.object, delta_time)
	ctx := classes.Class_Step_Context {
		viewport_width  = ws.width,
		viewport_height = ws.height,
	}
	synced := 0
	for part, i in ws.parts {
		if workspace2d_sync(ws, part, &ctx, ws.part_groups[i]) {synced += 1}
	}
	clear(&ws.stale)
	if synced != len(ws.body_map) {
		for part, body in ws.body_map {
			if body.epoch != ws.epoch {append(&ws.stale, part)}
		}
	}
	for part in ws.stale {workspace2d_release(ws, part)}
	workspace2d_sync_welds(ws)
	workspace2d_sync_constraints(ws, &ctx)
	workspace2d_compute_assemblies(ws)
	if camera := workspace2d_active_camera(ws, workspace); camera != nil {
		classes.Camera2D_Update_View(camera, &ctx)
	}
	defer workspace2d_update_touches(ws, L)
	if !Workspace_Simulates(workspace) {
		ws.accumulator = 0
		return
	}
	if !world2d_finite(delta_time) || delta_time <= 0 {return}
	ws.accumulator += min(delta_time, 0.1)
	if ws.accumulator >= WORLD2D_STEP {
		for part in ws.parts {
			if part.pending_impulse == {} && part.pending_angular_impulse == 0 {continue}
			body, found := ws.body_map[part]
			if !found {continue}
			if !part.anchored && box2d.Body_GetType(body.id) == .dynamicBody {
				if part.pending_impulse != ([2]f32{}) {
					box2d.Body_ApplyLinearImpulseToCenter(
						body.id,
						part.pending_impulse / WORLD2D_PIXELS_PER_METER,
						true,
					)
				}
				if part.pending_angular_impulse != 0 {
					box2d.Body_ApplyAngularImpulse(
						body.id,
						part.pending_angular_impulse /
						(WORLD2D_PIXELS_PER_METER * WORLD2D_PIXELS_PER_METER),
						true,
					)
				}
			}
			part.pending_impulse, part.pending_angular_impulse = {}, 0
		}
	}
	for ws.accumulator >= WORLD2D_STEP {
		workspace2d_drive_servos(ws)
		workspace2d_drive_movers(ws, WORLD2D_STEP)
		box2d.World_Step(ws.world, WORLD2D_STEP, 4)
		ws.accumulator -= WORLD2D_STEP
	}
	workspace2d_read_constraints(ws)
	for part in ws.parts {
		if part.anchored ||
		   .Character in classes.World2D_Object_Traits(&part.object) {continue}
		body := &ws.body_map[part]
		if body == nil {continue}
		transform := box2d.Body_GetTransform(body.id)
		center := transform.p * WORLD2D_PIXELS_PER_METER
		angle := box2d.Rot_GetAngle(transform.q) * (180 / math.PI)
		old, _, _ := classes.Part2D_Resolve_Transform(part, &ctx)
		classes.Part2D_Move(part, center - old, angle)
		if body.group_index < 0 {
			index := int(-body.group_index - 1)
			if ws.group_roots[index] == part {
				assembly := ws.groups[index]
				if assembly.pivot_set {
					old_cf := datatypes.CFrame_Mul_CFrame(
						datatypes.CFrame_New_Position(
							{f64(body.center[0]), f64(body.center[1]), 0},
						),
						datatypes.CFrame_Angles(0, 0, f64(body.angle) * math.PI / 180),
					)
					new_cf := datatypes.CFrame_Mul_CFrame(
						datatypes.CFrame_New_Position({f64(center[0]), f64(center[1]), 0}),
						datatypes.CFrame_Angles(0, 0, f64(angle) * math.PI / 180),
					)
					assembly.pivot = datatypes.CFrame_Mul_CFrame(
						datatypes.CFrame_Mul_CFrame(new_cf, datatypes.CFrame_Inverse(old_cf)),
						assembly.pivot,
					)
				}
			}
		}
		part.velocity = box2d.Body_GetLinearVelocity(body.id) * WORLD2D_PIXELS_PER_METER
		part.angular_velocity = box2d.Body_GetAngularVelocity(body.id) * (180 / math.PI)
		body.center, body.angle = center, angle
	}
}

workspace2d_render_roots :: proc(
	parent, legacy: ^classes.Object,
	ctx: ^classes.Class_Step_Context,
) {
	roots: [dynamic]^classes.Object
	defer delete(roots)
	workspace2d_find_roots(parent, &roots)
	if legacy != nil {workspace2d_find_roots(legacy, &roots)}
	slice.stable_sort_by(roots[:], proc(a, b: ^classes.Object) -> bool {
		return (cast(^classes.GuiObject)a).zindex < (cast(^classes.GuiObject)b).zindex
	})
	ctx.world2d_scene = true
	for child in roots {classes.ScreenGui_RenderChild(child, ctx)}
}
workspace2d_find_camera :: proc(parent: ^classes.Object, camera: ^^classes.Camera2D) {
	for child in parent.children {
		if child == nil || child.destroyed {continue}
		traits := classes.World2D_Object_Traits(child)
		if .Screen in traits {continue}
		if .World in traits && !(cast(^classes.World2D)child).enabled {continue}
		if .Camera in traits {
			candidate := cast(^classes.Camera2D)child

			if candidate.enabled &&
			   (camera^ == nil ||
					   (candidate.editor_scene_helper && !camera^.editor_scene_helper)) {
				camera^ = candidate
			}
		}
		if len(child.children) > 0 {workspace2d_find_camera(child, camera)}
	}
}
workspace2d_scene_camera :: proc(first, second: ^classes.Object) -> ^classes.Camera2D {
	found: ^classes.Camera2D
	for camera in classes.cameras_2d {
		if !camera.enabled || !classes.Camera2D_Reachable(camera, first, second) {continue}
		if found != nil {
			found = nil
			workspace2d_find_camera(first, &found)
			if second != nil {workspace2d_find_camera(second, &found)}
			return found
		}
		found = camera
	}
	return found
}
workspace2d_find_roots :: proc(parent: ^classes.Object, roots: ^[dynamic]^classes.Object) {
	for child in parent.children {
		if child == nil || child.destroyed {continue}
		traits := classes.World2D_Object_Traits(child)
		if .Screen in traits {continue}
		if .World in traits && !(cast(^classes.World2D)child).enabled {continue}
		if .Root in traits {
			append(roots, child)
		} else if .Gui not_in traits && len(child.children) > 0 {
			workspace2d_find_roots(child, roots)
		}
	}
}

Render_2D :: proc(
	registry: ^Registry,
	L: ^vm.State,
	r: ^classes.Renderer_Object,
	width, height: i32,
	dt: f32,
) {
	if registry == nil || r == nil || r.SkiaSurface == nil {return}
	w := Find_Service(registry, "Workspace")
	d := Find_Service(registry, "Workspace2D")
	if w == nil || w.object == nil {return}
	ws := cast(^Workspace)w.object
	r.RenderFilament = ws.dimension == .D3 && ws.enable_3d
	if ws.dimension != .D2 {return}
	viewport := guilib.Rect {
		width  = f32(width),
		height = f32(height),
	}
	if r.ViewportRect_Host {
		if !r.HasViewportRect {return}
		scale := max(platform.UI_Scale, 0.01)
		rect := r.ViewportRect
		viewport = {
			x      = (f32(rect[0]) - platform.UI_Safe_Left) / scale,
			y      = (f32(rect[1]) - platform.UI_Safe_Top) / scale,
			width  = f32(rect[2]) / scale,
			height = f32(rect[3]) / scale,
		}
	}
	if viewport.width < 1 || viewport.height < 1 {return}
	ctx := classes.Class_Step_Context {
		L               = L,
		renderer        = r,
		data_model      = registry.data_model,
		delta_time      = dt,
		viewport_width  = i32(viewport.width),
		viewport_height = i32(viewport.height),
	}
	world_object := d.object if d != nil else nil
	if world_object != nil {
		world := cast(^Workspace2D)world_object
		world.width, world.height = ctx.viewport_width, ctx.viewport_height
	}
	previous_snap := guilib.setPixelSnap(r.SkiaSurface, false)
	defer guilib.setPixelSnap(r.SkiaSurface, previous_snap)
	guilib.save(r.SkiaSurface)
	defer guilib.restore(r.SkiaSurface)
	guilib.clipRect(r.SkiaSurface, viewport)
	camera: ^classes.Camera2D
	if world_object != nil {
		camera = workspace2d_active_camera(cast(^Workspace2D)world_object, ws)
	} else {
		camera = workspace2d_scene_camera(&ws.object, nil)
	}
	effects: World2D_Effects
	workspace2d_gather_effects(world_object, &effects)
	effects_camera := workspace2d_effects_camera(camera, ws, cast(^Workspace2D)world_object)
	effects_object: ^classes.Object
	if effects_camera != nil {
		effects_object = &effects_camera.object
		workspace2d_gather_effects(effects_object, &effects)
	}
	ws.post_process2d_time += f64(dt)
	passes := workspace2d_gather_passes(registry.classes, &ws.object, world_object, effects_object)
	view := classes.PostProcess2D_View {
		position    = {viewport.x, viewport.y},
		size        = {viewport.width, viewport.height},
		camera_zoom = 1,
		time        = f32(ws.post_process2d_time),
		delta       = dt,
	}
	passes_started :=
		passes.count > 0 && kineffi.Kine_Skia_Surface_BeginShaderPasses2D(r.SkiaSurface)
	defer if passes_started {workspace2d_end_passes(r.SkiaSurface, &passes, &view)}
	post, needed := workspace2d_post_process(effects, viewport.width, viewport.height)
	post_started := needed && kineffi.Kine_Skia_Surface_BeginPostProcess2D(r.SkiaSurface)
	defer if post_started {workspace2d_end_post_process(r.SkiaSurface, &post)}

	guilib.save(r.SkiaSurface)
	defer guilib.restore(r.SkiaSurface)
	guilib.translate(r.SkiaSurface, viewport.x, viewport.y)
	view_valid := true
	if camera != nil {
		view_valid = classes.Camera2D_Apply(camera, &ctx)
		view.camera_position = camera.view_center
		view.camera_zoom = camera.zoom
		view.camera_rotation = camera.view_rotation
	}

	lights: [dynamic]classes.World2D_Light
	defer delete(lights)
	classes.PointLights2D_Collect(&ws.object, world_object, &ctx, &lights)
	ctx.world2d_lights = lights[:]
	if view_valid {ctx.world2d_view, ctx.world2d_cull = classes.World2D_View_Bounds(camera, &ctx)}
	workspace2d_render_roots(&ws.object, world_object, &ctx)
	when ODIN_OS != .JS {kineffi.Kine_Skia_Surface_FlushSprites(r.SkiaSurface)}
}

Workspace2D_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
) -> bool {
	ws := cast(^Workspace2D)object
	switch key {
	case "Raycast", "Spherecast", "GetPartsInPart", "GetPartBoundsInBox", "GetPartBoundsInRadius":
		vm.PushUserdataMethod(L, key)
	case "CurrentCamera":
		classes.Push_Object(L, workspace2d_current_camera_object(ws))
	case "Gravity":
		if dr == nil {return false}
		datatypes.Push_Vector2(L, dr, {ws.gravity[0], ws.gravity[1]})
	case "ViewportSize":
		if dr == nil {return false}
		datatypes.Push_Vector2(L, dr, {f32(ws.width), f32(ws.height)})
	case "BodyCount":
		vm.PushNumber(L, f64(len(ws.body_map)))
	case "ViewportBounds":
		vm.PushBoolean(L, ws.bounds_enabled)
	case:
		return false
	}
	return true
}
Workspace2D_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	ws := cast(^Workspace2D)object
	if key == "ViewportBounds" {
		ws.bounds_enabled = vm.ArgBoolean(L, index)
		workspace2d_sync_bounds(ws)
		return true
	}
	if key == "CurrentCamera" {
		if vm.IsNil(L, index) {
			ws.current_camera = nil
			return true
		}
		camera := classes.object_from_argument(L, index)
		if camera == nil || !classes.Is_A_Class(camera, &classes.Camera2D_Class) {
			_ = vm.RaiseError(L, "CurrentCamera must be a Camera2D")
			return true
		}
		ws.current_camera = camera
		return true
	}
	if key != "Gravity" || dr == nil {return false}
	g := datatypes.Arg_Vector2(L, index, dr)
	if !world2d_finite(g.X) ||
	   !world2d_finite(g.Y) {_ = vm.RaiseError(L, "Gravity must be finite"); return true}
	ws.gravity = {g.X, g.Y}
	if box2d.World_IsValid(
		ws.world,
	) {box2d.World_SetGravity(ws.world, ws.gravity / WORLD2D_PIXELS_PER_METER)}
	return true
}

Workspace2D_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dr: ^datatypes.Registry,
	er: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if dr == nil {return 0, false}
	switch method {
	case "Raycast", "Spherecast", "GetPartsInPart", "GetPartBoundsInBox", "GetPartBoundsInRadius":
		return Workspace2D_Query(L, cast(^Workspace2D)object, dr, method), true
	}
	return 0, false
}

Workspace2D_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	ws := cast(^Workspace2D)object
	Workspace2D_Clear(ws)
	classes.Physics2D_Untrack_References(object)
	if workspace2d_active == ws {
		workspace2d_active = nil
		classes.part2d_touching_query = nil
	}
	delete(ws.joints)
	delete(ws.constraints)
	delete(ws.movers)
	delete(ws.touch_scratch)
	delete(ws.body_map)
	delete(ws.parts)
	delete(ws.part_groups)
	delete(ws.group_roots)
	delete(ws.groups)
	delete(ws.stale)
	classes.Object_Destroy(object)
	free(ws)
}

Register_Workspace2D_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Workspace2D_Class,
		Workspace2D_construct,
		Workspace2D_destroy,
		creatable = false,
		get = Workspace2D_get,
		set = Workspace2D_set,
		namecall = Workspace2D_namecall,
		methods = []string {
			"Raycast",
			"Spherecast",
			"GetPartsInPart",
			"GetPartBoundsInBox",
			"GetPartBoundsInRadius",
		},
		properties = []string {
			"Gravity",
			"CurrentCamera",
			"BodyCount",
			"ViewportSize",
			"ViewportBounds",
		},
	)
}
