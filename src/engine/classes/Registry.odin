package classes

import datatypes "../datatypes"
import debuglog "../debuglog"
import enums "../enum"
import guilib "../gui"
import renderer "../renderer"
import signals "../signals"
import target "../target"
import tracy "../util/odin-tracy"
import vm "../vm"
import luauh "../vm/luauh"
import "core:fmt"
import "core:strings"

Renderer_Object :: renderer.RendererObject
Class_Constructor :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object
Class_Constructor_With_Context :: proc(
	ctx: rawptr,
	renderer: ^Renderer_Object,
	data_model: rawptr,
) -> ^Object
Class_Destructor :: proc(object: ^Object, renderer: ^Renderer_Object)
Class_Getter :: proc(
	L: ^vm.State,
	object: ^Object,
	datatypes: ^datatypes.Registry,
	enums: ^enums.Registry,
	key: string,
) -> bool
Class_Setter :: proc(
	L: ^vm.State,
	object: ^Object,
	datatypes: ^datatypes.Registry,
	enums: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool
Class_Namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatypes: ^datatypes.Registry,
	enums: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
)
Class_Render_State :: proc(object: ^Object, key: string) -> (state: [3]f64, known: bool)
Class_Clone :: proc(source: ^Object, destination: ^Object)
Require_Resolver :: proc(L: ^vm.State, path: string, ctx: rawptr) -> bool


Class_Export_Context :: struct {
	L:         ^vm.State,
	object:    ^Object,
	datatypes: ^datatypes.Registry,
	enums:     ^enums.Registry,
	method:    string,
}
Class_Export_Handler :: proc "contextless" (ctx: ^Class_Export_Context) -> i32
Class_Export :: struct {
	name:    string,
	handler: Class_Export_Handler,
}

Find_Export :: proc(descriptor: ^Class_Descriptor, name: string) -> ^Class_Export {
	if descriptor == nil {
		return nil
	}
	for export, index in descriptor.exports {
		if export.name == name {
			return &descriptor.exports[index]
		}
	}
	return nil
}

Class_Step_Phase :: enum {
	Update,
	Render_3D,
	Render_2D,
}

Gui_Render_Transform :: struct {
	object:              ^Object,
	x, y, width, height: f32,
}

Class_Step_Context :: struct {
	L:                        ^vm.State,
	delta_time:               f32,
	renderer:                 ^Renderer_Object,
	data_model:               rawptr,
	viewport_width:           i32,
	viewport_height:          i32,
	gui_overlay:              bool,
	editor_2d_gui_background: bool,
	editor_2d_gui_foreground: bool,
	gui_transform:            Gui_Render_Transform,
	cache_gui:                bool,
	gui_dynamic:              bool,
	gui_recording:            bool,
	world2d_scene:            bool,
	world2d_lights:           []World2D_Light,
	world2d_view:             guilib.Rect,
	world2d_cull:             bool,
}

Class_Step :: proc(object: ^Object, ctx: ^Class_Step_Context)

class_step_batch :: struct {
	first, end: int,
	_step:      Class_Step,
}

class_step_snapshot :: struct {
	objects: [dynamic]^Object,
	batches: [dynamic]class_step_batch,
}

Member_Access :: enum {
	Read,
	Write,
	Call,
}

Member_Security :: struct {
	name:        string,
	access:      Member_Access,
	requirement: vm.Security_Requirement,
}

Property_Read_Security :: proc(
	name: string,
	requirement: vm.Security_Requirement,
) -> Member_Security {
	return Member_Security{name = name, access = .Read, requirement = requirement}
}

Property_Write_Security :: proc(
	name: string,
	requirement: vm.Security_Requirement,
) -> Member_Security {
	return Member_Security{name = name, access = .Write, requirement = requirement}
}

Method_Security :: proc(name: string, requirement: vm.Security_Requirement) -> Member_Security {
	return Member_Security{name = name, access = .Call, requirement = requirement}
}

Class_Descriptor :: struct {
	info:                ^Class_Info,
	construct:           Class_Constructor,
	construct_with_ctx:  Class_Constructor_With_Context,
	construct_ctx:       rawptr,
	destroy:             Class_Destructor,
	get:                 Class_Getter,
	set:                 Class_Setter,
	render_state:        Class_Render_State,
	namecall:            Class_Namecall,
	parallel_get:        Class_Getter,
	parallel_set:        Class_Setter,
	parallel_namecall:   Class_Namecall,
	_step:               Class_Step,
	_step_phase:         Class_Step_Phase,
	creatable:           bool,
	clone:               Class_Clone,
	binding:             vm.Userdata_Binding,
	registry:            ^Registry,
	instances:           [dynamic]^Object,
	properties:          [dynamic]string,
	imported_properties: map[string]Imported_Property,
	methods:             [dynamic]string,
	events:              [dynamic]string,
	member_security:     [dynamic]Member_Security,
	exports:             [dynamic]Class_Export,
}

Pending_Destroy :: struct {
	object:     ^Object,
	descriptor: ^Class_Descriptor,
}

Destroy_Hook :: proc(object: ^Object, ctx: rawptr)

Network_Ownership_Dispatch :: proc(
	ctx: rawptr,
	L: ^vm.State,
	object: ^Object,
	method: string,
) -> (
	i32,
	bool,
)

Remote_Call_Dispatch :: proc(
	ctx: rawptr,
	L: ^vm.State,
	instance: ^Object,
	method: string,
) -> (
	i32,
	bool,
)

Part_Body_Access :: struct {
	get_linear_velocity:       proc(ctx: rawptr, part: ^Object) -> (datatypes.Vector3, bool),
	set_linear_velocity:       proc(ctx: rawptr, part: ^Object, velocity: datatypes.Vector3),
	get_angular_velocity:      proc(ctx: rawptr, part: ^Object) -> (datatypes.Vector3, bool),
	set_angular_velocity:      proc(ctx: rawptr, part: ^Object, velocity: datatypes.Vector3),
	apply_impulse:             proc(
		ctx: rawptr,
		part: ^Object,
		impulse: datatypes.Vector3,
	) -> bool,
	get_assembly_velocity:     proc(ctx: rawptr, part: ^Object) -> (datatypes.Vector3, bool),
	set_assembly_velocity:     proc(
		ctx: rawptr,
		part: ^Object,
		velocity: datatypes.Vector3,
	) -> bool,
	get_mass:                  proc(ctx: rawptr, part: ^Object) -> f64,
	can_collide_with:          proc(ctx: rawptr, part, other: ^Object) -> bool,
	apply_angular_impulse:     proc(
		ctx: rawptr,
		part: ^Object,
		impulse: datatypes.Vector3,
	) -> bool,
	apply_impulse_at_position: proc(
		ctx: rawptr,
		part: ^Object,
		impulse, position: datatypes.Vector3,
	) -> bool,
}

Part_Linear_Velocity :: proc(registry: ^Registry, part: ^Object) -> datatypes.Vector3 {
	if registry == nil || part == nil || registry.part_body.get_linear_velocity == nil {
		return datatypes.Vector3{}
	}
	velocity, _ := registry.part_body.get_linear_velocity(registry.part_body_ctx, part)
	return velocity
}

Part_Assembly_Velocity :: proc(registry: ^Registry, part: ^Object) -> datatypes.Vector3 {
	if registry != nil && part != nil && registry.part_body.get_assembly_velocity != nil {
		velocity, found := registry.part_body.get_assembly_velocity(registry.part_body_ctx, part)
		if found {return velocity}
	}
	return Part_Linear_Velocity(registry, part)
}

Part_Set_Assembly_Velocity :: proc(
	registry: ^Registry,
	part: ^Object,
	velocity: datatypes.Vector3,
) {
	if registry != nil &&
	   part != nil &&
	   registry.part_body.set_assembly_velocity != nil &&
	   registry.part_body.set_assembly_velocity(registry.part_body_ctx, part, velocity) {return}
	Part_Set_Linear_Velocity(registry, part, velocity)
}

Part_Set_Linear_Velocity :: proc(registry: ^Registry, part: ^Object, velocity: datatypes.Vector3) {
	if registry == nil || part == nil || registry.part_body.set_linear_velocity == nil {return}
	registry.part_body.set_linear_velocity(registry.part_body_ctx, part, velocity)
}

Part_Angular_Velocity :: proc(registry: ^Registry, part: ^Object) -> datatypes.Vector3 {
	if registry == nil || part == nil || registry.part_body.get_angular_velocity == nil {
		return datatypes.Vector3{}
	}
	velocity, _ := registry.part_body.get_angular_velocity(registry.part_body_ctx, part)
	return velocity
}

Part_Set_Angular_Velocity :: proc(
	registry: ^Registry,
	part: ^Object,
	velocity: datatypes.Vector3,
) {
	if registry == nil || part == nil || registry.part_body.set_angular_velocity == nil {return}
	registry.part_body.set_angular_velocity(registry.part_body_ctx, part, velocity)
}

