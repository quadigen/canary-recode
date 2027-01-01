package classes

import audio "../audio"
import "core:math"

// A small difference is only the time the message took, and a seek would be heard.
AUDIO_SEEK_TOLERANCE :: 0.25

Audio_Playback :: struct {
	position: f64,
	revision: u32,
	playing:  bool,
}

Audio_Playback_Of :: proc(object: ^Object) -> (state: Audio_Playback, ok: bool) {
	if object == nil {return}
	if object.class == &Sound_Class {
		sound := cast(^Sound)object
		position := sound.time_position
		if audio.is_loaded(&sound.sound) &&
		   sound.editable_sample_rate == 0 {position = audio.get_cursor_seconds(&sound.sound)}
		return {position, sound.playback_revision, sound.playing}, true
	}
	if Is_A(object, "AudioPlayer") {
		player := cast(^AudioInstance)object
		if !audio_instance_bind(player) {return}
		position := audio_instance_value(player, "TimePosition")
		if audio.is_loaded(&player.sound) {position = audio.get_cursor_seconds(&player.sound)}
		return {position, player.playback_revision, player.playing}, true
	}
	return
}

Audio_Playback_Apply :: proc(object: ^Object, state: Audio_Playback) {
	current, ok := Audio_Playback_Of(object)
	if ok {
		received := audio_playback_received(object)
		if received^ == state.revision {return}
		received^ = state.revision
	}
	if !ok || math.is_nan(state.position) || math.is_inf(state.position) {return}
	position := max(0, state.position)
	seek := !state.playing || abs(current.position - position) > AUDIO_SEEK_TOLERANCE
	if object.class == &Sound_Class {
		sound := cast(^Sound)object
		if !seek {return}
		if audio.is_loaded(&sound.sound) {
			if sound.length > 0 {position = min(position, sound.length)}
			_ = audio.seek_seconds(&sound.sound, position)
		}
		sound.time_position = position
		sound.cursor_valid = false
		return
	}
	player := cast(^AudioInstance)object
	if state.playing && !player.playing {
		audio_player_play(player)
	} else if !state.playing && player.playing {
		audio_player_stop(player)
	}
	if !seek {return}
	if audio.is_loaded(&player.sound) {
		_ = audio.seek_seconds(&player.sound, position)
		player.last_cursor = position
	}
	if _, index, found := audio_find_param(player.spec, "TimePosition");
	   found {player.values[index] = position}
}

// Each side works these out for itself while the sound plays.
Audio_Class_Runtime_Property :: proc(class: ^Class_Info, property: string) -> bool {
	if class == &Wire_Class {return property == "Connected"}
	if class == &Sound_Class {
		switch property {
		case "IsPlaying", "IsPaused", "PlaybackLoudness", "TimeLength", "TimePosition":
			return true
		}
		return false
	}
	spec: ^Audio_Class_Spec
	for info := class; info != nil && spec == nil; info = info.parent {spec = audio_specs[info]}
	if spec == nil {return false}
	switch property {
	case "IsPlaying", "IsReady", "TimeLength", "PeakLevel", "RmsLevel", "PlaybackLoudness":
		return true
	case "TimePosition":
		return spec.role == .Player
	}
	return false
}

@(private = "file")
audio_playback_received :: proc(object: ^Object) -> ^u32 {
	if object.class == &Sound_Class {return &(cast(^Sound)object).playback_received}
	return &(cast(^AudioInstance)object).playback_received
}
