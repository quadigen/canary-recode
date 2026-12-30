package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

ParticleEmitter_Class := Class_Info {
	name   = "ParticleEmitter",
	parent = &Instance_Class,
}

ParticleEmitter_Settings :: struct {
	enabled:               bool,
	is_3d:                 bool,
	rate:                  f32,
	lifetime:              datatypes.NumberRange,
	speed:                 datatypes.NumberRange,
	rotation:              datatypes.NumberRange,
	rot_speed:             datatypes.NumberRange,
	spread_angle:          datatypes.Vector2,
	acceleration:          datatypes.Vector3,
	drag:                  f32,
	gravity_scale:         f32,
	buoyancy:              f32,
	flow_velocity:         datatypes.Vector3,
	flow_influence:        f32,
	turbulence:            f32,
	turbulence_frequency:  f32,
	fluid_enabled:         bool,
	fluid_radius:          f32,
	fluid_pressure:        f32,
	fluid_viscosity:       f32,
	fluid_cohesion:        f32,
	wind_affects_drag:     bool,
	collision_enabled:     bool,
	collision_radius:      f32,
	collision_restitution: f32,
	collision_friction:    f32,
	color:                 datatypes.ColorSequence,
	size:                  datatypes.NumberSequence,
	squash:                datatypes.NumberSequence,
	transparency:          datatypes.NumberSequence,
	light_emission:        f32,
	brightness:            f32,
	z_offset:              f32,
	texture:               string,
	emission_direction:    enums.NormalId,
	orientation:           enums.ParticleOrientation,
	shape:                 enums.ParticleEmitterShape,
	shape_in_out:          enums.ParticleEmitterShapeInOut,
	shape_style:           enums.ParticleEmitterShapeStyle,
	flipbook_layout:       enums.ParticleFlipbookLayout,
	flipbook_mode:         enums.ParticleFlipbookMode,
	flipbook_framerate:    datatypes.NumberRange,
	alpha_erosion:         datatypes.NumberSequence,
	detail_enabled:        bool,
	detail_content:        datatypes.Content,
	detail_size:           datatypes.NumberSequence,
	detail_squash:         datatypes.NumberSequence,
	detail_scroll_speed_x: datatypes.NumberSequence,
	detail_scroll_speed_y: datatypes.NumberSequence,
	detail_rotation:       datatypes.NumberRange,
	detail_rot_speed:      datatypes.NumberRange,
	warp_enabled:          bool,
	warp_content:          datatypes.Content,
	base_warp_strength:    datatypes.NumberSequence,
	detail_warp_strength:  datatypes.NumberSequence,
	warp_size:             datatypes.NumberSequence,
	warp_squash:           datatypes.NumberSequence,
	warp_scroll_speed_x:   datatypes.NumberSequence,
	warp_scroll_speed_y:   datatypes.NumberSequence,
	warp_rotation:         datatypes.NumberRange,
	warp_rot_speed:        datatypes.NumberRange,
	light_influence:       f32,
	softness:              f32,
	distortion:            f32,
}

ParticleEmitter :: struct {
	using object:    Object,
	using settings:  ParticleEmitter_Settings,
	particles:       [dynamic]Emitter_Particle,
	emission_credit: f32,
	simulation_time: f32,
	draw_items:      [dynamic]kineffi.KineFilamentParticleItem,
	effect_draw_items: [dynamic]kineffi.KineFilamentParticleFxItem,
	mesh_draw_items: [dynamic]kineffi.KineFilamentDrawItem,
	native_texture:  ^kineffi.KineFilamentTex,
	native_detail_texture: ^kineffi.KineFilamentTex,
	native_warp_texture: ^kineffi.KineFilamentTex,
	texture_context: ^kineffi.KineFilamentContext,
	fx_texture_context: ^kineffi.KineFilamentContext,
	detail_texture_attempted: bool,
	warp_texture_attempted: bool,
	shader:          Runtime_Shader,
	shader_lit:      bool,
	shader_scene:    bool,
}

