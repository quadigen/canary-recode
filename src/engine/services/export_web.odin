#+build !js
package services


import fsutil "../fsutil"
import serializer "../serializer"
import target "../target"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"

WEB_TEMPLATE_ENGINE :: "kinemium_engine.wasm"
WEB_TEMPLATE_PAGE :: "index.html"
WEB_GAME_PAYLOAD :: "game.kinepayload"
WEB_PLATFORM_OS :: "web"
WEB_PLATFORM_ARCH :: "wasm32"

WEB_TEMPLATE_LOCAL_BUILD :: "build/web-client"


template_web_validate :: proc(dir: string) -> bool {
	page := filepath.join([]string{dir, WEB_TEMPLATE_PAGE}, context.temp_allocator) or_else ""
	engine := filepath.join([]string{dir, WEB_TEMPLATE_ENGINE}, context.temp_allocator) or_else ""
	if page == "" || engine == "" || !os.is_file(page) {return false}
	handle, open_error := os.open(engine)
	if open_error != nil {return false}
	defer os.close(handle)
	size, size_error := os.file_size(handle)
	if size_error != nil || size < 1_000_000 {return false}
	magic: [4]u8
	read, read_error := os.read_at(handle, magic[:], 0)
	return read_error == nil && read == 4 && magic == {0, 'a', 's', 'm'}
}

export_copy_tree :: proc(from, to: string) -> bool {
	if fsutil.Make_Directory_All(to) != nil && !os.is_directory(to) {return false}
	entries, err := os.read_directory_by_path(from, -1, context.allocator)
	if err != nil {return false}
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		source := filepath.join([]string{from, entry.name}, context.temp_allocator) or_else ""
		destination := filepath.join([]string{to, entry.name}, context.temp_allocator) or_else ""
		if source == "" || destination == "" {return false}
		#partial switch entry.type {
		case .Directory:
			if !export_copy_tree(source, destination) {return false}
		case .Regular:
			if os.copy_file(destination, source) != nil {return false}
		}
	}
	return true
}

export_html_escape :: proc(text: string, allocator := context.allocator) -> string {
	builder := strings.builder_make(allocator)
	for character in text {
		switch character {
		case '&':
			strings.write_string(&builder, "&amp;")
		case '<':
			strings.write_string(&builder, "&lt;")
		case '>':
			strings.write_string(&builder, "&gt;")
		case '"':
			strings.write_string(&builder, "&quot;")
		case:
			strings.write_rune(&builder, character)
		}
	}
	return strings.to_string(builder)
}


// export_web_icon_link points the page's favicon at the exported project
// icon: it rewrites an existing icon link's href, or appends a new link
// tag at the end of the head fragment.
export_web_icon_link :: proc(head: string, icon_href: string) -> string {
	icon_at := strings.index(head, "rel=\"icon\"")
	quote: u8 = '"'
	if icon_at < 0 {
		icon_at = strings.index(head, "rel='icon'")
		quote = '\''
	}
	if icon_at >= 0 {
		tag_start := strings.last_index(head[:icon_at], "<")
		if tag_start >= 0 {
			tag_end := strings.index(head[tag_start:], ">")
			if tag_end >= 0 {
				tag := head[tag_start:tag_start + tag_end]
				href_at := strings.index(tag, "href=\"")
				href_quote: u8 = '"'
				if href_at < 0 {
					href_at = strings.index(tag, "href='")
					href_quote = '\''
				}
				if href_at >= 0 {
					value_start := href_at + len("href=") + 1
					value_end := strings.index_byte(tag[value_start:], href_quote)
					if value_end >= 0 {
						builder := strings.builder_make(context.temp_allocator)
						strings.write_string(&builder, head[:tag_start + value_start])
						strings.write_string(&builder, icon_href)
						strings.write_string(&builder, head[tag_start + value_start + value_end:])
						return strings.to_string(builder)
					}
				}
			}
		}
	}
	builder := strings.builder_make(context.temp_allocator)
	strings.write_string(&builder, head)
	fmt.sbprintf(&builder, "  <link rel=\"icon\" href=\"%s\">\n", icon_href)
	return strings.to_string(builder)
}

export_web_page :: proc(html, title: string, allocator := context.allocator) -> string {
	return export_web_page_icon(html, title, "", allocator)
}

export_web_page_icon :: proc(
	html, title, icon_href: string,
	allocator := context.allocator,
) -> string {
	head_end := strings.index(html, "</head>")
	if head_end < 0 || !strings.contains(html, "app.js") {return ""}
	builder := strings.builder_make(allocator)
	rest := html[:head_end]
	if open := strings.index(rest, "<title>"); open >= 0 {
		if close := strings.index(rest[open:], "</title>"); close >= 0 {
			strings.write_string(&builder, rest[:open])
			strings.write_string(&builder, "<title>")
			strings.write_string(&builder, export_html_escape(title, context.temp_allocator))
			rest = rest[open + close:]
		}
	}
	if icon_href != "" {
		rest = export_web_icon_link(rest, icon_href)
	}
	strings.write_string(&builder, rest)
	fmt.sbprintf(&builder, "  <meta name=\"kinemium-game\" content=\"%s\">\n", WEB_GAME_PAYLOAD)

	body, _ := strings.replace(
		html[head_end:],
		"<strong>Kinemium Client</strong>",
		fmt.tprintf("<strong>%s</strong>", export_html_escape(title, context.temp_allocator)),
		1,
		context.temp_allocator,
	)
	strings.write_string(&builder, body)
	return strings.to_string(builder)
}


