#include "kinemium_runtime_symbols.h"

#if defined(_WIN32)

#include <stdio.h>
#include <stdlib.h>

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) void *__stdcall GetModuleHandleA(const char *name);
__declspec(dllimport) void *__stdcall GetProcAddress(void *module, const char *name);
__declspec(dllimport) void __stdcall OutputDebugStringA(const char *text);

static void kinemium_plugin_missing(const char *name) {
    char text[256];
    snprintf(text, sizeof(text),
             "Kinemium plugin: this program does not provide %s\n", name);
    OutputDebugStringA(text);
    fputs(text, stderr);
    fflush(stderr);
    abort();
}

#define KINEMIUM_PLUGIN_IMPORT(return_type, name, arguments) \
    static void kinemium_missing_##name(void) { kinemium_plugin_missing("Kinemium_" #name); } \
    void *__imp_Kinemium_##name = (void *)kinemium_missing_##name;
KINEMIUM_RUNTIME_SYMBOLS(KINEMIUM_PLUGIN_IMPORT)
#undef KINEMIUM_PLUGIN_IMPORT

static void *kinemium_plugin_find_host(void) {
    static const char *const names[] = {NULL, "kinemium.dll", "libkinemium.dll"};
    for (size_t index = 0; index < sizeof(names) / sizeof(names[0]); ++index) {
        void *module = GetModuleHandleA(names[index]);
        if (module && GetProcAddress(module, "Kinemium_GetABIVersion")) return module;
    }
    return NULL;
}

static void __cdecl kinemium_plugin_bind(void) {
    void *host = kinemium_plugin_find_host();
    void *address;
    if (!host) return;
#define KINEMIUM_PLUGIN_BIND(return_type, name, arguments) \
    address = GetProcAddress(host, "Kinemium_" #name); \
    if (address) __imp_Kinemium_##name = address;
    KINEMIUM_RUNTIME_SYMBOLS(KINEMIUM_PLUGIN_BIND)
#undef KINEMIUM_PLUGIN_BIND
}

#if defined(_MSC_VER)
#pragma section(".CRT$XCT", read)
extern __declspec(allocate(".CRT$XCT")) void(__cdecl *const kinemium_plugin_binder)(void);
__declspec(allocate(".CRT$XCT")) void(__cdecl *const kinemium_plugin_binder)(void) = kinemium_plugin_bind;
#pragma comment(linker, "/include:kinemium_plugin_binder")
#else
__attribute__((constructor(101))) static void kinemium_plugin_construct(void) {
    kinemium_plugin_bind();
}
#endif

#ifdef __cplusplus
}
#endif

#else

typedef int kinemium_plugin_host_is_windows_only;

#endif