particle_emitter_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	emitter := new(ParticleEmitter)
	emitter.object = Object_Init(&ParticleEmitter_Class, "ParticleEmitter")
	emitter.settings = {
		enabled               = true,
		rate                  = 20,
		lifetime              = {5, 10},
		speed                 = {5, 5},
		color                 = datatypes.ColorSequence_New({1, 1, 1}),
		size                  = datatypes.NumberSequence_New(1),
		squash                = datatypes.NumberSequence_New(0),
		turbulence_frequency  = 1,
		fluid_radius          = 1,
		transparency          = datatypes.NumberSequence_New(0),
		brightness            = 1,
		collision_radius      = 0.1,
		collision_restitution = 0.3,
		collision_friction    = 0.2,
		emission_direction    = .Top,
		flipbook_framerate    = {1, 30},
		alpha_erosion         = datatypes.NumberSequence_New(0),
		detail_enabled        = false,
		detail_content        = datatypes.Content_From_URI("builtin://particles/detail-cloud"),
		detail_size           = datatypes.NumberSequence_New(1),
		detail_squash         = datatypes.NumberSequence_New(0),
		detail_scroll_speed_x = datatypes.NumberSequence_New(0),
		detail_scroll_speed_y = datatypes.NumberSequence_New(0),
		detail_rotation       = {0, 0},
		detail_rot_speed      = {0, 0},
		warp_enabled          = false,
		warp_content          = datatypes.Content_From_URI("builtin://particles/warp-simplex"),
		base_warp_strength    = datatypes.NumberSequence_New(1),
		detail_warp_strength  = datatypes.NumberSequence_New(1),
		warp_size             = datatypes.NumberSequence_New(1),
		warp_squash           = datatypes.NumberSequence_New(0),
		warp_scroll_speed_x   = datatypes.NumberSequence_New(0),
		warp_scroll_speed_y   = datatypes.NumberSequence_New(0),
		warp_rotation         = {0, 0},
		warp_rot_speed        = {0, 0},
	}
	return &emitter.object
}

particle_emitter_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	emitter := cast(^ParticleEmitter)object
	particle_emitter_release_texture(emitter, renderer)
	particle_emitter_release_effect_textures(emitter, renderer)
	Runtime_Shader_Destroy(&emitter.shader)
	delete(emitter.texture)
	delete(emitter.detail_content.uri)
	delete(emitter.warp_content.uri)
	datatypes.ColorSequence_Destroy(emitter.color)
	datatypes.NumberSequence_Destroy(emitter.size)
	datatypes.NumberSequence_Destroy(emitter.squash)
	datatypes.NumberSequence_Destroy(emitter.transparency)
	datatypes.NumberSequence_Destroy(emitter.alpha_erosion)
	datatypes.NumberSequence_Destroy(emitter.detail_size)
	datatypes.NumberSequence_Destroy(emitter.detail_squash)
	datatypes.NumberSequence_Destroy(emitter.detail_scroll_speed_x)
	datatypes.NumberSequence_Destroy(emitter.detail_scroll_speed_y)
	datatypes.NumberSequence_Destroy(emitter.base_warp_strength)
	datatypes.NumberSequence_Destroy(emitter.detail_warp_strength)
	datatypes.NumberSequence_Destroy(emitter.warp_size)
	datatypes.NumberSequence_Destroy(emitter.warp_squash)
	datatypes.NumberSequence_Destroy(emitter.warp_scroll_speed_x)
	datatypes.NumberSequence_Destroy(emitter.warp_scroll_speed_y)
	delete(emitter.particles)
	delete(emitter.draw_items)
	delete(emitter.effect_draw_items)
	delete(emitter.mesh_draw_items)
	Object_Destroy(object)
	free(emitter)
}

