#+build !js
package audio

// Audio processing graph shared by the legacy Sound/SoundGroup/SoundEffect
// classes and the wire-based audio API (AudioPlayer, Wire, AudioEmitter...).
//
// Every graph instance owns one Node: a custom miniaudio node with one input
// bus (two for nodes with a sidechain) and NODE_FANOUT + 1 output buses.
// Each output bus carries the same signal, so one node can feed many wires.
// The last bus is the keep-alive bus: it feeds a silent sink attached to the
// endpoint so a node keeps processing (players advance, analyzers measure)
// even when nothing audible is connected downstream.
//
// Parameters are written by the main thread into `params` and published by
// bumping `version`; the audio thread recomputes coefficients when it sees a
// new version. Meters flow the other way through plain f32 stores.

import "base:intrinsics"
import "base:runtime"
import "core:math"
import miniaudio "vendor:miniaudio"

NODE_KEEPALIVE_BUS :: NODE_FANOUT
NODE_OUTPUT_BUSES :: NODE_FANOUT + 1

Node :: struct {
	base:         miniaudio.node_base, // must stay first: the node is cast to ^miniaudio.node
	kind:         Node_Kind,
	sample_rate:  f32,
	params:       [NODE_MAX_PARAMS]f32,
	version:      u32,
	seen_version: u32,
	bypass:       b32,
	gain:         f32, // output gain applied after processing
	pan:          f32, // Spatial only: -1 left .. 1 right
	has_sidechain: bool,

	// Meters written by the audio thread.
	peak:         f32,
	rms:          f32,
	analyzer:     []f32,
	analyzer_pos: u32,

	// DSP state.
	filters:      [6]Biquad,
	filter_count: int,
	delay:        Delay_Line,
	reverb:       ^Reverb,
	envelope:     f32,
	gain_state:   f32,
	phase:        f32,
	coeffs:       [8]f32,
}

@(private)
graph_vtable_single := miniaudio.node_vtable {
	onProcess      = node_process,
	inputBusCount  = 1,
	outputBusCount = u8(miniaudio.NODE_BUS_COUNT_UNKNOWN),
	flags          = {.CONTINUOUS_PROCESSING},
}

@(private)
graph_vtable_sidechain := miniaudio.node_vtable {
	onProcess      = node_process,
	inputBusCount  = 2,
	outputBusCount = u8(miniaudio.NODE_BUS_COUNT_UNKNOWN),
	flags          = {.CONTINUOUS_PROCESSING},
}

@(private)
graph_vtable_sink := miniaudio.node_vtable {
	onProcess      = node_process,
	inputBusCount  = 1,
	outputBusCount = 1,
	flags          = {.SILENT_OUTPUT},
}

@(private)
graph_sink: ^Node

graph_sample_rate :: proc() -> f32 {
	engine := get_engine()
	if engine == nil {return 48000}
	return f32(miniaudio.engine_get_sample_rate(engine))
}

@(private)
graph_ensure_sink :: proc() -> bool {
	if graph_sink != nil {return true}
	engine := get_engine()
	if engine == nil {return false}
	sink := new(Node)
	sink.kind = .Sink
	sink.gain = 1
	sink.sample_rate = graph_sample_rate()
	channels := [1]u32{GRAPH_CHANNELS}
	config := miniaudio.node_config_init()
	config.vtable = &graph_vtable_sink
	config.pInputChannels = &channels[0]
	config.pOutputChannels = &channels[0]
	graph := miniaudio.engine_get_node_graph(engine)
	if miniaudio.node_init(graph, &config, nil, cast(^miniaudio.node)sink) != .SUCCESS {
		free(sink)
		return false
	}
	miniaudio.node_attach_output_bus(
		cast(^miniaudio.node)sink,
		0,
		miniaudio.engine_get_endpoint(engine),
		0,
	)
	graph_sink = sink
	return true
}

@(private)
graph_release_sink :: proc() {
	if graph_sink == nil {return}
	miniaudio.node_uninit(cast(^miniaudio.node)graph_sink, nil)
	free(graph_sink)
	graph_sink = nil
}

