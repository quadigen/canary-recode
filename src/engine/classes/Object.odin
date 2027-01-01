package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:strings"

Gui_Input_Event_Type :: enum u32 {
	Mouse_Move        = 1,
	Mouse_Button_Down = 2,
	Mouse_Button_Up   = 3,
	Mouse_Wheel       = 4,
	Key_Down          = 5,
	Key_Up            = 6,
	Text              = 7,
	Focus_Gained      = 8,
	Focus_Lost        = 9,
}

Gui_Input_Event :: struct {
	type:             Gui_Input_Event_Type,
	x, y:             f32,
	delta_x, delta_y: f32,
	wheel_x, wheel_y: f32,
	button:           u32,
	scancode:         u32,
	modifiers:        u32,
	text:             cstring,
}

Class_Gui_Input_Fn :: proc(object: rawptr, event: Gui_Input_Event)

Class_Info :: struct {
	name:        string,
	parent:      ^Class_Info,
	ancestors:   [dynamic]^Class_Info,
	gui_render:  Class_Step,
	gui_input:   Class_Gui_Input_Fn,
	render_kind: u8,
	world2d:     World2D_Traits,
}


Is_A_Class :: proc(self: ^Object, class: ^Class_Info) -> bool {


	if self == nil || class == nil || self.class == nil {
		return false
	}
	if self.class == class {
		return true
	}
	if ancestors := self.class.ancestors; ancestors != nil {
		for ancestor in ancestors {
			if ancestor == class {
				return true
			}
		}
		return false
	}
	return Is_A(self, class.name)
}


Is_Class_A :: proc(class: ^Class_Info, base: ^Class_Info) -> bool {
	if class == nil || base == nil {
		return false
	}
	if class == base {
		return true
	}
	if ancestors := class.ancestors; ancestors != nil {
		for ancestor in ancestors {
			if ancestor == base {
				return true
			}
		}
		return false
	}
	for walk := class.parent; walk != nil; walk = walk.parent {
		if walk == base {
			return true
		}
	}
	return false
}


Class_Register_Ancestors :: proc(class: ^Class_Info) {
	if class == nil || class.ancestors != nil {
		return
	}


	if class.parent != nil && class.parent.ancestors == nil {
		Class_Register_Ancestors(class.parent)
	}


	chain: [dynamic]^Class_Info
	parent := class.parent
	for parent != nil {
		append(&chain, parent)
		parent = parent.parent
	}
	class.ancestors = chain
}

Object_Class := Class_Info {
	name   = "Object",
	parent = nil,
}


hierarchy_epoch: u64
hierarchy_structure_epoch: u64


Hierarchy_Epoch :: proc() -> u64 {
	return hierarchy_epoch
}


Hierarchy_Touched :: proc() {
	hierarchy_epoch += 1
}


Hierarchy_Structure_Epoch :: proc() -> u64 {return hierarchy_structure_epoch}

Hierarchy_Structure_Touched :: proc() {
	hierarchy_structure_epoch += 1
}

Object_Attribute :: struct {
	name:      string,
	value_ref: i32,
}


Object_Property_Signal :: struct {
	name:   string,
	signal: ^signals.Signal,
}


Object_Signal_State :: struct {
	property_signals:    [dynamic]Object_Property_Signal,
	attribute_signals:   [dynamic]Object_Property_Signal,
	attribute_changed:   ^signals.Signal,
	child_added:         ^signals.Signal,
	child_removed:       ^signals.Signal,
	descendant_added:    ^signals.Signal,
	descendant_removing: ^signals.Signal,
	destroying:          ^signals.Signal,
	ancestry_changed:    ^signals.Signal,
	changed:             ^signals.Signal,
}


Object_Server_Metadata :: struct {
	attributes: [dynamic]string,
	tags:       [dynamic]string,
}

Object :: struct {
	event_state:          ^Object_Signal_State,
	class:                ^Class_Info,
	name:                 string,
	owned_name:           string,
	parent:               ^Object,
	children:             [dynamic]^Object,
	signal_registry:      ^Registry,
	attributes:           [dynamic]Object_Attribute,
	tags:                 [dynamic]string,
	metadata_revision:    u64,
	server_metadata:      ^Object_Server_Metadata,
	imported_values:      ^map[string]i32,
	unique_id:            datatypes.UniqueId,
	capabilities:         datatypes.SecurityCapabilities,
	security_requirement: vm.Security_Requirement,
	sandboxed:            bool,
	lua_ref:              i32,
	handle_binding:       ^vm.Userdata_Binding,
	actor_handles:        bool,
	collectable:          int,
	destroyed:            bool,
	archivable:           bool,
	editor_scene_helper:  bool,
	can_replicate:        bool,
	replication_mode:     enums.ReplicationMode,
	replication_group:    string,
	network_id:           u32,
}

Object_Init :: proc(class: ^Class_Info = nil, name: string = "Object") -> Object {
	resolved_class := class
	if resolved_class == nil {
		resolved_class = &Object_Class
	}

	return Object {
		class = resolved_class,
		name = name,
		parent = nil,
		children = nil,
		archivable = true,
		can_replicate = true,
		unique_id = datatypes.UniqueId_New(),
		lua_ref = -1,
	}
}


Object_Ensure_Event_State :: proc(self: ^Object) -> ^Object_Signal_State {
	if self == nil {return nil}
	if self.event_state == nil {self.event_state = new(Object_Signal_State)}
	return self.event_state
}

Object_Has_Changed_Signal :: proc(self: ^Object) -> bool {
	return self != nil && self.event_state != nil && self.event_state.changed != nil
}

Object_Find_Property_Signal :: proc(self: ^Object, name: string) -> ^signals.Signal {
	if self == nil || self.event_state == nil || len(self.event_state.property_signals) == 0 {
		return nil
	}

	for entry in self.event_state.property_signals {
		if entry.name == name {
			return entry.signal
		}
	}

	return nil
}


Object_Get_Or_Create_Property_Signal :: proc(self: ^Object, name: string) -> ^signals.Signal {
	if self == nil {
		return nil
	}

	if self.signal_registry == nil || self.signal_registry.signal_registry == nil {
		return nil
	}

	if existing := Object_Find_Property_Signal(self, name); existing != nil {
		return existing
	}

	signal := signals.Create(self.signal_registry.signal_registry)
	if signal == nil {
		return nil
	}


	state := Object_Ensure_Event_State(self)
	append(
		&state.property_signals,
		Object_Property_Signal{name = strings.clone(name), signal = signal},
	)

	return signal
}


Object_Changed_Signal :: proc(self: ^Object) -> ^signals.Signal {
	if self == nil {
		return nil
	}
	return Object_Get_Named_Signal(self, .Changed)
}


Object_Fire_Property_Changed :: proc(self: ^Object, name: string, L: ^vm.State = nil) {
	if self.signal_registry == nil || self.signal_registry.signal_registry == nil {
		return
	}
	L := L if L != nil else self.signal_registry.signal_registry.L
	if L == nil {
		return
	}

	if signal := Object_Find_Property_Signal(self, name); signal != nil {
		signals.Fire(L, signal, 0)
	}

	if Object_Has_Changed_Signal(self) {
		changed := self.event_state.changed
		vm.PushString(L, name)
		signals.Fire(L, changed, 1)
		vm.Pop(L, 1)
	}
}

Hierarchy_Signal_Kind :: enum {
	Child_Added,
	Child_Removed,
	Descendant_Added,
	Descendant_Removing,
	Ancestry_Changed,
}

Object_Named_Signal_Kind :: enum {
	Child_Added,
	Child_Removed,
	Descendant_Added,
	Descendant_Removing,
	Ancestry_Changed,
	Attribute_Changed,
	Destroying,
	Changed,
}

Object_Get_Named_Signal :: proc(self: ^Object, kind: Object_Named_Signal_Kind) -> ^signals.Signal {
	if self == nil ||
	   self.signal_registry == nil ||
	   self.signal_registry.signal_registry == nil {return nil}
	state := Object_Ensure_Event_State(self)
	slot: ^^signals.Signal
	switch kind {
	case .Child_Added:
		slot = &state.child_added
	case .Child_Removed:
		slot = &state.child_removed
	case .Descendant_Added:
		slot = &state.descendant_added
	case .Descendant_Removing:
		slot = &state.descendant_removing
	case .Ancestry_Changed:
		slot = &state.ancestry_changed
	case .Attribute_Changed:
		slot = &state.attribute_changed
	case .Destroying:
		slot = &state.destroying
	case .Changed:
		slot = &state.changed
	}
	if slot^ == nil {slot^ = Object_Create_Hierarchy_Signal(self)}
	return slot^
}