Part_Apply_Impulse :: proc(
	registry: ^Registry,
	part: ^Object,
	impulse: datatypes.Vector3,
) -> bool {
	if registry == nil || part == nil || registry.part_body.apply_impulse == nil {return false}
	return registry.part_body.apply_impulse(registry.part_body_ctx, part, impulse)
}

Part_Apply_Angular_Impulse :: proc(
	registry: ^Registry,
	part: ^Object,
	impulse: datatypes.Vector3,
) -> bool {
	if registry == nil ||
	   part == nil ||
	   registry.part_body.apply_angular_impulse == nil {return false}
	return registry.part_body.apply_angular_impulse(registry.part_body_ctx, part, impulse)
}

Part_Apply_Impulse_At_Position :: proc(
	registry: ^Registry,
	part: ^Object,
	impulse, position: datatypes.Vector3,
) -> bool {
	if registry == nil ||
	   part == nil ||
	   registry.part_body.apply_impulse_at_position == nil {return false}
	return registry.part_body.apply_impulse_at_position(
		registry.part_body_ctx,
		part,
		impulse,
		position,
	)
}

Unique_Id_Key :: datatypes.UniqueId

Registry :: struct {
	gui_selected:               ^GuiObject,
	input_modifiers:            bit_set[enums.ModifierKey],
	gui_gamepad_pressed:        ^GuiObject,
	gui_gamepad_owner:          u32,
	gui_navigation_disabled:    bool,
	gui_gamepad_direction:      [2]i32,
	classes:                    [dynamic]^Class_Descriptor,
	classes_by_name:            map[string]^Class_Descriptor,
	enums:                      ^enums.Registry,
	renderer:                   ^Renderer_Object,
	data_model:                 rawptr,
	vm_state:                   ^vm.VM,
	signal_registry:            ^signals.Registry,
	fallback_require_ref:       i32,
	require_resolver:           Require_Resolver,
	require_resolver_ctx:       rawptr,
	require_frames:             map[^vm.State]^Require_Frame_Stack,
	require_waiting:            map[^vm.State]^vm.State,
	require_schedule_retry:     proc(ctx: rawptr, L: ^vm.State),
	require_retry_ctx:          rawptr,
	wait_for_child:             proc(
		ctx: rawptr,
		L: ^vm.State,
		parent: ^Object,
		target: string,
		by_class: bool,
		has_timeout: bool,
		timeout: f64,
	) -> i32,
	wait_for_child_ctx:         rawptr,
	mode:                       target.Mode,
	screen_gui_can_display:     proc(object: ^Object, data_model: rawptr) -> bool,
	localize_text:              proc(
		data_model: rawptr,
		source: string,
		object: ^Object,
	) -> string,
	localization_revision:      u64,
	schema_generation:          u64,
	render_static:              Render_Static_State,
	pending_destroy:            [dynamic]Pending_Destroy,
	collectable_handles_ref:    i32,
	actor_handles_detach:       proc(ctx: rawptr, object: ^Object),
	actor_handles_rebind:       proc(ctx: rawptr, object: ^Object),
	actor_handles_ctx:          rawptr,
	collectable_handle_count:   int,
	step_snapshot:              class_step_snapshot,
	tagged_objects:             map[^Object]bool,
	unique_id_map:              map[Unique_Id_Key]^Object,
	pose_previews:              map[^Part]Pose_Preview,
	tag_added_signals:          map[string]^signals.Signal,
	tag_removed_signals:        map[string]^signals.Signal,
	destroy_hook:               Destroy_Hook,
	destroy_hook_ctx:           rawptr,
	network_ownership:          Network_Ownership_Dispatch,
	network_ownership_ctx:      rawptr,
	model_pivoted:              proc(ctx: rawptr, model: ^Model),
	billboard_occluded:         proc(
		ctx: rawptr,
		part: ^Object,
		origin, target: datatypes.Vector3,
	) -> bool,
	camera_obstruction:         proc(
		ctx: rawptr,
		camera: ^Camera,
		target, desired: datatypes.Vector3,
	) -> datatypes.Vector3,
	camera_subject_part:        proc(ctx: rawptr, subject: ^Object) -> ^Part,
	camera_subject_part_ctx:    rawptr,
	remote_call:                Remote_Call_Dispatch,
	remote_call_ctx:            rawptr,
	part_body:                  Part_Body_Access,
	part_body_ctx:              rawptr,
	mesh_triangles:             Mesh_Triangles_Proc,
	mesh_triangles_ctx:         rawptr,
	custom_class_adopted:       proc(ctx: rawptr, object: ^Object),
	custom_class_adopted_ctx:   rawptr,
	custom_class_defined:       proc(ctx: rawptr, name: string),
	custom_class_defined_ctx:   rawptr,
	custom_class_undefined:     proc(ctx: rawptr, name: string),
	custom_class_undefined_ctx: rawptr,
	retired_classes:            [dynamic]^Class_Descriptor,
	script_languages:           [dynamic]^Script_Language,
	shipped_scripts:         map[[32]u8]string,
	datatypes:                  ^datatypes.Registry,
}

Mesh_Triangles_Proc :: proc(
	ctx: rawptr,
	mesh_part: ^MeshPart,
) -> (
	vertices: []datatypes.Vector3,
	indices: []u32,
	ok: bool,
)

Registry_Init :: proc(
	datatype_registry: ^datatypes.Registry = nil,
	enum_registry: ^enums.Registry = nil,
	renderer: ^Renderer_Object = nil,
	data_model: rawptr = nil,
	signal_registry: ^signals.Registry = nil,
) -> Registry {
	return Registry {
		datatypes = datatype_registry,
		enums = enum_registry,
		renderer = renderer,
		data_model = data_model,
		signal_registry = signal_registry,
		mode = target.current_mode,
	}
}

Set_Data_Model :: proc(registry: ^Registry, data_model: rawptr) {
	datatypes.Font_Enum_Family = TextLabel_Font_Enum_To_Family
	if registry == nil {return}
	registry.data_model = data_model
}

Set_Mode :: proc(registry: ^Registry, mode: target.Mode) {
	if registry == nil {return}
	registry.mode = mode
}

Set_Require_Resolver :: proc(registry: ^Registry, resolver: Require_Resolver, ctx: rawptr) {
	if registry == nil {return}
	registry.require_resolver = resolver
	registry.require_resolver_ctx = ctx
}

Set_Network_Ownership :: proc(
	registry: ^Registry,
	dispatch: Network_Ownership_Dispatch,
	ctx: rawptr,
) {
	if registry == nil {return}
	registry.network_ownership = dispatch
	registry.network_ownership_ctx = ctx
}

Set_Remote_Call :: proc(registry: ^Registry, dispatch: Remote_Call_Dispatch, ctx: rawptr) {
	if registry == nil {return}
	registry.remote_call = dispatch
	registry.remote_call_ctx = ctx
}

Set_Part_Body_Access :: proc(registry: ^Registry, access: Part_Body_Access, ctx: rawptr) {
	if registry == nil {return}
	registry.part_body = access
	registry.part_body_ctx = ctx
}

Can_Access_Member :: proc(
	L: ^vm.State,
	descriptor: ^Class_Descriptor,
	name: string,
	access: Member_Access,
) -> bool {
	if descriptor == nil {
		return true
	}

	for rule in descriptor.member_security {
		if rule.name == name && rule.access == access {
			return vm.ThreadMeetsSecurityRequirement(L, rule.requirement)
		}
	}

	return true
}


parallel_base_method :: proc(method: string) -> bool {
	switch method {
	case "GetActor",
	     "IsA",
	     "IsAncestorOf",
	     "IsDescendantOf",
	     "GetChildren",
	     "GetDescendants",
	     "GetFullName",
	     "FindFirstChild",
	     "FindFirstAncestor",
	     "FindFirstChildOfClass",
	     "FindFirstChildWhichIsA",
	     "FindFirstAncestorOfClass",
	     "FindFirstAncestorWhichIsA",
	     "GetAttribute",
	     "GetAttributes",
	     "HasTag",
	     "GetTags":
		return true
	}
	return false
}

parallel_base_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	object := cast(^Object)value
	switch key {
	case "ClassName",
	     "Name",
	     "Archivable",
	     "CanReplicate",
	     "Parent",
	     "NetworkId",
	     "ReplicationGroup",
	     "ReplicationMode",
	     "UniqueId",
	     "Sandboxed",
	     "IsInSandbox":
		return Object_Get_Property(L, value, ctx, key)
	}
	if parallel_base_method(key) {
		vm.PushUserdataMethod(L, key)
		return true
	}
	if child := Find_First_Child(object, key); child != nil && Object_Is_Accessible(L, child) {
		Push_Object(L, child)
		return true
	}
	return false
}

descriptor_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	return descriptor_read(L, value, ctx, key, false)
}

descriptor_script_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	if descriptor_read(L, value, ctx, key, true) {return true}
	if vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS) {
		return false
	}
	object := cast(^Object)value
	_ = vm.RaiseError(
		L,
		fmt.tprintf("%s is not a valid member of %s %q", key, Get_Class_Name(object), Get_Full_Name(object)),
	)
	return true
}

