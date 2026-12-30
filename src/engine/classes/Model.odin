package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:fmt"
import "core:math"

Model_Class := Class_Info {
	name   = "Model",
	parent = &Instance_Class,
}

Model :: struct {
	using object:   Object,
	pivot:          datatypes.CFrame,
	pivot_set:      bool,
	scale:          f32,
	primary_part:   ^Object,
	streaming_mode: enums.ModelStreamingMode,
}

model_persistent_players: map[^Object][dynamic]^Object

Model_Persistent_For :: proc(model: ^Model, player: ^Object) -> bool {
	switch model.streaming_mode {
	case .Persistent:
		return true
	case .PersistentPerPlayer:
		if list, found := model_persistent_players[&model.object]; found {
			for p in list {if p == player {return true}}
		}
	case .Default, .Atomic, .Nonatomic:
	}
	return false
}

Model_Object_Released :: proc(object: ^Object) {
	if len(model_persistent_players) == 0 {return}
	if list, found := model_persistent_players[object]; found {
		delete(list)
		delete_key(&model_persistent_players, object)
	}
	for _, &list in model_persistent_players {
		for i := len(list) - 1; i >= 0; i -= 1 {
			if list[i] == object {unordered_remove(&list, i)}
		}
	}
	if len(model_persistent_players) == 0 {
		delete(model_persistent_players)
		model_persistent_players = nil
	}
}

Model_Init :: proc() -> Model {
	return Model{object = Object_Init(&Model_Class), pivot = datatypes.CFrame_Identity, scale = 1}
}

Model_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	corner := &new(CharacterModel).model
	corner^ = Model_Init()
	corner.name = "Model"

	return &corner.object
}

Model_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Pose_Preview_Clear(object.signal_registry, object)
	Object_Destroy(object)
	free(cast(^Model)object)
}

Model_clone :: proc(source: ^Object, destination: ^Object) {
	src, dst := cast(^Model)source, cast(^Model)destination
	dst.pivot, dst.pivot_set = src.pivot, src.pivot_set
	dst.scale = src.scale
	dst.primary_part = src.primary_part
	dst.streaming_mode = src.streaming_mode
}

Model_Primary_Part :: proc(model: ^Model) -> ^Part {
	if Is_A(&model.object, "CharacterModel") {
		if root := CharacterModel_Root(cast(^CharacterModel)model); root != nil {return root}
	}
	candidate := model.primary_part
	if candidate == nil ||
	   candidate.destroyed ||
	   !Is_Descendant_Of(candidate, &model.object) {return nil}
	if !Is_A_Class(candidate, &Part_Class) {return nil}
	return cast(^Part)candidate
}

Model_Get_Pivot :: proc(model: ^Model) -> datatypes.CFrame {
	if part := Model_Primary_Part(model); part != nil {return Part_Get_Pivot(part)}
	if model.pivot_set {return model.pivot}

	low, high: datatypes.Vector3
	found := false
	Model_Bounds(&model.object, &low, &high, &found)
	cf := datatypes.CFrame_Identity
	if found {cf.x = (low.x + high.x) / 2; cf.y = (low.y + high.y) / 2; cf.z = (low.z + high.z) / 2}
	return cf
}

Model_Bounds :: proc(
	object: ^Object,
	low, high: ^datatypes.Vector3,
	found: ^bool,
	world_to_bounds := datatypes.CFrame_Identity,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A(child, "Part") {
			part := cast(^Part)child
			cf := datatypes.CFrame_Mul_CFrame(world_to_bounds, part.cframe)
			extent := datatypes.Vector3 {
				(abs(cf.r00) * part.size.x +
					abs(cf.r01) * part.size.y +
					abs(cf.r02) * part.size.z) /
				2,
				(abs(cf.r10) * part.size.x +
					abs(cf.r11) * part.size.y +
					abs(cf.r12) * part.size.z) /
				2,
				(abs(cf.r20) * part.size.x +
					abs(cf.r21) * part.size.y +
					abs(cf.r22) * part.size.z) /
				2,
			}
			a := datatypes.Vector3{cf.x - extent.x, cf.y - extent.y, cf.z - extent.z}
			b := datatypes.Vector3{cf.x + extent.x, cf.y + extent.y, cf.z + extent.z}
			if !found^ {low^ = a; high^ = b; found^ = true}
			low.x = min(low.x, a.x); low.y = min(low.y, a.y); low.z = min(low.z, a.z)
			high.x = max(high.x, b.x); high.y = max(high.y, b.y); high.z = max(high.z, b.z)
		}
		Model_Bounds(child, low, high, found, world_to_bounds)
	}
}