Object_Hierarchy_Signal :: proc(self: ^Object, kind: Hierarchy_Signal_Kind) -> ^signals.Signal {
	if vm.Is_Closing() {return nil}
	return Object_Get_Named_Signal(self, Object_Named_Signal_Kind(kind))
}

Object_Fire_Destroying :: proc(self: ^Object) {
	if self != nil && !vm.Is_Closing() {Custom_Hook_Destroying(self)}
	if self == nil ||
	   self.event_state == nil ||
	   self.event_state.destroying == nil ||
	   vm.Is_Closing() {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	signals.Fire(L, self.event_state.destroying, 0)
}

Object_Fire_Ancestry_Changed :: proc(self: ^Object, parent: ^Object) {
	if self == nil || self.event_state == nil {
		return
	}
	signal := self.event_state.ancestry_changed
	if signal == nil {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	Push_Object(L, self)
	Push_Object(L, parent)
	signals.Fire(L, signal, 2)
	vm.Pop(L, 2)
}

Object_Create_Hierarchy_Signal :: proc(self: ^Object) -> ^signals.Signal {
	if self == nil || self.signal_registry == nil || self.signal_registry.signal_registry == nil {
		return nil
	}
	return signals.Create(self.signal_registry.signal_registry)
}

Object_Fire_Descendant_Added :: proc(self: ^Object, child: ^Object) {
	if self == nil || self.event_state == nil || child == nil {
		return
	}
	signal := self.event_state.descendant_added
	if signal == nil {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	Push_Object(L, child)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

Object_Fire_Descendant_Removing :: proc(self: ^Object, child: ^Object) {
	if self == nil || self.event_state == nil || child == nil {
		return
	}
	signal := self.event_state.descendant_removing
	if signal == nil {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	Push_Object(L, child)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

Object_Fire_Child_Added :: proc(self: ^Object, child: ^Object) {
	if self == nil || self.event_state == nil || child == nil {
		return
	}
	signal := self.event_state.child_added
	if signal == nil {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	Push_Object(L, child)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

Object_Fire_Child_Removed :: proc(self: ^Object, child: ^Object) {
	if self == nil || self.event_state == nil || child == nil {
		return
	}
	signal := self.event_state.child_removed
	if signal == nil {
		return
	}
	L := self.signal_registry.signal_registry.L
	if L == nil {
		return
	}
	Push_Object(L, child)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

Object_Free_Property_Signals :: proc(self: ^Object) {
	if self == nil || self.event_state == nil {
		return
	}

	for entry in self.event_state.property_signals {
		if entry.signal != nil {
			signals.Destroy(entry.signal)
		}
		delete(entry.name)
	}

	delete(self.event_state.property_signals)
	self.event_state.property_signals = nil
}

Object_Destroy :: proc(self: ^Object) {
	if self == nil {
		return
	}

	if !self.destroyed {Object_Fire_Destroying(self)}


	handles_forget_adornee(self)
	Handle_Adornments_Forget_Adornee(self)

	for child in self.children {
		if child != nil && child.parent == self {
			child.parent = nil
		}
	}
	delete(self.children)
	self.children = nil
	for attribute in self.attributes {
		if self.signal_registry != nil &&
		   self.signal_registry.vm_state != nil &&
		   self.signal_registry.vm_state.L != nil {
			vm.ReleaseValue(self.signal_registry.vm_state.L, attribute.value_ref)
		}
		delete(attribute.name)
	}
	delete(self.attributes)
	self.attributes = nil
	if self.signal_registry != nil && len(self.tags) != 0 {
		delete_key(&self.signal_registry.tagged_objects, self)
	}
	for tag in self.tags {delete(tag)}
	delete(self.tags)
	self.tags = nil
	if state := self.server_metadata; state != nil {
		for name in state.attributes {delete(name)}
		delete(state.attributes)
		for name in state.tags {delete(name)}
		delete(state.tags)
		free(state)
		self.server_metadata = nil
	}
	if values := self.imported_values; values != nil {
		if self.signal_registry != nil && self.signal_registry.vm_state != nil {
			L := self.signal_registry.vm_state.L
			if L != nil {
				for _, value_ref in values^ {vm.ReleaseValue(L, value_ref)}
			}
		}
		delete(values^)
		free(values)
		self.imported_values = nil
	}

	if self.event_state != nil {
		Object_Free_Property_Signals(self)
		for entry in self.event_state.attribute_signals {
			if entry.signal != nil {signals.Destroy(entry.signal)}
			delete(entry.name)
		}
		delete(self.event_state.attribute_signals)
		self.event_state.attribute_signals = nil
		if self.event_state.attribute_changed != nil {
			signals.Destroy(self.event_state.attribute_changed)
			self.event_state.attribute_changed = nil
		}

		if self.event_state.child_added != nil {
			signals.Destroy(self.event_state.child_added)
			self.event_state.child_added = nil
		}
		if self.event_state.child_removed != nil {
			signals.Destroy(self.event_state.child_removed)
			self.event_state.child_removed = nil
		}
		if self.event_state.descendant_added != nil {
			signals.Destroy(self.event_state.descendant_added)
			self.event_state.descendant_added = nil
		}
		if self.event_state.descendant_removing != nil {
			signals.Destroy(self.event_state.descendant_removing)
			self.event_state.descendant_removing = nil
		}
		if self.event_state.ancestry_changed != nil {
			signals.Destroy(self.event_state.ancestry_changed)
			self.event_state.ancestry_changed = nil
		}
		if self.event_state.changed != nil {
			signals.Destroy(self.event_state.changed)
			self.event_state.changed = nil
		}
		if self.event_state.destroying != nil {
			signals.Destroy(self.event_state.destroying)
			self.event_state.destroying = nil
		}
		free(self.event_state)
		self.event_state = nil
	}

	Set_Parent(self, nil)
	delete(self.owned_name)
	self.owned_name = ""
	delete(self.replication_group)
	self.replication_group = ""
}

Get_Class_Name :: proc(self: ^Object) -> string {
	if self == nil || self.class == nil {
		return "Object"
	}

	return self.class.name
}

Get_Name :: proc(self: ^Object) -> string {
	if self == nil {
		return ""
	}

	return self.name
}

Set_Name :: proc(self: ^Object, name: string) {
	if self == nil || self.name == name {
		return
	}


	copy := strings.clone(name)
	delete(self.owned_name)
	self.owned_name = copy
	self.name = copy
}


Set_Can_Replicate :: proc(self: ^Object, value: bool) {
	if self == nil {
		return
	}

	self.can_replicate = value
}

Is_A :: proc(self: ^Object, class_name: string) -> bool {
	return self != nil && class_has_name(self.class, class_name)
}

class_has_name :: proc(class: ^Class_Info, class_name: string) -> bool {
	for current := class; current != nil; current = current.parent {
		if len(current.name) == len(class_name) &&
		   (raw_data(current.name) == raw_data(class_name) || current.name == class_name) {
			return true
		}
	}
	return false
}

Get_Parent :: proc(self: ^Object) -> ^Object {
	if self == nil {
		return nil
	}

	return self.parent
}

Set_Parent :: proc(self: ^Object, new_parent: ^Object, index: int = -1) {
	if self == nil || self == new_parent || self.parent == new_parent {
		return
	}

	if new_parent != nil &&
	   (self.destroyed || new_parent.destroyed || Is_Descendant_Of(new_parent, self)) {
		return
	}

	previous := self.parent
	was_in_datamodel := Object_Is_In_DataModel(previous)
	now_in_datamodel := Object_Is_In_DataModel(new_parent)
	world_changed := render_3d_reparent_affects_world(self, previous, new_parent)

	if previous != nil {
		for child, i in previous.children {
			if child == self {
				ordered_remove(&previous.children, i)
				break
			}
		}
	}

	self.parent = new_parent
	if Is_A_Class(self, &SurfaceGui_Class) && self.signal_registry != nil {
		surfacegui_destroy_renderable(cast(^SurfaceGui)self, self.signal_registry.renderer)
	}
	Hierarchy_Structure_Touched()

	if new_parent != nil {
		if index >= 0 && index < len(new_parent.children) {
			inject_at(&new_parent.children, index, self)
		} else {
			append(&new_parent.children, self)
		}
	}
	Gui_Object_Children_Changed(previous)
	Gui_Object_Children_Changed(new_parent)

	if self.class == &LocalizationTable_Class {Invalidate_Localized_Text(self.signal_registry)}
	gui_invalidate_draw(self)
	if Is_A_Class(previous, &GuiObject_Class) {
		gui_invalidate_draw(previous)
	}

	if Is_A_Class(self, &GuiObject_Class) ||
	   Is_A_Class(previous, &GuiObject_Class) ||
	   Is_A_Class(new_parent, &GuiObject_Class) {
		Gui_Layout_Mark_Dirty()
	}

	surfacegui_mark_dirty_for(self)

	if previous != nil {
		surfacegui_mark_dirty_for(previous)
	}

	if previous != nil {
		Object_Fire_Child_Removed(previous, self)
		ancestor := previous
		for ancestor != nil {
			Object_Fire_Descendant_Removing(ancestor, self)
			ancestor = ancestor.parent
		}
	}

	if new_parent != nil {
		Object_Fire_Child_Added(new_parent, self)
		ancestor := new_parent
		for ancestor != nil {
			Object_Fire_Descendant_Added(ancestor, self)
			ancestor = ancestor.parent
		}
	}

	Object_Fire_Ancestry_Changed(self, new_parent)
	if !was_in_datamodel && now_in_datamodel {
		object_fire_subtree_tag_signals(self, true)
	} else if was_in_datamodel && !now_in_datamodel {
		object_fire_subtree_tag_signals(self, false)
	}
	if Is_A_Class(self, &Tool_Class) {
		Tool_Notify_Parent_Changed(self, previous, new_parent)
	}

	if world_changed {Render_3D_Mark_Dirty(.Hierarchy)}
	Render_Static_Structure_Changed(self, previous, new_parent)
	Hierarchy_Touched()
}

Destroy_Hierarchy :: proc(self: ^Object) {
	if self == nil || self.destroyed {
		return
	}

	if Is_A_Class(self, &GuiObject_Class) || Is_A_Class(self.parent, &GuiObject_Class) {
		Gui_Layout_Mark_Dirty()
	}

	surfacegui_mark_dirty_for(self)

	if len(self.tags) > 0 && Object_Is_In_DataModel(self) {
		for tag in self.tags {
			Object_Fire_Tag_Signal(self, tag, false)
		}
	}

	self.destroyed = true
	Gui_Object_Children_Changed(self.parent)
	if Is_A_Class(self, &Attachment_Class) {
		Beam_Forget_Attachment(self)
		Trail_Forget_Attachment(self)
	}
	if Is_A_Class(self, &Part2D_Class) {
		part := cast(^Part2D)self
		if part.physics_owner != nil && part.physics_release != nil {
			part.physics_release(part.physics_owner, part)
		}
	}
	Hierarchy_Structure_Touched()
	Render_Static_Structure_Changed(self, self.parent, nil)
	Object_Fire_Destroying(self)
	// The handlers of a destroyed script stop now, and not when the object is freed.
	if Script_Is_Script(self) {signals.End_Script_Run(Script_Common_Of(self).script_run)}
	if Is_A_Class(self, &EditableImage_Class) {
		editable_image_detach_consumers(cast(^EditableImage)self)
	}

	Render_3D_Mark_Object_Dirty(self)
	Hierarchy_Touched()

	registry := self.signal_registry
	L: ^vm.State
	if registry != nil && registry.vm_state != nil {
		L = registry.vm_state.L
	}

	for len(self.children) > 0 {
		child := self.children[len(self.children) - 1]
		Destroy_Hierarchy(child)
		if child != nil && child.parent == self {
			Set_Parent(child, nil)
		}
	}
	Set_Parent(self, nil)

	if L != nil && push_collectable_handle(L, self) {
		vm.DetachUserdata(L, -1)
		vm.Pop(L)
		self.collectable = 0
	}
	if self.lua_ref > 0 && L != nil {
		vm.PushRegistryReference(L, self.lua_ref)
		vm.DetachUserdata(L, -1)
		vm.Pop(L)
		vm.ReleaseValue(L, self.lua_ref)
		self.lua_ref = -1
	}
	if self.actor_handles && registry != nil && registry.actor_handles_detach != nil {
		registry.actor_handles_detach(registry.actor_handles_ctx, self)
	}

	if registry != nil {
		descriptor := Find_Class(registry, Get_Class_Name(self))
		if descriptor != nil {
			append(
				&registry.pending_destroy,
				Pending_Destroy{object = self, descriptor = descriptor},
			)
		}
	}
}

Get_Children :: proc(self: ^Object) -> []^Object {
	if self == nil {
		return nil
	}

	return self.children[:]
}

Find_First_Child :: proc(self: ^Object, name: string) -> ^Object {
	if self == nil {
		return nil
	}

	for child in self.children {
		if child.name == name {
			return child
		}
	}

	return nil
}

Find_First_Child_Of_Class :: proc(self: ^Object, class_name: string) -> ^Object {
	if self == nil {
		return nil
	}

	for child in self.children {
		if Is_A(child, class_name) {
			return child
		}
	}

	return nil
}

Is_Descendant_Of :: proc(self: ^Object, ancestor: ^Object) -> bool {
	if self == nil || ancestor == nil {
		return false
	}

	current := self.parent
	for current != nil {
		if current == ancestor {
			return true
		}
		current = current.parent
	}

	return false
}

Is_Ancestor_Of :: proc(self: ^Object, descendant: ^Object) -> bool {
	return Is_Descendant_Of(descendant, self)
}

To_String :: proc(self: ^Object) -> string {
	if self == nil {
		return "nil"
	}

	return fmt.tprintf("%s (%s)", self.name, Get_Class_Name(self))
}

Get_Full_Name :: proc(self: ^Object) -> string {
	if self == nil {
		return ""
	}

	if self.parent == nil {
		return self.name
	}
	return fmt.tprintf("%s.%s", Get_Full_Name(self.parent), self.name)
}

Object_Is_Accessible :: proc(L: ^vm.State, object: ^Object) -> bool {
	if object == nil {
		return false
	}
	if !Sandbox_Object_Accessible(L, object) {
		return false
	}

	capabilities: vm.Thread_Security_Capabilities
	loaded := false
	for current := object; current != nil; current = current.parent {
		required := current.security_requirement.capabilities
		if required.bits_low == 0 && required.bits_high == 0 {continue}
		if !loaded {
			capabilities = vm.GetThreadSecurityCapabilities(L)
			loaded = true
		}
		if capabilities.bits_low & required.bits_low != required.bits_low ||
		   capabilities.bits_high & required.bits_high != required.bits_high {
			return false
		}
	}

	return true
}

// An instance normally keeps its own script handle alive until Destroy. A collectable one doesn't:
// once no script refers to it, the garbage collector takes the handle and the instance is destroyed.
Object_Make_Collectable :: proc(L: ^vm.State, object: ^Object) {
	registry := object.signal_registry
	if registry == nil || object.collectable != 0 || object.destroyed || object.lua_ref <= 0 {return}
	if registry.collectable_handles_ref <= 0 {
		vm.NewTable(L)
		vm.NewTable(L)
		vm.PushString(L, "v")
		vm.SetField(L, -2, "__mode")
		_ = vm.SetMetatable(L, -2)
		registry.collectable_handles_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	registry.collectable_handle_count += 1
	object.collectable = registry.collectable_handle_count
	vm.PushRegistryReference(L, registry.collectable_handles_ref)
	vm.PushRegistryReference(L, object.lua_ref)
	vm.RawSetIndex(L, -2, object.collectable)
	vm.Pop(L)
	vm.ReleaseValue(L, object.lua_ref)
	object.lua_ref = -1
}

Object_Keep_Alive :: proc(L: ^vm.State, object: ^Object) {
	if !push_collectable_handle(L, object) {return}
	object.lua_ref = vm.RetainValue(L)
	object.collectable = 0
	vm.Pop(L)
}

@(private)
push_collectable_handle :: proc(L: ^vm.State, object: ^Object) -> bool {
	registry := object.signal_registry
	if object.collectable == 0 || registry == nil {return false}
	vm.PushRegistryReference(L, registry.collectable_handles_ref)
	vm.RawGetIndex(L, -1, object.collectable)
	vm.Remove(L, -2)
	if vm.IsNil(L, -1) {
		vm.Pop(L)
		return false
	}
	return true
}

Push_Object :: proc(L: ^vm.State, object: ^Object) {
	if host := vm.ActorHost(L); host != nil {
		if object == nil || object.destroyed || !Object_Is_Accessible(L, object) {
			vm.PushNil(L)
			return
		}
		host.push_object(host, L, object)
		return
	}
	if object != nil && object.collectable != 0 && Object_Is_Accessible(L, object) {
		if push_collectable_handle(L, object) {return}
	}
	if object == nil || object.lua_ref <= 0 || !Object_Is_Accessible(L, object) {
		vm.PushNil(L)
		return
	}
	vm.PushRegistryReference(L, object.lua_ref)
}

push_attribute_value :: proc(L: ^vm.State, reference: i32) {
	if host := vm.ActorHost(L); host != nil {
		host.push_reference(host, L, reference)
		return
	}
	vm.PushRegistryReference(L, reference)
}

// Pushes the main VM's handle without asking whether the thread may see the instance.
Push_Main_Handle :: proc(L: ^vm.State, object: ^Object) -> bool {
	if object == nil {return false}
	if object.collectable != 0 && push_collectable_handle(L, object) {return true}
	if object.lua_ref <= 0 {return false}
	vm.PushRegistryReference(L, object.lua_ref)
	return true
}

object_from_argument :: proc(L: ^vm.State, index: int) -> ^Object {
	binding := vm.UserdataBindingOf(L, index)
	if binding == nil || binding.name != "Instance" {return nil}

	object := cast(^Object)vm.UserdataValue(L, index)
	if !Object_Is_Accessible(L, object) {return nil}
	return object
}

is_object_method :: proc(name: string) -> bool {
	switch name {
	case "GetActor",
	     "Clone",
	     "Destroy",
	     "ClearAllChildren",
	     "FindFirstChild",
	     "FindFirstChildOfClass",
	     "FindFirstChildWhichIsA",
	     "FindFirstAncestor",
	     "FindFirstAncestorOfClass",
	     "FindFirstAncestorWhichIsA",
	     "GetChildren",
	     "GetDescendants",
	     "GetFullName",
	     "GetProperties",
	     "IsA",
	     "IsAncestorOf",
	     "IsDescendantOf",
	     "GetAttribute",
	     "GetAttributes",
	     "GetAttributeChangedSignal",
	     "FindFirstDescendant",
	     "SetAttribute",
	     "AddTag",
	     "RemoveTag",
	     "HasTag",
	     "GetTags",
	     "WaitForChild",
	     "WaitForChildOfClass",
	     "GetPropertyChangedSignal":
		return true
	}

	return false
}

object_method :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()

	method := vm.ArgString(L, int(vm.UpvalueIndex(1)))
	binding := vm.UserdataBindingOf(L, 1)
	object := object_from_argument(L, 1)
	if object == nil {
		if method == "Destroy" &&
		   binding != nil &&
		   binding.name == "Instance" &&
		   vm.UserdataValue(L, 1) == nil {
			return 0
		}
		return vm.RaiseError(L, "expected an Instance")
	}

	method_ctx: rawptr = nil

	if binding != nil {
		method_ctx = binding.ctx
	}

	result_count, handled := descriptor_namecall(L, object, method_ctx, method)

	if handled {
		return result_count
	}

	return vm.RaiseError(L, "unknown Instance method")
}

Object_Get_Property :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	object := cast(^Object)value
	if object == nil {
		return false
	}

	switch key {
	case "ClassName":
		vm.PushString(L, Get_Class_Name(object))
	case "Name":
		vm.PushString(L, object.name)
	case "Archivable":
		vm.PushBoolean(L, object.archivable)
	case "CanReplicate":
		vm.PushBoolean(L, object.can_replicate)
	case "ReplicationMode":
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil ||
		   descriptor.registry == nil ||
		   descriptor.registry.enums == nil {return false}
		_ = enums.Push_Item_By_Value(
			L,
			descriptor.registry.enums,
			"ReplicationMode",
			i64(object.replication_mode),
		)
	case "ReplicationGroup":
		vm.PushString(L, object.replication_group)
	case "NetworkId":
		vm.PushNumber(L, f64(object.network_id))
	case "Parent":
		Push_Object(L, object.parent)
	case "UniqueId":
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil ||
		   descriptor.registry == nil ||
		   descriptor.registry.datatypes == nil {return false}
		datatypes.Push_UniqueId(L, descriptor.registry.datatypes, object.unique_id)
	case "Capabilities":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
		) {
			_ = vm.RaiseError(L, "Capabilities is restricted to internal scripts")
			return true
		}
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil ||
		   descriptor.registry == nil ||
		   descriptor.registry.datatypes == nil {return false}
		datatypes.Push_SecurityCapabilities(L, descriptor.registry.datatypes, object.capabilities)
	case "Sandboxed":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
		) {
			_ = vm.RaiseError(L, "Sandboxed is restricted to internal scripts")
			return true
		}
		vm.PushBoolean(L, object.sandboxed)
	case "IsInSandbox":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
		) {
			_ = vm.RaiseError(L, "IsInSandbox is restricted to internal scripts")
			return true
		}
		current := object
		is_sandboxed := false
		for current != nil {
			if current.sandboxed {
				is_sandboxed = true
				break
			}
			current = current.parent
		}
		vm.PushBoolean(L, is_sandboxed)
	case "ChildAdded":
		signals.Push(L, Object_Hierarchy_Signal(object, .Child_Added))
	case "ChildRemoved":
		signals.Push(L, Object_Hierarchy_Signal(object, .Child_Removed))
	case "DescendantAdded":
		signals.Push(L, Object_Hierarchy_Signal(object, .Descendant_Added))
	case "DescendantRemoving":
		signals.Push(L, Object_Hierarchy_Signal(object, .Descendant_Removing))
	case "AncestryChanged":
		signals.Push(L, Object_Hierarchy_Signal(object, .Ancestry_Changed))
	case "AttributeChanged":
		signals.Push(L, Object_Get_Named_Signal(object, .Attribute_Changed))
	case "Changed":
		signals.Push(L, Object_Changed_Signal(object))
	case "Destroying":
		signals.Push(L, Object_Get_Named_Signal(object, .Destroying))
	case:
		if is_object_method(key) {
			vm.PushString(L, key)
			vm.PushFunction(L, key, object_method, 1)
			return true
		}
		child := Find_First_Child(object, key)
		if child == nil {return false}
		Push_Object(L, child)
	}
	return true
}

render_3d_revision: u64

Render_Dirty_Source :: enum {
	Other,
	Hierarchy,
	Camera,
	Part,
	Object,
}

render_dirty_counts: [Render_Dirty_Source]u64

Render_3D_Dirty_Counts :: proc "contextless" () -> [Render_Dirty_Source]u64 {
	return render_dirty_counts
}

render_3d_viewport_ancestor :: proc(object: ^Object) -> bool {
	for current := object; current != nil; current = current.parent {
		if Is_A_Class(current, &ViewportFrame_Class) {return true}
	}
	return false
}

render_3d_contains_active_camera :: proc(object: ^Object) -> bool {
	if object == nil ||
	   object.signal_registry == nil ||
	   object.signal_registry.renderer == nil {return false}
	camera := cast(^Object)object.signal_registry.renderer.ActiveCamera
	return camera != nil && (camera == object || Is_Descendant_Of(camera, object))
}

render_3d_reparent_affects_world :: proc(object, previous, next: ^Object) -> bool {
	if render_3d_contains_active_camera(object) {return true}
	if Is_A_Class(object, &ViewportFrame_Class) {return false}
	old_preview := render_3d_viewport_ancestor(previous)
	new_preview := render_3d_viewport_ancestor(next)
	if old_preview || new_preview {
		return (previous != nil && !old_preview) || (next != nil && !new_preview)
	}
	return true
}

Render_3D_Mark_Object_Dirty :: proc(object: ^Object) {
	Render_Static_Object_Changed(object)
	if !render_3d_viewport_ancestor(object) || render_3d_contains_active_camera(object) {
		source := Render_Dirty_Source.Object
		if Is_A_Class(
			object,
			&Camera_Class,
		) {source = .Camera} else if Is_A_Class(object, &Part_Class) {source = .Part}
		Render_3D_Mark_Dirty(source)
	}
}

Render_3D_Mark_Dirty :: #force_inline proc "contextless" (source: Render_Dirty_Source = .Other) {
	render_3d_revision += 1
	render_dirty_counts[source] += 1
}

Render_3D_Revision :: #force_inline proc "contextless" () -> u64 {return render_3d_revision}


Object_Set_Property :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	key: string,
	value_index: int,
) -> bool {
	object := cast(^Object)value
	if object == nil {
		return false
	}

	switch key {
	case "Name":
		Set_Name(object, vm.ArgString(L, value_index))
	case "Archivable":
		object.archivable = vm.ArgBoolean(L, value_index)
	case "CanReplicate":
		object.can_replicate = vm.ArgBoolean(L, value_index)
	case "ReplicationMode":
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil ||
		   descriptor.registry == nil ||
		   descriptor.registry.enums == nil {return false}
		item := enums.Arg_Item(L, value_index, descriptor.registry.enums, "ReplicationMode")
		object.replication_mode = enums.ReplicationMode(item.value)
	case "ReplicationGroup":
		replacement := strings.clone(vm.ArgString(L, value_index))
		delete(object.replication_group)
		object.replication_group = replacement
	case "Parent":
		if vm.IsNil(L, value_index) {
			Set_Parent(object, nil)
			return true
		}

		parent := object_from_argument(L, value_index)
		if parent == nil {
			_ = vm.RaiseError(L, "Parent must be an Instance or nil")
			return true
		}
		if parent == object || Is_Descendant_Of(parent, object) {
			_ = vm.RaiseError(L, "cannot parent an Instance to itself or its descendant")
			return true
		}
		Set_Parent(object, parent)
	case "Capabilities":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
		) {
			_ = vm.RaiseError(L, "Capabilities is restricted to internal scripts")
			return true
		}
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil ||
		   descriptor.registry == nil ||
		   descriptor.registry.datatypes == nil {return false}
		object.capabilities = datatypes.Arg_SecurityCapabilities(
			L,
			value_index,
			descriptor.registry.datatypes,
		)
	case "Sandboxed":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN,
		) {
			_ = vm.RaiseError(L, "Sandboxed is restricted to internal scripts")
			return true
		}
		object.sandboxed = vm.ArgBoolean(L, value_index)
	case:
		return false
	}
	return true
}

append_descendants :: proc(result: ^[dynamic]^Object, object: ^Object) {
	for child in object.children {
		append(result, child)
		append_descendants(result, child)
	}
}

attribute_index :: proc(object: ^Object, name: string) -> int {
	if object == nil {return -1}
	for attribute, index in object.attributes {
		if attribute.name == name {return index}
	}
	return -1
}

Attribute_Name_Is_Valid :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 100 {return false}
	if len(name) >= 3 &&
	   (name[0] == 'R' || name[0] == 'r') &&
	   (name[1] == 'B' || name[1] == 'b') &&
	   (name[2] == 'X' || name[2] == 'x') {
		return false
	}
	for character in name {
		if (character >= 'a' && character <= 'z') ||
		   (character >= 'A' && character <= 'Z') ||
		   (character >= '0' && character <= '9') ||
		   character == '_' ||
		   character == '-' ||
		   character == '.' ||
		   character == '/' {
			continue
		}
		return false
	}
	return true
}

