package classes

// Class tables for the wire-based audio API. Behavior lives in
// AudioGraph.odin; each class here only declares its pins and properties.
// Defaults and ranges follow the reference engine's documented values.

import audio "../audio"

AudioPlayer_Class := Class_Info{name = "AudioPlayer", parent = &Instance_Class}
AudioEmitter_Class := Class_Info{name = "AudioEmitter", parent = &Instance_Class}
AudioListener_Class := Class_Info{name = "AudioListener", parent = &Instance_Class}
AudioDeviceOutput_Class := Class_Info{name = "AudioDeviceOutput", parent = &Instance_Class}
AudioDeviceInput_Class := Class_Info{name = "AudioDeviceInput", parent = &Instance_Class}
AudioFader_Class := Class_Info{name = "AudioFader", parent = &Instance_Class}
AudioEqualizer_Class := Class_Info{name = "AudioEqualizer", parent = &Instance_Class}
AudioFilter_Class := Class_Info{name = "AudioFilter", parent = &Instance_Class}
AudioEcho_Class := Class_Info{name = "AudioEcho", parent = &Instance_Class}
AudioChorus_Class := Class_Info{name = "AudioChorus", parent = &Instance_Class}
AudioFlanger_Class := Class_Info{name = "AudioFlanger", parent = &Instance_Class}
AudioReverb_Class := Class_Info{name = "AudioReverb", parent = &Instance_Class}
AudioCompressor_Class := Class_Info{name = "AudioCompressor", parent = &Instance_Class}
AudioLimiter_Class := Class_Info{name = "AudioLimiter", parent = &Instance_Class}
AudioGate_Class := Class_Info{name = "AudioGate", parent = &Instance_Class}
AudioDistortion_Class := Class_Info{name = "AudioDistortion", parent = &Instance_Class}
AudioPitchShifter_Class := Class_Info{name = "AudioPitchShifter", parent = &Instance_Class}
AudioTremolo_Class := Class_Info{name = "AudioTremolo", parent = &Instance_Class}
AudioAnalyzer_Class := Class_Info{name = "AudioAnalyzer", parent = &Instance_Class}

Register_AudioPlayer :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioPlayer_Class,
		.Player,
		.Gain,
		AUDIO_NO_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			audio_param_bool("AutoLoad", true),
			audio_param_bool("Looping", false),
			audio_param_range("LoopRegion", 0, 60000),
			audio_param_range("PlaybackRegion", 0, 60000),
			audio_param_number("PlaybackSpeed", 1, 0, 20),
			audio_param_number("TimePosition", 0, 0, 1e9),
			audio_param_number("Volume", 1, 0, 3, AUDIO_SLOT_GAIN),
		},
	)
	audio_register(
		registry,
		spec,
		extra_properties = []string{"Asset", "IsPlaying", "IsReady", "TimeLength"},
		extra_methods = []string{"Play", "Stop"},
		extra_events = []string{"Ended", "Looped"},
	)
}

Register_AudioEmitter :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioEmitter_Class,
		.Emitter,
		.Gain,
		AUDIO_INPUT_PINS,
		AUDIO_NO_PINS,
		[]Audio_Param{audio_param_enum("SimulationFidelity", "AudioSimulationFidelity", 1)},
	)
	audio_register(
		registry,
		spec,
		extra_properties = []string{"AudioInteractionGroup"},
		extra_methods = []string {
			"GetDistanceAttenuation",
			"SetDistanceAttenuation",
			"GetAudibilityFor",
			"GetInteractingListeners",
		},
	)
}

Register_AudioListener :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioListener_Class,
		.Listener,
		.Gain,
		AUDIO_NO_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param{audio_param_enum("SimulationFidelity", "AudioSimulationFidelity", 1)},
	)
	audio_register(
		registry,
		spec,
		extra_properties = []string{"AudioInteractionGroup"},
		extra_methods = []string {
			"GetDistanceAttenuation",
			"SetDistanceAttenuation",
			"GetAudibilityFor",
			"GetInteractingEmitters",
		},
	)
}

Register_AudioDeviceOutput :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioDeviceOutput_Class,
		.Device_Output,
		.Gain,
		AUDIO_INPUT_PINS,
		AUDIO_NO_PINS,
		[]Audio_Param{audio_param_instance("Player", "Player")},
	)
	audio_register(registry, spec)
}