Model_Get_Bounding_Box :: proc(model: ^Model) -> (datatypes.CFrame, datatypes.Vector3) {
	pivot := Model_Get_Pivot(model)
	low, high: datatypes.Vector3
	found := false
	Model_Bounds(&model.object, &low, &high, &found, datatypes.CFrame_Inverse(pivot))
	if !found {return pivot, {}}
	center := datatypes.Vec3_Multiply(datatypes.Vec3_Add(low, high), 0.5)
	return datatypes.CFrame_Mul_CFrame(
		pivot,
		datatypes.CFrame_New_Position(center),
	), datatypes.Vec3_Subtract(high, low)
}

Model_Transform_Children :: proc(
	object: ^Object,
	delta: datatypes.CFrame,
	changed: ^[dynamic]^Object,
	excluded: ^Object = nil,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if child != excluded && Is_A(child, "Part") {
			part := cast(^Part)child
			part.cframe = datatypes.CFrame_Mul_CFrame(delta, part.cframe)
			part.position = {part.cframe.x, part.cframe.y, part.cframe.z}
			Render_Static_Part_Changed(part)
			if changed != nil {append(changed, child)}
		} else if Is_A(child, "Model") {
			model := cast(^Model)child
			model.pivot = datatypes.CFrame_Mul_CFrame(delta, Model_Get_Pivot(model))
			model.pivot_set = true
		}
		Model_Transform_Children(child, delta, changed, excluded)
	}
}

Model_Pivot_To :: proc(model: ^Model, target: datatypes.CFrame) {
	changed: [dynamic]^Object
	defer delete(changed)
	delta := datatypes.CFrame_Mul_CFrame(target, datatypes.CFrame_Inverse(Model_Get_Pivot(model)))
	Model_Transform_Children(&model.object, delta, &changed)
	model.pivot, model.pivot_set = target, true
	if Is_A(&model.object, "CharacterModel") {
		cc := CharacterController_From_Model(cast(^CharacterModel)model)
		if cc != nil {
			if rotation := cast(^RotationController)CharacterController_Find(
				   cc,
				   "RotationController",
			   ); rotation != nil {
				_, yaw, _ := datatypes.CFrame_ToEulerAnglesYXZ(target)
				rotation.yaw = f32(math.to_degrees(yaw))
				rotation.target_yaw = rotation.yaw
			}
		}
	}
	Hierarchy_Touched()

	for part in changed {
		if part.destroyed {continue}
		Object_Fire_Property_Changed(part, "CFrame")
		if !part.destroyed {Object_Fire_Property_Changed(part, "Position")}
	}
}

model_scale_children :: proc(
	object: ^Object,
	center: datatypes.Vector3,
	ratio: f32,
	changed: ^[dynamic]^Object,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		switch {
		case Is_A_Class(child, &Part_Class):
			part := cast(^Part)child
			current := datatypes.Vector3{part.cframe.x, part.cframe.y, part.cframe.z}
			position := datatypes.Vec3_Add(
				center,
				datatypes.Vec3_Multiply(datatypes.Vec3_Subtract(current, center), f64(ratio)),
			)
			part.position = position
			part.cframe.x, part.cframe.y, part.cframe.z = position.x, position.y, position.z
			part.size = datatypes.Vec3_Multiply(part.size, f64(ratio))
			Render_Static_Part_Changed(part)
			append(changed, child)
		case Is_A_Class(child, &Model_Class):
			model := cast(^Model)child
			pivot := Model_Get_Pivot(model)
			pivot.x = center.x + (pivot.x - center.x) * f64(ratio)
			pivot.y = center.y + (pivot.y - center.y) * f64(ratio)
			pivot.z = center.z + (pivot.z - center.z) * f64(ratio)
			model.pivot, model.pivot_set = pivot, true
			model.scale *= ratio
		case Is_A_Class(child, &Attachment_Class):
			attachment := cast(^Attachment)child
			attachment.position = datatypes.Vec3_Multiply(attachment.position, f64(ratio))
			append(changed, child)
		}
		model_scale_children(child, center, ratio, changed)
	}
}