particle_emitter_clone :: proc(source, destination: ^Object) {
	src := cast(^ParticleEmitter)source
	dst := cast(^ParticleEmitter)destination
	datatypes.ColorSequence_Destroy(dst.color)
	datatypes.NumberSequence_Destroy(dst.size)
	datatypes.NumberSequence_Destroy(dst.squash)
	datatypes.NumberSequence_Destroy(dst.transparency)
	datatypes.NumberSequence_Destroy(dst.alpha_erosion)
	datatypes.NumberSequence_Destroy(dst.detail_size)
	datatypes.NumberSequence_Destroy(dst.detail_squash)
	datatypes.NumberSequence_Destroy(dst.detail_scroll_speed_x)
	datatypes.NumberSequence_Destroy(dst.detail_scroll_speed_y)
	datatypes.NumberSequence_Destroy(dst.base_warp_strength)
	datatypes.NumberSequence_Destroy(dst.detail_warp_strength)
	datatypes.NumberSequence_Destroy(dst.warp_size)
	datatypes.NumberSequence_Destroy(dst.warp_squash)
	datatypes.NumberSequence_Destroy(dst.warp_scroll_speed_x)
	datatypes.NumberSequence_Destroy(dst.warp_scroll_speed_y)
	particle_emitter_release_effect_textures(cast(^ParticleEmitter)destination, source.signal_registry.renderer)
	delete(dst.detail_content.uri)
	delete(dst.warp_content.uri)
	dst.settings = src.settings
	Runtime_Shader_Clone(&src.shader, &dst.shader)
	dst.texture = strings.clone(src.texture)
	dst.detail_content = datatypes.Content_Clone(src.detail_content)
	dst.warp_content = datatypes.Content_Clone(src.warp_content)
	dst.color = datatypes.ColorSequence_Clone(src.color)
	dst.size = datatypes.NumberSequence_Clone(src.size)
	dst.squash = datatypes.NumberSequence_Clone(src.squash)
	dst.transparency = datatypes.NumberSequence_Clone(src.transparency)
	dst.alpha_erosion = datatypes.NumberSequence_Clone(src.alpha_erosion)
	dst.detail_size = datatypes.NumberSequence_Clone(src.detail_size)
	dst.detail_squash = datatypes.NumberSequence_Clone(src.detail_squash)
	dst.detail_scroll_speed_x = datatypes.NumberSequence_Clone(src.detail_scroll_speed_x)
	dst.detail_scroll_speed_y = datatypes.NumberSequence_Clone(src.detail_scroll_speed_y)
	dst.base_warp_strength = datatypes.NumberSequence_Clone(src.base_warp_strength)
	dst.detail_warp_strength = datatypes.NumberSequence_Clone(src.detail_warp_strength)
	dst.warp_size = datatypes.NumberSequence_Clone(src.warp_size)
	dst.warp_squash = datatypes.NumberSequence_Clone(src.warp_squash)
	dst.warp_scroll_speed_x = datatypes.NumberSequence_Clone(src.warp_scroll_speed_x)
	dst.warp_scroll_speed_y = datatypes.NumberSequence_Clone(src.warp_scroll_speed_y)
	dst.particles = nil
	dst.draw_items = nil
	dst.effect_draw_items = nil
	dst.mesh_draw_items = nil
	dst.native_detail_texture = nil
	dst.native_warp_texture = nil
	dst.fx_texture_context = nil
}

