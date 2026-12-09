package classes

// Wire-based audio API: AudioPlayer, AudioEmitter, AudioListener,
// AudioDeviceOutput/Input, Wire, AudioFader, the Audio* effects and
// AudioAnalyzer. The legacy SoundGroup and *SoundEffect classes share the
// same machinery (see SoundLegacy.odin).
//
// Every audio instance owns one audio.Node. Wires attach a source node's
// fan-out bus to a target node's input bus. Emitters and listeners in the
// same AudioInteractionGroup are paired through per-pair Spatial nodes whose
// gain and pan are recomputed each frame from their parents' positions.
//
// Instances reference each other (wires, Sound.SoundGroup, the SoundService
// listener object) through raw pointers. Audio_Object_Released clears every
// such pointer when an instance is freed, so pointers seen here are live.

import audio "../audio"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import assetstore "../assetstore"
import "core:math"
import "core:slice"
import "core:strings"

AUDIO_MAX_PARAMS :: 20
AUDIO_SPECTRUM_BINS :: audio.ANALYZER_WINDOW / 2

AUDIO_SLOT_NONE :: -1 // stored on the instance only
AUDIO_SLOT_GAIN :: -2 // node output gain
AUDIO_SLOT_BYPASS :: -3 // node bypass
AUDIO_SLOT_WINDOW :: -4 // AudioWindowSize -> pitch shifter window seconds

Audio_Role :: enum u8 {
	Effect,
	Player,
	Emitter,
	Listener,
	Device_Output,
	Device_Input,
	Analyzer,
	Sound_Effect,
	Sound_Group,
}

Audio_Param_Kind :: enum u8 {
	Number,
	Decibel, // property in dB, node slot receives a linear gain
	Boolean,
	Enum,
	Range, // NumberRange; slot receives Min, slot2 receives Max
	Instance,
}

Audio_Param :: struct {
	name:      string,
	kind:      Audio_Param_Kind,
	default:   f64,
	min, max:  f64,
	slot:      int,
	slot2:     int,
	enum_name: string,
	range_min: f64,
	range_max: f64,
	class_name: string, // Instance params: required class name ("" = any)
}

Audio_Constant :: struct {
	slot:  int,
	value: f32,
}

Audio_Class_Spec :: struct {
	info:      ^Class_Info,
	role:      Audio_Role,
	node_kind: audio.Node_Kind,
	sidechain: bool,
	inputs:    []string,
	outputs:   []string,
	params:    []Audio_Param,
	constants: []Audio_Constant,
}

Audio_Spatial_Pair :: struct {
	listener: ^AudioInstance,
	spatial:  ^audio.Node,
	gain:     f64,
}

Audio_Chain_Signature :: struct {
	nodes: [12]rawptr,
	count: int,
}

AudioInstance :: struct {
	using object:      Object,
	spec:              ^Audio_Class_Spec,
	values:            [AUDIO_MAX_PARAMS]f64,
	ranges:            [AUDIO_MAX_PARAMS]datatypes.NumberRange,
	refs:              [AUDIO_MAX_PARAMS]^Object,
	node:              ^audio.Node,
	wiring_changed:    ^signals.Signal,

	// AudioPlayer
	asset:             string,
	sound:             audio.Sound,
	sound_routed:      bool,
	playing:           bool,
	last_cursor:       f64,
	ended_event:       ^signals.Signal,
	looped_event:      ^signals.Signal,

	// AudioEmitter / AudioListener
	interaction_group: string,
	curve:             [dynamic][2]f64,
	pairs:             [dynamic]Audio_Spatial_Pair,

	// AudioDeviceOutput
	endpoint_bus:      int,

	// AudioDeviceInput
	access_list:       [dynamic]i64,

	// SoundGroup / SoundEffect
	chain:             Audio_Chain_Signature,
	entry:             ^audio.Node,
}

Wire_Class := Class_Info {
	name   = "Wire",
	parent = &Instance_Class,
}

Wire :: struct {
	using object:       Object,
	source:             ^Object,
	target:             ^Object,
	source_name:        string,
	target_name:        string,
	link_source:        ^AudioInstance,
	link_target:        ^AudioInstance,
	link_source_node:   ^audio.Node,
	link_target_node:   ^audio.Node,
	link_target_bus:    int,
	link_bus:           int,
	connected:          bool,
	pending_unlink:     ^AudioInstance, // survivor to notify after a release
	pending_unlink_pin: string,
}

// Live audio instances and wires. Maintained by construct/destroy.
audio_instances: map[^AudioInstance]struct{}
audio_wires: [dynamic]^Wire
audio_sounds: map[^Sound]struct{}

// SoundService state shared with Sound stepping.
Audio_Listener_State :: struct {
	kind:   enums.ListenerType,
	cframe: datatypes.CFrame,
	object: ^Object,
}
audio_listener: Audio_Listener_State
audio_rolloff_scale: f64 = 1
// Installed by the Players service; returns the local Player or nil.
audio_local_player_proc: proc() -> ^Object

// ---------------------------------------------------------------- specs

audio_param_number :: proc(name: string, default, lo, hi: f64, slot := AUDIO_SLOT_NONE) -> Audio_Param {
	return {name = name, kind = .Number, default = default, min = lo, max = hi, slot = slot, slot2 = AUDIO_SLOT_NONE}
}

audio_param_db :: proc(name: string, default, lo, hi: f64, slot: int) -> Audio_Param {
	return {name = name, kind = .Decibel, default = default, min = lo, max = hi, slot = slot, slot2 = AUDIO_SLOT_NONE}
}

