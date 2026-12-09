package audio

// Allocation-free DSP building blocks used by the audio graph nodes. Every
// processor works on one sample per channel so nodes can interleave freely.
// State is sized on the main thread; the process procs never allocate.

import "core:math"

DSP_MAX_CHANNELS :: 2

db_to_linear :: proc "contextless" (db: f32) -> f32 {
	if db <= -80 {return 0}
	return math.pow(10, db / 20)
}

linear_to_db :: proc "contextless" (value: f32) -> f32 {
	if value <= 0.0001 {return -80}
	return 20 * math.log10(value)
}

// ---------------------------------------------------------------- biquad

Biquad_Kind :: enum u8 {
	Lowpass,
	Highpass,
	Bandpass,
	Notch,
	Peak,
	LowShelf,
	HighShelf,
	Lowpass1,
	Highpass1,
	Passthrough,
}

Biquad :: struct {
	b0, b1, b2, a1, a2: f32,
	z1, z2:             [DSP_MAX_CHANNELS]f32,
}

// RBJ audio-EQ-cookbook coefficients. One-pole variants are expressed as
// biquads with zeroed second-order terms so a cascade can mix both.
biquad_design :: proc "contextless" (
	b: ^Biquad,
	kind: Biquad_Kind,
	sample_rate, frequency, q, gain_db: f32,
) {
	nyquist := sample_rate * 0.5
	f := clamp(frequency, 10, nyquist * 0.98)
	q := max(q, 0.05)
	w0 := 2 * math.PI * f / sample_rate
	cos_w0 := math.cos(w0)
	sin_w0 := math.sin(w0)
	alpha := sin_w0 / (2 * q)
	a := math.pow(f32(10), gain_db / 40)

	b0, b1, b2, a0, a1, a2: f32
	switch kind {
	case .Lowpass:
		b0 = (1 - cos_w0) / 2;b1 = 1 - cos_w0;b2 = (1 - cos_w0) / 2
		a0 = 1 + alpha;a1 = -2 * cos_w0;a2 = 1 - alpha
	case .Highpass:
		b0 = (1 + cos_w0) / 2;b1 = -(1 + cos_w0);b2 = (1 + cos_w0) / 2
		a0 = 1 + alpha;a1 = -2 * cos_w0;a2 = 1 - alpha
	case .Bandpass:
		b0 = alpha;b1 = 0;b2 = -alpha
		a0 = 1 + alpha;a1 = -2 * cos_w0;a2 = 1 - alpha
	case .Notch:
		b0 = 1;b1 = -2 * cos_w0;b2 = 1
		a0 = 1 + alpha;a1 = -2 * cos_w0;a2 = 1 - alpha
	case .Peak:
		b0 = 1 + alpha * a;b1 = -2 * cos_w0;b2 = 1 - alpha * a
		a0 = 1 + alpha / a;a1 = -2 * cos_w0;a2 = 1 - alpha / a
	case .LowShelf:
		sq := 2 * math.sqrt(a) * alpha
		b0 = a * ((a + 1) - (a - 1) * cos_w0 + sq)
		b1 = 2 * a * ((a - 1) - (a + 1) * cos_w0)
		b2 = a * ((a + 1) - (a - 1) * cos_w0 - sq)
		a0 = (a + 1) + (a - 1) * cos_w0 + sq
		a1 = -2 * ((a - 1) + (a + 1) * cos_w0)
		a2 = (a + 1) + (a - 1) * cos_w0 - sq
	case .HighShelf:
		sq := 2 * math.sqrt(a) * alpha
		b0 = a * ((a + 1) + (a - 1) * cos_w0 + sq)
		b1 = -2 * a * ((a - 1) + (a + 1) * cos_w0)
		b2 = a * ((a + 1) + (a - 1) * cos_w0 - sq)
		a0 = (a + 1) - (a - 1) * cos_w0 + sq
		a1 = 2 * ((a - 1) - (a + 1) * cos_w0)
		a2 = (a + 1) - (a - 1) * cos_w0 - sq
	case .Lowpass1:
		k := math.exp(-2 * math.PI * f / sample_rate)
		b0 = 1 - k;b1 = 0;b2 = 0
		a0 = 1;a1 = -k;a2 = 0
	case .Highpass1:
		k := math.exp(-2 * math.PI * f / sample_rate)
		b0 = (1 + k) / 2;b1 = -(1 + k) / 2;b2 = 0
		a0 = 1;a1 = -k;a2 = 0
	case .Passthrough:
		b0 = 1;a0 = 1
	}
	b.b0 = b0 / a0
	b.b1 = b1 / a0
	b.b2 = b2 / a0
	b.a1 = a1 / a0
	b.a2 = a2 / a0
}

biquad_reset :: proc "contextless" (b: ^Biquad) {
	b.z1 = {}
	b.z2 = {}
}