Model_Scale_To :: proc(model: ^Model, scale: f32) -> bool {
	if !(scale > 0) || math.is_inf(scale, 0) {return false}
	if scale == model.scale {return true}
	ratio := scale / model.scale
	if !(ratio > 0) || math.is_inf(ratio, 0) {return false}
	pivot := Model_Get_Pivot(model)
	model.pivot, model.pivot_set = pivot, true
	model.scale = scale
	changed: [dynamic]^Object
	defer delete(changed)
	model_scale_children(&model.object, {pivot.x, pivot.y, pivot.z}, ratio, &changed)
	Hierarchy_Touched()
	Render_3D_Mark_Object_Dirty(&model.object)
	for child in changed {
		if child.destroyed {continue}
		if Is_A_Class(child, &Part_Class) {
			Object_Fire_Property_Changed(child, "Size")
			if !child.destroyed {Object_Fire_Property_Changed(child, "CFrame")}
		}
		if !child.destroyed {Object_Fire_Property_Changed(child, "Position")}
	}
	return true
}

model_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "Pivot", "WorldPivot":
		datatypes.Push_CFrame(L, datatype_registry, Model_Get_Pivot(cast(^Model)object))
	case "PrimaryPart":
		part := Model_Primary_Part(cast(^Model)object)
		Push_Object(L, &part.object if part != nil else nil)
	case "ModelStreamingMode":
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"ModelStreamingMode",
			i64((cast(^Model)object).streaming_mode),
		)
	case "AddPersistentPlayer", "RemovePersistentPlayer", "GetPersistentPlayers":
		vm.PushUserdataMethod(L, key)
	case "MakeJoints",
	     "PivotTo",
	     "PreviewPose",
	     "GetPivot",
	     "GetBoundingBox",
	     "GetExtentsSize",
	     "ScaleTo",
	     "GetScale",
	     "TranslateBy",
	     "GetPrimaryPartCFrame",
	     "SetPrimaryPartCFrame",
	     "MoveTo":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

model_set_pivot :: proc(model: ^Model, frame: datatypes.CFrame) {
	Model_Pivot_To(model, frame)
	if registry := model.signal_registry;
	   !model.destroyed && registry != nil && registry.model_pivoted != nil {
		registry.model_pivoted(registry.network_ownership_ctx, model)
	}
}

model_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	model := cast(^Model)object
	switch key {
	case "Pivot":
		model_set_pivot(model, datatypes.Arg_CFrame(L, index, datatype_registry))
	case "WorldPivot":
		model.pivot = datatypes.Arg_CFrame(L, index, datatype_registry)
		model.pivot_set = true
	case "PrimaryPart":
		if vm.IsNoneOrNil(L, index) {
			model.pivot = Model_Get_Pivot(model)
			model.pivot_set = true
			model.primary_part = nil
			return true
		}
		part := object_from_argument(L, index)
		if part == nil || !Is_A_Class(part, &Part_Class) || !Is_Descendant_Of(part, object) {
			_ = vm.RaiseError(L, "PrimaryPart must be a descendant BasePart")
			return true
		}
		model.primary_part = part
	case "ModelStreamingMode":
		if item := enums.Arg_Item(L, index, enum_registry, "ModelStreamingMode"); item != nil {
			model.streaming_mode = enums.ModelStreamingMode(item.value)
		}
	case:
		return false
	}
	return true
}

