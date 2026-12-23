package kineffi

when ODIN_OS == .JS {
} else when ODIN_OS == .Windows {
	foreign import kine_html {
		"../../../vendor/build/lib/kine_html.lib",
		"system:ws2_32.lib",
		"system:userenv.lib",
		"system:ntdll.lib",
		"system:bcrypt.lib",
		"system:advapi32.lib",
		"system:crypt32.lib",
		"system:secur32.lib",
		"system:ncrypt.lib",
		"system:iphlpapi.lib",
		"system:dbghelp.lib",
		"system:ole32.lib",
		"system:oleaut32.lib",
		"system:propsys.lib",
		"system:runtimeobject.lib",
		"system:shell32.lib",
		"system:user32.lib",
		"system:gdi32.lib",
		"system:opengl32.lib",
		"system:dwrite.lib",
		"system:winmm.lib",
		"system:synchronization.lib",
		"system:mincore.lib",
		"system:psapi.lib",
		"system:rpcrt4.lib",
	}
} else when ODIN_OS == .Darwin {
	foreign import kine_html {
		"../../../vendor/build/lib/KinemiumLibs.a",
		"system:c++",
		"system:z",
		"system:CoreFoundation.framework",
		"system:CoreGraphics.framework",
		"system:CoreText.framework",
		"system:Foundation.framework",
		"system:AppKit.framework",
		"system:IOSurface.framework",
		"system:OpenGL.framework",
		"system:QuartzCore.framework",
		"system:Security.framework",
		"system:SystemConfiguration.framework",
	}
} else when #config(KINE_ANDROID, false) {
} else {
	foreign import kine_html "../../../vendor/build/lib/KinemiumLibs.a"
}

import "core:c"

when ODIN_OS != .JS && !#config(KINE_ANDROID, false) {
	foreign kine_html {
		Kine_Html_Available :: proc() -> bool ---
		Kine_Html_Register_Embedded_File :: proc(path: cstring, data: rawptr, size: u64) -> bool ---
		Kine_Html_Initialize :: proc(asset_root: cstring) -> bool ---
		Kine_Html_Shutdown :: proc() ---

		Kine_Html_Create_View :: proc(width, height: u32) -> u64 ---
		Kine_Html_Destroy_View :: proc(handle: u64) ---
		Kine_Html_Resize_View :: proc(handle: u64, width, height: u32) -> bool ---
		Kine_Html_Load_HTML :: proc(handle: u64, html, base_url: cstring) -> bool ---
		Kine_Html_Load_URL :: proc(handle: u64, url: cstring) -> bool ---
		Kine_Html_Set_Text :: proc(handle: u64, text: cstring) -> bool ---
		Kine_Html_Get_Text :: proc(handle: u64, destination: ^u8, capacity: u64) -> u64 ---
		Kine_Html_Get_State :: proc(handle: u64, key: cstring, destination: ^u8, capacity: u64) -> bool ---
		Kine_Html_Evaluate :: proc(handle: u64, script: cstring, destination: ^u8, capacity: u64) -> bool ---

		Kine_Html_Render_View :: proc(handle: u64) -> bool ---
		Kine_Html_Get_Pixels :: proc(handle: u64, width, height: ^i32, row_bytes: ^u32) -> ^u8 ---

		Kine_Html_Is_GPU :: proc(handle: u64) -> bool ---
		Kine_Html_Get_Raster_Size :: proc(handle: u64, width, height: ^u32) -> bool ---
		Kine_Html_Attach_Shared_Image :: proc(handle: u64, width, height: u32, memory_fd: i32, allocation_size: u64, semaphore_fd: i32, device_uuid, driver_uuid: [^]u8) -> bool ---
		Kine_Html_Detach_Shared_Images :: proc(handle: u64) ---
		Kine_Html_Get_Shared_Frame :: proc(handle: u64, slot: ^i32, needs_wait: ^bool) -> bool ---

		Kine_Html_Focus :: proc(handle: u64, focused: bool) ---
		Kine_Html_Mouse :: proc(handle: u64, event_type, x, y, button: i32) ---
		Kine_Html_Scroll :: proc(handle: u64, delta_x, delta_y: f32) ---
		Kine_Html_Key :: proc(handle: u64, event_type, scancode: i32, modifiers: u32) ---
		Kine_Html_Text :: proc(handle: u64, utf8_text: cstring) ---
	}
} else {
	Kine_Html_Available :: proc() -> bool {return false}
	Kine_Html_Register_Embedded_File :: proc(
		path: cstring,
		data: rawptr,
		size: u64,
	) -> bool {return false}
	Kine_Html_Initialize :: proc(asset_root: cstring) -> bool {return false}
	Kine_Html_Shutdown :: proc() {}
	Kine_Html_Create_View :: proc(width, height: u32) -> u64 {return 0}
	Kine_Html_Destroy_View :: proc(handle: u64) {}
	Kine_Html_Resize_View :: proc(handle: u64, width, height: u32) -> bool {return false}
	Kine_Html_Load_HTML :: proc(handle: u64, html, base_url: cstring) -> bool {return false}
	Kine_Html_Load_URL :: proc(handle: u64, url: cstring) -> bool {return false}
	Kine_Html_Set_Text :: proc(handle: u64, text: cstring) -> bool {return false}
	Kine_Html_Get_Text :: proc(handle: u64, destination: ^u8, capacity: u64) -> u64 {return(
			0 \
		)}
	Kine_Html_Evaluate :: proc(
		handle: u64,
		script: cstring,
		destination: ^u8,
		capacity: u64,
	) -> bool {return false}
	Kine_Html_Render_View :: proc(handle: u64) -> bool {return false}
	Kine_Html_Get_Pixels :: proc(
		handle: u64,
		width, height: ^i32,
		row_bytes: ^u32,
	) -> ^u8 {return nil}
	Kine_Html_Is_GPU :: proc(handle: u64) -> bool {return false}
	Kine_Html_Get_Raster_Size :: proc(handle: u64, width, height: ^u32) -> bool {return false}
	Kine_Html_Attach_Shared_Image :: proc(
		handle: u64,
		width, height: u32,
		memory_fd: i32,
		allocation_size: u64,
		semaphore_fd: i32,
		device_uuid, driver_uuid: [^]u8,
	) -> bool {return false}
	Kine_Html_Detach_Shared_Images :: proc(handle: u64) {}
	Kine_Html_Get_Shared_Frame :: proc(handle: u64, slot: ^i32, needs_wait: ^bool) -> bool {return false}
	Kine_Html_Get_State :: proc(handle: u64, key: cstring, destination: ^u8, capacity: u64) -> bool {return false}
	Kine_Html_Focus :: proc(handle: u64, focused: bool) {}
	Kine_Html_Mouse :: proc(handle: u64, event_type, x, y, button: i32) {}
	Kine_Html_Scroll :: proc(handle: u64, delta_x, delta_y: f32) {}
	Kine_Html_Key :: proc(handle: u64, event_type, scancode: i32, modifiers: u32) {}
	Kine_Html_Text :: proc(handle: u64, utf8_text: cstring) {}
}
