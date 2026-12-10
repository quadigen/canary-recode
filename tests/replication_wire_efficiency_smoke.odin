package main

import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:math"
import "core:math/rand"
import "core:time"

Peer :: struct {
	env:       engine_runtime.Environment,
	script_vm: vm.VM,
}

run_script :: proc(p: ^Peer, source, name: string) {
	ok, err := vm.Run(&p.script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("replication wire efficiency smoke failed")
	}
}

rep :: proc(p: ^Peer) -> ^services.ReplicatorService {
	return cast(^services.ReplicatorService)services.Ensure_Service(&p.env.services, "ReplicatorService")
}

step :: proc(server, client: ^Peer, count: int) {
	for _ in 0 ..< count {
		services.Replication_Step(rep(server), server.script_vm.L, 1.0 / 60.0)
		services.Replication_Step(rep(client), client.script_vm.L, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
}

rotation_error :: proc(a, b: datatypes.CFrame) -> f64 {
	values_a := [9]f64{a.r00, a.r01, a.r02, a.r10, a.r11, a.r12, a.r20, a.r21, a.r22}
	values_b := [9]f64{b.r00, b.r01, b.r02, b.r10, b.r11, b.r12, b.r20, b.r21, b.r22}
	worst := 0.0
	for i in 0 ..< 9 {worst = max(worst, abs(values_a[i] - values_b[i]))}
	return worst
}

axis_angle :: proc(axis: [3]f64, angle: f64) -> datatypes.CFrame {
	length := math.sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2])
	x, y, z := axis[0] / length, axis[1] / length, axis[2] / length
	c, s := math.cos(angle), math.sin(angle)
	t := 1 - c
	return {
		r00 = t * x * x + c,
		r01 = t * x * y - s * z,
		r02 = t * x * z + s * y,
		r10 = t * x * y + s * z,
		r11 = t * y * y + c,
		r12 = t * y * z - s * x,
		r20 = t * x * z - s * y,
		r21 = t * y * z + s * x,
		r22 = t * z * z + c,
	}
}

quaternion_round_trip :: proc() {
	worst := 0.0
	cases := [?]datatypes.CFrame {
		axis_angle({1, 0, 0}, 0),
		axis_angle({0, 1, 0}, math.PI),
		axis_angle({1, 0, 0}, math.PI),
		axis_angle({0, 0, 1}, -math.PI / 2),
		axis_angle({1, 1, 1}, 2.0943951),
	}
	for frame in cases {
		packed := services.replication_pack_quaternion(services.replication_quaternion_from_frame(frame))
		q, ok := services.replication_unpack_quaternion(packed)
		assert(ok)
		decoded: datatypes.CFrame
		services.replication_frame_rotation_from_quaternion(&decoded, q)
		worst = max(worst, rotation_error(frame, decoded))
	}
	for _ in 0 ..< 20000 {
		axis := [3]f64{rand.float64() * 2 - 1, rand.float64() * 2 - 1, rand.float64() * 2 - 1}
		if axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2] < 1e-6 {continue}
		frame := axis_angle(axis, rand.float64() * 2 * math.PI - math.PI)
		packed := services.replication_pack_quaternion(services.replication_quaternion_from_frame(frame))
		q, ok := services.replication_unpack_quaternion(packed)
		assert(ok)
		decoded: datatypes.CFrame
		services.replication_frame_rotation_from_quaternion(&decoded, q)
		worst = max(worst, rotation_error(frame, decoded))
	}
	assert(worst < 1e-5, fmt.tprintf("quaternion round trip error %v", worst))
	_, ok := services.replication_unpack_quaternion(u64(3) << 62)
	assert(!ok, "a packed quaternion with reserved bits set was accepted")
}

