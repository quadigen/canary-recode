package services

import classes "../classes"
import vm "../vm"
import "core:fmt"
import "core:strings"

Replication_Kind_Class_Schema :: u8(41)
Replication_Kind_Class_Undefine :: u8(44)
REPLICATION_MAX_CUSTOM_CLASSES :: 1024

replication_class_known :: proc(service: ^ReplicatorService, class_name: string) -> bool {
	if replication_builtin_class(class_name) {return true}
	if service != nil && service.data_model != nil && service.data_model.registry != nil {
		if classes.Is_Custom_Class_Name(service.data_model.registry.classes, class_name) {
			return true
		}
	}
	return replication_schema(service, class_name) != nil
}

replication_send_custom_class :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	custom: ^classes.Custom_Class,
	L: ^vm.State,
) -> bool {
	if custom == nil {return true}
	if connection.custom_classes[custom.info.name] {return true}
	if parent := classes.Custom_Class_Of_Info(custom.base.info); parent != nil {
		if !replication_send_custom_class(service, connection, parent, L) {return false}
	}
	bytes: [dynamic]u8
	defer delete(bytes)
	replication_put_string(&bytes, custom.info.name)
	replication_put_string(&bytes, custom.base.info.name)
	replication_put_u32(&bytes, u32(len(custom.properties)))
	capabilities := remote_common_capabilities(service, connection.peer)
	for &property in custom.properties {
		replication_put_string(&bytes, property.name)
		replication_put_string(&bytes, property.type_name)
		replication_put_string(&bytes, property.class_filter)
		append(&bytes, (1 if property.replicate else 0) | (2 if property.private else 0))
		vm.PushRegistryReference(L, property.default_ref)
		encoded := vm.IsNil(L, -1)
		if encoded {
			append(&bytes, 0)
		} else {
			append(&bytes, 1)
			encoded = replication_encode_value(L, -1, &bytes, 1, connection, capabilities)
		}
		vm.Pop(L)
		if !encoded {return false}
	}
	replication_put_u32(&bytes, u32(len(custom.events)))
	for event in custom.events {replication_put_string(&bytes, event)}
	if !replication_send(service, connection.peer, Replication_Kind_Class_Schema, bytes[:]) {
		return false
	}
	connection.custom_classes[strings.clone(custom.info.name)] = true
	return true
}

replication_send_custom_classes_for :: proc(
	service: ^ReplicatorService,
	connection: ^Replication_Peer,
	object: ^classes.Object,
) -> bool {
	custom := classes.Custom_Class_Of(object)
	if custom == nil {return true}
	if service.data_model == nil ||
	   service.data_model.registry == nil ||
	   service.data_model.registry.vm_state == nil {return false}
	return replication_send_custom_class(
		service,
		connection,
		custom,
		service.data_model.registry.vm_state.L,
	)
}