audio_param_bool :: proc(name: string, default: bool, slot := AUDIO_SLOT_NONE) -> Audio_Param {
	return {name = name, kind = .Boolean, default = default ? 1 : 0, min = 0, max = 1, slot = slot, slot2 = AUDIO_SLOT_NONE}
}

audio_param_enum :: proc(name, enum_name: string, default: f64, slot := AUDIO_SLOT_NONE) -> Audio_Param {
	return {name = name, kind = .Enum, default = default, enum_name = enum_name, slot = slot, slot2 = AUDIO_SLOT_NONE}
}

audio_param_range :: proc(name: string, lo, hi: f64, slot := AUDIO_SLOT_NONE, slot2 := AUDIO_SLOT_NONE) -> Audio_Param {
	return {name = name, kind = .Range, range_min = lo, range_max = hi, slot = slot, slot2 = slot2, min = 0, max = 1e9}
}

audio_param_instance :: proc(name: string, class_name: string) -> Audio_Param {
	return {name = name, kind = .Instance, slot = AUDIO_SLOT_NONE, slot2 = AUDIO_SLOT_NONE, class_name = class_name}
}

AUDIO_BYPASS :: Audio_Param {
	name  = "Bypass",
	kind  = .Boolean,
	min   = 0,
	max   = 1,
	slot  = AUDIO_SLOT_BYPASS,
	slot2 = AUDIO_SLOT_NONE,
}

AUDIO_INPUT_PINS := []string{"Input"}
AUDIO_OUTPUT_PINS := []string{"Output"}
AUDIO_NO_PINS := []string{}
AUDIO_SIDECHAIN_PINS := []string{"Input", "Sidechain"}

audio_find_param :: proc(spec: ^Audio_Class_Spec, name: string) -> (^Audio_Param, int, bool) {
	if spec == nil {return nil, -1, false}
	for &param, index in spec.params {
		if param.name == name {return &param, index, true}
	}
	return nil, -1, false
}

audio_spec_of :: proc(object: ^Object) -> ^Audio_Class_Spec {
	if object == nil {return nil}
	for class := object.class; class != nil; class = class.parent {
		if spec, ok := audio_specs[class]; ok {return spec}
	}
	return nil
}

audio_specs: map[^Class_Info]^Audio_Class_Spec

audio_register :: proc(
	registry: ^Registry,
	spec: ^Audio_Class_Spec,
	creatable := true,
	extra_properties: []string = nil,
	extra_methods: []string = nil,
	extra_events: []string = nil,
) {
	audio_specs[spec.info] = spec
	properties := make([dynamic]string, 0, len(spec.params) + len(extra_properties))
	for param in spec.params {append(&properties, param.name)}
	for name in extra_properties {append(&properties, name)}
	methods := make([dynamic]string, 0, 8)
	events := make([dynamic]string, 0, 4)
	if spec.role != .Sound_Effect && spec.role != .Sound_Group {
		append(&methods, "GetConnectedWires", "GetInputPins", "GetOutputPins")
		append(&events, "WiringChanged")
	}
	for name in extra_methods {append(&methods, name)}
	for name in extra_events {append(&events, name)}
	Register_Class(
		registry,
		spec.info,
		audio_instance_construct,
		audio_instance_destroy,
		construct_with_ctx = audio_instance_construct_with_spec,
		construct_ctx = spec,
		creatable = creatable,
		get = audio_instance_get,
		set = audio_instance_set,
		namecall = audio_instance_namecall,
		_step = audio_instance_step,
		_step_phase = .Update,
		clone = audio_instance_clone,
		properties = properties[:],
		methods = methods[:],
		events = events[:],
	)
}

// ---------------------------------------------------------------- lifecycle

// Unused: every audio class registers construct_with_ctx with its spec.
audio_instance_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	return nil
}

audio_instance_construct_with_spec :: proc(
	ctx: rawptr,
	renderer: ^Renderer_Object,
	data_model: rawptr,
) -> ^Object {
	spec := cast(^Audio_Class_Spec)ctx
	a := new(AudioInstance)
	a.object = Object_Init(spec.info, spec.info.name)
	a.endpoint_bus = -1
	_ = audio_instance_bind(a)
	return &a.object
}

@(private = "file")
audio_instance_bind :: proc(a: ^AudioInstance) -> bool {
	if a.spec != nil {return true}
	spec := audio_spec_of(&a.object)
	if spec == nil {return false}
	a.spec = spec
	for param, index in spec.params {
		a.values[index] = param.default
		if param.kind == .Range {
			a.ranges[index] = {f32(param.range_min), f32(param.range_max)}
		}
	}
	audio_instances[a] = {}
	return true
}

audio_instance_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	a := cast(^AudioInstance)object
	delete_key(&audio_instances, a)
	audio_instance_release_pairs(a)
	if a.spec != nil && a.spec.role == .Player {
		if audio.is_loaded(&a.sound) {audio.unload_sound(&a.sound)}
	}
	audio.node_destroy(a.node)
	a.node = nil
	delete(a.asset)
	delete(a.interaction_group)
	delete(a.curve)
	delete(a.pairs)
	delete(a.access_list)
	if a.wiring_changed != nil {signals.Destroy(a.wiring_changed)}
	if a.ended_event != nil {signals.Destroy(a.ended_event)}
	if a.looped_event != nil {signals.Destroy(a.looped_event)}
	Object_Destroy(object)
	free(a)
}

