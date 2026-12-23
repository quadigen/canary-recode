package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

MARKER :: "KINEMIUM_WEB_2D_SMOKE_OK"

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("usage: web2d_fixture <output folder>")
		os.exit(2)
	}
	output := os.args[1]
	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	ok, err := vm.Run(
		&source_vm,
		`
workspace.Dimension = Enum.Dimension.D2
local world = Instance.new("World2D", workspace)
local floor = Instance.new("Part2D", world)
floor.Name = "Floor"
floor.Position = UDim2.fromOffset(0, 300)
floor.Size = UDim2.fromOffset(800, 30)
floor.BackgroundColor3 = Color3.new(0, 1, 0)
local ball = Instance.new("Part2D", world)
ball.Name = "Ball"
ball.Position = UDim2.fromOffset(100, 30)
ball.Size = UDim2.fromOffset(32, 32)
ball.BackgroundColor3 = Color3.new(1, 0, 0)
ball.IsBall = true
ball.Anchored = false
ball.Friction = 0.4
ball.Elasticity = 0
local art = "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='64' height='32'><rect width='32' height='32' fill='#00ff00'/><rect x='32' width='16' height='32' fill='#ff0000'/><rect x='48' width='16' height='32' fill='#ffffff'/></svg>"
local sprite = Instance.new("Sprite2D", world)
sprite.Name = "Sprite"
sprite.Position = UDim2.fromOffset(200, 40)
sprite.Size = UDim2.fromOffset(64, 64)
sprite.FrameGrid = Vector2.new(2, 1)
sprite.Frame = 1
sprite.ImageColor3 = Color3.new(0.5, 1, 1)
sprite.Image = art
local holder = Instance.new("Part2D", world)
holder.Name = "Holder"
holder.Position = UDim2.fromOffset(300, 40)
holder.Size = UDim2.fromOffset(64, 64)
holder.BackgroundColor3 = Color3.new(0, 0, 1)
local group = Instance.new("CanvasGroup", holder)
group.Size = UDim2.fromOffset(32, 64)
group.BorderSizePixel = 0
group.BackgroundColor3 = Color3.new(1, 1, 1)
group.GroupTransparency = 0.5
local squircle = Instance.new("Part2D", world)
squircle.Name = "Squircle"
squircle.Position = UDim2.fromOffset(400, 40)
squircle.Size = UDim2.fromOffset(64, 64)
squircle.BackgroundColor3 = Color3.new(1, 1, 0)
Instance.new("UISquircle", squircle)
local source = Instance.new("Part2D", world)
source.Name = "ParticleSource"
source.Position = UDim2.fromOffset(500, 40)
source.Size = UDim2.fromOffset(64, 64)
source.BackgroundTransparency = 1
local emitter = Instance.new("ParticleEmitter2D", source)
emitter.TextureContent = Content.fromUri("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='32' height='32'><rect width='32' height='32' fill='#ffffff'/></svg>")
emitter.Rate = 30
emitter.Lifetime = NumberRange.new(2)
emitter.Speed = NumberRange.new(0)
emitter.Size = NumberSequence.new(20)
emitter.Color = ColorSequence.new(Color3.new(1, 0, 1))
local triangle = Instance.new("Shape2D", world)
triangle.Name = "Triangle"
triangle.Position = UDim2.fromOffset(600, 40)
triangle.Points = {Vector2.new(0, 64), Vector2.new(64, 64), Vector2.new(32, 0)}
triangle.Closed = true
triangle.Color = Color3.new(0, 1, 1)
local hero = Instance.new("CharacterController2D", world)
hero.Name = "Hero"
hero.Position = UDim2.fromOffset(200, 200)
hero.Size = UDim2.fromOffset(32, 32)
hero.Anchored = false
hero.BackgroundColor3 = Color3.new(1, 0.5, 0)
local camera = Instance.new("Camera2D", world)
camera.Name = "Camera"
camera.Enabled = false
`,
		"web2d_fixture_setup",
	)
	if !ok {fmt.eprintln(err); os.exit(1)}
	script_object, script_ok := classes.Push_New(&source.classes, &source_vm, "Script")
	assert(script_ok && script_object != nil)
	classes.Set_Name(script_object, "SmokeScript")
	classes.Script_Set_Source(
		cast(^classes.Script)script_object,
		`
local ball = workspace.World2D.Ball
local w2 = game:GetService("Workspace2D")
print("` +
		MARKER +
		` START", ball.Position.Y.Offset, w2.BodyCount, workspace.Dimension)
local hero, camera = workspace.World2D.Hero, workspace.World2D.Camera
local frames, stage, walked = 0, "settle", 0
local held = false
game:GetService("UserInputService").InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.D then held = true end
end)
game:GetService("RunService").Heartbeat:Connect(function()
	frames += 1
	if stage == "settle" and frames == 180 then
		stage = "input"
		print("` +
		MARKER +
		` DONE", ball.Position.Y.Offset, w2.BodyCount, workspace.Dimension)
	elseif stage == "input" and held then
		hero.Velocity = Vector2.new(120, 0)
		hero:Move(1 / 60)
		walked += 1
		if walked == 60 then
			stage = "camera"
			camera.Position = UDim2.fromOffset(ball.Position.X.Offset + 16, ball.Position.Y.Offset + 16)
			camera.Zoom = 2
			camera.Enabled = true
			frames = 0
		end
	elseif stage == "camera" and frames == 30 then
		stage = "finished"
		print("` +
		MARKER +
		` CAMERA", hero.Position.X.Offset, w2.ViewportSize.X, w2.ViewportSize.Y)
	end
end)
`,
	)
	classes.Set_Parent(
		script_object,
		services.Ensure_Service(&source.services, "ServerScriptService"),
	)
	vm.Pop(source_vm.L)
	data, save_err := serializer.Serialize(
		&source.classes,
		source_vm.L,
		&source.services.data_model.object,
		services.export_content_service_filter,
		nil,
		"",
		"Web2DSmoke.kine",
		"",
	)
	serializer.Error_Print(save_err, "could not save the game: ")
	assert(serializer.Error_Is_None(save_err))
	web, web_ok := services.Template_Platform_From("web", "wasm32")
	assert(web_ok)
	exported, message := services.Exporter_Bake(
		output,
		"",
		0,
		"Web 2D Smoke",
		data,
		.Singleplayer,
		web,
		services.Exporter_Options{output_name = "Web2DSmoke"},
	)
	if !exported {fmt.eprintln("web export failed:", message); os.exit(1)}
	fmt.println("WEB2D_FIXTURE_DONE")
}
