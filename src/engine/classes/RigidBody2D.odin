package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"

// Model2D groups 2D objects the way Model does in 3D: a pivot, a
// PrimaryPart and a bounding box. Parts inside stay independent bodies.
// RigidBody2D is a Model2D whose Part2D descendants are welded into one
// rigid assembly by Workspace2D.

Model2D_Class := Class_Info {
	name   = "Model2D",
	parent = &Instance_Class,
}

RigidBody2D_Class := Class_Info {
	name   = "RigidBody2D",
	parent = &Model2D_Class,
}

Model2D :: struct {
	using object: Object,
	pivot:        datatypes.CFrame,
	pivot_set:    bool,
	primary_part: ^Object,
}

RigidBody2D :: Model2D

Model2D_Init :: proc(info: ^Class_Info) -> Model2D {
	return Model2D{object = Object_Init(info), pivot = datatypes.CFrame_Identity}
}

RigidBody2D_Init :: proc() -> RigidBody2D {
	return Model2D_Init(&RigidBody2D_Class)
}

Model2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	model := new(Model2D)
	model^ = Model2D_Init(&Model2D_Class)
	model.name = "Model2D"
	Physics2D_Track_References(&model.object)
	return &model.object
}

RigidBody2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	model := new(Model2D)
	model^ = RigidBody2D_Init()
	model.name = "RigidBody2D"
	Physics2D_Track_References(&model.object)
	return &model.object
}

Model2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Physics2D_Untrack_References(object)
	Object_Destroy(object)
	free(cast(^Model2D)object)
}

Model2D_clone :: proc(source: ^Object, destination: ^Object) {
	src, dst := cast(^Model2D)source, cast(^Model2D)destination
	dst.pivot, dst.pivot_set, dst.primary_part = src.pivot, src.pivot_set, src.primary_part
}

rigidbody2d_context :: proc() -> Class_Step_Context {
	return Class_Step_Context {
		viewport_width = gui_layout_last_width,
		viewport_height = gui_layout_last_height,
	}
}

model2d_bounds :: proc(
	object: ^Object,
	ctx: ^Class_Step_Context,
	lo, hi: ^[2]f32,
	found: ^bool,
) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &Part2D_Class) {
			center, size, angle := Part2D_Resolve_Transform(cast(^Part2D)child, ctx)
			// Rotated parts contribute their rotated corners.
			hw, hh := size[0] * 0.5, size[1] * 0.5
			for corner in ([4][2]f32{{-hw, -hh}, {hw, -hh}, {hw, hh}, {-hw, hh}}) {
				p := center + world2d_rotate(corner, angle)
				if !found^ {lo^, hi^, found^ = p, p, true}
				for i in 0 ..< 2 {lo^[i] = min(lo^[i], p[i]); hi^[i] = max(hi^[i], p[i])}
			}
		}
		model2d_bounds(child, ctx, lo, hi, found)
	}
}

Model2D_Get_Pivot :: proc(model: ^Model2D, ctx: ^Class_Step_Context) -> datatypes.CFrame {
	if model.primary_part != nil && !model.primary_part.destroyed && Is_A_Class(model.primary_part, &Part2D_Class) {
		center, _, angle := Part2D_Resolve_Transform(cast(^Part2D)model.primary_part, ctx)
		return datatypes.CFrame_Mul_CFrame(
			datatypes.CFrame_New_Position({f64(center[0]), f64(center[1]), 0}),
			datatypes.CFrame_Angles(0, 0, f64(angle) * math.PI / 180),
		)
	}
	if model.pivot_set {return model.pivot}
	lo, hi: [2]f32
	found := false
	model2d_bounds(&model.object, ctx, &lo, &hi, &found)
	center := (lo + hi) * 0.5
	return datatypes.CFrame_New_Position({f64(center[0]), f64(center[1]), 0})
}

// Kept for callers that predate Model2D.
RigidBody2D_Get_Pivot :: Model2D_Get_Pivot

