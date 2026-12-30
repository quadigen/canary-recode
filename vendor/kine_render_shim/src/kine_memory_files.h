#pragma once

#include <cstddef>
#include <cstdint>
#include <span>

namespace Assimp {
class IOSystem;
}

namespace kine_memory_files {

std::span<const uint8_t> find(const char *path);
Assimp::IOSystem *createIOSystem();

}

extern "C" void Kine_Memory_File_Put(const char *path, const void *data, size_t size);
