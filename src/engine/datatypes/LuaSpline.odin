package datatypes

import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"

push_spline :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, value: Spline) {
	push_value(L, binding, value)
}

Push_Spline :: proc(L: ^vm.State, registry: ^Registry, value: Spline) {
	push_spline(L, &registry.spline, Spline_Clone(value))
}

Arg_Spline :: proc(L: ^vm.State, index: int, registry: ^Registry) -> Spline {
	return require_spline(L, index, &registry.spline)^
}

require_spline :: proc(L: ^vm.State, index: int, binding: ^vm.Userdata_Binding) -> ^Spline {
	if !vm.IsUserdataType(L, index, binding) {
		_ = vm.RaiseError(L, "expected Spline")
		return nil
	}
	return cast(^Spline)vm.UserdataValue(L, index)
}

spline_construct :: proc(L: ^vm.State, linear: bool) -> i32 {
	binding := binding_from_upvalue(L)
	if !vm.IsTable(L, 1) {
		return vm.RaiseError(L, "Spline expects a table of Vector3 points")
	}
	count := vm.RawLen(L, 1)
	if count < 2 || count > SPLINE_MAX_POINTS {
		return vm.RaiseError(L, fmt.tprintf("Spline needs between 2 and %d points", SPLINE_MAX_POINTS))
	}
	points := make([]Vector3, count)
	defer delete(points)
	for i in 0 ..< count {
		_ = vm.RawGetIndex(L, 1, i + 1)
		if vm.TypeOf(L, -1) != .Vector {
			vm.Pop(L)
			return vm.RaiseError(L, fmt.tprintf("Spline point %d is not a Vector3", i + 1))
		}
		points[i] = arg_vector3(L, -1)
		vm.Pop(L)
	}
	closed := vm.ArgOptionalBoolean(L, 2, false)
	spline, ok := Spline_New(points, closed, linear)
	if !ok {
		if closed && count < 3 {
			return vm.RaiseError(L, "a closed Spline needs at least 3 points")
		}
		return vm.RaiseError(L, "Spline points must be finite")
	}
	push_spline(L, binding, spline)
	return 1
}

spline_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return spline_construct(L, false)
}

spline_linear :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	return spline_construct(L, true)
}

spline_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	spline := cast(^Spline)value
	switch key {
	case "Points":
		vm.NewTable(L, len(spline.Points), 0)
		for point, i in spline.Points {
			push_vector3(L, point)
			vm.RawSetIndex(L, -2, i + 1)
		}
		vm.SetReadOnly(L, -1)
	case "Closed":
		vm.PushBoolean(L, spline.Closed)
	case "Linear":
		vm.PushBoolean(L, spline.Linear)
	case "Length":
		vm.PushNumber(L, Spline_Length(spline^))
	case "SegmentCount":
		vm.PushNumber(L, f64(Spline_Segment_Count(spline^)))
	case "GetPosition",
	     "GetTangent",
	     "GetCFrame",
	     "GetPositionAtDistance",
	     "GetTangentAtDistance",
	     "GetCFrameAtDistance",
	     "GetDistanceAtT",
	     "GetTAtDistance",
	     "GetClosestPoint",
	     "Sample":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

spline_arg_up :: proc(L: ^vm.State, index: int) -> Vector3 {
	if vm.IsNoneOrNil(L, index) {return {0, 1, 0}}
	return arg_vector3(L, index)
}

spline_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	spline := cast(^Spline)value
	binding := cast(^vm.Userdata_Binding)ctx
	registry := registry_from_binding(binding)
	switch method {
	case "GetPosition":
		push_vector3(L, Spline_Position(spline^, vm.ArgNumber(L, 2)))
	case "GetTangent":
		push_vector3(L, Spline_Tangent(spline^, vm.ArgNumber(L, 2)))
	case "GetCFrame":
		if registry == nil {return 0, false}
		Push_CFrame(L, registry, Spline_CFrame(spline^, vm.ArgNumber(L, 2), spline_arg_up(L, 3)))
	case "GetPositionAtDistance":
		t := Spline_T_At_Distance(spline^, vm.ArgNumber(L, 2))
		push_vector3(L, Spline_Position(spline^, t))
	case "GetTangentAtDistance":
		t := Spline_T_At_Distance(spline^, vm.ArgNumber(L, 2))
		push_vector3(L, Spline_Tangent(spline^, t))
	case "GetCFrameAtDistance":
		if registry == nil {return 0, false}
		t := Spline_T_At_Distance(spline^, vm.ArgNumber(L, 2))
		Push_CFrame(L, registry, Spline_CFrame(spline^, t, spline_arg_up(L, 3)))
	case "GetDistanceAtT":
		vm.PushNumber(L, Spline_Distance_At_T(spline^, vm.ArgNumber(L, 2)))
	case "GetTAtDistance":
		vm.PushNumber(L, Spline_T_At_Distance(spline^, vm.ArgNumber(L, 2)))
	case "GetClosestPoint":
		t, position := Spline_Closest(spline^, arg_vector3(L, 2))
		push_vector3(L, position)
		vm.PushNumber(L, t)
		vm.PushNumber(L, Spline_Distance_At_T(spline^, t))
		return 3, true
	case "Sample":
		count := int(vm.ArgNumber(L, 2))
		if count < 2 || count > SPLINE_MAX_SAMPLES {
			return vm.RaiseError(L, fmt.tprintf("Sample count must be between 2 and %d", SPLINE_MAX_SAMPLES)), true
		}
		length := Spline_Length(spline^)
		last := spline.Closed ? count : count - 1
		vm.NewTable(L, count, 0)
		for i in 0 ..< count {
			distance := length * f64(i) / f64(last)
			push_vector3(L, Spline_Position(spline^, Spline_T_At_Distance(spline^, distance)))
			vm.RawSetIndex(L, -2, i + 1)
		}
	case:
		return 0, false
	}
	return 1, true
}

spline_equal :: proc(value, other, ctx: rawptr) -> bool {
	return Spline_Equal((cast(^Spline)value)^, (cast(^Spline)other)^)
}

spline_string :: proc(value, ctx: rawptr) -> string {
	spline := cast(^Spline)value
	return fmt.tprintf(
		"Spline(%d points%s%s, length %g)",
		len(spline.Points),
		spline.Closed ? ", closed" : "",
		spline.Linear ? ", linear" : "",
		Spline_Length(spline^),
	)
}

spline_destroy :: proc(value, ctx: rawptr) {
	spline := cast(^Spline)value
	Spline_Destroy(spline^)
	free(spline)
}

Spline_Luau_Binding :: proc() -> vm.Userdata_Binding {
	return vm.Userdata_Binding {
		name = "Spline",
		get = spline_get,
		namecall = spline_namecall,
		string = spline_string,
		destroy = spline_destroy,
		equal = spline_equal,
	}
}

Spline_Install_Fields :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding) {
	add_library_function(L, binding, "new", spline_new)
	add_library_function(L, binding, "linear", spline_linear)
}