descriptor_read :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	key: string,
	from_script: bool,
) -> bool {
	descriptor := cast(^Class_Descriptor)ctx
	object := cast(^Object)value

	if object == nil {
		_ = vm.RaiseError(L, "attempt to access a destroyed Instance")
		return true
	}

	if !Object_Is_Accessible(L, object) {
		_ = vm.RaiseError(L, "insufficient security capabilities to access this Instance")
		return true
	}

	if !Can_Access_Member(L, descriptor, key, .Read) {
		_ = vm.RaiseError(L, "insufficient security capabilities to read this member")
		return true
	}

	if vm.ThreadIsParallel(L) {
		if descriptor != nil &&
		   descriptor.parallel_get != nil &&
		   descriptor.parallel_get(
			   L,
			   object,
			   descriptor.registry.datatypes,
			   descriptor.registry.enums,
			   key,
		   ) {
			return true
		}
		if parallel_base_get(L, value, ctx, key) {return true}
		_ = vm.RaiseError(L, "property read requires task.synchronize()")
		return true
	}

	if Custom_Hook_Get(L, object, key) {return true}
	if from_script {
		if owner := custom_private_denied(L, object, key); owner != nil {
			custom_raise_private(L, owner, key)
			return true
		}
	}

	if descriptor != nil &&
	   descriptor.get != nil &&
	   descriptor.get(L, object, descriptor.registry.datatypes, descriptor.registry.enums, key) {
		return true
	}

	if imported_property_get(L, descriptor, object, key) {return true}
	if descriptor != nil && descriptor.namecall != nil && !is_object_method(key) {
		for method in descriptor.methods {
			if method == key {
				vm.PushUserdataMethod(L, key)
				return true
			}
		}
	}
	return Object_Get_Property(L, value, ctx, key)
}

descriptor_has_property :: proc(L: ^vm.State, object: ^Object, ctx: rawptr, key: string) -> bool {
	descriptor := cast(^Class_Descriptor)ctx
	if descriptor == nil {return true}
	switch key {
	case "ClassName",
	     "Name",
	     "Archivable",
	     "CanReplicate",
	     "Parent",
	     "NetworkId",
	     "ReplicationGroup",
	     "ReplicationMode",
	     "UniqueId",
	     "Capabilities",
	     "Sandboxed",
	     "IsInSandbox":
		return true
	}
	for property in descriptor.properties {if property == key {return true}}
	if key in descriptor.imported_properties {return true}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	if Custom_Hook_Get(L, object, key) {return true}
	if descriptor.get != nil &&
	   descriptor.get(L, object, descriptor.registry.datatypes, descriptor.registry.enums, key) {
		return true
	}
	return imported_property_get(L, descriptor, object, key)
}

descriptor_set :: proc(L: ^vm.State, value, ctx: rawptr, key: string, value_index: int) -> bool {
	return descriptor_write(L, value, ctx, key, value_index, false)
}

descriptor_script_set :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	key: string,
	value_index: int,
) -> bool {
	if descriptor_write(L, value, ctx, key, value_index, true) {return true}
	object := cast(^Object)value
	top := vm.StackTop(L)
	known := descriptor_read(L, value, ctx, key, true)
	vm.SetStackTop(L, top)
	problem := "%s is not a valid member of %s %q"
	if known {problem = "%s cannot be set on %s %q"}
	_ = vm.RaiseError(
		L,
		fmt.tprintf(problem, key, Get_Class_Name(object), Get_Full_Name(object)),
	)
	return true
}

descriptor_write :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	key: string,
	value_index: int,
	from_script: bool,
) -> bool {
	object := cast(^Object)value
	if !custom_hooks_enabled ||
	   object == nil ||
	   vm.ThreadIsParallel(L) ||
	   !Object_Is_Accessible(L, object) ||
	   !Can_Access_Member(L, cast(^Class_Descriptor)ctx, key, .Write) {
		return descriptor_set_apply(L, value, ctx, key, value_index, from_script)
	}
	if Custom_Hook_Set(L, object, key, value_index) {return true}
	if !descriptor_set_apply(L, value, ctx, key, value_index, from_script) {return false}
	Custom_Hook_Changed(L, object, key)
	return true
}

descriptor_fire_changed :: proc(
	L: ^vm.State,
	object: ^Object,
	ctx: rawptr,
	key: string,
	before: int,
) {
	if before > 0 {
		top := vm.StackTop(L)
		defer vm.SetStackTop(L, top)
		if descriptor_read(L, object, ctx, key, false) &&
		   vm.StackTop(L) == top + 1 &&
		   vm.ValuesEqual(L, before, top + 1) {return}
	}
	Object_Fire_Property_Changed(object, key, L)
}

descriptor_set_apply :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	key: string,
	value_index: int,
	from_script: bool,
) -> bool {
	descriptor := cast(^Class_Descriptor)ctx
	object := cast(^Object)value
	if object == nil {
		_ = vm.RaiseError(L, "attempt to access a destroyed Instance")
		return true
	}

	if !Object_Is_Accessible(L, object) {
		_ = vm.RaiseError(L, "insufficient security capabilities to access this Instance")
		return true
	}

	if !Can_Access_Member(L, descriptor, key, .Write) {
		_ = vm.RaiseError(L, "insufficient security capabilities to write this member")
		return true
	}

	if vm.ThreadIsParallel(L) {

		if descriptor != nil &&
		   descriptor.parallel_set != nil &&
		   descriptor.parallel_set(
			   L,
			   object,
			   descriptor.registry.datatypes,
			   descriptor.registry.enums,
			   key,
			   value_index,
		   ) {
			return true
		}
		_ = vm.RaiseError(L, "Instance writes require task.synchronize()")
		return true
	}

	value_index := value_index
	watched := Object_Has_Changed_Signal(object) || Object_Find_Property_Signal(object, key) != nil
	before := 0
	if watched && vm.CheckStack(L, 8) {
		if value_index < 0 {value_index = vm.StackTop(L) + value_index + 1}
		top := vm.StackTop(L)
		if descriptor_read(L, value, ctx, key, false) && vm.StackTop(L) == top + 1 {
			before = top + 1
		} else {
			vm.SetStackTop(L, top)
		}
	}
	defer if before > 0 {vm.SetStackTop(L, before - 1)}

	private := custom_find_private(object, key) != nil
	if private && from_script {
		if owner := custom_private_denied(L, object, key); owner != nil {
			custom_raise_private(L, owner, key)
			return true
		}
	}


	if key == "Visible" &&
	   Is_A_Class(object, &GuiObject_Class) &&
	   (cast(^GuiObject)object).visible ==
		   (!vm.IsNil(L, value_index) && vm.ArgBoolean(L, value_index)) {
		return true
	}

	camera := cast(^Camera)object if Is_A_Class(object, &Camera_Class) else nil
	camera_pose: datatypes.CFrame
	camera_fov: f32
	if camera != nil {
		camera_pose = camera.CFrame
		camera_fov = camera.field_of_view
	}
	render_before: [3]f64
	render_known := false
	if descriptor != nil && descriptor.render_state != nil {
		render_before, render_known = descriptor.render_state(object, key)
	}
	gui_revision := Gui_Render_Revision()
	if descriptor != nil &&
	   descriptor.set != nil &&
	   descriptor.set(
		   L,
		   object,
		   descriptor.registry.datatypes,
		   descriptor.registry.enums,
		   key,
		   value_index,
	   ) {
		if (key == "Text" && Is_A_Class(object, &TextBox_Class)) ||
		   (key == "CanvasPosition" && Is_A_Class(object, &ScrollingFrame_Class)) {
			return true
		}


		if render_known {
			after, known := descriptor.render_state(object, key)
			if known && after == render_before {
				descriptor_fire_changed(L, object, ctx, key, before)
				return true
			}
		}

		surfacegui_mark_dirty_for(object)

		switch key {
		case "Position",
		     "Size",
		     "AnchorPoint",
		     "Visible",
		     "ZIndex",
		     "Rotation",
		     "BackgroundTransparency",
		     "BackgroundColor3":
			if Gui_Render_Revision() != gui_revision || !Is_A_Class(object, &GuiObject_Class) {
				gui_invalidate_draw(object)
			}
		case "Text":
			if Gui_Render_Revision() != gui_revision ||
			   !(Is_A_Class(object, &TextLabel_Class) || Is_A_Class(object, &TextButton_Class)) {
				gui_invalidate_draw(object)
			}
		case:
			gui_invalidate_draw(object)
		}
		if !Is_A(object, "GuiObject") &&
		   !(key == "Value" && Is_A_Class(object, &ValueBase_Class)) &&
		   !(camera != nil &&
				   ((key == "CFrame" && camera.CFrame == camera_pose) ||
						   (key == "FieldOfView" && camera.field_of_view == camera_fov))) {
			Render_3D_Mark_Object_Dirty(object)
		}

		if !private {descriptor_fire_changed(L, object, ctx, key, before)}
		return true
	}

	if imported_property_set(L, descriptor, object, key, value_index) ||
	   Object_Set_Property(L, value, ctx, key, value_index) {
		surfacegui_mark_dirty_for(object)
		gui_invalidate_draw(object)
		if !Is_A(object, "GuiObject") &&
		   !(key == "Value" && Is_A_Class(object, &ValueBase_Class)) &&
		   !(camera != nil &&
				   ((key == "CFrame" && camera.CFrame == camera_pose) ||
						   (key == "FieldOfView" && camera.field_of_view == camera_fov))) {
			Render_3D_Mark_Object_Dirty(object)
		}

		descriptor_fire_changed(L, object, ctx, key, before)
		return true
	}

	return false
}

