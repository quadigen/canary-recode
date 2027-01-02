package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"
import "core:strings"

Animation_Class := Class_Info {
	name   = "Animation",
	parent = &Instance_Class,
}
Animation :: struct {
	using object: Object,
	clip_index:   i32,
	clip_name:    string,
	animation_id: string,
	looped:       bool,
	priority:     i32,
	sequence:     ^Object,
}

// The keyframes this animation plays. Without a Source it is the KeyframeSequence
// inside it, which also brings back animations from projects saved before Source was.
Animation_Sequence :: proc(anim: ^Animation) -> ^Object {
	if anim == nil {return nil}
	if Animation_Is_Live(anim.object.signal_registry, "KeyframeSequence", anim.sequence) {
		return anim.sequence
	}
	if anim.clip_name != "" || anim.animation_id != "" {return nil}
	for child in anim.object.children {
		if child != nil && !child.destroyed && Is_A_Class(child, &KeyframeSequence_Class) {
			return child
		}
	}
	return nil
}

animation_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	anim := new(Animation)
	anim.object = Object_Init(&Animation_Class, "Animation")
	return &anim.object
}
animation_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	anim := cast(^Animation)object
	delete(anim.clip_name)
	delete(anim.animation_id)
	Object_Destroy(object)
	free(anim)
}
animation_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	anim := cast(^Animation)object
	switch key {
	case "ClipIndex":
		vm.PushNumber(L, f64(anim.clip_index))
	case "ClipName":
		vm.PushString(L, anim.clip_name)
	case "AnimationId":
		vm.PushString(L, anim.animation_id)
	case "Looped":
		vm.PushBoolean(L, anim.looped)
	case "Priority":
		Animation_Push_Priority(L, enum_registry, anim.priority)
	case "Source":
		if sequence := Animation_Sequence(anim); sequence != nil {
			Push_Object(L, sequence)
		} else {vm.PushNil(L)}
	case:
		return false
	}
	return true
}
animation_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	index: int,
) -> bool {
	anim := cast(^Animation)object
	switch key {
	case "ClipIndex":
		value := vm.ArgNumber(L, index)
		if value < 0 || value > 100000 {return false}
		anim.clip_index = i32(value)
	case "ClipName":
		replacement := strings.clone(vm.ArgString(L, index))
		delete(anim.clip_name)
		anim.clip_name = replacement
	case "AnimationId":
		replacement := strings.clone(vm.ArgString(L, index))
		delete(anim.animation_id)
		anim.animation_id = replacement
	case "Looped":
		anim.looped = vm.ArgBoolean(L, index)
	case "Priority":
		anim.priority = Animation_Arg_Priority(L, enum_registry, index)
	case "Source":
		if vm.IsNil(L, index) {anim.sequence = nil; return true}
		seq := object_from_argument(L, index)
		if seq == nil || !Is_A_Class(seq, &KeyframeSequence_Class) {return false}
		anim.sequence = seq
	case:
		return false
	}
	return true
}
animation_clone :: proc(source, destination: ^Object) {
	src := cast(^Animation)source
	dst := cast(^Animation)destination
	dst.clip_index = src.clip_index
	dst.clip_name = strings.clone(src.clip_name)
	dst.animation_id = strings.clone(src.animation_id)
	dst.looped = src.looped
	dst.priority = src.priority
	dst.sequence = src.sequence
}

Animation_Compile_Key :: proc(
	mesh: ^kineffi.KineFilamentMesh,
	index: i32,
	bone: cstring,
	time: f32,
	cf: datatypes.CFrame,
) {
	mat := [12]f32 {
		f32(cf.x),
		f32(cf.y),
		f32(cf.z),
		f32(cf.r00),
		f32(cf.r01),
		f32(cf.r02),
		f32(cf.r10),
		f32(cf.r11),
		f32(cf.r12),
		f32(cf.r20),
		f32(cf.r21),
		f32(cf.r22),
	}
	_ = kineffi.Kine_Filament_MeshAddAnimationPose(mesh, index, bone, time, &mat[0], 1)
}

Animation_Ease_Steps :: proc(from, to: Joint_Key) -> int {
	steps: int
	switch from.style {
	case .Linear, .Constant:
		return 1
	case .Cubic, .CubicV2:
		steps = 16
	case .Elastic, .Bounce:
		steps = 64
	}
	return clamp(int((to.time - from.time) * 120), 1, steps)
}

