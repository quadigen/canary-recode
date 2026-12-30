package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:math/rand"

PARTICLE_EMITTER_2D_LIMIT :: 2048
PARTICLE_EMITTER_2D_DEGREES :: f32(math.PI / 180.0)

ParticleEmitter2D_Class := Class_Info {
	name   = "ParticleEmitter2D",
	parent = &Instance_Class,
}

ParticleEmitter2D_Settings :: struct {
	acceleration:          datatypes.Vector2,
	blend:                 f32,
	brightness:            f32,
	color:                 datatypes.ColorSequence,
	drag:                  f32,
	emission_angle:        f32,
	emission_mode:         enums.ParticleEmitter2DEmissionMode,
	emission_offset:       datatypes.Vector2,
	emission_spread:       datatypes.Vector2,
	enabled:               bool,
	flipbook_blend_frames: bool,
	flipbook_framerate:    datatypes.NumberRange,
	flipbook_layout:       enums.ParticleFlipbookLayout,
	flipbook_mode:         enums.ParticleFlipbookMode,
	flipbook_size_x:       int,
	flipbook_size_y:       int,
	flipbook_start_random: bool,
	lifetime:              datatypes.NumberRange,
	light_influence:       f32,
	locked_to_parent:      bool,
	rate:                  f32,
	rotation:              datatypes.NumberRange,
	rot_speed:             datatypes.NumberRange,
	size:                  datatypes.NumberSequence,
	speed:                 datatypes.NumberRange,
	spread_angle:          f32,
	squash:                datatypes.NumberSequence,
	time_scale:            f32,
	transparency:          datatypes.NumberSequence,
	zindex:                int,
}

ParticleEmitter2D_Particle :: struct {
	position:        datatypes.Vector2,
	velocity:        datatypes.Vector2,
	parent_center:   datatypes.Vector2,
	parent_rotation: f32,
	parent_sin:      f32,
	parent_cos:      f32,
	age:             f32,
	lifetime:        f32,
	rotation:        f32,
	rot_speed:       f32,
	flipbook_fps:    f32,
	flipbook_start:  int,
	variation_seed:  u32,
}

ParticleEmitter2D :: struct {
	using object:    Object,
	using settings:  ParticleEmitter2D_Settings,
	texture_content: datatypes.Content,
	texture_owned:   string,
	texture_image:   ^kineffi.KineSkiaImage,
	texture_width:   int,
	texture_height:  int,
	particles:       [dynamic]ParticleEmitter2D_Particle,
	draw_commands:   [dynamic]kineffi.KineSkiaParticleDraw,
	emission_credit: f32,
	next_seed:       u32,
	draw_states:     [dynamic]kineffi.KineSkiaParticleState,
	shader:          Runtime_Shader,
	compiled_shader: ^kineffi.KineSkiaRuntimeShader,
	shader_time:     f32,
}

particle_emitter2d_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	emitter := new(ParticleEmitter2D)
	emitter.object = Object_Init(&ParticleEmitter2D_Class, "ParticleEmitter2D")
	emitter.settings = {
		acceleration          = {},
		blend                 = 0,
		brightness            = 1,
		color                 = datatypes.ColorSequence_New({1, 1, 1}),
		drag                  = 0,
		emission_angle        = 0,
		emission_mode         = .Point,
		emission_offset       = {},
		emission_spread       = {},
		enabled               = true,
		flipbook_blend_frames = false,
		flipbook_framerate    = {1, 30},
		flipbook_layout       = .None,
		flipbook_mode         = .Loop,
		flipbook_size_x       = 1,
		flipbook_size_y       = 1,
		flipbook_start_random = false,
		lifetime              = {2, 2},
		light_influence       = 0,
		locked_to_parent      = false,
		rate                  = 20,
		rotation              = {0, 0},
		rot_speed             = {0, 0},
		size                  = datatypes.NumberSequence_New(1),
		speed                 = {5, 5},
		spread_angle          = 0,
		squash                = datatypes.NumberSequence_New(0),
		time_scale            = 1,
		transparency          = datatypes.NumberSequence_New(0),
		zindex                = 0,
	}
	emitter.next_seed = 1
	return &emitter.object
}

particle_emitter2d_release_texture :: proc(emitter: ^ParticleEmitter2D) {
	if emitter == nil {return}
	if emitter.texture_image != nil {
		kineffi.Kine_Skia_Image_Destroy(emitter.texture_image)
		emitter.texture_image = nil
	}
	delete(emitter.texture_owned)
	emitter.texture_owned = ""
	emitter.texture_width = 0
	emitter.texture_height = 0
}

particle_emitter2d_measure_texture :: proc(emitter: ^ParticleEmitter2D) {
	if emitter.texture_image == nil {return}
	emitter.texture_width = int(kineffi.Kine_Skia_Image_GetWidth(emitter.texture_image))
	emitter.texture_height = int(kineffi.Kine_Skia_Image_GetHeight(emitter.texture_image))
}