append_properties :: proc(
	registry: ^Registry,
	class: ^Class_Info,
	result: ^[dynamic]string,
	include_imported := true,
) {
	if registry == nil || class == nil {
		return
	}

	append_properties(registry, class.parent, result, include_imported)

	descriptor := Find_Class(registry, class.name)
	if descriptor == nil {
		return
	}

	for property in descriptor.properties {
		if !include_imported && property in descriptor.imported_properties {continue}
		append(result, property)
	}
}

Get_Properties :: proc(registry: ^Registry, object: ^Object) -> [dynamic]string {
	result: [dynamic]string

	if registry == nil || object == nil {
		return result
	}

	append_properties(registry, object.class, &result)

	return result
}

Class_Property_List :: proc(
	registry: ^Registry,
	class_name: string,
	include_imported := true,
) -> [dynamic]string {
	result: [dynamic]string

	if registry == nil {
		return result
	}

	descriptor := Find_Class(registry, class_name)
	if descriptor == nil {
		return result
	}

	append_properties(registry, descriptor.info, &result, include_imported)

	return result
}


Class_Member_Entry :: struct {
	name:  string,
	owner: string,
}


Class_Member_List :: enum {
	Properties,
	Methods,
	Events,
}


descriptor_member_list :: proc(
	descriptor: ^Class_Descriptor,
	list: Class_Member_List,
) -> [dynamic]string {
	switch list {
	case .Properties:
		return descriptor.properties
	case .Methods:
		return descriptor.methods
	case .Events:
		return descriptor.events
	}
	return nil
}


Collect_Class_Members :: proc(
	registry: ^Registry,
	class_name: string,
	list: Class_Member_List,
) -> [dynamic]Class_Member_Entry {
	result: [dynamic]Class_Member_Entry

	if registry == nil {
		return result
	}

	descriptor := Find_Class(registry, class_name)
	if descriptor == nil {
		return result
	}


	chain: [dynamic]^Class_Info
	class := descriptor.info
	for class != nil {
		append(&chain, class)
		class = class.parent
	}
	defer delete(chain)

	for index := len(chain) - 1; index >= 0; index -= 1 {
		owner_class := chain[index]
		owner := Find_Class(registry, owner_class.name)
		if owner == nil {
			continue
		}

		for name in descriptor_member_list(owner, list) {
			shadowed := false
			for &entry in result {
				if entry.name == name {
					entry.owner = owner_class.name
					shadowed = true
					break
				}
			}
			if !shadowed {
				append(&result, Class_Member_Entry{name = name, owner = owner_class.name})
			}
		}
	}

	return result
}

descriptor_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {

	descriptor := cast(^Class_Descriptor)ctx
	object := cast(^Object)value

	if object == nil {


		if method == "IsA" && descriptor != nil {
			vm.PushBoolean(L, class_has_name(descriptor.info, vm.ArgString(L, 2)))
			return 1, true
		}
		return vm.RaiseError(L, "attempt to access a destroyed Instance"), true
	}

	if !Object_Is_Accessible(L, object) {
		return vm.RaiseError(L, "insufficient security capabilities to access this Instance"), true
	}

	if !Can_Access_Member(L, descriptor, method, .Call) {
		return vm.RaiseError(L, "insufficient security capabilities to call this member"), true
	}


	if vm.ThreadIsParallel(L) {
		if descriptor != nil && descriptor.parallel_namecall != nil {
			count, handled := descriptor.parallel_namecall(
				L,
				object,
				descriptor.registry.datatypes,
				descriptor.registry.enums,
				method,
			)
			if handled {return count, true}
		}
		if parallel_base_method(method) {
			return Object_Namecall(L, value, ctx, method)
		}
		return vm.RaiseError(L, "method requires task.synchronize()"), true
	}

	if count, hooked := Custom_Hook_Namecall(L, object, method); hooked {return count, true}

	if descriptor.registry != nil && descriptor.registry.network_ownership != nil {
		switch method {
		case "SetNetworkOwner",
		     "GetNetworkOwner",
		     "SetNetworkOwnershipAuto",
		     "GetNetworkOwnershipStatus",
		     "CanSetNetworkOwnership":
			result_count, handled := descriptor.registry.network_ownership(
				descriptor.registry.network_ownership_ctx,
				L,
				object,
				method,
			)
			if handled {
				return result_count, true
			}
		}
	}

	if descriptor.registry != nil && descriptor.registry.remote_call != nil {
		switch method {
		case "FireServer",
		     "FireClient",
		     "FireAllClients",
		     "InvokeServer",
		     "InvokeClient",
		     "InvokeClients":
			result_count, handled := descriptor.registry.remote_call(
				descriptor.registry.remote_call_ctx,
				L,
				object,
				method,
			)
			if handled {
				return result_count, true
			}
		}
	}

	if descriptor != nil && descriptor.namecall != nil {
		result_count, handled := descriptor.namecall(
			L,
			object,
			descriptor.registry.datatypes,
			descriptor.registry.enums,
			method,
		)
		if handled {
			return result_count, true
		}
	}

	return Object_Namecall(L, value, ctx, method)
}

descriptor_string :: proc(value, ctx: rawptr) -> string {
	return To_String(cast(^Object)value)
}

descriptor_destroy :: proc(value, ctx: rawptr) {
	descriptor := cast(^Class_Descriptor)ctx
	object := cast(^Object)value

	if object.collectable != 0 && descriptor != nil && descriptor.registry != nil {
		// The garbage collector is running, so destroying has to wait for the next step.
		object.destroyed = true
		append(&descriptor.registry.pending_destroy, Pending_Destroy{object, descriptor})
		return
	}

	if descriptor != nil {
		for instance, index in descriptor.instances {
			if instance == object {
				ordered_remove(&descriptor.instances, index)
				break
			}
		}
	}

	if descriptor != nil && descriptor.registry != nil {
		unique_id_forget(descriptor.registry, object)
		if descriptor.registry.renderer != nil &&
		   descriptor.registry.renderer.ActiveCamera == object {
			descriptor.registry.renderer.ActiveCamera = nil
		}
		if descriptor.registry.destroy_hook != nil {
			descriptor.registry.destroy_hook(object, descriptor.registry.destroy_hook_ctx)
		}
		if Is_A_Class(object, &Part_Class) {
			ProjectedDecal_Forget_Part(descriptor.registry, cast(^Part)object)
		}
		Custom_Class_Forget_Placeholder(object)
		Sandbox_Forget_Object(object)
	}

	Audio_Object_Released(object)
	Physics2D_Object_Released(object)
	Model_Object_Released(object)

	if descriptor != nil && descriptor.destroy != nil {
		descriptor.destroy(object, descriptor.registry.renderer)
	}
}

Register_Class :: proc(
	registry: ^Registry,
	info: ^Class_Info,
	construct: Class_Constructor,
	destroy: Class_Destructor,
	creatable := true,
	get: Class_Getter = nil,
	set: Class_Setter = nil,
	namecall: Class_Namecall = nil,
	_step: Class_Step = nil,
	_step_phase: Class_Step_Phase = .Render_2D,
	clone: Class_Clone = nil,
	properties: []string = nil,
	methods: []string = nil,
	events: []string = nil,
	member_security: []Member_Security = nil,
	construct_with_ctx: Class_Constructor_With_Context = nil,
	construct_ctx: rawptr = nil,
	exports: []Class_Export = nil,
	parallel_get: Class_Getter = nil,
	parallel_set: Class_Setter = nil,
	parallel_namecall: Class_Namecall = nil,
	render_state: Class_Render_State = nil,
) {
	assert(registry != nil)
	assert(info != nil)
	assert(construct != nil)
	assert(destroy != nil)

	descriptor := new(Class_Descriptor)
	descriptor^ = Class_Descriptor {
		info               = info,
		construct          = construct,
		construct_with_ctx = construct_with_ctx,
		construct_ctx      = construct_ctx,
		destroy            = destroy,
		get                = get,
		set                = set,
		render_state       = render_state,
		namecall           = namecall,
		parallel_get       = parallel_get,
		parallel_set       = parallel_set,
		parallel_namecall  = parallel_namecall,
		_step              = _step,
		_step_phase        = _step_phase,
		creatable          = creatable,
		clone              = clone,
		registry           = registry,
	}

	for property in properties {
		append(&descriptor.properties, property)
	}

	register_imported_properties(descriptor)

	for method in methods {
		append(&descriptor.methods, method)
	}

	for event in events {
		append(&descriptor.events, event)
	}

	for rule in member_security {
		append(&descriptor.member_security, rule)
	}

	for entry in exports {
		append(&descriptor.exports, Class_Export{name = entry.name, handler = entry.handler})
	}

	descriptor.binding = vm.Userdata_Binding {
		name     = "Instance",
		ctx      = descriptor,
		get      = descriptor_script_get,
		set      = descriptor_script_set,
		namecall = descriptor_namecall,
		string   = descriptor_string,
		destroy  = descriptor_destroy,
	}

	append(&registry.classes, descriptor)
	registry.schema_generation += 1

	if info.name not_in registry.classes_by_name {registry.classes_by_name[info.name] = descriptor}

	Class_Register_Ancestors(info)
}

