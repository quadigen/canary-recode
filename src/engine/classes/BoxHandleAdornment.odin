package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"

BoxHandleAdornment_Class := Class_Info {
	name   = "BoxHandleAdornment",
	parent = &ValueBase_Class,
}

BoxHandleAdornment :: struct {
	using object: Object,
	adornee:      ^Object,
	color:        datatypes.Color3,
	enabled:      bool,
}

BoxHandleAdornment_Init :: proc() -> BoxHandleAdornment {
	return BoxHandleAdornment {
		object = Object_Init(&BoxHandleAdornment_Class),
		color = datatypes.Color3{0, 1, 0},
	}
}

BoxHandleAdornment_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	value := new(BoxHandleAdornment)
	value^ = BoxHandleAdornment_Init()
	value.name = "BoxHandleAdornment"
	return &value.object
}

BoxHandleAdornment_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	Object_Destroy(object)
	free(cast(^BoxHandleAdornment)object)
}

BoxHandleAdornment_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	adornment := cast(^BoxHandleAdornment)object
	switch key {
	case "Adornee":
		Push_Object(L, adornment.adornee)
	case "Enabled":
		vm.PushBoolean(L, adornment.enabled)
	case "Color3", "Color":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, adornment.color)
	case:
		return false
	}
	return true
}

BoxHandleAdornment_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	adornment := cast(^BoxHandleAdornment)object
	switch key {
	case "Adornee":
		adornment.adornee = object_from_argument(L, value_index)
	case "Color3", "Color":
		if datatype_registry == nil {return false}
		adornment.color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "Enabled":
		adornment.enabled = vm.ArgBoolean(L, value_index)
	case:
		return false
	}
	return true
}

BoxHandleAdornment_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^BoxHandleAdornment)source
	dst := cast(^BoxHandleAdornment)destination

	dst.adornee = src.adornee
	dst.color = src.color
	dst.enabled = src.enabled
}

BoxHandleAdornment_Mesh_Outline_Item :: proc(
	mesh_part: ^MeshPart,
	filament: ^kineffi.KineFilamentContext,
	color: datatypes.Color3,
) -> (item: kineffi.KineFilamentDrawItem, ready: bool) {
	if mesh_part == nil || filament == nil || mesh_part.native_mesh == nil ||
	   mesh_part.native_context != filament {
		return {}, false
	}

	part := &mesh_part.part
	return kineffi.KineFilamentDrawItem {
		mesh = mesh_part.native_mesh,
		transform = highlight_transform(part),
		flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
		worldPosition = {part.cframe.x, part.cframe.y, part.cframe.z},
		r = color.R,
		g = color.G,
		b = color.B,
		// Render into the isolated silhouette mask, not the main scene.
		// The screen-space composite produces a pixel-width outer ring and
		// discards every pixel inside the mesh (including CSG union surfaces).
		param1 = 1,
		param2 = 3,
		transmission = 1,
		materialKind = kineffi.KINE_MAT_OUTLINE_MASK,
	}, true
}

BoxHandleAdornment_Cloth_Outline_Item :: proc(
	cloth: ^Cloth,
	filament: ^kineffi.KineFilamentContext,
	color: datatypes.Color3,
) -> (item: kineffi.KineFilamentDrawItem, ready: bool) {
	if cloth == nil || filament == nil || cloth.mesh == nil || cloth.mesh_context != filament ||
	   !cloth.initialized || !cloth.enabled {return {}, false}
	pin := Cloth_World_Pin(cloth)
	return kineffi.KineFilamentDrawItem {
		mesh = cloth.mesh,
		transform = Cloth_Surface_Transform(cloth),
		flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
		worldPosition = {pin.x, pin.y, pin.z},
		r = color.R, g = color.G, b = color.B,
		param1 = 1,
		transmission = 1,
		materialKind = kineffi.KINE_MAT_OUTLINE_MASK,
	}, true
}