audio_instance_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^AudioInstance)source
	dst := cast(^AudioInstance)destination
	_ = audio_instance_bind(src)
	_ = audio_instance_bind(dst)
	dst.values = src.values
	dst.ranges = src.ranges
	dst.refs = src.refs
	dst.asset = strings.clone(src.asset)
	dst.interaction_group = strings.clone(src.interaction_group)
	for point in src.curve {append(&dst.curve, point)}
	for id in src.access_list {append(&dst.access_list, id)}
	audio_instance_apply(dst)
}

@(private = "file")
audio_instance_ensure_node :: proc(a: ^AudioInstance) -> ^audio.Node {
	if a.node != nil {return a.node}
	if !audio_instance_bind(a) {return nil}
	a.node = audio.node_create(a.spec.node_kind, a.spec.sidechain)
	if a.node == nil {return nil}
	audio_instance_apply(a)
	return a.node
}

@(private = "file")
window_seconds :: proc(size: f64) -> f32 {
	switch int(size) {
	case 0: return 0.03
	case 2: return 0.12
	}
	return 0.06
}

// Push every parameter to the node.
audio_instance_apply :: proc(a: ^AudioInstance) {
	if a.node == nil || a.spec == nil {return}
	for constant in a.spec.constants {audio.node_set_param(a.node, constant.slot, constant.value)}
	gain: f64 = 1
	for param, index in a.spec.params {
		value := a.values[index]
		switch param.slot {
		case AUDIO_SLOT_NONE:
		case AUDIO_SLOT_GAIN:
			gain = value
		case AUDIO_SLOT_BYPASS:
			audio.node_set_bypass(a.node, value != 0)
		case AUDIO_SLOT_WINDOW:
			audio.node_set_param(a.node, audio.P_PITCH_WINDOW, window_seconds(value))
		case:
			switch param.kind {
			case .Decibel:
				audio.node_set_param(a.node, param.slot, audio.db_to_linear(f32(value)))
			case .Range:
				audio.node_set_param(a.node, param.slot, a.ranges[index].Min)
				if param.slot2 >= 0 {audio.node_set_param(a.node, param.slot2, a.ranges[index].Max)}
			case .Number, .Boolean, .Enum, .Instance:
				audio.node_set_param(a.node, param.slot, f32(value))
			}
		}
	}
	if a.spec.role == .Device_Input && audio_instance_bool(a, "Muted") {gain = 0}
	audio.node_set_gain(a.node, f32(gain))
	audio.node_commit(a.node)
}

audio_instance_value :: proc(a: ^AudioInstance, name: string) -> f64 {
	if _, index, ok := audio_find_param(a.spec, name); ok {return a.values[index]}
	return 0
}

audio_instance_bool :: proc(a: ^AudioInstance, name: string) -> bool {
	return audio_instance_value(a, name) != 0
}

audio_instance_ref :: proc(a: ^AudioInstance, name: string) -> ^Object {
	if _, index, ok := audio_find_param(a.spec, name); ok {return a.refs[index]}
	return nil
}

// ---------------------------------------------------------------- Lua access

@(private = "file")
audio_push_pins :: proc(L: ^vm.State, pins: []string) {
	vm.NewTable(L, len(pins), 0)
	for pin, i in pins {
		vm.PushString(L, pin)
		vm.RawSetIndex(L, -2, i + 1)
	}
}

audio_instance_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	a := cast(^AudioInstance)object
	if !audio_instance_bind(a) {return false}
	if param, index, ok := audio_find_param(a.spec, key); ok {
		value := a.values[index]
		switch param.kind {
		case .Number, .Decibel:
			vm.PushNumber(L, value)
		case .Boolean:
			vm.PushBoolean(L, value != 0)
		case .Enum:
			_ = enums.Push_Item_By_Value(L, enum_registry, param.enum_name, i64(value))
		case .Range:
			datatypes.Push_NumberRange(L, datatype_registry, a.ranges[index])
		case .Instance:
			Push_Object(L, a.refs[index])
		}
		return true
	}

	switch key {
	case "WiringChanged":
		if a.spec.role == .Sound_Effect || a.spec.role == .Sound_Group {return false}
		Sound_Push_Event(L, object, &a.wiring_changed)
		return true
	}

	#partial switch a.spec.role {
	case .Player:
		switch key {
		case "Asset":
			vm.PushString(L, a.asset)
			return true
		case "IsReady":
			vm.PushBoolean(L, audio.is_loaded(&a.sound))
			return true
		case "IsPlaying":
			vm.PushBoolean(L, a.playing)
			return true
		case "TimeLength":
			vm.PushNumber(L, audio.get_length_seconds(&a.sound))
			return true
		case "TimePosition":
			vm.PushNumber(L, audio.is_loaded(&a.sound) ? audio.get_cursor_seconds(&a.sound) : a.values[audio_player_time_index(a)])
			return true
		case "Ended":
			Sound_Push_Event(L, object, &a.ended_event)
			return true
		case "Looped":
			Sound_Push_Event(L, object, &a.looped_event)
			return true
		}
	case .Emitter, .Listener:
		if key == "AudioInteractionGroup" {
			vm.PushString(L, a.interaction_group)
			return true
		}
	case .Analyzer:
		peak, rms := audio.node_meters(a.node)
		switch key {
		case "PeakLevel":
			vm.PushNumber(L, f64(peak))
			return true
		case "RmsLevel":
			vm.PushNumber(L, f64(rms))
			return true
		}
	case .Device_Input:
		if key == "IsReady" {
			vm.PushBoolean(L, a.node != nil)
			return true
		}
	case .Sound_Group:
		if key == "PlaybackLoudness" {
			_, rms := audio.node_meters(a.node)
			vm.PushNumber(L, f64(min(rms * 1000, 1000)))
			return true
		}
	}

	if is_audio_method(a.spec, key) {
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

@(private = "file")
is_audio_method :: proc(spec: ^Audio_Class_Spec, name: string) -> bool {
	switch name {
	case "GetConnectedWires", "GetInputPins", "GetOutputPins":
		return spec.role != .Sound_Effect && spec.role != .Sound_Group
	}
	#partial switch spec.role {
	case .Player:
		return name == "Play" || name == "Stop"
	case .Emitter:
		switch name {
		case "GetDistanceAttenuation", "SetDistanceAttenuation", "GetAudibilityFor", "GetInteractingListeners":
			return true
		}
	case .Listener:
		switch name {
		case "GetDistanceAttenuation", "SetDistanceAttenuation", "GetAudibilityFor", "GetInteractingEmitters":
			return true
		}
	case .Analyzer:
		return name == "GetSpectrum"
	case .Device_Input:
		return name == "GetUserIdAccessList" || name == "SetUserIdAccessList"
	}
	return false
}

