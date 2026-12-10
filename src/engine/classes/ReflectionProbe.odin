package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

ReflectionProbe_Class := Class_Info {
	name   = "ReflectionProbe",
	parent = &Instance_Class,
}

ReflectionProbe :: struct {
	using object:     Object,
	enabled:          bool,
	box_projection:   bool,
	resolution:       f32,
	intensity:        f32,
	blend_distance:   f32,
	refresh_interval: f32,
	revision:         u32,
	native_id:        i32,
	native_context:   ^kineffi.KineFilamentContext,
}

ReflectionProbe_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	probe := new(ReflectionProbe)
	probe.object = Object_Init(&ReflectionProbe_Class, "ReflectionProbe")
	probe.enabled = true
	probe.box_projection = true
	probe.resolution = 256
	probe.intensity = 1
	probe.blend_distance = 2
	return &probe.object
}

reflection_probe_remove_native :: proc(probe: ^ReflectionProbe, renderer: ^Renderer_Object) {
	if probe.native_id <= 0 {return}
	if renderer != nil && renderer.Filament != nil && renderer.Filament == probe.native_context {
		kineffi.Kine_Filament_RemoveReflectionProbe(renderer.Filament, probe.native_id)
	}
	probe.native_id = 0
	probe.native_context = nil
}

ReflectionProbe_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	probe := cast(^ReflectionProbe)object
	reflection_probe_remove_native(probe, renderer)
	Object_Destroy(object)
	free(probe)
}

ReflectionProbe_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	probe := cast(^ReflectionProbe)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, probe.enabled)
	case "BoxProjection":
		vm.PushBoolean(L, probe.box_projection)
	case "Resolution":
		vm.PushNumber(L, f64(probe.resolution))
	case "Intensity":
		vm.PushNumber(L, f64(probe.intensity))
	case "BlendDistance":
		vm.PushNumber(L, f64(probe.blend_distance))
	case "RefreshInterval":
		vm.PushNumber(L, f64(probe.refresh_interval))
	case:
		return false
	}
	return true
}

ReflectionProbe_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	probe := cast(^ReflectionProbe)object
	switch key {
	case "Enabled":
		probe.enabled = vm.ArgBoolean(L, index)
		return true
	case "BoxProjection":
		probe.box_projection = vm.ArgBoolean(L, index)
		return true
	}
	field: ^f32
	switch key {
	case "Resolution":
		field = &probe.resolution
	case "Intensity":
		field = &probe.intensity
	case "BlendDistance":
		field = &probe.blend_distance
	case "RefreshInterval":
		field = &probe.refresh_interval
	case:
		return false
	}
	value := f32(vm.ArgNumber(L, index))
	if math.is_nan(value) || math.is_inf(value) {
		_ = vm.RaiseError(L, "ReflectionProbe settings must be finite numbers")
		return true
	}
	if key == "Resolution" {
		resolution := f32(32)
		for resolution < value && resolution < 512 {resolution *= 2}
		value = resolution
	}
	field^ = max(value, 0)
	return true
}

ReflectionProbe_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	probe := cast(^ReflectionProbe)object
	if method == "Refresh" {
		probe.revision += 1
		return 0, true
	}
	return 0, false
}

ReflectionProbe_clone :: proc(source: ^Object, destination: ^Object) {
	src, dst := cast(^ReflectionProbe)source, cast(^ReflectionProbe)destination
	dst.enabled = src.enabled
	dst.box_projection = src.box_projection
	dst.resolution = src.resolution
	dst.intensity = src.intensity
	dst.blend_distance = src.blend_distance
	dst.refresh_interval = src.refresh_interval
}

ReflectionProbe_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	probe := cast(^ReflectionProbe)object
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	filament := ctx.renderer.Filament
	if probe.native_context != filament {
		probe.native_id = 0
		probe.native_context = filament
	}
	part: ^Part
	if probe.parent != nil && Is_A(probe.parent, "Part") && light_is_in_workspace(probe.parent) {
		part = cast(^Part)probe.parent
	}
	if part == nil || !probe.enabled {
		reflection_probe_remove_native(probe, ctx.renderer)
		return
	}
	c := part.cframe
	desc := kineffi.KineReflectionProbeDesc {
		position        = {c.x, c.y, c.z},
		rotation        = {
			f32(c.r00),
			f32(c.r01),
			f32(c.r02),
			f32(c.r10),
			f32(c.r11),
			f32(c.r12),
			f32(c.r20),
			f32(c.r21),
			f32(c.r22),
		},
		halfExtents     = {f32(part.size.x * 0.5), f32(part.size.y * 0.5), f32(part.size.z * 0.5)},
		intensity       = probe.intensity,
		blendDistance   = probe.blend_distance,
		refreshInterval = probe.refresh_interval,
		resolution      = i32(probe.resolution),
		revision        = probe.revision,
		enabled         = true,
		boxProjection   = probe.box_projection,
	}
	probe.native_id = kineffi.Kine_Filament_SetReflectionProbe(filament, probe.native_id, &desc)
	probe.native_context = filament
}

Register_ReflectionProbe :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ReflectionProbe_Class,
		ReflectionProbe_construct,
		ReflectionProbe_destroy,
		get = ReflectionProbe_get,
		set = ReflectionProbe_set,
		_step = ReflectionProbe_step,
		_step_phase = .Render_3D,
		clone = ReflectionProbe_clone,
		namecall = ReflectionProbe_namecall,
		properties = []string {
			"BlendDistance",
			"BoxProjection",
			"Enabled",
			"Intensity",
			"RefreshInterval",
			"Resolution",
		},
		methods = {"Refresh"},
	)
}