node_create :: proc(kind: Node_Kind, sidechain := false) -> ^Node {
	if !graph_ensure_sink() {return nil}
	engine := get_engine()
	n := new(Node)
	n.kind = kind
	n.gain = 1
	n.sample_rate = graph_sample_rate()
	n.has_sidechain = sidechain
	node_kind_defaults(n)

	switch kind {
	case .Echo:
		delay_line_init(&n.delay, int(n.sample_rate * 2.1))
	case .Chorus, .Flanger:
		delay_line_init(&n.delay, int(n.sample_rate * 0.06))
	case .PitchShifter:
		delay_line_init(&n.delay, int(n.sample_rate * 0.5))
	case .Reverb:
		n.reverb = new(Reverb)
		reverb_init(n.reverb, n.sample_rate)
	case .Analyzer:
		n.analyzer = make([]f32, ANALYZER_WINDOW)
	case .Gain, .Equalizer, .Filter, .Compressor, .Limiter, .Gate, .Distortion, .Tremolo, .Spatial, .Sink:
	}

	input_channels := [2]u32{GRAPH_CHANNELS, GRAPH_CHANNELS}
	output_channels: [NODE_OUTPUT_BUSES]u32
	for &channels in output_channels {channels = GRAPH_CHANNELS}
	config := miniaudio.node_config_init()
	config.vtable = sidechain ? &graph_vtable_sidechain : &graph_vtable_single
	config.outputBusCount = NODE_OUTPUT_BUSES
	config.pInputChannels = &input_channels[0]
	config.pOutputChannels = &output_channels[0]
	graph := miniaudio.engine_get_node_graph(engine)
	if miniaudio.node_init(graph, &config, nil, cast(^miniaudio.node)n) != .SUCCESS {
		node_free_state(n)
		free(n)
		return nil
	}
	miniaudio.node_attach_output_bus(
		cast(^miniaudio.node)n,
		NODE_KEEPALIVE_BUS,
		cast(^miniaudio.node)graph_sink,
		0,
	)
	node_commit(n)
	return n
}

@(private)
node_free_state :: proc(n: ^Node) {
	delay_line_destroy(&n.delay)
	if n.reverb != nil {
		reverb_destroy(n.reverb)
		free(n.reverb)
		n.reverb = nil
	}
	if n.analyzer != nil {delete(n.analyzer)}
	n.analyzer = nil
}

node_destroy :: proc(n: ^Node) {
	if n == nil {return}
	miniaudio.node_uninit(cast(^miniaudio.node)n, nil)
	node_free_state(n)
	free(n)
}

@(private)
node_kind_defaults :: proc(n: ^Node) {
	p := &n.params
	switch n.kind {
	case .Equalizer:
		p[P_EQ_MID_MIN] = 400
		p[P_EQ_MID_MAX] = 4000
	case .Filter:
		p[P_FILTER_TYPE] = f32(Filter_Type.Peak)
		p[P_FILTER_FREQUENCY] = 2000
		p[P_FILTER_Q] = 0.707
	case .Echo:
		p[P_ECHO_DELAY] = 1
		p[P_ECHO_FEEDBACK] = 0.5
		p[P_ECHO_DRY] = 1
		p[P_ECHO_WET] = 1
	case .Chorus:
		p[P_MOD_DEPTH] = 0.45
		p[P_MOD_MIX] = 0.85
		p[P_MOD_RATE] = 0.5
	case .Flanger:
		p[P_MOD_DEPTH] = 0.45
		p[P_MOD_MIX] = 0.85
		p[P_MOD_RATE] = 5
	case .Reverb:
		p[P_REVERB_DECAY] = 1.5
		p[P_REVERB_DENSITY] = 1
		p[P_REVERB_DIFFUSION] = 1
		p[P_REVERB_DRY] = 1
		p[P_REVERB_WET] = db_to_linear(-6)
		p[P_REVERB_EARLY_DELAY] = 0.02
		p[P_REVERB_HIGH_CUT] = 20000
		p[P_REVERB_LOW_SHELF_FREQUENCY] = 250
	case .Compressor:
		p[P_DYN_THRESHOLD_DB] = -40
		p[P_DYN_RATIO] = 40
		p[P_DYN_ATTACK] = 0.1
		p[P_DYN_RELEASE] = 0.1
	case .Limiter:
		p[P_DYN_THRESHOLD_DB] = 0
		p[P_DYN_RELEASE] = 0.01
	case .Gate:
		p[P_DYN_THRESHOLD_DB] = -36
		p[P_DYN_ATTACK] = 0.01
		p[P_DYN_RELEASE] = 0.1
	case .Distortion:
		p[P_DISTORTION_LEVEL] = 0.5
	case .PitchShifter:
		p[P_PITCH_RATIO] = 1.25
		p[P_PITCH_WINDOW] = 0.06
	case .Tremolo:
		p[P_TREMOLO_DEPTH] = 1
		p[P_TREMOLO_DUTY] = 0.5
		p[P_TREMOLO_FREQUENCY] = 5
	case .Gain, .Analyzer, .Spatial, .Sink:
	}
}

