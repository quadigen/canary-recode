package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import sdl "vendor:sdl3"

run :: proc(state: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(state, source, "construct_viewport")
	if !ok {fmt.eprintln(err); panic("Construct viewport script failed")}
}

main :: proc() {
	assert(sdl.Init({.VIDEO}))
	defer sdl.Quit()
	window := sdl.CreateWindow(
		"Construct viewport regression",
		320,
		240,
		sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN,
	)
	assert(window != nil)
	defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	filament := kineffi.Kine_Filament_CreateForVulkanCompositorWindow(window, 320, 240)
	native_compositor.Unregister_Swapchain(window_id)
	assert(filament != nil)
	defer kineffi.Kine_Filament_Destroy(filament)
	view := renderer.RendererObject {
		Filament        = filament,
		HasViewportRect = true,
		ViewportRect    = {0, 0, 320, 240},
	}
	state := vm.New()
	env: runtime.Environment
	runtime.Environment_Init(&env, &state, &view)
	defer {vm.Close(&state); runtime.Environment_Destroy(&env)}

	run(
		&state,
		`
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
local screen = Instance.new("ScreenGui", game.CoreGui)
preview = Instance.new("ViewportFrame", screen)
preview.Size = UDim2.fromScale(1, 1)
preview.BackgroundTransparency = 1
assert(preview.UseWorldSkybox == false, "ViewportFrame world sky must default off")
preview.CurrentCamera = Instance.new("Camera", preview)
model = Instance.new("Model", workspace)
block = Instance.new("Part", model)
block.Anchored = true
block.Size = Vector3.new(3, 3, 3)
block.Position = Vector3.new(0, 0, 0)
camera.CameraSubject = block

local surfacePart = Instance.new("Part", workspace)
surfacePart.Anchored = true
surfacePart.Size = Vector3.new(4, 4, 0.2)
surfacePart.Position = Vector3.new(20, 0, 0)
local surface = Instance.new("SurfaceGui", surfacePart)
surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
surface.CanvasSize = Vector2.new(128, 128)
surfaceFrame = Instance.new("ViewportFrame", surface)
surfaceFrame.Size = UDim2.fromScale(1, 1)
assert(surfaceFrame.UseWorldSkybox == false, "SurfaceGui ViewportFrame world sky must default off")
surfaceFrame.CurrentCamera = Instance.new("Camera", surfaceFrame)
surfaceModel = Instance.new("Model", surfaceFrame)
surfaceBlock = Instance.new("Part", surfaceModel)
surfaceBlock.Anchored = true
surfaceBlock.Size = Vector3.new(2, 2, 2)
`,
	)
	ws := cast(^services.Workspace)services.Ensure_Service(&env.services, "Workspace")
	runtime.Environment_Render_3D(&env, &state, 1.0 / 60)
	assert(
		services.Workspace_Draw_Item_Count(ws) == 1,
		"placement model was not initially present in Workspace",
	)
	version := ws.draw_version

	run(
		&state,
		`
local camera = workspace.CurrentCamera
cameraEvents = 0
cframeEvents = 0
camera.Changed:Connect(function(property)
	if property ~= "CFrame" then return end
	cameraEvents += 1
	preview.CurrentCamera.CFrame = camera.CFrame
	preview.CurrentCamera.FieldOfView = camera.FieldOfView
	model.Parent = preview
end)
camera:GetPropertyChangedSignal("CFrame"):Connect(function()
	cframeEvents += 1
end)
camera.CameraType = Enum.CameraType.Follow
`,
	)
	runtime.Environment_Render_3D(&env, &state, 1.0 / 60)
	run(
		&state,
		`
assert(cameraEvents == 1 and cframeEvents == 1, tostring(cameraEvents) .. "/" .. tostring(cframeEvents))
assert(model.Parent == preview)
assert(preview.CurrentCamera.CFrame == workspace.CurrentCamera.CFrame)
assert(preview.CurrentCamera.FieldOfView == workspace.CurrentCamera.FieldOfView)
`,
	)
	assert(
		services.Workspace_Draw_Item_Count(ws) == 0 && ws.draw_version > version,
		"world retained a reparented placement model",
	)
	classes.Update_GUI_Layout(&env.classes, 320, 240)
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	descriptor := classes.Find_Class(&env.classes, "ViewportFrame")
	preview := cast(^classes.ViewportFrame)descriptor.instances[0]
	assert(len(preview.items) == 1, "placement model was not submitted to its ViewportFrame")

	vm.GetGlobal(state.L, "surfaceFrame")
	surface_frame := cast(^classes.ViewportFrame)classes.Object_From_Argument(state.L, -1)
	vm.Pop(state.L)
	assert(surface_frame != nil)
	assert(surface_frame.visible_this_frame, "SurfaceGui ViewportFrame was not considered visible")
	assert(
		surface_frame.native != nil,
		"SurfaceGui ViewportFrame did not create its native viewport",
	)
	assert(len(surface_frame.items) == 1, "SurfaceGui ViewportFrame scene was not collected")

	sky_revision := kineffi.Kine_Filament_GetSkyboxRevision(filament)
	kineffi.Kine_Filament_CreateSky(filament, 0.15, 0.25, 0.45, 1)
	assert(kineffi.Kine_Filament_GetSkyboxRevision(filament) > sky_revision)

	surface_frame.elapsed = 1
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	assert(
		!kineffi.Kine_Filament_Viewport_HasWorldSkybox(surface_frame.native),
		"ViewportFrame with UseWorldSkybox=false attached the world skybox",
	)

	run(&state, `surfaceFrame.UseWorldSkybox = true`)
	surface_frame.elapsed = 1
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	assert(
		kineffi.Kine_Filament_Viewport_HasWorldSkybox(surface_frame.native),
		"enabling UseWorldSkybox did not attach the world skybox",
	)

	sky_revision = kineffi.Kine_Filament_GetSkyboxRevision(filament)
	kineffi.Kine_Filament_CreateSky(filament, 0.35, 0.15, 0.25, 1)
	assert(kineffi.Kine_Filament_GetSkyboxRevision(filament) > sky_revision)
	surface_frame.elapsed = 1
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	assert(
		kineffi.Kine_Filament_Viewport_HasWorldSkybox(surface_frame.native),
		"ViewportFrame stopped using the world skybox after it was replaced",
	)

	run(&state, `surfaceFrame.UseWorldSkybox = false`)
	surface_frame.elapsed = 1
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	assert(
		!kineffi.Kine_Filament_Viewport_HasWorldSkybox(surface_frame.native),
		"disabling UseWorldSkybox did not detach the world skybox",
	)
	sky_revision = kineffi.Kine_Filament_GetSkyboxRevision(filament)
	kineffi.Kine_Filament_CreateSky(filament, 0.1, 0.2, 0.3, 1)
	assert(kineffi.Kine_Filament_GetSkyboxRevision(filament) > sky_revision)
	surface_frame.elapsed = 1
	classes.ViewportFrame_Prepare_All(&env.classes, 320, 240, 1.0 / 60)
	assert(
		!kineffi.Kine_Filament_Viewport_HasWorldSkybox(surface_frame.native),
		"ViewportFrame reattached the world sky after UseWorldSkybox was disabled",
	)
	fmt.println("CONSTRUCT_VIEWPORT_SMOKE_PASSED")
}
