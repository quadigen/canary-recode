#include "kinemium_plugin.h"

#include <stdint.h>
#include <string.h>

#define FIXTURE_EXTENSION_ID "quadigen.native-loader-smoke"
#define FIXTURE_SETTING_KEY "smoke_enabled"

static Kinemium_Context *plugin_context;
static double update_count;

static bool fixture_setting_is(const char *expected) {
    char value[32] = {0};
    uint64_t required_size = 0;
    if (!plugin_context) return false;
    if (!Kinemium_GetNativePluginSettingJSON(
            plugin_context,
            FIXTURE_EXTENSION_ID,
            FIXTURE_SETTING_KEY,
            value,
            sizeof(value),
            &required_size)) {
        return false;
    }
    return strcmp(value, expected) == 0;
}

static bool fixture_start(Kinemium_Context *context) {
    if (!context || Kinemium_GetABIMajor() != KINEMIUM_PLUGIN_ABI_MAJOR) {
        return false;
    }

    plugin_context = context;
    update_count = 0.0;

    return Kinemium_SetGlobalNumber(context, "native_plugin_start_count", 1.0) &&
           Kinemium_SetGlobalNumber(context, "native_plugin_update_count", 0.0) &&
           Kinemium_SetGlobalNumber(context, "native_plugin_stop_count", 0.0) &&
           Kinemium_SetGlobalNumber(context, "native_plugin_setting_update_success", 0.0) &&
           Kinemium_SetGlobalNumber(context, "native_plugin_setting_stop_success", 0.0);
}

static void fixture_update(double delta_seconds) {
    (void)delta_seconds;
    if (!plugin_context) return;

    update_count += 1.0;
    (void)Kinemium_SetGlobalNumber(
        plugin_context, "native_plugin_update_count", update_count);

    char setting[32] = {0};
    uint64_t required_size = 0;
    bool setting_ok = Kinemium_GetNativePluginSettingJSON(
        plugin_context,
        FIXTURE_EXTENSION_ID,
        FIXTURE_SETTING_KEY,
        setting,
        sizeof(setting),
        &required_size);
    if (setting_ok && (strcmp(setting, "true") == 0 || strcmp(setting, "false") == 0)) {
        setting_ok = Kinemium_SetNativePluginSettingJSON(
            plugin_context, FIXTURE_EXTENSION_ID, FIXTURE_SETTING_KEY, "false");
    } else {
        setting_ok = false;
    }
    if (setting_ok) {
        setting_ok = fixture_setting_is("false");
    }

    (void)Kinemium_SetGlobalNumber(
        plugin_context,
        "native_plugin_setting_update_success",
        setting_ok ? 1.0 : 0.0);
}

static void fixture_stop(void) {
    if (!plugin_context) return;

    bool setting_ok = fixture_setting_is("false");
    (void)Kinemium_SetGlobalNumber(plugin_context, "native_plugin_stop_count", 1.0);
    (void)Kinemium_SetGlobalNumber(
        plugin_context,
        "native_plugin_setting_stop_success",
        setting_ok ? 1.0 : 0.0);
    plugin_context = NULL;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL
Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc),
        KINEMIUM_PLUGIN_ABI_MAJOR,
        KINEMIUM_PLUGIN_ABI_MINOR,
        "Native Loader Smoke Fixture",
        fixture_start,
        fixture_update,
        fixture_stop,
    };
    return &descriptor;
}