Attribute_Value_Is_Supported :: proc(L: ^vm.State, index: int) -> bool {
	#partial switch vm.TypeOf(L, index) {
	case .Nil, .Boolean, .Number, .Integer, .String, .Vector:
		return true
	case .Userdata:
		binding := vm.UserdataBindingOf(L, index)
		return binding != nil && binding.tag >= datatypes.DATATYPE_TAG_BASE
	}
	return false
}

Object_Attribute_Signal :: proc(object: ^Object, name: string) -> ^signals.Signal {
	if object == nil || object.destroyed {return nil}
	if object.event_state != nil {
		for entry in object.event_state.attribute_signals {
			if entry.name == name {return entry.signal}
		}
	}
	signal := Object_Create_Hierarchy_Signal(object)
	if signal != nil {
		state := Object_Ensure_Event_State(object)
		append(
			&state.attribute_signals,
			Object_Property_Signal{name = strings.clone(name), signal = signal},
		)
	}
	return signal
}

Object_Fire_Attribute_Changed :: proc(L: ^vm.State, object: ^Object, name: string) {
	if L == nil ||
	   object == nil ||
	   object.destroyed ||
	   object.event_state == nil ||
	   vm.Is_Closing() {return}
	stable_name := strings.clone(name)
	defer delete(stable_name)
	for entry in object.event_state.attribute_signals {
		if entry.name == stable_name {
			signals.Fire(L, entry.signal, 0)
			break
		}
	}
	if !object.destroyed &&
	   object.event_state != nil &&
	   object.event_state.attribute_changed != nil {
		vm.PushString(L, stable_name)
		signals.Fire(L, object.event_state.attribute_changed, 1)
		vm.Pop(L)
	}
}

