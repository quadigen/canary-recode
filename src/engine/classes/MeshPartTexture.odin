package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import image "../imagecodec"
import "core:strings"
import "core:sync"

Shared_Texture_Key :: struct {
	ctx:      ^kineffi.KineFilamentContext,
	source:   string,
	revision: u64,
}

Shared_Texture_Entry :: struct {
	key:        Shared_Texture_Key,
	texture:    ^kineffi.KineFilamentTex,
	references: int,
}

shared_texture_mutex: sync.Mutex
shared_textures: map[Shared_Texture_Key]^Shared_Texture_Entry
shared_texture_by_handle: map[^kineffi.KineFilamentTex]^Shared_Texture_Entry

Shared_Texture_Acquire :: proc(
	ctx: ^kineffi.KineFilamentContext,
	uri, subject: string,
) -> (
	texture: ^kineffi.KineFilamentTex,
	missing: bool,
) {
	if ctx == nil || uri == "" {return nil, false}

	data, embedded := Texture_Resolve_Bytes(uri)
	source := uri
	path: string
	defer delete(path)
	revision: u64
	if !embedded {
		path = assetstore.Resolve_Path(uri)
		if path == "" {
			assetstore.Report_Missing_Asset(uri, subject)
			return nil, true
		}
		source = path
		revision = Mesh_File_Revision(path)
	} else if id, stored := assetstore.resolve_embedded_id(uri); stored {
		source = id
	}

	sync.mutex_lock(&shared_texture_mutex)
	defer sync.mutex_unlock(&shared_texture_mutex)
	if entry, found := shared_textures[Shared_Texture_Key{ctx, source, revision}]; found {
		entry.references += 1
		return entry.texture, false
	}

	width, height, channels: i32
	pixels: [^]u8
	if embedded {
		if len(data) == 0 {return nil, false}
		pixels = image.load_from_memory(
			raw_data(data),
			i32(len(data)),
			&width,
			&height,
			&channels,
			4,
		)
	} else {
		c_path := strings.clone_to_cstring(path)
		defer delete(c_path)
		pixels = image.load(c_path, &width, &height, &channels, 4)
	}
	if pixels == nil {return nil, !embedded}
	defer image.image_free(pixels)
	if width <= 0 || height <= 0 {return nil, false}

	// The same upload as a texture inside a model file: sRGB, with mipmaps.
	texture = kineffi.Kine_Filament_CreatePbrTexFromPixels(
		ctx,
		width,
		height,
		width * 4,
		pixels,
		0,
		0,
		0,
		nil,
		0,
		0,
		0,
		nil,
		0,
		0,
		0,
		nil,
		0,
	)
	if texture == nil {return nil, false}

	entry := new(Shared_Texture_Entry)
	entry.key = {ctx, strings.clone(source), revision}
	entry.texture = texture
	entry.references = 1
	shared_textures[entry.key] = entry
	shared_texture_by_handle[texture] = entry
	return texture, false
}

Shared_Texture_Release :: proc(
	ctx: ^kineffi.KineFilamentContext,
	texture: ^kineffi.KineFilamentTex,
) {
	if ctx == nil || texture == nil {return}
	sync.mutex_lock(&shared_texture_mutex)
	defer sync.mutex_unlock(&shared_texture_mutex)
	entry, found := shared_texture_by_handle[texture]
	if !found || entry.key.ctx != ctx {return}
	entry.references -= 1
	if entry.references > 0 {return}
	delete_key(&shared_textures, entry.key)
	delete_key(&shared_texture_by_handle, texture)
	if len(shared_textures) == 0 {
		delete(shared_textures)
		delete(shared_texture_by_handle)
		shared_textures = nil
		shared_texture_by_handle = nil
	}
	kineffi.Kine_Filament_DestroyTex(ctx, texture)
	delete(entry.key.source)
	free(entry)
}

Shared_Texture_Count :: proc() -> int {
	sync.mutex_lock(&shared_texture_mutex)
	defer sync.mutex_unlock(&shared_texture_mutex)
	return len(shared_textures)
}

MeshPart_Release_Native_Texture :: proc(part: ^MeshPart) {
	if part == nil {return}
	if part.native_texture != nil {
		Shared_Texture_Release(part.native_texture_context, part.native_texture)
		// A new texture can get the old one's address, so the draw hash needs
		// something else that changes.
		part.native_mesh_serial = Next_Native_Mesh_Serial()
	}
	part.native_texture = nil
	part.native_texture_context = nil
	part.native_texture_missing = false
}

// MeshPart_Texture gives the texture that TextureId names, loading it the first
// time. It loads again when the file changes, and when a missing asset arrives.
MeshPart_Texture :: proc(
	part: ^MeshPart,
	ctx: ^kineffi.KineFilamentContext,
) -> ^kineffi.KineFilamentTex {
	if part == nil || ctx == nil || part.texture_id == "" {return nil}

	epoch := Mesh_Watch_Epoch()
	assets := assetstore.Count()
	if part.native_texture_context == ctx {
		waiting := part.native_texture_missing && part.native_texture_assets != assets
		if !waiting {
			if part.native_texture_epoch == epoch {return part.native_texture}
			if part.native_texture_revision == Mesh_Watch_Revision(part.texture_id) {
				part.native_texture_epoch = epoch
				return part.native_texture
			}
		}
	}

	revision := Mesh_Watch_Revision(part.texture_id)
	texture, missing := Shared_Texture_Acquire(ctx, part.texture_id, "MeshPart texture")
	MeshPart_Release_Native_Texture(part)
	part.native_texture = texture
	part.native_texture_context = ctx
	part.native_texture_epoch = epoch
	part.native_texture_revision = revision
	part.native_texture_assets = assets
	part.native_texture_missing = missing
	return texture
}

// MeshPart_Shows_Texture reports whether a built-in material draws the part's
// own texture. Glass, neon and water have no texture, and a SurfaceAppearance
// replaces it.
MeshPart_Shows_Texture :: proc(part: ^MeshPart, material_kind: i32) -> bool {
	switch material_kind {
	case kineffi.KINE_MAT_DEFAULT, kineffi.KINE_MAT_FADE, kineffi.KINE_MAT_FORCEFIELD:
		return part.texture_id != "" && SurfaceAppearance_Find(&part.object) == nil
	}
	return false
}