node_set_param :: proc(n: ^Node, index: int, value: f32) {
	if n == nil || index < 0 || index >= NODE_MAX_PARAMS {return}
	n.params[index] = value
}

// Publish parameter writes to the audio thread.
node_commit :: proc(n: ^Node) {
	if n == nil {return}
	intrinsics.atomic_add(&n.version, 1)
}

node_set_gain :: proc(n: ^Node, gain: f32) {
	if n == nil {return}
	intrinsics.atomic_store(cast(^u32)&n.gain, transmute(u32)max(gain, 0))
}

node_set_pan :: proc(n: ^Node, pan: f32) {
	if n == nil {return}
	intrinsics.atomic_store(cast(^u32)&n.pan, transmute(u32)clamp(pan, -1, 1))
}

node_set_bypass :: proc(n: ^Node, bypass: bool) {
	if n == nil {return}
	intrinsics.atomic_store(&n.bypass, b32(bypass))
}

node_meters :: proc(n: ^Node) -> (peak, rms: f32) {
	if n == nil {return}
	peak = transmute(f32)intrinsics.atomic_load(cast(^u32)&n.peak)
	rms = transmute(f32)intrinsics.atomic_load(cast(^u32)&n.rms)
	return
}

// Copy the most recent ANALYZER_WINDOW mono samples, oldest first.
node_analyzer_window :: proc(n: ^Node, out: []f32) -> bool {
	if n == nil || n.analyzer == nil || len(out) < ANALYZER_WINDOW {return false}
	start := int(intrinsics.atomic_load(&n.analyzer_pos)) % ANALYZER_WINDOW
	for i in 0 ..< ANALYZER_WINDOW {
		out[i] = n.analyzer[(start + i) % ANALYZER_WINDOW]
	}
	return true
}

@(private)
node_output_is_attached :: proc(n: ^Node, bus: int) -> bool {
	return bool(intrinsics.atomic_load(&n.base.pOutputBuses[bus].isAttached))
}

// Route one free fan-out bus of `source` into `target`'s input bus. Returns
// the bus index used, or -1 when every fan-out bus is taken.
node_connect :: proc(source, target: ^Node, target_bus := 0) -> int {
	if source == nil || target == nil {return -1}
	if target_bus < 0 || target_bus >= int(target.base.inputBusCount) {return -1}
	for bus in 0 ..< NODE_FANOUT {
		if node_output_is_attached(source, bus) {continue}
		if miniaudio.node_attach_output_bus(
			   cast(^miniaudio.node)source,
			   u32(bus),
			   cast(^miniaudio.node)target,
			   u32(target_bus),
		   ) ==
		   .SUCCESS {
			return bus
		}
		return -1
	}
	return -1
}

node_connect_endpoint :: proc(source: ^Node) -> int {
	if source == nil {return -1}
	engine := get_engine()
	if engine == nil {return -1}
	for bus in 0 ..< NODE_FANOUT {
		if node_output_is_attached(source, bus) {continue}
		if miniaudio.node_attach_output_bus(
			   cast(^miniaudio.node)source,
			   u32(bus),
			   miniaudio.engine_get_endpoint(engine),
			   0,
		   ) ==
		   .SUCCESS {
			return bus
		}
		return -1
	}
	return -1
}