model2d_transform :: proc(object: ^Object, delta: datatypes.CFrame, ctx: ^Class_Step_Context) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &Part2D_Class) {
			part := cast(^Part2D)child
			center, _, angle := Part2D_Resolve_Transform(part, ctx)
			target := datatypes.CFrame_Mul_Vector3(delta, {f64(center[0]), f64(center[1]), 0})
			_, _, rz := datatypes.CFrame_ToEulerAnglesXYZ(delta)
			Part2D_Move(
				part,
				[2]f32{f32(target.x), f32(target.y)} - center,
				angle + f32(rz * 180 / math.PI),
			)
			continue
		}
		if Is_A_Class(child, &Model2D_Class) {
			sub := cast(^Model2D)child
			if sub.pivot_set {sub.pivot = datatypes.CFrame_Mul_CFrame(delta, sub.pivot)}
		}
		model2d_transform(child, delta, ctx)
	}
}

model2d_arg_xy_cframe :: proc(L: ^vm.State, index: int, dr: ^datatypes.Registry) -> (datatypes.CFrame, bool) {
	target := datatypes.Arg_CFrame(L, index, dr)
	rx, ry, rz := datatypes.CFrame_ToEulerAnglesXYZ(target)
	ok := abs(rx) <= 0.0001 && abs(ry) <= 0.0001 && abs(target.z) <= 0.0001 &&
		!math.is_nan(target.x) && !math.is_nan(target.y) && !math.is_nan(rz) &&
		!math.is_inf(target.x) && !math.is_inf(target.y) && !math.is_inf(rz)
	return target, ok
}

Model2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	model := cast(^Model2D)object
	switch key {
	case "PivotTo", "GetPivot", "GetBoundingBox", "GetExtentsSize":
		vm.PushUserdataMethod(L, key)
	case "PrimaryPart":
		Push_Object(L, model.primary_part)
	case:
		return false
	}
	return true
}

Model2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	if key != "PrimaryPart" {return false}
	model := cast(^Model2D)object
	if vm.IsNil(L, index) {
		model.primary_part = nil
		return true
	}
	part := object_from_argument(L, index)
	if part == nil || !Is_A_Class(part, &Part2D_Class) {
		_ = vm.RaiseError(L, "PrimaryPart must be a Part2D")
		return true
	}
	model.primary_part = part
	return true
}

Model2D_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if datatype_registry == nil {return 0, false}
	model := cast(^Model2D)object
	ctx := rigidbody2d_context()
	switch method {
	case "PivotTo":
		target, ok := model2d_arg_xy_cframe(L, 2, datatype_registry)
		if !ok {
			return vm.RaiseError(L, "Model2D pivot must be a finite XY transform"), true
		}
		delta := datatypes.CFrame_Mul_CFrame(target, datatypes.CFrame_Inverse(Model2D_Get_Pivot(model, &ctx)))
		model2d_transform(object, delta, &ctx)
		model.pivot, model.pivot_set = target, true
		return 0, true
	case "GetPivot":
		datatypes.Push_CFrame(L, datatype_registry, Model2D_Get_Pivot(model, &ctx))
		return 1, true
	case "GetBoundingBox", "GetExtentsSize":
		lo, hi: [2]f32
		found := false
		model2d_bounds(object, &ctx, &lo, &hi, &found)
		size := hi - lo
		if method == "GetExtentsSize" {
			datatypes.Push_Vector2(L, datatype_registry, {size[0], size[1]})
			return 1, true
		}
		center := (lo + hi) * 0.5
		datatypes.Push_CFrame(L, datatype_registry, datatypes.CFrame_New_Position({f64(center[0]), f64(center[1]), 0}))
		datatypes.Push_Vector2(L, datatype_registry, {size[0], size[1]})
		return 2, true
	}
	return 0, false
}

MODEL2D_METHODS :: []string{"PivotTo", "GetPivot", "GetBoundingBox", "GetExtentsSize"}

Register_Model2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Model2D_Class,
		Model2D_construct,
		Model2D_destroy,
		clone = Model2D_clone,
		get = Model2D_get,
		set = Model2D_set,
		namecall = Model2D_namecall,
		methods = MODEL2D_METHODS,
		properties = []string{"PrimaryPart"},
	)
}

Register_RigidBody2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&RigidBody2D_Class,
		RigidBody2D_construct,
		Model2D_destroy,
		clone = Model2D_clone,
		get = Model2D_get,
		set = Model2D_set,
		namecall = Model2D_namecall,
		methods = MODEL2D_METHODS,
		properties = []string{"PrimaryPart"},
	)
}