particle_emitter2d_load_texture :: proc(emitter: ^ParticleEmitter2D) {
	if emitter == nil {return}
	particle_emitter2d_release_texture(emitter)
	if emitter.texture_content.uri == "" {return}

	temporary := ImageLabel_Init()
	resolved := assetstore.Resolve_Ugc_Asset(emitter.texture_content.uri, .Texture)
	if resolved != "" && resolved != emitter.texture_content.uri {
		temporary.owned_image = resolved
		temporary.image = resolved
		ImageLabel_Load_Image(&temporary, resolved)
	} else {
		ImageLabel_Load_Image(&temporary, emitter.texture_content.uri)
	}
	emitter.texture_image = temporary.stored_image
	emitter.texture_owned = temporary.owned_image
	particle_emitter2d_measure_texture(emitter)
	temporary.stored_image = nil
	temporary.owned_image = ""
}

particle_emitter2d_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	emitter := cast(^ParticleEmitter2D)object
	particle_emitter2d_release_texture(emitter)
	delete(emitter.texture_content.uri)
	datatypes.ColorSequence_Destroy(emitter.color)
	datatypes.NumberSequence_Destroy(emitter.size)
	datatypes.NumberSequence_Destroy(emitter.squash)
	datatypes.NumberSequence_Destroy(emitter.transparency)
	delete(emitter.particles)
	delete(emitter.draw_commands)
	delete(emitter.draw_states)
	Runtime_Shader_Destroy(&emitter.shader)
	if emitter.compiled_shader != nil {
		kineffi.Kine_Skia_RuntimeShader_Destroy(emitter.compiled_shader)
	}
	Object_Destroy(object)
	free(emitter)
}

particle_emitter2d_clone :: proc(source, destination: ^Object) {
	src := cast(^ParticleEmitter2D)source
	dst := cast(^ParticleEmitter2D)destination
	datatypes.ColorSequence_Destroy(dst.color)
	datatypes.NumberSequence_Destroy(dst.size)
	datatypes.NumberSequence_Destroy(dst.squash)
	datatypes.NumberSequence_Destroy(dst.transparency)
	delete(dst.texture_content.uri)
	particle_emitter2d_release_texture(dst)
	dst.settings = src.settings
	dst.color = datatypes.ColorSequence_Clone(src.color)
	dst.size = datatypes.NumberSequence_Clone(src.size)
	dst.squash = datatypes.NumberSequence_Clone(src.squash)
	dst.transparency = datatypes.NumberSequence_Clone(src.transparency)
	dst.texture_content = datatypes.Content_Clone(src.texture_content)
	dst.particles = nil
	delete(dst.draw_commands)
	dst.draw_commands = nil
	dst.texture_width = 0
	dst.texture_height = 0
	dst.emission_credit = 0
	dst.next_seed = src.next_seed
	Runtime_Shader_Clone(&src.shader, &dst.shader)
	particle_emitter2d_load_texture(dst)
}

particle_emitter2d_get :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	emitter := cast(^ParticleEmitter2D)object
	switch key {
	case "Acceleration":
		datatypes.Push_Vector2(L, types, emitter.acceleration)
	case "Blend":
		vm.PushNumber(L, f64(emitter.blend))
	case "Brightness":
		vm.PushNumber(L, f64(emitter.brightness))
	case "Color":
		datatypes.Push_ColorSequence(L, types, emitter.color)
	case "Drag":
		vm.PushNumber(L, f64(emitter.drag))
	case "EmissionAngle":
		vm.PushNumber(L, f64(emitter.emission_angle))
	case "EmissionMode":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleEmitter2DEmissionMode",
			i64(emitter.emission_mode),
		)
	case "EmissionOffset":
		datatypes.Push_Vector2(L, types, emitter.emission_offset)
	case "EmissionSpread":
		datatypes.Push_Vector2(L, types, emitter.emission_spread)
	case "Enabled":
		vm.PushBoolean(L, emitter.enabled)
	case "FlipbookBlendFrames":
		vm.PushBoolean(L, emitter.flipbook_blend_frames)
	case "FlipbookFramerate":
		datatypes.Push_NumberRange(L, types, emitter.flipbook_framerate)
	case "FlipbookLayout":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleFlipbookLayout",
			i64(emitter.flipbook_layout),
		)
	case "FlipbookMode":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ParticleFlipbookMode",
			i64(emitter.flipbook_mode),
		)
	case "FlipbookSizeX":
		vm.PushNumber(L, f64(emitter.flipbook_size_x))
	case "FlipbookSizeY":
		vm.PushNumber(L, f64(emitter.flipbook_size_y))
	case "FlipbookStartRandom":
		vm.PushBoolean(L, emitter.flipbook_start_random)
	case "Lifetime":
		datatypes.Push_NumberRange(L, types, emitter.lifetime)
	case "LightInfluence":
		vm.PushNumber(L, f64(emitter.light_influence))
	case "LockedToParent":
		vm.PushBoolean(L, emitter.locked_to_parent)
	case "Rate":
		vm.PushNumber(L, f64(emitter.rate))
	case "Rotation":
		datatypes.Push_NumberRange(L, types, emitter.rotation)
	case "RotSpeed":
		datatypes.Push_NumberRange(L, types, emitter.rot_speed)
	case "Size":
		datatypes.Push_NumberSequence(L, types, emitter.size)
	case "Speed":
		datatypes.Push_NumberRange(L, types, emitter.speed)
	case "SpreadAngle":
		vm.PushNumber(L, f64(emitter.spread_angle))
	case "Squash":
		datatypes.Push_NumberSequence(L, types, emitter.squash)
	case "TextureContent":
		datatypes.Push_Content(L, types, datatypes.Content_Clone(emitter.texture_content))
	case "TimeScale":
		vm.PushNumber(L, f64(emitter.time_scale))
	case "Transparency":
		datatypes.Push_NumberSequence(L, types, emitter.transparency)
	case "Shader":
		vm.PushString(L, emitter.shader.source)
	case "ShaderCompiled":
		vm.PushBoolean(L, emitter.shader.source != "" && emitter.compiled_shader != nil)
	case "ShaderError":
		vm.PushString(L, emitter.shader.last_error)
	case "ZIndex":
		vm.PushNumber(L, f64(emitter.zindex))
	case "Clear", "Emit":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

