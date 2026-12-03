#include "kinemium_plugin.h"

#include <stdio.h>

static Kinemium_Context *plugin_context;
static bool render_logged;
static double update_count;

static uint32_t meter_render(Kinemium_Context *context, Kinemium_Handle instance,
                             void *native_data, Kinemium_GuiCanvas *canvas) {
    (void)instance;
    (void)native_data;

    float width = 0.0f, height = 0.0f;
    if (!Kinemium_GuiGetSize(canvas, &width, &height)) return 0;

    if (!render_logged) {
        (void)Kinemium_SetGlobalString(
            context, "NativePluginExample_RenderStatus", "NativeMeter rendered");
        render_logged = true;
    }

    Kinemium_GuiDrawRoundRect(canvas, 0, 0, width, height, 10,
                              25, 31, 44, 255, 0);
    Kinemium_GuiDrawText(canvas, "NATIVE GUI PLUGIN", 14, 23, 13,
                         225, 233, 246, 255);
    Kinemium_GuiDrawRoundRect(canvas, 14, 38, width - 28, 12, 6,
                              48, 57, 74, 255, 0);
    Kinemium_GuiDrawRoundRect(canvas, 14, 38, (width - 28) * 0.72f, 12, 6,
                              83, 196, 145, 255, 0);
    Kinemium_GuiDrawText(canvas, "Loaded from extension.json", 14,
                         height - 10, 11, 160, 174, 194, 255);
    return KINEMIUM_GUI_RENDER_DYNAMIC;
}

static bool plugin_start(Kinemium_Context *context) {
    if (!context || Kinemium_GetABIMajor() != KINEMIUM_ABI_MAJOR) return false;

    plugin_context = context;
    render_logged = false;
    update_count = 0.0;
    (void)Kinemium_SetGlobalNumber(context, "native_plugin_start_count", 1.0);
    (void)Kinemium_SetGlobalNumber(context, "native_plugin_update_count", 0.0);
    (void)Kinemium_SetGlobalNumber(context, "native_plugin_stop_count", 0.0);

    Kinemium_ClassDesc meter = Kinemium_Class("NativeMeter", "GuiObject", 0);
    meter.on_render = meter_render;
    if (!Kinemium_RegisterClass(context, &meter)) {
        (void)Kinemium_SetGlobalString(
            context, "NativePluginExample_Status", "NativeMeter registration failed");
        plugin_context = NULL;
        return false;
    }

    const char *script =
        "local screen = Instance.new('ScreenGui')\n"
        "screen.Name = 'NativeGuiExtensionDemo'\n"
        "screen.Parent = game.CoreGui\n"
        "local meter = Instance.new('NativeMeter')\n"
        "meter.Name = 'NativeMeterFromMarketplace'\n"
        "meter.Position = UDim2.fromOffset(32, 32)\n"
        "meter.Size = UDim2.fromOffset(320, 96)\n"
        "meter.Parent = screen\n";

    if (!Kinemium_RunLuau(context, script)) {
        (void)Kinemium_UnregisterClass(context, "NativeMeter");
        (void)Kinemium_SetGlobalString(
            context, "NativePluginExample_Status", "Failed to create the demo UI");
        plugin_context = NULL;
        return false;
    }

    (void)Kinemium_SetGlobalString(
        context, "NativePluginExample_Status", "Native GUI plugin loaded");
    return true;
}

static void plugin_update(double delta_seconds) {
    (void)delta_seconds;
    if (!plugin_context) return;
    update_count += 1.0;
    (void)Kinemium_SetGlobalNumber(
        plugin_context, "native_plugin_update_count", update_count);
}

static void plugin_stop(void) {
    if (!plugin_context) return;

    /* Unregister before dlclose: the class descriptor owns callbacks in this module. */
    (void)Kinemium_UnregisterClass(plugin_context, "NativeMeter");
    (void)Kinemium_SetGlobalString(
        plugin_context, "NativePluginExample_Status", "Native GUI plugin unloaded");
    (void)Kinemium_SetGlobalNumber(plugin_context, "native_plugin_stop_count", 1.0);
    plugin_context = NULL;
    render_logged = false;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *
KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc),
        KINEMIUM_PLUGIN_ABI_MAJOR,
        KINEMIUM_PLUGIN_ABI_MINOR,
        "KinemiumNativeGuiExample",
        plugin_start,
        plugin_update,
        plugin_stop
    };
    return &descriptor;
}
