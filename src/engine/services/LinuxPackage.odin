#+build !js
package services

import "core:os"
import "core:strings"

Linux_Package_Kind :: enum u8 {
	None,
	AppImage,
	Flatpak,
}

Linux_Package_Classify :: proc(
	executable, appimage, appdir, flatpak_id: string,
	flatpak_info: bool,
) -> Linux_Package_Kind {
	if flatpak_id != "" && flatpak_info && strings.has_prefix(executable, "/app/") {
		return .Flatpak
	}
	root := strings.trim_right(appdir, "/")
	if appimage != "" &&
	   root != "" &&
	   strings.has_prefix(executable, root) &&
	   strings.has_prefix(executable[len(root):], "/") {
		return .AppImage
	}
	return .None
}

Linux_Package_Current :: proc() -> Linux_Package_Kind {
	when ODIN_OS == .Linux && !#config(KINE_ANDROID, false) {
		executable, err := os.get_executable_path(context.temp_allocator)
		if err != nil {return .None}
		return Linux_Package_Classify(
			executable,
			os.get_env("APPIMAGE", context.temp_allocator),
			os.get_env("APPDIR", context.temp_allocator),
			os.get_env("FLATPAK_ID", context.temp_allocator),
			os.exists("/.flatpak-info"),
		)
	} else {
		return .None
	}
}

Engine_Launch_Path :: proc(allocator := context.allocator) -> (string, os.Error) {
	if Linux_Package_Current() == .AppImage {
		return strings.clone(os.get_env("APPIMAGE", context.temp_allocator), allocator)
	}
	return os.get_executable_path(allocator)
}