replication_receive_class_schema :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	if service.data_model == nil || service.data_model.registry == nil {return}
	registry := service.data_model.registry.classes
	spec := classes.Custom_Class_Spec {
		name = strings.clone(replication_read_string(reader)),
		base = strings.clone(replication_read_string(reader)),
	}
	property_count := replication_read_u32(reader)
	if property_count > classes.CUSTOM_CLASS_MAX_PROPERTIES {reader.valid = false}
	for _ in 0 ..< property_count {
		if !reader.valid {break}
		property := classes.Custom_Property {
			name         = strings.clone(replication_read_string(reader)),
			type_name    = strings.clone(replication_read_string(reader)),
			class_filter = strings.clone(replication_read_string(reader)),
		}
		flags := replication_read_u8(reader)
		property.replicate = flags & 1 != 0
		property.private = flags & 2 != 0
		if replication_read_u8(reader) != 0 {
			replication_decode_value(
				L,
				reader,
				service.data_model.registry.classes.datatypes,
				1,
				service,
			)
		} else {
			vm.PushNil(L)
		}
		property.default_ref = vm.RetainValue(L, -1)
		vm.Pop(L)
		append(&spec.properties, property)
	}
	event_count := replication_read_u32(reader)
	if event_count > classes.CUSTOM_CLASS_MAX_EVENTS {reader.valid = false}
	for _ in 0 ..< event_count {
		if !reader.valid {break}
		append(&spec.events, strings.clone(replication_read_string(reader)))
	}
	if !reader.valid || reader.offset != len(reader.data) {
		classes.custom_spec_release(L, &spec)
		return
	}
	custom_count := 0
	for descriptor in registry.classes {
		if descriptor != nil &&
		   descriptor.info != nil &&
		   classes.Custom_Class_Of_Info(descriptor.info) != nil {
			custom_count += 1
		}
	}
	if custom_count >= REPLICATION_MAX_CUSTOM_CLASSES {
		fmt.eprintln("[replication] rejected class schema: replicated custom class limit reached")
		classes.custom_spec_release(L, &spec)
		return
	}
	custom, err := classes.Custom_Class_Define(registry, L, &spec, 0, vm.THREAD_SECURITY_NONE)
	if custom == nil {
		fmt.eprintf("[replication] rejected class schema %q: %s\n", spec.name, err)
		classes.custom_spec_release(L, &spec)
	}
}

replication_custom_class_undefined :: proc(ctx: rawptr, name: string) {
	registry := cast(^Registry)ctx
	if registry == nil || registry.data_model == nil {return}
	service := cast(^ReplicatorService)DataModel_Get_Service(
		registry.data_model,
		"ReplicatorService",
	)
	if service == nil {return}
	replication_forget_schema(service, name)
	if service.mode != .Server {return}
	for &connection in service.peers {
		owned := ""
		for key in connection.custom_classes {
			if key == name {owned = key; break}
		}
		if owned == "" {continue}
		delete_key(&connection.custom_classes, name)
		delete(owned)
		bytes: [dynamic]u8
		replication_put_string(&bytes, name)
		_ = replication_send(service, connection.peer, Replication_Kind_Class_Undefine, bytes[:])
		delete(bytes)
	}
}

replication_forget_schema :: proc(service: ^ReplicatorService, class_name: string) {
	for &schema, index in service.schemas {
		if schema.class_name != class_name {continue}
		delete(schema.class_name)
		for property in schema.properties {delete(property)}
		delete(schema.properties)
		ordered_remove(&service.schemas, index)
		return
	}
}

replication_receive_class_undefine :: proc(
	service: ^ReplicatorService,
	L: ^vm.State,
	peer: ^Replication_Transport_Peer,
	reader: ^Replication_Reader,
) {
	if service.mode != .Client || peer != service.remote {return}
	if service.data_model == nil || service.data_model.registry == nil {return}
	name := replication_read_string(reader)
	if !reader.valid || reader.offset != len(reader.data) {return}
	if err := classes.Custom_Class_Undefine_Name(service.data_model.registry.classes, L, name);
	   err != "" {
		fmt.eprintf("[replication] couldn't undefine class %q: %s\n", name, err)
	}
}

replication_custom_class_adopted :: proc(ctx: rawptr, object: ^classes.Object) {
	registry := cast(^Registry)ctx
	if registry == nil || registry.data_model == nil || object == nil {return}
	service := cast(^ReplicatorService)DataModel_Get_Service(
		registry.data_model,
		"ReplicatorService",
	)
	if service == nil || service.mode != .Server {return}
	id := object.network_id
	if id == 0 {return}
	for &connection in service.peers {
		if connection.known[id] == 0 {continue}
		bytes: [dynamic]u8
		replication_put_u32(&bytes, id)
		_ = replication_send(service, connection.peer, 8, bytes[:])
		delete(bytes)
		replication_forget_custom_subtree(&connection, object)
	}
}

replication_forget_custom_subtree :: proc(connection: ^Replication_Peer, object: ^classes.Object) {
	if object.network_id != 0 {replication_forget_peer_entity(connection, object.network_id)}
	for child in object.children {replication_forget_custom_subtree(connection, child)}
}
