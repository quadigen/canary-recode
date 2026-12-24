#include "kinemium.h"
#include "kinemium_plugin.h"

#include <stddef.h>

typedef struct { double charge; } SmokeThing;

static Kinemium_Context *plugin_context;

static bool fixture_start(Kinemium_Context *context) {
    plugin_context = context;
    Kinemium_ClassDesc desc = Kinemium_Class("SmokeThing", "Instance", sizeof(SmokeThing));
    Kinemium_ClassProperty(&desc, "Charge", KINEMIUM_NUMBER, offsetof(SmokeThing, charge));
    return Kinemium_RegisterClass(context, &desc);
}

static void fixture_stop(void) {
    if (plugin_context) (void)Kinemium_UnregisterClass(plugin_context, "SmokeThing");
    plugin_context = NULL;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL
Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc),
        KINEMIUM_PLUGIN_ABI_MAJOR,
        KINEMIUM_PLUGIN_ABI_MINOR,
        "smoke-thing",
        fixture_start,
        NULL,
        fixture_stop,
    };
    return &descriptor;
}
