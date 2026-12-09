package classes

// Legacy audio routing: Sound -> [SoundEffects] -> SoundGroup ->
// [SoundGroup effects] -> master (ambient reverb) -> device.
//
// Each Sound feeds a meter node (PlaybackLoudness) that heads its effect
// chain. Chains are rebuilt only when their signature (the ordered node list
// plus the terminal) changes, which covers effects being added, removed,
// enabled, re-prioritized and SoundGroup reassignment.

import audio "../audio"
import datatypes "../datatypes"
import enums "../enum"
import "core:math"
import "core:slice"

SoundGroup_Class := Class_Info{name = "SoundGroup", parent = &Instance_Class}
SoundEffect_Class := Class_Info{name = "SoundEffect", parent = &Instance_Class}
ChorusSoundEffect_Class := Class_Info{name = "ChorusSoundEffect", parent = &SoundEffect_Class}
CompressorSoundEffect_Class := Class_Info{name = "CompressorSoundEffect", parent = &SoundEffect_Class}
DistortionSoundEffect_Class := Class_Info{name = "DistortionSoundEffect", parent = &SoundEffect_Class}
EchoSoundEffect_Class := Class_Info{name = "EchoSoundEffect", parent = &SoundEffect_Class}
EqualizerSoundEffect_Class := Class_Info{name = "EqualizerSoundEffect", parent = &SoundEffect_Class}
FlangeSoundEffect_Class := Class_Info{name = "FlangeSoundEffect", parent = &SoundEffect_Class}
PitchShiftSoundEffect_Class := Class_Info{name = "PitchShiftSoundEffect", parent = &SoundEffect_Class}
ReverbSoundEffect_Class := Class_Info{name = "ReverbSoundEffect", parent = &SoundEffect_Class}
TremoloSoundEffect_Class := Class_Info{name = "TremoloSoundEffect", parent = &SoundEffect_Class}

audio_legacy_master: ^audio.Node
audio_ambient_reverb: enums.ReverbType

// ---------------------------------------------------------------- registration

@(private = "file")
sound_effect_params :: proc(extra: []Audio_Param) -> []Audio_Param {
	params := make([dynamic]Audio_Param, 0, len(extra) + 2)
	append(&params, audio_param_bool("Enabled", true))
	append(&params, audio_param_number("Priority", 0, -2147483648, 2147483647))
	for param in extra {append(&params, param)}
	return params[:]
}

@(private = "file")
register_sound_effect :: proc(
	registry: ^Registry,
	info: ^Class_Info,
	kind: audio.Node_Kind,
	params: []Audio_Param,
	constants: []Audio_Constant = nil,
) {
	spec := audio_spec_make(
		info,
		.Sound_Effect,
		kind,
		AUDIO_NO_PINS,
		AUDIO_NO_PINS,
		sound_effect_params(params),
		constants = constants,
	)
	audio_register(registry, spec)
}

// Abstract base so `IsA("SoundEffect")` and FindFirstChildWhichIsA work.
Register_SoundEffect :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&SoundEffect_Class,
		.Sound_Effect,
		.Gain,
		AUDIO_NO_PINS,
		AUDIO_NO_PINS,
		sound_effect_params(nil),
	)
	audio_register(registry, spec, creatable = false)
}

Register_SoundGroup :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&SoundGroup_Class,
		.Sound_Group,
		.Gain,
		AUDIO_NO_PINS,
		AUDIO_NO_PINS,
		[]Audio_Param{audio_param_number("Volume", 0.5, 0, 10, AUDIO_SLOT_GAIN)},
	)
	audio_register(registry, spec, extra_properties = []string{"PlaybackLoudness"})
}

Register_ChorusSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&ChorusSoundEffect_Class,
		.Chorus,
		[]Audio_Param {
			audio_param_number("Depth", 0.15, 0, 1, audio.P_MOD_DEPTH),
			audio_param_number("Mix", 0.5, 0, 1, audio.P_MOD_MIX),
			audio_param_number("Rate", 0.5, 0, 20, audio.P_MOD_RATE),
		},
	)
}