particle_emitter_get :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	emitter := cast(^ParticleEmitter)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, emitter.enabled)
	case "Is3D":
		vm.PushBoolean(L, emitter.is_3d)
	case "Rate":
		vm.PushNumber(L, f64(emitter.rate))
	case "Lifetime":
		datatypes.Push_NumberRange(L, types, emitter.lifetime)
	case "Speed":
		datatypes.Push_NumberRange(L, types, emitter.speed)
	case "Rotation":
		datatypes.Push_NumberRange(L, types, emitter.rotation)
	case "RotSpeed":
		datatypes.Push_NumberRange(L, types, emitter.rot_speed)
	case "SpreadAngle":
		datatypes.Push_Vector2(L, types, emitter.spread_angle)
	case "Acceleration":
		datatypes.Push_Vector3(L, emitter.acceleration)
	case "Drag":
		vm.PushNumber(L, f64(emitter.drag))
	case "GravityScale":
		vm.PushNumber(L, f64(emitter.gravity_scale))
	case "Buoyancy":
		vm.PushNumber(L, f64(emitter.buoyancy))
	case "FlowVelocity":
		datatypes.Push_Vector3(L, emitter.flow_velocity)
	case "FlowInfluence":
		vm.PushNumber(L, f64(emitter.flow_influence))
	case "Turbulence":
		vm.PushNumber(L, f64(emitter.turbulence))
	case "TurbulenceFrequency":
		vm.PushNumber(L, f64(emitter.turbulence_frequency))
	case "FluidEnabled":
		vm.PushBoolean(L, emitter.fluid_enabled)
	case "FluidRadius":
		vm.PushNumber(L, f64(emitter.fluid_radius))
	case "FluidPressure":
		vm.PushNumber(L, f64(emitter.fluid_pressure))
	case "FluidViscosity":
		vm.PushNumber(L, f64(emitter.fluid_viscosity))
	case "FluidCohesion":
		vm.PushNumber(L, f64(emitter.fluid_cohesion))
	case "WindAffectsDrag":
		vm.PushBoolean(L, emitter.wind_affects_drag)
	case "CollisionEnabled":
		vm.PushBoolean(L, emitter.collision_enabled)
	case "CollisionRadius":
		vm.PushNumber(L, f64(emitter.collision_radius))
	case "CollisionRestitution":
		vm.PushNumber(L, f64(emitter.collision_restitution))
	case "CollisionFriction":
		vm.PushNumber(L, f64(emitter.collision_friction))
	case "Color":
		datatypes.Push_ColorSequence(L, types, emitter.color)
	case "Size":
		datatypes.Push_NumberSequence(L, types, emitter.size)
	case "Squash":
		datatypes.Push_NumberSequence(L, types, emitter.squash)
	case "Transparency":
		datatypes.Push_NumberSequence(L, types, emitter.transparency)
	case "LightEmission":
		vm.PushNumber(L, f64(emitter.light_emission))
	case "Brightness":
		vm.PushNumber(L, f64(emitter.brightness))
	case "ZOffset":
		vm.PushNumber(L, f64(emitter.z_offset))
	case "Texture":
		vm.PushString(L, emitter.texture)
	case "LightInfluence":
		vm.PushNumber(L, f64(emitter.light_influence))
	case "Softness":
		vm.PushNumber(L, f64(emitter.softness))
	case "Distortion":
		vm.PushNumber(L, f64(emitter.distortion))
	case "Shader":
		vm.PushString(L, emitter.shader.source)
	case "ShaderCompiled":
		vm.PushBoolean(L, particle_emitter_shader_ready(emitter))
	case "ShaderError":
		vm.PushString(L, emitter.shader.last_error)
	case "Orientation":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleOrientation",
			i64(emitter.orientation),
		)
	case "Shape":
		_ = enums.Push_Item_By_Value(L, enum_registry, "ParticleEmitterShape", i64(emitter.shape))
	case "ShapeInOut":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleEmitterShapeInOut",
			i64(emitter.shape_in_out),
		)
	case "ShapeStyle":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleEmitterShapeStyle",
			i64(emitter.shape_style),
		)
	case "EmissionDirection":
		enums.Push_Item_By_Value(L, enum_registry, "NormalId", i64(emitter.emission_direction))
	case "FlipbookLayout":
		enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleFlipbookLayout",
			i64(emitter.flipbook_layout),
		)
	case "FlipbookMode":
		enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleFlipbookMode",
			i64(emitter.flipbook_mode),
		)
	case "FlipbookFramerate":
		datatypes.Push_NumberRange(L, types, emitter.flipbook_framerate)
	case "AlphaErosion":
		datatypes.Push_NumberSequence(L, types, emitter.alpha_erosion)
	case "DetailEnabled":
		vm.PushBoolean(L, emitter.detail_enabled)
	case "DetailContent":
		datatypes.Push_Content(L, types, datatypes.Content_Clone(emitter.detail_content))
	case "DetailSize":
		datatypes.Push_NumberSequence(L, types, emitter.detail_size)
	case "DetailSquash":
		datatypes.Push_NumberSequence(L, types, emitter.detail_squash)
	case "DetailScrollSpeedX":
		datatypes.Push_NumberSequence(L, types, emitter.detail_scroll_speed_x)
	case "DetailScrollSpeedY":
		datatypes.Push_NumberSequence(L, types, emitter.detail_scroll_speed_y)
	case "DetailRotation":
		datatypes.Push_NumberRange(L, types, emitter.detail_rotation)
	case "DetailRotSpeed":
		datatypes.Push_NumberRange(L, types, emitter.detail_rot_speed)
	case "WarpEnabled":
		vm.PushBoolean(L, emitter.warp_enabled)
	case "WarpContent":
		datatypes.Push_Content(L, types, datatypes.Content_Clone(emitter.warp_content))
	case "BaseWarpStrength":
		datatypes.Push_NumberSequence(L, types, emitter.base_warp_strength)
	case "DetailWarpStrength":
		datatypes.Push_NumberSequence(L, types, emitter.detail_warp_strength)
	case "WarpSize":
		datatypes.Push_NumberSequence(L, types, emitter.warp_size)
	case "WarpSquash":
		datatypes.Push_NumberSequence(L, types, emitter.warp_squash)
	case "WarpScrollSpeedX":
		datatypes.Push_NumberSequence(L, types, emitter.warp_scroll_speed_x)
	case "WarpScrollSpeedY":
		datatypes.Push_NumberSequence(L, types, emitter.warp_scroll_speed_y)
	case "WarpRotation":
		datatypes.Push_NumberRange(L, types, emitter.warp_rotation)
	case "WarpRotSpeed":
		datatypes.Push_NumberRange(L, types, emitter.warp_rot_speed)
	case "VelocitySpread":
		vm.PushNumber(L, f64(emitter.spread_angle.X))
	case "Emit", "Clear":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