// Microphone capture is not implemented: the device input produces silence
// but keeps its full property surface so scripts and saves round-trip.
Register_AudioDeviceInput :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioDeviceInput_Class,
		.Device_Input,
		.Gain,
		AUDIO_NO_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			audio_param_enum("AccessType", "AccessModifierType", 1),
			audio_param_bool("Active", true),
			audio_param_bool("Muted", false),
			audio_param_instance("Player", "Player"),
			audio_param_number("Volume", 1, 0, 3, AUDIO_SLOT_GAIN),
		},
	)
	audio_register(
		registry,
		spec,
		extra_properties = []string{"IsReady"},
		extra_methods = []string{"GetUserIdAccessList", "SetUserIdAccessList"},
	)
}

Register_AudioFader :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioFader_Class,
		.Effect,
		.Gain,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param{AUDIO_BYPASS, audio_param_number("Volume", 1, 0, 3, AUDIO_SLOT_GAIN)},
	)
	audio_register(registry, spec)
}

Register_AudioEqualizer :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioEqualizer_Class,
		.Effect,
		.Equalizer,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("HighGain", 0, -80, 10, audio.P_EQ_HIGH_DB),
			audio_param_number("LowGain", 0, -80, 10, audio.P_EQ_LOW_DB),
			audio_param_number("MidGain", 0, -80, 10, audio.P_EQ_MID_DB),
			audio_param_range("MidRange", 400, 4000, audio.P_EQ_MID_MIN, audio.P_EQ_MID_MAX),
		},
	)
	audio_register(registry, spec)
}

Register_AudioFilter :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioFilter_Class,
		.Effect,
		.Filter,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_enum("FilterType", "AudioFilterType", 0, audio.P_FILTER_TYPE),
			audio_param_number("Frequency", 2000, 20, 20000, audio.P_FILTER_FREQUENCY),
			audio_param_number("Gain", 0, -30, 30, audio.P_FILTER_GAIN_DB),
			audio_param_number("Q", 0.707, 0.1, 10, audio.P_FILTER_Q),
		},
	)
	audio_register(registry, spec)
}

Register_AudioEcho :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioEcho_Class,
		.Effect,
		.Echo,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("DelayTime", 1, 0, 2, audio.P_ECHO_DELAY),
			audio_param_db("DryLevel", 0, -80, 10, audio.P_ECHO_DRY),
			audio_param_number("Feedback", 0.5, 0, 1, audio.P_ECHO_FEEDBACK),
			audio_param_number("RampTime", 0, 0, 1),
			audio_param_db("WetLevel", 0, -80, 10, audio.P_ECHO_WET),
		},
	)
	audio_register(registry, spec)
}

Register_AudioChorus :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioChorus_Class,
		.Effect,
		.Chorus,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Depth", 0.45, 0, 1, audio.P_MOD_DEPTH),
			audio_param_number("Mix", 0.85, 0, 1, audio.P_MOD_MIX),
			audio_param_number("Rate", 0.5, 0, 20, audio.P_MOD_RATE),
		},
	)
	audio_register(registry, spec)
}

Register_AudioFlanger :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioFlanger_Class,
		.Effect,
		.Flanger,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Depth", 0.45, 0, 1, audio.P_MOD_DEPTH),
			audio_param_number("Mix", 0.85, 0, 1, audio.P_MOD_MIX),
			audio_param_number("Rate", 5, 0, 20, audio.P_MOD_RATE),
		},
	)
	audio_register(registry, spec)
}