Set_Attribute :: proc(L: ^vm.State, object: ^Object, name: string, input_index: int) -> bool {
	if !Attribute_Name_Is_Valid(name) {
		_ = vm.RaiseError(
			L,
			"attribute name must be 1-100 valid characters and cannot start with RBX",
		)
		return false
	}
	index := attribute_index(object, name)
	value_index := input_index
	if value_index < 0 {value_index = vm.StackTop(L) + value_index + 1}
	if vm.IsNil(L, value_index) {
		if index >= 0 {
			removed_name := strings.clone(name)
			defer delete(removed_name)
			vm.ReleaseValue(L, object.attributes[index].value_ref)
			delete(object.attributes[index].name)
			ordered_remove(&object.attributes, index)
			object.metadata_revision += 1
			Object_Fire_Attribute_Changed(L, object, removed_name)
		}
		return true
	}
	pushed_handle := false
	defer if pushed_handle {
		vm.Pop(L)
	}
	if vm.TypeOf(L, value_index) == .Userdata {
		if binding := vm.UserdataBindingOf(L, value_index);
		   binding != nil &&
		   binding.name == "Instance" &&
		   object.signal_registry != nil &&
		   object.signal_registry.datatypes != nil {
			handle := datatypes.InstanceHandle_From_Object_Ptr(
				object.signal_registry.datatypes,
				vm.UserdataValue(L, value_index),
			)
			datatypes.Push_InstanceHandle(L, object.signal_registry.datatypes, handle)
			value_index = vm.StackTop(L)
			pushed_handle = true
		}
	}
	if !Attribute_Value_Is_Supported(L, value_index) {
		_ = vm.RaiseError(L, "unsupported attribute value type")
		return false
	}
	if index >= 0 {
		vm.PushRegistryReference(L, object.attributes[index].value_ref)
		equal := vm.ValuesEqual(L, -1, value_index)
		if equal && vm.TypeOf(L, -1) == .Userdata && vm.TypeOf(L, value_index) == .Userdata {
			existing_binding := vm.UserdataBindingOf(L, -1)
			new_binding := vm.UserdataBindingOf(L, value_index)
			if existing_binding != nil &&
			   new_binding != nil &&
			   existing_binding.name == "InstanceHandle" &&
			   new_binding.name == "InstanceHandle" {
				existing_handle := cast(^datatypes.InstanceHandle)vm.UserdataValue(L, -1)
				new_handle := cast(^datatypes.InstanceHandle)vm.UserdataValue(L, value_index)
				if existing_handle != nil &&
				   new_handle != nil &&
				   existing_handle.network_id != new_handle.network_id &&
				   new_handle.network_id != 0 {
					vm.PushValue(L, value_index)
					healed_ref := vm.RetainValue(L)
					vm.Pop(L)
					vm.ReleaseValue(L, object.attributes[index].value_ref)
					object.attributes[index].value_ref = healed_ref
					object.metadata_revision += 1
				}
			}
		}
		vm.Pop(L)
		if equal {return true}
	}
	vm.PushValue(L, value_index)
	value_ref := vm.RetainValue(L)
	vm.Pop(L)
	if index >= 0 {
		vm.ReleaseValue(L, object.attributes[index].value_ref)
		object.attributes[index].value_ref = value_ref
	} else {
		append(
			&object.attributes,
			Object_Attribute{name = strings.clone(name), value_ref = value_ref},
		)
	}
	object.metadata_revision += 1
	Object_Fire_Attribute_Changed(L, object, name)
	return true
}