particle_emitter2d_set :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	emitter := cast(^ParticleEmitter2D)object
	switch key {
	case "Acceleration":
		value := datatypes.Arg_Vector2(L, index, types)
		if !particle_emitter2d_vector_finite(value) {
			_ = vm.RaiseError(L, "Acceleration must contain finite numbers")
			return true
		}
		emitter.acceleration = value
	case "Blend":
		emitter.blend = particle_emitter2d_number(L, index, 0, 1)
	case "Brightness":
		emitter.brightness = particle_emitter2d_number(L, index, 0, 100)
	case "Color":
		value := datatypes.ColorSequence_Clone(datatypes.Arg_ColorSequence(L, index, types))
		datatypes.ColorSequence_Destroy(emitter.color)
		emitter.color = value
	case "Drag":
		emitter.drag = particle_emitter2d_number(L, index, -1000, 1000)
	case "EmissionAngle":
		emitter.emission_angle = particle_emitter2d_number(L, index, -36000, 36000)
	case "EmissionMode":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleEmitter2DEmissionMode")
		emitter.emission_mode = enums.ParticleEmitter2DEmissionMode(item.value)
	case "EmissionOffset":
		value := datatypes.Arg_Vector2(L, index, types)
		if !particle_emitter2d_vector_finite(value) {
			_ = vm.RaiseError(L, "EmissionOffset must contain finite numbers")
			return true
		}
		emitter.emission_offset = {clamp(value.X, -1000, 1000), clamp(value.Y, -1000, 1000)}
	case "EmissionSpread":
		value := datatypes.Arg_Vector2(L, index, types)
		if !particle_emitter2d_vector_finite(value) {
			_ = vm.RaiseError(L, "EmissionSpread must contain finite numbers")
			return true
		}
		emitter.emission_spread = {clamp(value.X, 0, 1000), clamp(value.Y, 0, 1000)}
	case "Enabled":
		emitter.enabled = vm.ArgBoolean(L, index)
	case "FlipbookBlendFrames":
		emitter.flipbook_blend_frames = vm.ArgBoolean(L, index)
	case "FlipbookFramerate":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.flipbook_framerate = {clamp(value.Min, 0, 30), clamp(value.Max, 0, 30)}
	case "FlipbookLayout":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleFlipbookLayout")
		emitter.flipbook_layout = enums.ParticleFlipbookLayout(item.value)
	case "FlipbookMode":
		item := enums.Arg_Item(L, index, enum_registry, "ParticleFlipbookMode")
		emitter.flipbook_mode = enums.ParticleFlipbookMode(item.value)
	case "FlipbookSizeX":
		emitter.flipbook_size_x = int(particle_emitter2d_number(L, index, 1, 256))
	case "FlipbookSizeY":
		emitter.flipbook_size_y = int(particle_emitter2d_number(L, index, 1, 256))
	case "FlipbookStartRandom":
		emitter.flipbook_start_random = vm.ArgBoolean(L, index)
	case "Lifetime":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.lifetime = {clamp(value.Min, 0, 120), clamp(value.Max, 0, 120)}
	case "LightInfluence":
		emitter.light_influence = particle_emitter2d_number(L, index, 0, 1)
	case "LockedToParent":
		emitter.locked_to_parent = vm.ArgBoolean(L, index)
	case "Rate":
		emitter.rate = particle_emitter2d_number(L, index, 0, 100000)
	case "Rotation":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.rotation = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
	case "RotSpeed":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.rot_speed = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
	case "Size":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		datatypes.NumberSequence_Destroy(emitter.size)
		emitter.size = value
	case "Speed":
		value := datatypes.Arg_NumberRange(L, index, types)
		emitter.speed = {clamp(value.Min, -100000, 100000), clamp(value.Max, -100000, 100000)}
	case "SpreadAngle":
		emitter.spread_angle = particle_emitter2d_number(L, index, 0, 360)
	case "Squash":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		datatypes.NumberSequence_Destroy(emitter.squash)
		emitter.squash = value
	case "TextureContent":
		value := datatypes.Content_Clone(datatypes.Arg_Content_Or_Uri(L, index, types))
		particle_emitter2d_release_texture(emitter)
		delete(emitter.texture_content.uri)
		emitter.texture_content = value
		particle_emitter2d_load_texture(emitter)
	case "TimeScale":
		emitter.time_scale = particle_emitter2d_number(L, index, 0, 1)
	case "Transparency":
		value := datatypes.NumberSequence_Clone(datatypes.Arg_NumberSequence(L, index, types))
		datatypes.NumberSequence_Destroy(emitter.transparency)
		emitter.transparency = value
	case "Shader":
		if !particle_shader_set(L, &emitter.shader, index) {return true}
	case "ShaderCompiled", "ShaderError":
		_ = vm.RaiseError(L, "Shader status properties are read-only")
		return true
	case "ZIndex":
		emitter.zindex = int(particle_emitter2d_number(L, index, -10000, 10000))
	case:
		return false
	}
	gui_invalidate_draw(object)
	Gui_Render_Mark_Dirty()
	return true
}