Member_Requirement :: proc(
	descriptor: ^Class_Descriptor,
	name: string,
	access: Member_Access,
) -> vm.Security_Requirement {
	if descriptor == nil {
		return vm.SECURITY_REQUIREMENT_NONE
	}

	for rule in descriptor.member_security {
		if rule.name == name && rule.access == access {
			return rule.requirement
		}
	}

	return vm.SECURITY_REQUIREMENT_NONE
}

Find_Class :: proc(registry: ^Registry, name: string) -> ^Class_Descriptor {
	if registry == nil {
		return nil
	}

	return registry.classes_by_name[name]
}


Unregister_Class :: proc(registry: ^Registry, descriptor: ^Class_Descriptor) {
	if registry == nil || descriptor == nil {
		return
	}

	for entry, index in registry.classes {
		if entry == descriptor {
			ordered_remove(&registry.classes, index)
			break
		}
	}
	registry.schema_generation += 1
	name := descriptor.info.name
	if registry.classes_by_name[name] == descriptor {
		delete_key(&registry.classes_by_name, name)
		for entry in registry.classes {
			if entry.info.name == name {
				registry.classes_by_name[entry.info.name] = entry
				break
			}
		}
	}

	delete(descriptor.instances)
	delete(descriptor.properties)
	delete(descriptor.imported_properties)
	delete(descriptor.methods)
	delete(descriptor.events)
	delete(descriptor.member_security)
	delete(descriptor.exports)
	binding := descriptor.binding
	descriptor^ = Class_Descriptor {
		info     = &Object_Class,
		registry = registry,
		binding  = binding,
	}
	append(&registry.retired_classes, descriptor)
}

Class_Count :: proc(registry: ^Registry) -> int {
	if registry == nil {
		return 0
	}
	return len(registry.classes)
}

Clone_Class_State :: proc(
	registry: ^Registry,
	info: ^Class_Info,
	source: ^Object,
	destination: ^Object,
) {
	if registry == nil || info == nil {
		return
	}


	if info.parent != nil {
		Clone_Class_State(registry, info.parent, source, destination)
	}

	descriptor := Find_Class(registry, info.name)

	if descriptor != nil && descriptor.clone != nil {
		descriptor.clone(source, destination)
	}
}

Push_New :: proc(
	registry: ^Registry,
	vm_state: ^vm.VM,
	class_name: string,
	require_creatable := true,
) -> (
	^Object,
	bool,
) {
	descriptor := Find_Class(registry, class_name)
	if descriptor == nil || (require_creatable && !descriptor.creatable) {
		when #config(KINE_ANDROID, false) {
			registered := 0
			if registry != nil {registered = len(registry.classes)}
			debuglog.Log(
				fmt.tprintf(
					"Push_New(%q): no descriptor (require_creatable=%v), classes registered=%d",
					class_name,
					require_creatable,
					registered,
				),
			)
		}
		return nil, false
	}

	object: ^Object

	if descriptor.construct_with_ctx != nil {
		object = descriptor.construct_with_ctx(
			descriptor.construct_ctx,
			registry.renderer,
			registry.data_model,
		)
	} else {
		object = descriptor.construct(registry.renderer, registry.data_model)
	}

	if object == nil {
		when #config(KINE_ANDROID, false) {
			debuglog.Log_Error(
				fmt.tprintf(
					"Push_New(%q): constructor returned nil (construct_with_ctx=%v)",
					class_name,
					descriptor.construct_with_ctx != nil,
				),
			)
		}
		return nil, false
	}

	object.signal_registry = registry

	vm.PushUserdata(vm_state, object, &descriptor.binding)
	object.handle_binding = &descriptor.binding
	object.lua_ref = vm.RetainValue(vm_state.L)
	append(&descriptor.instances, object)
	registry.unique_id_map[object.unique_id] = object

	return object, true
}


unique_id_forget :: proc(registry: ^Registry, object: ^Object) {
	if registry.unique_id_map[object.unique_id] == object {
		delete_key(&registry.unique_id_map, object.unique_id)
	}
}

Set_Unique_Id :: proc(registry: ^Registry, object: ^Object, id: datatypes.UniqueId) {
	existing := registry.unique_id_map[id]
	if existing != nil && existing != object && !existing.destroyed {return}
	unique_id_forget(registry, object)
	object.unique_id = id
	registry.unique_id_map[id] = object
}

Flush_Pending_Destroy :: proc(registry: ^Registry) {
	if registry == nil || len(registry.pending_destroy) == 0 {
		return
	}

	tracy.ZoneNC("Flush Pending Instance Destruction", 0xD08770)
	pending := registry.pending_destroy
	registry.pending_destroy = nil

	for pending_destroy in pending {
		if pending_destroy.object == nil || pending_destroy.descriptor == nil {
			continue
		}

		object := pending_destroy.object
		descriptor := pending_destroy.descriptor

		for instance, index in descriptor.instances {
			if instance == object {
				ordered_remove(&descriptor.instances, index)
				break
			}
		}
		unique_id_forget(registry, object)

		if descriptor.registry != nil &&
		   descriptor.registry.renderer != nil &&
		   descriptor.registry.renderer.ActiveCamera == object {
			descriptor.registry.renderer.ActiveCamera = nil
		}

		if Is_A_Class(object, &Part_Class) {
			for candidate in registry.classes {
				if !Is_Class_A(candidate.info, &Model_Class) {continue}
				for instance in candidate.instances {
					model := cast(^Model)instance
					if model.primary_part == object {model.primary_part = nil}
				}
			}
		}
		if registry.destroy_hook != nil {
			registry.destroy_hook(object, registry.destroy_hook_ctx)
		}
		if Is_A_Class(
			object,
			&Part_Class,
		) {ProjectedDecal_Forget_Part(registry, cast(^Part)object)}
		Custom_Class_Forget_Placeholder(object)
		Sandbox_Forget_Object(object)

		Audio_Object_Released(object)
		Physics2D_Object_Released(object)
		Model_Object_Released(object)

		if descriptor.destroy != nil {
			descriptor.destroy(object, descriptor.registry.renderer)
		}
	}

	delete(pending)
}


Sort_ScreenGui_Instances :: proc(descriptor: ^Class_Descriptor) {
	if descriptor == nil || len(descriptor.instances) < 2 {
		return
	}

	instances := &descriptor.instances

	display_order := proc(object: ^Object) -> f64 {
		if object == nil {
			return 0
		}

		screen := cast(^ScreenGui)object

		return screen.displayorder
	}

	for i := 1; i < len(instances); i += 1 {
		current := instances[i]
		key := display_order(current)

		j := i - 1
		for j >= 0 && display_order(instances[j]) > key {
			instances[j + 1] = instances[j]
			j -= 1
		}

		instances[j + 1] = current
	}
}

Step :: proc(
	registry: ^Registry,
	L: ^vm.State,
	delta_time: f32,
	viewport_width: i32 = 0,
	viewport_height: i32 = 0,
	phase: Class_Step_Phase = .Render_2D,
	gui_overlay: bool = false,
	cache_gui: bool = false,
	editor_2d_gui_background: bool = false,
) {
	if registry == nil || L == nil {return}

	Flush_Pending_Destroy(registry)

	snapshot := registry.step_snapshot
	registry.step_snapshot = {}
	clear(&snapshot.objects)
	clear(&snapshot.batches)
	defer {
		clear(&snapshot.objects)
		clear(&snapshot.batches)
		if cap(snapshot.objects) >= cap(registry.step_snapshot.objects) {
			delete(registry.step_snapshot.objects)
			delete(registry.step_snapshot.batches)
			registry.step_snapshot = snapshot
		} else {
			delete(snapshot.objects)
			delete(snapshot.batches)
		}
	}

	for descriptor in registry.classes {
		if descriptor._step == nil ||
		   descriptor._step_phase != phase ||
		   len(descriptor.instances) == 0 {continue}

		if descriptor.info != nil && descriptor.info.name == "ScreenGui" {
			Sort_ScreenGui_Instances(descriptor)
		}

		first := len(snapshot.objects)
		append(&snapshot.objects, ..descriptor.instances[:])
		append(&snapshot.batches, class_step_batch{first, len(snapshot.objects), descriptor._step})
	}

	step_context := Class_Step_Context {
		L                        = L,
		delta_time               = delta_time,
		renderer                 = registry.renderer,
		data_model               = registry.data_model,
		viewport_width           = viewport_width,
		viewport_height          = viewport_height,
		gui_overlay              = gui_overlay,
		cache_gui                = cache_gui,
		editor_2d_gui_background = editor_2d_gui_background,
	}

	for batch in snapshot.batches {
		for object in snapshot.objects[batch.first:batch.end] {
			if object == nil || object.destroyed {continue}
			when tracy.TRACY_ENABLE {
				if phase == .Render_3D {
					zone := tracy.ZoneNC("Render 3D Class Instance", 0xD08770)
					tracy.ZoneText(zone, object.class.name)
					batch._step(object, &step_context)
					continue
				}
			}
			batch._step(object, &step_context)
		}
	}
	if phase == .Render_3D {PostProcess_Update_Chain(registry, &step_context)}
}