Tag_Name_Is_Valid :: proc(tag: string) -> bool {
	return len(tag) > 0 && len(tag) <= 100 && !strings.contains(tag, "\x00")
}

Object_Has_Tag :: proc(object: ^Object, tag: string) -> bool {
	return slice.contains(object.tags[:], tag)
}

Object_Is_In_DataModel :: proc(object: ^Object) -> bool {
	current := object
	for current != nil {
		if Is_A(current, "DataModel") {return true}
		current = current.parent
	}
	return false
}

object_fire_subtree_tag_signals :: proc(object: ^Object, added: bool) {
	if object == nil || object.destroyed {return}
	for tag in object.tags {
		Object_Fire_Tag_Signal(object, tag, added)
	}
	for child in object.children {
		object_fire_subtree_tag_signals(child, added)
	}
}

Object_Add_Tag :: proc(object: ^Object, tag: string) {
	if Object_Has_Tag(object, tag) {return}
	append(&object.tags, strings.clone(tag))
	if object.signal_registry != nil && len(object.tags) == 1 {
		object.signal_registry.tagged_objects[object] = true
	}
	object.metadata_revision += 1
	if Object_Is_In_DataModel(object) {
		Object_Fire_Tag_Signal(object, tag, true)
	}
}

Object_Remove_Tag :: proc(object: ^Object, tag: string) {
	for name, index in object.tags {
		if name != tag {continue}
		delete(name)
		ordered_remove(&object.tags, index)
		if object.signal_registry != nil && len(object.tags) == 0 {
			delete_key(&object.signal_registry.tagged_objects, object)
		}
		object.metadata_revision += 1
		if Object_Is_In_DataModel(object) {
			Object_Fire_Tag_Signal(object, tag, false)
		}
		return
	}
}

