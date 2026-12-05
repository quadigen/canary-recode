#+build !js
package native_api

import services "../services"
import odin_runtime "base:runtime"

native_plugin_settings_service :: proc(ctx: ^Context) -> ^services.NativePluginLoader {
    if ctx == nil || !ctx.active || ctx.services == nil {return nil}
    object := services.Ensure_Service(ctx.services, "NativePluginLoader")
    if object == nil || object.destroyed {return nil}
    return cast(^services.NativePluginLoader)object
}

// Get a declared setting as a JSON scalar. required_size receives the number
// of bytes excluding the trailing NUL. Pass output=nil/capacity=0 to query it.
@(export)
Kinemium_GetNativePluginSettingJSON :: proc "c" (
    ctx: ^Context,
    extension_id, key: cstring,
    output: [^]u8,
    capacity: u64,
    required_size: ^u64,
) -> bool {
    context = odin_runtime.default_context()
    if extension_id == nil || key == nil {return false}
    loader := native_plugin_settings_service(ctx)
    if loader == nil {return false}
    value, ok := services.NativePlugin_Get_Setting_JSON(
        loader,
        string(extension_id),
        string(key),
    )
    if !ok {return false}
    defer delete(value)
    if required_size != nil {required_size^ = u64(len(value))}
    if output == nil || capacity == 0 {return true}
    if capacity <= u64(len(value)) { 
        _ = sdk_copy_string(value, output, capacity)
        return false
    }
    _ = sdk_copy_string(value, output, capacity)
    return true
}

// Set a declared setting from a JSON scalar. The extension ID and key must
// match a loaded native plugin's manifest declaration.
@(export)
Kinemium_SetNativePluginSettingJSON :: proc "c" (
    ctx: ^Context,
    extension_id, key, json_value: cstring,
) -> bool {
    context = odin_runtime.default_context()
    if extension_id == nil || key == nil || json_value == nil {return false}
    loader := native_plugin_settings_service(ctx)
    if loader == nil {return false}
    return services.NativePlugin_Set_Setting_JSON(
        loader,
        string(extension_id),
        string(key),
        string(json_value),
    )
}
