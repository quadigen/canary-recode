package main

import kineffi "../src/engine/bindings"
import sdl3 "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_lf :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("playtest log forward smoke failed")
	}
}

lf_step :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	surface: ^kineffi.KineSkiaSurface,
	frames: int,
) {
	for frame in 0 ..< frames {
		engine_runtime.Environment_Update_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Update_Step(client, client_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(client, client_vm, 1.0 / 60.0)
		// Packets cross a real socket, so give them real time to arrive.
		time.sleep(4 * time.Millisecond)
		if surface != nil {
			engine_runtime.Environment_Render_2D(client, client_vm, surface, 640, 480, 1.0 / 60.0)
			engine_runtime.Environment_Render_Overlay(
				client,
				client_vm,
				surface,
				640,
				480,
				1.0 / 60.0,
			)
		}
	}
}

lf_mouse :: proc(kind: type_of(sdl3.Event{}.type), x, y: f32) -> sdl3.Event {
	e: sdl3.Event
	e.type = kind
	e.button.button = sdl3.BUTTON_LEFT
	e.button.clicks = 1
	e.button.x = x
	e.button.y = y
	e.motion.x = x
	e.motion.y = y
	return e
}

main :: proc() {
	target.set_playtest(true)
	defer target.set_playtest(false)

	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	client_view: renderer.RendererObject
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, &client_view, .Client)
	vm.AddGlobal_Boolean(&client_vm, "IsPlaytest", true)

	surface := kineffi.Kine_Skia_Surface_Create(640, 480)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)

	run_lf(
		&server_vm,
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39419))
print("early server line")
local floor = Instance.new("Part", workspace)
floor.Name = "Floor"
floor.Anchored = true
floor.Size = vector.create(4000, 1, 4000)
floor.CFrame = CFrame.new(0, -0.5, 0)
`,
		"lf_server_setup",
	)

	run_lf(
		&client_vm,
		`
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39419))
print("client only line")
`,
		"lf_client_connect",
	)

	lf_step(&server, &server_vm, &client, &client_vm, surface, 60)

	run_lf(&server_vm, `
print("server hello")
warn("server warning")
`, "lf_server_live")

	lf_step(&server, &server_vm, &client, &client_vm, surface, 60)

	run_lf(
		&client_vm,
		`
local logs = game:GetService("LogService")
local seen = {}
for _, entry in ipairs(logs:GetLogHistory()) do
	seen[entry.message] = entry.type
end
assert(seen["[Playtest server] early server line"] == "Log", "backlog server line should forward")
assert(seen["[Playtest server] server hello"] == "Log", "live server line should forward")
assert(seen["[Playtest server] server warning"] == "Warn", "server warning should forward with its kind")
assert(seen["client only line"] == "Log", "client line should stay local")
`,
		"lf_client_history",
	)

	run_lf(
		&server_vm,
		`
for _, entry in ipairs(game:GetService("LogService"):GetLogHistory()) do
	assert(not string.find(entry.message, "[Playtest server]", 1, true), "server history must not contain forwarded copies")
end
`,
		"lf_server_history",
	)

	// Open the F9 overlay in the playtest client and click the Server tab.
	event := sdl3.Event{}
	event.type = .KEY_DOWN
	event.key.scancode = .F9
	engine_runtime.Environment_SetEvent(&client, &client_vm, event)
	lf_step(&server, &server_vm, &client, &client_vm, surface, 30)

	run_lf(
		&client_vm,
		`
local p = game.CoreGui.ConsoleOverlay.Panel
assert(p.ServerTab ~= nil, "Server tab should appear in a playtest client")
assert(string.match(p.ServerTab.Text, "^Server %d+$"), "Server tab label: " .. p.ServerTab.Text)
local pos = p.ServerTab.AbsolutePosition
local size = p.ServerTab.AbsoluteSize
_G.lfTabX = pos.X + size.X / 2
_G.lfTabY = pos.Y + size.Y / 2
assert(p.LatestButton.Text == "Follow: On", p.LatestButton.Text)
`,
		"lf_overlay_tabs",
	)

	vm.GetGlobal(client_vm.L, "_G")
	vm.GetField(client_vm.L, -1, "lfTabX")
	tab_x, tab_x_ok := vm.ToNumber(client_vm.L, -1)
	vm.Pop(client_vm.L)
	vm.GetField(client_vm.L, -1, "lfTabY")
	tab_y, tab_y_ok := vm.ToNumber(client_vm.L, -1)
	vm.Pop(client_vm.L, 2)
	assert(tab_x_ok && tab_y_ok, "tab coordinates unavailable")

	engine_runtime.Environment_SetEvent(
		&client,
		&client_vm,
		lf_mouse(.MOUSE_MOTION, f32(tab_x), f32(tab_y)),
	)
	engine_runtime.Environment_SetEvent(
		&client,
		&client_vm,
		lf_mouse(.MOUSE_BUTTON_DOWN, f32(tab_x), f32(tab_y)),
	)
	engine_runtime.Environment_SetEvent(
		&client,
		&client_vm,
		lf_mouse(.MOUSE_BUTTON_UP, f32(tab_x), f32(tab_y)),
	)
	lf_step(&server, &server_vm, &client, &client_vm, surface, 30)

	run_lf(
		&client_vm,
		`
local p = game.CoreGui.ConsoleOverlay.Panel
local found_server = false
for _, row in ipairs(p.Logs:GetChildren()) do
	if row:IsA("TextLabel") and row.Visible then
		assert(not row.Text:find("client only line", 1, true), "Server tab must hide client logs")
		assert(not row.Text:find("%[Playtest server%]", 1, false), "Server tab should strip the prefix: " .. row.Text)
		if row.Text:find("server hello", 1, true) then found_server = true end
	end
end
assert(found_server, "Server tab should show the forwarded server line")
`,
		"lf_overlay_server_tab",
	)

	// Without playtest, forwarding must stop entirely.
	target.set_playtest(false)
	run_lf(&server_vm, `print("must not forward")`, "lf_server_after_playtest")
	lf_step(&server, &server_vm, &client, &client_vm, surface, 30)
	run_lf(
		&client_vm,
		`
for _, entry in ipairs(game:GetService("LogService"):GetLogHistory()) do
	assert(entry.message ~= "[Playtest server] must not forward", "logs must not forward outside playtest")
end
`,
		"lf_no_forward_outside_playtest",
	)
	target.set_playtest(true)

	run_lf(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "lf_server_stop")
	run_lf(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "lf_client_stop")
	vm.Close(&client_vm)
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
	fmt.println("PLAYTEST_LOG_FORWARD_SMOKE_PASSED")
}
