


package crash

import "core:fmt"
import "core:strings"

WATCHDOG_FLAG :: "--watchdog"
SENTRY_DSN :: #config(
	KINEMIUM_SENTRY_DSN,
	"https://079ef3da7df7dbbe97a42c5c5d919e64@o4512560261300224.ingest.us.sentry.io/4512560274669568",
)
SENTRY_DSN_ENV :: "KINEMIUM_SENTRY_DSN"


SENTRY_RELEASE :: #config(KINEMIUM_SENTRY_RELEASE, "")
DISABLE_ENV :: "KINEMIUM_DISABLE_CRASHPAD"
DATABASE_ENV :: "KINEMIUM_CRASHPAD_DATABASE"

Annotation :: struct {
	key, value: string,
}

Install_Options :: struct {
	release:     string,
	environment: string,
	tags:        []Annotation,
}


is_watchdog_invocation :: proc(args: []string) -> bool {
	return len(args) > 1 && args[1] == WATCHDOG_FLAG
}


sentry_minidump_url :: proc(
	dsn: string,
	allocator := context.allocator,
) -> (
	url: string,
	ok: bool,
) {
	value := strings.trim_space(dsn)
	scheme_end := strings.index(value, "://")
	if scheme_end <= 0 {return "", false}
	scheme := value[:scheme_end]
	if scheme != "https" && scheme != "http" {return "", false}
	rest := value[scheme_end + 3:]

	at := strings.index_byte(rest, '@')
	if at <= 0 {return "", false}
	key := rest[:at]
	if colon := strings.index_byte(key, ':'); colon >= 0 {key = key[:colon]}
	if key == "" {return "", false}
	rest = rest[at + 1:]

	slash := strings.index_byte(rest, '/')
	if slash <= 0 {return "", false}
	host := rest[:slash]
	path := strings.trim_right(rest[slash + 1:], "/")
	if query := strings.index_any(path, "?#"); query >= 0 {path = path[:query]}
	if path == "" {return "", false}

	project := path
	prefix := ""
	if last := strings.last_index_byte(path, '/'); last >= 0 {
		project = path[last + 1:]
		prefix = path[:last + 1]
	}
	if project == "" {return "", false}
	for c in project {
		if c < '0' || c > '9' {return "", false}
	}

	return strings.concatenate(
			{scheme, "://", host, "/", prefix, "api/", project, "/minidump/?sentry_key=", key},
			allocator,
		),
		true
}


gpu_vendor_name :: proc(vendor_id: u32) -> string {
	switch vendor_id {
	case 0x10DE:
		return "NVIDIA"
	case 0x1002, 0x1022:
		return "AMD"
	case 0x8086:
		return "Intel"
	case 0x106B:
		return "Apple"
	case 0x13B5:
		return "ARM"
	case 0x5143:
		return "Qualcomm"
	case 0x1010:
		return "Imagination"
	case 0x14E4:
		return "Broadcom"
	case 0x10005:
		return "Mesa"
	}
	return ""
}


format_vulkan_version :: proc(version: u32, allocator := context.temp_allocator) -> string {
	return fmt.aprintf(
		"%d.%d.%d",
		(version >> 22) & 0x7f,
		(version >> 12) & 0x3ff,
		version & 0xfff,
		allocator = allocator,
	)
}


format_driver_version :: proc(
	vendor_id, version: u32,
	windows := ODIN_OS == .Windows,
	allocator := context.temp_allocator,
) -> string {
	if vendor_id == 0x10DE {
		return fmt.aprintf(
			"%d.%d.%d.%d",
			(version >> 22) & 0x3ff,
			(version >> 14) & 0xff,
			(version >> 6) & 0xff,
			version & 0x3f,
			allocator = allocator,
		)
	}
	if vendor_id == 0x8086 && windows {
		return fmt.aprintf("%d.%d", version >> 14, version & 0x3fff, allocator = allocator)
	}
	return format_vulkan_version(version, allocator)
}


set_vulkan_details :: proc(
	api_version, vendor_id, driver_version: u32,
	driver_name, driver_info: string,
) {
	vulkan := format_vulkan_version(api_version)
	driver := format_driver_version(vendor_id, driver_version)
	set_annotation("sentry[tags][vulkan_version]", vulkan)
	set_annotation("sentry[contexts][gpu][vulkan_version]", vulkan)
	set_annotation("sentry[tags][gpu_driver]", driver)
	set_annotation("sentry[contexts][gpu][version]", driver)
	set_annotation("sentry[contexts][gpu][driver_name]", driver_name)
	set_annotation("sentry[contexts][gpu][driver_info]", driver_info)
}


set_swapchain :: proc(present_mode: string, requested_images: u32) {
	set_annotation("sentry[tags][present_mode]", present_mode)
	set_annotation("sentry[contexts][gpu][present_mode]", present_mode)
	set_annotation(
		"sentry[contexts][gpu][swapchain_images_requested]",
		fmt.tprintf("%d", requested_images),
	)
}


set_swapchain_image_count :: proc(images: u32) {
	count := fmt.tprintf("%d", images)
	set_annotation("sentry[tags][swapchain_images]", count)
	set_annotation("sentry[contexts][gpu][swapchain_images]", count)
}