Register_CompressorSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&CompressorSoundEffect_Class,
		.Compressor,
		[]Audio_Param {
			audio_param_number("Attack", 0.1, 0.001, 1, audio.P_DYN_ATTACK),
			audio_param_number("GainMakeup", 0, 0, 30, audio.P_DYN_MAKEUP_DB),
			audio_param_number("Ratio", 40, 1, 50, audio.P_DYN_RATIO),
			audio_param_number("Release", 0.1, 0.001, 5, audio.P_DYN_RELEASE),
			audio_param_instance("SideChain", "SoundGroup"),
			audio_param_number("Threshold", -40, -60, 0, audio.P_DYN_THRESHOLD_DB),
		},
	)
}

Register_DistortionSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&DistortionSoundEffect_Class,
		.Distortion,
		[]Audio_Param{audio_param_number("Level", 0.75, 0, 1, audio.P_DISTORTION_LEVEL)},
	)
}

Register_EchoSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&EchoSoundEffect_Class,
		.Echo,
		[]Audio_Param {
			audio_param_number("Delay", 1, 0.01, 1, audio.P_ECHO_DELAY),
			audio_param_db("DryLevel", 0, -80, 10, audio.P_ECHO_DRY),
			audio_param_number("Feedback", 0.5, 0, 1, audio.P_ECHO_FEEDBACK),
			audio_param_db("WetLevel", 0, -80, 10, audio.P_ECHO_WET),
		},
	)
}

Register_EqualizerSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&EqualizerSoundEffect_Class,
		.Equalizer,
		[]Audio_Param {
			audio_param_number("HighGain", 0, -80, 10, audio.P_EQ_HIGH_DB),
			audio_param_number("LowGain", -20, -80, 10, audio.P_EQ_LOW_DB),
			audio_param_number("MidGain", -10, -80, 10, audio.P_EQ_MID_DB),
		},
		[]Audio_Constant{{audio.P_EQ_MID_MIN, 400}, {audio.P_EQ_MID_MAX, 4000}},
	)
}

Register_FlangeSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&FlangeSoundEffect_Class,
		.Flanger,
		[]Audio_Param {
			audio_param_number("Depth", 0.45, 0.01, 1, audio.P_MOD_DEPTH),
			audio_param_number("Mix", 0.85, 0, 1, audio.P_MOD_MIX),
			audio_param_number("Rate", 5, 0, 20, audio.P_MOD_RATE),
		},
	)
}

Register_PitchShiftSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&PitchShiftSoundEffect_Class,
		.PitchShifter,
		[]Audio_Param{audio_param_number("Octave", 1.25, 0.5, 2, audio.P_PITCH_RATIO)},
		[]Audio_Constant{{audio.P_PITCH_WINDOW, 0.06}},
	)
}

Register_ReverbSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&ReverbSoundEffect_Class,
		.Reverb,
		[]Audio_Param {
			audio_param_number("DecayTime", 1.5, 0.1, 20, audio.P_REVERB_DECAY),
			audio_param_number("Density", 1, 0, 1, audio.P_REVERB_DENSITY),
			audio_param_number("Diffusion", 1, 0, 1, audio.P_REVERB_DIFFUSION),
			audio_param_db("DryLevel", 0, -80, 20, audio.P_REVERB_DRY),
			audio_param_db("WetLevel", -6, -80, 20, audio.P_REVERB_WET),
		},
		[]Audio_Constant {
			{audio.P_REVERB_HIGH_CUT, 20000},
			{audio.P_REVERB_EARLY_DELAY, 0.02},
			{audio.P_REVERB_LOW_SHELF_FREQUENCY, 250},
		},
	)
}