Register_AudioReverb :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioReverb_Class,
		.Effect,
		.Reverb,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("DecayRatio", 0.5, 0.1, 2),
			audio_param_number("DecayTime", 1.5, 0.1, 20, audio.P_REVERB_DECAY),
			audio_param_number("Density", 1, 0, 1, audio.P_REVERB_DENSITY),
			audio_param_number("Diffusion", 1, 0, 1, audio.P_REVERB_DIFFUSION),
			audio_param_db("DryLevel", 0, -80, 20, audio.P_REVERB_DRY),
			audio_param_number("EarlyDelayTime", 0.02, 0, 0.3, audio.P_REVERB_EARLY_DELAY),
			audio_param_number("HighCutFrequency", 20000, 20, 20000, audio.P_REVERB_HIGH_CUT),
			audio_param_number("LateDelayTime", 0.04, 0, 0.1),
			audio_param_number("LowShelfFrequency", 250, 20, 1000, audio.P_REVERB_LOW_SHELF_FREQUENCY),
			audio_param_number("LowShelfGain", 0, -36, 12, audio.P_REVERB_LOW_SHELF_GAIN_DB),
			audio_param_number("ReferenceFrequency", 5000, 20, 20000),
			audio_param_db("WetLevel", -6, -80, 20, audio.P_REVERB_WET),
		},
	)
	audio_register(registry, spec)
}

Register_AudioCompressor :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioCompressor_Class,
		.Effect,
		.Compressor,
		AUDIO_SIDECHAIN_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Attack", 0.1, 0, 1, audio.P_DYN_ATTACK),
			audio_param_number("MakeupGain", 0, 0, 30, audio.P_DYN_MAKEUP_DB),
			audio_param_number("Ratio", 40, 1, 50, audio.P_DYN_RATIO),
			audio_param_number("Release", 0.1, 0, 1, audio.P_DYN_RELEASE),
			audio_param_number("Threshold", -40, -60, 0, audio.P_DYN_THRESHOLD_DB),
		},
		sidechain = true,
	)
	audio_register(registry, spec)
}

Register_AudioLimiter :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioLimiter_Class,
		.Effect,
		.Limiter,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("MaxLevel", 0, -12, 0, audio.P_DYN_THRESHOLD_DB),
			audio_param_number("Release", 0.01, 0, 1, audio.P_DYN_RELEASE),
		},
	)
	audio_register(registry, spec)
}

Register_AudioGate :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioGate_Class,
		.Effect,
		.Gate,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Attack", 0.01, 0, 1, audio.P_DYN_ATTACK),
			audio_param_number("Release", 0.1, 0, 1, audio.P_DYN_RELEASE),
			audio_param_number("Threshold", -36, -80, 0, audio.P_DYN_THRESHOLD_DB),
		},
	)
	audio_register(registry, spec)
}

Register_AudioDistortion :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioDistortion_Class,
		.Effect,
		.Distortion,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Level", 0.5, 0, 1, audio.P_DISTORTION_LEVEL),
		},
	)
	audio_register(registry, spec)
}

Register_AudioPitchShifter :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioPitchShifter_Class,
		.Effect,
		.PitchShifter,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Pitch", 1.25, 0.5, 2, audio.P_PITCH_RATIO),
			audio_param_enum("WindowSize", "AudioWindowSize", 1, AUDIO_SLOT_WINDOW),
		},
	)
	audio_register(registry, spec)
}

Register_AudioTremolo :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioTremolo_Class,
		.Effect,
		.Tremolo,
		AUDIO_INPUT_PINS,
		AUDIO_OUTPUT_PINS,
		[]Audio_Param {
			AUDIO_BYPASS,
			audio_param_number("Depth", 1, 0, 1, audio.P_TREMOLO_DEPTH),
			audio_param_number("Duty", 0.5, 0, 1, audio.P_TREMOLO_DUTY),
			audio_param_number("Frequency", 5, 0.1, 20, audio.P_TREMOLO_FREQUENCY),
			audio_param_number("Shape", 0, 0, 1, audio.P_TREMOLO_SHAPE),
			audio_param_number("Skew", 0, -1, 1, audio.P_TREMOLO_SKEW),
		},
	)
	audio_register(registry, spec)
}

Register_AudioAnalyzer :: proc(registry: ^Registry) {
	spec := audio_spec_make(
		&AudioAnalyzer_Class,
		.Analyzer,
		.Analyzer,
		AUDIO_INPUT_PINS,
		AUDIO_NO_PINS,
		[]Audio_Param{audio_param_bool("SpectrumEnabled", true)},
	)
	audio_register(
		registry,
		spec,
		extra_properties = []string{"PeakLevel", "RmsLevel"},
		extra_methods = []string{"GetSpectrum"},
	)
}
