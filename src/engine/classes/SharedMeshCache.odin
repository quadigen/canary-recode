package classes

import kineffi "../bindings"
import "core:strings"
import "core:sync"


Shared_Mesh_Cache_Key :: struct {
	ctx:      ^kineffi.KineFilamentContext,
	source:   string,
	index:    u32,
	revision: u64,
	embedded: bool,
}

Shared_Mesh_Cache_Entry :: struct {
	key:        Shared_Mesh_Cache_Key,
	mesh:       ^kineffi.KineFilamentMesh,
	references: int,
}

shared_mesh_cache_mutex: sync.Mutex
shared_mesh_cache: map[Shared_Mesh_Cache_Key]^Shared_Mesh_Cache_Entry
shared_mesh_by_handle: map[^kineffi.KineFilamentMesh]^Shared_Mesh_Cache_Entry

Shared_Mesh_Can_Share :: proc(mesh: ^kineffi.KineFilamentMesh) -> bool {
	return(
		mesh != nil &&
		kineffi.Kine_Filament_GetMeshBoneCount(mesh) == 0 &&
		kineffi.Kine_Filament_GetMeshAnimationCount(mesh) == 0 \
	)
}


Shared_Mesh_Acquire :: proc(
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	index: u32,
	revision: u64,
	embedded: bool,
) -> ^kineffi.KineFilamentMesh {
	if ctx == nil || source == "" {return nil}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	defer sync.mutex_unlock(&shared_mesh_cache_mutex)
	if entry, found :=
		   shared_mesh_cache[Shared_Mesh_Cache_Key{ctx, source, index, revision, embedded}];
	   found {
		entry.references += 1
		return entry.mesh
	}
	return nil
}


Shared_Mesh_Register :: proc(
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	index: u32,
	revision: u64,
	embedded: bool,
	loaded: ^kineffi.KineFilamentMesh,
) -> ^kineffi.KineFilamentMesh {
	if loaded == nil || ctx == nil || source == "" {return loaded}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	key := Shared_Mesh_Cache_Key{ctx, source, index, revision, embedded}
	if existing, found := shared_mesh_cache[key]; found {
		existing.references += 1
		sync.mutex_unlock(&shared_mesh_cache_mutex)
		if existing.mesh != loaded {kineffi.Kine_Filament_DestroyMesh(ctx, loaded)}
		return existing.mesh
	}
	entry := new(Shared_Mesh_Cache_Entry)
	entry.key = {ctx, strings.clone(source), index, revision, embedded}
	entry.mesh = loaded
	entry.references = 1
	if shared_mesh_cache == nil {
		shared_mesh_cache = make(map[Shared_Mesh_Cache_Key]^Shared_Mesh_Cache_Entry)
		shared_mesh_by_handle = make(map[^kineffi.KineFilamentMesh]^Shared_Mesh_Cache_Entry)
	}
	shared_mesh_cache[entry.key] = entry
	shared_mesh_by_handle[loaded] = entry
	sync.mutex_unlock(&shared_mesh_cache_mutex)
	return loaded
}


Shared_Mesh_Release :: proc(
	ctx: ^kineffi.KineFilamentContext,
	mesh: ^kineffi.KineFilamentMesh,
	destroy_native: bool = true,
) -> bool {
	if ctx == nil || mesh == nil {return false}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	entry, found := shared_mesh_by_handle[mesh]
	if !found || entry.key.ctx != ctx {
		sync.mutex_unlock(&shared_mesh_cache_mutex)
		return false
	}
	assert(entry.references > 0)
	entry.references -= 1
	if entry.references != 0 {
		sync.mutex_unlock(&shared_mesh_cache_mutex)
		return true
	}
	delete_key(&shared_mesh_cache, entry.key)
	delete_key(&shared_mesh_by_handle, mesh)
	if len(shared_mesh_cache) == 0 {
		delete(shared_mesh_cache)
		delete(shared_mesh_by_handle)
		shared_mesh_cache = nil
		shared_mesh_by_handle = nil
	}
	sync.mutex_unlock(&shared_mesh_cache_mutex)

	if destroy_native {kineffi.Kine_Filament_DestroyMesh(ctx, mesh)}
	delete(entry.key.source)
	free(entry)
	return true
}

Shared_Mesh_Destroy :: proc(ctx: ^kineffi.KineFilamentContext, mesh: ^kineffi.KineFilamentMesh) {
	if ctx == nil || mesh == nil {return}
	if !Shared_Mesh_Release(ctx, mesh) {kineffi.Kine_Filament_DestroyMesh(ctx, mesh)}
}

Shared_Mesh_Bundle_Key :: struct {
	ctx:      ^kineffi.KineFilamentContext,
	source:   string,
	revision: u64,
	embedded: bool,
}

Shared_Mesh_Bundle_Entry :: struct {
	key:    Shared_Mesh_Bundle_Key,
	bundle: ^kineffi.KineFilamentMeshBundle,
}

SHARED_MESH_BUNDLE_LIMIT :: 4

shared_mesh_bundles: map[Shared_Mesh_Bundle_Key]^Shared_Mesh_Bundle_Entry
shared_mesh_bundle_order: [dynamic]Shared_Mesh_Bundle_Key

