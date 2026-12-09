package native_api

import datatypes "../datatypes"
import vm "../vm"
import odin_runtime "base:runtime"
import "core:strings"

native_allocated_strings: map[uintptr]cstring
native_allocated_number_sequences: map[uintptr][]SDK_NumberSequenceKeypoint
native_allocated_color_sequences: map[uintptr][]SDK_ColorSequenceKeypoint

native_field_get :: proc(
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
	kind: Property_Kind,
	address: uintptr,
) -> bool {
	context = odin_runtime.default_context()
	#partial switch kind {
	case .Boolean:
		vm.PushBoolean(L, (cast(^bool)address)^)
	case .Number:
		vm.PushNumber(L, (cast(^f64)address)^)
	case .Integer:
		vm.PushInteger(L, (cast(^i64)address)^)
	case .String:
		value := (cast(^cstring)address)^
		if value == nil {vm.PushString(L, "")} else {vm.PushString(L, string(value))}
	case .Vector3:
		value := (cast(^SDK_Vector3)address)^
		vm.PushVector3(L, value.x, value.y, value.z)
	case .Color3:
		value := (cast(^SDK_Color3)address)^
		datatypes.Push_Color3(
			L,
			datatype_registry,
			datatypes.Color3{R = f32(value.r), G = f32(value.g), B = f32(value.b)},
		)
	case .CFrame:
		value := (cast(^SDK_CFrame)address)^
		datatypes.Push_CFrame(L, datatype_registry, sdk_cframe_to_engine(value))
	case .Vector2:
		value := (cast(^SDK_Vector2)address)^
		datatypes.Push_Vector2(L, datatype_registry, datatypes.Vector2{f32(value.x), f32(value.y)})
	case .UDim:
		value := (cast(^SDK_UDim)address)^
		datatypes.Push_UDim(
			L,
			datatype_registry,
			datatypes.UDim{Scale = f32(value.scale), Offset = f32(value.offset)},
		)
	case .UDim2:
		value := (cast(^SDK_UDim2)address)^
		datatypes.Push_UDim2(
			L,
			datatype_registry,
			datatypes.UDim2 {
				X_Scale = f32(value.x_scale),
				X_Offset = f32(value.x_offset),
				Y_Scale = f32(value.y_scale),
				Y_Offset = f32(value.y_offset),
			},
		)
	case .NumberRange:
		value := (cast(^SDK_NumberRange)address)^
		datatypes.Push_NumberRange(
			L,
			datatype_registry,
			datatypes.NumberRange{Min = f32(value.minimum), Max = f32(value.maximum)},
		)
	case .NumberSequence:
		stored := (cast(^SDK_NumberSequence)address)^
		if stored.count == 0 && stored.keypoints == nil {
			default_value := datatypes.NumberSequence_New(0)
			defer datatypes.NumberSequence_Destroy(default_value)
			datatypes.Push_NumberSequence(L, datatype_registry, default_value)
			return true
		}
		if stored.count < 2 ||
		   stored.count > 65536 ||
		   stored.count > stored.capacity ||
		   stored.keypoints == nil {return false}
		keypoints := make([]datatypes.NumberSequenceKeypoint, int(stored.count))
		for i in 0 ..< int(stored.count) {
			point := stored.keypoints[i]
			keypoints[i] = datatypes.NumberSequenceKeypoint {
				f32(point.time),
				f32(point.value),
				f32(point.envelope),
			}
		}
		datatypes.Push_NumberSequence(
			L,
			datatype_registry,
			datatypes.NumberSequence{Keypoints = keypoints},
		)
		delete(keypoints)
	case .ColorSequence:
		stored := (cast(^SDK_ColorSequence)address)^
		if stored.count == 0 && stored.keypoints == nil {
			default_value := datatypes.ColorSequence_New(datatypes.Color3{})
			defer datatypes.ColorSequence_Destroy(default_value)
			datatypes.Push_ColorSequence(L, datatype_registry, default_value)
			return true
		}
		if stored.count < 2 ||
		   stored.count > 65536 ||
		   stored.count > stored.capacity ||
		   stored.keypoints == nil {return false}
		keypoints := make([]datatypes.ColorSequenceKeypoint, int(stored.count))
		for i in 0 ..< int(stored.count) {
			point := stored.keypoints[i]
			keypoints[i] = datatypes.ColorSequenceKeypoint {
				Time = f32(point.time),
				Value = datatypes.Color3 {
					R = f32(point.value.r),
					G = f32(point.value.g),
					B = f32(point.value.b),
				},
			}
		}
		datatypes.Push_ColorSequence(
			L,
			datatype_registry,
			datatypes.ColorSequence{Keypoints = keypoints},
		)
		delete(keypoints)
	case:
		return false
	}
	return true
}