node_disconnect :: proc(source: ^Node, bus: int) {
	if source == nil || bus < 0 || bus >= NODE_FANOUT {return}
	miniaudio.node_detach_output_bus(cast(^miniaudio.node)source, u32(bus))
}

node_disconnect_all :: proc(source: ^Node) {
	if source == nil {return}
	for bus in 0 ..< NODE_FANOUT {
		miniaudio.node_detach_output_bus(cast(^miniaudio.node)source, u32(bus))
	}
}

// Feed a loaded sound into a graph node instead of the endpoint.
sound_route :: proc(sound: ^Sound, target: ^Node) -> bool {
	if sound == nil || !sound.loaded || target == nil {return false}
	return(
		miniaudio.node_attach_output_bus(
			cast(^miniaudio.node)&sound.source,
			0,
			cast(^miniaudio.node)target,
			0,
		) ==
		.SUCCESS \
	)
}

sound_route_endpoint :: proc(sound: ^Sound) -> bool {
	if sound == nil || !sound.loaded {return false}
	engine := get_engine()
	if engine == nil {return false}
	return(
		miniaudio.node_attach_output_bus(
			cast(^miniaudio.node)&sound.source,
			0,
			miniaudio.engine_get_endpoint(engine),
			0,
		) ==
		.SUCCESS \
	)
}

// ---------------------------------------------------------------- processing

@(private)
node_update_coefficients :: proc "contextless" (n: ^Node) {
	p := &n.params
	fs := n.sample_rate
	switch n.kind {
	case .Equalizer:
		low := clamp(p[P_EQ_MID_MIN], 20, 20000)
		high := clamp(p[P_EQ_MID_MAX], low, 20000)
		center := math.sqrt(low * high)
		bandwidth := max(math.log2(high / low), 0.1)
		q := 1 / (2 * math.sinh(math.LN2 / 2 * bandwidth))
		biquad_design(&n.filters[0], .LowShelf, fs, low, 0.707, p[P_EQ_LOW_DB])
		biquad_design(&n.filters[1], .Peak, fs, center, q, p[P_EQ_MID_DB])
		biquad_design(&n.filters[2], .HighShelf, fs, high, 0.707, p[P_EQ_HIGH_DB])
		n.filter_count = 3
	case .Filter:
		frequency := p[P_FILTER_FREQUENCY]
		q := p[P_FILTER_Q]
		gain := p[P_FILTER_GAIN_DB]
		filter_type := Filter_Type(clamp(int(p[P_FILTER_TYPE]), 0, int(max(Filter_Type))))
		kind := Biquad_Kind.Peak
		stages := 1
		#partial switch filter_type {
		case .Peak: kind = .Peak
		case .LowShelf: kind = .LowShelf
		case .HighShelf: kind = .HighShelf
		case .Lowpass6dB: kind = .Lowpass1
		case .Lowpass12dB: kind = .Lowpass
		case .Lowpass24dB: kind = .Lowpass;stages = 2
		case .Lowpass48dB: kind = .Lowpass;stages = 4
		case .Highpass12dB: kind = .Highpass
		case .Highpass24dB: kind = .Highpass;stages = 2
		case .Highpass48dB: kind = .Highpass;stages = 4
		case .Bandpass: kind = .Bandpass
		case .Notch: kind = .Notch
		}
		for i in 0 ..< stages {biquad_design(&n.filters[i], kind, fs, frequency, q, gain)}
		n.filter_count = stages
	case .Reverb:
		if n.reverb != nil {
			reverb_configure(
				n.reverb,
				fs,
				p[P_REVERB_DECAY],
				p[P_REVERB_HIGH_CUT],
				p[P_REVERB_DENSITY],
				p[P_REVERB_DIFFUSION],
				p[P_REVERB_EARLY_DELAY],
				p[P_REVERB_LOW_SHELF_FREQUENCY],
				p[P_REVERB_LOW_SHELF_GAIN_DB],
			)
		}
	case .Compressor, .Limiter, .Gate:
		n.coeffs[0] = time_coefficient(max(p[P_DYN_ATTACK], 0.0001), fs)
		n.coeffs[1] = time_coefficient(max(p[P_DYN_RELEASE], 0.0001), fs)
	case .Gain, .Echo, .Chorus, .Flanger, .Distortion, .PitchShifter, .Tremolo, .Analyzer, .Spatial, .Sink:
	}
}