SERVER_SCENE :: `
game:GetService("CharacterService").CharacterAutoLoads = false
movers = {}
for i = 1, 24 do
	local p = Instance.new("Part")
	p.Name = "Mover" .. i
	p.Anchored = true
	p.Size = Vector3.new(1, 2, 3)
	p.Position = Vector3.new(i * 3, 4, 0)
	p.Parent = workspace
	movers[i] = p
end
local folder = Instance.new("Folder")
folder.Name = "Clutter"
folder.Parent = workspace
for i = 1, 400 do
	local v = Instance.new("StringValue")
	v.Name = "Value" .. i
	v.Value = "payload " .. i
	v.Parent = folder
end
function move(t)
	for i, p in movers do
		p.CFrame = CFrame.new(i * 3 + math.sin(t + i), 4 + math.cos(t * 0.5), i * 0.25) * CFrame.Angles(t + i, t * 0.7, -t * 0.3)
	end
end
`

CLIENT_CHECK :: `
local t = %v
for i = 1, 24 do
	local p = workspace:FindFirstChild("Mover" .. i)
	assert(p, "missing mover " .. i)
	local expected = CFrame.new(i * 3 + math.sin(t + i), 4 + math.cos(t * 0.5), i * 0.25) * CFrame.Angles(t + i, t * 0.7, -t * 0.3)
	local offset = (p.Position - expected.Position).Magnitude
	assert(offset < 0.01, "mover " .. i .. " is off by " .. offset)
	local a, b = p.CFrame.LookVector, expected.LookVector
	local u, v = p.CFrame.UpVector, expected.UpVector
	assert((a - b).Magnitude < 1e-4 and (u - v).Magnitude < 1e-4, "mover " .. i .. " rotation drifted")
	assert((p.Size - Vector3.new(1, 2, 3)).Magnitude < 1e-4, "mover " .. i .. " lost its size")
end
assert(#workspace.Clutter:GetChildren() == 400, "join batch lost instances: " .. #workspace.Clutter:GetChildren())
assert(workspace.Clutter.Value400.Value == "payload 400")
`

Run_Result :: struct {
	state_bytes:  u64,
	state_count:  u64,
	quantized:    u64,
	zstd_batches: u64,
	zstd_saved:   u64,
}

run_session :: proc(port: int, quantized, zstd: bool) -> Run_Result {
	server, client: Peer
	server.script_vm = vm.New()
	client.script_vm = vm.New()
	engine_runtime.Environment_Init(&server.env, &server.script_vm, nil, target.Mode.Server)
	engine_runtime.Environment_Init(&client.env, &client.script_vm, nil, target.Mode.Client)
	if !quantized {rep(&server).server_capabilities &= ~services.Replication_Capability_Quantized_Physics}
	if !zstd {rep(&server).server_capabilities &= ~services.Replication_Capability_Join_Zstd}
	run_script(&server, SERVER_SCENE, "scene")
	run_script(&server, fmt.tprintf(`assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", %d))`, port), "start")
	run_script(&client, fmt.tprintf(`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", %d))`, port), "connect")
	started := time.tick_now()
	for !rep(&client).replication_finished {
		assert(time.tick_since(started) < 20 * time.Second, "join never finished")
		step(&server, &client, 1)
	}
	step(&server, &client, 30)
	before_bytes := rep(&server).diag_kind_bytes[5]
	before_count := rep(&server).diag_kind_counts[5]
	t := 0.0
	for _ in 0 ..< 180 {
		t += 1.0 / 60.0
		run_script(&server, fmt.tprintf("move(%v)", t), "move")
		step(&server, &client, 1)
	}
	result := Run_Result {
		state_bytes  = rep(&server).diag_kind_bytes[5] - before_bytes,
		state_count  = rep(&server).diag_kind_counts[5] - before_count,
		quantized    = rep(&server).quantized_states_sent,
		zstd_batches = rep(&server).join_zstd_batches,
		zstd_saved   = rep(&server).join_zstd_bytes_saved,
	}
	step(&server, &client, 240)
	run_script(&client, fmt.tprintf(CLIENT_CHECK, t), "client_check")
	run_script(&server, `workspace.Mover1.Color = Color3.new(1, 0, 0) workspace.Mover1.Name = "Renamed"`, "recolor")
	step(&server, &client, 120)
	run_script(
		&client,
		`
local p = workspace:FindFirstChild("Renamed")
assert(p, "an appearance change was not delivered")
assert(math.abs(p.Color.R - 1) < 1e-4 and p.Color.G < 1e-4)
`,
		"appearance_check",
	)
	assert(rep(&client).malformed_packets == 0, "the client saw malformed packets")
	assert(rep(&server).malformed_packets == 0)
	run_script(&client, `game:GetService("ReplicatorService"):Stop()`, "stop_client")
	run_script(&server, `game:GetService("ReplicatorService"):Stop()`, "stop_server")
	vm.Close(&server.script_vm)
	vm.Close(&client.script_vm)
	engine_runtime.Environment_Destroy(&server.env)
	engine_runtime.Environment_Destroy(&client.env)
	return result
}

