package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

BUILD :: `
local function pack(name, padding)
    local root = Instance.new("Folder")
    root.Name = name
    root:SetAttribute("ModName", name)
    root:SetAttribute("Version", "2.0")
    local main = Instance.new("ModuleScript")
    main.Name = "Main"
    main.Source = [[
        local api = mod.Api
        if api and api.report then
            api.report(mod.Id, game == nil and workspace == nil, mod.Services.Workspace ~= nil)
        end
    ]]
    main.Parent = root
    if padding then
        local value = Instance.new("StringValue")
        value.Name = "Padding"
        value.Value = string.rep("x", padding)
        value.Parent = root
    end
    return game:GetService("SerializationService"):SerializeInstancesAsync({ root })
end
PACKS = {
    crates = pack("crates", 400000),
    plain = pack("plain"),
    rejected = pack("rejected"),
    serveronly = pack("serveronly"),
}
`

SERVER_START :: `
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39271))
local spawn = Instance.new("Part", workspace)
spawn.Name = "Spawn"
spawn.Size = Vector3.new(50, 1, 50)
spawn.Anchored = true
local ModService = game:GetService("ModService")
SERVER_REPORTS = {}
local api = table.freeze({ report = function(id) SERVER_REPORTS[id] = true end })
ModService:LoadModFromBuffer("crates", PACKS.crates, { Replicate = true, Grants = { "Workspace" }, Api = api })
ModService:LoadModFromBuffer("serveronly", PACKS.serveronly, { Api = api })
assert(SERVER_REPORTS.crates and SERVER_REPORTS.serveronly, "server mods ran")
`

CLIENT_START :: `
local ModService = game:GetService("ModService")
CLIENT_REPORTS, HANDLER_SEEN, LOADED_EVENTS = {}, {}, {}
local api = table.freeze({
    report = function(id, sandboxed, hasWorkspace)
        CLIENT_REPORTS[id] = { sandboxed = sandboxed, hasWorkspace = hasWorkspace }
    end,
})
ModService.ModLoaded:Connect(function(id, content)
    table.insert(LOADED_EVENTS, id .. ":" .. content.Name)
end)
ModService:SetReplicatedModHandler(function(info)
    HANDLER_SEEN[info.Id] = info
    if info.Id == "rejected" then return false end
    if info.Id == "plain" then return nil end
    return { Grants = { "Workspace" }, Api = api }
end)
assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39271))
`

CLIENT_LOG_CAPTURE :: `
CLIENT_LOG = {}
game:GetService("LogService").MessageOut:Connect(function(message)
    table.insert(CLIENT_LOG, message)
end)
`

CLIENT_DUMP :: `
print("client log:", table.concat(CLIENT_LOG, " | "))
local seen = {}
for id in HANDLER_SEEN do table.insert(seen, id) end
print("handler saw:", table.concat(seen, ","))
print("events:", table.concat(LOADED_EVENTS, ","))
local reports = {}
for id in CLIENT_REPORTS do table.insert(reports, id) end
print("reports:", table.concat(reports, ","))
for _, entry in game:GetService("ModService"):GetLoadedMods() do print("loaded:", entry.Id, entry.FromServer) end
`

CLIENT_CHECK :: `
local ModService = game:GetService("ModService")
local info = HANDLER_SEEN.crates
assert(info and info.Name == "crates" and info.Version == "2.0", "handler saw the mod info")
assert(HANDLER_SEEN.serveronly == nil, "mods without Replicate stay on the server")
local report = CLIENT_REPORTS.crates
assert(report and report.sandboxed and report.hasWorkspace, "replicated mod ran sandboxed with client grants")
assert(LOADED_EVENTS[1] == "crates:crates", "ModLoaded fired")
local loaded = ModService:GetLoadedMods()
assert(#loaded == 1 and loaded[1].Id == "crates" and loaded[1].FromServer, "client loaded list")
`

SERVER_MORE :: `
local ModService = game:GetService("ModService")
ModService:LoadModFromBuffer("plain", PACKS.plain, { Replicate = true })
ModService:LoadModFromBuffer("rejected", PACKS.rejected, { Replicate = true })
assert(ModService:UnloadMod("crates"))
`

CLIENT_AFTER :: `
local ModService = game:GetService("ModService")
assert(HANDLER_SEEN.plain and HANDLER_SEEN.rejected, "handler saw later mods")
local ids = {}
for _, entry in ModService:GetLoadedMods() do ids[entry.Id] = entry end
assert(ids.crates == nil, "server unload reached the client")
assert(ids.plain and ids.plain.FromServer, "nil handler result loads with defaults")
assert(CLIENT_REPORTS.plain == nil, "default options pass no Api")
assert(ids.rejected == nil, "false handler result refuses the mod")
game:GetService("ReplicatorService"):Stop()
assert(#ModService:GetLoadedMods() == 0, "stopping the client unloads server mods")
`

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(name)
		fmt.eprintln(err)
		delete(err)
		panic("mod replication smoke failed")
	}
}

step_pair :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	frames: int,
) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Render_Step(server, server_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(client, client_vm, 1.0 / 60.0)
	}
}

step_until :: proc(
	server: ^engine_runtime.Environment,
	server_vm: ^vm.VM,
	client: ^engine_runtime.Environment,
	client_vm: ^vm.VM,
	condition: string,
) {
	deadline := time.tick_now()
	for time.duration_seconds(time.tick_since(deadline)) < 60 {
		step_pair(server, server_vm, client, client_vm, 5)
		run_script(client_vm, fmt.tprintf("READY = (%s) and true or false", condition), "mod_wait")
		_ = vm.GetGlobal(client_vm.L, "READY")
		ready := vm.ArgBoolean(client_vm.L, -1)
		vm.Pop(client_vm.L)
		if ready {return}
		time.sleep(5 * time.Millisecond)
	}
	run_script(client_vm, CLIENT_DUMP, "mod_log")
	panic("timed out waiting for the client")
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)

	vm.SetThreadSecurityCapabilities(server_vm.L, vm.THREAD_SECURITY_ALL)
	run_script(&server_vm, BUILD, "mod_build")
	vm.SetThreadSecurityCapabilities(server_vm.L, vm.THREAD_SECURITY_NONE)

	run_script(&server_vm, SERVER_START, "mod_server_start")
	vm.SetThreadSecurityCapabilities(client_vm.L, vm.THREAD_SECURITY_ALL)
	run_script(&client_vm, CLIENT_LOG_CAPTURE, "mod_client_log")
	vm.SetThreadSecurityCapabilities(client_vm.L, vm.THREAD_SECURITY_NONE)
	run_script(&client_vm, CLIENT_START, "mod_client_start")
	step_until(&server, &server_vm, &client, &client_vm, "CLIENT_REPORTS.crates ~= nil")
	run_script(&client_vm, CLIENT_CHECK, "mod_client_check")

	run_script(&server_vm, SERVER_MORE, "mod_server_more")
	step_until(
		&server,
		&server_vm,
		&client,
		&client_vm,
		"HANDLER_SEEN.plain ~= nil and HANDLER_SEEN.rejected ~= nil and #game:GetService('ModService'):GetLoadedMods() == 1",
	)
	run_script(&client_vm, CLIENT_AFTER, "mod_client_after")

	step_pair(&server, &server_vm, &client, &client_vm, 30)
	run_script(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "mod_server_stop")
	vm.Close(&client_vm)
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
	fmt.println("MOD_REPLICATION_SMOKE_PASSED")
}
