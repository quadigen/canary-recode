package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"

SplineValue_Class := Class_Info {
	name   = "SplineValue",
	parent = &ValueBase_Class,
}

SplineValue :: struct {
	using object: Object,
	value:        datatypes.Spline,
	changed:      ^signals.Signal,
}

SplineValue_Init :: proc() -> SplineValue {
	return SplineValue {
		object = Object_Init(&SplineValue_Class),
		value = spline_value_default(),
	}
}

spline_value_default :: proc() -> datatypes.Spline {
	points := [2]datatypes.Vector3{{0, 0, 0}, {0, 0, -1}}
	spline, _ := datatypes.Spline_New(points[:], false, true)
	return spline
}

SplineValue_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(SplineValue)
	value^ = SplineValue_Init()
	value.name = "SplineValue"
	return &value.object
}

SplineValue_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	val := cast(^SplineValue)object

	datatypes.Spline_Destroy(val.value)

	ValueBase_Destroy_Changed_Signal(&(cast(^SplineValue)object).changed)
	Object_Destroy(object)
	free(val)
}

SplineValue_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	val := cast(^SplineValue)object

	switch key {
	case "Changed":
		return ValueBase_Changed_Signal(L, object, &val.changed)
	case "Value":
		if datatype_registry == nil {return false}
		datatypes.Push_Spline(L, datatype_registry, val.value)
	case:
		return false
	}
	return true
}

SplineValue_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	val := cast(^SplineValue)object

	switch key {
	case "Value":
		if datatype_registry == nil {return false}
		incoming := datatypes.Arg_Spline(L, value_index, datatype_registry)
		if datatypes.Spline_Equal(val.value, incoming) {return true}
		replacement := datatypes.Spline_Clone(incoming)
		datatypes.Spline_Destroy(val.value)
		val.value = replacement
		if val.changed != nil {
			datatypes.Push_Spline(L, datatype_registry, val.value)
			ValueBase_Fire_Changed(L, val.changed)
		}
	case:
		return false
	}
	return true
}

SplineValue_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^SplineValue)source
	dst := cast(^SplineValue)destination

	datatypes.Spline_Destroy(dst.value)
	dst.value = datatypes.Spline_Clone(src.value)
}

Register_SplineValue :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&SplineValue_Class,
		SplineValue_construct,
		SplineValue_destroy,
		get = SplineValue_get,
		set = SplineValue_set,
		clone = SplineValue_clone,
		properties = []string{"Value"},
	)
}
