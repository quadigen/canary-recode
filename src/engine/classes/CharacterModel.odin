package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

CharacterModel_Class := Class_Info {
	name   = "CharacterModel",
	parent = &Model_Class,
}

CharacterModel :: struct {
	using model:   Model,
	owner_user_id: u32,
	backpack:      ^Object,
}

CharacterModel_Root :: proc(model: ^CharacterModel) -> ^Part {
	if model == nil || model.destroyed {return nil}
	for child in model.children {
		if child != nil &&
		   !child.destroyed &&
		   child.name == "HumanoidRootPart" &&
		   Is_A(child, "Part") {
			return cast(^Part)child
		}
	}
	return nil
}

// Copies an authored Model into a newly constructed CharacterModel.
CharacterModel_Copy_Template :: proc(
	L: ^vm.State,
	registry: ^Registry,
	model: ^CharacterModel,
	template: ^Object,
) {
	clone_base_state(L, template, &model.object)
	Model_clone(template, &model.object)
	clone_object_children(L, registry, template, &model.object)
}

character_model_swap_class :: proc(object: ^Object, from, to: ^Class_Info) -> bool {
	registry := object.signal_registry
	if registry == nil || object.class != from {return false}
	source, target := Find_Class(registry, from.name), Find_Class(registry, to.name)
	if source == nil || target == nil {return false}
	for instance, index in source.instances {
		if instance != object {continue}
		ordered_remove(&source.instances, index)
		append(&target.instances, object)
		object.class = to
		if registry.vm_state != nil && object.lua_ref > 0 {
			L := registry.vm_state.L
			vm.PushRegistryReference(L, object.lua_ref)
			rebound := vm.RebindUserdata(L, -1, &target.binding)
			vm.Pop(L)
			assert(rebound)
		}
		Render_Static_Invalidate(registry)
		Hierarchy_Structure_Touched()
		Hierarchy_Touched()
		return true
	}
	return false
}

CharacterModel_From_Model :: proc(object: ^Object) -> ^CharacterModel {
	if object == nil || object.destroyed {return nil}
	if object.class != &CharacterModel_Class &&
	   !character_model_swap_class(object, &Model_Class, &CharacterModel_Class) {return nil}
	return cast(^CharacterModel)object
}

CharacterModel_To_Model :: proc(model: ^CharacterModel) {
	model.owner_user_id = 0
	model.backpack = nil
	character_model_clear_joints(&model.object)
	_ = character_model_swap_class(&model.object, &CharacterModel_Class, &Model_Class)
}

character_model_clear_joints :: proc(object: ^Object) {
	for child in object.children {
		if child == nil {continue}
		if Is_A_Class(child, &Part_Class) {(cast(^Part)child).joint_driven = false}
		character_model_clear_joints(child)
	}
}

character_model_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	model := new(CharacterModel)
	model.model = Model_Init()
	model.object = Object_Init(&CharacterModel_Class, "CharacterModel")
	return &model.object
}

character_model_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^CharacterModel)object)
}

character_model_clone :: proc(source: ^Object, destination: ^Object) {
	(cast(^CharacterModel)destination).owner_user_id = (cast(^CharacterModel)source).owner_user_id
}

character_model_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	model := cast(^CharacterModel)object
	switch key {
	case "OwnerUserId":
		vm.PushNumber(L, f64(model.owner_user_id))
	case "PrimaryPart", "RootPart":
		root := CharacterModel_Root(model)
		if root == nil {vm.PushNil(L)} else {Push_Object(L, &root.object)}
	case:
		return model_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}

character_model_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	if key != "ModelStreamingMode" {return false}
	return model_set(L, object, datatype_registry, enum_registry, key, value_index)
}

Register_CharacterModel :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&CharacterModel_Class,
		character_model_construct,
		character_model_destroy,
		clone = character_model_clone,
		get = character_model_get,
		set = character_model_set,
		namecall = model_namecall,
		methods = []string{"PivotTo", "GetPivot"},
	)
}
