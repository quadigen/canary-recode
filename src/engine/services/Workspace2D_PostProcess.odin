package services

import kineffi "../bindings"
import classes "../classes"
import "core:math"

World2D_Post_Process :: struct #packed {
	blur_sigma:       f32,
	bloom_intensity:  f32,
	bloom_sigma:      f32,
	bloom_threshold:  f32,
	vignette_shape:   [4]f32,
	vignette_color:   [4]f32,
	graded:           f32,
	grade:            [20]f32,
}

World2D_Effects :: struct {
	blur:     ^classes.BlurEffect,
	bloom:    ^classes.BloomEffect,
	color:    ^classes.ColorCorrectionEffect,
	vignette: ^classes.VignetteEffect,
}

workspace2d_gather_effects :: proc(parent: ^classes.Object, effects: ^World2D_Effects) {
	if parent == nil {return}
	for child in parent.children {
		if child == nil ||
		   child.destroyed ||
		   !classes.Is_A_Class(child, &classes.LightingEffect_Class) ||
		   !(cast(^classes.LightingEffect)child).enabled {continue}
		switch {
		case classes.Is_A_Class(child, &classes.BlurEffect_Class):
			effects.blur = cast(^classes.BlurEffect)child
		case classes.Is_A_Class(child, &classes.BloomEffect_Class):
			effects.bloom = cast(^classes.BloomEffect)child
		case classes.Is_A_Class(child, &classes.ColorCorrectionEffect_Class):
			effects.color = cast(^classes.ColorCorrectionEffect)child
		case classes.Is_A_Class(child, &classes.VignetteEffect_Class):
			effects.vignette = cast(^classes.VignetteEffect)child
		}
	}
}

workspace2d_find_game_camera :: proc(parent: ^classes.Object) -> ^classes.Camera2D {
	for child in parent.children {
		if child == nil || child.destroyed {continue}
		if classes.Is_A_Class(child, &classes.World2D_Class) &&
		   !(cast(^classes.World2D)child).enabled {continue}
		if classes.Is_A_Class(child, &classes.ScreenGui_Class) ||
		   classes.Is_A_Class(child, &classes.SurfaceGui_Class) {continue}
		if classes.Is_A_Class(child, &classes.Camera2D_Class) {
			camera := cast(^classes.Camera2D)child
			if camera.enabled && !camera.editor_scene_helper {return camera}
		}
		if camera := workspace2d_find_game_camera(child); camera != nil {return camera}
	}
	return nil
}

workspace2d_effects_camera :: proc(
	camera: ^classes.Camera2D,
	ws: ^Workspace,
	world: ^Workspace2D,
) -> ^classes.Camera2D {
	if camera == nil || !camera.editor_scene_helper {return camera}
	if world != nil && workspace2d_camera_valid(world.current_camera) {
		return cast(^classes.Camera2D)world.current_camera
	}
	return workspace2d_find_game_camera(&ws.object)
}