Register_TremoloSoundEffect :: proc(registry: ^Registry) {
	register_sound_effect(
		registry,
		&TremoloSoundEffect_Class,
		.Tremolo,
		[]Audio_Param {
			audio_param_number("Depth", 1, 0, 1, audio.P_TREMOLO_DEPTH),
			audio_param_number("Duty", 0.5, 0, 1, audio.P_TREMOLO_DUTY),
			audio_param_number("Frequency", 5, 0, 20, audio.P_TREMOLO_FREQUENCY),
		},
		[]Audio_Constant{{audio.P_TREMOLO_SHAPE, 1}},
	)
}

// ---------------------------------------------------------------- master bus

// Decay time (s), wet level (dB) and high cut (Hz) per ambient reverb
// preset, after the classic environment presets the enum is named for.
@(private = "file")
AMBIENT_REVERB_PRESETS := [enums.ReverbType][3]f32 {
	.NoReverb         = {0, -80, 20000},
	.GenericReverb    = {1.49, -10, 20000},
	.PaddedCell       = {0.17, -6, 3000},
	.Room             = {0.4, -8, 12000},
	.Bathroom         = {1.49, -4, 16000},
	.LivingRoom       = {0.5, -10, 4000},
	.StoneRoom        = {2.31, -6, 16000},
	.Auditorium       = {4.32, -7, 12000},
	.ConcertHall      = {3.92, -7, 12000},
	.Cave             = {2.91, -4, 20000},
	.Arena            = {7.24, -8, 10000},
	.Hangar           = {10.05, -6, 10000},
	.CarpettedHallway = {0.3, -10, 2500},
	.Hallway          = {1.49, -6, 12000},
	.StoneCorridor    = {2.7, -6, 12000},
	.Alley            = {1.49, -8, 12000},
	.Forest           = {1.49, -14, 3000},
	.City             = {1.49, -14, 8000},
	.Mountains        = {1.49, -16, 8000},
	.Quarry           = {1.49, -10, 20000},
	.Plain            = {1.49, -18, 6000},
	.ParkingLot       = {1.65, -8, 16000},
	.SewerPipe        = {2.81, -4, 12000},
	.UnderWater       = {1.49, -6, 800},
}

@(private = "file")
audio_apply_ambient_reverb :: proc() {
	node := audio_legacy_master
	if node == nil {return}
	preset := AMBIENT_REVERB_PRESETS[audio_ambient_reverb]
	audio.node_set_bypass(node, audio_ambient_reverb == .NoReverb)
	audio.node_set_param(node, audio.P_REVERB_DECAY, max(preset[0], 0.1))
	audio.node_set_param(node, audio.P_REVERB_WET, audio.db_to_linear(preset[1]))
	audio.node_set_param(node, audio.P_REVERB_HIGH_CUT, preset[2])
	audio.node_set_param(node, audio.P_REVERB_DRY, 1)
	audio.node_commit(node)
}

Audio_Set_Ambient_Reverb :: proc(value: enums.ReverbType) {
	audio_ambient_reverb = value
	audio_apply_ambient_reverb()
}

@(private = "file")
audio_master :: proc() -> ^audio.Node {
	if audio_legacy_master != nil {return audio_legacy_master}
	node := audio.node_create(.Reverb)
	if node == nil {return nil}
	if audio.node_connect_endpoint(node) < 0 {
		audio.node_destroy(node)
		return nil
	}
	audio_legacy_master = node
	audio_apply_ambient_reverb()
	return node
}

// ---------------------------------------------------------------- chains

@(private = "file")
Sound_Effect_Entry :: struct {
	node:     ^audio.Node,
	priority: f64,
	order:    int,
}

// Enabled effect children of `owner`, highest Priority first. Disabled
// effects are disconnected so they stop feeding their old successor.
@(private = "file")
audio_collect_effects :: proc(owner: ^Object, rewire: bool) -> [dynamic]Sound_Effect_Entry {
	entries := make([dynamic]Sound_Effect_Entry, context.temp_allocator)
	for child, order in owner.children {
		effect := audio_instance_of(child)
		if effect == nil || effect.spec == nil || effect.spec.role != .Sound_Effect {continue}
		node := Audio_Instance_Node(effect)
		if node == nil {continue}
		if rewire {audio.node_disconnect_all(node)}
		if !audio_instance_bool(effect, "Enabled") {continue}
		append(&entries, Sound_Effect_Entry{node, audio_instance_value(effect, "Priority"), order})
	}
	slice.sort_by(entries[:], proc(a, b: Sound_Effect_Entry) -> bool {
		if a.priority != b.priority {return a.priority > b.priority}
		return a.order < b.order
	})
	return entries
}