particle_emitter2d_number :: proc(L: ^vm.State, index: int, minimum, maximum: f32) -> f32 {
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) || math.is_inf(value) {
		_ = vm.RaiseError(L, "ParticleEmitter2D expects a finite number")
		return minimum
	}
	return clamp(value, minimum, maximum)
}

particle_emitter2d_vector_finite :: proc(value: datatypes.Vector2) -> bool {
	return(
		!math.is_nan(value.X) &&
		!math.is_nan(value.Y) &&
		!math.is_inf(value.X) &&
		!math.is_inf(value.Y) \
	)
}

particle_emitter2d_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	types: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	emitter := cast(^ParticleEmitter2D)object
	switch method {
	case "Emit":
		count := 16
		if !vm.IsNoneOrNil(L, 2) {
			count = int(particle_emitter2d_number(L, 2, 0, PARTICLE_EMITTER_2D_LIMIT))
		}
		particle_emitter2d_emit(emitter, count)
	case "Clear":
		clear(&emitter.particles)
		emitter.emission_credit = 0
		gui_invalidate_draw(object)
		Gui_Render_Mark_Dirty()
	case:
		result, handled := particle_shader_namecall(L, &emitter.shader, method)
		if handled && (method == "SetUniform" || method == "RemoveUniform") {
			gui_invalidate_draw(object)
			Gui_Render_Mark_Dirty()
		}
		return result, handled
	}
	return 0, true
}

Register_ParticleEmitter2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ParticleEmitter2D_Class,
		particle_emitter2d_construct,
		particle_emitter2d_destroy,
		get = particle_emitter2d_get,
		set = particle_emitter2d_set,
		namecall = particle_emitter2d_namecall,
		clone = particle_emitter2d_clone,
		_step = particle_emitter2d_step,
		_step_phase = .Update,
		properties = []string {
			"Acceleration",
			"Blend",
			"Brightness",
			"Color",
			"Drag",
			"EmissionAngle",
			"EmissionMode",
			"EmissionOffset",
			"EmissionSpread",
			"Enabled",
			"FlipbookBlendFrames",
			"FlipbookFramerate",
			"FlipbookLayout",
			"FlipbookMode",
			"FlipbookSizeX",
			"FlipbookSizeY",
			"FlipbookStartRandom",
			"Lifetime",
			"LightInfluence",
			"LockedToParent",
			"Rate",
			"Rotation",
			"RotSpeed",
			"Size",
			"Speed",
			"SpreadAngle",
			"Squash",
			"TextureContent",
			"TimeScale",
			"Transparency",
			"ZIndex",
			"Shader",
			"ShaderCompiled",
			"ShaderError",
		},
		methods = []string {
			"Clear",
			"Emit",
			"SetUniform",
			"GetUniform",
			"GetUniforms",
			"RemoveUniform",
		},
	)
}

