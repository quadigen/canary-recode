package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"

DOOR_SCHEMA :: `
local function schema(methods)
    return {
        Extends = "Model",
        Properties = {
            Open = { Type = "boolean", Default = false },
            Speed = { Type = "number", Default = 4 },
            Tint = { Type = "Color3", Default = Color3.new(1, 0, 0) },
            Hinge = { Type = "Instance", Class = "BasePart" },
            Secret = { Type = "string", Default = "", Replicate = false },
        },
        Events = { "Opened" },
        Methods = methods,
    }
end
`

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(name)
		fmt.eprintln(err)
		delete(err)
		panic("custom class replication smoke failed")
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
		time.sleep(3 * time.Millisecond)
	}
}

main :: proc() {
	server_vm := vm.New()
	client_vm := vm.New()
	server: engine_runtime.Environment
	client: engine_runtime.Environment
	engine_runtime.Environment_Init(&server, &server_vm, nil, .Server)
	engine_runtime.Environment_Init(&client, &client_vm, nil, .Client)

	run_script(
		&server_vm,
		DOOR_SCHEMA +
		`
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39261))
Classes.define("Door", schema({ Toggle = function(self) self.Open = not self.Open return self.Open end }))
Classes.define("SlidingDoor", { Extends = "Door", Properties = { Distance = { Type = "number", Default = 2 } } })
local spawn = Instance.new("Part", workspace)
spawn.Name = "Spawn"
spawn.Size = Vector3.new(50, 1, 50)
spawn.Anchored = true
local door = Instance.new("SlidingDoor")
door.Name = "Gate"
door.Speed = 7
door.Distance = 5
door.Secret = "server only"
local hinge = Instance.new("Part", door)
hinge.Name = "Hinge"
hinge.Anchored = true
door.Hinge = hinge
door.Parent = workspace
`,
		"custom_server_start",
	)
	run_script(
		&client_vm,
		`assert(game:GetService("ReplicatorService"):ConnectClient("127.0.0.1", 39261))`,
		"custom_client_start",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 90)

	run_script(
		&client_vm,
		DOOR_SCHEMA +
		`
local door = workspace:FindFirstChild("Gate")
assert(door, "custom instance replicated")
assert(door.ClassName == "SlidingDoor" and door:IsA("Door") and door:IsA("Model"), "custom class on client")
assert(door.Speed == 7 and door.Distance == 5, "custom properties replicated")
assert(door.Secret == "", "Replicate = false stays on the server")
assert(door.Hinge and door.Hinge == door:FindFirstChild("Hinge"), "instance property replicated")
local schemaInfo = Classes.get("Door")
assert(schemaInfo and #schemaInfo.Methods == 0, "schema arrives without code")
assert(not pcall(function() door:Toggle() end), "no methods until the client defines them")
assert(not pcall(Classes.define, "Door", { Extends = "Folder" }), "client can't redefine a different schema")
Classes.define("Door", schema({ Toggle = function(self) return "client " .. tostring(self.Speed) end }))
assert(door:Toggle() == "client 7", "client attaches its own methods")
`,
		"custom_client_check",
	)

	run_script(
		&server_vm,
		`
local door = workspace.Gate
door.Speed = 11
door.Secret = "still hidden"
Classes.define("Lamp", { Extends = "Folder", Properties = { Lit = { Type = "boolean", Default = true } } })
local lamp = Instance.new("Lamp")
lamp.Lit = false
lamp.Parent = workspace
`,
		"custom_server_update",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 60)
	run_script(
		&client_vm,
		`
local door = workspace.Gate
assert(door.Speed == 11, "property updates replicate")
assert(door.Secret == "", "non-replicated property stays hidden after updates")
local lamp = workspace:FindFirstChild("Lamp")
assert(lamp and lamp.ClassName == "Lamp" and lamp.Lit == false, "class defined after join replicates")
`,
		"custom_client_update",
	)

	run_script(
		&server_vm,
		`
local lamp = workspace.Lamp
Classes.undefine("Lamp")
assert(lamp.ClassName == "Folder", "server converted the lamp")
Classes.define("Lamp", { Extends = "Folder", Properties = { Watts = { Type = "number", Default = 60 } } })
local fresh = Instance.new("Lamp")
fresh.Name = "FreshLamp"
fresh.Watts = 75
fresh.Parent = workspace
`,
		"custom_server_undefine",
	)
	step_pair(&server, &server_vm, &client, &client_vm, 90)
	run_script(
		&client_vm,
		`
local old = workspace:FindFirstChild("Lamp")
assert(old and old.ClassName == "Folder", "converted instances replicate as the base class")
local fresh = workspace:FindFirstChild("FreshLamp")
assert(fresh and fresh.ClassName == "Lamp" and fresh.Watts == 75, "a redefined class reaches the client with its new schema")
assert(not pcall(function() return fresh.Lit end), "the old schema is gone on the client")
`,
		"custom_client_undefine",
	)

	run_script(&client_vm, `game:GetService("ReplicatorService"):Stop()`, "custom_client_stop")
	step_pair(&server, &server_vm, &client, &client_vm, 30)
	run_script(&server_vm, `game:GetService("ReplicatorService"):Stop()`, "custom_server_stop")
	vm.Close(&client_vm)
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&client)
	engine_runtime.Environment_Destroy(&server)
	fmt.println("CUSTOM_CLASS_REPLICATION_SMOKE_PASSED")
}