@(private = "file")
audio_chain_signature :: proc(nodes: []^audio.Node) -> Audio_Chain_Signature {
	signature: Audio_Chain_Signature
	for node, i in nodes {
		if i >= len(signature.nodes) {break}
		signature.nodes[i] = node
		signature.count += 1
	}
	return signature
}

// Route head -> enabled effects of owner -> tail... (tail may hold several
// nodes, e.g. a group's own node then the master). Returns the first node.
@(private = "file")
audio_route_chain :: proc(
	owner: ^Object,
	head: ^audio.Node,
	tail: []^audio.Node,
	signature: ^Audio_Chain_Signature,
) -> ^audio.Node {
	effects := audio_collect_effects(owner, false)
	chain := make([dynamic]^audio.Node, context.temp_allocator)
	if head != nil {append(&chain, head)}
	for effect in effects {append(&chain, effect.node)}
	for node in tail {if node != nil {append(&chain, node)}}
	if len(chain) == 0 {return nil}
	next := audio_chain_signature(chain[:])
	if next != signature^ {
		_ = audio_collect_effects(owner, true)
		for i in 0 ..< len(chain) - 1 {audio.node_disconnect_all(chain[i])}
		for i in 0 ..< len(chain) - 1 {_ = audio.node_connect(chain[i], chain[i + 1])}
		signature^ = next
	}
	return chain[0]
}

Audio_Instance_Node :: proc(a: ^AudioInstance) -> ^audio.Node {
	if a.node == nil && a.spec != nil {
		a.node = audio.node_create(a.spec.node_kind, a.spec.sidechain)
		audio_instance_apply(a)
	}
	return a.node
}

// SoundGroup: effects -> group volume -> master. Effects need no work of
// their own; their owner routes them.
Sound_Legacy_Step :: proc(a: ^AudioInstance) {
	if a.spec.role != .Sound_Group || a.node == nil {return}
	master := audio_master()
	tail := [2]^audio.Node{a.node, master}
	a.entry = audio_route_chain(&a.object, nil, tail[:], &a.chain)
}

// ---------------------------------------------------------------- Sound

Sound_Register_Audio :: proc(sound: ^Sound) {
	audio_sounds[sound] = {}
	sound.spatial_gain = 1
}

Sound_Release_Audio :: proc(sound: ^Sound) {
	delete_key(&audio_sounds, sound)
	audio.node_destroy(sound.meter)
	sound.meter = nil
}

// Called after the sound's data source (re)loads.
Sound_Audio_Loaded :: proc(sound: ^Sound) {
	audio.set_spatialization(&sound.sound, false)
	sound.meter_routed = false
	Sound_Apply_Regions(sound)
	Sound_Apply_Volume(sound)
}

Sound_Apply_Volume :: proc(sound: ^Sound) {
	if !audio.is_loaded(&sound.sound) {return}
	audio.set_volume(&sound.sound, f32(sound.volume * sound.spatial_gain))
}

Sound_Apply_Regions :: proc(sound: ^Sound) {
	if !audio.is_loaded(&sound.sound) || sound.editable_sample_rate > 0 {return}
	if sound.playback_regions_enabled {
		region := sound.playback_region
		audio.set_playback_range(&sound.sound, f64(region.Min), f64(region.Max))
		loop := sound.loopregion
		audio.set_loop_region(&sound.sound, f64(loop.Min), f64(loop.Max))
	} else {
		audio.set_playback_range(&sound.sound, 0, 0)
		audio.set_loop_region(&sound.sound, 0, 0)
	}
}

