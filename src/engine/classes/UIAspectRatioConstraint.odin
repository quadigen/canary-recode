package classes

import "core:math"

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

UIAspectRatioConstraint_Class := Class_Info {
	name   = "UIAspectRatioConstraint",
	parent = &Instance_Class,
}

UIAspectRatioConstraint :: struct {
	using object:  Object,
	aspect_ratio:  f32,
	aspect_type:   enums.AspectType,
	dominant_axis: enums.DominantAxis,
}

UIAspectRatioConstraint_Init :: proc() -> UIAspectRatioConstraint {
	return UIAspectRatioConstraint {
		object = Object_Init(&UIAspectRatioConstraint_Class),
		aspect_ratio = 1,
		aspect_type = .FitWithinMaxSize,
		dominant_axis = .Width,
	}
}

ui_aspect_ratio_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	constraint := new(UIAspectRatioConstraint)
	constraint^ = UIAspectRatioConstraint_Init()
	constraint.name = "UIAspectRatioConstraint"
	Gui_Layout_Mark_Dirty()
	return &constraint.object
}

ui_aspect_ratio_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Gui_Layout_Mark_Dirty()
	Object_Destroy(object)
	free(cast(^UIAspectRatioConstraint)object)
}

ui_aspect_ratio_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	constraint := cast(^UIAspectRatioConstraint)object
	switch key {
	case "AspectRatio":
		vm.PushNumber(L, f64(constraint.aspect_ratio))
	case "AspectType":
		return enums.Push_Item_By_Value(
			L,
			enum_registry,
			"AspectType",
			i64(constraint.aspect_type),
		)
	case "DominantAxis":
		return enums.Push_Item_By_Value(
			L,
			enum_registry,
			"DominantAxis",
			i64(constraint.dominant_axis),
		)
	case:
		return false
	}
	return true
}

ui_aspect_ratio_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	constraint := cast(^UIAspectRatioConstraint)object
	switch key {
	case "AspectRatio":
		ratio := vm.ArgNumber(L, value_index)
		if ratio <= 0 || math.is_nan(ratio) || math.is_inf(ratio, 0) {
			_ = vm.RaiseError(L, "AspectRatio must be a finite positive number")
			return true
		}
		constraint.aspect_ratio = f32(clamp(ratio, 0.00001, 100000))
	case "AspectType":
		constraint.aspect_type = enums.AspectType(
			enums.Arg_Item(L, value_index, enum_registry, "AspectType").value,
		)
	case "DominantAxis":
		constraint.dominant_axis = enums.DominantAxis(
			enums.Arg_Item(L, value_index, enum_registry, "DominantAxis").value,
		)
	case:
		return false
	}
	gui_mark_layout_for(object)
	return true
}

ui_aspect_ratio_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^UIAspectRatioConstraint)source
	dst := cast(^UIAspectRatioConstraint)destination
	dst.aspect_ratio = src.aspect_ratio
	dst.aspect_type = src.aspect_type
	dst.dominant_axis = src.dominant_axis
	Gui_Layout_Mark_Dirty()
}

Register_UIAspectRatioConstraint :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&UIAspectRatioConstraint_Class,
		ui_aspect_ratio_construct,
		ui_aspect_ratio_destroy,
		get = ui_aspect_ratio_get,
		set = ui_aspect_ratio_set,
		clone = ui_aspect_ratio_clone,
		properties = []string{"AspectRatio", "AspectType", "DominantAxis"},
	)
}

GuiObject_Apply_Aspect :: proc(
	constraint: ^UIAspectRatioConstraint,
	width, height: f32,
) -> (
	f32,
	f32,
) {
	if constraint == nil || !(constraint.aspect_ratio > 0) {return width, height}
	ratio := constraint.aspect_ratio
	if constraint.aspect_type == .ScaleWithParentSize {
		if constraint.dominant_axis == .Height {
			return height * ratio, height
		}
		return width, width / ratio
	}
	if width > height * ratio {
		return height * ratio, height
	}
	return width, width / ratio
}
