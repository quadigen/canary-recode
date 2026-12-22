package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("console server command smoke failed")
	}
}

run_internal :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(name, err)
		panic("console server command smoke failed")
	}
}

step_pair :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	count: int,
) {
	for _ in 0 ..< count {
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(client, client_vm, 1.0 / 60.0)
		time.sleep(time.Millisecond)
	}
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	vm.AddGlobal_Boolean(&server_vm, "IsPlaytest", true)
	vm.AddGlobal_Boolean(&client_vm, "IsPlaytest", true)

	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	defer {
		vm.Close(&server_vm)
		vm.Close(&client_vm)
		engine_runtime.Environment_Destroy(&server)
		engine_runtime.Environment_Destroy(&client)
	}

	run_script(
		&server_vm,
		`
local console = game:GetService("ConsoleService")
assert(console, "server scripts cannot access ConsoleService")
console:RegisterCommand("echo", function(args)
	ServerConsoleResult = table.concat(args, "|")
end, "Echo arguments from the server")
assert(#console:GetCommands() == 1)
assert(console:GetCommands()[1].Name == "echo")
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39197))
`,
		"console_server_setup",
	)

	step_pair(&server, &server_vm, &client, &client_vm, 8)
	run_script(
		&server_vm,
		`
local folder = game:GetService("ReplicatedStorage"):FindFirstChild("__KinemiumConsoleCommands")
assert(folder, "server command bridge did not create its replicated folder")
assert(folder:FindFirstChild("Commands").ClassName == "RemoteFunction")
`,
		"console_server_bridge_setup",
	)

	run_script(
		&client_vm,
		`
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39197))
`,
		"console_client_connect",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 180)

	run_script(
		&client_vm,
		`
local folder = game:GetService("ReplicatedStorage"):FindFirstChild("__KinemiumConsoleCommands")
assert(folder, "server console bridge was not replicated to the client")
local endpoint = assert(folder:FindFirstChild("Commands"))
assert(endpoint.ClassName == "RemoteFunction")
coroutine.wrap(function()
	RemoteCommands, RemoteCommandRevision = endpoint:InvokeServer("list")
end)()
`,
		"console_fetch_server_commands",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 8)
	run_script(
		&client_vm,
		`
assert(RemoteCommands and #RemoteCommands == 1, "server command list was not returned")
assert(RemoteCommands[1].Name == "echo")
assert(RemoteCommands[1].Description == "Echo arguments from the server")
assert(type(RemoteCommandRevision) == "number")
`,
		"console_verify_server_command_list",
	)

	run_internal(
		&client_vm,
		`
local console = game:GetService("ConsoleService")
console:SetRemoteCommandCount(#RemoteCommands, RemoteCommandRevision)
assert(console.HasCommands, "remote commands did not enable HasCommands")
`,
		"console_client_remote_command_count",
	)

	run_script(
		&client_vm,
		`
local endpoint = game:GetService("ReplicatedStorage").__KinemiumConsoleCommands.Commands
coroutine.wrap(function()
	RemoteRunOk, RemoteRunMessage = endpoint:InvokeServer("run", 'echo hello "world test"')
end)()
`,
		"console_run_server_command",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 8)
	run_script(
		&client_vm,
		`
assert(RemoteRunOk == true, tostring(RemoteRunMessage))
`,
		"console_verify_server_command_result",
	)
	run_script(
		&server_vm,
		`
assert(ServerConsoleResult == "hello|world test", tostring(ServerConsoleResult))
`,
		"console_verify_server_callback",
	)

	run_script(
		&client_vm,
		`
local endpoint = game:GetService("ReplicatedStorage").__KinemiumConsoleCommands.Commands
coroutine.wrap(function()
	UnknownRunOk, UnknownRunMessage = endpoint:InvokeServer("run", "not_a_registered_command")
end)()
`,
		"console_run_unknown_server_command",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 8)
	run_script(
		&client_vm,
		`
assert(UnknownRunOk == false)
assert(type(UnknownRunMessage) == "string" and UnknownRunMessage:find("unknown command", 1, true))
`,
		"console_verify_unknown_server_command",
	)

	run_script(
		&server_vm,
		`
assert(game:GetService("ConsoleService"):UnregisterCommand("echo"))
`,
		"console_unregister_server_command",
	)
	run_script(
		&client_vm,
		`
local endpoint = game:GetService("ReplicatedStorage").__KinemiumConsoleCommands.Commands
coroutine.wrap(function()
	RemoteCommands, RemoteCommandRevision = endpoint:InvokeServer("list")
end)()
`,
		"console_refresh_server_commands",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 8)
	run_script(
		&client_vm,
		`
assert(RemoteCommands and #RemoteCommands == 0, "unregistered command remained visible")
`,
		"console_verify_unregistered_server_command",
	)
	run_internal(
		&client_vm,
		`
game:GetService("ConsoleService"):SetRemoteCommandCount(0, RemoteCommandRevision)
assert(not game:GetService("ConsoleService").HasCommands)
`,
		"console_clear_remote_command_count",
	)

	run_script(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "console_client_stop")
	run_script(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "console_server_stop")
	fmt.println("CONSOLE_SERVER_COMMANDS_SMOKE_PASSED")
}
