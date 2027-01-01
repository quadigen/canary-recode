package engine_enums

import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:reflect"
import "core:strings"

ENUM_TAG :: 47
ENUM_ITEM_TAG :: 48
INTERNAL_STUDIO_CAPABILITY :: i64(122)

Enum_Type :: struct {
	name:         string,
	display_name: string,
	items:        [dynamic]^Enum_Item,
}

Enum_Item :: struct {
	enum_type:    ^Enum_Type,
	name:         string,
	display_name: string,
	value:        i64,
}

Registry :: struct {
	types:        [dynamic]^Enum_Type,
	by_name:      map[string]^Enum_Type,
	enum_binding: vm.Userdata_Binding,
	item_binding: vm.Userdata_Binding,
}

find_type :: proc(registry: ^Registry, name: string) -> ^Enum_Type {
	if registry == nil {
		return nil
	}
	return registry.by_name[name]
}

find_item_by_name :: proc(enum_type: ^Enum_Type, name: string) -> ^Enum_Item {
	if enum_type == nil {
		return nil
	}
	for item in enum_type.items {
		if item.name == name {
			return item
		}
	}
	return nil
}

find_item_by_value :: proc(enum_type: ^Enum_Type, value: i64) -> ^Enum_Item {
	if enum_type == nil {
		return nil
	}
	if value >= 0 && value < i64(len(enum_type.items)) && enum_type.items[value].value == value {
		return enum_type.items[value]
	}
	for item in enum_type.items {
		if item.value == value {
			return item
		}
	}
	return nil
}

push_enum_type :: proc(L: ^vm.State, registry: ^Registry, enum_type: ^Enum_Type) {
	if registry == nil || enum_type == nil {
		vm.PushNil(L)
		return
	}
	push_cached(L, enum_type, &registry.enum_binding)
}

push_enum_item :: proc(L: ^vm.State, registry: ^Registry, item: ^Enum_Item) {
	if registry == nil || item == nil {
		vm.PushNil(L)
		return
	}
	push_cached(L, item, &registry.item_binding)
}

// The registry is shared by the main VM and the VMs of the Actors, so each VM keeps its own handle.
push_cached :: proc(L: ^vm.State, value: rawptr, binding: ^vm.Userdata_Binding) {
	if vm.PushRegistryPointer(L, value) == .Userdata {return}
	vm.Pop(L)
	vm.PushUserdata(&vm.VM{L = L}, value, binding)
	vm.PushValue(L, -1)
	vm.SetRegistryPointer(L, value)
}

enum_type_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	registry := cast(^Registry)ctx
	enum_type := cast(^Enum_Type)value
	if enum_type == nil {
		return false
	}

	switch key {
	case "GetEnumItems", "FromName", "FromValue":
		vm.PushUserdataMethod(L, key)
	case:
		item := find_item_by_name(enum_type, key)


		if item == nil && enum_type.name == "KeyCode" && key == "BackSlash" {
			item = find_item_by_name(enum_type, "Backslash")
		}
		if item == nil && key == "Name" {
			vm.PushString(L, enum_type.name)
			return true
		}
		if item == nil {
			if vm.ThreadHasSecurityCapability(L, INTERNAL_STUDIO_CAPABILITY) {return false}
			_ = vm.RaiseError(
				L,
				fmt.tprintf("%s is not a valid member of %s", key, enum_type.display_name),
			)
			return true
		}
		push_enum_item(L, registry, item)
	}
	return true
}

enum_type_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	registry := cast(^Registry)ctx
	enum_type := cast(^Enum_Type)value
	if enum_type == nil {
		return 0, false
	}

	switch method {
	case "GetEnumItems":
		if enum_type.name == "Material" {
			vm.NewTable(L, MATERIAL_PUBLIC_COUNT)
			for material, index in Material_Public_Order {
				push_enum_item(L, registry, find_item_by_value(enum_type, i64(material)))
				vm.SetArrayValue(L, -2, index + 1)
			}
			return 1, true
		}
		vm.NewTable(L, len(enum_type.items))
		for item, index in enum_type.items {
			push_enum_item(L, registry, item)
			vm.SetArrayValue(L, -2, index + 1)
		}
		return 1, true
	case "FromName":
		push_enum_item(L, registry, find_item_by_name(enum_type, vm.ArgString(L, 2)))
		return 1, true
	case "FromValue":
		push_enum_item(L, registry, find_item_by_public_value(enum_type, i64(vm.ArgNumber(L, 2))))
		return 1, true
	}
	return 0, false
}

enum_type_string :: proc(value, ctx: rawptr) -> string {
	enum_type := cast(^Enum_Type)value
	if enum_type == nil {
		return "Enum"
	}
	return enum_type.display_name
}

