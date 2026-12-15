package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

ObjectValue_Class := Class_Info {
	name   = "ObjectValue",
	parent = &ValueBase_Class,
}

ObjectValue :: struct {
	using object: Object,
	value:        ^Object,
	changed:      ^signals.Signal,
	new:          f64,
}

ObjectValue_Init :: proc() -> ObjectValue {
	return ObjectValue{object = Object_Init(&ObjectValue_Class)}
}

ObjectValue_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(ObjectValue)
	value^ = ObjectValue_Init()
	value.name = "ObjectValue"
	value.new = 1.0
	return &value.object
}

ObjectValue_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	ValueBase_Destroy_Changed_Signal(&(cast(^ObjectValue)object).changed)
	Object_Destroy(object)
	free(cast(^ObjectValue)object)
}

ObjectValue_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	val := cast(^ObjectValue)object

	switch key {
	case "Changed":
		return ValueBase_Changed_Signal(L, object, &val.changed)
	case "New":
		vm.PushNumber(L, val.new)
	case "Value":
		Push_Object(L, val.value)
	case:
		return false
	}
	return true
}

ObjectValue_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	val := cast(^ObjectValue)object

	switch key {
	case "Value":
		reference: ^Object
		if !vm.IsNoneOrNil(L, value_index) {
			reference = object_from_argument(L, value_index)
			if reference == nil {
				_ = vm.RaiseError(L, "ObjectValue Value must be an Instance or nil")
				return true
			}
		}

		if val.value == reference {return true}
		val.value = reference
		if val.changed != nil {
			Push_Object(L, reference)
			ValueBase_Fire_Changed(L, val.changed)
		}
	case "New":
		val.new = vm.ArgNumber(L, value_index)
	case:
		return false
	}
	return true
}

ObjectValue_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ObjectValue)source
	dst := cast(^ObjectValue)destination

	dst.value = src.value
}

Register_ObjectValue :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ObjectValue_Class,
		ObjectValue_construct,
		ObjectValue_destroy,
		get = ObjectValue_get,
		parallel_get = ObjectValue_get,
		set = ObjectValue_set,
		clone = ObjectValue_clone,
		properties = []string{"Value"},
	)
}
