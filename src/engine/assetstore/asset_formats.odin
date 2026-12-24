package assetstore

Is_Texture_Extension :: proc(extension: string) -> bool {
	switch extension {
	case "png", "jpg", "jpeg", "bmp", "gif", "webp", "tga", "ico", "dds", "ktx", "ktx2":
		return true
	case "exr", "hdr", "qoi", "psd", "ppm", "pgm", "pnm":
		return true
	}
	return false
}

Is_Mesh_Extension :: proc(extension: string) -> bool {
	switch extension {
	case "glb", "gltf", "fbx", "obj", "dae", "blend", "3mf", "ply", "stl", "3ds", "x", "x3d":
		return true
	case "lwo", "ase", "ac", "amf", "b3d", "cob", "dxf", "nff", "off", "ogex":
		return true
	case "md2", "md3", "md5mesh", "mdl", "smd", "ms3d", "iqm":
		return true
	}
	return false
}