particle_emitter2d_rotate_components :: proc(
	value: datatypes.Vector2,
	sine, cosine: f32,
) -> datatypes.Vector2 {
	return {value.X * cosine - value.Y * sine, value.X * sine + value.Y * cosine}
}

particle_emitter2d_parent_transform :: proc(
	parent: ^Object,
	ctx: ^Class_Step_Context = nil,
) -> (
	center: datatypes.Vector2,
	size: datatypes.Vector2,
	rotation: f32,
	ok: bool,
) {
	if parent == nil || parent.destroyed || !Is_A_Class(parent, &GuiObject_Class) {
		return {}, {}, 0, false
	}
	gui := cast(^GuiObject)parent
	x, y, width, height: f32
	if ctx != nil {
		x, y, width, height = GuiObject_get_absolute_transform(parent, ctx)
	} else if gui.base_solved && gui.resolved_size_valid {
		x, y = gui.absolute_position.X, gui.absolute_position.Y
		width, height = gui.absolute_size.X, gui.absolute_size.Y
	} else {
		layout_context := Class_Step_Context {
			viewport_width  = gui_layout_last_width,
			viewport_height = gui_layout_last_height,
		}
		x, y, width, height = GuiObject_get_absolute_transform(parent, &layout_context)
	}
	return {x + width * 0.5, y + height * 0.5},
		{max(0, width), max(0, height)},
		f32(gui.rotation) * PARTICLE_EMITTER_2D_DEGREES,
		true
}

particle_emitter2d_hash :: proc(seed, salt: u32) -> u32 {
	hash := seed ~ (salt * 0x9e3779b9)
	hash = (hash ~ (hash >> 16)) * 0x7feb352d
	hash = (hash ~ (hash >> 15)) * 0x846ca68b
	return hash ~ (hash >> 16)
}

particle_emitter2d_random_signed :: proc(seed: u32, salt: u32) -> f32 {
	value := f32(particle_emitter2d_hash(seed, salt) >> 8)
	return value * (2.0 / 16777215.0) - 1.0
}

particle_emitter2d_sequence_at :: proc(
	sequence: datatypes.NumberSequence,
	time: f32,
	seed: u32,
	salt: u32,
) -> f32 {
	if len(sequence.Keypoints) == 0 {return 0}
	t := clamp(time, 0, 1)
	first := sequence.Keypoints[0]
	first_value := first.Value + first.Envelope * particle_emitter2d_random_signed(seed, salt + 1)
	if t <= first.Time {return first_value}
	last_index := len(sequence.Keypoints) - 1
	last := sequence.Keypoints[last_index]
	last_value :=
		last.Value +
		last.Envelope * particle_emitter2d_random_signed(seed, salt + u32(last_index) + 1)
	if t >= last.Time {return last_value}
	for index in 0 ..< last_index {
		a := sequence.Keypoints[index]
		b := sequence.Keypoints[index + 1]
		if t >= a.Time && t <= b.Time {
			a_value :=
				a.Value +
				a.Envelope * particle_emitter2d_random_signed(seed, salt + u32(index) + 1)
			b_value :=
				b.Value +
				b.Envelope * particle_emitter2d_random_signed(seed, salt + u32(index) + 2)
			span := b.Time - a.Time
			alpha: f32 = 0
			if span > 0 {alpha = (t - a.Time) / span}
			return a_value + (b_value - a_value) * alpha
		}
	}
	return last_value
}

particle_emitter2d_sample_range :: proc(value: datatypes.NumberRange) -> f32 {
	return value.Min + rand.float32() * (value.Max - value.Min)
}

