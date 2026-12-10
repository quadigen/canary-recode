package services

import kineffi "../bindings"
import "core:c"
import "core:sort"

import classes "../classes"
import vm "../vm"

REPLICATION_JOIN_DICTIONARY_MAX :: 112 * 1024
REPLICATION_JOIN_ZSTD_LEVEL :: 3
REPLICATION_JOIN_ZSTD_MIN :: 256

Replication_Join_Dictionary :: struct {
	built:   bool,
	content: [dynamic]u8,
	hash:    u32,
	cdict:   ^kineffi.ZSTD_CDict,
	ddict:   ^kineffi.ZSTD_DDict,
	cctx:    ^kineffi.ZSTD_CCtx,
	dctx:    ^kineffi.ZSTD_DCtx,
}

replication_join_dictionary_destroy :: proc(dictionary: ^Replication_Join_Dictionary) {
	if dictionary.cdict != nil {kineffi.ZSTD_freeCDict(dictionary.cdict)}
	if dictionary.ddict != nil {kineffi.ZSTD_freeDDict(dictionary.ddict)}
	if dictionary.cctx != nil {kineffi.ZSTD_freeCCtx(dictionary.cctx)}
	if dictionary.dctx != nil {kineffi.ZSTD_freeDCtx(dictionary.dctx)}
	delete(dictionary.content)
	dictionary^ = {}
}

replication_join_dictionary_content :: proc(service: ^ReplicatorService, out: ^[dynamic]u8) {
	if service.data_model == nil ||
	   service.data_model.registry == nil ||
	   service.data_model.registry.classes == nil {return}
	registry := service.data_model.registry.classes
	names: [dynamic]string
	defer delete(names)
	for descriptor in registry.classes {
		if descriptor == nil || descriptor.info == nil {continue}
		if classes.Custom_Class_Of_Info(descriptor.info) != nil {continue}
		append(&names, descriptor.info.name)
	}
	sort.quick_sort_proc(names[:], replication_string_compare)
	seen := make(map[string]bool)
	defer delete(seen)
	properties_seen: [dynamic]string
	defer delete(properties_seen)
	for name in names {
		properties := classes.Class_Property_List(registry, name, include_imported = false)
		defer delete(properties)
		for property in properties {
			if seen[property] {continue}
			seen[property] = true
			append(&properties_seen, property)
		}
	}
	sort.quick_sort_proc(properties_seen[:], replication_string_compare)
	for property in properties_seen {
		if len(out^) + len(property) + 4 > REPLICATION_JOIN_DICTIONARY_MAX / 2 {break}
		replication_put_string(out, property)
	}
	for name in names {
		if len(out^) + len(name) + 13 > REPLICATION_JOIN_DICTIONARY_MAX {break}
		append(out, 'K', 'R', 'P', u8(Replication_Protocol_Version), 7)
		replication_put_string(out, name)
	}
}

replication_join_dictionary :: proc(service: ^ReplicatorService) -> ^Replication_Join_Dictionary {
	dictionary := &service.join_dictionary
	if dictionary.built {return dictionary}
	dictionary.built = true
	replication_join_dictionary_content(service, &dictionary.content)
	hash: u32 = 2166136261
	for byte in dictionary.content {hash = (hash ~ u32(byte)) * 16777619}
	dictionary.hash = hash
	return dictionary
}

replication_join_compress :: proc(service: ^ReplicatorService, raw: []u8) -> ([]u8, bool) {
	dictionary := replication_join_dictionary(service)
	if len(dictionary.content) == 0 {return nil, false}
	if dictionary.cdict == nil {
		dictionary.cdict = kineffi.ZSTD_createCDict(
			raw_data(dictionary.content),
			c.size_t(len(dictionary.content)),
			REPLICATION_JOIN_ZSTD_LEVEL,
		)
	}
	if dictionary.cctx == nil {dictionary.cctx = kineffi.ZSTD_createCCtx()}
	if dictionary.cdict == nil || dictionary.cctx == nil {return nil, false}
	bound := kineffi.ZSTD_compressBound(c.size_t(len(raw)))
	out := make([]u8, int(bound) + 8)
	written := kineffi.ZSTD_compress_usingCDict(
		dictionary.cctx,
		raw_data(out[8:]),
		bound,
		raw_data(raw),
		c.size_t(len(raw)),
		dictionary.cdict,
	)
	if kineffi.ZSTD_isError(written) != 0 || int(written) + 8 >= len(raw) {
		delete(out)
		return nil, false
	}
	size := u32(len(raw))
	for i in 0 ..< 4 {
		out[i] = u8(size >> u32(i * 8))
		out[i + 4] = u8(dictionary.hash >> u32(i * 8))
	}
	return out[:int(written) + 8], true
}

replication_join_decompress :: proc(service: ^ReplicatorService, payload: []u8) -> ([]u8, bool) {
	if len(payload) < 9 {return nil, false}
	size := u32(payload[0]) | u32(payload[1]) << 8 | u32(payload[2]) << 16 | u32(payload[3]) << 24
	hash := u32(payload[4]) | u32(payload[5]) << 8 | u32(payload[6]) << 16 | u32(payload[7]) << 24
	if size < 9 || size > REPLICATION_JOIN_BATCH_MAX {return nil, false}
	dictionary := replication_join_dictionary(service)
	if dictionary.hash != hash || len(dictionary.content) == 0 {return nil, false}
	if dictionary.ddict == nil {
		dictionary.ddict = kineffi.ZSTD_createDDict(
			raw_data(dictionary.content),
			c.size_t(len(dictionary.content)),
		)
	}
	if dictionary.dctx == nil {dictionary.dctx = kineffi.ZSTD_createDCtx()}
	if dictionary.ddict == nil || dictionary.dctx == nil {return nil, false}
	encoded := payload[8:]
	content := kineffi.ZSTD_getFrameContentSize(raw_data(encoded), c.size_t(len(encoded)))
	if content != u64(size) {return nil, false}
	out := make([]u8, int(size))
	written := kineffi.ZSTD_decompress_usingDDict(
		dictionary.dctx,
		raw_data(out),
		c.size_t(size),
		raw_data(encoded),
		c.size_t(len(encoded)),
		dictionary.ddict,
	)
	if kineffi.ZSTD_isError(written) != 0 || written != c.size_t(size) {
		delete(out)
		return nil, false
	}
	return out, true
}

replication_join_zstd_enabled :: proc(service: ^ReplicatorService, connection: ^Replication_Peer) -> bool {
	return(
		(connection.client_capabilities & service.server_capabilities & Replication_Capability_Join_Zstd) !=
		0 \
	)
}

replication_receive_join_batch_zstd :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client ||
	   peer != service.remote ||
	   !service.handshake_complete ||
	   (reader.capabilities & Replication_Capability_Join_Zstd) == 0 {
		reader.valid = false
		return
	}
	wire, ok := replication_join_decompress(service, reader.data[reader.offset:])
	if !ok {
		reader.valid = false
		return
	}
	defer delete(wire)
	reader.offset = len(reader.data)
	if !replication_dispatch_join_frames(service, L, peer, wire) {reader.valid = false}
}