export_web_destination_replaceable :: proc(destination: string) -> bool {
	if !os.exists(destination) {return true}
	if !os.is_directory(destination) {return false}
	entries, err := os.read_directory_by_path(destination, 1, context.temp_allocator)
	if err == nil && len(entries) == 0 {return true}
	marker :=
		filepath.join([]string{destination, WEB_GAME_PAYLOAD}, context.temp_allocator) or_else ""
	return marker != "" && os.is_file(marker)
}

Export_Web :: proc(
	destination: string,
	mode: target.Mode,
	address: string,
	port: u16,
	game_name: string,
	map_bytes: []u8,
	icon_path: string,
	native_extensions: []Payload_Native_Extension,
	render: Render_Settings = {},
) -> (
	ok: bool,
	message: string,
) {
	if mode == .Server {
		return false,
			"A browser can't host a game server; export the server for Windows, Linux or macOS and the client for web"
	}
	if mode != .Client && mode != .Singleplayer {
		return false, "Web exports support Client and Singleplayer games"
	}
	if len(native_extensions) > 0 {
		return false, "Native extensions can't run in a browser; remove them from the web export"
	}
	web, _ := Template_Platform_From(WEB_PLATFORM_OS, WEB_PLATFORM_ARCH)
	template_dir, problem := Template_Resolve(.Client, web)
	defer delete(template_dir)
	if template_dir == "" {return false, problem}
	engine_path :=
		filepath.join(
			[]string{template_dir, WEB_TEMPLATE_ENGINE},
			context.temp_allocator,
		) or_else ""
	engine, read_err := os.read_entire_file_from_path(engine_path, context.allocator)
	if read_err !=
	   nil {return false, fmt.tprintf("Could not read the web template %s", engine_path)}
	supported := template_supports_export(
		engine,
		mode,
		serializer.Has_Path_Assets(map_bytes),
		serializer.Is_Export_Format(map_bytes),
	)
	delete(engine)
	if !supported {
		return false, "This export requires an updated web runtime template"
	}
	if !export_web_destination_replaceable(destination) {
		return false, fmt.tprintf(
			"%s already exists and is not a previous web export; choose another output name or folder",
			destination,
		)
	}
	if os.exists(destination) && os.remove_all(destination) != nil {
		return false, fmt.tprintf("Could not replace the previous web export in %s", destination)
	}
	if !export_copy_tree(template_dir, destination) {
		return false, fmt.tprintf("Could not copy the web runtime to %s", destination)
	}


	if extra :=
		   filepath.join([]string{destination, "client.html"}, context.temp_allocator) or_else "";
	   extra != "" {
		_ = os.remove(extra)
	}
	page_path :=
		filepath.join([]string{destination, WEB_TEMPLATE_PAGE}, context.temp_allocator) or_else ""
	page, page_err := os.read_entire_file_from_path(page_path, context.allocator)
	if page_err != nil {return false, "Could not read the web template's index.html"}
	title := game_name
	if strings.has_suffix(
		strings.to_lower(title, context.temp_allocator),
		".kine",
	) {title = title[:len(title) - 5]}
	icon_href := ""
	icon_bytes: []u8
	if icon_path != "" {
		ext := filepath.ext(icon_path)
		if strings.equal_fold(ext, ".png") || strings.equal_fold(ext, ".ico") {
			if data, read_ok := os.read_entire_file_from_path(icon_path, context.allocator);
			   read_ok == nil {
				icon_bytes = data
				icon_href = fmt.tprintf("favicon%s", strings.to_lower(ext, context.temp_allocator))
			} else {
				fmt.eprintf("[Export] could not read project icon %s\n", icon_path)
			}
		} else {
			fmt.eprintln("[Export] project icon is not .png/.ico; skipping web favicon")
		}
	}
	if icon_bytes != nil {defer delete(icon_bytes)}
	patched := export_web_page_icon(string(page), title, icon_href)
	delete(page)
	if patched == "" {return false, "The web template's index.html is not a Kinemium page"}
	defer delete(patched)
	if os.write_entire_file(page_path, transmute([]u8)patched) != nil {
		return false, fmt.tprintf("Could not write %s", page_path)
	}
	if icon_bytes != nil {
		icon_path_out :=
			filepath.join([]string{destination, icon_href}, context.temp_allocator) or_else ""
		if icon_path_out == "" || os.write_entire_file(icon_path_out, icon_bytes) != nil {
			return false, "Could not write the web export favicon"
		}
	}
	region, region_ok := Payload_Region(
		Payload {
			mode = mode,
			address = address,
			port = port,
			name = title,
			map_bytes = map_bytes,
			vsync = render.vsync,
			max_fps = render.max_fps,
			backend = render.backend,
			potato = render.potato,
			present = render.present,
			swapchain_images = render.swapchain_images,
			quality_preset = render.quality_preset,
			render_scale = render.render_scale,
			dynamic_res = render.dynamic_res,
			aa_mode = render.aa_mode,
			shadow_quality = render.shadow_quality,
			bloom = render.bloom,
			ambient_occlusion = render.ambient_occlusion,
			screen_reflections = render.screen_reflections,
			window_fullscreen = render.window_fullscreen,
			window_borderless = render.window_borderless,
			window_lock_size = render.window_lock_size,
			window_width = render.window_width,
			window_height = render.window_height,
			ui_scale = render.ui_scale,
			crash_reporting = render.crash_reporting,
			audio_volume = render.audio_volume,
			audio_muted = render.audio_muted,
			physics_substeps = render.physics_substeps,
			physics_max_dt = render.physics_max_dt,
			render_given = true,
		},
	)
	if !region_ok {return false, "Failed to build export payload"}
	defer delete(region)
	payload_path :=
		filepath.join([]string{destination, WEB_GAME_PAYLOAD}, context.temp_allocator) or_else ""
	if os.write_entire_file(payload_path, region) != nil {
		return false, fmt.tprintf("Could not write %s", payload_path)
	}
	return true, ""
}