@(private = "file")
audio_player_time_index :: proc(a: ^AudioInstance) -> int {
	_, index, _ := audio_find_param(a.spec, "TimePosition")
	return index
}

audio_instance_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	a := cast(^AudioInstance)object
	if !audio_instance_bind(a) {return false}
	if param, index, ok := audio_find_param(a.spec, key); ok {
		if a.spec.role == .Player && (key == "IsPlaying" || key == "IsReady" || key == "TimeLength") {
			return false
		}
		switch param.kind {
		case .Number, .Decibel:
			value := vm.ArgNumber(L, value_index)
			if math.is_nan(value) || math.is_inf(value) {return true}
			a.values[index] = clamp(value, param.min, param.max)
		case .Boolean:
			a.values[index] = vm.ArgBoolean(L, value_index) ? 1 : 0
		case .Enum:
			item := enums.Arg_Item(L, value_index, enum_registry, param.enum_name)
			a.values[index] = f64(item.value)
		case .Range:
			a.ranges[index] = datatypes.Arg_NumberRange(L, value_index, datatype_registry)
		case .Instance:
			target: ^Object
			if !vm.IsNoneOrNil(L, value_index) {
				target = object_from_argument(L, value_index)
				if target == nil || (param.class_name != "" && !Is_A(target, param.class_name)) {
					_ = vm.RaiseError(L, strings.concatenate({"expected ", param.class_name != "" ? param.class_name : "Instance", " or nil"}, context.temp_allocator))
					return true
				}
			}
			a.refs[index] = target
		}
		audio_instance_after_set(a, key)
		Object_Fire_Property_Changed(object, key, L)
		return true
	}

	#partial switch a.spec.role {
	case .Player:
		if key == "Asset" {
			path := assetstore.Resolve_Ugc_Asset(vm.ArgString(L, value_index), .Audio)
			if path == a.asset {
				delete(path)
				return true
			}
			delete(a.asset)
			a.asset = path
			audio_player_unload(a)
			if audio_instance_bool(a, "AutoLoad") {audio_player_load(a)}
			Object_Fire_Property_Changed(object, key, L)
			return true
		}
	case .Emitter, .Listener:
		if key == "AudioInteractionGroup" {
			delete(a.interaction_group)
			a.interaction_group = strings.clone(vm.ArgString(L, value_index))
			Object_Fire_Property_Changed(object, key, L)
			return true
		}
	}
	return false
}

@(private = "file")
audio_instance_after_set :: proc(a: ^AudioInstance, key: string) {
	if a.spec.role == .Player {
		switch key {
		case "Looping":
			audio.set_looping(&a.sound, b32(audio_instance_bool(a, "Looping")))
		case "PlaybackSpeed":
			audio.set_pitch(&a.sound, f32(max(audio_instance_value(a, "PlaybackSpeed"), 0.01)))
		case "TimePosition":
			if audio.is_loaded(&a.sound) {
				_ = audio.seek_seconds(&a.sound, audio_instance_value(a, "TimePosition"))
				a.last_cursor = audio_instance_value(a, "TimePosition")
			}
		case "PlaybackRegion", "LoopRegion":
			audio_player_apply_regions(a)
		}
	}
	audio_instance_apply(a)
}