Object_Tag_Signal :: proc(registry: ^Registry, tag: string, added: bool) -> ^signals.Signal {
	if registry == nil || registry.signal_registry == nil || !Tag_Name_Is_Valid(tag) {
		return nil
	}

	bucket := &registry.tag_added_signals
	if !added {
		bucket = &registry.tag_removed_signals
	}
	if signal, ok := bucket[tag]; ok {
		return signal
	}

	signal := signals.Create(registry.signal_registry)
	if signal == nil {return nil}
	bucket[strings.clone(tag)] = signal
	return signal
}

Object_Fire_Tag_Signal :: proc(object: ^Object, tag: string, added: bool) {
	if object == nil ||
	   object.signal_registry == nil ||
	   object.signal_registry.signal_registry == nil {
		return
	}

	registry := object.signal_registry
	bucket := &registry.tag_added_signals
	if !added {
		bucket = &registry.tag_removed_signals
	}
	signal, ok := bucket[tag]
	if !ok || signal == nil {return}

	L := registry.signal_registry.L
	if L == nil {return}
	Push_Object(L, object)
	signals.Signal_Fire_Arguments(L, signal, vm.StackTop(L), 1)
	vm.Pop(L)
}

Object_Push_Tags :: proc(L: ^vm.State, object: ^Object) {
	vm.NewTable(L, len(object.tags))
	for tag, index in object.tags {
		vm.PushString(L, tag)
		vm.SetArrayValue(L, -2, index + 1)
	}
}

Object_Copy_Metadata :: proc(L: ^vm.State, source, destination: ^Object) {
	for attribute in source.attributes {
		vm.PushRegistryReference(L, attribute.value_ref)
		_ = Set_Attribute(L, destination, attribute.name, -1)
		vm.Pop(L)
	}
	for tag in source.tags {Object_Add_Tag(destination, tag)}
}

Object_Replace_Metadata :: proc(L: ^vm.State, source, destination: ^Object) {
	if source == destination {return}
	vm.PushNil(L)
	for len(destination.attributes) > 0 {
		_ = Set_Attribute(
			L,
			destination,
			destination.attributes[len(destination.attributes) - 1].name,
			-1,
		)
	}
	vm.Pop(L)
	for len(destination.tags) > 0 {
		Object_Remove_Tag(destination, destination.tags[len(destination.tags) - 1])
	}
	Object_Copy_Metadata(L, source, destination)
}

clone_base_state :: proc(L: ^vm.State, source: ^Object, destination: ^Object) {
	if source == nil || destination == nil {
		return
	}


	Set_Name(destination, source.name)
	destination.archivable = source.archivable
	destination.capabilities = source.capabilities
	destination.security_requirement = source.security_requirement
	destination.sandboxed = source.sandboxed
	destination.can_replicate = source.can_replicate
	destination.replication_mode = source.replication_mode
	delete(destination.replication_group)
	destination.replication_group = strings.clone(source.replication_group)
	if placeholder, found := Custom_Class_Placeholder_Name(source); found {
		Custom_Class_Mark_Placeholder(destination, placeholder)
	}


	Object_Copy_Metadata(L, source, destination)
	if source.imported_values != nil {
		for name, value_ref in source.imported_values^ {
			vm.PushRegistryReference(L, value_ref)
			values := Object_Ensure_Imported_Values(destination)
			values^[name] = vm.RetainValue(L)
			vm.Pop(L)
		}
	}
}

Clone_Object :: proc(L: ^vm.State, registry: ^Registry, source: ^Object) -> (^Object, bool) {
	if L == nil || registry == nil || source == nil {return nil, false}
	clones: map[^Object]^Object
	defer delete(clones)
	destination, ok := clone_object_tree(L, registry, source, &clones)
	if !ok {return nil, false}

	remap_cloned_instance_refs(L, registry, clones)
	Custom_Class_Run_Init_Tree(L, destination, clones)
	return destination, true
}