Object_From_Argument :: proc "c" (L: ^vm.State, index: int) -> ^Object {
	context = tracy.DefaultContext()
	return object_from_argument(L, index)
}

instance_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	if vm.ThreadIsParallel(L) {return vm.RaiseError(L, "Instance.new requires task.synchronize()")}
	registry := cast(^Registry)vm.UpvaluePointer(L)
	class_name := vm.ArgString(L, 1)

	parent: ^Object
	if !vm.IsNoneOrNil(L, 2) {
		parent = object_from_argument(L, 2)
		if parent == nil {
			return vm.RaiseError(L, "Instance.new parent must be an Instance or nil")
		}
	}

	if denied := Sandbox_Check_Create(L, Find_Class(registry, class_name)); denied != "" {
		return vm.RaiseError(L, denied)
	}
	object, ok := Push_New(registry, &vm.VM{L = L}, class_name)
	if !ok {
		return vm.RaiseError(L, "unknown or non-creatable class")
	}
	if init_err := Custom_Class_Run_Init(L, object); init_err != "" {
		Destroy_Hierarchy(object)
		return vm.RaiseError(L, init_err)
	}

	if parent != nil {
		Set_Parent(object, parent)
	}

	return 1
}

Script_Require_Context_Of :: proc(object: ^Object, mode: target.Mode) -> bool {
	kind, ok := Script_Kind_Of(object)
	if !ok {
		return false
	}
	switch mode {
	case .Server:
		return kind == .ModuleScript || !Script_Runs_On_Client(object, kind)
	case .Client:
		return kind == .ModuleScript || Script_Runs_On_Client(object, kind)
	case .Standalone:
		return true
	case .Singleplayer:
		return true
	case .Editor:
		return true
	}
	return false
}


Require_Frame_Stack :: struct {
	items:  [dynamic]^Object,
	depth:  int,
	owner:  ^Registry,
	thread: ^vm.State,
}


Require_Frame_Stack_For :: proc(registry: ^Registry, L: ^vm.State) -> ^Require_Frame_Stack {
	if stack, ok := registry.require_frames[L]; ok {
		return stack
	}
	stack := new(Require_Frame_Stack)
	stack.owner = registry
	stack.thread = L
	registry.require_frames[L] = stack
	return stack
}


Require_Frame_Push :: proc(
	registry: ^Registry,
	L: ^vm.State,
	common: ^Script_Common,
	object: ^Object,
) {
	if registry == nil || object == nil {
		return
	}
	stack := Require_Frame_Stack_For(registry, L)
	if stack.depth < len(stack.items) {
		stack.items[stack.depth] = object
	} else {
		append(&stack.items, object)
	}
	stack.depth += 1
	if common != nil {
		common.require_frame_stack = stack
	}
}


Require_Frame_Pop :: proc(registry: ^Registry, L: ^vm.State) {
	if registry == nil {
		return
	}
	stack, ok := registry.require_frames[L]
	if !ok {
		return
	}
	Require_Frame_Pop_Stack(stack)
}


Require_Frame_Pop_Stack :: proc(stack: ^Require_Frame_Stack) {
	if stack == nil || stack.depth == 0 {
		return
	}
	stack.depth -= 1
	if common := Script_Common_Of(stack.items[stack.depth]);
	   common != nil && common.require_frame_stack == stack {
		common.require_frame_stack = nil
	}
	stack.items[stack.depth] = nil
}


Require_Frame_Pop_Owned :: proc(common: ^Script_Common, object: ^Object) {
	if common == nil || object == nil {
		return
	}
	stack := common.require_frame_stack
	common.require_frame_stack = nil
	if stack == nil || stack.depth == 0 || stack.items[stack.depth - 1] != object {
		return
	}
	Require_Frame_Pop_Stack(stack)
}

Require_Current_Script :: proc(registry: ^Registry, L: ^vm.State) -> ^Object {
	if registry == nil {
		return nil
	}
	stack, ok := registry.require_frames[L]
	if !ok || stack == nil || stack.depth == 0 {
		return nil
	}
	return stack.items[stack.depth - 1]
}

require_invalidate_object :: proc(common: ^Script_Common, object: ^Object) {
	stack := common.require_frame_stack
	if stack == nil {return}
	for &entry in stack.items[:stack.depth] {
		if entry == object {entry = nil}
	}
	common.require_frame_stack = nil
}


Require_Forget_Thread :: proc(registry: ^Registry, thread: ^vm.State) {
	if registry == nil || thread == nil {return}
	delete_key(&registry.require_waiting, thread)
	stack := registry.require_frames[thread]
	if stack == nil {return}
	for stack.depth > 0 {
		object := stack.items[stack.depth - 1]
		if common := Script_Common_Of(object);
		   common != nil && common.require_frame_stack == stack {
			common.require_frame_stack = nil
			if common.module_state == .Loading {
				common.module_state = .Unloaded
				Script_Language_Stop(common)
			}
		}
		Require_Frame_Pop_Stack(stack)
	}
	delete_key(&registry.require_frames, thread)
	delete(stack.items)
	free(stack)
}


require_walk_children :: proc(root: ^Object, path: string, relative := false) -> ^Object {
	target := root
	remaining := path
	for remaining != "" && target != nil {
		slash := strings.index(remaining, "/")
		segment := remaining
		if slash >= 0 {
			segment = remaining[:slash]
			remaining = remaining[slash + 1:]
		} else {
			remaining = ""
		}
		if segment == "" || (relative && segment == ".") {continue}
		if relative && segment == ".." {
			target = target.parent
		} else {
			target = Find_First_Child(target, segment)
		}
	}
	return target
}


require_replace_arg1 :: proc(L: ^vm.State, object: ^Object) {


	luauh.lua_settop(L, 0)
	Push_Object(L, object)
}


require_resolve_alias :: proc(L: ^vm.State, registry: ^Registry, path: string) -> bool {
	if strings.has_prefix(path, "@self/") {
		caller := Require_Current_Script(registry, L)
		if caller == nil {
			return false
		}
		target := require_walk_children(caller, path[len("@self/"):])
		if target == nil {
			return false
		}
		require_replace_arg1(L, target)
		return true
	}

	if strings.has_prefix(path, "@game/") {
		if registry.data_model == nil {
			return false
		}
		root := cast(^Object)registry.data_model
		target := require_walk_children(root, path[len("@game/"):])
		if target == nil {
			return false
		}
		require_replace_arg1(L, target)
		return true
	}

	return false
}

require_fallback :: proc(L: ^vm.State, registry: ^Registry) -> i32 {
	if registry == nil || registry.fallback_require_ref <= 0 {
		return vm.RaiseError(L, "require expects a ModuleScript")
	}

	vm.PushRegistryReference(L, registry.fallback_require_ref)
	vm.PushValue(L, 1)
	ok, err := vm.ProtectedCall(L, 1, 1)
	if !ok {
		return vm.RaiseOwnedError(L, &err)
	}

	return 1
}

REQUIRE_RESULT_COUNT_ERROR :: "Module code did not return exactly one value"


require_continuation :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = tracy.DefaultContext()

	registry := cast(^Registry)vm.UpvaluePointer(L)
	if registry != nil && L in registry.require_waiting {
		delete_key(&registry.require_waiting, L)
		if status != 0 {return vm.Reraise(L)}
		object := object_from_argument(L, 1)
		common := Script_Common_Of(object)
		if common == nil || common.module_state == .Unloaded {
			return vm.RaiseError(L, "required module failed or was removed while loading")
		}
		return require_script_body(L, registry)
	}

	object := object_from_argument(L, 1)
	common := Script_Common_Of(object)
	if object == nil || common == nil || !Script_Is_Script(object) {
		if status != 0 {

			return vm.Reraise(L)
		}
		return 1
	}

	Require_Frame_Pop_Owned(common, object)
	Script_Run_Return(L, &common.loader_run)

	if status != 0 {
		common.module_state = .Unloaded
		Script_Language_Stop(common)
		return vm.Reraise(L)
	}


	result_count := vm.StackTop(L) - 1
	if result_count != 1 {
		common.module_state = .Unloaded
		Script_Language_Stop(common)
		return vm.RaiseError(
			L,
			strings.concatenate({REQUIRE_RESULT_COUNT_ERROR, ": ", Get_Full_Name(object)}),
		)
	}


	common.module_ref = vm.RetainValue(L)
	common.module_state = .Loaded
	return Script_Run_Ended_Return(L)
}