enum_item_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	registry := cast(^Registry)ctx
	item := cast(^Enum_Item)value
	if item == nil {
		return false
	}

	switch key {
	case "Name":
		vm.PushString(L, item.name)
	case "Value":
		if item.enum_type.name ==
		   "Material" {vm.PushNumber(L, f64(Material_Roblox_Value(Material(item.value))))} else {vm.PushNumber(L, f64(item.value))}
	case "EnumType":
		push_enum_type(L, registry, item.enum_type)
	case "IsA":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

enum_item_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	item := cast(^Enum_Item)value
	if item == nil || method != "IsA" {return 0, false}
	name := vm.ArgString(L, 2)
	vm.PushBoolean(
		L,
		name == "EnumItem" || name == item.enum_type.name || name == item.enum_type.display_name,
	)
	return 1, true
}

enum_item_string :: proc(value, ctx: rawptr) -> string {
	item := cast(^Enum_Item)value
	if item == nil {
		return "EnumItem"
	}
	return item.display_name
}

enum_pointer_equal :: proc(value, other, ctx: rawptr) -> bool {
	return value == other
}

Enum_Item_Def :: struct {
	name:  string,
	value: i64,
}

Enum_Type_Exists :: proc(registry: ^Registry, name: string) -> bool {
	return find_type(registry, name) != nil
}

Enum_Item_By_Name :: proc(
	registry: ^Registry,
	enum_name: string,
	item_name: string,
) -> ^Enum_Item {
	return find_item_by_name(find_type(registry, enum_name), item_name)
}

Enum_Item_By_Value :: proc(registry: ^Registry, enum_name: string, value: i64) -> ^Enum_Item {
	return find_item_by_value(find_type(registry, enum_name), value)
}


Register_Named_Enum :: proc(registry: ^Registry, name: string, items: []Enum_Item_Def) -> bool {
	if registry == nil || name == "" || find_type(registry, name) != nil {
		return false
	}

	enum_type := new(Enum_Type)
	enum_type.name = strings.clone(name)
	enum_type.display_name = strings.concatenate({"Enum.", enum_type.name})
	enum_type.items = make([dynamic]^Enum_Item, 0, len(items))
	for def in items {
		if def.name == "" {
			continue
		}
		item := new(Enum_Item)
		item^ = Enum_Item {
			enum_type    = enum_type,
			name         = strings.clone(def.name),
			display_name = strings.concatenate({enum_type.display_name, ".", def.name}),
			value        = def.value,
		}
		append(&enum_type.items, item)
	}
	append(&registry.types, enum_type)
	registry.by_name[enum_type.name] = enum_type
	return true
}

Register_Reflected_Enum :: proc(registry: ^Registry, name: string, Enum_Type_Id: typeid) {
	assert(registry != nil)
	assert(find_type(registry, name) == nil)

	enum_type := new(Enum_Type)
	enum_type.name = name
	enum_type.display_name = strings.concatenate({"Enum.", name})
	for field in reflect.enum_fields_zipped(Enum_Type_Id) {
		item := new(Enum_Item)
		item^ = Enum_Item {
			enum_type    = enum_type,
			name         = field.name,
			display_name = strings.concatenate({enum_type.display_name, ".", field.name}),
			value        = i64(field.value),
		}
		append(&enum_type.items, item)
	}
	append(&registry.types, enum_type)
	registry.by_name[enum_type.name] = enum_type
}

Registry_Init :: proc(registry: ^Registry) {
	assert(registry != nil)
	registry.enum_binding = vm.Userdata_Binding {
		name     = "Enum",
		tag      = ENUM_TAG,
		ctx      = registry,
		get      = enum_type_get,
		namecall = enum_type_namecall,
		string   = enum_type_string,
		equal    = enum_pointer_equal,
	}
	registry.item_binding = vm.Userdata_Binding {
		name   = "EnumItem",
		tag    = ENUM_ITEM_TAG,
		ctx    = registry,
		get    = enum_item_get,
		namecall = enum_item_namecall,
		string = enum_item_string,
		equal  = enum_pointer_equal,
	}
	Register_Default_Enums(registry)
}

Push_Item_By_Value :: proc(
	L: ^vm.State,
	registry: ^Registry,
	enum_name: string,
	value: i64,
) -> bool {
	item := find_item_by_value(find_type(registry, enum_name), value)
	if item == nil {
		vm.PushNil(L)
		return false
	}
	push_enum_item(L, registry, item)
	return true
}

Push_Type_By_Name :: proc(L: ^vm.State, registry: ^Registry, name: string) -> bool {
	enum_type := find_type(registry, name)
	push_enum_type(L, registry, enum_type)
	return enum_type != nil
}

Arg_Item :: proc(
	L: ^vm.State,
	index: int,
	registry: ^Registry,
	enum_name: string = "",
) -> ^Enum_Item {
	if registry == nil || !vm.IsUserdataType(L, index, &registry.item_binding) {
		_ = vm.RaiseError(L, "expected EnumItem")
		return nil
	}
	item := cast(^Enum_Item)vm.UserdataValue(L, index)
	if enum_name != "" && item.enum_type.name != enum_name {
		_ = vm.RaiseError(L, "EnumItem belongs to the wrong Enum")
		return nil
	}
	return item
}