native_field_set :: proc(
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
	kind: Property_Kind,
	address: uintptr,
	index: int,
) -> bool {
	context = odin_runtime.default_context()
	#partial switch kind {
	case .Boolean:
		if !vm.IsBoolean(L, index) {return false}
		(cast(^bool)address)^ = vm.ArgBoolean(L, index)
	case .Number:
		if vm.TypeOf(L, index) != .Number && vm.TypeOf(L, index) != .Integer {return false}
		(cast(^f64)address)^ = vm.ArgNumber(L, index)
	case .Integer:
		if vm.TypeOf(L, index) != .Integer {return false}
		(cast(^i64)address)^ = vm.ArgInteger(L, index)
	case .String:
		if vm.TypeOf(L, index) != .String {return false}
		native_field_destroy(.String, address)
		copied := strings.clone_to_cstring(vm.ArgString(L, index))
		if native_allocated_strings == nil {
			native_allocated_strings = make(map[uintptr]cstring)
		}
		native_allocated_strings[address] = copied
		(cast(^cstring)address)^ = copied
	case .Vector3:
		if vm.TypeOf(L, index) != .Vector {return false}
		x, y, z := vm.ArgVector3(L, index)
		(cast(^SDK_Vector3)address)^ = SDK_Vector3{x, y, z}
	case .Color3:
		if !vm.IsUserdataType(L, index, &datatype_registry.color3) {return false}
		value := datatypes.Arg_Color3(L, index, datatype_registry)
		(cast(^SDK_Color3)address)^ = SDK_Color3{f64(value.R), f64(value.G), f64(value.B)}
	case .CFrame:
		if !vm.IsUserdataType(L, index, &datatype_registry.c_frame) {return false}
		value := datatypes.Arg_CFrame(L, index, datatype_registry)
		(cast(^SDK_CFrame)address)^ = sdk_cframe_from_engine(value)
	case .Vector2:
		if !vm.IsUserdataType(L, index, &datatype_registry.vector2) {return false}
		value := datatypes.Arg_Vector2(L, index, datatype_registry)
		(cast(^SDK_Vector2)address)^ = SDK_Vector2{f64(value.X), f64(value.Y)}
	case .UDim:
		if !vm.IsUserdataType(L, index, &datatype_registry.u_dim) {return false}
		value := datatypes.Arg_UDim(L, index, datatype_registry)
		(cast(^SDK_UDim)address)^ = SDK_UDim{f64(value.Scale), f64(value.Offset)}
	case .UDim2:
		if !vm.IsUserdataType(L, index, &datatype_registry.u_dim2) {return false}
		value := datatypes.Arg_UDim2(L, index, datatype_registry)
		(cast(^SDK_UDim2)address)^ = SDK_UDim2 {
			f64(value.X_Scale),
			f64(value.X_Offset),
			f64(value.Y_Scale),
			f64(value.Y_Offset),
		}
	case .NumberRange:
		if !vm.IsUserdataType(L, index, &datatype_registry.number_range) {return false}
		value := datatypes.Arg_NumberRange(L, index, datatype_registry)
		(cast(^SDK_NumberRange)address)^ = SDK_NumberRange{f64(value.Min), f64(value.Max)}
	case .NumberSequence:
		if !vm.IsUserdataType(L, index, &datatype_registry.number_sequence) {return false}
		value := datatypes.Arg_NumberSequence(L, index, datatype_registry)
		allocated := make([]SDK_NumberSequenceKeypoint, len(value.Keypoints))
		for keypoint, i in value.Keypoints {
			allocated[i] = SDK_NumberSequenceKeypoint {
				f64(keypoint.Time),
				f64(keypoint.Value),
				f64(keypoint.Envelope),
			}
		}
		if previous, exists := native_allocated_number_sequences[address];
		   exists {delete(previous)}
		if native_allocated_number_sequences ==
		   nil {native_allocated_number_sequences = make(map[uintptr][]SDK_NumberSequenceKeypoint)}
		native_allocated_number_sequences[address] = allocated
		(cast(^SDK_NumberSequence)address)^ = SDK_NumberSequence {
			keypoints = &allocated[0],
			count     = u64(len(allocated)),
			capacity  = u64(len(allocated)),
		}
	case .ColorSequence:
		if !vm.IsUserdataType(L, index, &datatype_registry.color_sequence) {return false}
		value := datatypes.Arg_ColorSequence(L, index, datatype_registry)
		allocated := make([]SDK_ColorSequenceKeypoint, len(value.Keypoints))
		for keypoint, i in value.Keypoints {
			allocated[i] = SDK_ColorSequenceKeypoint {
				time  = f64(keypoint.Time),
				value = SDK_Color3 {
					f64(keypoint.Value.R),
					f64(keypoint.Value.G),
					f64(keypoint.Value.B),
				},
			}
		}
		if previous, exists := native_allocated_color_sequences[address]; exists {delete(previous)}
		if native_allocated_color_sequences ==
		   nil {native_allocated_color_sequences = make(map[uintptr][]SDK_ColorSequenceKeypoint)}
		native_allocated_color_sequences[address] = allocated
		(cast(^SDK_ColorSequence)address)^ = SDK_ColorSequence {
			keypoints = &allocated[0],
			count     = u64(len(allocated)),
			capacity  = u64(len(allocated)),
		}
	case:
		return false
	}
	return true
}

native_field_destroy :: proc(kind: Property_Kind, address: uintptr) {
	#partial switch kind {
	case .String:
		if value, present := native_allocated_strings[address]; present {
			delete(value)
			delete_key(&native_allocated_strings, address)
			(cast(^cstring)address)^ = nil
		}
	case .NumberSequence:
		if value, present := native_allocated_number_sequences[address]; present {
			delete(value)
			delete_key(&native_allocated_number_sequences, address)
			(cast(^SDK_NumberSequence)address)^ = {}
		}
	case .ColorSequence:
		if value, present := native_allocated_color_sequences[address]; present {
			delete(value)
			delete_key(&native_allocated_color_sequences, address)
			(cast(^SDK_ColorSequence)address)^ = {}
		}
	}
}
