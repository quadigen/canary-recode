package audio

// Graph constants shared by the native node graph and the web stubs.

NODE_FANOUT :: 16
NODE_MAX_PARAMS :: 16
ANALYZER_WINDOW :: 1024
GRAPH_CHANNELS :: 2

Node_Kind :: enum u8 {
	Gain,
	Equalizer,
	Filter,
	Echo,
	Chorus,
	Flanger,
	Reverb,
	Compressor,
	Limiter,
	Gate,
	Distortion,
	PitchShifter,
	Tremolo,
	Analyzer,
	Spatial,
	Sink,
}

// Parameter slots per kind. Levels are linear gains unless noted.
P_EQ_LOW_DB :: 0
P_EQ_MID_DB :: 1
P_EQ_HIGH_DB :: 2
P_EQ_MID_MIN :: 3
P_EQ_MID_MAX :: 4

P_FILTER_TYPE :: 0 // Filter_Type
P_FILTER_FREQUENCY :: 1
P_FILTER_GAIN_DB :: 2
P_FILTER_Q :: 3

P_ECHO_DELAY :: 0 // seconds
P_ECHO_FEEDBACK :: 1
P_ECHO_DRY :: 2
P_ECHO_WET :: 3

P_MOD_DEPTH :: 0 // chorus / flanger
P_MOD_MIX :: 1
P_MOD_RATE :: 2 // Hz

P_REVERB_DECAY :: 0
P_REVERB_DENSITY :: 1
P_REVERB_DIFFUSION :: 2
P_REVERB_DRY :: 3
P_REVERB_WET :: 4
P_REVERB_EARLY_DELAY :: 5
P_REVERB_HIGH_CUT :: 6
P_REVERB_LOW_SHELF_FREQUENCY :: 7
P_REVERB_LOW_SHELF_GAIN_DB :: 8

P_DYN_THRESHOLD_DB :: 0 // compressor / limiter / gate
P_DYN_RATIO :: 1
P_DYN_ATTACK :: 2
P_DYN_RELEASE :: 3
P_DYN_MAKEUP_DB :: 4

P_DISTORTION_LEVEL :: 0

P_PITCH_RATIO :: 0
P_PITCH_WINDOW :: 1 // seconds

P_TREMOLO_DEPTH :: 0
P_TREMOLO_DUTY :: 1
P_TREMOLO_FREQUENCY :: 2
P_TREMOLO_SHAPE :: 3
P_TREMOLO_SKEW :: 4

Filter_Type :: enum u8 {
	Peak,
	LowShelf,
	HighShelf,
	Lowpass12dB,
	Lowpass24dB,
	Lowpass48dB,
	Highpass12dB,
	Highpass24dB,
	Highpass48dB,
	Bandpass,
	Notch,
	Lowpass6dB,
}