particle_emitter_set :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	emitter := cast(^ParticleEmitter)object
	switch key {
	case "Enabled":
		emitter.enabled = vm.ArgBoolean(L, index)
	case "Is3D":
		emitter.is_3d = vm.ArgBoolean(L, index)
	case "Rate":
		emitter.rate = particle_emitter_number(L, index, 0, 2048)
	case "Lifetime":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.lifetime = {clamp(value.Min, 0, 120), clamp(value.Max, 0, 120)}
	case "Speed":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.speed = {clamp(value.Min, -10000, 10000), clamp(value.Max, -10000, 10000)}
	case "Rotation":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.rotation = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
	case "RotSpeed":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.rot_speed = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
	case "SpreadAngle":
		value := datatypes.Arg_Vector2(L, index, types)
		if math.is_nan(value.X) || math.is_nan(value.Y) {
			_ = vm.RaiseError(L, "SpreadAngle must contain numbers")
			return true
		}
		emitter.spread_angle = {clamp(value.X, 0, 360), clamp(value.Y, 0, 360)}
	case "Acceleration":
		value := datatypes.Arg_Vector3(L, index)
		if math.is_nan(value.x + value.y + value.z) ||
		   math.is_inf(value.x) ||
		   math.is_inf(value.y) ||
		   math.is_inf(value.z) {
			_ = vm.RaiseError(L, "Acceleration must be finite")
			return true
		}
		emitter.acceleration = value
	case "Drag":
		emitter.drag = particle_emitter_number(L, index, 0, 1000)
	case "GravityScale":
		emitter.gravity_scale = particle_emitter_number(L, index, -10, 10)
	case "Buoyancy":
		emitter.buoyancy = particle_emitter_number(L, index, 0, 10)
	case "FlowVelocity":
		value := datatypes.Arg_Vector3(L, index)
		if !particle_emitter_vector3_is_finite(value) {
			_ = vm.RaiseError(L, "FlowVelocity must be finite")
			return true
		}
		emitter.flow_velocity = value
	case "FlowInfluence":
		emitter.flow_influence = particle_emitter_number(L, index, 0, 10)
	case "Turbulence":
		emitter.turbulence = particle_emitter_number(L, index, 0, 1000)
	case "TurbulenceFrequency":
		emitter.turbulence_frequency = particle_emitter_number(L, index, 0.001, 100)
	case "FluidEnabled":
		emitter.fluid_enabled = vm.ArgBoolean(L, index)
	case "FluidRadius":
		emitter.fluid_radius = particle_emitter_number(L, index, 0.01, 1000)
	case "FluidPressure":
		emitter.fluid_pressure = particle_emitter_number(L, index, 0, 10000)
	case "FluidViscosity":
		emitter.fluid_viscosity = particle_emitter_number(L, index, 0, 1000)
	case "FluidCohesion":
		emitter.fluid_cohesion = particle_emitter_number(L, index, 0, 10000)
	case "WindAffectsDrag":
		emitter.wind_affects_drag = vm.ArgBoolean(L, index)
	case "CollisionEnabled":
		emitter.collision_enabled = vm.ArgBoolean(L, index)
	case "CollisionRadius":
		emitter.collision_radius = particle_emitter_number(L, index, 0.001, 1000)
	case "CollisionRestitution":
		emitter.collision_restitution = particle_emitter_number(L, index, 0, 1)
	case "CollisionFriction":
		emitter.collision_friction = particle_emitter_number(L, index, 0, 1)
	case "Color":
		value := datatypes.ColorSequence_Clone(datatypes.Arg_ColorSequence(L, index, types))
		datatypes.ColorSequence_Destroy(emitter.color)
		emitter.color = value
	case "Size":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		datatypes.NumberSequence_Destroy(emitter.size)
		emitter.size = value
	case "Squash":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		if !particle_emitter_sequence_is_finite(value) || len(value.Keypoints) > 20 {
			datatypes.NumberSequence_Destroy(value)
			_ = vm.RaiseError(L, "Squash must be finite and contain at most 20 keypoints")
			return true
		}
		particle_emitter_sequence_clamp(&value, -0.99, 0.99)
		datatypes.NumberSequence_Destroy(emitter.squash)
		emitter.squash = value
	case "Transparency":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		datatypes.NumberSequence_Destroy(emitter.transparency)
		emitter.transparency = value
	case "LightEmission":
		emitter.light_emission = particle_emitter_number(L, index, 0, 1)
	case "Brightness":
		emitter.brightness = particle_emitter_number(L, index, 0, 100)
	case "ZOffset":
		emitter.z_offset = particle_emitter_number(L, index, -10000, 10000)
	case "LightInfluence":
		emitter.light_influence = particle_emitter_number(L, index, 0, 1)
	case "Softness":
		emitter.softness = particle_emitter_number(L, index, 0, 100)
	case "Distortion":
		emitter.distortion = particle_emitter_number(L, index, 0, 10)
	case "Shader":
		particle_shader_set(L, &emitter.shader, index)
	case "ShaderCompiled", "ShaderError":
		_ = vm.RaiseError(L, "Shader status properties are read-only")
	case "Texture":
		texture := vm.ArgString(L, index)
		if texture != emitter.texture {
			particle_emitter_release_texture(emitter, object.signal_registry.renderer)
			delete(emitter.texture)
			emitter.texture = strings.clone(texture)
		}
	case "Orientation":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleOrientation")
		emitter.orientation = enums.ParticleOrientation(item.value)
	case "Shape":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleEmitterShape")
		emitter.shape = enums.ParticleEmitterShape(item.value)
	case "ShapeInOut":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleEmitterShapeInOut")
		emitter.shape_in_out = enums.ParticleEmitterShapeInOut(item.value)
	case "ShapeStyle":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleEmitterShapeStyle")
		emitter.shape_style = enums.ParticleEmitterShapeStyle(item.value)
	case "EmissionDirection":
		item := enums.Arg_Item(L, index, enum_registry, "NormalId")
		emitter.emission_direction = enums.NormalId(item.value)
	case "FlipbookLayout":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleFlipbookLayout")
		emitter.flipbook_layout = enums.ParticleFlipbookLayout(item.value)
	case "FlipbookMode":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleFlipbookMode")
		emitter.flipbook_mode = enums.ParticleFlipbookMode(item.value)
	case "FlipbookFramerate":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.flipbook_framerate = {clamp(value.Min, 0, 120), clamp(value.Max, 0, 120)}
	case "AlphaErosion":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		if !particle_emitter_sequence_is_finite(value) || len(value.Keypoints) > 20 {
			datatypes.NumberSequence_Destroy(value)
			_ = vm.RaiseError(L, "AlphaErosion must be finite and contain at most 20 keypoints")
			return true
		}
		particle_emitter_sequence_clamp(&value, 0, 1)
		datatypes.NumberSequence_Destroy(emitter.alpha_erosion)
		emitter.alpha_erosion = value
	case "DetailEnabled":
		value := vm.ArgBoolean(L, index)
		if value && !emitter.detail_enabled && emitter.native_detail_texture == nil {
			emitter.detail_texture_attempted = false
		}
		emitter.detail_enabled = value
	case "DetailContent":
		value := datatypes.Content_Clone(datatypes.Arg_Content_Or_Uri(L, index, types))
		delete(emitter.detail_content.uri)
		emitter.detail_content = value
		particle_emitter_release_effect_textures(emitter, object.signal_registry.renderer)
	case "DetailSize", "DetailSquash", "DetailScrollSpeedX", "DetailScrollSpeedY",
	     "BaseWarpStrength", "DetailWarpStrength", "WarpSize", "WarpSquash",
	     "WarpScrollSpeedX", "WarpScrollSpeedY":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		if !particle_emitter_sequence_is_finite(value) || len(value.Keypoints) > 20 {
			datatypes.NumberSequence_Destroy(value)
			_ = vm.RaiseError(L, fmt.tprintf("%s must be finite and contain at most 20 keypoints", key))
			return true
		}
		switch key {
		case "DetailSize", "WarpSize":
			particle_emitter_sequence_clamp(&value, 0.001, 1000)
		case "DetailSquash", "WarpSquash":
			particle_emitter_sequence_clamp(&value, -0.99, 0.99)
		case "BaseWarpStrength", "DetailWarpStrength":
			particle_emitter_sequence_clamp(&value, 0, 10)
		case:
			particle_emitter_sequence_clamp(&value, -1000, 1000)
		}
		switch key {
		case "DetailSize":
			datatypes.NumberSequence_Destroy(emitter.detail_size); emitter.detail_size = value
		case "DetailSquash":
			datatypes.NumberSequence_Destroy(emitter.detail_squash); emitter.detail_squash = value
		case "DetailScrollSpeedX":
			datatypes.NumberSequence_Destroy(emitter.detail_scroll_speed_x); emitter.detail_scroll_speed_x = value
		case "DetailScrollSpeedY":
			datatypes.NumberSequence_Destroy(emitter.detail_scroll_speed_y); emitter.detail_scroll_speed_y = value
		case "BaseWarpStrength":
			datatypes.NumberSequence_Destroy(emitter.base_warp_strength); emitter.base_warp_strength = value
		case "DetailWarpStrength":
			datatypes.NumberSequence_Destroy(emitter.detail_warp_strength); emitter.detail_warp_strength = value
		case "WarpSize":
			datatypes.NumberSequence_Destroy(emitter.warp_size); emitter.warp_size = value
		case "WarpSquash":
			datatypes.NumberSequence_Destroy(emitter.warp_squash); emitter.warp_squash = value
		case "WarpScrollSpeedX":
			datatypes.NumberSequence_Destroy(emitter.warp_scroll_speed_x); emitter.warp_scroll_speed_x = value
		case "WarpScrollSpeedY":
			datatypes.NumberSequence_Destroy(emitter.warp_scroll_speed_y); emitter.warp_scroll_speed_y = value
		}
	case "DetailRotation", "DetailRotSpeed", "WarpRotation", "WarpRotSpeed":
		value := datatypes.Arg_NumberRange(L, index, types)
		if math.is_nan(value.Min) || math.is_nan(value.Max) ||
		   math.is_inf(value.Min) || math.is_inf(value.Max) {
			_ = vm.RaiseError(L, fmt.tprintf("%s must contain finite values", key))
			return true
		}
		value = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
		switch key {
		case "DetailRotation": emitter.detail_rotation = value
		case "DetailRotSpeed": emitter.detail_rot_speed = value
		case "WarpRotation": emitter.warp_rotation = value
		case "WarpRotSpeed": emitter.warp_rot_speed = value
		}
	case "WarpEnabled":
		value := vm.ArgBoolean(L, index)
		if value && !emitter.warp_enabled && emitter.native_warp_texture == nil {
			emitter.warp_texture_attempted = false
		}
		emitter.warp_enabled = value
	case "WarpContent":
		value := datatypes.Content_Clone(datatypes.Arg_Content_Or_Uri(L, index, types))
		delete(emitter.warp_content.uri)
		emitter.warp_content = value
		particle_emitter_release_effect_textures(emitter, object.signal_registry.renderer)
	case "VelocitySpread":
		value := particle_emitter_number(L, index, 0, 360)
		emitter.spread_angle = {value, value}
	case:
		return false
	}
	return true
}