shared_mesh_bundle_remove_locked :: proc(
	key: Shared_Mesh_Bundle_Key,
) -> ^Shared_Mesh_Bundle_Entry {
	entry, found := shared_mesh_bundles[key]
	if !found {return nil}
	delete_key(&shared_mesh_bundles, key)
	for i in 0 ..< len(shared_mesh_bundle_order) {
		if shared_mesh_bundle_order[i] == key {
			ordered_remove(&shared_mesh_bundle_order, i)
			break
		}
	}
	if len(shared_mesh_bundles) == 0 {
		delete(shared_mesh_bundles)
		shared_mesh_bundles = nil
		delete(shared_mesh_bundle_order)
		shared_mesh_bundle_order = nil
	}
	return entry
}

shared_mesh_bundle_destroy_entry :: proc(entry: ^Shared_Mesh_Bundle_Entry) {
	if entry == nil {return}
	kineffi.Kine_Filament_DestroyMeshBundle(entry.key.ctx, entry.bundle)
	delete(entry.key.source)
	free(entry)
}

Shared_Mesh_Bundle_Acquire :: proc(
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	revision: u64,
	embedded: bool,
) -> ^kineffi.KineFilamentMeshBundle {
	if ctx == nil || source == "" {return nil}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	defer sync.mutex_unlock(&shared_mesh_cache_mutex)
	if entry, found :=
		   shared_mesh_bundles[Shared_Mesh_Bundle_Key{ctx, source, revision, embedded}]; found {
		return entry.bundle
	}
	return nil
}

Shared_Mesh_Bundle_Store :: proc(
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	revision: u64,
	embedded: bool,
	bundle: ^kineffi.KineFilamentMeshBundle,
) {
	if ctx == nil || source == "" || bundle == nil {return}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	key := Shared_Mesh_Bundle_Key{ctx, source, revision, embedded}
	if _, found := shared_mesh_bundles[key]; found {
		sync.mutex_unlock(&shared_mesh_cache_mutex)
		kineffi.Kine_Filament_DestroyMeshBundle(ctx, bundle)
		return
	}
	entry := new(Shared_Mesh_Bundle_Entry)
	entry.key = {ctx, strings.clone(source), revision, embedded}
	entry.bundle = bundle
	if shared_mesh_bundles == nil {
		shared_mesh_bundles = make(map[Shared_Mesh_Bundle_Key]^Shared_Mesh_Bundle_Entry)
	}
	shared_mesh_bundles[entry.key] = entry
	append(&shared_mesh_bundle_order, entry.key)
	victims: [dynamic]^Shared_Mesh_Bundle_Entry
	for len(shared_mesh_bundle_order) > SHARED_MESH_BUNDLE_LIMIT {
		victim := shared_mesh_bundle_remove_locked(shared_mesh_bundle_order[0])
		if victim != nil {append(&victims, victim)}
	}
	sync.mutex_unlock(&shared_mesh_cache_mutex)
	for victim in victims {shared_mesh_bundle_destroy_entry(victim)}
	delete(victims)
}

Shared_Mesh_Bundle_Take :: proc(
	ctx: ^kineffi.KineFilamentContext,
	source: string,
	revision: u64,
	embedded: bool,
	index: u32,
) -> ^kineffi.KineFilamentMesh {
	if ctx == nil || source == "" || index == 0 {return nil}
	sync.mutex_lock(&shared_mesh_cache_mutex)
	key := Shared_Mesh_Bundle_Key{ctx, source, revision, embedded}
	entry, found := shared_mesh_bundles[key]
	if !found {
		sync.mutex_unlock(&shared_mesh_cache_mutex)
		return nil
	}
	mesh := kineffi.Kine_Filament_TakeMeshBundleMesh(ctx, entry.bundle, index)
	drained: ^Shared_Mesh_Bundle_Entry
	if kineffi.Kine_Filament_MeshBundleIsEmpty(entry.bundle) {
		drained = shared_mesh_bundle_remove_locked(key)
	}
	sync.mutex_unlock(&shared_mesh_cache_mutex)
	if drained != nil {shared_mesh_bundle_destroy_entry(drained)}
	return mesh
}

Shared_Mesh_Bundle_Cache_Count :: proc() -> int {
	sync.mutex_lock(&shared_mesh_cache_mutex)
	defer sync.mutex_unlock(&shared_mesh_cache_mutex)
	return len(shared_mesh_bundles)
}

Shared_Mesh_Cache_Entry_Count :: proc() -> int {
	sync.mutex_lock(&shared_mesh_cache_mutex)
	defer sync.mutex_unlock(&shared_mesh_cache_mutex)
	return len(shared_mesh_cache)
}

Shared_Mesh_Cache_References :: proc(mesh: ^kineffi.KineFilamentMesh) -> int {
	sync.mutex_lock(&shared_mesh_cache_mutex)
	defer sync.mutex_unlock(&shared_mesh_cache_mutex)
	if entry, found := shared_mesh_by_handle[mesh]; found {return entry.references}
	return 0
}
