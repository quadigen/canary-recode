#+build !js
package audio

import "core:strings"
import miniaudio "vendor:miniaudio"

Sound :: struct {
	source:           miniaudio.sound,
	loaded:           bool,
	pcm:              ^miniaudio.audio_buffer,
	pcm_sample_bytes: u64,
}

Sound_Flags :: miniaudio.sound_flags

audio_engine: miniaudio.engine
initialized := false

init :: proc(period_milliseconds: u32 = 0) -> bool {
	if initialized {
		return true
	}


	config := miniaudio.engine_config_init()
	config.channels = GRAPH_CHANNELS
	config.periodSizeInMilliseconds = period_milliseconds
	result := miniaudio.engine_init(&config, &audio_engine)
	if result != .SUCCESS {
		return false
	}

	initialized = true
	return true
}

shutdown :: proc() {
	if !initialized {
		return
	}

	graph_release_sink()
	miniaudio.engine_uninit(&audio_engine)
	initialized = false
}

is_initialized :: proc() -> bool {
	return initialized
}

get_engine :: proc() -> ^miniaudio.engine {
	if !initialized && !init() {
		return nil
	}

	return &audio_engine
}


set_master_volume :: proc(volume: f32) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	miniaudio.engine_set_volume(engine, max(0.0, volume))
	return true
}

get_master_volume :: proc() -> f32 {
	engine := get_engine()
	if engine == nil {
		return 0
	}

	return miniaudio.engine_get_volume(engine)
}

set_master_gain_db :: proc(gain_db: f32) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	miniaudio.engine_set_gain_db(engine, gain_db)
	return true
}

start :: proc() -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	return miniaudio.engine_start(engine) == .SUCCESS
}

stop :: proc() -> bool {
	if !initialized {
		return false
	}

	return miniaudio.engine_stop(&audio_engine) == .SUCCESS
}


play_sound :: proc(path: string) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	cpath := strings.clone_to_cstring(path)
	defer delete(cpath)

	return miniaudio.engine_play_sound(engine, cpath, nil) == .SUCCESS
}


load_sound :: proc(sound: ^Sound, path: string, flags: Sound_Flags = {}) -> bool {
	if sound == nil {
		return false
	}

	if sound.loaded {
		unload_sound(sound)
	}

	engine := get_engine()
	if engine == nil {
		return false
	}

	cpath := strings.clone_to_cstring(path)
	defer delete(cpath)

	// Vorbis (ogg) sounds are decoded to PCM up front. Streaming them
	// through stb_vorbis means every loop, Stop and TimePosition seek
	// goes through stb_vorbis_seek_frame64, which aborts on an assert
	// (current_loc_valid) for some files/states; a decoded buffer seeks
	// by cursor arithmetic only.
	load_flags := flags
	if len(path) >= 4 && strings.equal_fold(path[len(path) - 4:], ".ogg") {
		load_flags += {.DECODE}
	}

	result := miniaudio.sound_init_from_file(engine, cpath, load_flags, nil, nil, &sound.source)

	if result != .SUCCESS {
		sound.loaded = false
		sound.pcm_sample_bytes = 0
		return false
	}

	sound.loaded = true
	sound.pcm_sample_bytes = 0
	return true
}

load_pcm :: proc(sound: ^Sound, samples: []f32, rate, channels: int) -> bool {
	if sound == nil ||
	   channels < 1 ||
	   rate < 1 ||
	   len(samples) == 0 ||
	   len(samples) % channels != 0 {return false}
	unload_sound(sound)
	engine := get_engine()
	if engine == nil {return false}
	config := miniaudio.audio_buffer_config_init(
		.f32,
		u32(channels),
		u64(len(samples) / channels),
		raw_data(samples),
		nil,
	)
	config.sampleRate = u32(rate)
	if miniaudio.audio_buffer_alloc_and_init(&config, &sound.pcm) != .SUCCESS {return false}
	if miniaudio.sound_init_from_data_source(
		   engine,
		   cast(^miniaudio.data_source)sound.pcm,
		   {},
		   nil,
		   &sound.source,
	   ) !=
	   .SUCCESS {
		miniaudio.audio_buffer_uninit_and_free(sound.pcm)
		sound.pcm = nil
		return false
	}
	sound.loaded = true
	sound.pcm_sample_bytes = u64(len(samples)) * u64(size_of(f32))
	return true
}

unload_sound :: proc(sound: ^Sound) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_uninit(&sound.source)
	if sound.pcm != nil {
		miniaudio.audio_buffer_uninit_and_free(sound.pcm)
		sound.pcm = nil
	}
	sound.loaded = false
	sound.pcm_sample_bytes = 0
}

play :: proc(sound: ^Sound) -> bool {
	if sound == nil || !sound.loaded {
		return false
	}

	return miniaudio.sound_start(&sound.source) == .SUCCESS
}

pause :: proc(sound: ^Sound) -> bool {
	if sound == nil || !sound.loaded {
		return false
	}

	return miniaudio.sound_stop(&sound.source) == .SUCCESS
}

is_loaded :: proc(sound: ^Sound) -> bool {
	return sound != nil && sound.loaded
}

stop_sound :: proc(sound: ^Sound) -> bool {
	if sound == nil || !sound.loaded {
		return false
	}

	if miniaudio.sound_stop(&sound.source) != .SUCCESS {return false}
	return miniaudio.sound_seek_to_pcm_frame(&sound.source, 0) == .SUCCESS
}

