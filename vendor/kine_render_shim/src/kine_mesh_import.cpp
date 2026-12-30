#include "kine_mesh_import.h"

#include <assimp/Importer.hpp>
#include <assimp/scene.h>

#ifdef __EMSCRIPTEN__
#include "kine_memory_files.h"
#endif

#include <cstdio>
#include <exception>

namespace kine_mesh {

static bool hasValidIndices(const aiMesh &mesh) {
	for (unsigned int face = 0; face < mesh.mNumFaces; ++face) {
		const aiFace &entry = mesh.mFaces[face];
		if (entry.mNumIndices > 0 && !entry.mIndices)
			return false;
		for (unsigned int corner = 0; corner < entry.mNumIndices; ++corner)
			if (entry.mIndices[corner] >= mesh.mNumVertices)
				return false;
	}
	for (unsigned int bone = 0; bone < mesh.mNumBones; ++bone)
		for (unsigned int weight = 0; weight < mesh.mBones[bone]->mNumWeights; ++weight)
			if (mesh.mBones[bone]->mWeights[weight].mVertexId >= mesh.mNumVertices)
				return false;
	return true;
}

template <typename Read>
static const aiScene *readChecked(Assimp::Importer &importer, unsigned int flags, Read read) {
	try {
		const aiScene *scene = read();
		for (unsigned int index = 0; scene && index < scene->mNumMeshes; ++index) {
			if (!hasValidIndices(*scene->mMeshes[index])) {
				fprintf(stderr, "[Kine] mesh file is damaged: it refers to vertices that do not exist\n");
				importer.FreeScene();
				return nullptr;
			}
		}
		return scene ? importer.ApplyPostProcessing(flags) : nullptr;
	} catch (const std::exception &error) {
		fprintf(stderr, "[Kine] mesh import failed: %s\n", error.what());
		return nullptr;
	}
}

const aiScene *readFile(Assimp::Importer &importer, const char *path, unsigned int flags) {
#ifdef __EMSCRIPTEN__
	if (!kine_memory_files::find(path).empty())
		importer.SetIOHandler(kine_memory_files::createIOSystem());
#endif
	return readChecked(importer, flags, [&] { return importer.ReadFile(path, 0); });
}

const aiScene *readMemory(
	Assimp::Importer &importer, const void *data, size_t size, const char *hint, unsigned int flags) {
	return readChecked(
		importer, flags, [&] { return importer.ReadFileFromMemory(data, size, 0, hint ? hint : ""); });
}

}
