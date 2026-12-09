package classes

import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:math"
import "core:strings"

WaterCompartment_Class := Class_Info {
	name   = "WaterCompartment",
	parent = &Instance_Class,
}

WaterCompartment :: struct {
	using object:   Object,
	cframe:         datatypes.CFrame,
	size:           datatypes.Vector3,
	sealed:         bool,
	mesh_id:        string,
	mesh_index:     u32,
	mesh_voxels:    []u8,
	mesh_fill:      f64,
	mesh_revision:  u64,
	mesh_attempted: bool,
}

water_compartment_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	compartment := new(WaterCompartment)
	compartment.object = Object_Init(&WaterCompartment_Class, "WaterCompartment")
	compartment.cframe = datatypes.CFrame_Identity
	compartment.size = {1, 1, 1}
	compartment.sealed = true
	return &compartment.object
}

water_compartment_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	compartment := cast(^WaterCompartment)object
	delete(compartment.mesh_id)
	delete(compartment.mesh_voxels)
	Object_Destroy(object)
	free(compartment)
}

water_compartment_clone :: proc(source, destination: ^Object) {
	src, dst := cast(^WaterCompartment)source, cast(^WaterCompartment)destination
	dst.cframe = src.cframe
	dst.size = src.size
	dst.sealed = src.sealed
	dst.mesh_id = strings.clone(src.mesh_id)
	dst.mesh_index = src.mesh_index
}

water_compartment_invalidate_mesh :: proc(compartment: ^WaterCompartment) {
	delete(compartment.mesh_voxels)
	compartment.mesh_voxels = nil
	compartment.mesh_fill = 0
	compartment.mesh_attempted = false
}

water_compartment_get :: proc(
	L: ^vm.State,
	object: ^Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
) -> bool {
	compartment := cast(^WaterCompartment)object
	switch key {
	case "CFrame":
		if dt == nil {return false}
		datatypes.Push_CFrame(L, dt, compartment.cframe)
	case "Size":
		datatypes.Push_Vector3(L, compartment.size)
	case "Sealed":
		vm.PushBoolean(L, compartment.sealed)
	case "MeshId":
		vm.PushString(L, compartment.mesh_id)
	case "MeshIndex":
		vm.PushNumber(L, f64(compartment.mesh_index))
	case:
		return false
	}
	return true
}

water_compartment_set :: proc(
	L: ^vm.State,
	object: ^Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	compartment := cast(^WaterCompartment)object
	switch key {
	case "CFrame":
		if dt == nil {return false}
		compartment.cframe = datatypes.Arg_CFrame(L, index, dt)
	case "Size":
		size := datatypes.Arg_Vector3(L, index)
		components := [?]f64{size.x, size.y, size.z}
		for axis in components {
			if math.is_nan(axis) || math.is_inf(axis, 0) || axis <= 0 {
				_ = vm.RaiseError(L, "WaterCompartment.Size must have finite, positive components")
				return true
			}
		}
		compartment.size = size
	case "Sealed":
		compartment.sealed = vm.ArgBoolean(L, index)
	case "MeshId":
		uri := strings.clone(vm.ArgString(L, index))
		delete(compartment.mesh_id)
		compartment.mesh_id = uri
		water_compartment_invalidate_mesh(compartment)
	case "MeshIndex":
		value := vm.ArgNumber(L, index)
		if !(value >= 0 && value <= f64(max(u32))) || math.floor(value) != value {
			_ = vm.RaiseError(L, "WaterCompartment.MeshIndex must be a nonnegative integer")
			return true
		}
		if compartment.mesh_index != u32(value) {
			compartment.mesh_index = u32(value)
			water_compartment_invalidate_mesh(compartment)
		}
	case:
		return false
	}
	return true
}

Register_WaterCompartment :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&WaterCompartment_Class,
		water_compartment_construct,
		water_compartment_destroy,
		clone = water_compartment_clone,
		get = water_compartment_get,
		set = water_compartment_set,
		properties = []string{"CFrame", "Size", "Sealed", "MeshId", "MeshIndex"},
	)
}
