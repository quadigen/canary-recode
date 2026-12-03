#include "kinemium_plugin.h"

#include <stddef.h>

static Kinemium_Context *plugin_context;
static double update_count;

static bool plugin_start(Kinemium_Context *context) {
    if (context == NULL) {
        return false;
    }

    plugin_context = context;
    update_count = 0.0;

    (void)Kinemium_Log(
        plugin_context,
        KINEMIUM_LOG_INFO,
        "Hello Kinemium Extension started"
    );
    return true;
}

static void plugin_update(double delta_seconds) {
    (void)delta_seconds;

    if (plugin_context == NULL) {
        return;
    }

    update_count += 1.0;
}

static void plugin_stop(void) {
    if (plugin_context != NULL) {
        (void)Kinemium_Log(
            plugin_context,
            KINEMIUM_LOG_INFO,
            "Hello Kinemium Extension stopped"
        );
    }

    plugin_context = NULL;
    update_count = 0.0;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *
KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc),
        KINEMIUM_PLUGIN_ABI_MAJOR,
        KINEMIUM_PLUGIN_ABI_MINOR,
        "HelloKinemiumExtension",
        plugin_start,
        plugin_update,
        plugin_stop
    };

    return &descriptor;
}