workspace2d_post_process :: proc(
	effects: World2D_Effects,
	width, height: f32,
) -> (
	post: World2D_Post_Process,
	needed: bool,
) {
	if effects.blur != nil && effects.blur.size > 0 {
		post.blur_sigma = f32(min(effects.blur.size, 200)) * 0.5
		needed = true
	}
	if effects.bloom != nil && effects.bloom.intensity > 0 {
		post.bloom_intensity = f32(effects.bloom.intensity)
		post.bloom_sigma = f32(clamp(effects.bloom.size, 0, 200)) * 0.5
		post.bloom_threshold = f32(effects.bloom.threshold)
		needed = true
	}
	if effects.vignette != nil && effects.vignette.transparency < 1 {
		vignette := effects.vignette
		roundness := f32(clamp(vignette.roundness, 0, 1))
		feather := f32(clamp(vignette.feather, 0.05, 1))
		oval := min(roundness, 0.5) * 2
		circle := (max(roundness, 0.5) - 0.5) * 2
		post.vignette_shape = {
			(1 - f32(clamp(vignette.midpoint, 0, 1))) *
			math.lerp(f32(2.2), f32(3), oval) *
			(1 - 0.1 * feather),
			((1 - oval) * 6 + oval) * math.lerp(1 + 4 * (1 - feather), f32(1), math.sqrt(oval)),
			math.lerp(f32(1), width / max(height, 1), circle),
			feather * 5,
		}
		post.vignette_color = {
			f32(vignette.color.R),
			f32(vignette.color.G),
			f32(vignette.color.B),
			f32(1 - clamp(vignette.transparency, 0, 1)),
		}
		needed = true
	}
	if effects.color != nil {
		color := effects.color
		tint := [3]f32{f32(color.tint_color.R), f32(color.tint_color.G), f32(color.tint_color.B)}
		contrast := max(1 + f32(color.contrast), 0)
		saturation := max(1 + f32(color.saturation), 0)
		if color.brightness != 0 || contrast != 1 || saturation != 1 || tint != {1, 1, 1} {
			luma := [3]f32{0.2126, 0.7152, 0.0722} * (1 - saturation)
			bias := f32(color.brightness) * contrast + 0.5 * (1 - contrast)
			for row in 0 ..< 3 {
				for column in 0 ..< 3 {
					value := luma[column] + (saturation if row == column else 0)
					post.grade[row * 5 + column] = value * contrast * tint[row]
				}
				post.grade[row * 5 + 4] = bias * tint[row]
			}
			post.grade[18] = 1
			post.graded = 1
			needed = true
		}
	}
	return
}

workspace2d_end_post_process :: proc(
	surface: ^kineffi.KineSkiaSurface,
	post: ^World2D_Post_Process,
) {
	kineffi.Kine_Skia_Surface_EndPostProcess2D(
		surface,
		cast([^]f32)post,
		size_of(World2D_Post_Process) / size_of(f32),
	)
}

World2D_Passes :: struct {
	items: [classes.POST_PROCESS_2D_PASSES]^classes.PostProcess2D,
	count: int,
}

workspace2d_pass_applies :: proc(
	process: ^classes.PostProcess2D,
	ws, world, camera: ^classes.Object,
) -> bool {
	for parent := process.object.parent; parent != nil; parent = parent.parent {
		if parent.destroyed {return false}
		if parent == ws || (world != nil && parent == world) {return true}
		if classes.Is_A_Class(parent, &classes.Camera2D_Class) && parent != camera {return false}
		if classes.Is_A_Class(parent, &classes.World2D_Class) &&
		   !(cast(^classes.World2D)parent).enabled {return false}
	}
	return false
}

workspace2d_gather_passes :: proc(
	registry: ^classes.Registry,
	ws, world, camera: ^classes.Object,
) -> (
	passes: World2D_Passes,
) {
	descriptor := classes.Find_Class(registry, "PostProcess2D")
	if descriptor == nil {return}
	for candidate in descriptor.instances {
		if candidate == nil || candidate.destroyed {continue}
		process := cast(^classes.PostProcess2D)candidate
		if !process.enabled ||
		   len(process.source) == 0 ||
		   !workspace2d_pass_applies(process, ws, world, camera) ||
		   !classes.PostProcess2D_Prepare(process) {continue}
		position := passes.count
		for position > 0 && passes.items[position - 1].priority > process.priority {position -= 1}
		if position >= len(passes.items) {continue}
		if passes.count < len(passes.items) {passes.count += 1}
		for i := passes.count - 1; i > position; i -= 1 {passes.items[i] = passes.items[i - 1]}
		passes.items[position] = process
	}
	return
}

workspace2d_end_passes :: proc(
	surface: ^kineffi.KineSkiaSurface,
	passes: ^World2D_Passes,
	view: ^classes.PostProcess2D_View,
) {
	for index in 0 ..< passes.count {
		if !classes.PostProcess2D_Draw(
			passes.items[index],
			surface,
			view^,
			index,
			index == passes.count - 1,
		) {break}
	}
	kineffi.Kine_Skia_Surface_EndShaderPasses2D(surface)
}