model_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	model := cast(^Model)object
	switch method {
	case "AddPersistentPlayer", "RemovePersistentPlayer":
		player := object_from_argument(L, 2)
		if player == nil || !Is_A(player, "Player") {
			return vm.RaiseError(L, fmt.tprintf("%s expects a Player", method)), true
		}
		if object not_in model_persistent_players {
			if method == "RemovePersistentPlayer" {return 0, true}
			model_persistent_players[object] = {}
		}
		list := &model_persistent_players[object]
		for p, i in list {
			if p == player {
				if method == "RemovePersistentPlayer" {unordered_remove(list, i)}
				return 0, true
			}
		}
		if method == "AddPersistentPlayer" {append(list, player)}
		return 0, true
	case "GetPersistentPlayers":
		vm.NewTable(L)
		if list, found := model_persistent_players[object]; found {
			for p, i in list {
				Push_Object(L, p)
				vm.RawSetIndex(L, -2, i + 1)
			}
		}
		return 1, true

	case "MakeJoints":
		return 0, true
	case "MoveTo":
		position := datatypes.Arg_Vector3(L, 2)
		frame := Model_Get_Pivot(model)
		frame.x, frame.y, frame.z = position.x, position.y, position.z
		model_set_pivot(model, frame)
		return 0, true
	case "TranslateBy":
		offset := datatypes.Arg_Vector3(L, 2)
		model_set_pivot(model, datatypes.CFrame_Add_Vector3(Model_Get_Pivot(model), offset))
		return 0, true
	case "GetPrimaryPartCFrame":
		part := Model_Primary_Part(model)
		if part == nil {return vm.RaiseError(L, "Model has no PrimaryPart"), true}
		datatypes.Push_CFrame(L, datatype_registry, part.cframe)
		return 1, true
	case "SetPrimaryPartCFrame":
		part := Model_Primary_Part(model)
		if part == nil {return vm.RaiseError(L, "Model has no PrimaryPart"), true}
		frame := datatypes.Arg_CFrame(L, 2, datatype_registry)
		model_set_pivot(model, datatypes.CFrame_Mul_CFrame(frame, part.pivot_offset))
		return 0, true
	case "PreviewPose":
		return pose_preview_namecall(L, model, datatype_registry)
	case "PivotTo":
		model_set_pivot(cast(^Model)object, datatypes.Arg_CFrame(L, 2, datatype_registry))
		return 0, true
	case "GetPivot":
		datatypes.Push_CFrame(L, datatype_registry, Model_Get_Pivot(cast(^Model)object))
		return 1, true
	case "GetBoundingBox":
		frame, size := Model_Get_Bounding_Box(cast(^Model)object)
		datatypes.Push_CFrame(L, datatype_registry, frame)
		datatypes.Push_Vector3(L, size)
		return 2, true
	case "GetExtentsSize":
		_, size := Model_Get_Bounding_Box(cast(^Model)object)
		datatypes.Push_Vector3(L, size)
		return 1, true
	case "GetScale":
		vm.PushNumber(L, f64((cast(^Model)object).scale))
		return 1, true
	case "ScaleTo":
		if !Model_Scale_To(cast(^Model)object, f32(vm.ArgNumber(L, 2))) {
			return vm.RaiseError(L, "ScaleTo expects a finite positive scale"), true
		}
		return 0, true
	}
	return 0, false
}

model_parallel_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "Pivot",
	     "WorldPivot",
	     "PrimaryPart",
	     "GetPivot",
	     "GetBoundingBox",
	     "GetExtentsSize",
	     "GetScale",
	     "GetPrimaryPartCFrame":
		return model_get(L, object, d, e, key)
	}
	return false
}

model_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "GetPivot", "GetBoundingBox", "GetExtentsSize", "GetScale", "GetPrimaryPartCFrame":
		return model_namecall(L, object, d, e, method)
	}
	return 0, false
}

Register_Model :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Model_Class,
		Model_construct,
		Model_destroy,
		clone = Model_clone,
		get = model_get,
		parallel_get = model_parallel_get,
		set = model_set,
		namecall = model_namecall,
		parallel_namecall = model_parallel_namecall,
		properties = []string{"Pivot", "WorldPivot", "PrimaryPart", "ModelStreamingMode"},
		methods = []string {
			"AddPersistentPlayer",
			"RemovePersistentPlayer",
			"GetPersistentPlayers",
			"MakeJoints",
			"PivotTo",
			"PreviewPose",
			"GetPivot",
			"GetBoundingBox",
			"GetExtentsSize",
			"ScaleTo",
			"GetScale",
			"TranslateBy",
			"GetPrimaryPartCFrame",
			"SetPrimaryPartCFrame",
			"MoveTo",
		},
	)
}