BoxHandleAdornment_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	if ctx == nil || ctx.renderer == nil || ctx.renderer.Filament == nil {return}
	adornment := cast(^BoxHandleAdornment)object

	target := adornment.adornee
	if target == nil {target = adornment.parent}
	if target == nil || target.destroyed || !adornment.enabled {return}
	if Is_A(target, "Cloth") {
		item, ready := BoxHandleAdornment_Cloth_Outline_Item(
			cast(^Cloth)target, ctx.renderer.Filament, adornment.color,
		)
		if ready {_ = kineffi.Kine_Filament_DrawMeshList(ctx.renderer.Filament, &item, 1)}
		return
	}
	if !Is_A(target, "Part") {return}
	part := cast(^Part)target

	if Is_A(target, "MeshPart") {
		// Use the same imported/editable geometry and local-to-world transform as
		// the MeshPart renderer. A box primitive only traces its Size bounds.
		item, ready := BoxHandleAdornment_Mesh_Outline_Item(
			cast(^MeshPart)target,
			ctx.renderer.Filament,
			adornment.color,
		)
		if ready {
			_ = kineffi.Kine_Filament_DrawMeshList(ctx.renderer.Filament, &item, 1)
		}
		return
	}

	// Ordinary Parts retain the traditional bounding-box handle.
	pad: f64 = 0.05
	cframe := part.cframe
	sx := part.size.x + pad
	sy := part.size.y + pad
	sz := part.size.z + pad
	xf := [16]f64 {
		cframe.r00 * sx,
		cframe.r01 * sy,
		cframe.r02 * sz,
		cframe.x,
		cframe.r10 * sx,
		cframe.r11 * sy,
		cframe.r12 * sz,
		cframe.y,
		cframe.r20 * sx,
		cframe.r21 * sy,
		cframe.r22 * sz,
		cframe.z,
		0,
		0,
		0,
		1,
	}

	kineffi.Kine_Filament_DrawGizmoCube(
		ctx.renderer.Filament,
		&xf[0],
		adornment.color.R,
		adornment.color.G,
		adornment.color.B,
		true,
		0.03,
	)
}

Handle_Adornments_Forget_Adornee :: proc(object: ^Object) {
	if object == nil || object.signal_registry == nil {return}
	registry := object.signal_registry

	if descriptor := Find_Class(registry, "BoxHandleAdornment"); descriptor != nil {
		for instance in descriptor.instances {
			if instance == nil || instance == object {continue}
			adornment := cast(^BoxHandleAdornment)instance
			if adornment.adornee == object {adornment.adornee = nil}
		}
	}
	if descriptor := Find_Class(registry, "SphereHandleAdornment"); descriptor != nil {
		for instance in descriptor.instances {
			if instance == nil || instance == object {continue}
			adornment := cast(^SphereHandleAdornment)instance
			if adornment.adornee == object {adornment.adornee = nil}
		}
	}
	if descriptor := Find_Class(registry, "LineHandleAdornment"); descriptor != nil {
		for instance in descriptor.instances {
			if instance == nil || instance == object {continue}
			adornment := cast(^LineHandleAdornment)instance
			if adornment.adornee == object {adornment.adornee = nil}
		}
	}
	if descriptor := Find_Class(registry, "ConeHandleAdornment"); descriptor != nil {
		for instance in descriptor.instances {
			if instance == nil || instance == object {continue}
			adornment := cast(^ConeHandleAdornment)instance
			if adornment.adornee == object {adornment.adornee = nil}
		}
	}
	if descriptor := Find_Class(registry, "CylinderHandleAdornment"); descriptor != nil {
		for instance in descriptor.instances {
			if instance == nil || instance == object {continue}
			adornment := cast(^CylinderHandleAdornment)instance
			if adornment.adornee == object {adornment.adornee = nil}
		}
	}
}

Register_BoxHandleAdornment :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&BoxHandleAdornment_Class,
		BoxHandleAdornment_construct,
		BoxHandleAdornment_destroy,
		get = BoxHandleAdornment_get,
		set = BoxHandleAdornment_set,
		clone = BoxHandleAdornment_clone,
		_step = BoxHandleAdornment_step,
		_step_phase = .Render_3D,
		properties = []string{"Adornee", "Color3", "Color", "Enabled"},
	)
}