audio_instance_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	a := cast(^AudioInstance)object
	if !audio_instance_bind(a) || !is_audio_method(a.spec, method) {return 0, false}
	switch method {
	case "GetInputPins":
		audio_push_pins(L, a.spec.inputs)
		return 1, true
	case "GetOutputPins":
		audio_push_pins(L, a.spec.outputs)
		return 1, true
	case "GetConnectedWires":
		pin := vm.ArgString(L, 2)
		vm.NewTable(L)
		count := 0
		for wire in audio_wires {
			if (wire.source == object && wire.source_name == pin) ||
			   (wire.target == object && wire.target_name == pin) {
				count += 1
				Push_Object(L, &wire.object)
				vm.RawSetIndex(L, -2, count)
			}
		}
		return 1, true
	case "Play":
		audio_player_play(a)
		return 0, true
	case "Stop":
		audio_player_stop(a)
		return 0, true
	case "GetDistanceAttenuation":
		vm.NewTable(L)
		for point in a.curve {
			vm.PushNumber(L, point[0])
			vm.PushNumber(L, point[1])
			vm.RawSet(L, -3)
		}
		return 1, true
	case "SetDistanceAttenuation":
		if !vm.IsTable(L, 2) {return vm.RaiseError(L, "SetDistanceAttenuation expects a table of distance = volume"), true}
		clear(&a.curve)
		vm.PushNil(L)
		for vm.Next(L, 2) {
			distance, distance_ok := vm.ToNumber(L, -2)
			volume, volume_ok := vm.ToNumber(L, -1)
			vm.Pop(L)
			if !distance_ok || !volume_ok || distance < 0 || math.is_nan(distance) || math.is_nan(volume) {
				clear(&a.curve)
				vm.Pop(L)
				return vm.RaiseError(L, "SetDistanceAttenuation expects non-negative number keys and number values"), true
			}
			append(&a.curve, [2]f64{distance, clamp(volume, 0, 1)})
		}
		slice.sort_by(a.curve[:], proc(x, y: [2]f64) -> bool {return x[0] < y[0]})
		return 0, true
	case "GetAudibilityFor":
		other := object_from_argument(L, 2)
		vm.PushNumber(L, audio_audibility(a, other))
		return 1, true
	case "GetInteractingListeners", "GetInteractingEmitters":
		want: Audio_Role = method == "GetInteractingListeners" ? .Listener : .Emitter
		vm.NewTable(L)
		count := 0
		for other in audio_instances {
			if other.spec == nil || other.spec.role != want || other.interaction_group != a.interaction_group {continue}
			count += 1
			Push_Object(L, &other.object)
			vm.RawSetIndex(L, -2, count)
		}
		return 1, true
	case "GetSpectrum":
		bins := make([]f32, AUDIO_SPECTRUM_BINS, context.temp_allocator)
		if audio_instance_bool(a, "SpectrumEnabled") {
			window := make([]f32, audio.ANALYZER_WINDOW, context.temp_allocator)
			if audio.node_analyzer_window(a.node, window) {audio.magnitude_spectrum(window, bins)}
		}
		vm.NewTable(L, len(bins), 0)
		for value, i in bins {
			vm.PushNumber(L, f64(value))
			vm.RawSetIndex(L, -2, i + 1)
		}
		return 1, true
	case "GetUserIdAccessList":
		vm.NewTable(L, len(a.access_list), 0)
		for id, i in a.access_list {
			vm.PushNumber(L, f64(id))
			vm.RawSetIndex(L, -2, i + 1)
		}
		return 1, true
	case "SetUserIdAccessList":
		if !vm.IsTable(L, 2) {return vm.RaiseError(L, "SetUserIdAccessList expects an array of user ids"), true}
		clear(&a.access_list)
		for i in 1 ..= vm.RawLen(L, 2) {
			vm.RawGetIndex(L, 2, i)
			if id, ok := vm.ToNumber(L, -1); ok {append(&a.access_list, i64(id))}
			vm.Pop(L)
		}
		return 0, true
	}
	return 0, false
}

// ---------------------------------------------------------------- player

audio_player_load :: proc(a: ^AudioInstance) -> bool {
	if audio.is_loaded(&a.sound) {return true}
	if a.asset == "" {return false}
	resolved := assetstore.Resolve_Path(a.asset)
	defer delete(resolved)
	if resolved == "" {
		assetstore.Report_Missing_Asset(a.asset, "AudioPlayer")
		return false
	}
	if !audio.load_sound(&a.sound, resolved) {return false}
	audio.set_spatialization(&a.sound, false)
	audio.set_looping(&a.sound, b32(audio_instance_bool(a, "Looping")))
	audio.set_pitch(&a.sound, f32(max(audio_instance_value(a, "PlaybackSpeed"), 0.01)))
	audio_player_apply_regions(a)
	a.sound_routed = false
	if node := audio_instance_ensure_node(a); node != nil {
		a.sound_routed = audio.sound_route(&a.sound, node)
	}
	return true
}

audio_player_unload :: proc(a: ^AudioInstance) {
	if audio.is_loaded(&a.sound) {audio.unload_sound(&a.sound)}
	a.playing = false
	a.sound_routed = false
}

@(private = "file")
audio_player_apply_regions :: proc(a: ^AudioInstance) {
	if !audio.is_loaded(&a.sound) {return}
	playback, loop: datatypes.NumberRange
	if _, index, ok := audio_find_param(a.spec, "PlaybackRegion"); ok {playback = a.ranges[index]}
	if _, index, ok := audio_find_param(a.spec, "LoopRegion"); ok {loop = a.ranges[index]}
	length := audio.get_length_seconds(&a.sound)
	if playback.Min > 0 || (f64(playback.Max) < length && playback.Max > playback.Min) {
		audio.set_playback_range(&a.sound, f64(playback.Min), min(f64(playback.Max), length))
	} else {
		audio.set_playback_range(&a.sound, 0, 0)
	}
	if loop.Min > 0 || (f64(loop.Max) < length && loop.Max > loop.Min) {
		audio.set_loop_region(&a.sound, f64(loop.Min), min(f64(loop.Max), length))
	} else {
		audio.set_loop_region(&a.sound, 0, 0)
	}
}

audio_player_play :: proc(a: ^AudioInstance) {
	if !audio_player_load(a) {return}
	if !a.sound_routed {
		if node := audio_instance_ensure_node(a); node != nil {
			a.sound_routed = audio.sound_route(&a.sound, node)
		}
	}
	if audio.at_end(&a.sound) {_ = audio.seek_seconds(&a.sound, 0)}
	if audio.play(&a.sound) {
		a.playing = true
		a.last_cursor = audio.get_cursor_seconds(&a.sound)
	}
}

audio_player_stop :: proc(a: ^AudioInstance) {
	if audio.is_loaded(&a.sound) {
		_ = audio.pause(&a.sound)
	}
	a.playing = false
}

