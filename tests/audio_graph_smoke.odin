package main

// Renders the audio graph offline and checks real signal levels: wires,
// effects, emitter/listener spatialization, the analyzer, legacy Sound
// rolloff, SoundGroups and SoundEffects.

import audio "../src/engine/audio"
import classes "../src/engine/classes"
import serializer "../src/engine/serializer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:encoding/endian"
import "core:fmt"
import "core:math"
import "core:os"
import "core:strings"

SAMPLE_RATE :: 48000
TONE_PATH :: "audio_graph_smoke_tone.wav"

run :: proc(script_vm: ^vm.VM, source: string, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		panic("audio graph smoke test failed")
	}
}

// 2 s mono 16-bit 440 Hz sine at half scale.
write_tone :: proc(path: string) {
	frames := SAMPLE_RATE * 2
	data := make([dynamic]u8)
	defer delete(data)
	put_u32 :: proc(data: ^[dynamic]u8, value: u32) {
		bytes: [4]u8
		endian.put_u32(bytes[:], .Little, value)
		append(data, ..bytes[:])
	}
	put_u16 :: proc(data: ^[dynamic]u8, value: u16) {
		bytes: [2]u8
		endian.put_u16(bytes[:], .Little, value)
		append(data, ..bytes[:])
	}
	append(&data, ..transmute([]u8)string("RIFF"))
	put_u32(&data, u32(36 + frames * 2))
	append(&data, ..transmute([]u8)string("WAVEfmt "))
	put_u32(&data, 16)
	put_u16(&data, 1)
	put_u16(&data, 1)
	put_u32(&data, SAMPLE_RATE)
	put_u32(&data, SAMPLE_RATE * 2)
	put_u16(&data, 2)
	put_u16(&data, 16)
	append(&data, ..transmute([]u8)string("data"))
	put_u32(&data, u32(frames * 2))
	for i in 0 ..< frames {
		sample := 0.5 * math.sin(2 * math.PI * 440 * f64(i) / SAMPLE_RATE)
		put_u16(&data, transmute(u16)i16(sample * 32767))
	}
	err := os.write_entire_file(path, data[:])
	assert(err == nil, "could not write test tone")
}

// One frame: step instances, render 50 ms of audio, step again so meters
// read by Sound/SoundGroup stepping see the rendered block.
frame :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM) {
	engine_runtime.Environment_Update_Step(environment, script_vm, 0.05)
	_ = audio.render(SAMPLE_RATE / 20)
	engine_runtime.Environment_Update_Step(environment, script_vm, 0.05)
}

frames :: proc(environment: ^engine_runtime.Environment, script_vm: ^vm.VM, count: int) {
	for _ in 0 ..< count {frame(environment, script_vm)}
}

dsp_checks :: proc() {
	// A 24 dB/oct lowpass at 200 Hz must strongly attenuate 4 kHz.
	filters: [2]audio.Biquad
	for &f in filters {audio.biquad_design(&f, .Lowpass, SAMPLE_RATE, 200, 0.707, 0)}
	peak: f32
	for i in 0 ..< SAMPLE_RATE / 4 {
		x := f32(math.sin(2 * math.PI * 4000 * f64(i) / SAMPLE_RATE))
		for &f in filters {x = audio.biquad_process(&f, 0, x)}
		if i > SAMPLE_RATE / 8 {peak = max(peak, abs(x))}
	}
	assert(peak < 0.01, "lowpass must attenuate far above cutoff")

	// The spectrum of a bin-centered sine peaks at that bin.
	window := make([]f32, audio.ANALYZER_WINDOW)
	defer delete(window)
	for &sample, i in window {sample = f32(math.sin(2 * math.PI * 32 * f64(i) / f64(len(window))))}
	bins := make([]f32, audio.ANALYZER_WINDOW / 2)
	defer delete(bins)
	audio.magnitude_spectrum(window, bins)
	best := 0
	for value, i in bins {if value > bins[best] {best = i}}
	assert(best == 32, "spectrum peak must land on the tone's bin")
	assert(bins[best] > 0.8 && bins[best] < 1.2, "full-scale sine must read near 1")
}