@(private)
tremolo_wave :: proc "contextless" (phase, duty, shape, skew: f32) -> f32 {
	// Skew shifts where the peak sits inside the cycle; duty sets how much
	// of the cycle the gain is "on"; shape blends a square into a sine.
	peak := clamp(0.5 + 0.5 * skew, 0.01, 0.99)
	t := phase
	tri: f32
	if t < peak {tri = t / peak} else {tri = (1 - t) / (1 - peak)}
	sine := 0.5 - 0.5 * math.cos(tri * math.PI)
	square: f32 = phase < clamp(duty, 0, 1) ? 1 : 0
	s := clamp(shape, 0, 1)
	return square * (1 - s) + sine * s
}

@(private)
node_process :: proc "c" (
	p_node: ^miniaudio.node,
	pp_in: ^[^]f32,
	p_count_in: ^u32,
	pp_out: ^[^]f32,
	p_count_out: ^u32,
) {
	context = runtime.default_context()
	n := cast(^Node)p_node
	frames := int(p_count_out^)
	channels := GRAPH_CHANNELS
	inputs := cast([^][^]f32)pp_in
	outputs := cast([^][^]f32)pp_out
	out_count := int(n.base.outputBusCount)

	if n.kind == .Sink {
		out := outputs[0]
		for i in 0 ..< frames * channels {out[i] = 0}
		return
	}

	version := intrinsics.atomic_load(&n.version)
	if version != n.seen_version {
		n.seen_version = version
		node_update_coefficients(n)
	}

	src: [^]f32 = inputs != nil ? inputs[0] : nil
	side: [^]f32 = nil
	if n.has_sidechain && inputs != nil {side = inputs[1]}
	dst := outputs[0]
	if src == nil {
		for i in 0 ..< frames * channels {dst[i] = 0}
	} else {
		for i in 0 ..< frames * channels {dst[i] = src[i]}
	}

	// A bypassed node passes its input through untouched, gain included.
	bypass := bool(intrinsics.atomic_load(&n.bypass))
	if !bypass {node_process_kind(n, dst, side, frames, channels)}

	gain := transmute(f32)intrinsics.atomic_load(cast(^u32)&n.gain)
	if bypass {
	} else if n.kind == .Spatial {
		pan := transmute(f32)intrinsics.atomic_load(cast(^u32)&n.pan)
		angle := (clamp(pan, -1, 1) + 1) * math.PI / 4
		left := math.cos(angle) * math.SQRT_TWO * gain
		right := math.sin(angle) * math.SQRT_TWO * gain
		for frame in 0 ..< frames {
			mono := (dst[frame * 2] + dst[frame * 2 + 1]) * 0.5
			dst[frame * 2] = mono * left
			dst[frame * 2 + 1] = mono * right
		}
	} else if gain != 1 {
		for i in 0 ..< frames * channels {dst[i] *= gain}
	}

	peak: f32
	sum: f64
	for i in 0 ..< frames * channels {
		value := abs(dst[i])
		if value > peak {peak = value}
		sum += f64(dst[i] * dst[i])
	}
	rms := frames > 0 ? f32(math.sqrt(sum / f64(frames * channels))) : 0
	intrinsics.atomic_store(cast(^u32)&n.peak, transmute(u32)peak)
	intrinsics.atomic_store(cast(^u32)&n.rms, transmute(u32)rms)

	if n.analyzer != nil {
		pos := intrinsics.atomic_load(&n.analyzer_pos)
		for frame in 0 ..< frames {
			n.analyzer[pos % ANALYZER_WINDOW] = (dst[frame * 2] + dst[frame * 2 + 1]) * 0.5
			pos += 1
		}
		intrinsics.atomic_store(&n.analyzer_pos, pos % ANALYZER_WINDOW)
	}

	for bus in 1 ..< out_count {
		out := outputs[bus]
		for i in 0 ..< frames * channels {out[i] = dst[i]}
	}
}