@(private = "file")
audio_player_step :: proc(a: ^AudioInstance, ctx: ^Class_Step_Context) {
	if !audio.is_loaded(&a.sound) {
		if audio_instance_bool(a, "AutoLoad") && a.asset != "" {_ = audio_player_load(a)}
		return
	}
	if !a.sound_routed && a.node != nil {a.sound_routed = audio.sound_route(&a.sound, a.node)}
	cursor := audio.get_cursor_seconds(&a.sound)
	if index := audio_player_time_index(a); index >= 0 {a.values[index] = cursor}
	if !a.playing {return}
	if audio_instance_bool(a, "Looping") {
		if cursor + 0.0001 < a.last_cursor {Sound_Fire_Event_On(&a.object, a.looped_event, ctx.L)}
	} else if audio.at_end(&a.sound) {
		a.playing = false
		_ = audio.pause(&a.sound)
		_ = audio.seek_seconds(&a.sound, 0)
		Sound_Fire_Event_On(&a.object, a.ended_event, ctx.L)
	}
	a.last_cursor = cursor
}

Sound_Fire_Event_On :: proc(object: ^Object, signal: ^signals.Signal, L: ^vm.State) {
	if signal == nil || L == nil {return}
	signals.Fire(L, signal, 0)
}

// ---------------------------------------------------------------- spatial

// World frame of an instance's position source: a part, attachment, camera
// or model (through its primary part). Returns false for non-positional
// parents, which keeps emitters and listeners silent like the reference API.
audio_world_frame :: proc(object: ^Object) -> (datatypes.CFrame, bool) {
	if object == nil {return {}, false}
	if Is_A_Class(object, &Part_Class) {return (cast(^Part)object).cframe, true}
	if Is_A_Class(object, &Attachment_Class) {return Attachment_World_Frame(cast(^Attachment)object), true}
	if Is_A_Class(object, &Camera_Class) {return (cast(^Camera)object).CFrame, true}
	if Is_A_Class(object, &Model_Class) {
		primary := (cast(^Model)object).primary_part
		if primary != nil && Is_A_Class(primary, &Part_Class) {return (cast(^Part)primary).cframe, true}
	}
	return {}, false
}

@(private = "file")
audio_curve_value :: proc(curve: []([2]f64), distance: f64, default_inverse: bool) -> f64 {
	if len(curve) == 0 {
		if !default_inverse {return 1}
		reference :: 10.0
		cutoff :: 10000.0
		if distance >= cutoff {return 0}
		return distance <= reference ? 1 : reference / distance
	}
	if distance <= curve[0][0] {return curve[0][1]}
	for i in 1 ..< len(curve) {
		if distance <= curve[i][0] {
			a := curve[i - 1]
			b := curve[i]
			span := b[0] - a[0]
			t := span > 0 ? (distance - a[0]) / span : 1
			return a[1] + (b[1] - a[1]) * t
		}
	}
	return curve[len(curve) - 1][1]
}

// Gain and pan for an emitter heard by a listener.
@(private = "file")
audio_pair_mix :: proc(emitter, listener: ^AudioInstance) -> (gain, pan: f64, ok: bool) {
	emitter_frame := audio_world_frame(emitter.parent) or_return
	listener_frame := audio_world_frame(listener.parent) or_return
	ex, ey, ez := emitter_frame.x - listener_frame.x, emitter_frame.y - listener_frame.y, emitter_frame.z - listener_frame.z
	distance := math.sqrt(ex * ex + ey * ey + ez * ez)
	gain = audio_curve_value(emitter.curve[:], distance, true) * audio_curve_value(listener.curve[:], distance, false)
	if distance > 0.001 {
		right := datatypes.CFrame_RightVector(listener_frame)
		pan = clamp((ex * right.x + ey * right.y + ez * right.z) / distance, -1, 1)
	}
	return gain, pan, true
}

audio_audibility :: proc(a: ^AudioInstance, other_object: ^Object) -> f64 {
	other := audio_instance_of(other_object)
	if other == nil || other.spec == nil {return 0}
	emitter, listener := a, other
	if a.spec.role == .Listener {emitter, listener = other, a}
	if emitter.spec.role != .Emitter || listener.spec.role != .Listener {return 0}
	if emitter.interaction_group != listener.interaction_group {return 0}
	gain, _, ok := audio_pair_mix(emitter, listener)
	return ok ? gain : 0
}

audio_instance_of :: proc(object: ^Object) -> ^AudioInstance {
	if object == nil {return nil}
	a := cast(^AudioInstance)object
	if a not_in audio_instances {return nil}
	return a
}

@(private = "file")
audio_instance_release_pairs :: proc(a: ^AudioInstance) {
	for pair in a.pairs {audio.node_destroy(pair.spatial)}
	clear(&a.pairs)
}