main :: proc() {
	dsp_checks()
	assert(audio.init_offline(SAMPLE_RATE), "offline audio engine must initialize")
	write_tone(TONE_PATH)
	defer os.remove(TONE_PATH)
	cwd, cwd_err := os.get_working_directory(context.allocator)
	assert(cwd_err == nil)
	tone := strings.concatenate({cwd, "/", TONE_PATH})

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run(&script_vm, fmt.tprintf(`TONE = %q`, tone), "setup")

	// ---- wires, fader, bypass, analyzer, WiringChanged
	run(
		&script_vm,
		`
player = Instance.new("AudioPlayer")
player.Asset = TONE
player.Looping = true
player.Parent = workspace
fader = Instance.new("AudioFader")
fader.Volume = 0.5
fader.Parent = workspace
analyzer = Instance.new("AudioAnalyzer")
analyzer.Parent = workspace
wiringEvents = 0
wiringConnection = player.WiringChanged:Connect(function(connected, pin, wire, other)
	assert(pin == "Output" and other == fader)
	wiringEvents += 1
end)
local a = Instance.new("Wire")
a.SourceInstance = player
a.TargetInstance = fader
a.Parent = workspace
local b = Instance.new("Wire")
b.SourceInstance = fader
b.TargetInstance = analyzer
b.Parent = workspace
wireA, wireB = a, b
assert(#player:GetOutputPins() == 1 and player:GetOutputPins()[1] == "Output")
assert(#player:GetInputPins() == 0)
assert(#analyzer:GetInputPins() == 1)
player:Play()
`,
		"wires",
	)
	frames(&environment, &script_vm, 4)
	run(
		&script_vm,
		`
assert(wireA.Connected and wireB.Connected, "wires must connect")
assert(wiringEvents == 1, "WiringChanged must fire once on the source, got " .. wiringEvents)
wiringConnection:Disconnect()
assert(#player:GetConnectedWires("Output") == 1)
assert(player.IsReady and player.IsPlaying)
assert(math.abs(player.TimeLength - 2) < 0.01, "TimeLength " .. player.TimeLength)
assert(math.abs(analyzer.PeakLevel - 0.25) < 0.03, "fader 0.5 => 0.25 peak, got " .. analyzer.PeakLevel)
fader.Bypass = true
`,
		"wire levels",
	)
	frames(&environment, &script_vm, 2)
	run(
		&script_vm,
		`
assert(math.abs(analyzer.PeakLevel - 0.5) < 0.03, "bypassed fader => 0.5 peak, got " .. analyzer.PeakLevel)
local spectrum = analyzer:GetSpectrum()
assert(#spectrum == 512)
local best = 1
for i, v in spectrum do if v > spectrum[best] then best = i end end
local hz = (best - 1) * 48000 / 1024
assert(math.abs(hz - 440) < 50, "spectrum peak should be near 440 Hz, got " .. hz)
fader.Bypass = false
`,
		"bypass and spectrum",
	)

	// ---- effects: lowpass filter far below the tone silences it
	run(
		&script_vm,
		`
filter = Instance.new("AudioFilter")
filter.FilterType = Enum.AudioFilterType.Lowpass48dB
filter.Frequency = 60
filter.Parent = workspace
wireA.TargetInstance = filter
local c = Instance.new("Wire")
c.SourceInstance = filter
c.TargetInstance = fader
c.Parent = workspace
`,
		"filter",
	)
	frames(&environment, &script_vm, 6)
	run(
		&script_vm,
		`
assert(analyzer.PeakLevel < 0.01, "48 dB/oct lowpass at 60 Hz must silence 440 Hz, got " .. analyzer.PeakLevel)
wireA.TargetInstance = fader
`,
		"filter levels",
	)

	// ---- emitter -> listener spatialization
	run(
		&script_vm,
		`
local listenerPart = Instance.new("Part")
listenerPart.Anchored = true
listenerPart.CFrame = CFrame.new(0, 0, 0)
listenerPart.Parent = workspace
emitterPart = Instance.new("Part")
emitterPart.Anchored = true
emitterPart.CFrame = CFrame.new(0, 0, -20)
emitterPart.Parent = workspace
emitter = Instance.new("AudioEmitter")
emitter.Parent = emitterPart
listener = Instance.new("AudioListener")
listener.Parent = listenerPart
local w = Instance.new("Wire")
w.SourceInstance = player
w.TargetInstance = emitter
w.Parent = workspace
spatialAnalyzer = Instance.new("AudioAnalyzer")
spatialAnalyzer.Parent = workspace
local o = Instance.new("Wire")
o.SourceInstance = listener
o.TargetInstance = spatialAnalyzer
o.Parent = workspace
`,
		"spatial",
	)
	frames(&environment, &script_vm, 4)
	run(
		&script_vm,
		`
assert(math.abs(emitter:GetAudibilityFor(listener) - 0.5) < 0.01, "inverse rolloff at 2x reference => 0.5")
assert(#emitter:GetInteractingListeners() == 1)
assert(math.abs(spatialAnalyzer.PeakLevel - 0.25) < 0.03, "centered emitter at 0.5 gain, got " .. spatialAnalyzer.PeakLevel)
emitter:SetDistanceAttenuation({[0] = 1, [10] = 1, [30] = 0})
assert(math.abs(emitter:GetAudibilityFor(listener) - 0.5) < 0.01, "custom curve midpoint")
listener.AudioInteractionGroup = "Other"
`,
		"spatial levels",
	)
	frames(&environment, &script_vm, 3)
	run(
		&script_vm,
		`
assert(spatialAnalyzer.PeakLevel < 0.001, "different interaction groups must not hear each other")
listener.AudioInteractionGroup = ""
emitter:Destroy()
`,
		"interaction groups",
	)
	frames(&environment, &script_vm, 3)
	run(
		&script_vm,
		`
assert(spatialAnalyzer.PeakLevel < 0.001, "destroyed emitter must go silent")
`,
		"emitter destroy",
	)

	// ---- clones remap wires inside the copied subtree
	run(
		&script_vm,
		`
local model = Instance.new("Model")
local p = Instance.new("AudioPlayer", model)
local f = Instance.new("AudioFader", model)
local w = Instance.new("Wire", model)
w.SourceInstance = p
w.TargetInstance = f
local copy = model:Clone()
local cw = copy:FindFirstChildOfClass("Wire")
assert(cw.SourceInstance == copy:FindFirstChildOfClass("AudioPlayer"), "cloned wire source must remap")
assert(cw.TargetInstance == copy:FindFirstChildOfClass("AudioFader"), "cloned wire target must remap")
player:Stop()
`,
		"clone",
	)

	// ---- legacy Sound: rolloff modes, SoundGroup volume, SoundEffects
	run(
		&script_vm,
		`
local SoundService = game:GetService("SoundService")
SoundService:SetListener(Enum.ListenerType.CFrame, CFrame.new(0, 0, 0))
local kind = SoundService:GetListener()
assert(kind == Enum.ListenerType.CFrame)
local part = Instance.new("Part")
part.Anchored = true
part.CFrame = CFrame.new(0, 0, -20)
part.Parent = workspace
sound = Instance.new("Sound")
sound.SoundId = TONE
sound.Looped = true
sound.Volume = 1
sound.RollOffMode = Enum.RollOffMode.Linear
sound.RollOffMinDistance = 10
sound.RollOffMaxDistance = 30
sound.Parent = part
assert(sound.RollOffMode == Enum.RollOffMode.Linear)
group = Instance.new("SoundGroup")
group.Volume = 0.5
group.Parent = SoundService
sound.SoundGroup = group
sound:Play()
`,
		"legacy",
	)
	frames(&environment, &script_vm, 4)
	// Tone RMS at half scale is 0.354; PlaybackLoudness is RMS x 1000.
	run(
		&script_vm,
		`
local linear = sound.PlaybackLoudness
assert(math.abs(linear - 177) < 25, "linear rolloff halfway => ~177 loudness, got " .. linear)
assert(math.abs(group.PlaybackLoudness - linear * 0.5) < 15, "group volume 0.5 halves loudness, got " .. group.PlaybackLoudness)
assert(sound.TimePosition > 0, "file-backed TimePosition must advance")
sound.RollOffMode = Enum.RollOffMode.LinearSquare
`,
		"legacy levels",
	)
	frames(&environment, &script_vm, 3)
	run(
		&script_vm,
		`
assert(math.abs(sound.PlaybackLoudness - 88) < 20, "linear-square => quarter gain, got " .. sound.PlaybackLoudness)
sound.RollOffMode = Enum.RollOffMode.Linear
local reverb = Instance.new("ReverbSoundEffect")
reverb.DryLevel = -80
reverb.WetLevel = -80
reverb.Parent = group
muteEffect = reverb
`,
		"legacy effects",
	)
	frames(&environment, &script_vm, 3)
	run(
		&script_vm,
		`
assert(group.PlaybackLoudness < 2, "fully dry/wet-muted group reverb silences the group, got " .. group.PlaybackLoudness)
muteEffect.Enabled = false
`,
		"effect mute",
	)
	frames(&environment, &script_vm, 3)
	run(
		&script_vm,
		`
assert(group.PlaybackLoudness > 60, "disabling the effect restores the group, got " .. group.PlaybackLoudness)
assert(muteEffect:IsA("SoundEffect"))
sound:Stop()
`,
		"effect enable",
	)

	// ---- .kine round trip keeps wire endpoints, SoundGroup and parameters
	run(
		&script_vm,
		`
saveModel = Instance.new("Model")
local p = Instance.new("AudioPlayer", saveModel)
p.Name = "P"
p.Volume = 0.7
p.Looping = true
local r = Instance.new("AudioReverb", saveModel)
r.Name = "R"
r.WetLevel = -12
r.Bypass = true
local w = Instance.new("Wire", saveModel)
w.SourceInstance = p
w.TargetInstance = r
local g = Instance.new("SoundGroup", saveModel)
g.Name = "G"
g.Volume = 2
local s = Instance.new("Sound", saveModel)
s.SoundGroup = g
s.RollOffMode = Enum.RollOffMode.InverseTapered
local e = Instance.new("EchoSoundEffect", s)
e.Feedback = 0.25
e.Priority = 3
`,
		"save",
	)
	vm.GetGlobal(script_vm.L, "saveModel")
	model := classes.Object_From_Argument(script_vm.L, -1)
	vm.Pop(script_vm.L)
	data, save_err := serializer.Serialize(&environment.classes, script_vm.L, model)
	assert(serializer.Error_Is_None(save_err), serializer.Error_String(save_err))
	defer delete(data)
	loaded, load_err := serializer.Deserialize(&environment.classes, script_vm.L, nil, data)
	assert(serializer.Error_Is_None(load_err), serializer.Error_String(load_err))
	classes.Push_Object(script_vm.L, loaded)
	vm.SetGlobal(script_vm.L, "loadedModel")
	run(
		&script_vm,
		`
local m = loadedModel
local w = m:FindFirstChildOfClass("Wire")
assert(w.SourceInstance == m.P and w.TargetInstance == m.R, "wire endpoints must survive .kine")
assert(math.abs(m.P.Volume - 0.7) < 1e-6 and m.P.Looping)
assert(m.R.WetLevel == -12 and m.R.Bypass)
assert(m.G.Volume == 2)
local s = m:FindFirstChildOfClass("Sound")
assert(s.SoundGroup == m.G, "Sound.SoundGroup must survive .kine")
assert(s.RollOffMode == Enum.RollOffMode.InverseTapered)
local e = s:FindFirstChildOfClass("EchoSoundEffect")
assert(e.Feedback == 0.25 and e.Priority == 3)
`,
		"load",
	)

	engine_runtime.Environment_Destroy(&environment)
	fmt.println("AUDIO_GRAPH_SMOKE_PASSED")
}
