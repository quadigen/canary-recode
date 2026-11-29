package datatypes

import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:math"

push_color3 :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, value: Color3) {
	push_value(L, binding, value)
}

Push_Color3 :: proc(L: ^vm.State, registry: ^Registry, value: Color3) {
	push_color3(L, &registry.color3, value)
}

Arg_Color3 :: proc(L: ^vm.State, index: int, registry: ^Registry) -> Color3 {
	return require_color3(L, index, &registry.color3)^
}

require_color3 :: proc(L: ^vm.State, index: int, binding: ^vm.Userdata_Binding) -> ^Color3 {
	if !vm.IsUserdataType(L, index, binding) {
		_ = vm.RaiseError(L, "expected Color3")
		return nil
	}
	return cast(^Color3)vm.UserdataValue(L, index)
}

color3_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	push_color3(
		L,
		binding,
		New(
			f32(vm.ArgOptionalNumber(L, 1)),
			f32(vm.ArgOptionalNumber(L, 2)),
			f32(vm.ArgOptionalNumber(L, 3)),
		),
	)
	return 1
}

color3_from_rgb :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	push_color3(
		L,
		binding_from_upvalue(L),
		FromRGB(f32(vm.ArgNumber(L, 1)), f32(vm.ArgNumber(L, 2)), f32(vm.ArgNumber(L, 3))),
	)
	return 1
}

color3_from_hsv :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	push_color3(
		L,
		binding_from_upvalue(L),
		FromHSV(f32(vm.ArgNumber(L, 1)), f32(vm.ArgNumber(L, 2)), f32(vm.ArgNumber(L, 3))),
	)
	return 1
}

color3_from_hex :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	value, ok := FromHex(vm.ArgString(L, 1))
	if !ok {
		return vm.RaiseError(L, "invalid Color3 hex string")
	}
	push_color3(L, binding_from_upvalue(L), value)
	return 1
}

color3_to_hsv :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	color := require_color3(L, 1, binding_from_upvalue(L))
	h, s, v := ToHSV(color^)
	vm.PushNumber(L, f64(h))
	vm.PushNumber(L, f64(s))
	vm.PushNumber(L, f64(v))
	return 3
}

color3_to_rgb :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	color := require_color3(L, 1, binding_from_upvalue(L))
	r, g, b := ToRGB(color^)
	vm.PushNumber(L, f64(r))
	vm.PushNumber(L, f64(g))
	vm.PushNumber(L, f64(b))
	return 3
}

color3_to_hex :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	color := require_color3(L, 1, binding_from_upvalue(L))
	vm.PushString(L, ToHex(color^))
	return 1
}

color3_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	color := cast(^Color3)value
	switch key {
	case "R", "r":
		vm.PushNumber(L, f64(color.R))
	case "G", "g":
		vm.PushNumber(L, f64(color.G))
	case "B", "b":
		vm.PushNumber(L, f64(color.B))
	case "GetLuminance",
	     "GetContrastRatio",
	     "GetContrastingColor",
	     "Lerp",
	     "ToHSV",
	     "ToHex",
	     "ToRGB",
	     "lerp",
	     "toHSV",
	     "toHex",
	     "toRGB",
	     "fromHSV",
	     "fromRGB":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

color3_linear_srgb :: proc(value: f32) -> f64 {
	v := f64(clamp(value, 0, 1))
	return v / 12.92 if v <= 0.04045 else math.pow((v + 0.055) / 1.055, 2.4)
}
color3_luminance :: proc(value: Color3) -> f64 {
	return(
		0.2126 * color3_linear_srgb(value.R) +
		0.7152 * color3_linear_srgb(value.G) +
		0.0722 * color3_linear_srgb(value.B) \
	)
}
color3_contrast :: proc(a, b: Color3) -> f64 {
	x, y := color3_luminance(a), color3_luminance(b)
	return (max(x, y) + 0.05) / (min(x, y) + 0.05)
}

color3_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	color := cast(^Color3)value
	binding := cast(^vm.Userdata_Binding)ctx
	switch method {
	case "GetLuminance":
		vm.PushNumber(L, color3_luminance(color^))
		return 1, true
	case "GetContrastRatio":
		other := require_color3(L, 2, binding)^
		vm.PushNumber(L, color3_contrast(color^, other))
		return 1, true
	case "GetContrastingColor":
		count := vm.StackTop(L)
		best := Color3{0, 0, 0}
		if count == 1 {
			white := Color3{1, 1, 1}
			if color3_contrast(color^, white) > color3_contrast(color^, best) {best = white}
		} else {
			best = require_color3(L, 2, binding)^
			for i in 3 ..= count {
				candidate := require_color3(L, i, binding)^
				if color3_contrast(color^, candidate) >
				   color3_contrast(color^, best) {best = candidate}
			}
		}
		push_color3(L, binding, best)
		return 1, true
	case "Lerp", "lerp":
		goal := require_color3(L, 2, binding)
		push_color3(L, binding, Lerp(color^, goal^, f32(vm.ArgNumber(L, 3))))
		return 1, true
	case "ToHSV", "toHSV":
		h, s, v := ToHSV(color^)
		vm.PushNumber(L, f64(h))
		vm.PushNumber(L, f64(s))
		vm.PushNumber(L, f64(v))
		return 3, true
	case "ToHex", "toHex":
		vm.PushString(L, ToHex(color^))
		return 1, true
	case "ToRGB", "toRGB":
		r, g, b := ToRGB(color^)
		vm.PushNumber(L, f64(r))
		vm.PushNumber(L, f64(g))
		vm.PushNumber(L, f64(b))
		return 3, true
	case "FromHSV", "fromHSV":
		push_color3(
			L,
			binding,
			FromHSV(f32(vm.ArgNumber(L, 2)), f32(vm.ArgNumber(L, 3)), f32(vm.ArgNumber(L, 4))),
		)
		return 1, true
	case "FromRGB", "fromRGB":
		push_color3(
			L,
			binding,
			FromRGB(f32(vm.ArgNumber(L, 2)), f32(vm.ArgNumber(L, 3)), f32(vm.ArgNumber(L, 4))),
		)
		return 1, true
	}
	return 0, false
}