Animation_Compile_Channel :: proc(
	mesh: ^kineffi.KineFilamentMesh,
	index: i32,
	channel: Joint_Channel,
) {
	bone := strings.clone_to_cstring(channel.name)
	defer delete(bone)
	for key, i in channel.keys {
		Animation_Compile_Key(mesh, index, bone, key.time, key.cframe)
		if i + 1 == len(channel.keys) {break}
		next := channel.keys[i + 1]
		if key.style == .Constant {
			hold := next.time - max(0.0001, next.time * 0.000001)
			if hold > key.time {Animation_Compile_Key(mesh, index, bone, hold, key.cframe)}
			continue
		}
		steps := Animation_Ease_Steps(key, next)
		for step in 1 ..< steps {
			time := key.time + (next.time - key.time) * f32(step) / f32(steps)
			Animation_Compile_Key(mesh, index, bone, time, joint_key_between(key, next, time))
		}
	}
}
Animation_Compile_Sequence :: proc(
	mesh: ^kineffi.KineFilamentMesh,
	sequence_object: ^Object,
) -> i32 {
	if mesh == nil ||
	   sequence_object == nil ||
	   !Is_A_Class(sequence_object, &KeyframeSequence_Class) {return -1}
	duration: f32 = 0.001
	count := 0
	for child in sequence_object.children {
		if child != nil && !child.destroyed && Is_A_Class(child, &Keyframe_Class) {
			duration = max(duration, (cast(^Keyframe)child).time)
			count += 1
		}
	}
	if count == 0 {return -1}
	clip_name := strings.clone_to_cstring(sequence_object.name)
	index := kineffi.Kine_Filament_MeshCreateAnimation(mesh, clip_name, duration)
	delete(clip_name)
	if index < 0 {return -1}
	if playback := Joint_Playback_Compile(sequence_object); playback != nil {
		for channel in playback.channels {Animation_Compile_Channel(mesh, index, channel)}
		joint_playback_destroy(playback)
	}
	for child in sequence_object.children {
		if child == nil || child.destroyed || !Is_A_Class(child, &Keyframe_Class) {continue}
		key := cast(^Keyframe)child
		key_name := strings.clone_to_cstring(child.name)
		_ = kineffi.Kine_Filament_MeshAddAnimationEvent(mesh, index, key.time, key_name, "", false)
		delete(key_name)
		for item in child.children {
			if item == nil || item.destroyed {continue}
			if Is_A_Class(item, &KeyframeMarker_Class) {
				marker := cast(^KeyframeMarker)item
				marker_name := strings.clone_to_cstring(item.name)
				parameter := strings.clone_to_cstring(marker.value)
				_ = kineffi.Kine_Filament_MeshAddAnimationEvent(
					mesh,
					index,
					max(key.time, ANIMATION_MARKER_START),
					marker_name,
					parameter,
					true,
				)
				delete(marker_name)
				delete(parameter)
			}
		}
	}
	return index
}
Animation_Find_Clip :: proc(mesh: ^kineffi.KineFilamentMesh, anim: ^Animation) -> i32 {
	if mesh == nil || anim == nil {return -1}
	count := kineffi.Kine_Filament_GetMeshAnimationCount(mesh)
	if anim.clip_name != "" {
		for index: i32 = 0; index < count; index += 1 {
			name := kineffi.Kine_Filament_GetMeshAnimationName(mesh, index)
			if name != nil && string(name) == anim.clip_name {return index}
		}
		return -1
	}
	if anim.clip_index < 0 || anim.clip_index >= count {return -1}
	return anim.clip_index
}


Animation_Resolve_Clip :: proc(a: ^Animator, anim: ^Animation) -> i32 {
	mesh := a.native_mesh
	if mesh == nil || anim == nil {return -1}
	if sequence := Animation_Sequence(anim); sequence != nil {
		return Animation_Compile_Sequence(mesh, sequence)
	}
	if anim.animation_id == "" {return Animation_Find_Clip(mesh, anim)}
	if a.imported_sources == nil {a.imported_sources = make(map[string]Animation_Import_Range)}
	span, found := a.imported_sources[anim.animation_id]
	if !found {
		first := kineffi.Kine_Filament_GetMeshAnimationCount(mesh)
		if !Animation_Import_Clips(a.native_context, mesh, anim.animation_id) {return -1}
		span = {first, kineffi.Kine_Filament_GetMeshAnimationCount(mesh) - first}
		a.imported_sources[strings.clone(anim.animation_id)] = span
	}
	if anim.clip_name != "" {
		for i := span.first; i < span.first + span.count; i += 1 {
			name := kineffi.Kine_Filament_GetMeshAnimationName(mesh, i)
			if name != nil && string(name) == anim.clip_name {return i}
		}
		return -1
	}
	if anim.clip_index < 0 || anim.clip_index >= span.count {return -1}
	return span.first + anim.clip_index
}
Register_Animation :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Animation_Class,
		animation_construct,
		animation_destroy,
		get = animation_get,
		set = animation_set,
		clone = animation_clone,
		properties = []string {
			"ClipIndex",
			"ClipName",
			"AnimationId",
			"Looped",
			"Priority",
			"Source",
		},
	)
}
