package datatypes

import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"

push_path2d_control_point :: proc(
	L: ^vm.State,
	binding: ^vm.Userdata_Binding,
	value: Path2DControlPoint,
) {
	push_value(L, binding, value)
}

Push_Path2DControlPoint :: proc(L: ^vm.State, registry: ^Registry, value: Path2DControlPoint) {
	push_path2d_control_point(L, &registry.path2_d_control_point, value)
}

Arg_Path2DControlPoint :: proc(
	L: ^vm.State,
	index: int,
	registry: ^Registry,
) -> Path2DControlPoint {
	return require_path2d_control_point(L, index, &registry.path2_d_control_point)^
}

Is_Path2DControlPoint :: proc(L: ^vm.State, index: int, registry: ^Registry) -> bool {
	return vm.IsUserdataType(L, index, &registry.path2_d_control_point)
}

require_path2d_control_point :: proc(
	L: ^vm.State,
	index: int,
	binding: ^vm.Userdata_Binding,
) -> ^Path2DControlPoint {
	if !vm.IsUserdataType(L, index, binding) {
		_ = vm.RaiseError(L, "expected Path2DControlPoint")
		return nil
	}
	return cast(^Path2DControlPoint)vm.UserdataValue(L, index)
}

// Path2DControlPoint.new(position: UDim2?, leftTangent: UDim2?, rightTangent: UDim2?)
path2d_control_point_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	registry := registry_from_binding(binding)
	if registry == nil {
		return vm.RaiseError(L, "Path2DControlPoint registry is unavailable")
	}

	values: [3]UDim2
	for i in 0 ..< 3 {
		if vm.IsNoneOrNil(L, i + 1) {continue}
		if !vm.IsUserdataType(L, i + 1, &registry.u_dim2) {
			return vm.RaiseError(
				L,
				fmt.tprintf("invalid argument #%d to 'new' (UDim2 expected)", i + 1),
			)
		}
		values[i] = Arg_UDim2(L, i + 1, registry)
	}

	push_path2d_control_point(L, binding, Path2DControlPoint_New(values[0], values[1], values[2]))
	return 1
}

path2d_control_point_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	point := cast(^Path2DControlPoint)value
	registry := registry_from_binding(cast(^vm.Userdata_Binding)ctx)
	if registry == nil {
		return false
	}

	switch key {
	case "Position":
		Push_UDim2(L, registry, point.Position)
	case "LeftTangent":
		Push_UDim2(L, registry, point.LeftTangent)
	case "RightTangent":
		Push_UDim2(L, registry, point.RightTangent)
	case:
		return false
	}
	return true
}

path2d_control_point_equal :: proc(value, other, ctx: rawptr) -> bool {
	return (cast(^Path2DControlPoint)value)^ == (cast(^Path2DControlPoint)other)^
}

path2d_control_point_string :: proc(value, ctx: rawptr) -> string {
	point := cast(^Path2DControlPoint)value
	return fmt.tprintf(
		"{{%g, %g}}, {{%g, %g}}; {{%g, %g}}, {{%g, %g}}; {{%g, %g}}, {{%g, %g}}",
		point.Position.X_Scale,
		point.Position.X_Offset,
		point.Position.Y_Scale,
		point.Position.Y_Offset,
		point.LeftTangent.X_Scale,
		point.LeftTangent.X_Offset,
		point.LeftTangent.Y_Scale,
		point.LeftTangent.Y_Offset,
		point.RightTangent.X_Scale,
		point.RightTangent.X_Offset,
		point.RightTangent.Y_Scale,
		point.RightTangent.Y_Offset,
	)
}

path2d_control_point_destroy :: proc(value, ctx: rawptr) {
	free(cast(^Path2DControlPoint)value)
}

Path2DControlPoint_Luau_Binding :: proc() -> vm.Userdata_Binding {
	return vm.Userdata_Binding {
		name = "Path2DControlPoint",
		get = path2d_control_point_get,
		string = path2d_control_point_string,
		destroy = path2d_control_point_destroy,
		equal = path2d_control_point_equal,
	}
}

Path2DControlPoint_Install_Fields :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding) {
	add_library_function(L, binding, "new", path2d_control_point_new)
}
