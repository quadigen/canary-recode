package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"

MeshPart_Class := Class_Info {
	name   = "MeshPart",
	parent = &Part_Class,
}

MeshPart :: struct {
	using part:            Part,
	mesh_id:               string,
	mesh_index:            u32,
	texture_id:            string,
	collision_fidelity:    enums.CollisionFidelity,
	native_mesh:           ^kineffi.KineFilamentMesh,
	native_context:        ^kineffi.KineFilamentContext,
	native_mesh_id:        string,
	native_mesh_index:     u32,
	native_mesh_serial:    u64,
	native_watch_epoch:    u64,
	native_watch_revision: u64,
	mesh_content:          datatypes.Content,
	editable_mesh_id:      u32,
	editable_mesh_version: u64,
	native_is_editable:    bool,
	use_part_color:        bool,
	bone_transforms:       [][16]f32,
	bone_transforms_mesh:  ^kineffi.KineFilamentMesh,
}

MeshPart_Init :: proc() -> MeshPart {
	return MeshPart {
		part = Part {
			object = Object_Init(&MeshPart_Class),
			cframe = datatypes.CFrame_Identity,
			color = datatypes.Color3{R = 1, G = 1, B = 1},
			size = datatypes.Vector3{4, 1, 2},
			gravity = PART_DEFAULT_GRAVITY,
			anchored = true,
			can_collide = true,
			can_query = true,
			collision_group = strings.clone("Default"),
			transparency = 0,
			shape = enums.PartType.Block,
			material = enums.Material.SmoothPlastic,
		},
		mesh_id = "",
		texture_id = "",
		collision_fidelity = enums.CollisionFidelity.Default,
	}
}

mesh_part_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	mesh_part := new(MeshPart)
	mesh_part^ = MeshPart_Init()
	mesh_part.name = "MeshPart"

	return &mesh_part.object
}

MeshPart_Release_Native_Mesh :: proc(part: ^MeshPart) {
	if part == nil {return}
	if part.native_mesh != nil && part.native_context != nil {
		CharacterAnimator_Invalidate_Mesh(part)
		if part.signal_registry != nil {
			if descriptor := Find_Class(part.signal_registry, "Animator"); descriptor != nil {
				for o in descriptor.instances {
					a := cast(^Animator)o
					if a.native_mesh == part.native_mesh &&
					   a.native_context == part.native_context {
						Animation_Animator_Release(a)
					}
				}
			}
		}
		Shared_Mesh_Destroy(part.native_context, part.native_mesh)
	}
	part.native_mesh = nil
	part.native_context = nil
	part.native_mesh_serial = Next_Native_Mesh_Serial()
	part.native_is_editable = false
	MeshPart_Reset_Bone_Transforms(part)
}

mesh_part_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	mesh_part := cast(^MeshPart)object

	MeshPart_Release_Native_Mesh(mesh_part)
	delete(mesh_part.mesh_id)
	delete(mesh_part.native_mesh_id)
	delete(mesh_part.texture_id)
	delete(mesh_part.collision_group)
	delete(mesh_part.material_variant)
	delete(mesh_part.mesh_content.uri)

	Object_Destroy(object)
	free(mesh_part)
}

MeshPart_Source_Path :: proc(part: ^MeshPart) -> string {
	if part.mesh_content.uri != "" {return part.mesh_content.uri}
	return part.mesh_id
}

MeshPart_Source_Current :: proc(part: ^MeshPart) -> bool {
	epoch := Mesh_Watch_Epoch()
	if part.native_watch_epoch == epoch {return true}
	if part.native_watch_revision !=
	   Mesh_Watch_Revision(MeshPart_Source_Path(part)) {return false}
	part.native_watch_epoch = epoch
	return true
}

mesh_part_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	mesh_part := cast(^MeshPart)object

	switch key {
	case "UsePartColor":
		if !Is_A_Class(object, &PartOperation_Class) {return false}
		vm.PushBoolean(L, mesh_part.use_part_color)

	case "MeshId":
		vm.PushString(L, mesh_part.mesh_id)

	case "MeshIndex":
		vm.PushNumber(L, f64(mesh_part.mesh_index))

	case "MeshContent":
		datatypes.Push_Content(
			L,
			datatype_registry,
			datatypes.Content_Clone(mesh_part.mesh_content),
		)

	case "TextureId", "TextureID":
		vm.PushString(L, mesh_part.texture_id)

	case "CollisionFidelity":
		if enum_registry == nil {return false}
		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"CollisionFidelity",
			i64(mesh_part.collision_fidelity),
		)

	case:
		return part_get(L, object, datatype_registry, enum_registry, key)
	}

	return true
}

