#pragma once

#include <initializer_list>

#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#endif

namespace kine_dynlib {

inline void *open_first(std::initializer_list<const char *> names) {
    for (const char *name : names) {
#ifdef _WIN32
        if (HMODULE module = LoadLibraryA(name))
            return reinterpret_cast<void *>(module);
#else
        if (void *module = dlopen(name, RTLD_NOW | RTLD_LOCAL))
            return module;
#endif
    }
    return nullptr;
}

inline void *symbol(void *module, const char *name) {
    if (!module)
        return nullptr;
#ifdef _WIN32
    return reinterpret_cast<void *>(GetProcAddress(reinterpret_cast<HMODULE>(module), name));
#else
    return dlsym(module, name);
#endif
}

template <typename T> bool bind(void *module, T &target, const char *name) {
    target = reinterpret_cast<T>(symbol(module, name));
    return target != nullptr;
}

}
