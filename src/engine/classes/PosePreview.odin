package classes

import datatypes "../datatypes"
import vm "../vm"

// While the animation editor poses a model, its parts stand somewhere else than
// where the project keeps them. Each posed part remembers its resting place
// relative to the part the pose hangs from, and saving, copying and playtests use
// that place, so an autosave in the middle of a pose never moves the model.
Pose_Preview :: struct {
	owner: ^Object,
	root:  ^Part,
	rest:  datatypes.CFrame,
}

Pose_Preview_Rest :: proc(part: ^Part) -> (datatypes.CFrame, bool) {
	if part == nil || part.signal_registry == nil {return {}, false}
	previews := &part.signal_registry.pose_previews
	if len(previews) == 0 {return {}, false}
	entry, found := previews[part]
	if !found {return {}, false}
	return datatypes.CFrame_Mul_CFrame(entry.root.cframe, entry.rest), true
}

pose_preview_place :: proc(part: ^Part, frame: datatypes.CFrame) {
	part.cframe = frame
	part.position = {frame.x, frame.y, frame.z}
	Render_Static_Part_Changed(part)
}

// A part that is going away takes its pose along, and releases the parts that
// were posed around it.
Pose_Preview_Forget :: proc(part: ^Part) {
	if part == nil || part.signal_registry == nil {return}
	previews := &part.signal_registry.pose_previews
	if len(previews) == 0 {return}
	delete_key(previews, part)
	orphans := make([dynamic]^Part, context.temp_allocator)
	for posed, entry in previews {
		if entry.root == part {append(&orphans, posed)}
	}
	for posed in orphans {
		if rest, found := Pose_Preview_Rest(posed); found {pose_preview_place(posed, rest)}
		delete_key(previews, posed)
	}
}

Pose_Preview_Clear :: proc(registry: ^Registry, owner: ^Object) {
	if registry == nil || len(registry.pose_previews) == 0 {return}
	posed := make([dynamic]^Part, context.temp_allocator)
	for part, entry in registry.pose_previews {
		if entry.owner == owner {append(&posed, part)}
	}
	for part in posed {
		if rest, found := Pose_Preview_Rest(part); found {pose_preview_place(part, rest)}
	}
	for part in posed {delete_key(&registry.pose_previews, part)}
}

// Model:PreviewPose(root, parts, frames) shows the parts at the frames, and
// Model:PreviewPose() puts them back.
pose_preview_namecall :: proc(
	L: ^vm.State,
	model: ^Model,
	datatype_registry: ^datatypes.Registry,
) -> (
	i32,
	bool,
) {
	registry := model.signal_registry
	if registry == nil {return 0, true}
	if vm.IsNoneOrNil(L, 2) {
		Pose_Preview_Clear(registry, &model.object)
		return 0, true
	}
	root_object := object_from_argument(L, 2)
	if root_object == nil || !Is_A_Class(root_object, &Part_Class) {
		return vm.RaiseError(L, "PreviewPose expects the part the pose hangs from"), true
	}
	if !vm.IsTable(L, 3) || !vm.IsTable(L, 4) {
		return vm.RaiseError(L, "PreviewPose expects a list of parts and a list of CFrames"), true
	}
	root := cast(^Part)root_object
	if registry.pose_previews == nil {
		registry.pose_previews = make(map[^Part]Pose_Preview)
	}
	for index := 1;; index += 1 {
		_ = vm.RawGetIndex(L, 3, index)
		_ = vm.RawGetIndex(L, 4, index)
		object := vm.IsNoneOrNil(L, -2) ? nil : object_from_argument(L, vm.StackTop(L) - 1)
		if object == nil || !vm.IsUserdataType(L, -1, &datatype_registry.c_frame) {
			vm.Pop(L, 2)
			break
		}
		frame := datatypes.Arg_CFrame(L, -1, datatype_registry)
		vm.Pop(L, 2)
		if object == root_object || object.destroyed || !Is_A_Class(object, &Part_Class) {continue}
		part := cast(^Part)object
		entry, posed := registry.pose_previews[part]
		if !posed || entry.root != root {
			rest := part.cframe
			if posed {rest = datatypes.CFrame_Mul_CFrame(entry.root.cframe, entry.rest)}
			registry.pose_previews[part] = Pose_Preview {
				owner = &model.object,
				root  = root,
				rest  = datatypes.CFrame_Mul_CFrame(datatypes.CFrame_Inverse(root.cframe), rest),
			}
		}
		pose_preview_place(part, frame)
	}
	return 0, true
}