is_playing :: proc(sound: ^Sound) -> b32 {
	if sound == nil || !sound.loaded {
		return false
	}

	return miniaudio.sound_is_playing(&sound.source)
}

at_end :: proc(sound: ^Sound) -> bool {
	return is_loaded(sound) && bool(miniaudio.sound_at_end(&sound.source))
}

set_volume :: proc(sound: ^Sound, volume: f32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_volume(&sound.source, max(0.0, volume))
}

set_pitch :: proc(sound: ^Sound, pitch: f32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_pitch(&sound.source, max(0.01, pitch))
}

set_pan :: proc(sound: ^Sound, pan: f32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_pan(&sound.source, clamp(pan, -1.0, 1.0))
}

set_looping :: proc(sound: ^Sound, looping: b32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_looping(&sound.source, looping)
}

set_position :: proc(sound: ^Sound, x, y, z: f32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_position(&sound.source, x, y, z)
}

set_velocity :: proc(sound: ^Sound, x, y, z: f32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_velocity(&sound.source, x, y, z)
}

set_spatialization :: proc(sound: ^Sound, enabled: b32) {
	if sound == nil || !sound.loaded {
		return
	}

	miniaudio.sound_set_spatialization_enabled(&sound.source, enabled)
}

set_relative :: proc(sound: ^Sound, relative: bool) {
	if sound == nil || !sound.loaded {
		return
	}

	if relative {
		miniaudio.sound_set_positioning(&sound.source, .relative)
	} else {
		miniaudio.sound_set_positioning(&sound.source, .absolute)
	}
}

get_cursor_frames :: proc(sound: ^Sound) -> u64 {
	if sound == nil || !sound.loaded {
		return 0
	}

	cursor: u64
	if miniaudio.sound_get_cursor_in_pcm_frames(&sound.source, &cursor) != .SUCCESS {
		return 0
	}

	return cursor
}

get_length_frames :: proc(sound: ^Sound) -> u64 {
	if sound == nil || !sound.loaded {
		return 0
	}

	length: u64
	if miniaudio.sound_get_length_in_pcm_frames(&sound.source, &length) != .SUCCESS {
		return 0
	}

	return length
}

seek_frames :: proc(sound: ^Sound, frame: u64) -> bool {
	if sound == nil || !sound.loaded {
		return false
	}

	// Some decoders (notably stb_vorbis) fail or abort on seeks past
	// the end of the stream; clamp to the known length.
	target := frame
	if length := get_length_frames(sound); length > 0 && target > length {
		target = length
	}

	return miniaudio.sound_seek_to_pcm_frame(&sound.source, target) == .SUCCESS
}


listener_set_position :: proc(x, y, z: f32) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	miniaudio.engine_listener_set_position(engine, 0, x, y, z)
	return true
}

listener_set_direction :: proc(x, y, z: f32) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	miniaudio.engine_listener_set_direction(engine, 0, x, y, z)
	return true
}

listener_set_velocity :: proc(x, y, z: f32) -> bool {
	engine := get_engine()
	if engine == nil {
		return false
	}

	miniaudio.engine_listener_set_velocity(engine, 0, x, y, z)
	return true
}

get_cursor_seconds :: proc(sound: ^Sound) -> f64 {
	if sound == nil || !sound.loaded {return 0}
	cursor: f32
	if miniaudio.sound_get_cursor_in_seconds(&sound.source, &cursor) != .SUCCESS {return 0}
	return f64(cursor)
}

get_length_seconds :: proc(sound: ^Sound) -> f64 {
	if sound == nil || !sound.loaded {return 0}
	length: f32
	if miniaudio.sound_get_length_in_seconds(&sound.source, &length) != .SUCCESS {return 0}
	return f64(length)
}

seek_seconds :: proc(sound: ^Sound, seconds: f64) -> bool {
	if sound == nil || !sound.loaded {return false}
	target := max(seconds, 0)
	if length := get_length_seconds(sound); length > 0 && target > length {
		target = length
	}
	return miniaudio.sound_seek_to_second(&sound.source, f32(target)) == .SUCCESS
}

@(private)
sound_source_rate :: proc(sound: ^Sound) -> f64 {
	rate: u32
	if miniaudio.sound_get_data_format(&sound.source, nil, nil, &rate, nil, 0) != .SUCCESS ||
	   rate == 0 {
		return 0
	}
	return f64(rate)
}


set_playback_range :: proc(sound: ^Sound, begin, end: f64) {
	if sound == nil || !sound.loaded {return}
	source := miniaudio.sound_get_data_source(&sound.source)
	rate := sound_source_rate(sound)
	if source == nil || rate <= 0 {return}
	if end <= begin {
		miniaudio.data_source_set_range_in_pcm_frames(source, 0, max(u64))
		return
	}
	miniaudio.data_source_set_range_in_pcm_frames(
		source,
		u64(max(begin, 0) * rate),
		u64(max(end, 0) * rate),
	)
}


set_loop_region :: proc(sound: ^Sound, begin, end: f64) {
	if sound == nil || !sound.loaded {return}
	source := miniaudio.sound_get_data_source(&sound.source)
	rate := sound_source_rate(sound)
	if source == nil || rate <= 0 {return}
	if end <= begin {
		miniaudio.data_source_set_loop_point_in_pcm_frames(source, 0, max(u64))
		return
	}
	miniaudio.data_source_set_loop_point_in_pcm_frames(
		source,
		u64(max(begin, 0) * rate),
		u64(max(end, 0) * rate),
	)
}
