package main

import services "../src/engine/services"
import target "../src/engine/target"
import "core:fmt"

main :: proc() {
	map_bytes := []u8{1, 2, 3, 4, 5}
	region, ok := services.Payload_Region(
		services.Payload {
			mode = target.Mode.Server,
			address = "127.0.0.1",
			port = 34567,
			name = "RoundTrip",
			map_bytes = map_bytes,
		},
	)
	assert(ok && len(region) > 0)

	parsed, parsed_ok := services.Payload_Parse_Region(region)
	assert(parsed_ok)
	assert(parsed.mode == target.Mode.Server)
	assert(parsed.address == "127.0.0.1")
	assert(parsed.port == 34567)
	assert(parsed.name == "RoundTrip")
	assert(len(parsed.map_bytes) == 5 && parsed.map_bytes[4] == 5)
	delete(region)

	client_region, client_ok := services.Payload_Region(
		services.Payload{mode = target.Mode.Client, address = "10.0.0.5", port = 23456},
	)
	assert(client_ok)
	client_parsed, client_parsed_ok := services.Payload_Parse_Region(client_region)
	assert(client_parsed_ok && client_parsed.mode == target.Mode.Client)
	assert(client_parsed.address == "10.0.0.5")
	assert(client_parsed.port == 23456)
	assert(len(client_parsed.map_bytes) == 0)
	delete(client_region)

	bad_version := make([]u8, 40)
	copy(bad_version, "KINEPAY1")
	bad_version[8] = 2
	_, bad_version_ok := services.Payload_Parse_Region(bad_version)
	assert(!bad_version_ok && len(bad_version) > 0)
	delete(bad_version)

	bad_magic := make([]u8, 40)
	copy(bad_magic, "KINEPAYX")
	_, bad_magic_ok := services.Payload_Parse_Region(bad_magic)
	assert(!bad_magic_ok && len(bad_magic) > 0)
	delete(bad_magic)

	_, short_ok := services.Payload_Parse_Region([]u8{0x4b})
	assert(!short_ok)

	template := []u8{0x00, 0x01, 0x02, 0xbb}
	built, b_ok := services.Payload_Append(
		template,
		services.Payload {
			mode = target.Mode.Server,
			address = "192.168.1.10",
			port = 4000,
			name = "Embedded Game",
			map_bytes = []u8{9, 8, 7},
		},
	)
	assert(b_ok)
	full, f_ok := services.Payload_Read_Back(built)
	assert(f_ok)
	assert(full.mode == target.Mode.Server)
	assert(full.address == "192.168.1.10")
	assert(full.port == 4000)
	assert(full.name == "Embedded Game")
	assert(len(full.map_bytes) == 3 && full.map_bytes[0] == 9 && full.map_bytes[2] == 7)
	delete(built)

	no_map, nm_ok := services.Payload_Append(
		template,
		services.Payload{mode = target.Mode.Client, address = "127.0.0.1", port = 1234},
	)
	assert(nm_ok)
	no_map_read, nmr_ok := services.Payload_Read_Back(no_map)
	assert(nmr_ok && len(no_map_read.map_bytes) == 0)
	assert(no_map_read.port == 1234)
	delete(no_map)

	singleplayer, singleplayer_ok := services.Payload_Append(
		template,
		services.Payload{mode = .Singleplayer, name = "Single Player", map_bytes = map_bytes},
	)
	assert(singleplayer_ok)
	defer delete(singleplayer)
	game, game_ok := services.Payload_Read_Back(singleplayer)
	assert(game_ok && game.mode == .Singleplayer)
	assert(game.address == "" && game.port == 0 && len(game.map_bytes) == len(map_bytes))

	plain, p_ok := services.Payload_Read_Back(template)
	assert(!p_ok && len(template) > 0)

	render_region, render_ok := services.Payload_Region(
		services.Payload {
			mode = target.Mode.Singleplayer,
			name = "Render Defaults",
			map_bytes = map_bytes,
			vsync = true,
			max_fps = 60,
			backend = .OpenGL,
			potato = true,
			present = .Mailbox,
			swapchain_images = 4,
			quality_preset = .High,
			render_scale = 0.75,
			dynamic_res = .On,
			aa_mode = .MSAA4,
			shadow_quality = .Medium,
			bloom = .Off,
			ambient_occlusion = .On,
			screen_reflections = .Off,
			window_fullscreen = true,
			window_borderless = true,
			window_lock_size = true,
			window_width = 1280,
			window_height = 720,
			ui_scale = 1.25,
			crash_reporting = false,
			audio_volume = 50,
			audio_muted = true,
			physics_substeps = 2,
			physics_max_dt = 0.05,
			render_given = true,
		},
	)
	assert(render_ok)
	render_parsed, render_parsed_ok := services.Payload_Parse_Region(render_region)
	assert(render_parsed_ok && render_parsed.render_given)
	assert(render_parsed.vsync && render_parsed.max_fps == 60)
	assert(render_parsed.backend == .OpenGL)
	assert(render_parsed.potato)
	assert(render_parsed.present == .Mailbox && render_parsed.swapchain_images == 4)
	assert(render_parsed.quality_preset == .High && render_parsed.render_scale == 0.75)
	assert(render_parsed.dynamic_res == .On && render_parsed.aa_mode == .MSAA4)
	assert(render_parsed.shadow_quality == .Medium && render_parsed.bloom == .Off)
	assert(render_parsed.ambient_occlusion == .On && render_parsed.screen_reflections == .Off)
	assert(
		render_parsed.window_fullscreen &&
		render_parsed.window_borderless &&
		render_parsed.window_lock_size,
	)
	assert(render_parsed.window_width == 1280 && render_parsed.window_height == 720)
	assert(render_parsed.ui_scale == 1.25 && !render_parsed.crash_reporting)
	assert(render_parsed.audio_volume == 50 && render_parsed.audio_muted)
	assert(render_parsed.physics_substeps == 2 && render_parsed.physics_max_dt == 0.05)

	v6_region := make([]u8, len(render_region) - 21)
	copy(v6_region, render_region[:len(render_region) - 21])
	v6_region[8] = 6
	v6_parsed, v6_ok := services.Payload_Parse_Region(v6_region)
	assert(v6_ok && v6_parsed.render_given && v6_parsed.present == .Mailbox)
	assert(
		v6_parsed.quality_preset == .Default &&
		v6_parsed.crash_reporting &&
		v6_parsed.audio_volume == 100,
	)
	delete(v6_region)

	v5_region := make([]u8, len(render_region) - 23)
	copy(v5_region, render_region[:len(render_region) - 23])
	v5_region[8] = 5
	v5_parsed, v5_ok := services.Payload_Parse_Region(v5_region)
	assert(v5_ok && v5_parsed.render_given && v5_parsed.potato)
	assert(v5_parsed.present == .Default && v5_parsed.swapchain_images == 0)
	delete(v5_region)

	// The same bytes as a v4 region (no potato byte) still parse, with
	// potato reported off.
	v4_region := make([]u8, len(render_region) - 24)
	copy(v4_region, render_region[:len(render_region) - 24])
	v4_region[8] = 4
	v4_parsed, v4_ok := services.Payload_Parse_Region(v4_region)
	assert(v4_ok && v4_parsed.render_given && !v4_parsed.potato)
	assert(v4_parsed.backend == .OpenGL)
	delete(v4_region)

	// The same bytes as a v3 region (no backend/potato bytes) still parse,
	// with the backend reported as the default.
	v3_region := make([]u8, len(render_region) - 25)
	copy(v3_region, render_region[:len(render_region) - 25])
	v3_region[8] = 3
	v3_parsed, v3_ok := services.Payload_Parse_Region(v3_region)
	assert(v3_ok && v3_parsed.render_given && v3_parsed.backend == .Default)
	assert(v3_parsed.vsync && v3_parsed.max_fps == 60)
	delete(v3_region)

	// The same bytes as a v2 region (no render trailer) still parse, with
	// render defaults reported as not given.
	v2_region := make([]u8, len(render_region) - 28)
	copy(v2_region, render_region[:len(render_region) - 28])
	v2_region[8] = 2
	v2_parsed, v2_ok := services.Payload_Parse_Region(v2_region)
	assert(v2_ok && !v2_parsed.render_given && v2_parsed.name == "Render Defaults")
	delete(v2_region)

	bad_present := make([]u8, len(render_region))
	copy(bad_present, render_region)
	bad_present[len(bad_present) - 23] = 99
	_, bad_present_ok := services.Payload_Parse_Region(bad_present)
	assert(!bad_present_ok)
	delete(bad_present)

	bad_images := make([]u8, len(render_region))
	copy(bad_images, render_region)
	bad_images[len(bad_images) - 22] = 1
	_, bad_images_ok := services.Payload_Parse_Region(bad_images)
	assert(!bad_images_ok)
	delete(bad_images)

	bad_quality := make([]u8, len(render_region))
	copy(bad_quality, render_region)
	bad_quality[len(bad_quality) - 21] = 99
	_, bad_quality_ok := services.Payload_Parse_Region(bad_quality)
	assert(!bad_quality_ok)
	delete(bad_quality)
	delete(render_region)

	fmt.println("PAYLOAD_ROUNDTRIP_SMOKE_PASSED")
}
