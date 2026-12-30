#include "kinemium_plugin.h"
#include "kinemium_language.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
typedef wchar_t host_char;
#define HOST_TEXT(value) L##value
#define HOST_CALL __cdecl
#define HOST_LIBRARY "hostfxr.dll"
#else
#include <dlfcn.h>
typedef char host_char;
#define HOST_TEXT(value) value
#define HOST_CALL
#ifdef __APPLE__
#define HOST_LIBRARY "libhostfxr.dylib"
#else
#define HOST_LIBRARY "libhostfxr.so"
#endif
#endif

#if defined(__aarch64__) || defined(_M_ARM64)
#define HOST_ARCH "arm64"
#else
#define HOST_ARCH "x64"
#endif
#if defined(_WIN32)
#define HOST_ROOT "dotnet/win-" HOST_ARCH
#elif defined(__APPLE__)
#define HOST_ROOT "dotnet/osx-" HOST_ARCH
#else
#define HOST_ROOT "dotnet/linux-" HOST_ARCH
#endif

#define PATH_CAPACITY 4096
#define HOST_LOAD_ASSEMBLY 5
#define UNMANAGED_CALLERS_ONLY ((const host_char *)-1)

typedef struct host_parameters {
    size_t size;
    const host_char *host_path;
    const host_char *dotnet_root;
} host_parameters;

typedef int(HOST_CALL *host_initialize)(const host_char *config, const host_parameters *parameters, void **handle);
typedef int(HOST_CALL *host_get_delegate)(void *handle, int kind, void **result);
typedef int(HOST_CALL *host_close)(void *handle);
#ifdef _WIN32
typedef int(__stdcall *host_load)(
#else
typedef int (*host_load)(
#endif
    const host_char *assembly, const host_char *type, const host_char *method,
    const host_char *delegate_type, void *reserved, void **result);

typedef unsigned char (*language_start)(Kinemium_Context *context, const char *files);
typedef void (*language_stop)(void);

static language_stop stop_language;

static bool to_host(const char *text, host_char *output)
{
#ifdef _WIN32
    return MultiByteToWideChar(CP_UTF8, 0, text, -1, output, PATH_CAPACITY) > 0;
#else
    size_t length = strlen(text);
    if (length >= PATH_CAPACITY) return false;
    memcpy(output, text, length + 1);
    return true;
#endif
}

static bool join(char *output, const char *folder, const char *name)
{
    int written = snprintf(output, PATH_CAPACITY, "%s/%s", folder, name);
    return written > 0 && written < PATH_CAPACITY;
}

static void *open_library(const char *path)
{
#ifdef _WIN32
    host_char wide[PATH_CAPACITY];
    if (!to_host(path, wide)) return NULL;
    for (wchar_t *at = wide; *at; at++) if (*at == L'/') *at = L'\\';
    return (void *)LoadLibraryExW(wide, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
#else
    return dlopen(path, RTLD_NOW | RTLD_LOCAL);
#endif
}

static void *find_symbol(void *library, const char *name)
{
#ifdef _WIN32
    return (void *)GetProcAddress((HMODULE)library, name);
#else
    return dlsym(library, name);
#endif
}

static bool fail(const char *message, int code)
{
    fprintf(stderr, "C# extension: %s (0x%08x)\n", message, (unsigned)code);
    return false;
}

static bool start_dotnet(Kinemium_Context *context, const char *files)
{
    char root[PATH_CAPACITY], library_path[PATH_CAPACITY], config[PATH_CAPACITY], assembly[PATH_CAPACITY];
    if (!join(root, files, HOST_ROOT) || !join(library_path, files, HOST_ROOT "/" HOST_LIBRARY) ||
        !join(config, files, "managed/Kinemium.Host.runtimeconfig.json") ||
        !join(assembly, files, "managed/Kinemium.Host.dll")) {
        return fail("the folder path is too long", 0);
    }
    void *library = open_library(library_path);
    if (!library) return fail("the .NET runtime could not be opened", 0);
    host_initialize initialize = (host_initialize)find_symbol(library, "hostfxr_initialize_for_runtime_config");
    host_get_delegate get_delegate = (host_get_delegate)find_symbol(library, "hostfxr_get_runtime_delegate");
    host_close close = (host_close)find_symbol(library, "hostfxr_close");
    if (!initialize || !get_delegate || !close) return fail("the .NET runtime is incomplete", 0);

    static host_char wide_root[PATH_CAPACITY], wide_config[PATH_CAPACITY], wide_assembly[PATH_CAPACITY];
    if (!to_host(root, wide_root) || !to_host(config, wide_config) || !to_host(assembly, wide_assembly)) {
        return fail("the folder path can't be used", 0);
    }
    host_parameters parameters = { sizeof(parameters), wide_assembly, wide_root };
    void *handle = NULL;
    int code = initialize(wide_config, &parameters, &handle);
    if (code < 0 || code > 2 || !handle) {
        if (handle) close(handle);
        return fail("the .NET runtime did not start", code);
    }
    host_load load = NULL;
    code = get_delegate(handle, HOST_LOAD_ASSEMBLY, (void **)&load);
    close(handle);
    if (code != 0 || !load) return fail("the .NET runtime can't load assemblies", code);

    language_start start = NULL;
    const host_char *type = HOST_TEXT("KinemiumHost.Language, Kinemium.Host");
    code = load(wide_assembly, type, HOST_TEXT("Start"), UNMANAGED_CALLERS_ONLY, NULL, (void **)&start);
    if (code != 0 || !start) return fail("the language host is missing", code);
    code = load(wide_assembly, type, HOST_TEXT("Stop"), UNMANAGED_CALLERS_ONLY, NULL, (void **)&stop_language);
    if (code != 0 || !stop_language) return fail("the language host is incomplete", code);
    return start(context, files) != 0;
}

static bool KINEMIUM_PLUGIN_CALL plugin_start(Kinemium_Context *context)
{
    char files[PATH_CAPACITY];
    int64_t size = Kinemium_CopyExtensionFilesPath(context, files, sizeof(files));
    if (size <= 0 || size >= (int64_t)sizeof(files)) return fail("the extension's files are missing", 0);
    stop_language = NULL;
    return start_dotnet(context, files);
}

static void KINEMIUM_PLUGIN_CALL plugin_stop(void)
{
    if (stop_language) stop_language();
    stop_language = NULL;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void)
{
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc), KINEMIUM_PLUGIN_ABI_MAJOR, KINEMIUM_PLUGIN_ABI_MINOR,
        "CSharp", plugin_start, NULL, plugin_stop
    };
    return &descriptor;
}
