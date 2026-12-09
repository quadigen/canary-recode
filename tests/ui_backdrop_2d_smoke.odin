package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	state := vm.New()
	render: renderer.RendererObject
	env: runtime.Environment
	runtime.Environment_Init(&env, &state, &render)
	defer {
		vm.Close(&state)
		runtime.Environment_Destroy(&env)
	}

	// The viewport snapshot must remain stable even when the source surface is reused.
	snapshotSource := kineffi.Kine_Skia_Surface_Create(16, 16)
	snapshotTarget := kineffi.Kine_Skia_Surface_Create(16, 16)
	assert(snapshotSource != nil && snapshotTarget != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(snapshotSource)
	defer kineffi.Kine_Skia_Surface_Destroy(snapshotTarget)
	kineffi.Kine_Skia_Surface_Clear(snapshotSource, 0, 0, 255, 255)
	kineffi.Kine_Skia_Surface_SetBackdropFromSurface(snapshotSource, snapshotSource)
	kineffi.Kine_Skia_Surface_Clear(snapshotSource, 255, 0, 0, 255)
	kineffi.Kine_Skia_Surface_Clear(snapshotTarget, 12, 12, 12, 255)
	kineffi.Kine_Skia_Surface_SetBackdropFromViewportSnapshot(snapshotTarget, snapshotSource)
	kineffi.Kine_Skia_Surface_DrawBackdropRect(
		snapshotTarget,
		0,
		0,
		16,
		16,
		0,
		0,
		2,
		0,
		0,
		0,
		0,
		1,
		1,
		0,
		0,
		0,
		0,
		1,
		255,
		255,
		255,
		255,
		0,
		0,
		0,
		0,
		0,
	)
	kineffi.Kine_Skia_Surface_Flush(snapshotTarget)
	snapshotR, snapshotG, snapshotB, snapshotA: u8
	kineffi.Kine_Skia_Surface_GetPixel(
		snapshotTarget,
		8,
		8,
		&snapshotR,
		&snapshotG,
		&snapshotB,
		&snapshotA,
	)
	assert(snapshotR < 20 && snapshotG < 20 && snapshotB > 200 && snapshotA == 255)

	// Widgets outside the viewport sample the nearest viewport patch, not the UI beneath them.
	nearestSource := kineffi.Kine_Skia_Surface_Create(96, 32)
	nearestTarget := kineffi.Kine_Skia_Surface_Create(128, 32)
	assert(nearestSource != nil && nearestTarget != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(nearestSource)
	defer kineffi.Kine_Skia_Surface_Destroy(nearestTarget)
	kineffi.Kine_Skia_Surface_Clear(nearestSource, 255, 0, 0, 255)
	kineffi.Kine_Skia_Surface_DrawRect(nearestSource, 40, 0, 16, 32, 0, 0, 255, 255, 0)
	kineffi.Kine_Skia_Surface_DrawRect(nearestSource, 64, 0, 16, 32, 0, 255, 0, 255, 0)
	kineffi.Kine_Skia_Surface_SetBackdropFromSurface(nearestSource, nearestSource)
	kineffi.Kine_Skia_Surface_Clear(nearestSource, 0, 0, 0, 255)
	kineffi.Kine_Skia_Surface_SetBackdropFromViewportSnapshot(nearestTarget, nearestSource)
	kineffi.Kine_Skia_Surface_Clear(nearestTarget, 255, 0, 0, 255)
	kineffi.Kine_Skia_Surface_DrawBackdropRect(
		nearestTarget,
		0,
		0,
		16,
		16,
		0,
		0,
		2,
		0,
		0,
		2,
		0,
		1,
		1,
		0,
		0,
		0,
		0,
		1,
		255,
		255,
		255,
		255,
		0,
		40,
		0,
		40,
		32,
	)
	kineffi.Kine_Skia_Surface_DrawBackdropRect(
		nearestTarget,
		100,
		0,
		16,
		16,
		0,
		0,
		2,
		0,
		0,
		2,
		0,
		1,
		1,
		0,
		0,
		0,
		0,
		1,
		255,
		255,
		255,
		255,
		0,
		40,
		0,
		40,
		32,
	)
	kineffi.Kine_Skia_Surface_Flush(nearestTarget)
	leftR, leftG, leftB, leftA: u8
	rightR, rightG, rightB, rightA: u8
	kineffi.Kine_Skia_Surface_GetPixel(nearestTarget, 8, 8, &leftR, &leftG, &leftB, &leftA)
	kineffi.Kine_Skia_Surface_GetPixel(nearestTarget, 108, 8, &rightR, &rightG, &rightB, &rightA)
	assert(leftB > leftR && leftB > leftG && leftA == 255)
	assert(rightG > rightR && rightG > rightB && rightA == 255)

	ok, err := vm.Run(
		&state,
		`
local base = Instance.new("ScreenGui")
local background = Instance.new("Frame", base)
background.Size = UDim2.fromOffset(120, 120)
background.BackgroundColor3 = Color3.new(0, 0, 1)
baseEffect = Instance.new("UIBackdrop", background)
baseEffect.BlurRadius = 0

local overlay = Instance.new("ScreenGui")
overlay.RenderOnTop = true
local glass = Instance.new("Frame", overlay)
glass.BackgroundTransparency = 1
glass.Size = UDim2.fromOffset(120, 120)
effect = Instance.new("UIBackdrop", glass)
effect.BlurRadius = 0
effect.TintColor3 = Color3.new(1, 0, 0)
effect.TintTransparency = 0.5
effect.Transparency = 1
`,
		"ui_backdrop_2d_setup",
	)
	if !ok {
		fmt.eprintln(err)
		panic("UI backdrop 2D setup failed")
	}

	surface := kineffi.Kine_Skia_Surface_Create(120, 120)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255)
	runtime.Environment_Render_2D(&env, &state, surface, 120, 120, 1.0 / 60.0)
	assert(!classes.Gui_Overlay_Needs_Backdrop(&env.classes))
	ok, err = vm.Run(
		&state,
		`baseEffect.Sample3DViewport = true
assert(baseEffect.Sample3DViewport == true)`,
		"sample_3d_viewport_property",
	)
	assert(ok, err)
	assert(classes.Gui_Viewport_Needs_Backdrop(&env.classes))
	assert(classes.Gui_Overlay_Needs_Backdrop(&env.classes))
	ok, err = vm.Run(&state, `baseEffect.Sample3DViewport = false`, "disable_3d_viewport_sampling")
	assert(ok, err)
	assert(!classes.Gui_Viewport_Needs_Backdrop(&env.classes))
	assert(!classes.Gui_Overlay_Needs_Backdrop(&env.classes))
	runtime.Environment_Render_Overlay(&env, &state, surface, 120, 120, 1.0 / 60.0)
	kineffi.Kine_Skia_Surface_ClearBackdrop(surface)
	kineffi.Kine_Skia_Surface_Flush(surface)
	r, g, b, a: u8
	kineffi.Kine_Skia_Surface_GetPixel(surface, 60, 60, &r, &g, &b, &a)
	assert(r > 30 && b > 30 && a == 255)
	ok, err = vm.Run(&state, `effect.BlurRadius = 18`, "tint_only_blur")
	assert(ok, err)
	assert(!classes.Gui_Overlay_Needs_Backdrop(&env.classes))
	ok, err = vm.Run(&state, `effect.Transparency = 0`, "active_blur")
	assert(ok, err)
	assert(classes.Gui_Overlay_Needs_Backdrop(&env.classes))
	fmt.println("UI_BACKDROP_2D_SMOKE_PASSED")
}