// Volume multiplier for a listener `distance` studs away.
Sound_Rolloff :: proc(mode: enums.RollOffMode, min_distance, max_distance, distance: f64) -> f64 {
	lo := max(min_distance, 0)
	hi := max(max_distance, lo)
	if distance <= lo {return 1}
	if distance >= hi {return 0}
	linear := hi > lo ? 1 - (distance - lo) / (hi - lo) : 0
	inverse := lo > 0 ? lo / distance : 0
	switch mode {
	case .Inverse:
		return inverse
	case .Linear:
		return linear
	case .LinearSquare:
		return linear * linear
	case .InverseTapered:
		return min(inverse, linear * linear)
	}
	return inverse
}

@(private = "file")
audio_listener_frame :: proc(ctx: ^Class_Step_Context) -> (datatypes.CFrame, bool) {
	switch audio_listener.kind {
	case .CFrame:
		return audio_listener.cframe, true
	case .ObjectPosition:
		frame, ok := audio_world_frame(audio_listener.object)
		if !ok {return {}, false}
		return datatypes.CFrame_New_Position(datatypes.CFrame_Position(frame)), true
	case .ObjectCFrame:
		return audio_world_frame(audio_listener.object)
	case .Camera:
	}
	if ctx == nil || ctx.renderer == nil || ctx.renderer.ActiveCamera == nil {return {}, false}
	return (cast(^Camera)ctx.renderer.ActiveCamera).CFrame, true
}

// Positional gain and stereo pan for sounds parented to parts/attachments.
Sound_Spatial_Mix :: proc(sound: ^Sound, ctx: ^Class_Step_Context) -> (gain, pan: f64) {
	gain = 1
	parent := sound.parent
	if parent == nil || !(Is_A_Class(parent, &Part_Class) || Is_A_Class(parent, &Attachment_Class)) {return}
	emitter, emitter_ok := audio_world_frame(parent)
	listener, listener_ok := audio_listener_frame(ctx)
	if !emitter_ok || !listener_ok {return}
	dx, dy, dz := emitter.x - listener.x, emitter.y - listener.y, emitter.z - listener.z
	distance := math.sqrt(dx * dx + dy * dy + dz * dz)
	gain = Sound_Rolloff(
		sound.roll_off_mode,
		sound.roll_off_min_dist,
		sound.roll_off_max_dist,
		distance * max(audio_rolloff_scale, 0),
	)
	if distance > 0.001 {
		right := datatypes.CFrame_RightVector(listener)
		pan = clamp((dx * right.x + dy * right.y + dz * right.z) / distance, -1, 1)
	}
	return
}

Sound_Audio_Update :: proc(sound: ^Sound, ctx: ^Class_Step_Context) {
	if !audio.is_loaded(&sound.sound) {return}

	if sound.meter == nil {
		sound.meter = audio.node_create(.Gain)
		sound.chain = {}
		sound.meter_routed = false
	}
	if sound.meter != nil {
		if !sound.meter_routed {sound.meter_routed = audio.sound_route(&sound.sound, sound.meter)}
		terminal := audio_master()
		if group := audio_instance_of(sound.sound_group);
		   group != nil && group.spec.role == .Sound_Group && group.entry != nil {
			terminal = group.entry
		}
		tail := [1]^audio.Node{terminal}
		_ = audio_route_chain(&sound.object, sound.meter, tail[:], &sound.chain)
		_, rms := audio.node_meters(sound.meter)
		sound.playback_loudness = f64(min(rms * 1000, 1000))
	}

	gain, pan := Sound_Spatial_Mix(sound, ctx)
	if gain != sound.spatial_gain {
		sound.spatial_gain = gain
		Sound_Apply_Volume(sound)
	}
	audio.set_pan(&sound.sound, f32(pan))

	if sound.editable_sample_rate == 0 {
		sound.time_position = audio.get_cursor_seconds(&sound.sound)
		if sound.length <= 0 {sound.length = audio.get_length_seconds(&sound.sound)}
	}
}
