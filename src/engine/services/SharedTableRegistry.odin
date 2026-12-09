package services
// wire:service

// SharedTableRegistry: named SharedTables reachable from every Actor, in
// serial and parallel phases.

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"
import "core:sync"

SharedTableRegistry_Class := classes.Class_Info {
	name   = "SharedTableRegistry",
	parent = &Service_Class,
}

SharedTableRegistry :: struct {
	using service: Service,
	mutex:         sync.Mutex,
	tables:        map[string]^datatypes.Shared_Table,
}

shared_table_registry_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(SharedTableRegistry)
	service.service = Service_Init(&SharedTableRegistry_Class, "SharedTableRegistry", data_model)
	return &service.object
}

shared_table_registry_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^SharedTableRegistry)object
	for name, t in service.tables {
		delete(name)
		datatypes.Shared_Table_Release(t)
	}
	delete(service.tables)
	classes.Object_Destroy(object)
	free(service)
}

shared_table_registry_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "GetSharedTable", "SetSharedTable":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

shared_table_registry_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^SharedTableRegistry)object
	switch method {
	case "GetSharedTable":
		name := vm.ArgString(L, 2)
		sync.mutex_lock(&service.mutex)
		t := service.tables[name]
		if t == nil {
			t = datatypes.Shared_Table_New()
			service.tables[strings.clone(name)] = t
		}
		datatypes.Push_Shared_Table(L, datatype_registry, t)
		sync.mutex_unlock(&service.mutex)
		return 1, true
	case "SetSharedTable":
		name := vm.ArgString(L, 2)
		replacement: ^datatypes.Shared_Table
		if !vm.IsNoneOrNil(L, 3) {
			replacement = datatypes.Arg_Shared_Table(L, 3, datatype_registry)
			if replacement == nil {return 0, true}
		}
		sync.mutex_lock(&service.mutex)
		defer sync.mutex_unlock(&service.mutex)
		if name in service.tables {
			stored_name, old := delete_key(&service.tables, name)
			delete(stored_name)
			datatypes.Shared_Table_Release(old)
		}
		if replacement != nil {
			service.tables[strings.clone(name)] = datatypes.Shared_Table_Retain(replacement)
		}
		return 0, true
	}
	return 0, false
}

Register_SharedTableRegistry_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&SharedTableRegistry_Class,
		shared_table_registry_construct,
		shared_table_registry_destroy,
		creatable = false,
		get = shared_table_registry_get,
		namecall = shared_table_registry_namecall,
		parallel_get = shared_table_registry_get,
		parallel_namecall = shared_table_registry_namecall,
		methods = []string{"GetSharedTable", "SetSharedTable"},
	)
}