Item_Name :: proc(item: ^Enum_Item) -> string {
	if item == nil {
		return ""
	}
	return item.name
}

enum_item_from_name :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if !vm.IsUserdataType(L, 1, &registry.enum_binding) {
		return vm.RaiseError(L, "expected Enum")
	}
	enum_type := cast(^Enum_Type)vm.UserdataValue(L, 1)
	push_enum_item(L, registry, find_item_by_name(enum_type, vm.ArgString(L, 2)))
	return 1
}

enum_item_from_value :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if !vm.IsUserdataType(L, 1, &registry.enum_binding) {
		return vm.RaiseError(L, "expected Enum")
	}
	enum_type := cast(^Enum_Type)vm.UserdataValue(L, 1)
	push_enum_item(L, registry, find_item_by_public_value(enum_type, i64(vm.ArgNumber(L, 2))))
	return 1
}


find_item_by_public_value :: proc(enum_type: ^Enum_Type, value: i64) -> ^Enum_Item {
	if enum_type != nil && enum_type.name == "Material" {
		material, ok := Material_From_Roblox_Value(value)
		if !ok {return nil}
		return find_item_by_value(enum_type, i64(material))
	}
	return find_item_by_value(enum_type, value)
}

enum_table_get_enums :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	vm.NewTable(L, len(registry.types), 0)
	for enum_type, index in registry.types {
		push_enum_type(L, registry, enum_type)
		vm.SetArrayValue(L, -2, index + 1)
	}
	return 1
}

enum_table_index :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	name, _ := vm.ToString(L, 2)
	enum_type := find_type(registry, name)
	if enum_type == nil && !vm.ThreadHasSecurityCapability(L, INTERNAL_STUDIO_CAPABILITY) {
		return vm.RaiseError(L, fmt.tprintf("%s is not a valid member of Enum", name))
	}
	push_enum_type(L, registry, enum_type)
	return 1
}

enum_table_iterate :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	_ = vm.GetGlobal(L, "next")
	vm.NewTable(L, 0, len(registry.types) + 1)
	push_enum_types(L, registry)
	_ = vm.GetField(L, 1, "GetEnums")
	vm.SetField(L, -2, "GetEnums")
	return 2
}

push_enum_types :: proc(L: ^vm.State, registry: ^Registry) {
	for enum_type in registry.types {
		push_enum_type(L, registry, enum_type)
		vm.SetField(L, -2, enum_type.name)
	}
}

// With `on_demand` an enum gets its handle when a script first asks for it, which keeps the VM of
// an Actor small and quick to make.
Install :: proc(registry: ^Registry, vm_state: ^vm.VM, on_demand := false) {
	vm.NewTable(vm_state.L, 0, on_demand ? 1 : len(registry.types))
	if on_demand {
		vm.NewTable(vm_state.L, 0, 2)
		vm.PushLightUserdata(vm_state.L, registry)
		vm.PushFunction(vm_state.L, "Enum.__index", enum_table_index, 1)
		vm.SetField(vm_state.L, -2, "__index")
		vm.PushLightUserdata(vm_state.L, registry)
		vm.PushFunction(vm_state.L, "Enum.__iter", enum_table_iterate, 1)
		vm.SetField(vm_state.L, -2, "__iter")
		vm.SetReadOnly(vm_state.L, -1)
		_ = vm.SetMetatable(vm_state.L, -2)
	} else {
		push_enum_types(vm_state.L, registry)
		vm.NewTable(vm_state.L, 0, 1)
		vm.PushLightUserdata(vm_state.L, registry)
		vm.PushFunction(vm_state.L, "Enum.__index", enum_table_index, 1)
		vm.SetField(vm_state.L, -2, "__index")
		vm.SetReadOnly(vm_state.L, -1)
		_ = vm.SetMetatable(vm_state.L, -2)
	}
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "GetEnums", enum_table_get_enums, 1)
	vm.SetField(vm_state.L, -2, "GetEnums")
	vm.SetReadOnly(vm_state.L, -1)
	vm.SetGlobalFromStack(vm_state, "Enum")

	vm.NewTable(vm_state.L, 0, 2)
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "EnumItem.fromName", enum_item_from_name, 1)
	vm.SetField(vm_state.L, -2, "fromName")
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "EnumItem.fromValue", enum_item_from_value, 1)
	vm.SetField(vm_state.L, -2, "fromValue")
	vm.SetReadOnly(vm_state.L, -1)
	vm.SetGlobalFromStack(vm_state, "EnumItem")
}

Registry_Destroy :: proc(registry: ^Registry) {
	if registry == nil {
		return
	}
	for enum_type in registry.types {
		for item in enum_type.items {
			delete(item.display_name)
			free(item)
		}
		delete(enum_type.items)
		delete(enum_type.display_name)
		free(enum_type)
	}
	delete(registry.types)
	delete(registry.by_name)
	registry.types = nil
	registry.by_name = nil
}