// Transposed direct form II.
biquad_process :: #force_inline proc "contextless" (b: ^Biquad, channel: int, x: f32) -> f32 {
	y := b.b0 * x + b.z1[channel]
	b.z1[channel] = b.b1 * x - b.a1 * y + b.z2[channel]
	b.z2[channel] = b.b2 * x - b.a2 * y
	return y
}

// ---------------------------------------------------------------- delay line

Delay_Line :: struct {
	buffer: [DSP_MAX_CHANNELS][]f32,
	length: int,
	write:  int,
}

delay_line_init :: proc(d: ^Delay_Line, length: int) {
	delay_line_destroy(d)
	d.length = max(length, 2)
	for channel in 0 ..< DSP_MAX_CHANNELS {d.buffer[channel] = make([]f32, d.length)}
	d.write = 0
}

delay_line_destroy :: proc(d: ^Delay_Line) {
	for channel in 0 ..< DSP_MAX_CHANNELS {
		if d.buffer[channel] != nil {delete(d.buffer[channel])}
		d.buffer[channel] = nil
	}
	d.length = 0
}

delay_line_clear :: proc "contextless" (d: ^Delay_Line) {
	for channel in 0 ..< DSP_MAX_CHANNELS {
		for &sample in d.buffer[channel] {sample = 0}
	}
}

delay_line_push :: #force_inline proc "contextless" (d: ^Delay_Line, channel: int, x: f32) {
	d.buffer[channel][d.write] = x
}

// Advance once per frame, after every channel has pushed its sample.
delay_line_advance :: #force_inline proc "contextless" (d: ^Delay_Line) {
	d.write += 1
	if d.write >= d.length {d.write = 0}
}

// Linear-interpolated read `delay` samples behind the most recent push.
delay_line_read :: #force_inline proc "contextless" (d: ^Delay_Line, channel: int, delay: f32) -> f32 {
	if d.length < 2 {return 0}
	delay := clamp(delay, 0, f32(d.length - 2))
	whole := int(delay)
	frac := delay - f32(whole)
	i0 := d.write - whole
	if i0 < 0 {i0 += d.length}
	i1 := i0 - 1
	if i1 < 0 {i1 += d.length}
	buf := d.buffer[channel]
	return buf[i0] * (1 - frac) + buf[i1] * frac
}

// ---------------------------------------------------------------- envelope

// One-pole smoothing coefficient for a time constant in seconds.
time_coefficient :: proc "contextless" (seconds, sample_rate: f32) -> f32 {
	if seconds <= 0 {return 0}
	return math.exp(-1 / (seconds * sample_rate))
}

// ---------------------------------------------------------------- reverb

// Freeverb-style reverb: eight parallel lowpass-feedback combs into four
// series allpasses per channel, with a stereo spread and a predelay.
REVERB_COMBS :: [8]int{1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617}
REVERB_ALLPASSES :: [4]int{556, 441, 341, 225}
REVERB_SPREAD :: 23

Reverb_Comb :: struct {
	buffer: []f32,
	index:  int,
	store:  f32,
}

Reverb_Allpass :: struct {
	buffer: []f32,
	index:  int,
}

Reverb :: struct {
	combs:     [DSP_MAX_CHANNELS][8]Reverb_Comb,
	allpasses: [DSP_MAX_CHANNELS][4]Reverb_Allpass,
	predelay:  Delay_Line,
	low_shelf: Biquad,
	high_cut:  Biquad,
	feedback:  f32,
	damping:   f32,
	diffusion: f32,
	predelay_samples: f32,
}

reverb_init :: proc(r: ^Reverb, sample_rate: f32) {
	reverb_destroy(r)
	scale := sample_rate / 44100
	combs := REVERB_COMBS
	allpasses := REVERB_ALLPASSES
	for channel in 0 ..< DSP_MAX_CHANNELS {
		spread := channel * REVERB_SPREAD
		for length, i in combs {
			r.combs[channel][i].buffer = make([]f32, max(int(f32(length + spread) * scale), 1))
		}
		for length, i in allpasses {
			r.allpasses[channel][i].buffer = make([]f32, max(int(f32(length + spread) * scale), 1))
		}
	}
	delay_line_init(&r.predelay, int(sample_rate * 0.5) + 2)
	r.feedback = 0.84
	r.damping = 0.2
	r.diffusion = 0.5
}

reverb_destroy :: proc(r: ^Reverb) {
	for channel in 0 ..< DSP_MAX_CHANNELS {
		for &comb in r.combs[channel] {
			if comb.buffer != nil {delete(comb.buffer)}
			comb = {}
		}
		for &allpass in r.allpasses[channel] {
			if allpass.buffer != nil {delete(allpass.buffer)}
			allpass = {}
		}
	}
	delay_line_destroy(&r.predelay)
}

