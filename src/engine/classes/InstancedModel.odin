package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

InstancedModel_Class := Class_Info {
	name   = "InstancedModel",
	parent = &Model_Class,
}

InstancedModel :: struct {
	using model:     Model,
	physics_enabled: bool,
}

instanced_model_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	instanced := new(InstancedModel)
	instanced.model = Model_Init()
	instanced.object = Object_Init(&InstancedModel_Class, "InstancedModel")
	instanced.physics_enabled = false
	return &instanced.object
}

instanced_model_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^InstancedModel)object)
}

instanced_model_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^InstancedModel)source, cast(^InstancedModel)destination
	Model_clone(source, destination)
	dst.physics_enabled = src.physics_enabled
}

instanced_model_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "PhysicsEnabled":
		model := cast(^InstancedModel)object
		vm.PushBoolean(L, model.physics_enabled)
	case:
		return model_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}

instanced_model_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	switch key {
	case "PhysicsEnabled":
		model := cast(^InstancedModel)object
		enabled := vm.ArgBoolean(L, index)
		if model.physics_enabled != enabled {
			model.physics_enabled = enabled
			// Physics synchronization and pathfinding both observe the hierarchy epoch.
			Hierarchy_Touched()
		}
	case:
		return model_set(L, object, datatype_registry, enum_registry, key, index)
	}
	return true
}

instanced_model_parallel_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	if key == "PhysicsEnabled" {
		model := cast(^InstancedModel)object
		vm.PushBoolean(L, model.physics_enabled)
		return true
	}
	return model_parallel_get(L, object, d, e, key)
}

instanced_model_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	return model_parallel_namecall(L, object, d, e, method)
}

InstancedModel_Physics_Enabled :: proc(object: ^Object) -> bool {
	for node := object.parent; node != nil; node = node.parent {
		if Is_A_Class(node, &ScatterModel_Class) {return false}
		if Is_A_Class(node, &InstancedModel_Class) {
			model := cast(^InstancedModel)node
			if !model.physics_enabled {return false}
		}
	}
	return true
}

Register_InstancedModel :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&InstancedModel_Class,
		instanced_model_construct,
		instanced_model_destroy,
		clone = instanced_model_clone,
		get = instanced_model_get,
		parallel_get = instanced_model_parallel_get,
		set = instanced_model_set,
		namecall = model_namecall,
		parallel_namecall = instanced_model_parallel_namecall,
		properties = []string{"PhysicsEnabled"},
	)
}
