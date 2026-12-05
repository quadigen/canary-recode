package main

import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import tracy "../src/engine/util/odin-tracy"
import vm "../src/engine/vm"
import "core:fmt"

probe_internal_studio_capability :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushBoolean(
		L,
		vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		),
	)
	return 1
}

run :: proc(script_vm: ^vm.VM, source: string) {
    ok, err := vm.Run(script_vm, source, "singleplayer_remote_smoke")
    if !ok {
        fmt.eprintln(err)
        delete(err)
        panic("Singleplayer remote roundtrip failed")
    }
}

main :: proc() {
    script_vm := vm.New()
    environment: engine_runtime.Environment
    engine_runtime.Environment_Init(&environment, &script_vm)
    engine_runtime.Environment_Set_Mode(&environment, .Singleplayer)
    vm.PushFunction(script_vm.L, "hasInternalStudioCapability", probe_internal_studio_capability)
    vm.SetGlobal(script_vm.L, "hasInternalStudioCapability")
    defer {
        vm.Close(&script_vm)
        engine_runtime.Environment_Destroy(&environment)
    }

    players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
    assert(players != nil)
    assert(players.local_player == nil)
    players.local_player = services.Players_Add(players, script_vm.L, 7, "LocalTester")
    assert(players.local_player != nil)

    run(&script_vm, `
local players = game:GetService("Players")
local player = assert(players.LocalPlayer)
assert(player.Name == "LocalTester")
assert(game:GetService("RunService"):IsSingleplayer())
local rs = game:GetService("ReplicatedStorage")
local re = Instance.new("RemoteEvent", rs)
local got = {}
re.OnServerEvent:Connect(function(who, name, n)
    assert(who == player)
    if name ~= nil then
        got[#got + 1] = "server:" .. name .. ":" .. tostring(n)
    end
end)
re.OnClientEvent:Connect(function(name, n)
    got[#got + 1] = "client:" .. name .. ":" .. tostring(n)
end)
re:FireServer("hello", 12)
re:FireClient(player, "one", 5)
re:FireAllClients("all", 9)
assert(#got == 3 and got[1] == "server:hello:12")
assert(got[2] == "client:one:5" and got[3] == "client:all:9")
local none = nil
re.OnServerEvent:Once(function(who, value)
    assert(who == player and value == nil)
end)
re:FireServer(none)

local u = Instance.new("UnreliableRemoteEvent", rs)
local seenServer, seenClient = nil, nil
u.OnServerEvent:Connect(function(who, value)
    assert(who == player)
    seenServer = value
end)
u.OnClientEvent:Connect(function(value) seenClient = value end)
u:FireServer(Vector3.new(1, 2, 3))
assert(seenServer and seenServer.Y == 2)
u:FireClient(player, "local")
assert(seenClient == "local")
u:FireAllClients("all")
assert(seenClient == "all")

local rf = Instance.new("RemoteFunction", rs)
rf.OnServerInvoke = function(who, value, msg)
    assert(who == player)
    return value * 3, msg .. "!", player
end
rf.OnClientInvoke = function(value, msg)
    return value - 1, msg .. "-client"
end
local x, msg, who = rf:InvokeServer(10, "hello")
assert(x == 30 and msg == "hello!" and who == player)
local y, answer = rf:InvokeClient(player, 7, "ok")
assert(y == 6 and answer == "ok-client")
assert(rf:InvokeClients(4, "yes") == 3)
rf.OnServerInvoke = nil
local missing, err = rf:InvokeServer(100)
assert(missing == nil and type(err) == "string")
re:Destroy()
rf:Destroy()
u:Destroy()
print("SINGLEPLAYER_REMOTE_ROUNDTRIP_PASSED")
`)

    ok, err := vm.RunWithSecurityCapabilities(
        &script_vm,
        `local remote = Instance.new("RemoteFunction", game:GetService("ReplicatedStorage"))
remote.OnServerInvoke = function()
    _G.remote_handler_internal = hasInternalStudioCapability()
    _G.remote_handler_child = coroutine.create(function()
        _G.remote_child_internal = hasInternalStudioCapability()
    end)
    return "ok"
end
_G.__security_remote_function = remote`,
        vm.THREAD_SECURITY_NONE,
        "remote-function-unprivileged-handler",
    )
    if !ok {
        fmt.eprintln(err)
        delete(err)
        panic("could not register unprivileged RemoteFunction handler")
    }
    ok, err = vm.RunInternal(
        &script_vm,
        `assert(_G.__security_remote_function:InvokeServer() == "ok")
assert(_G.remote_handler_internal == false, "RemoteFunction handler inherited caller capabilities")
assert(coroutine.resume(_G.remote_handler_child))
assert(_G.remote_child_internal == false, "RemoteFunction child coroutine inherited caller capabilities")`,
        "remote-function-handler-capability-regression",
    )
    if !ok {
        fmt.eprintln(err)
        delete(err)
        panic("RemoteFunction handler capability regression")
    }

    engine_runtime.Environment_Set_Mode(&environment, .Standalone)
    run(&script_vm, `
local player = game:GetService("Players").LocalPlayer
local e = Instance.new("RemoteEvent")
local who
e.OnServerEvent:Connect(function(p) who = p end)
e:FireServer()
assert(who == player)
e:Destroy()
print("STANDALONE_REMOTE_ROUNDTRIP_PASSED")
`)
    fmt.println("SINGLEPLAYER_REMOTE_SMOKE_PASSED")
}
