#ifndef KINEMIUM_PLUGIN_H
#define KINEMIUM_PLUGIN_H

#include "kinemium.h"

#if defined(_WIN32)
#  define KINEMIUM_PLUGIN_CALL __cdecl
#  define KINEMIUM_PLUGIN_EXPORT __declspec(dllexport)
#else
#  define KINEMIUM_PLUGIN_CALL
#  define KINEMIUM_PLUGIN_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define KINEMIUM_PLUGIN_ABI_MAJOR 1u
#define KINEMIUM_PLUGIN_ABI_MINOR 0u

typedef struct Kinemium_PluginDesc {
    uint32_t size;
    uint32_t abi_major;
    uint32_t abi_minor;
    const char *name;
    bool (KINEMIUM_PLUGIN_CALL *start)(Kinemium_Context *context);
    void (KINEMIUM_PLUGIN_CALL *update)(double delta_seconds);
    void (KINEMIUM_PLUGIN_CALL *stop)(void);
} Kinemium_PluginDesc;

/*
 * Return a static descriptor that remains valid until the library is unloaded.
 * start receives Kinemium's live native context. update is called once per engine
 * update while the plugin is loaded. stop is called before unload.
 *
 * Callbacks execute synchronously on the engine thread. Do not unload/re-enter the
 * NativePluginLoader from a callback. Native modules execute in-process and are
 * trusted code; Luau security capabilities do not sandbox native code.
 */
KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL
Kinemium_PluginEntry(void);

#ifdef __cplusplus
}
#endif

#endif
