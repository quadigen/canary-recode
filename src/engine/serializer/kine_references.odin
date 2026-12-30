package serializer

import assetstore "../assetstore"
import classes "../classes"
import datatypes "../datatypes"
import vm "../vm"
import "core:bytes"
import "core:fmt"
import "core:strings"

EDITABLE_DATA_PROPERTY :: "EditableData"

Pending_Value_Kind :: enum u8 {
	None,
	Tree_Handle,
	Id_Handle,
	Editable,
}

Pending_Value :: struct {
	kind:          Pending_Value_Kind,
	object:        ^classes.Object,
	descriptor:    ^classes.Class_Descriptor,
	key:           string,
	attribute:     bool,
	index:         u32,
	target_id:     datatypes.UniqueId,
	uri:           string,
	editable_id:   u32,
	editable_kind: u8,
}

writer_tree_contains :: proc(w: ^Writer, object: ^classes.Object) -> bool {
	if w.root == nil || object == nil || object.destroyed {return false}
	for current := object; current != nil; current = current.parent {
		if current == w.root {return true}
		if !current.archivable {return false}
		parent := current.parent
		if w.root_is_container {
			for child in w.root.children {
				if child == current {parent = w.root; break}
			}
		}
		if parent == nil {return false}
		if w.exclude_child != nil && w.exclude_child(parent, current) {return false}
		if parent == w.root {return true}
	}
	return false
}

write_reference_index :: proc(w: ^Writer, target: ^classes.Object) {
	append(
		&w.instance_patches,
		Instance_Reference_Patch{len(w.data), target, w.version >= KINE_COMPACT_VERSION},
	)
	if w.version >= KINE_COMPACT_VERSION {
		append(&w.data, 0x80, 0x80, 0x80, 0x80, 0)
	} else {
		write_u32(w, 0)
	}
}

patch_reference_index :: proc(w: ^Writer, patch: Instance_Reference_Patch) {
	index := w.instance_indices[patch.target]
	if !patch.padded {
		patch_u32(w, patch.offset, index)
		return
	}
	for i in 0 ..< 4 {w.data[patch.offset + i] = u8(index >> (uint(i) * 7)) & 0x7f | 0x80}
	w.data[patch.offset + 4] = u8(index >> 28)
}

editable_asset_uri :: proc(w: ^Writer, object: ^classes.Object) -> (string, bool) {
	if uri, known := w.editable_uris[object]; known {return uri, uri != ""}
	source := ""
	if classes.Editable_Kind_Of(object) == classes.EDITABLE_KIND_IMAGE {
		source = embed_path(w, (cast(^classes.EditableImage)object).source, .Texture)
	}
	defer delete(source)
	data := classes.Editable_Data_Encode(object, u32(len(w.editable_uris)) + 1, source)
	uri := ""
	if data != nil && len(data) <= assetstore.MAX_ASSET_BYTES {
		base := assetstore.Content_Id(data)
		defer delete(base)
		id := strings.clone(base)
		for attempt := 1; attempt <= 8; attempt += 1 {
			existing, taken := writer_find_asset(w, id)
			if !taken || bytes.equal(existing.bytes, data) {break}
			delete(id)
			id = assetstore.candidate_id(base, attempt)
		}
		uri = assetstore.Make_Uri(id)
		note_asset(w, id)
		if id in w.path_assets {
			delete(id)
			delete(data)
		} else {
			w.path_assets[id] = {
				id    = id,
				path  = strings.clone(""),
				kind  = .Data,
				bytes = data,
			}
		}
	} else {
		delete(data)
		fmt.eprintf("[kine] skipped the data of %s %q: it is too large to save\n", object.class.name, object.name)
	}
	w.editable_uris[object] = uri
	return uri, uri != ""
}

write_content_value :: proc(w: ^Writer, value: ^datatypes.Content) {
	object := classes.Editable_From_Reference(value.object_id, value.object_kind)
	if object == nil {
		uri := embed_path(w, value.uri, .Data)
		write_string(w, uri)
		delete(uri)
		write_packed_u32(w, 0)
		write_u8(w, 0)
		return
	}
	if w.live_editables && !writer_tree_contains(w, object) {
		write_string(w, "")
		write_packed_u32(w, value.object_id)
		write_u8(w, value.object_kind)
		return
	}
	uri, saved := editable_asset_uri(w, object)
	write_string(w, uri)
	write_packed_u32(w, 0)
	write_u8(w, saved ? value.object_kind : 0)
}

write_editable_data :: proc(
	w: ^Writer,
	L: ^vm.State,
	registry: ^classes.Registry,
	object: ^classes.Object,
) -> bool {
	kind := classes.Editable_Kind_Of(object)
	if kind == 0 || w.version < KINE_ASSET_VERSION {return false}
	if kind == classes.EDITABLE_KIND_IMAGE &&
	   !classes.Editable_Image_Needs_Data(cast(^classes.EditableImage)object) {return false}
	if _, saved := editable_asset_uri(w, object); !saved {return false}
	write_symbol(w, EDITABLE_DATA_PROPERTY)
	datatypes.Push_Content(L, registry.datatypes, datatypes.Content_From_Object(object))
	ok := write_value(w, L, registry, vm.StackTop(L))
	vm.Pop(L)
	return ok
}