particle_emitter_vector3_is_finite :: proc(value: datatypes.Vector3) -> bool {
	return(
		!math.is_nan(value.x) &&
		!math.is_nan(value.y) &&
		!math.is_nan(value.z) &&
		!math.is_inf(value.x) &&
		!math.is_inf(value.y) &&
		!math.is_inf(value.z) \
	)
}

particle_emitter_sequence_is_finite :: proc(sequence: datatypes.NumberSequence) -> bool {
	for point in sequence.Keypoints {
		if math.is_nan(point.Time) || math.is_nan(point.Value) || math.is_nan(point.Envelope) ||
		   math.is_inf(point.Time) || math.is_inf(point.Value) || math.is_inf(point.Envelope) {
			return false
		}
	}
	return true
}

particle_emitter_sequence_clamp :: proc(sequence: ^datatypes.NumberSequence, minimum, maximum: f32) {
	for &point in sequence.Keypoints {
		point.Value = clamp(point.Value, minimum, maximum)
		point.Envelope = clamp(point.Envelope, 0, max(abs(minimum), abs(maximum)))
	}
}

particle_emitter_number :: proc(L: ^vm.State, index: int, minimum, maximum: f32) -> f32 {
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) {
		_ = vm.RaiseError(L, "ParticleEmitter expects a number")
		return minimum
	}
	return clamp(value, minimum, maximum)
}

