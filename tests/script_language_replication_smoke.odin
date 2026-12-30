#+build !js
package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:path/filepath"

run :: proc(script_vm: ^vm.VM, source: string, location := #caller_location) {
	ok, err := vm.RunWithSecurityCapabilities(script_vm, source, vm.THREAD_SECURITY_ALL)
	if !ok {
		fmt.eprintln(location, err)
		os.exit(1)
	}
}

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("usage: script_language_replication_smoke <tiny-language-library>")
		os.exit(1)
	}
	manifest, read_err := os.read_entire_file(
		"templates/native-language/extension.json",
		context.allocator,
	)
	assert(read_err == nil)
	server_vm, client_vm := vm.New(), vm.New()
	server, client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)
	loader := cast(^services.NativePluginLoader)services.Ensure_Service(
		&client.services,
		"NativePluginLoader",
	)
	loaded, load_error := services.native_plugin_loader_load(
		loader,
		filepath.dir(os.args[1]),
		string(manifest),
		filepath.base(os.args[1]),
	)
	fmt.assertf(loaded, load_error)

	SHIPPED :: "ran(\"shipped\", script.Name)\n"
	shipped, _ := classes.Push_New(&client.classes, &client_vm, "LocalScript")
	vm.Pop(client_vm.L)
	common := classes.Script_Common_Of(shipped)
	classes.Script_Common_Set_Language(client_vm.L, common, "Tiny")
	classes.Script_Common_Set_Source(client_vm.L, common, SHIPPED)
	services.Shipped_Scripts_Collect(&client.classes, shipped)
	classes.Destroy_Hierarchy(shipped)

	run(&server_vm, `
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39263))
local spawn = Instance.new("Part", workspace)
spawn.Size = Vector3.new(50, 1, 50)
spawn.Anchored = true
local function make(name, class, language, source)
	local made = Instance.new(class)
	made.Name = name
	made.Language = language
	made.Source = source
	made.RunContext = Enum.RunContext.Client
	made.Parent = workspace
end
make("Known", "Script", "Tiny", 'ran("shipped", script.Name)\n')
make("Unknown", "Script", "Tiny", 'ran("from the server", script.Name)\n')
make("Plain", "Script", "Luau", 'ran("luau", script.Name)')`)
	run(&client_vm, `
_G.log, _G.errors = {}, {}
function ran(...) table.insert(_G.log, table.concat({...}, " ")) end
game:GetService("LogService").MessageOut:Connect(function(message) table.insert(_G.errors, message) end)
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39263))`)
	for _ in 0 ..< 150 {
		engine_runtime.Environment_Render_Step(&server, &server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(&client, &client_vm, 1.0 / 60.0)
	}
	run(&client_vm, `
table.sort(_G.log)
assert(table.concat(_G.log, "|") == "luau Plain|shipped Known", table.concat(_G.log, "|"))
local unknown = workspace:FindFirstChild("Unknown")
assert(unknown and unknown.Language == "Tiny" and unknown.Source == "")
assert(string.find(table.concat(_G.errors, "|"), "didn't come with the game", 1, true), table.concat(_G.errors, "|"))`)

	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&server)
	vm.Close(&client_vm)
	engine_runtime.Environment_Destroy(&client)
	fmt.println("Script language replication smoke passed")
}
