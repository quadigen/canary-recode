package main

import classes "../src/engine/classes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:encoding/base64"
import "core:fmt"
import "core:os"

MARKER :: "KINEMIUM_WEB_2D_SMOKE_OK"

GRAY :: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAE0lEQVR42mM4ceLEf3yYYWQoAAAp2tXBIzzdcAAAAABJRU5ErkJggg=="
LEFT :: "iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAAFUlEQVR42mNQbbj1HxnfQsMMI0MBAP7ctiFKZwEZAAAAAElFTkSuQmCC"

main :: proc() {
	if len(os.args) < 2 {
		fmt.eprintln("usage: web2d_fixture <output folder>")
		os.exit(2)
	}
	output := os.args[1]
	source_vm := vm.New()
	source: engine_runtime.Environment
	engine_runtime.Environment_Init(&source, &source_vm)
	for image in ([2][2]string{{"runtime_gray", GRAY}, {"runtime_left", LEFT}}) {
		pixels, _ := base64.decode(image[1])
		classes.ImageLabel_Register_Runtime_Image(
			fmt.tprintf("%s%s", classes.RUNTIME_IMAGE_PREFIX, image[0]),
			string(pixels),
		)
	}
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
local function art(name, x, y, svg)
	local item = Instance.new("Sprite2D", world)
	item.Name = name
	item.Position = UDim2.fromOffset(x, y)
	item.Size = UDim2.fromOffset(64, 64)
	item.Image = "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' " .. svg .. "</svg>"
	return item
end
art("Shrunk", 700, 40, "width='512' height='512'><defs><pattern id='p' width='2' height='2' patternUnits='userSpaceOnUse'><rect width='1' height='2' fill='#ffffff'/></pattern></defs><rect width='512' height='512' fill='url(#p)'/>").BackgroundColor3 = Color3.new(0, 0, 1)
world.Shrunk.BackgroundTransparency = 0
local tiled = art("Tiled", 600, 150, "width='16' height='16'><rect width='8' height='16' fill='#ff0000'/><rect x='8' width='8' height='16' fill='#00ffff'/>")
tiled.ScaleType = Enum.ScaleType.Tile
tiled.TileSize = UDim2.fromOffset(32, 32)
local fade = Instance.new("Part2D", world)
fade.Name = "Fade"
fade.Position = UDim2.fromOffset(700, 150)
fade.Size = UDim2.fromOffset(64, 64)
fade.BackgroundColor3 = Color3.new(1, 1, 1)
Instance.new("UIGradient", fade).Color = ColorSequence.new(Color3.new(1, 0, 0), Color3.new(0, 0, 1))
local hero = Instance.new("CharacterController2D", world)
hero.Name = "Hero"
hero.Position = UDim2.fromOffset(200, 200)
hero.Size = UDim2.fromOffset(32, 32)
hero.Anchored = false
hero.BackgroundColor3 = Color3.new(1, 0.5, 0)
local lit = Instance.new("Sprite2D", world)
lit.Name = "Lit"
lit.Position = UDim2.fromOffset(500, 150)
lit.Size = UDim2.fromOffset(64, 64)
lit.ResampleMode = Enum.ResampleMode.Nearest
lit.Image = "memory://runtime_gray"
lit.NormalMap = "memory://runtime_left"
local lamp = Instance.new("PointLight2D", world)
lamp.Position = UDim2.fromOffset(460, 182)
lamp.Range = 150
lamp.Height = 30
world.Ambient = Color3.new(0, 0, 0)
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
		stage = "effects"
		print("` +
		MARKER +
		` CAMERA", hero.Position.X.Offset, w2.ViewportSize.X, w2.ViewportSize.Y)
	elseif stage == "effects" and frames == 150 then
		Instance.new("ColorCorrectionEffect", camera).TintColor = Color3.new(0.5, 0.5, 1)
		Instance.new("BlurEffect", camera).Size = 4
		Instance.new("BloomEffect", camera).Size = 20
		Instance.new("VignetteEffect", camera).Color = Color3.new(0, 0, 1)
		local swap = Instance.new("PostProcess2D", camera)
		swap.Source = "uniform shader inputTexture; half4 main(float2 p) { return inputTexture.eval(p).grba; }"
		local white = game:GetService("AssetService"):CreateEditableImage({ Size = Vector2.new(2, 2) })
		local pixels = buffer.create(16)
		buffer.fill(pixels, 0, 255)
		white:WritePixelsBuffer(Vector2.zero, Vector2.new(2, 2), pixels)
		local mix = Instance.new("PostProcess2D", workspace)
		mix.Priority = 1
		mix.Source = [[
uniform shader sceneTexture; // uniform shader ignored;
uniform shader pass0Texture;
uniform shader mask;
uniform float2 resolution;
uniform float strength;
half4 main(float2 p) {
	half4 scene = sceneTexture.eval(p), swapped = pass0Texture.eval(p);
	if (p.x > resolution.x || strength != 1 || scene.r != swapped.g) return half4(1, 1, 1, 1);
	return swapped * mask.eval(p);
}
]]
		mix:SetUniform("strength", 1)
		mix:SetTexture("mask", white)
		passes = { swap, mix }
	elseif stage == "effects" and frames == 180 then
		stage = "finished"
		for _, pass in passes do
			if pass.LastError ~= "" or not pass.Compiled then print("PASS ERROR", pass.LastError) end
		end
		print("` +
		MARKER +
		` EFFECTS")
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
