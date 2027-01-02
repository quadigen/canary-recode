package main
import assetstore "../src/engine/assetstore"
import k "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import native_compositor "../src/engine/renderer/compositor"
import runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:time"
import sdl "vendor:sdl3"

run :: proc(v: ^vm.VM, source: string) {
	ok, err := vm.RunInternal(v, source, "sky_roughness")
	assert(ok, err)
}
sample :: proc(env: ^runtime.Environment, v: ^vm.VM) -> [4]u8 {
	ctx := env.renderer.Filament
	compositor := cast(^k.KineVulkanCompositor)k.Kine_Filament_GetVulkanCompositor(ctx)
	pixel: [4]u8
	for i in 0 ..< 4 {
		services.Prepare_3D(&env.services, env.renderer)
		base := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginFrame(compositor)
		assert(base != nil)
		k.Kine_Skia_Surface_Clear(base, 0, 0, 0, 255)
		runtime.Environment_Render_2D(env, v, base, 320, 240, 1.0 / 60)
		runtime.Environment_Render_3D(env, v, 1.0 / 60)
		k.Kine_Filament_RenderFrame(ctx, 1.0 / 60)
		overlay := cast(^k.KineSkiaSurface)k.Kine_VulkanCompositor_BeginOverlay(compositor)
		assert(overlay != nil)
		runtime.Environment_Render_Overlay(env, v, overlay, 320, 240, 1.0 / 60)
		k.Kine_Skia_Surface_GetPixel(overlay, 160, 120, &pixel[0], &pixel[1], &pixel[2], &pixel[3])
		assert(k.Kine_VulkanCompositor_EndFrame(compositor) != 0)
	}
	return pixel
}
compiling :: proc(env: ^runtime.Environment) -> bool {
	for object in classes.Find_Class(&env.classes, "MaterialVariant").instances {
		if !object.destroyed &&
		   (cast(^classes.MaterialVariant)object).compile_job != nil {return true}
	}
	return false
}
settle :: proc(env: ^runtime.Environment, v: ^vm.VM) -> [4]u8 {
	_ = sample(env, v)
	for i := 0; i < 600 && compiling(env); i += 1 {
		time.sleep(50 * time.Millisecond)
		_ = sample(env, v)
	}
	assert(!compiling(env), "material compile timed out")
	_ = sample(env, v)
	return sample(env, v)
}
register_face :: proc(rgb: [3]u8) -> string {
	header := "P6\n16 16\n255\n"
	blob := make([]u8, len(header) + 16 * 16 * 3)
	copy(blob, transmute([]u8)header)
	for i in 0 ..< 16 * 16 {for c in 0 ..< 3 {blob[len(header) + i * 3 + c] = rgb[c]}}
	return assetstore.Register(blob, "face.ppm", .Texture)
}
main :: proc() {
	assert(sdl.Init({.VIDEO})); defer sdl.Quit()
	window := sdl.CreateWindow("Sky regression", 320, 240, sdl.WINDOW_VULKAN | sdl.WINDOW_HIDDEN)
	assert(window != nil); defer sdl.DestroyWindow(window)
	window_id := u32(sdl.GetWindowID(window))
	assert(native_compositor.Register_Swapchain(window_id))
	ctx := k.Kine_Filament_CreateForVulkanCompositorWindow(window, 320, 240)
	native_compositor.Unregister_Swapchain(window_id)
	assert(ctx != nil); defer k.Kine_Filament_Destroy(ctx)
	view := renderer.RendererObject {
		Filament        = ctx,
		HasViewportRect = true,
		ViewportRect    = {0, 0, 320, 240},
	}
	v := vm.New(); env: runtime.Environment
	runtime.Environment_Init(&env, &v, &view)
	defer {vm.Close(&v); runtime.Environment_Destroy(&env)}
	white := register_face({255, 255, 255}); defer delete(white)
	black := register_face({0, 0, 0}); defer delete(black)
	white_uri := fmt.aprintf("kineasset://%s", white); defer delete(white_uri)
	black_uri := fmt.aprintf("kineasset://%s", black); defer delete(black_uri)
	vm.PushString(v.L, white_uri); vm.SetGlobal(v.L, "whiteURI")
	vm.PushString(v.L, black_uri); vm.SetGlobal(v.L, "blackURI")
	run(
		&v,
		`
local lighting = game:GetService("Lighting")
for _, effect in lighting:GetChildren() do if effect:IsA("LightingEffect") then effect.Enabled = false end end
lighting.ClockTime = 0
workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 0)
local sky = Instance.new("Sky", lighting)
sky.CelestialBodiesShown = false
for _, face in {"Right", "Left", "Up", "Down", "Front", "Back"} do
    sky["Skybox" .. face .. "Content"] = Content.fromUri(face == "Back" and whiteURI or blackURI)
end
variant = Instance.new("MaterialVariant")
variant.Name = "RoughnessProbe"
variant.BaseMaterial = Enum.Material.SmoothPlastic
variant.Metalness = 1
variant.Roughness = 0.05
variant.Parent = game:GetService("MaterialService")
local part = Instance.new("Part")
part.Anchored = true
part.Size = Vector3.new(40, 40, 1)
part.Position = Vector3.new(0, 0, -10)
part.Color = Color3.new(1, 1, 1)
part.Material = Enum.Material.SmoothPlastic
part.MaterialVariant = "RoughnessProbe"
part.Parent = workspace
`,
	)
	smooth := settle(&env, &v)
	run(&v, `variant.Roughness = 1`)
	rough := settle(&env, &v)
	fmt.println("SMOOTH", smooth, "ROUGH", rough)
	assert(smooth[0] > 60, "a smooth metal must mirror the bright sky face")
	assert(int(rough[0]) + 15 < int(smooth[0]), "a rough surface must not mirror the sky")
	fmt.println("SKY_ROUGHNESS_RENDER_SMOKE_PASSED")
}