particle_emitter2d_spawn :: proc(
	emitter: ^ParticleEmitter2D,
	count: int,
	ctx: ^Class_Step_Context = nil,
) {
	if emitter == nil || count <= 0 || len(emitter.particles) >= PARTICLE_EMITTER_2D_LIMIT {return}
	center, size, rotation, ok := particle_emitter2d_parent_transform(emitter.parent, ctx)
	if !ok {return}
	parent_sin := f32(math.sin(f64(rotation)))
	parent_cos := f32(math.cos(f64(rotation)))
	spread := emitter.emission_spread
	offset := datatypes.Vector2 {
		emitter.emission_offset.X * size.X,
		emitter.emission_offset.Y * size.Y,
	}
	for _ in 0 ..< min(count, PARTICLE_EMITTER_2D_LIMIT - len(emitter.particles)) {
		lifetime := particle_emitter2d_sample_range(emitter.lifetime)
		if lifetime <= 0 {continue}
		local_position := offset
		if emitter.emission_mode == .Point {
			theta := rand.float32() * f32(2 * math.PI)
			radius := math.sqrt(f64(rand.float32()))
			local_position.X += f32(math.cos(f64(theta))) * f32(radius) * spread.X * size.X * 0.5
			local_position.Y += f32(math.sin(f64(theta))) * f32(radius) * spread.Y * size.Y * 0.5
		} else {
			half_width := size.X * (0.5 + spread.X * 0.5)
			half_height := size.Y * (0.5 + spread.Y * 0.5)
			local_position.X += (rand.float32() * 2 - 1) * half_width
			local_position.Y += (rand.float32() * 2 - 1) * half_height
		}
		angle :=
			(emitter.emission_angle + (rand.float32() - 0.5) * emitter.spread_angle) *
			PARTICLE_EMITTER_2D_DEGREES
		direction := datatypes.Vector2{f32(math.sin(f64(angle))), -f32(math.cos(f64(angle)))}
		speed := particle_emitter2d_sample_range(emitter.speed)
		emitter.next_seed += 1
		seed := emitter.next_seed
		start_frame := 0
		if emitter.flipbook_start_random {
			grid := particle_emitter2d_grid(emitter)
			start_frame = rand.int_max(max(1, int(grid.X) * int(grid.Y)))
		}
		// Particle positions remain parent-local. Unlocked particles are
		// transformed into the new parent-local frame each update so they
		// remain at their previous canvas-space position when the parent moves.
		position := local_position
		append(
			&emitter.particles,
			ParticleEmitter2D_Particle {
				position = position,
				velocity = {direction.X * speed, direction.Y * speed},
				parent_center = center,
				parent_rotation = rotation,
				parent_sin = parent_sin,
				parent_cos = parent_cos,
				lifetime = lifetime,
				rotation = particle_emitter2d_sample_range(emitter.rotation),
				rot_speed = particle_emitter2d_sample_range(emitter.rot_speed),
				flipbook_fps = particle_emitter2d_sample_range(emitter.flipbook_framerate),
				flipbook_start = start_frame,
				variation_seed = seed,
			},
		)
	}
}

particle_emitter2d_emit :: proc(emitter: ^ParticleEmitter2D, count: int) {
	particle_emitter2d_spawn(emitter, count)
	if emitter != nil && len(emitter.particles) > 0 {
		gui_invalidate_draw(&emitter.object)
		Gui_Render_Mark_Dirty()
	}
}

particle_emitter2d_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	if object == nil || object.destroyed || ctx == nil {return}
	emitter := cast(^ParticleEmitter2D)object
	delta_time := max(f32(0), ctx.delta_time * emitter.time_scale)
	if delta_time <= 0 {return}
	emitter.shader_time += delta_time
	if len(emitter.particles) == 0 && (!emitter.enabled || emitter.rate <= 0) {return}

	center, _, parent_rotation, parent_ok := particle_emitter2d_parent_transform(
		emitter.parent,
		ctx,
	)
	parent_sin := f32(math.sin(f64(parent_rotation)))
	parent_cos := f32(math.cos(f64(parent_rotation)))
	drag_retention: f32 = 1
	if emitter.drag != 0 {
		drag_retention = f32(math.pow(0.5, f64(delta_time / emitter.drag)))
	}

	particle_count := len(emitter.particles)
	survivors := 0
	for index in 0 ..< particle_count {
		particle := emitter.particles[index]
		particle.age += delta_time
		if particle.age >= particle.lifetime {continue}

		if !emitter.locked_to_parent && parent_ok {
			if particle.parent_center != center || particle.parent_rotation != parent_rotation {
				old_world_offset := particle_emitter2d_rotate_components(
					particle.position,
					particle.parent_sin,
					particle.parent_cos,
				)
				old_world_position := datatypes.Vector2 {
					particle.parent_center.X + old_world_offset.X,
					particle.parent_center.Y + old_world_offset.Y,
				}
				new_relative := datatypes.Vector2 {
					old_world_position.X - center.X,
					old_world_position.Y - center.Y,
				}
				particle.position = particle_emitter2d_rotate_components(
					new_relative,
					-parent_sin,
					parent_cos,
				)
				world_velocity := particle_emitter2d_rotate_components(
					particle.velocity,
					particle.parent_sin,
					particle.parent_cos,
				)
				particle.velocity = particle_emitter2d_rotate_components(
					world_velocity,
					-parent_sin,
					parent_cos,
				)
				particle.rotation +=
					(particle.parent_rotation - parent_rotation) / PARTICLE_EMITTER_2D_DEGREES
				particle.parent_center = center
				particle.parent_rotation = parent_rotation
				particle.parent_sin = parent_sin
				particle.parent_cos = parent_cos
			}
		} else if parent_ok {
			// Keep the reference frame current while locked so toggling
			// LockedToParent off later does not snap particles back to spawn.
			particle.parent_center = center
			particle.parent_rotation = parent_rotation
			particle.parent_sin = parent_sin
			particle.parent_cos = parent_cos
		}

		particle.velocity.X += emitter.acceleration.X * delta_time
		particle.velocity.Y += emitter.acceleration.Y * delta_time
		if emitter.drag != 0 {
			particle.velocity.X *= drag_retention
			particle.velocity.Y *= drag_retention
		}
		particle.position.X += particle.velocity.X * delta_time
		particle.position.Y += particle.velocity.Y * delta_time
		particle.rotation += particle.rot_speed * delta_time
		emitter.particles[survivors] = particle
		survivors += 1
	}
	resize(&emitter.particles, survivors)

	if emitter.enabled && emitter.rate > 0 && parent_ok {
		emitter.emission_credit += emitter.rate * delta_time
		count := int(emitter.emission_credit)
		emitter.emission_credit -= f32(count)
		if count > 0 {particle_emitter2d_spawn(emitter, count, ctx)}
	}
}