color3_add :: proc(L: ^vm.State, value, ctx: rawptr, self_index, other_index: int) -> bool {
	binding := cast(^vm.Userdata_Binding)ctx
	other := require_color3(L, other_index, binding)
	a := cast(^Color3)value
	push_color3(L, binding, Color3{a.R + other.R, a.G + other.G, a.B + other.B})
	return true
}

color3_subtract :: proc(L: ^vm.State, value, ctx: rawptr, self_index, other_index: int) -> bool {
	binding := cast(^vm.Userdata_Binding)ctx
	other := require_color3(L, other_index, binding)
	a := cast(^Color3)value
	push_color3(L, binding, Color3{a.R - other.R, a.G - other.G, a.B - other.B})
	return true
}

color3_multiply :: proc(L: ^vm.State, value, ctx: rawptr, self_index, other_index: int) -> bool {
	binding := cast(^vm.Userdata_Binding)ctx
	a := cast(^Color3)value
	if vm.IsNumber(L, other_index) {
		scalar := f32(vm.ArgNumber(L, other_index))
		push_color3(L, binding, Color3{a.R * scalar, a.G * scalar, a.B * scalar})
		return true
	}
	other := require_color3(L, other_index, binding)
	push_color3(L, binding, Color3{a.R * other.R, a.G * other.G, a.B * other.B})
	return true
}

color3_divide :: proc(L: ^vm.State, value, ctx: rawptr, self_index, other_index: int) -> bool {
	binding := cast(^vm.Userdata_Binding)ctx
	a := cast(^Color3)value
	if vm.IsNumber(L, other_index) {
		scalar := f32(vm.ArgNumber(L, other_index))
		if self_index == 1 {
			push_color3(L, binding, Color3{a.R / scalar, a.G / scalar, a.B / scalar})
		} else {
			push_color3(L, binding, Color3{scalar / a.R, scalar / a.G, scalar / a.B})
		}
		return true
	}
	other := require_color3(L, other_index, binding)
	push_color3(L, binding, Color3{a.R / other.R, a.G / other.G, a.B / other.B})
	return true
}

color3_negate :: proc(L: ^vm.State, value, ctx: rawptr) -> bool {
	a := cast(^Color3)value
	push_color3(L, cast(^vm.Userdata_Binding)ctx, Color3{-a.R, -a.G, -a.B})
	return true
}

color3_equal :: proc(value, other, ctx: rawptr) -> bool {
	a, b := cast(^Color3)value, cast(^Color3)other
	return a^ == b^
}

color3_string :: proc(value, ctx: rawptr) -> string {
	color := cast(^Color3)value
	return fmt.tprintf("%g, %g, %g", color.R, color.G, color.B)
}

color3_destroy :: proc(value, ctx: rawptr) {
	free(cast(^Color3)value)
}

Color3_Luau_Binding :: proc() -> vm.Userdata_Binding {
	return vm.Userdata_Binding {
		name = "Color3",
		get = color3_get,
		namecall = color3_namecall,
		string = color3_string,
		destroy = color3_destroy,
		add = color3_add,
		subtract = color3_subtract,
		multiply = color3_multiply,
		divide = color3_divide,
		negate = color3_negate,
		equal = color3_equal,
	}
}

Color3_Install_Fields :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding) {
	add_library_function(L, binding, "new", color3_new)
	add_library_function(L, binding, "fromRGB", color3_from_rgb)
	add_library_function(L, binding, "fromHSV", color3_from_hsv)
	add_library_function(L, binding, "fromHex", color3_from_hex)
	add_library_function(L, binding, "toHSV", color3_to_hsv)
	add_library_function(L, binding, "toRGB", color3_to_rgb)
	add_library_function(L, binding, "toHex", color3_to_hex)
	push_color3(L, binding, Color3{1, 1, 1})
	vm.SetField(L, -2, "white")
	push_color3(L, binding, Color3{})
	vm.SetField(L, -2, "black")
}