require_script :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	if vm.ThreadIsParallel(
		L,
	) {return vm.RaiseError(L, "require must be called in the serial phase")}
	registry := cast(^Registry)vm.UpvaluePointer(L)


	if vm.IsString(L, 1) {
		path := vm.ArgString(L, 1)
		if strings.has_prefix(path, "./") || strings.has_prefix(path, "../") {
			if caller := Require_Current_Script(registry, L); caller != nil {
				module := require_walk_children(caller.parent, path, relative = true)
				if module == nil {
					return vm.RaiseError(
						L,
						fmt.tprintf(
							"cannot resolve module %q relative to %s",
							path,
							Get_Full_Name(caller),
						),
					)
				}
				require_replace_arg1(L, module)
				return require_script_body(L, registry)
			}
		}
		if require_resolve_alias(L, registry, path) {
			return require_script_body(L, registry)
		}
		if strings.has_prefix(path, "@game/") || strings.has_prefix(path, "@self/") {
			return vm.RaiseError(
				L,
				fmt.tprintf("cannot find module %q: nothing exists at that path", path),
			)
		}
		if registry != nil &&
		   registry.require_resolver != nil &&
		   registry.require_resolver(L, path, registry.require_resolver_ctx) {
			return 1
		}
		return require_fallback(L, registry)
	}

	return require_script_body(L, registry)
}

require_script_body :: proc(L: ^vm.State, registry: ^Registry) -> i32 {
	object := object_from_argument(L, 1)
	if object == nil {
		return vm.RaiseError(L, "require expects a ModuleScript, got a non-Instance value")
	}
	if !Script_Is_Script(object) {
		describe := Script_Describe(object)
		defer delete(describe)
		return vm.RaiseError(
			L,
			strings.concatenate({"require expects a ModuleScript, got ", describe}),
		)
	}
	if object.destroyed {
		return vm.RaiseError(L, "require: the script has been destroyed")
	}

	common := Script_Common_Of(object)
	if common == nil {
		return vm.RaiseError(L, "require: the script has no script state")
	}


	if registry != nil && !Script_Require_Context_Of(object, registry.mode) {
		describe := Script_Describe(object)
		defer delete(describe)
		reason := "a client runtime"
		if registry.mode == .Server {
			reason = "a server runtime"
		}
		return vm.RaiseError(
			L,
			strings.concatenate({"require: ", describe, " cannot be required from ", reason}),
		)
	}

	switch common.module_state {
	case .Loaded:
		if common.module_ref > 0 {
			vm.PushRegistryReference(L, common.module_ref)
		} else {
			vm.PushNil(L)
		}
		return 1
	case .Loading:
		owner := common.require_frame_stack
		if registry != nil && owner != nil {
			dependency := owner.thread
			for dependency != nil && dependency != L {
				dependency = registry.require_waiting[dependency]
			}
			if dependency != L {
				if registry.require_schedule_retry == nil || !vm.IsYieldable(L) {
					return vm.RaiseError(
						L,
						"require cannot wait for a loading module on this thread",
					)
				}
				registry.require_waiting[L] = owner.thread
				registry.require_schedule_retry(registry.require_retry_ctx, L)
				return vm.YieldThread(L)
			}
		}
		return vm.RaiseError(
			L,
			fmt.tprintf("cyclic require detected while loading %s", Get_Full_Name(object)),
		)
	case .Unloaded:
	}

	if registry == nil || registry.vm_state == nil || registry.vm_state.L == nil {
		return vm.RaiseError(L, "require: the script runtime is unavailable")
	}


	common.module_state = .Loading


	chunk_name := Get_Full_Name(object)

	ok: bool
	err: string
	if common.language != "" {
		ok, err = Script_Language_Push_Module(registry, L, object, common)
	} else {
		ok, err = Script_Common_Load(registry.vm_state, L, common, chunk_name)
	}
	if !ok {
		common.module_state = .Unloaded
		return vm.RaiseOwnedError(L, &err)
	}

	if common.language == "" && !Script_Apply_Environment(L, object, registry.data_model) {
		common.module_state = .Unloaded
		return vm.RaiseError(L, "require: failed to create the ModuleScript environment")
	}


	Require_Frame_Push(registry, L, common, object)
	Script_Run_Leave(L, &common.loader_run)
	return vm.CallYieldableProtected(L, 0, vm.MULTIPLE_RESULTS)
}

Install_Instance_Library :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	registry.vm_state = vm_state

	vm.NewTable(vm_state.L, 0, 1)
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "Instance.new", instance_new, 1)
	vm.SetField(vm_state.L, -2, "new")
	vm.SetGlobalFromStack(vm_state, "Instance")


	_ = vm.GetGlobal(vm_state.L, "require")
	registry.fallback_require_ref = vm.RetainValue(vm_state.L)
	vm.Pop(vm_state.L)

	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunctionWithContinuation(vm_state.L, "require", require_script, require_continuation, 1)
	vm.SetGlobalFromStack(vm_state, "require")
}


instance_handle_from_object_proc :: proc(raw: rawptr) -> (datatypes.UniqueId, u32) {
	object := cast(^Object)raw
	if object == nil || object.destroyed {
		return datatypes.UniqueId{}, 0
	}
	return object.unique_id, object.network_id
}

instance_handle_resolve_proc :: proc(
	ctx: rawptr,
	L: ^vm.State,
	handle: datatypes.InstanceHandle,
) -> rawptr {
	registry := cast(^Registry)ctx
	if registry == nil {return nil}

	if handle.target_id != (datatypes.UniqueId{}) {
		if object, ok := registry.unique_id_map[handle.target_id];
		   ok && object != nil && !object.destroyed {
			if object.lua_ref > 0 && (L == nil || Object_Is_Accessible(L, object)) {
				return object
			}
			return nil
		}
		for descriptor in registry.classes {
			for object in descriptor.instances {
				if object != nil &&
				   !object.destroyed &&
				   object.unique_id == handle.target_id &&
				   object.lua_ref > 0 &&
				   (L == nil || Object_Is_Accessible(L, object)) {
					return object
				}
			}
		}
	}

	if handle.network_id != 0 {
		for descriptor in registry.classes {
			for object in descriptor.instances {
				if object != nil &&
				   !object.destroyed &&
				   object.network_id == handle.network_id &&
				   object.lua_ref > 0 &&
				   (L == nil || Object_Is_Accessible(L, object)) {
					return object
				}
			}
		}
	}

	return nil
}

instance_handle_push_object_proc :: proc(L: ^vm.State, raw: rawptr) {
	Push_Object(L, cast(^Object)raw)
}