particle_emitter2d_grid :: proc(emitter: ^ParticleEmitter2D) -> datatypes.Vector2 {
	if emitter == nil {return {1, 1}}
	switch emitter.flipbook_layout {
	case .None:
		return {1, 1}
	case .Grid2x2:
		return {2, 2}
	case .Grid4x4:
		return {4, 4}
	case .Grid8x8:
		return {8, 8}
	case .Custom:
		return {f32(max(1, emitter.flipbook_size_x)), f32(max(1, emitter.flipbook_size_y))}
	}
	return {1, 1}
}

particle_emitter2d_frame :: proc(
	emitter: ^ParticleEmitter2D,
	particle: ParticleEmitter2D_Particle,
	frame_count: int,
	step: int,
) -> int {
	if frame_count <= 1 {return 0}
	switch emitter.flipbook_mode {
	case .Loop:
		return (particle.flipbook_start + step) % frame_count
	case .OneShot:
		return min(particle.flipbook_start + step, frame_count - 1)
	case .PingPong:
		period := max(1, (frame_count - 1) * 2)
		position := (particle.flipbook_start + step) % period
		return min(position, period - position)
	case .Random:
		return int(particle_emitter2d_hash(particle.variation_seed, u32(step)) % u32(frame_count))
	}
	return 0
}

particle_emitter2d_queue_draw :: proc(
	emitter: ^ParticleEmitter2D,
	x, y: f32,
	half_size: f32,
	squash: f32,
	rotation: f32,
	color: datatypes.Color3,
	opacity: f32,
	frame: int,
	grid_x, grid_y: int,
	state: kineffi.KineSkiaParticleState,
	shaded: bool,
) {
	textured :=
		emitter.texture_image != nil && emitter.texture_width > 0 && emitter.texture_height > 0
	if opacity <= 0 || half_size <= 0 || (!textured && !shaded) {return}
	if shaded {append(&emitter.draw_states, state)}
	frame_width := f32(emitter.texture_width) / f32(grid_x)
	frame_height := f32(emitter.texture_height) / f32(grid_y)
	frame_index := frame % (grid_x * grid_y)
	blend_mode := i32(3)
	if emitter.blend >= 0.5 {blend_mode = 12}
	append(
		&emitter.draw_commands,
		kineffi.KineSkiaParticleDraw {
			src_x = f32(frame_index % grid_x) * frame_width,
			src_y = f32(frame_index / grid_x) * frame_height,
			src_width = frame_width,
			src_height = frame_height,
			x = x,
			y = y,
			half_size = half_size,
			scale_x = max(f32(0), 1 - squash),
			scale_y = max(f32(0), 1 + squash),
			rotation = rotation,
			red = color.R,
			green = color.G,
			blue = color.B,
			opacity = clamp(opacity, 0, 1),
			blend_mode = blend_mode,
			brightness = emitter.brightness,
		},
	)
}

