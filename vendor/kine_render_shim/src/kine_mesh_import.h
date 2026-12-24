#pragma once

#include <cstddef>

struct aiScene;

namespace Assimp {
class Importer;
}

namespace kine_mesh {

const aiScene *readFile(Assimp::Importer &importer, const char *path, unsigned int flags);
const aiScene *readMemory(
	Assimp::Importer &importer, const void *data, size_t size, const char *hint, unsigned int flags);

}