read_content_value :: proc(
	r: ^Reader,
	uri: string,
	object_id: u32,
	object_kind: u8,
) -> datatypes.Content {
	if object_kind == 0 || r.replicated_value {return {uri = uri}}
	if object_id != 0 {
		if r.live_editables {
			r.pending = {
				kind          = .Editable,
				editable_id   = object_id,
				editable_kind = object_kind,
			}
		}
		return {uri = uri}
	}
	id, embedded := assetstore.Parse_Uri(uri)
	if !embedded || id not_in r.editable_payloads {return {uri = uri}}
	r.pending = {
		kind          = .Editable,
		uri           = uri,
		editable_kind = object_kind,
	}
	return {}
}

pending_value_delete :: proc(value: ^Pending_Value) {
	delete(value.key)
	delete(value.uri)
	value^ = {}
}

reader_queue_pending :: proc(
	r: ^Reader,
	object: ^classes.Object,
	descriptor: ^classes.Class_Descriptor,
	key: string,
	attribute: bool,
) -> bool {
	if r.pending.kind == .None {return false}
	value := r.pending
	r.pending = {}
	value.object = object
	value.descriptor = descriptor
	value.key = strings.clone(key)
	value.attribute = attribute
	append(&r.pending_values, value)
	return value.kind != .Id_Handle
}

reader_load_editable_data :: proc(r: ^Reader, object: ^classes.Object) {
	if r.pending.kind != .Editable {return}
	defer pending_value_delete(&r.pending)
	id, embedded := assetstore.Parse_Uri(r.pending.uri)
	if !embedded {return}
	if classes.Editable_Data_Decode(object, r.editable_payloads[id]) {
		r.editables[strings.clone(r.pending.uri)] = object
	} else {
		fmt.eprintf("[kine] the saved data of %s %q is damaged\n", object.class.name, object.name)
	}
}

reader_find_editable :: proc(
	r: ^Reader,
	L: ^vm.State,
	registry: ^classes.Registry,
	value: Pending_Value,
) -> ^classes.Object {
	if value.editable_id != 0 {
		return classes.Editable_From_Reference(value.editable_id, value.editable_kind)
	}
	if object, known := r.editables[value.uri]; known {return object}
	id, _ := assetstore.Parse_Uri(value.uri)
	payload := r.editable_payloads[id]
	header, valid := classes.Editable_Data_Header_Of(payload)
	object: ^classes.Object
	if valid {
		switch header.class_name {
		case "EditableMesh", "EditableSound", "EditableImage", "Image", "Animated":
			created, ok := classes.Push_New(registry, &vm.VM{L = L}, header.class_name, false)
			if ok {
				vm.Pop(L)
				classes.Set_Name(created, header.name)
				if classes.Editable_Data_Decode(created, payload) {
					object = created
				} else {
					classes.Destroy_Hierarchy(created)
				}
			}
		}
	}
	if object == nil {fmt.eprintf("[kine] the saved editable data %s is damaged\n", value.uri)}
	r.editables[strings.clone(value.uri)] = object
	return object
}

reader_apply_pending :: proc(r: ^Reader, L: ^vm.State, registry: ^classes.Registry) {
	for value in r.pending_values {
		base := vm.StackTop(L)
		defer vm.SetStackTop(L, base)
		switch value.kind {
		case .None:
			continue
		case .Tree_Handle, .Id_Handle:
			target: ^classes.Object
			if value.kind == .Tree_Handle {
				if int(value.index) <= len(r.instances) {target = r.instances[value.index - 1]}
			} else {
				target = r.saved_ids[value.target_id]
				if target == nil {continue}
			}
			if !value.attribute && property_is_handle_reference(value.object, value.key) {
				if target == nil {continue}
				classes.Push_Object(L, target)
			} else {
				datatypes.Push_InstanceHandle(
					L,
					registry.datatypes,
					datatypes.InstanceHandle_From_Object_Ptr(registry.datatypes, target),
				)
			}
		case .Editable:
			object := reader_find_editable(r, L, registry, value)
			if object == nil {continue}
			if value.key == "Image" && !value.attribute {
				classes.Push_Object(L, object)
			} else {
				datatypes.Push_Content(L, registry.datatypes, datatypes.Content_From_Object(object))
			}
		}
		applied: bool
		apply_err: string
		if value.attribute {
			applied, apply_err = apply_attribute(L, registry, value.object, value.key, base + 1)
		} else {
			applied, apply_err = apply_property(
				L,
				registry,
				value.object,
				value.descriptor,
				value.key,
				base + 1,
			)
		}
		if !applied {
			fmt.eprintf("[kine] skipped %s of %s: %s\n", value.key, value.object.name, apply_err)
		}
		delete(apply_err)
	}
}

reader_references_destroy :: proc(r: ^Reader) {
	pending_value_delete(&r.pending)
	for &value in r.pending_values {pending_value_delete(&value)}
	delete(r.pending_values)
	for uri in r.editables {delete(uri)}
	delete(r.editables)
	for id in r.editable_payloads {delete(id)}
	delete(r.editable_payloads)
	delete(r.saved_ids)
}