mesh_part_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	mesh_part := cast(^MeshPart)object

	switch key {
	case "UsePartColor":
		if !Is_A_Class(object, &PartOperation_Class) {return false}
		mesh_part.use_part_color = vm.ArgBoolean(L, value_index)

	case "MeshId":
		mesh_id := strings.clone(vm.ArgString(L, value_index))
		MeshPart_Release_Native_Mesh(mesh_part)
		delete(mesh_part.mesh_id)
		mesh_part.mesh_id = mesh_id
		delete(mesh_part.mesh_content.uri)
		mesh_part.mesh_content = datatypes.Content{}
		mesh_part.editable_mesh_id = 0
		mesh_part.editable_mesh_version = 0
		MeshPart_Reset_Bone_Transforms(mesh_part)
		Hierarchy_Touched()

	case "MeshIndex":
		index := vm.ArgNumber(L, value_index)
		if index >= 0 && index <= f64(max(u32)) && mesh_part.mesh_index != u32(index) {
			MeshPart_Release_Native_Mesh(mesh_part)
			mesh_part.mesh_index = u32(index)
			Hierarchy_Touched()
		}

	case "MeshContent":
		content := datatypes.Content_Clone(
			datatypes.Arg_Content(L, value_index, datatype_registry),
		)
		MeshPart_Release_Native_Mesh(mesh_part)
		delete(mesh_part.mesh_content.uri)
		mesh_part.mesh_content = content
		if content.object_kind == 1 {
			mesh_part.editable_mesh_id = content.object_id
		} else {
			mesh_part.editable_mesh_id = 0
		}
		mesh_part.editable_mesh_version = 0
		MeshPart_Reset_Bone_Transforms(mesh_part)
		Hierarchy_Touched()

	case "TextureId", "TextureID":
		texture_id := strings.clone(vm.ArgString(L, value_index))
		delete(mesh_part.texture_id)
		mesh_part.texture_id = texture_id

	case "CollisionFidelity":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "CollisionFidelity")
		if item != nil && mesh_part.collision_fidelity != enums.CollisionFidelity(item.value) {
			mesh_part.collision_fidelity = enums.CollisionFidelity(item.value)
			Hierarchy_Touched()
		}

	case:
		return part_set(L, object, datatype_registry, enum_registry, key, value_index)
	}

	return true
}


mesh_part_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	mesh_part := cast(^MeshPart)object

	switch method {
	case "GetMeshContent":
		datatypes.Push_Content(
			L,
			datatype_registry,
			datatypes.Content_Clone(mesh_part.mesh_content),
		)
		return 1, true
	case "SetMeshContent":
		content := datatypes.Content_Clone(datatypes.Arg_Content(L, 2, datatype_registry))
		MeshPart_Release_Native_Mesh(mesh_part)
		delete(mesh_part.mesh_content.uri)
		mesh_part.mesh_content = content
		if content.object_kind == 1 {
			mesh_part.editable_mesh_id = content.object_id
		} else {
			mesh_part.editable_mesh_id = 0
		}
		mesh_part.editable_mesh_version = 0
		MeshPart_Reset_Bone_Transforms(mesh_part)
		Hierarchy_Touched()
		return 0, true
	case "GetBoneNames",
	     "GetAnimationClips",
	     "GetBoneWorldCFrame",
	     "GetBoneWorldCFrames",
	     "GetBoneTransform",
	     "GetBoneBindTransform",
	     "SetBoneTransforms",
	     "SetBoneTransform",
	     "GetBoneParent":
		return Animation_MeshPart_Namecall(L, mesh_part, datatype_registry, method)
	case:
	}

	return part_namecall(L, object, datatype_registry, enum_registry, method)
}

mesh_part_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^MeshPart)source
	dst := cast(^MeshPart)destination

	delete(dst.mesh_id)
	delete(dst.texture_id)
	delete(dst.mesh_content.uri)

	dst.mesh_id = strings.clone(src.mesh_id)
	dst.mesh_index = src.mesh_index
	dst.texture_id = strings.clone(src.texture_id)
	dst.collision_fidelity = src.collision_fidelity
	dst.mesh_content = datatypes.Content {
		uri         = strings.clone(src.mesh_content.uri),
		object_id   = src.mesh_content.object_id,
		object_kind = src.mesh_content.object_kind,
	}
	dst.editable_mesh_id = src.editable_mesh_id
	dst.editable_mesh_version = src.editable_mesh_version
	dst.native_is_editable = src.native_is_editable
	MeshPart_Reset_Bone_Transforms(dst)
}

mesh_part_parallel_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "MeshId", "MeshIndex", "TextureId", "TextureID", "CollisionFidelity", "UsePartColor":
		return mesh_part_get(L, object, d, e, key)
	}
	return part_parallel_get(L, object, d, e, key)
}

Register_MeshPart :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&MeshPart_Class,
		mesh_part_construct,
		mesh_part_destroy,
		get = mesh_part_get,
		parallel_get = mesh_part_parallel_get,
		parallel_namecall = part_parallel_namecall,
		set = mesh_part_set,
		namecall = mesh_part_namecall,
		clone = mesh_part_clone,
		properties = []string {
			"CollisionFidelity",
			"TextureId",
			"MeshId",
			"MeshIndex",
			"MeshContent",
		},
		methods = []string {
			"ApplyImpulse",
			"GetMeshContent",
			"SetMeshContent",
			"GetBoneNames",
			"GetAnimationClips",
			"GetBoneWorldCFrame",
			"GetBoneWorldCFrames",
			"GetBoneTransform",
			"GetBoneBindTransform",
			"SetBoneTransforms",
			"SetBoneTransform",
			"GetBoneParent",
		},
	)
}