// Map a decay time (RT60, seconds) to comb feedback using the average comb
// length so longer delays and longer tails stay consistent.
reverb_configure :: proc "contextless" (
	r: ^Reverb,
	sample_rate, decay_time, high_cut, density, diffusion, predelay_seconds: f32,
	low_shelf_frequency, low_shelf_gain_db: f32,
) {
	average_delay := f32(1350) / 44100
	decay := max(decay_time, 0.05)
	r.feedback = clamp(math.pow(f32(10), -3 * average_delay / decay), 0, 0.98)
	r.feedback *= 0.7 + 0.3 * clamp(density, 0, 1)
	cut := clamp(high_cut, 20, sample_rate * 0.49)
	r.damping = clamp(1 - cut / (sample_rate * 0.49), 0, 0.95)
	r.diffusion = 0.2 + 0.5 * clamp(diffusion, 0, 1)
	r.predelay_samples = clamp(predelay_seconds, 0, 0.45) * sample_rate
	biquad_design(&r.low_shelf, .LowShelf, sample_rate, low_shelf_frequency, 0.707, low_shelf_gain_db)
	biquad_design(&r.high_cut, .Lowpass, sample_rate, cut, 0.707, 0)
}

reverb_process :: proc "contextless" (r: ^Reverb, channel: int, x: f32) -> f32 {
	delay_line_push(&r.predelay, channel, x)
	input := delay_line_read(&r.predelay, channel, r.predelay_samples) * 0.015
	out: f32
	for &comb in r.combs[channel] {
		if len(comb.buffer) == 0 {continue}
		y := comb.buffer[comb.index]
		comb.store = y * (1 - r.damping) + comb.store * r.damping
		comb.buffer[comb.index] = input + comb.store * r.feedback
		comb.index += 1
		if comb.index >= len(comb.buffer) {comb.index = 0}
		out += y
	}
	for &allpass in r.allpasses[channel] {
		if len(allpass.buffer) == 0 {continue}
		buffered := allpass.buffer[allpass.index]
		allpass.buffer[allpass.index] = out + buffered * r.diffusion
		out = buffered - out
		allpass.index += 1
		if allpass.index >= len(allpass.buffer) {allpass.index = 0}
	}
	out = biquad_process(&r.low_shelf, channel, out)
	return biquad_process(&r.high_cut, channel, out)
}

reverb_clear :: proc "contextless" (r: ^Reverb) {
	for channel in 0 ..< DSP_MAX_CHANNELS {
		for &comb in r.combs[channel] {
			for &sample in comb.buffer {sample = 0}
			comb.store = 0
		}
		for &allpass in r.allpasses[channel] {
			for &sample in allpass.buffer {sample = 0}
		}
	}
	delay_line_clear(&r.predelay)
	biquad_reset(&r.low_shelf)
	biquad_reset(&r.high_cut)
}

// ---------------------------------------------------------------- spectrum

// In-place radix-2 FFT. len(re) must be a power of two.
fft :: proc(re, im: []f32) {
	n := len(re)
	if n < 2 || n & (n - 1) != 0 || len(im) != n {return}
	j := 0
	for i in 1 ..< n {
		bit := n >> 1
		for j & bit != 0 {
			j ~= bit
			bit >>= 1
		}
		j |= bit
		if i < j {
			re[i], re[j] = re[j], re[i]
			im[i], im[j] = im[j], im[i]
		}
	}
	for size := 2; size <= n; size <<= 1 {
		angle := -2 * math.PI / f32(size)
		w_re := math.cos(angle)
		w_im := math.sin(angle)
		for start := 0; start < n; start += size {
			cur_re: f32 = 1
			cur_im: f32 = 0
			half := size / 2
			for k in 0 ..< half {
				a := start + k
				b := a + half
				t_re := re[b] * cur_re - im[b] * cur_im
				t_im := re[b] * cur_im + im[b] * cur_re
				re[b] = re[a] - t_re
				im[b] = im[a] - t_im
				re[a] += t_re
				im[a] += t_im
				next_re := cur_re * w_re - cur_im * w_im
				cur_im = cur_re * w_im + cur_im * w_re
				cur_re = next_re
			}
		}
	}
}

// Hann-windowed magnitude spectrum of `samples` (power-of-two length) into
// `out`, which receives len(samples)/2 bins normalized so a full-scale sine
// peaks near 1.
magnitude_spectrum :: proc(samples: []f32, out: []f32) {
	n := len(samples)
	if n < 2 || n & (n - 1) != 0 {return}
	re := make([]f32, n, context.temp_allocator)
	im := make([]f32, n, context.temp_allocator)
	for sample, i in samples {
		window := 0.5 - 0.5 * math.cos(2 * math.PI * f32(i) / f32(n - 1))
		re[i] = sample * window
	}
	fft(re, im)
	bins := min(len(out), n / 2)
	scale := 4 / f32(n)
	for i in 0 ..< bins {
		out[i] = math.sqrt(re[i] * re[i] + im[i] * im[i]) * scale
	}
}
