package classes

import assetstore "../assetstore"
import "core:strings"
import "core:sync"
import "core:time"

MESH_WATCH_INTERVAL :: 400 * time.Millisecond

Mesh_Watch_Entry :: struct {
	revision: u64,
	pending:  u64,
}

mesh_watch_mutex: sync.Mutex
mesh_watch_entries: map[string]Mesh_Watch_Entry
mesh_watch_epoch: u64 = 1
mesh_watch_last_poll: time.Tick
native_mesh_serial: u64

Next_Native_Mesh_Serial :: proc() -> u64 {
	return sync.atomic_add(&native_mesh_serial, 1) + 1
}

Mesh_Watch_Epoch :: #force_inline proc() -> u64 {
	return sync.atomic_load(&mesh_watch_epoch)
}

mesh_watch_file_revision :: proc(source: string) -> u64 {
	if _, embedded := assetstore.Resolve_Bytes(source); embedded {return 0}
	path := assetstore.Resolve_Path(source)
	defer delete(path)
	if path == "" {return 0}
	return Mesh_File_Revision(path)
}

Mesh_Watch_Revision :: proc(source: string) -> u64 {
	when ODIN_OS == .JS {
		return 0
	} else {
		if source == "" || assetstore.Is_Uri(source) {return 0}
		sync.mutex_lock(&mesh_watch_mutex)
		defer sync.mutex_unlock(&mesh_watch_mutex)
		if entry, found := mesh_watch_entries[source]; found {return entry.revision}
		revision := mesh_watch_file_revision(source)
		mesh_watch_entries[strings.clone(source)] = Mesh_Watch_Entry {
			revision = revision,
		}
		return revision
	}
}

Mesh_Watch_Poll :: proc(force := false) -> bool {
	when ODIN_OS == .JS {
		return false
	} else {
		if !force && time.tick_since(mesh_watch_last_poll) < MESH_WATCH_INTERVAL {return false}
		mesh_watch_last_poll = time.tick_now()
		changed := false
		sync.mutex_lock(&mesh_watch_mutex)
		for source, &entry in mesh_watch_entries {
			current := mesh_watch_file_revision(source)
			if current == 0 || current == entry.revision {
				entry.pending = 0
			} else if current != entry.pending {
				entry.pending = current
			} else {
				entry.revision = current
				entry.pending = 0
				changed = true
			}
		}
		sync.mutex_unlock(&mesh_watch_mutex)
		if changed {
			sync.atomic_add(&mesh_watch_epoch, 1)
			Hierarchy_Touched()
		}
		return changed
	}
}