@(private)
node_process_kind :: proc "contextless" (n: ^Node, buf: [^]f32, side: [^]f32, frames, channels: int) {
	p := &n.params
	fs := n.sample_rate
	switch n.kind {
	case .Equalizer, .Filter:
		for frame in 0 ..< frames {
			for c in 0 ..< channels {
				x := buf[frame * channels + c]
				for s in 0 ..< n.filter_count {x = biquad_process(&n.filters[s], c, x)}
				buf[frame * channels + c] = x
			}
		}
	case .Echo:
		delay := clamp(p[P_ECHO_DELAY], 0, 2) * fs
		feedback := clamp(p[P_ECHO_FEEDBACK], 0, 0.99)
		dry := p[P_ECHO_DRY]
		wet := p[P_ECHO_WET]
		for frame in 0 ..< frames {
			for c in 0 ..< channels {
				x := buf[frame * channels + c]
				echo := delay >= 1 ? delay_line_read(&n.delay, c, delay - 1) : 0
				delay_line_push(&n.delay, c, x + echo * feedback)
				buf[frame * channels + c] = x * dry + echo * wet
			}
			delay_line_advance(&n.delay)
		}
	case .Chorus, .Flanger:
		depth := clamp(p[P_MOD_DEPTH], 0, 1)
		mix := clamp(p[P_MOD_MIX], 0, 1)
		rate := clamp(p[P_MOD_RATE], 0, 20)
		base_ms: f32 = n.kind == .Chorus ? 20 : 2.5
		swing_ms: f32 = n.kind == .Chorus ? 8 : 2.5
		feedback: f32 = n.kind == .Flanger ? 0.6 * depth : 0
		increment := rate / fs
		for frame in 0 ..< frames {
			for c in 0 ..< channels {
				x := buf[frame * channels + c]
				offset: f32 = c == 1 ? 0.25 : 0
				lfo := math.sin(2 * math.PI * (n.phase + offset))
				delay_ms := base_ms + swing_ms * depth * lfo
				delayed := delay_line_read(&n.delay, c, delay_ms * 0.001 * fs)
				delay_line_push(&n.delay, c, x + delayed * feedback)
				buf[frame * channels + c] = x * (1 - mix) + delayed * mix
			}
			delay_line_advance(&n.delay)
			n.phase += increment
			if n.phase >= 1 {n.phase -= 1}
		}
	case .Reverb:
		if n.reverb == nil {return}
		dry := p[P_REVERB_DRY]
		wet := p[P_REVERB_WET]
		for frame in 0 ..< frames {
			for c in 0 ..< channels {
				x := buf[frame * channels + c]
				buf[frame * channels + c] = x * dry + reverb_process(n.reverb, c, x) * wet
			}
			delay_line_advance(&n.reverb.predelay)
		}
	case .Compressor, .Limiter, .Gate:
		threshold := p[P_DYN_THRESHOLD_DB]
		ratio := max(p[P_DYN_RATIO], 1)
		makeup := db_to_linear(p[P_DYN_MAKEUP_DB])
		attack := n.coeffs[0]
		release := n.coeffs[1]
		if n.kind == .Limiter {attack = 0}
		for frame in 0 ..< frames {
			detector: f32
			for c in 0 ..< channels {
				source := side != nil ? side[frame * channels + c] : buf[frame * channels + c]
				detector = max(detector, abs(source))
			}
			coefficient := detector > n.envelope ? attack : release
			n.envelope = detector + coefficient * (n.envelope - detector)
			level := linear_to_db(n.envelope)
			target: f32 = 1
			switch n.kind {
			case .Compressor:
				if level > threshold {
					target = db_to_linear((threshold - level) * (1 - 1 / ratio))
				}
				target *= makeup
			case .Limiter:
				if level > threshold {target = db_to_linear(threshold - level)}
			case .Gate:
				target = level >= threshold ? 1 : 0
			case .Gain, .Equalizer, .Filter, .Echo, .Chorus, .Flanger, .Reverb, .Distortion, .PitchShifter, .Tremolo, .Analyzer, .Spatial, .Sink:
			}
			if n.kind == .Gate {
				smoothing := target > n.gain_state ? attack : release
				n.gain_state = target + smoothing * (n.gain_state - target)
			} else {
				n.gain_state = target
			}
			for c in 0 ..< channels {buf[frame * channels + c] *= n.gain_state}
		}
	case .Distortion:
		level := clamp(p[P_DISTORTION_LEVEL], 0, 1)
		drive := 1 + level * 49
		normalize := 1 / math.tanh(drive)
		for i in 0 ..< frames * channels {
			buf[i] = math.tanh(buf[i] * drive) * normalize
		}
	case .PitchShifter:
		// Two crossfaded read heads sweep a delay window at (1 - ratio)
		// samples per sample, which shifts pitch without changing length.
		ratio := clamp(p[P_PITCH_RATIO], 0.5, 2)
		window := clamp(p[P_PITCH_WINDOW], 0.01, 0.2) * fs
		increment := (1 - ratio) / window
		for frame in 0 ..< frames {
			for c in 0 ..< channels {
				x := buf[frame * channels + c]
				delay_line_push(&n.delay, c, x)
				phase_a := n.phase
				phase_b := n.phase + 0.5
				if phase_b >= 1 {phase_b -= 1}
				a := delay_line_read(&n.delay, c, phase_a * window)
				b := delay_line_read(&n.delay, c, phase_b * window)
				weight_a := math.sin(math.PI * phase_a)
				weight_b := math.sin(math.PI * phase_b)
				buf[frame * channels + c] = a * weight_a + b * weight_b
			}
			delay_line_advance(&n.delay)
			n.phase += increment
			for n.phase >= 1 {n.phase -= 1}
			for n.phase < 0 {n.phase += 1}
		}
	case .Tremolo:
		depth := clamp(p[P_TREMOLO_DEPTH], 0, 1)
		duty := p[P_TREMOLO_DUTY]
		shape := p[P_TREMOLO_SHAPE]
		skew := p[P_TREMOLO_SKEW]
		increment := clamp(p[P_TREMOLO_FREQUENCY], 0, 40) / fs
		for frame in 0 ..< frames {
			wave := tremolo_wave(n.phase, duty, shape, skew)
			gain := 1 - depth * (1 - wave)
			for c in 0 ..< channels {buf[frame * channels + c] *= gain}
			n.phase += increment
			if n.phase >= 1 {n.phase -= 1}
		}
	case .Gain, .Analyzer, .Spatial, .Sink:
	}
}