@(private = "file")
audio_emitter_step :: proc(a: ^AudioInstance) {
	if a.node == nil {return}
	// Drop pairs whose listener left the group or lost its node.
	for i := len(a.pairs) - 1; i >= 0; i -= 1 {
		pair := a.pairs[i]
		if pair.listener.interaction_group != a.interaction_group || pair.listener.node == nil {
			audio.node_destroy(pair.spatial)
			unordered_remove(&a.pairs, i)
		}
	}
	for listener in audio_instances {
		if listener.spec == nil || listener.spec.role != .Listener {continue}
		if listener.interaction_group != a.interaction_group || listener.node == nil {continue}
		index := -1
		for pair, i in a.pairs {
			if pair.listener == listener {index = i;break}
		}
		gain, pan, positional := audio_pair_mix(a, listener)
		if !positional {gain = 0}
		if index < 0 {
			if len(a.pairs) >= audio.NODE_FANOUT {continue}
			spatial := audio.node_create(.Spatial)
			if spatial == nil {continue}
			if audio.node_connect(a.node, spatial) < 0 || audio.node_connect(spatial, listener.node) < 0 {
				audio.node_destroy(spatial)
				continue
			}
			append(&a.pairs, Audio_Spatial_Pair{listener = listener, spatial = spatial})
			index = len(a.pairs) - 1
		}
		a.pairs[index].gain = gain
		audio.node_set_gain(a.pairs[index].spatial, f32(gain))
		audio.node_set_pan(a.pairs[index].spatial, f32(pan))
	}
}

// ---------------------------------------------------------------- stepping

audio_instance_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	a := cast(^AudioInstance)object
	if !audio_instance_bind(a) {return}
	if audio_instance_ensure_node(a) == nil {return}
	#partial switch a.spec.role {
	case .Player:
		audio_player_step(a, ctx)
	case .Emitter:
		audio_emitter_step(a)
	case .Device_Output:
		player := audio_instance_ref(a, "Player")
		local: ^Object
		if audio_local_player_proc != nil {local = audio_local_player_proc()}
		audible := player == nil || player == local
		if audible && a.endpoint_bus < 0 {
			a.endpoint_bus = audio.node_connect_endpoint(a.node)
		} else if !audible && a.endpoint_bus >= 0 {
			audio.node_disconnect(a.node, a.endpoint_bus)
			a.endpoint_bus = -1
		}
	case .Sound_Effect, .Sound_Group:
		Sound_Legacy_Step(a)
	}
}

// ---------------------------------------------------------------- wire

wire_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	w := new(Wire)
	w.object = Object_Init(&Wire_Class, "Wire")
	w.source_name = strings.clone("Output")
	w.target_name = strings.clone("Input")
	w.link_bus = -1
	append(&audio_wires, w)
	return &w.object
}

wire_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	w := cast(^Wire)object
	wire_unlink(w, nil)
	for candidate, i in audio_wires {
		if candidate == w {
			unordered_remove(&audio_wires, i)
			break
		}
	}
	delete(w.source_name)
	delete(w.target_name)
	Object_Destroy(object)
	free(w)
}

@(private = "file")
pin_index :: proc(pins: []string, name: string) -> int {
	for pin, i in pins {if pin == name {return i}}
	return -1
}

// Detach the live link. `L` fires WiringChanged on both sides when non-nil.
@(private = "file")
wire_unlink :: proc(w: ^Wire, L: ^vm.State) {
	if !w.connected {return}
	audio.node_disconnect_from(w.link_source_node, w.link_bus, w.link_target_node)
	source, target := w.link_source, w.link_target
	w.connected = false
	w.link_source, w.link_target = nil, nil
	w.link_source_node, w.link_target_node = nil, nil
	w.link_bus = -1
	if L != nil {
		wire_fire(L, source, false, w.source_name, w, target)
		wire_fire(L, target, false, w.target_name, w, source)
	}
}

@(private = "file")
wire_fire :: proc(L: ^vm.State, a: ^AudioInstance, connected: bool, pin: string, w: ^Wire, other: ^AudioInstance) {
	if a == nil || a.wiring_changed == nil || L == nil {return}
	vm.PushBoolean(L, connected)
	vm.PushString(L, pin)
	Push_Object(L, &w.object)
	if other != nil {Push_Object(L, &other.object)} else {vm.PushNil(L)}
	signals.Fire(L, a.wiring_changed, 4)
	vm.Pop(L, 4)
}

wire_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	w := cast(^Wire)object
	if w.pending_unlink != nil {
		wire_fire(ctx.L, w.pending_unlink, false, w.pending_unlink_pin, w, nil)
		w.pending_unlink = nil
	}
	source := audio_instance_of(w.source)
	target := audio_instance_of(w.target)
	if source != nil && (!audio_instance_bind(source) || pin_index(source.spec.outputs, w.source_name) < 0) {source = nil}
	target_bus := -1
	if target != nil && audio_instance_bind(target) {target_bus = pin_index(target.spec.inputs, w.target_name)}
	if target_bus < 0 {target = nil}
	if source != nil {_ = audio_instance_ensure_node(source)}
	if target != nil {_ = audio_instance_ensure_node(target)}
	valid := source != nil && target != nil && source.node != nil && target.node != nil && source != target

	if w.connected &&
	   (!valid ||
			   w.link_source != source ||
			   w.link_target != target ||
			   w.link_target_bus != target_bus ||
			   w.link_source_node != source.node ||
			   w.link_target_node != target.node) {
		wire_unlink(w, ctx.L)
	}
	if !w.connected && valid {
		bus := audio.node_connect(source.node, target.node, target_bus)
		if bus < 0 {return}
		w.connected = true
		w.link_source, w.link_target = source, target
		w.link_source_node, w.link_target_node = source.node, target.node
		w.link_target_bus = target_bus
		w.link_bus = bus
		wire_fire(ctx.L, source, true, w.source_name, w, target)
		wire_fire(ctx.L, target, true, w.target_name, w, source)
	}
}

wire_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	w := cast(^Wire)object
	switch key {
	case "SourceInstance":
		Push_Object(L, w.source)
	case "TargetInstance":
		Push_Object(L, w.target)
	case "SourceName":
		vm.PushString(L, w.source_name)
	case "TargetName":
		vm.PushString(L, w.target_name)
	case "Connected":
		vm.PushBoolean(L, w.connected)
	case:
		return false
	}
	return true
}