remap_cloned_instance_refs :: proc(
	L: ^vm.State,
	registry: ^Registry,
	clones: map[^Object]^Object,
) {
	for original, copy in clones {
		Audio_Remap_Cloned(original, copy, clones)
		Physics2D_Remap_Cloned(original, copy, clones)
		if copy.imported_values != nil && len(copy.imported_values^) != 0 {
			descriptor := Find_Class(registry, original.class.name)
			if descriptor != nil {imported_remap_references(L, descriptor, copy, clones)}
		}
		Custom_Class_Remap_Cloned(L, copy, clones)
		if Is_A_Class(original, &Model_Class) {
			model := cast(^Model)copy
			model.primary_part = clones[model.primary_part]
		}
		if Is_A_Class(original, &Cloth_Class) {
			cloth := cast(^Cloth)copy
			if endpoint := clones[cloth.attachment]; endpoint != nil {cloth.attachment = endpoint}
			if endpoint := clones[cloth.attachment1];
			   endpoint != nil {cloth.attachment1 = endpoint}
			for &pin in cloth.pin_attachments {if endpoint := clones[pin]; endpoint != nil {pin = endpoint}}
		}
		if Is_A_Class(original, &Constraint_Class) {
			constraint := cast(^Constraint)copy
			if endpoint := clones[constraint.attachment0]; endpoint != nil {
				constraint.attachment0 = endpoint
			}
			if endpoint := clones[constraint.attachment1]; endpoint != nil {
				constraint.attachment1 = endpoint
			}
		}
		if Is_A_Class(original, &Trail_Class) {
			trail := cast(^Trail)copy
			if endpoint := clones[trail.attachment0]; endpoint != nil {
				trail.attachment0 = endpoint
			}
			if endpoint := clones[trail.attachment1]; endpoint != nil {
				trail.attachment1 = endpoint
			}
		}
		if Is_A_Class(original, &Beam_Class) {
			beam := cast(^Beam)copy
			if endpoint := clones[beam.attachment0]; endpoint != nil {
				beam.attachment0 = endpoint
			}
			if endpoint := clones[beam.attachment1]; endpoint != nil {
				beam.attachment1 = endpoint
			}
		}
		if original.class == &Animation_Class {
			animation := cast(^Animation)copy
			if sequence := clones[animation.sequence]; sequence != nil {animation.sequence = sequence}
		}
		// A copied rig plays on its own mesh.
		if original.class == &Animator_Class {
			animator := cast(^Animator)copy
			if mesh := clones[animator.mesh_part]; mesh != nil {animator.mesh_part = mesh}
		}
		if original.class == &AnimationController_Class {
			controller := cast(^AnimationController)copy
			controller.mesh_part = (cast(^AnimationController)original).mesh_part
			if mesh := clones[controller.mesh_part]; mesh != nil {controller.mesh_part = mesh}
		}
		if original.class == &BillboardGui_Class {
			g := cast(^BillboardGui)copy
			if endpoint := clones[g.adornee]; endpoint != nil {g.adornee = endpoint}
			if endpoint := clones[g.player_to_hide_from];
			   endpoint != nil {g.player_to_hide_from = endpoint}
		}
		adornee: ^^Object
		switch original.class {
		case &SurfaceGui_Class:
			adornee = &(cast(^SurfaceGui)copy).adornee
		case &Highlight_Class, &SelectionBox_Class:
			adornee = &(cast(^Highlight)copy).adornee
		case &BoxHandleAdornment_Class:
			adornee = &(cast(^BoxHandleAdornment)copy).adornee
		case &ConeHandleAdornment_Class:
			adornee = &(cast(^ConeHandleAdornment)copy).adornee
		case &CylinderHandleAdornment_Class:
			adornee = &(cast(^CylinderHandleAdornment)copy).adornee
		case &LineHandleAdornment_Class:
			adornee = &(cast(^LineHandleAdornment)copy).adornee
		case &SphereHandleAdornment_Class:
			adornee = &(cast(^SphereHandleAdornment)copy).adornee
		case &ObjectValue_Class:
			adornee = &(cast(^ObjectValue)copy).value
		case &Handles_Class:
			adornee = &(cast(^Handles)copy).Adornee
		case &ArcHandles_Class:
			adornee = &(cast(^ArcHandles)copy).Adornee
		}
		if adornee != nil {
			if endpoint := clones[adornee^]; endpoint != nil {adornee^ = endpoint}
		}
		if original.class == &ViewportFrame_Class {
			frame := cast(^ViewportFrame)copy
			if camera := clones[cast(^Object)frame.current_camera];
			   camera != nil {frame.current_camera = cast(^Camera)camera}
		}
		if original.class == &NoCollisionConstraint_Class {
			c := cast(^NoCollisionConstraint)copy
			if endpoint := clones[c.part0]; endpoint != nil {c.part0 = endpoint}
			if endpoint := clones[c.part1]; endpoint != nil {c.part1 = endpoint}
		}
		if Is_A_Class(original, &CharacterPhysicsSolver_Class) {
			solver := cast(^CharacterPhysicsSolver)copy


			solver.rig_mesh = clones[solver.rig_mesh]
		}
		if Is_A_Class(original, &WeldConstraint_Class) {
			weld := cast(^WeldConstraint)copy
			if endpoint := clones[weld.part0]; endpoint != nil {weld.part0 = endpoint}
			if endpoint := clones[weld.part1]; endpoint != nil {weld.part1 = endpoint}
		}
		if Is_A_Class(original, &JointInstance_Class) {
			joint := cast(^JointInstance)copy
			if endpoint := clones[joint.part0]; endpoint != nil {joint.part0 = endpoint}
			if endpoint := clones[joint.part1]; endpoint != nil {joint.part1 = endpoint}
		}
	}
}

clone_object_tree :: proc(
	L: ^vm.State,
	registry: ^Registry,
	source: ^Object,
	clones: ^map[^Object]^Object,
) -> (
	^Object,
	bool,
) {
	if !source.archivable {return nil, false}
	if Sandbox_Class_Forbidden(source.class) {
		if _, sandboxed := vm.ThreadSandboxId(L); sandboxed {return nil, false}
	}
	destination, ok := Push_New(registry, &vm.VM{L = L}, Get_Class_Name(source), false)
	if !ok || destination == nil {return nil, false}

	clones^[source] = destination
	clone_base_state(L, source, destination)
	Clone_Class_State(registry, source.class, source, destination)
	clone_children_into(L, registry, source, destination, clones)
	if Is_A_Class(source, &ViewportFrame_Class) {
		ViewportFrame_Remap_Cloned_Camera(source, destination)
	}
	return destination, true
}

clone_object_children :: proc(L: ^vm.State, registry: ^Registry, source, destination: ^Object) {
	clones: map[^Object]^Object
	defer delete(clones)
	clones[source] = destination
	clone_children_into(L, registry, source, destination, &clones)
	remap_cloned_instance_refs(L, registry, clones)
}

clone_children_into :: proc(
	L: ^vm.State,
	registry: ^Registry,
	source, destination: ^Object,
	clones: ^map[^Object]^Object,
) {
	for child in source.children {
		if child == nil {continue}
		cloned_child, child_ok := clone_object_tree(L, registry, child, clones)
		if child_ok {
			Set_Parent(cloned_child, destination)
			vm.Pop(L)
		}
	}
}

append_class_properties :: proc(
	L: ^vm.State,
	registry: ^Registry,
	class: ^Class_Info,
	index: ^int,
) {
	if registry == nil || class == nil {
		return
	}

	append_class_properties(L, registry, class.parent, index)

	descriptor := Find_Class(registry, class.name)
	if descriptor == nil {
		return
	}

	custom := Custom_Class_Of_Info(class)
	for property in descriptor.properties {
		if custom != nil && custom_property_is_private(custom, property) {continue}
		vm.PushString(L, property)
		vm.SetArrayValue(L, -2, index^)
		index^ += 1
	}
}