// ---------------------------------------------------------------- offline

// Replace the device-backed engine with one that only renders when asked.
// Used by tests to measure graph output without an audio device.
init_offline :: proc(sample_rate: u32 = 48000) -> bool {
	if initialized {shutdown()}
	config := miniaudio.engine_config_init()
	config.noDevice = true
	config.channels = GRAPH_CHANNELS
	config.sampleRate = sample_rate
	if miniaudio.engine_init(&config, &audio_engine) != .SUCCESS {return false}
	initialized = true
	return true
}

// Pull `frames` stereo frames through the graph (offline engines only).
render :: proc(frames: int, allocator := context.temp_allocator) -> []f32 {
	engine := get_engine()
	if engine == nil || frames <= 0 {return nil}
	out := make([]f32, frames * GRAPH_CHANNELS, allocator)
	read: u64
	miniaudio.engine_read_pcm_frames(engine, raw_data(out), u64(frames), &read)
	return out
}

// Detach `bus` only if it still feeds `expected`; the bus may have been
// reused by another connection after `expected` was destroyed.
node_disconnect_from :: proc(source: ^Node, bus: int, expected: ^Node) {
	if source == nil || bus < 0 || bus >= NODE_FANOUT {return}
	attached := intrinsics.atomic_load(&source.base.pOutputBuses[bus].pInputNode)
	if attached != cast(^miniaudio.node)expected {return}
	miniaudio.node_detach_output_bus(cast(^miniaudio.node)source, u32(bus))
}
