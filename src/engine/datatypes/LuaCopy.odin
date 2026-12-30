package datatypes

import vm "../vm"

Copy_Instance_Proc :: proc(ctx: rawptr, from, to: ^vm.State)

Copy_To_VM :: proc(
	registry: ^Registry,
	from, to: ^vm.State,
	binding: ^vm.Userdata_Binding,
	value: rawptr,
	copy_instance: Copy_Instance_Proc,
	ctx: rawptr,
) -> bool {
	if registry == nil || value == nil || binding.owner != registry {return false}
	switch binding {
	case &registry.animated:
		push_value(to, binding, Animated_Clone((cast(^Animated)value)^))
	case &registry.color_sequence:
		push_value(to, binding, ColorSequence_Clone((cast(^ColorSequence)value)^))
	case &registry.content:
		push_value(to, binding, Content_Clone((cast(^Content)value)^))
	case &registry.font:
		push_value(to, binding, Font_Clone((cast(^Font)value)^))
	case &registry.number_sequence:
		push_value(to, binding, NumberSequence_Clone((cast(^NumberSequence)value)^))
	case &registry.path_waypoint:
		push_value(to, binding, PathWaypoint_Clone((cast(^PathWaypoint)value)^))
	case &registry.spline:
		push_value(to, binding, Spline_Clone((cast(^Spline)value)^))
	case &registry.terrain_region:
		push_value(to, binding, terrain_region_clone((cast(^TerrainRegion)value)^))
	case &registry.shared_table:
		push_shared_table(to, binding, Shared_Table_Retain((cast(^^Shared_Table)value)^))
	case &registry.raycast_params:
		params := RaycastParams_Clone((cast(^RaycastParams)value)^)
		copy_instance_references(
			from,
			to,
			params.FilterDescendantsInstances[:],
			copy_instance,
			ctx,
		)
		copy_instance_references(from, to, params.ExcludeInstances[:], copy_instance, ctx)
		copy_instance_references(from, to, params.IncludeInstances[:], copy_instance, ctx)
		push_value(to, binding, params)
	case &registry.overlap_params:
		params := OverlapParams_Clone((cast(^OverlapParams)value)^)
		copy_instance_references(
			from,
			to,
			params.FilterDescendantsInstances[:],
			copy_instance,
			ctx,
		)
		copy_instance_references(from, to, params.ExcludeInstances[:], copy_instance, ctx)
		copy_instance_references(from, to, params.IncludeInstances[:], copy_instance, ctx)
		push_value(to, binding, params)
	case &registry.raycast_result:
		result := (cast(^RaycastResult)value)^
		vm.PushRegistryReference(from, result.InstanceRef)
		copy_instance(ctx, from, to)
		result.InstanceRef = vm.RetainValue(to)
		result.OwnsReference = true
		vm.Pop(to)
		push_value(to, binding, result)
	case &registry.axes:
		push_value(to, binding, (cast(^Axes)value)^)
	case &registry.brick_color:
		push_value(to, binding, (cast(^BrickColor)value)^)
	case &registry.c_frame:
		push_value(to, binding, (cast(^CFrame)value)^)
	case &registry.color3:
		push_value(to, binding, (cast(^Color3)value)^)
	case &registry.color_sequence_keypoint:
		push_value(to, binding, (cast(^ColorSequenceKeypoint)value)^)
	case &registry.date_time:
		push_value(to, binding, (cast(^DateTime)value)^)
	case &registry.dock_widget_plugin_gui_info:
		push_value(to, binding, (cast(^DockWidgetPluginGuiInfo)value)^)
	case &registry.faces:
		push_value(to, binding, (cast(^Faces)value)^)
	case &registry.instance_handle:
		push_value(to, binding, (cast(^InstanceHandle)value)^)
	case &registry.number_range:
		push_value(to, binding, (cast(^NumberRange)value)^)
	case &registry.number_sequence_keypoint:
		push_value(to, binding, (cast(^NumberSequenceKeypoint)value)^)
	case &registry.path2_d_control_point:
		push_value(to, binding, (cast(^Path2DControlPoint)value)^)
	case &registry.physical_properties:
		push_value(to, binding, (cast(^PhysicalProperties)value)^)
	case &registry.quaternion:
		push_value(to, binding, (cast(^Quaternion)value)^)
	case &registry.random:
		push_value(to, binding, (cast(^Random)value)^)
	case &registry.ray:
		push_value(to, binding, (cast(^Ray)value)^)
	case &registry.rect:
		push_value(to, binding, (cast(^Rect)value)^)
	case &registry.region3:
		push_value(to, binding, (cast(^Region3)value)^)
	case &registry.region3int16:
		push_value(to, binding, (cast(^Region3int16)value)^)
	case &registry.security_capabilities:
		push_value(to, binding, (cast(^SecurityCapabilities)value)^)
	case &registry.tween_info:
		push_value(to, binding, (cast(^TweenInfo)value)^)
	case &registry.u_dim:
		push_value(to, binding, (cast(^UDim)value)^)
	case &registry.u_dim2:
		push_value(to, binding, (cast(^UDim2)value)^)
	case &registry.unique_id:
		push_value(to, binding, (cast(^UniqueId)value)^)
	case &registry.vector2:
		push_value(to, binding, (cast(^Vector2)value)^)
	case &registry.vector2int16:
		push_value(to, binding, (cast(^Vector2int16)value)^)
	case &registry.vector3int16:
		push_value(to, binding, (cast(^Vector3int16)value)^)
	case:
		return false
	}
	return true
}

Is_Value_Binding :: proc(registry: ^Registry, binding: ^vm.Userdata_Binding) -> bool {
	return binding != nil && binding.owner == registry
}

copy_instance_references :: proc(
	from, to: ^vm.State,
	references: []Raycast_Instance_Reference,
	copy_instance: Copy_Instance_Proc,
	ctx: rawptr,
) {
	for &reference in references {
		vm.PushRegistryReference(from, reference.lua_ref)
		copy_instance(ctx, from, to)
		reference.lua_ref = vm.RetainValue(to)
		vm.Pop(to)
	}
}
