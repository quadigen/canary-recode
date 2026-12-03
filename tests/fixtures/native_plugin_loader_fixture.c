#include "kinemium_plugin.h"
#include <stddef.h>

static Kinemium_Context *plugin_context;

static bool KINEMIUM_PLUGIN_CALL plugin_start(Kinemium_Context *context) {
    if (context == NULL || Kinemium_GetABIVersion() != KINEMIUM_ABI_MAJOR) return false;
    plugin_context = context;
    return Kinemium_SetGlobalNumber(context, "native_plugin_start_count", 1.0);
}

static void KINEMIUM_PLUGIN_CALL plugin_update(double delta_seconds) {
    (void)delta_seconds;
    if (plugin_context == NULL) return;
    double count = 0.0;
    if (Kinemium_GetGlobalNumber(plugin_context, "native_plugin_update_count", &count)) {
        Kinemium_SetGlobalNumber(plugin_context, "native_plugin_update_count", count + 1.0);
    } else {
        Kinemium_SetGlobalNumber(plugin_context, "native_plugin_update_count", 1.0);
    }
}

static void KINEMIUM_PLUGIN_CALL plugin_stop(void) {
    if (plugin_context != NULL) {
        Kinemium_SetGlobalNumber(plugin_context, "native_plugin_stop_count", 1.0);
    }
    plugin_context = NULL;
}

static const Kinemium_PluginDesc descriptor = {
    .size = sizeof(Kinemium_PluginDesc),
    .abi_major = KINEMIUM_PLUGIN_ABI_MAJOR,
    .abi_minor = KINEMIUM_PLUGIN_ABI_MINOR,
    .name = "native-loader-smoke",
    .start = plugin_start,
    .update = plugin_update,
    .stop = plugin_stop,
};

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL
Kinemium_PluginEntry(void) {
    return &descriptor;
}