ParticleEmitter2D_Render_Children :: proc(parent_object: ^Object, ctx: ^Class_Step_Context) {
	if parent_object == nil ||
	   ctx == nil ||
	   ctx.renderer == nil ||
	   ctx.renderer.SkiaSurface == nil ||
	   !Is_A_Class(parent_object, &GuiObject_Class) {return}
	parent := cast(^GuiObject)parent_object
	if !GuiObject_effectively_visible(parent) {return}
	if len(parent_object.children) == 0 {return}
	center, _, _, ok := particle_emitter2d_parent_transform(parent_object, ctx)
	if !ok {return}
	emitters: [dynamic]^ParticleEmitter2D
	defer delete(emitters)
	for child in parent_object.children {
		if child == nil ||
		   child.destroyed ||
		   !Is_A_Class(child, &ParticleEmitter2D_Class) {continue}
		append(&emitters, cast(^ParticleEmitter2D)child)
	}
	for i := 1; i < len(emitters); i += 1 {
		current := emitters[i]
		j := i - 1
		for j >= 0 && emitters[j].zindex > current.zindex {
			emitters[j + 1] = emitters[j]
			j -= 1
		}
		emitters[j + 1] = current
	}
	for emitter in emitters {
		shaded := particle_emitter2d_update_shader(emitter)
		if emitter.texture_image == nil && !shaded {continue}
		if len(emitter.particles) == 0 {
			// Keep the GUI uncached while rate-based emission is active. The
			// first particle may not exist until a later update tick.
			if emitter.enabled && emitter.rate > 0 {ctx.gui_dynamic = true}
			continue
		}
		ctx.gui_dynamic = true
		if emitter.texture_width <= 0 {particle_emitter2d_measure_texture(emitter)}
		clear(&emitter.draw_commands)
		clear(&emitter.draw_states)
		grid := particle_emitter2d_grid(emitter)
		grid_x := int(grid.X)
		grid_y := int(grid.Y)
		frame_count := max(1, grid_x * grid_y)
		for particle in emitter.particles {
			age := clamp(particle.age / max(particle.lifetime, 0.0001), 0, 1)
			size := particle_emitter2d_sequence_at(emitter.size, age, particle.variation_seed, 101)
			transparency := particle_emitter2d_sequence_at(
				emitter.transparency,
				age,
				particle.variation_seed,
				211,
			)
			squash := particle_emitter2d_sequence_at(
				emitter.squash,
				age,
				particle.variation_seed,
				307,
			)
			if size <= 0 || math.is_nan(size) || math.is_inf(size) {continue}
			opacity := 1 - clamp(transparency, 0, 1)
			if opacity <= 0 {continue}
			tint := datatypes.ColorSequence_At(emitter.color, age)
			position := datatypes.Vector2 {
				center.X + particle.position.X,
				center.Y + particle.position.Y,
			}
			particle_extent := size * max(math.abs(1 - squash), math.abs(1 + squash))
			if ctx.viewport_width > 0 &&
			   ctx.viewport_height > 0 &&
			   (position.X + particle_extent < 0 ||
					   position.X - particle_extent > f32(ctx.viewport_width) ||
					   position.Y + particle_extent < 0 ||
					   position.Y - particle_extent > f32(ctx.viewport_height)) {
				continue
			}
			// The GUI canvas already carries the parent's rotation transform.
			// Only the particle's local rotation belongs in this draw transform.
			rotation := particle.rotation
			state := kineffi.KineSkiaParticleState {
				age      = age,
				lifetime = particle.lifetime,
				seed     = particle_emitter2d_random_signed(particle.variation_seed, 401) * 0.5 + 0.5,
				time     = emitter.shader_time,
			}
			if particle.flipbook_fps <= 0 || frame_count == 1 {
				frame := particle.flipbook_start % frame_count
				particle_emitter2d_queue_draw(
					emitter,
					position.X,
					position.Y,
					size,
					squash,
					rotation,
					tint,
					opacity,
					frame,
					grid_x,
					grid_y,
					state,
					shaded,
				)
				continue
			}
			step_time := particle.age * particle.flipbook_fps
			step := int(math.floor(f64(step_time)))
			fraction := step_time - f32(step)
			frame := particle_emitter2d_frame(emitter, particle, frame_count, step)
			if emitter.flipbook_blend_frames && fraction > 0.001 {
				next_frame := particle_emitter2d_frame(emitter, particle, frame_count, step + 1)
				particle_emitter2d_queue_draw(
					emitter,
					position.X,
					position.Y,
					size,
					squash,
					rotation,
					tint,
					opacity * (1 - fraction),
					frame,
					grid_x,
					grid_y,
					state,
					shaded,
				)
				particle_emitter2d_queue_draw(
					emitter,
					position.X,
					position.Y,
					size,
					squash,
					rotation,
					tint,
					opacity * fraction,
					next_frame,
					grid_x,
					grid_y,
					state,
					shaded,
				)
			} else {
				particle_emitter2d_queue_draw(
					emitter,
					position.X,
					position.Y,
					size,
					squash,
					rotation,
					tint,
					opacity,
					frame,
					grid_x,
					grid_y,
					state,
					shaded,
				)
			}
		}
		if shaded {
			if len(emitter.draw_commands) > 0 {
				kineffi.Kine_Skia_Surface_DrawShaderParticles(
					ctx.renderer.SkiaSurface,
					emitter.compiled_shader,
					emitter.texture_image,
					&emitter.draw_commands[0],
					&emitter.draw_states[0],
					uintptr(len(emitter.draw_commands)),
				)
			}
		} else if len(emitter.draw_commands) > 0 {
			kineffi.Kine_Skia_Surface_DrawParticleBatch(
				ctx.renderer.SkiaSurface,
				emitter.texture_image,
				&emitter.draw_commands[0],
				uintptr(len(emitter.draw_commands)),
			)
		}
	}
}