wire_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	w := cast(^Wire)object
	switch key {
	case "SourceInstance", "TargetInstance":
		target: ^Object
		if !vm.IsNoneOrNil(L, value_index) {
			target = object_from_argument(L, value_index)
			if target == nil {
				_ = vm.RaiseError(L, "expected Instance or nil")
				return true
			}
		}
		if key == "SourceInstance" {w.source = target} else {w.target = target}
	case "SourceName":
		delete(w.source_name)
		w.source_name = strings.clone(vm.ArgString(L, value_index))
	case "TargetName":
		delete(w.target_name)
		w.target_name = strings.clone(vm.ArgString(L, value_index))
	case:
		return false
	}
	Object_Fire_Property_Changed(object, key, L)
	return true
}

wire_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Wire)source
	dst := cast(^Wire)destination
	dst.source = src.source
	dst.target = src.target
	delete(dst.source_name)
	delete(dst.target_name)
	dst.source_name = strings.clone(src.source_name)
	dst.target_name = strings.clone(src.target_name)
}

Register_Wire :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Wire_Class,
		wire_construct,
		wire_destroy,
		get = wire_get,
		set = wire_set,
		_step = wire_step,
		_step_phase = .Update,
		clone = wire_clone,
		properties = []string{"SourceInstance", "SourceName", "TargetInstance", "TargetName", "Connected"},
	)
}

// ---------------------------------------------------------------- hooks

// Called from both instance destruction paths before the class destructor,
// so every audio pointer to `object` is cleared while its node still exists.
Audio_Object_Released :: proc(object: ^Object) {
	if object == nil {return}
	if len(audio_wires) == 0 && len(audio_instances) == 0 && len(audio_sounds) == 0 && audio_listener.object == nil {
		return
	}
	if audio_listener.object == object {audio_listener.object = nil}
	released := cast(^AudioInstance)object
	is_audio := released in audio_instances
	for w in audio_wires {
		if w.source == object {w.source = nil}
		if w.target == object {w.target = nil}
		if w.pending_unlink == released {w.pending_unlink = nil}
		if is_audio && w.connected && (w.link_source == released || w.link_target == released) {
			survivor := w.link_source == released ? w.link_target : w.link_source
			pin := w.link_source == released ? w.target_name : w.source_name
			wire_unlink(w, nil)
			w.pending_unlink = survivor
			w.pending_unlink_pin = pin
		}
	}
	for a in audio_instances {
		for &ref in a.refs {if ref == object {ref = nil}}
		if is_audio && a.spec != nil && a.spec.role == .Emitter {
			for i := len(a.pairs) - 1; i >= 0; i -= 1 {
				if a.pairs[i].listener == released {
					audio.node_destroy(a.pairs[i].spatial)
					unordered_remove(&a.pairs, i)
				}
			}
		}
	}
	for sound in audio_sounds {
		if sound.sound_group == object {sound.sound_group = nil}
	}
}

// Point references inside a cloned subtree at the copies.
Audio_Remap_Cloned :: proc(original, copy: ^Object, clones: map[^Object]^Object) {
	if original.class == &Wire_Class {
		w := cast(^Wire)copy
		if mapped := clones[w.source]; mapped != nil {w.source = mapped}
		if mapped := clones[w.target]; mapped != nil {w.target = mapped}
		return
	}
	if Is_A_Class(original, &Sound_Class) {
		sound := cast(^Sound)copy
		if mapped := clones[sound.sound_group]; mapped != nil {sound.sound_group = mapped}
		return
	}
	if a := audio_instance_of(copy); a != nil {
		for &ref in a.refs {
			if mapped := clones[ref]; mapped != nil {ref = mapped}
		}
	}
}

// Heap-allocate a spec; parameter lists are built at registration time.
audio_spec_make :: proc(
	info: ^Class_Info,
	role: Audio_Role,
	node_kind: audio.Node_Kind,
	inputs, outputs: []string,
	params: []Audio_Param,
	constants: []Audio_Constant = nil,
	sidechain := false,
) -> ^Audio_Class_Spec {
	spec := new(Audio_Class_Spec)
	spec^ = {
		info      = info,
		role      = role,
		node_kind = node_kind,
		sidechain = sidechain,
		inputs    = inputs,
		outputs   = outputs,
		params    = slice.clone(params),
		constants = slice.clone(constants),
	}
	return spec
}

// Serializer support: runtime-only audio properties are never saved.
Audio_Property_Is_Read_Only :: proc(object: ^Object, property: string) -> bool {
	if object.class == &Wire_Class {return property == "Connected"}
	if Is_A_Class(object, &Sound_Class) {
		switch property {
		case "IsPlaying", "IsPaused", "PlaybackLoudness", "TimeLength":
			return true
		}
		return false
	}
	spec := audio_spec_of(object)
	if spec == nil {return false}
	switch property {
	case "IsPlaying", "IsReady", "TimeLength", "PeakLevel", "RmsLevel", "PlaybackLoudness":
		return true
	case "TimePosition":
		return spec.role == .Player
	}
	return false
}

Audio_Property_Is_Instance_Reference :: proc(object: ^Object, property: string) -> bool {
	if object.class == &Wire_Class {
		return property == "SourceInstance" || property == "TargetInstance"
	}
	if Is_A_Class(object, &Sound_Class) {return property == "SoundGroup"}
	if param, _, ok := audio_find_param(audio_spec_of(object), property); ok {
		return param.kind == .Instance
	}
	return false
}
