package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.Run(v, source, "beam_smoke")
	assert(ok, err)
}

draw :: proc(env: ^runtime.Environment, state: ^vm.VM, view: ^renderer.RendererObject) {
	classes.Step(&env.classes, state.L, 1.0 / 60.0, phase = .Render_3D)
	services.Render_3D(&env.services, state.L, view, 1.0 / 60.0)
	k.Kine_Filament_RenderFrame(view.Filament, 1.0 / 60.0)
}

main :: proc() {
	ctx := k.Kine_Filament_Create(128, 128)
	assert(ctx != nil, "Could not create an offscreen Filament renderer")
	view := renderer.RendererObject {
		Filament = ctx,
	}
	v := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &v, &view)
	defer {vm.Close(&v); runtime.Environment_Destroy(&env); k.Kine_Filament_Destroy(ctx)}

	run(
		&v,
		`
model = Instance.new("Model", workspace)
left = Instance.new("Part", model)
left.Name = "left"
leftAttachment = Instance.new("Attachment", left)
right = Instance.new("Part", model)
right.Name = "right"
right.Position = Vector3.new(8, 0, 0)
rightAttachment = Instance.new("Attachment", right)
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 20)
beam = Instance.new("Beam", model)
beam.Attachment0 = leftAttachment
beam.Attachment1 = rightAttachment
assert(beam.Enabled and not beam.FaceCamera)
assert(beam.Brightness == 1 and beam.Segments == 10, "default brightness/segments: " .. tostring(beam.Brightness) .. "/" .. tostring(beam.Segments) .. " equalities " .. tostring(beam.Brightness == 1) .. "/" .. tostring(beam.Segments == 10))
assert(beam.Width0 == 1 and beam.Width1 == 1, "default widths incorrect")
assert(beam.TextureMode == Enum.TextureMode.Stretch)
assert(beam.TextureSpeed == 1 and beam.TextureLength == 1)
assert(beam.LightEmission == 0 and beam.LightInfluence == 0)
assert(beam.Transparency.Keypoints[1].Value == 0.5)
beam:SetTextureOffset(0.25)
beam.TextureContent = "rbxassetid://123"
assert(beam.Texture == "rbxassetid://123", "Texture setter/getter mismatch: " .. tostring(beam.Texture))
beam.TextureMode = Enum.TextureMode.Static
assert(beam.TextureMode == Enum.TextureMode.Static)
beam.Color = ColorSequence.new(Color3.new(1, 0, 0))
beam.Transparency = NumberSequence.new(0.25)
beam.Width0 = 2
beam.Width1 = 4
beam.CurveSize0 = 3
beam.CurveSize1 = 2
beam.ZOffset = 0.1
beam.Brightness = 2
beam.LightEmission = 0.5
beam.LightInfluence = 0.75
beam.LocalTransparencyModifier = 0.2
beam.Segments = 20
beam.FaceCamera = true
assert(beam.Brightness == 2 and beam.Segments == 20)
assert(beam.Width0 == 2 and beam.Width1 == 4)
assert(beam.CurveSize0 == 3 and beam.CurveSize1 == 2)
assert(beam.LightEmission == 0.5 and beam.LightInfluence == 0.75)
assert(math.abs(beam.LocalTransparencyModifier - 0.2) < 1e-5 and beam.FaceCamera)
assert(beam.Attachment0.Parent == left and beam.Attachment1.Parent == right)
clonedModel = model:Clone()
clonedModel.Parent = workspace
clonedBeam = clonedModel:FindFirstChild("Beam")
clonedLeft = clonedModel:FindFirstChild("left")
clonedRight = clonedModel:FindFirstChild("right")
assert(clonedBeam and clonedBeam ~= beam)
assert(clonedBeam.Attachment0.Parent == clonedLeft)
assert(clonedBeam.Attachment1.Parent == clonedRight)
assert(clonedBeam.Attachment0 ~= leftAttachment)
assert(clonedBeam.Attachment1 ~= rightAttachment)
assert(clonedBeam.Width0 == beam.Width0 and clonedBeam.Width1 == beam.Width1)
assert(clonedBeam.Attachment0 ~= nil)
`,
	)

	vm.GetGlobal(v.L, "beam")
	beam := cast(^classes.Beam)classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	assert(beam != nil)
	vm.GetGlobal(v.L, "leftAttachment")
	left_attachment := classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	vm.GetGlobal(v.L, "rightAttachment")
	right_attachment := classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	assert(beam.attachment0 == left_attachment, "Beam attachment0 was not stored")
	assert(beam.attachment1 == right_attachment, "Beam attachment1 was not stored")
	assert(beam.texture_offset == 0.25)

	vm.GetGlobal(v.L, "model")
	model_object := classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	data, serialize_err := serializer.Serialize(&env.classes, v.L, model_object)
	assert(serializer.Error_Is_None(serialize_err), serializer.Error_String(serialize_err))
	defer delete(data)
	loaded, load_err := serializer.Deserialize(&env.classes, v.L, nil, data)
	assert(serializer.Error_Is_None(load_err), serializer.Error_String(load_err))
	loaded_beam := cast(^classes.Beam)classes.Find_First_Child(loaded, "Beam")
	loaded_left := classes.Find_First_Child(loaded, "left")
	loaded_right := classes.Find_First_Child(loaded, "right")
	loaded_left_attachment := classes.Find_First_Child(loaded_left, "Attachment")
	loaded_right_attachment := classes.Find_First_Child(loaded_right, "Attachment")
	assert(loaded_beam != nil && loaded_left_attachment != nil && loaded_right_attachment != nil)
	assert(
		loaded_beam.attachment0 == loaded_left_attachment,
		"KINE did not restore Beam.Attachment0",
	)
	assert(
		loaded_beam.attachment1 == loaded_right_attachment,
		"KINE did not restore Beam.Attachment1",
	)
	classes.Destroy_Hierarchy(loaded)
	assert(beam.mesh == nil)
	assert(beam.texture == "rbxassetid://123")
	assert(beam.texture_mode == .Static)
	assert(beam.segments == 20)
	assert(beam.attachment0 != nil && beam.attachment1 != nil)

	vm.GetGlobal(v.L, "clonedBeam")
	cloned_beam := cast(^classes.Beam)classes.Object_From_Argument(v.L, -1)
	vm.Pop(v.L)
	assert(cloned_beam != nil)
	assert(cloned_beam.attachment0 != beam.attachment0)
	assert(cloned_beam.attachment1 != beam.attachment1)
	assert(cloned_beam.attachment0.parent.name == "left")
	assert(cloned_beam.attachment1.parent.name == "right")

	workspace := cast(^services.Workspace)services.Ensure_Service(&env.services, "Workspace")
	draw(&env, &v, &view)
	assert(beam.mesh != nil, "Beam did not create a Filament ribbon mesh")
	beam_mesh := beam.mesh
	found_beam := false
	for item in services.Workspace_Draw_Items(workspace) {
		if item.mesh == beam_mesh {found_beam = true}
	}
	assert(found_beam, "Beam mesh was not submitted to the Workspace draw list")

	run(&v, "leftAttachment:Destroy(); assert(beam.Attachment0 == nil)")
	assert(beam.attachment0 == nil, "destroyed Attachment0 was not cleared")
	assert(beam.attachment1 == right_attachment, "Beam attachment1 changed unexpectedly")
	assert(beam.mesh == nil, "destroying an attachment did not release its Beam mesh")
	draw(&env, &v, &view)
	assert(cloned_beam.mesh != nil, "destroying an original Attachment broke a cloned Beam")
	for item in services.Workspace_Draw_Items(workspace) {assert(item.mesh != beam_mesh)}

	fmt.println("BEAM_SMOKE_PASSED")
}