Object_Namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	object := cast(^Object)value
	if object == nil {
		return 0, false
	}

	switch method {
	case "GetActor":
		actor := Actor_Ancestor(object)
		if actor == nil {vm.PushNil(L)} else {Push_Object(L, &actor.object)}
		return 1, true
	case "ContainsPoint":
		if !Is_A_Class(object, &GuiObject_Class) {return 0, false}
		x := f32(vm.ArgNumber(L, 2))
		y := f32(vm.ArgNumber(L, 3))
		vm.PushBoolean(L, GuiObject_contains_point(cast(^GuiObject)object, x, y))
		return 1, true
	case "Clone":
		if !object.archivable {
			vm.PushNil(L)
			return 1, true
		}

		descriptor := cast(^Class_Descriptor)ctx

		if descriptor == nil || descriptor.registry == nil {
			count := vm.RaiseError(L, "cannot clone Instance without a class registry")
			return count, true
		}

		_, ok := Clone_Object(L, descriptor.registry, object)

		if !ok {
			vm.PushNil(L)
			return 1, true
		}


		return 1, true
	case "Destroy":
		Destroy_Hierarchy(object)
		return 0, true
	case "ClearAllChildren":
		children := slice.clone(object.children[:])
		defer delete(children)
		for child in children {
			if child.parent == object && Object_Is_Accessible(L, child) {
				Destroy_Hierarchy(child)
			}
		}
		return 0, true
	case "FindFirstChild":
		if vm.TypeOf(L, 2) != .String {
			return vm.RaiseError(L, "FindFirstChild expects a string name"), true
		}
		name := vm.ArgString(L, 2)
		recursive := vm.ArgOptionalBoolean(L, 3, false)
		child := Find_First_Child(object, name)
		if recursive && child == nil {
			descendants: [dynamic]^Object
			append_descendants(&descendants, object)
			for descendant in descendants {
				if descendant.name == name {
					child = descendant
					break
				}
			}
			delete(descendants)
		}
		Push_Object(L, child)
		return 1, true
	case "FindFirstDescendant":
		name := vm.ArgString(L, 2)
		descendants: [dynamic]^Object
		defer delete(descendants)
		append_descendants(&descendants, object)
		for descendant in descendants {
			if descendant.name == name &&
			   !descendant.destroyed &&
			   Object_Is_Accessible(L, descendant) {
				Push_Object(L, descendant)
				return 1, true
			}
		}
		vm.PushNil(L)
		return 1, true
	case "FindFirstChildOfClass":
		class_name := vm.ArgString(L, 2)
		for child in object.children {
			if child != nil &&
			   !child.destroyed &&
			   child.class != nil &&
			   child.class.name == class_name &&
			   Object_Is_Accessible(L, child) {
				Push_Object(L, child)
				return 1, true
			}
		}
		vm.PushNil(L)
		return 1, true
	case "FindFirstChildWhichIsA":
		class_name := vm.ArgString(L, 2)
		recursive := vm.ArgOptionalBoolean(L, 3, false)
		child: ^Object = nil
		for candidate in object.children {
			if Is_A(candidate, class_name) {
				child = candidate
				break
			}
		}
		if recursive && child == nil {
			descendants: [dynamic]^Object
			append_descendants(&descendants, object)
			for descendant in descendants {
				if Is_A(descendant, class_name) {
					child = descendant
					break
				}
			}
			delete(descendants)
		}
		Push_Object(L, child)
		return 1, true
	case "WaitForChild":
		name := vm.ArgString(L, 2)
		if child := Find_First_Child(object, name); child != nil {
			Push_Object(L, child)
			return 1, true
		}
		if object.destroyed {
			Push_Object(L, nil)
			return 1, true
		}
		timeout := vm.ArgOptionalNumber(L, 3, 10)
		if math.is_nan(timeout) || timeout <= 0 {
			Push_Object(L, nil)
			return 1, true
		}
		if !vm.IsYieldable(L) {
			return vm.RaiseError(L, "WaitForChild must be called from a yieldable coroutine"), true
		}
		registry := object.signal_registry
		if registry == nil || registry.wait_for_child == nil {
			Push_Object(L, nil)
			return 1, true
		}
		return registry.wait_for_child(
				registry.wait_for_child_ctx,
				L,
				object,
				name,
				false,
				!math.is_inf(timeout),
				timeout,
			),
			true
	case "WaitForChildOfClass":
		class_name := vm.ArgString(L, 2)
		if child := Find_First_Child_Of_Class(object, class_name); child != nil {
			Push_Object(L, child)
			return 1, true
		}
		if object.destroyed {
			Push_Object(L, nil)
			return 1, true
		}
		timeout := vm.ArgOptionalNumber(L, 3, 10)
		if math.is_nan(timeout) || timeout <= 0 {
			Push_Object(L, nil)
			return 1, true
		}
		if !vm.IsYieldable(L) {
			return vm.RaiseError(
					L,
					"WaitForChildOfClass must be called from a yieldable coroutine",
				),
				true
		}
		registry := object.signal_registry
		if registry == nil || registry.wait_for_child == nil {
			Push_Object(L, nil)
			return 1, true
		}
		return registry.wait_for_child(
				registry.wait_for_child_ctx,
				L,
				object,
				class_name,
				true,
				!math.is_inf(timeout),
				timeout,
			),
			true
	case "FindFirstAncestor":
		name := vm.ArgString(L, 2)
		ancestor := object.parent
		for ancestor != nil {
			if ancestor.name == name {
				Push_Object(L, ancestor)
				return 1, true
			}
			ancestor = ancestor.parent
		}
		Push_Object(L, nil)
		return 1, true
	case "FindFirstAncestorWhichIsA":
		class_name := vm.ArgString(L, 2)
		ancestor := object.parent
		for ancestor != nil {
			if Is_A(ancestor, class_name) && Object_Is_Accessible(L, ancestor) {
				Push_Object(L, ancestor)
				return 1, true
			}
			ancestor = ancestor.parent
		}
		Push_Object(L, nil)
		return 1, true
	case "FindFirstAncestorOfClass":
		class_name := vm.ArgString(L, 2)
		ancestor := object.parent
		for ancestor != nil {
			if ancestor.class != nil &&
			   ancestor.class.name == class_name &&
			   Object_Is_Accessible(L, ancestor) {
				Push_Object(L, ancestor)
				return 1, true
			}
			ancestor = ancestor.parent
		}
		Push_Object(L, nil)
		return 1, true
	case "GetChildren":
		vm.NewTable(L, len(object.children))
		index := 0
		for child in object.children {
			if !Object_Is_Accessible(L, child) || child.lua_ref <= 0 {continue}
			Push_Object(L, child)
			index += 1
			vm.SetArrayValue(L, -2, index)
		}
		return 1, true
	case "GetDescendants":
		descendants: [dynamic]^Object
		append_descendants(&descendants, object)
		vm.NewTable(L, len(descendants))
		index := 0
		for descendant in descendants {
			if !Object_Is_Accessible(L, descendant) || descendant.lua_ref <= 0 {continue}
			Push_Object(L, descendant)
			index += 1
			vm.SetArrayValue(L, -2, index)
		}
		delete(descendants)
		return 1, true
	case "GetFullName":
		vm.PushString(L, Get_Full_Name(object))
		return 1, true
	case "GetAttribute":
		index := attribute_index(object, vm.ArgString(L, 2))
		if index < 0 {
			vm.PushNil(L)
		} else {
			push_attribute_value(L, object.attributes[index].value_ref)
		}
		return 1, true
	case "GetAttributes":
		vm.NewTable(L, 0, len(object.attributes))
		for attribute in object.attributes {
			push_attribute_value(L, attribute.value_ref)
			vm.SetField(L, -2, attribute.name)
		}
		return 1, true
	case "GetAttributeChangedSignal":
		name := vm.ArgString(L, 2)
		if !Attribute_Name_Is_Valid(name) {return vm.RaiseError(L, "invalid attribute name"), true}
		signals.Push(L, Object_Attribute_Signal(object, name))
		return 1, true
	case "SetAttribute":
		_ = Set_Attribute(L, object, vm.ArgString(L, 2), 3)
		return 0, true
	case "AddTag", "RemoveTag", "HasTag":
		tag := vm.ArgString(L, 2)
		if !Tag_Name_Is_Valid(tag) {return vm.RaiseError(L, "tag must be 1-100 characters"), true}
		switch method {
		case "AddTag":
			Object_Add_Tag(object, tag)
		case "RemoveTag":
			Object_Remove_Tag(object, tag)
		case "HasTag":
			vm.PushBoolean(L, Object_Has_Tag(object, tag)); return 1, true
		}
		return 0, true
	case "GetTags":
		Object_Push_Tags(L, object)
		return 1, true
	case "GetPropertyChangedSignal":
		property := vm.ArgString(L, 2)
		if !vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS) &&
		   !descriptor_has_property(L, object, ctx, property) {
			return vm.RaiseError(
					L,
					fmt.tprintf("%s is not a valid property name of %s", property, Get_Class_Name(object)),
				),
				true
		}
		signal := Object_Get_Or_Create_Property_Signal(object, property)
		if signal == nil {
			vm.PushNil(L)
			return 1, true
		}
		signals.Push(L, signal)
		return 1, true
	case "IsA":
		vm.PushBoolean(L, Is_A(object, vm.ArgString(L, 2)))
		return 1, true
	case "IsAncestorOf":
		vm.PushBoolean(L, Is_Ancestor_Of(object, object_from_argument(L, 2)))
		return 1, true
	case "IsDescendantOf":
		vm.PushBoolean(L, Is_Descendant_Of(object, object_from_argument(L, 2)))
		return 1, true
	case "GetProperties":
		descriptor := cast(^Class_Descriptor)ctx
		if descriptor == nil || descriptor.registry == nil {
			return vm.RaiseError(L, "cannot get properties without a class registry"), true
		}

		vm.NewTable(L, 0)

		index := 1
		append_class_properties(L, descriptor.registry, object.class, &index)

		return 1, true
	}

	return 0, false
}