Register_Default_Classes :: proc(registry: ^Registry) {
	if registry != nil && registry.datatypes != nil {
		registry.datatypes.instance_handle_from_object = instance_handle_from_object_proc
		registry.datatypes.instance_handle_resolve = instance_handle_resolve_proc
		registry.datatypes.instance_handle_push_object = instance_handle_push_object_proc
		registry.datatypes.instance_handle_ctx = registry
	}
	// wire:begin classes
	Register_Instance(registry)
	Register_Actor(registry)
	Register_Advanced_Lighting_Effects(registry)
	Register_AlignOrientation(registry)
	Register_AlignOrientation2D(registry)
	Register_AlignPosition2D(registry)
	Register_AngularVelocity2D(registry)
	Register_Animation(registry)
	Register_AnimationAuthoring(registry)
	Register_AnimationController(registry)
	Register_AnimationTrack(registry)
	Register_Animator(registry)
	Register_ArcHandles(registry)
	Register_Attachment(registry)
	Register_Attachment2D(registry)
	Register_AudioAnalyzer(registry)
	Register_AudioChorus(registry)
	Register_AudioCompressor(registry)
	Register_AudioDeviceInput(registry)
	Register_AudioDeviceOutput(registry)
	Register_AudioDistortion(registry)
	Register_AudioEcho(registry)
	Register_AudioEmitter(registry)
	Register_AudioEqualizer(registry)
	Register_AudioFader(registry)
	Register_AudioFilter(registry)
	Register_AudioFlanger(registry)
	Register_AudioGate(registry)
	Register_AudioLimiter(registry)
	Register_AudioListener(registry)
	Register_AudioPitchShifter(registry)
	Register_AudioPlayer(registry)
	Register_AudioReverb(registry)
	Register_AudioTremolo(registry)
	Register_BallSocketConstraint(registry)
	Register_BasePart(registry)
	Register_BaseScript(registry)
	Register_Beam(registry)
	Register_BillboardGui(registry)
	Register_BindableEvent(registry)
	Register_BindableFunction(registry)
	Register_BlurImageFilter(registry)
	Register_BodyGyro(registry)
	Register_BodyMover(registry)
	Register_BodyPosition(registry)
	Register_BoneAttachment(registry)
	Register_BoolValue(registry)
	Register_BoxHandleAdornment(registry)
	Register_BrickColorValue(registry)
	Register_Camera(registry)
	Register_Camera2D(registry)
	Register_PointLight2D(registry)
	Register_CanvasGroup(registry)
	Register_CFrameValue(registry)
	Register_CharacterAnimator(registry)
	Register_CharacterController(registry)
	Register_CharacterController2D(registry)
	Register_CharacterInput(registry)
	Register_CharacterModel(registry)
	Register_CharacterMotor(registry)
	Register_CharacterPhysicsSolver(registry)
	Register_ChorusSoundEffect(registry)
	Register_ClickDetector(registry)
	Register_Cloth(registry)
	Register_CollisionController(registry)
	Register_Color3Value(registry)
	Register_ColorLUTEffect(registry)
	Register_ColorSequenceValue(registry)
	Register_CompressorSoundEffect(registry)
	Register_ConeHandleAdornment(registry)
	Register_Configuration(registry)
	Register_Constraint(registry)
	Register_Constraint2D(registry)
	Register_CylinderHandleAdornment(registry)
	Register_CylindricalConstraint(registry)
	Register_Decal(registry)
	Register_Distortion(registry)
	Register_DistortionSoundEffect(registry)
	Register_DoubleConstrainedValue(registry)
	Register_EchoSoundEffect(registry)
	Register_EditableImage(registry)
	Register_EditableMesh(registry)
	Register_EditableSound(registry)
	Register_EqualizerSoundEffect(registry)
	Register_FlangeSoundEffect(registry)
	Register_Folder(registry)
	Register_Frame(registry)
	Register_GetTextBoundsParams(registry)
	Register_GPUCompute(registry)
	Register_GroundDetector(registry)
	Register_GuiBase(registry)
	Register_GuiButton(registry)
	Register_GuiObject(registry)
	Register_Handles(registry)
	Register_Highlight(registry)
	Register_HingeConstraint(registry)
	Register_HingeConstraint2D(registry)
	Register_Humanoid(registry)
	Register_ImageButton(registry)
	Register_ImageLabel(registry)
	Register_InputObject(registry)
	Register_InstancedModel(registry)
	Register_IntConstrainedValue(registry)
	Register_IntValue(registry)
	Register_JointInstance(registry)
	Register_Light(registry)
	Register_Lighting_Effect(registry)
	Register_LinearVelocity(registry)
	Register_LinearVelocity2D(registry)
	Register_LineForce2D(registry)
	Register_LineHandleAdornment(registry)
	Register_LocalizationTable(registry)
	Register_LocalScript(registry)
	Register_MaterialVariant(registry)
	Register_MeshPart(registry)
	Register_Mirror(registry)
	Register_Model(registry)
	Register_Model2D(registry)
	Register_ModuleScript(registry)
	Register_Motor6D(registry)
	Register_MovementController(registry)
	Register_NoCollisionConstraint(registry)
	Register_NumberRangeValue(registry)
	Register_NumberSequenceValue(registry)
	Register_NumberValue(registry)
	Register_ObjectValue(registry)
	Register_Part(registry)
	Register_Part_Operations(registry)
	Register_Part2D(registry)
	Register_ParticleEmitter(registry)
	Register_ParticleEmitter2D(registry)
	Register_Path2D(registry)
	Register_PhysicsModel(registry)
	Register_PitchShiftSoundEffect(registry)
	Register_PlaneConstraint(registry)
	Register_PointLight(registry)
	Register_PostProcess(registry)
	Register_PostProcess2D(registry)
	Register_PrismaticConstraint(registry)
	Register_PrismaticConstraint2D(registry)
	Register_ProjectedDecal(registry)
	Register_ProximityPrompt(registry)
	Register_RayValue(registry)
	Register_ReflectionProbe(registry)
	Register_RemoteEvent(registry)
	Register_RemoteFunction(registry)
	Register_ReverbSoundEffect(registry)
	Register_RigidBody2D(registry)
	Register_RigidConstraint(registry)
	Register_RodConstraint(registry)
	Register_RopeConstraint(registry)
	Register_RopeConstraint2D(registry)
	Register_RotationController(registry)
	Register_ScatterModel(registry)
	Register_Scene_Lighting_Effects(registry)
	Register_ScreenGui(registry)
	Register_Script(registry)
	Register_ScrollingFrame(registry)
	Register_Seat(registry)
	Register_SelectionBox(registry)
	Register_Shape2D(registry)
	Register_Sky(registry)
	Register_SoftBody(registry)
	Register_Sound(registry)
	Register_SoundEffect(registry)
	Register_SoundGroup(registry)
	Register_SpawnLocation(registry)
	Register_SpecialMesh(registry)
	Register_SphereHandleAdornment(registry)
	Register_SplineValue(registry)
	Register_SpotLight(registry)
	Register_SpringConstraint(registry)
	Register_SpringConstraint2D(registry)
	Register_Sprite2D(registry)
	Register_StateMachine(registry)
	Register_StringValue(registry)
	Register_StudioTheme(registry)
	Register_SurfaceAppearance(registry)
	Register_SurfaceGui(registry)
	Register_SurfaceLight(registry)
	Register_SyntaxHighlighter(registry)
	Register_TextBox(registry)
	Register_TextButton(registry)
	Register_TextLabel(registry)
	Register_Texture(registry)
	Register_Tool(registry)
	Register_Torque2D(registry)
	Register_Trail(registry)
	Register_TremoloSoundEffect(registry)
	Register_Trigger2D(registry)
	Register_UIAspectRatioConstraint(registry)
	Register_UIBackdrop(registry)
	Register_UICorner(registry)
	Register_UIDragDetector(registry)
	Register_UIFlexItem(registry)
	Register_UIGradient(registry)
	Register_UIGridLayout(registry)
	Register_UIListLayout(registry)
	Register_UIMagnifier(registry)
	Register_UIMotionBlur(registry)
	Register_UIPadding(registry)
	Register_UIScaleDetector(registry)
	Register_UIShader(registry)
	Register_UIShadow(registry)
	Register_UISizeConstraint(registry)
	Register_UISquircle(registry)
	Register_UIStroke(registry)
	Register_UniversalConstraint(registry)
	Register_UnreliableRemoteEvent(registry)
	Register_ValueBase(registry)
	Register_Vector2Value(registry)
	Register_Vector3Value(registry)
	Register_VectorForce(registry)
	Register_VectorForce2D(registry)
	Register_ViewportFrame(registry)
	Register_Volumetric_Lighting_Effects(registry)
	Register_Water(registry)
	Register_WaterCompartment(registry)
	Register_Weld(registry)
	Register_WeldConstraint(registry)
	Register_WeldConstraint2D(registry)
	Register_Wire(registry)
	Register_World2D(registry)
	Register_WorldObject2D(registry)
	// wire:end classes

}

Registry_Destroy :: proc(registry: ^Registry) {
	if registry == nil {
		return
	}
	if gui_layout_registry == registry {
		gui_layout_registry = nil
		Gui_Layout_Mark_Dirty()
	}

	for _, stack in registry.require_frames {
		if stack == nil {continue}
		for object in stack.items[:stack.depth] {
			if common := Script_Common_Of(object);
			   common != nil && common.require_frame_stack == stack {
				common.require_frame_stack = nil
			}
		}
	}

	delete(registry.script_languages)
	for _, source in registry.shipped_scripts {delete(source)}
	delete(registry.shipped_scripts)
	delete(registry.classes_by_name)
	delete(registry.pose_previews)
	delete(registry.render_static.dirty)
	registry.classes_by_name = nil
	for descriptor in registry.classes {
		delete(descriptor.instances)
		delete(descriptor.properties)
		delete(descriptor.imported_properties)
		delete(descriptor.member_security)
		free(descriptor)
	}

	for descriptor in registry.retired_classes {free(descriptor)}
	delete(registry.retired_classes)
	registry.retired_classes = nil

	delete(registry.classes)
	delete(registry.tagged_objects)
	registry.tagged_objects = nil
	delete(registry.unique_id_map)
	registry.unique_id_map = nil
	added_tags: [dynamic]string
	for tag, _ in registry.tag_added_signals {append(&added_tags, tag)}
	for tag in added_tags {delete(tag)}
	delete(added_tags)
	delete(registry.tag_added_signals)
	registry.tag_added_signals = nil
	removed_tags: [dynamic]string
	for tag, _ in registry.tag_removed_signals {append(&removed_tags, tag)}
	for tag in removed_tags {delete(tag)}
	delete(removed_tags)
	delete(registry.tag_removed_signals)
	registry.tag_removed_signals = nil
	registry.classes = nil
	delete(registry.pending_destroy)
	registry.pending_destroy = nil
	delete(registry.step_snapshot.objects)
	delete(registry.step_snapshot.batches)
	registry.step_snapshot = {}


	for _, stack in registry.require_frames {
		if stack != nil {
			delete(stack.items)
			free(stack)
		}
	}
	delete(registry.require_waiting)
	delete(registry.require_frames)
	registry.require_frames = nil
}