join_codec :: proc() {
	p: Peer
	p.script_vm = vm.New()
	engine_runtime.Environment_Init(&p.env, &p.script_vm, nil, target.Mode.Server)
	service := rep(&p)
	raw: [dynamic]u8
	defer delete(raw)
	for i in 0 ..< 60 {
		frame: [dynamic]u8
		append(&frame, 'K', 'R', 'P', u8(services.Replication_Protocol_Version), 7)
		services.replication_put_u32(&frame, u32(i + 1))
		services.replication_put_u32(&frame, 0)
		services.replication_put_string(&frame, "Part")
		services.replication_put_string(&frame, fmt.tprintf("Brick%d", i))
		services.replication_put_string(&frame, "Workspace")
		services.replication_put_u32(&frame, 0)
		services.replication_put_u32(&raw, u32(len(frame)))
		append(&raw, ..frame[:])
		delete(frame)
	}
	packed, ok := services.replication_join_compress(service, raw[:])
	assert(ok, "the join dictionary did not compress a spawn batch")
	defer delete(packed)
	assert(len(packed) * 3 < len(raw), fmt.tprintf("weak join compression %d -> %d", len(raw), len(packed)))
	unpacked, unpacked_ok := services.replication_join_decompress(service, packed)
	assert(unpacked_ok)
	assert(len(unpacked) == len(raw))
	for i in 0 ..< len(raw) {assert(unpacked[i] == raw[i])}
	delete(unpacked)
	packed[4] ~= 0xFF
	_, mismatch := services.replication_join_decompress(service, packed)
	assert(!mismatch, "a batch compressed with another dictionary was accepted")
	packed[4] ~= 0xFF
	packed[len(packed) - 1] ~= 0x5A
	broken, corrupt := services.replication_join_decompress(service, packed)
	if corrupt {
		same := len(broken) == len(raw)
		if same {for i in 0 ..< len(raw) {if broken[i] != raw[i] {same = false; break}}}
		delete(broken)
		assert(!same, "a corrupted batch decoded to the original")
	}
	vm.Close(&p.script_vm)
	engine_runtime.Environment_Destroy(&p.env)
}

main :: proc() {
	quaternion_round_trip()
	join_codec()
	legacy := run_session(39431, false, false)
	compact := run_session(39432, true, true)
	assert(legacy.quantized == 0 && legacy.zstd_batches == 0)
	assert(compact.quantized > 0, "no quantized states were sent")
	assert(compact.zstd_batches > 0, "no zstd join batches were sent")
	legacy_avg := f64(legacy.state_bytes) / f64(max(legacy.state_count, 1))
	compact_avg := f64(compact.state_bytes) / f64(max(compact.state_count, 1))
	fmt.printf(
		"part state: legacy %.1f bytes (%d states), quantized %.1f bytes (%d states); join zstd saved %d bytes in %d batches\n",
		legacy_avg,
		legacy.state_count,
		compact_avg,
		compact.state_count,
		compact.zstd_saved,
		compact.zstd_batches,
	)
	assert(compact_avg * 2.5 < legacy_avg, "quantized part state is not much smaller than the legacy encoding")
	fmt.println("REPLICATION_WIRE_EFFICIENCY_SMOKE_PASSED")
}
