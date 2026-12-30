#include "kine_memory_files.h"

#include <assimp/IOSystem.hpp>
#include <assimp/MemoryIOWrapper.h>

#include <algorithm>
#include <cstring>
#include <filesystem>
#include <string>
#include <unordered_map>

namespace kine_memory_files {

static std::unordered_map<std::string, std::span<const uint8_t>> files;

static std::string normalized(std::string path) {
	std::replace(path.begin(), path.end(), '\\', '/');
	return std::filesystem::path(path).lexically_normal().generic_string();
}

std::span<const uint8_t> find(const char *path) {
	if (files.empty() || !path)
		return {};
	const auto entry = files.find(normalized(path));
	return entry == files.end() ? std::span<const uint8_t>{} : entry->second;
}

class MemorySystem final : public Assimp::IOSystem {
public:
	bool Exists(const char *path) const override { return !find(path).empty(); }
	char getOsSeparator() const override { return '/'; }
	Assimp::IOStream *Open(const char *path, const char *mode) override {
		const auto file = find(path);
		if (file.empty() || (mode && std::strchr(mode, 'w')))
			return nullptr;
		return new Assimp::MemoryIOStream(file.data(), file.size(), false);
	}
	void Close(Assimp::IOStream *stream) override { delete stream; }
};

Assimp::IOSystem *createIOSystem() { return new MemorySystem(); }

}

extern "C" void Kine_Memory_File_Put(const char *path, const void *data, size_t size) {
	if (path && data)
		kine_memory_files::files[kine_memory_files::normalized(path)] = {static_cast<const uint8_t *>(data), size};
}
