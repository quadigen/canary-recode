package main

// These declarations mirror the C ABI in include/kinemium_plugin.h.
// Kinemium calls every exported callback through a C function pointer.

KINEMIUM_PLUGIN_ABI_MAJOR :: u32(1)
KINEMIUM_PLUGIN_ABI_MINOR :: u32(0)

KINEMIUM_LOG_INFO :: i32(2)

Kinemium_Plugin_Desc :: struct {
    size:       u32,
    abi_major:  u32,
    abi_minor:  u32,
    name:       cstring,
    start:      proc "c" (ctx: rawptr) -> bool,
    update:     proc "c" (delta_seconds: f64),
    stop:       proc "c" (),
}

// FFI: this symbol is resolved from the Kinemium host process at load time.
foreign _ {
    @(link_name = "Kinemium_Log")
    kinemium_log :: proc "c" (
        ctx: rawptr,
        level: i32,
        message: cstring,
    ) -> bool ---
}

PLUGIN_NAME :: cstring("HelloOdinExtension")
START_MESSAGE :: cstring("Hello from the Odin native extension")
STOP_MESSAGE :: cstring("Odin native extension stopped")

plugin_context: rawptr

plugin_start :: proc "c" (ctx: rawptr) -> bool {
    if ctx == nil {
        return false
    }

    plugin_context = ctx
    _ = kinemium_log(plugin_context, KINEMIUM_LOG_INFO, START_MESSAGE)
    return true
}

plugin_update :: proc "c" (delta_seconds: f64) {
    // Runs synchronously on Kinemium's engine thread. Keep this callback short.
    _ = delta_seconds
}

plugin_stop :: proc "c" () {
    if plugin_context != nil {
        _ = kinemium_log(plugin_context, KINEMIUM_LOG_INFO, STOP_MESSAGE)
    }

    plugin_context = nil
}

PLUGIN_DESCRIPTOR: Kinemium_Plugin_Desc = {
    size      = u32(size_of(Kinemium_Plugin_Desc)),
    abi_major = KINEMIUM_PLUGIN_ABI_MAJOR,
    abi_minor = KINEMIUM_PLUGIN_ABI_MINOR,
    name      = PLUGIN_NAME,
    start     = plugin_start,
    update    = plugin_update,
    stop      = plugin_stop,
}

// The symbol name must match the native loader's expected entry point.
@(export)
Kinemium_PluginEntry :: proc "c" () -> ^Kinemium_Plugin_Desc {
    return &PLUGIN_DESCRIPTOR
}