particle_emitter_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	emitter := cast(^ParticleEmitter)object
	switch method {
	case "Emit":
		count := 16
		if !vm.IsNoneOrNil(L, 2) {
			count = int(particle_emitter_number(L, 2, 0, PARTICLE_EMITTER_LIMIT))
		}
		particle_emitter_emit(emitter, count)
	case "Clear":
		clear(&emitter.particles)
		Render_3D_Mark_Dirty()
	case:
		return particle_shader_namecall(L, &emitter.shader, method)
	}
	return 0, true
}

Register_ParticleEmitter :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ParticleEmitter_Class,
		particle_emitter_construct,
		particle_emitter_destroy,
		get = particle_emitter_get,
		set = particle_emitter_set,
		namecall = particle_emitter_namecall,
		clone = particle_emitter_clone,
		properties = []string {
			"Enabled",
			"Is3D",
			"Rate",
			"Lifetime",
			"Speed",
			"Rotation",
			"RotSpeed",
			"SpreadAngle",
			"Acceleration",
			"Drag",
			"GravityScale",
			"Buoyancy",
			"FlowVelocity",
			"FlowInfluence",
			"Turbulence",
			"TurbulenceFrequency",
			"FluidEnabled",
			"FluidRadius",
			"FluidPressure",
			"FluidViscosity",
			"FluidCohesion",
			"WindAffectsDrag",
			"CollisionEnabled",
			"CollisionRadius",
			"CollisionRestitution",
			"CollisionFriction",
			"Color",
			"Size",
			"Squash",
			"Transparency",
			"LightEmission",
			"Brightness",
			"ZOffset",
			"Texture",
			"EmissionDirection",
			"Orientation",
			"Shape",
			"ShapeInOut",
			"ShapeStyle",
			"FlipbookLayout",
			"FlipbookMode",
			"FlipbookFramerate",
			"AlphaErosion",
			"DetailEnabled",
			"DetailContent",
			"DetailSize",
			"DetailSquash",
			"DetailScrollSpeedX",
			"DetailScrollSpeedY",
			"DetailRotation",
			"DetailRotSpeed",
			"WarpEnabled",
			"WarpContent",
			"BaseWarpStrength",
			"DetailWarpStrength",
			"WarpSize",
			"WarpSquash",
			"WarpScrollSpeedX",
			"WarpScrollSpeedY",
			"WarpRotation",
			"WarpRotSpeed",
			"LightInfluence",
			"Softness",
			"Distortion",
			"Shader",
			"ShaderCompiled",
			"ShaderError",
		},
		methods = []string {
			"Emit",
			"Clear",
			"SetUniform",
			"GetUniform",
			"GetUniforms",
			"RemoveUniform",
		},
	)
}
