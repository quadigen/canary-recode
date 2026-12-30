package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:slice"
import "core:strings"

CUSTOM_CLASS_MAX_PROPERTIES :: 64
CUSTOM_CLASS_MAX_EVENTS :: 32
CUSTOM_CLASS_MAX_NAME :: 64

CUSTOM_CLASS_BASES := [?]string {
	"Folder",
	"Model",
	"Configuration",
	"Part",
	"Part2D",
	"Model2D",
	"Frame",
	"Instance",
}

Custom_Property :: struct {
	name:         string,
	type_name:    string,
	class_filter: string,
	replicate:    bool,
	private:      bool,
	default_ref:  i32,
}

Custom_Hook :: enum {
	Init,
	Get,
	Set,
	Changed,
	Namecall,
	Destroying,
}

CUSTOM_HOOK_NAMES := [Custom_Hook]string {
	.Init       = "Init",
	.Get        = "Get",
	.Set        = "Set",
	.Changed    = "Changed",
	.Namecall   = "Namecall",
	.Destroying = "Destroying",
}

Custom_Hook_Refs :: [Custom_Hook]i32

custom_hooks_enabled: bool
custom_hook_active: map[^Object]int

Custom_Class :: struct {
	undefined:    bool,
	hooks:        Custom_Hook_Refs,
	info:         ^Class_Info,
	descriptor:   ^Class_Descriptor,
	base:         ^Class_Descriptor,
	root:         ^Class_Descriptor,
	properties:   [dynamic]Custom_Property,
	events:       [dynamic]string,
	methods_ref:  i32,
	capabilities: vm.Thread_Security_Capabilities,
	signals:      map[^Object]map[string]^signals.Signal,
}

Custom_Class_Spec :: struct {
	name:       string,
	base:       string,
	properties: [dynamic]Custom_Property,
	events:     [dynamic]string,
}

custom_classes: map[^Class_Info]^Custom_Class

Custom_Class_Of_Info :: proc(info: ^Class_Info) -> ^Custom_Class {
	if info == nil || custom_classes == nil {return nil}
	return custom_classes[info]
}

Custom_Class_Of :: proc(object: ^Object) -> ^Custom_Class {
	if object == nil {return nil}
	return Custom_Class_Of_Info(object.class)
}

Is_Custom_Class_Name :: proc(registry: ^Registry, name: string) -> bool {
	descriptor := Find_Class(registry, name)
	return descriptor != nil && Custom_Class_Of_Info(descriptor.info) != nil
}

Custom_Property_Replicates :: proc(object_class: ^Class_Info, property: string) -> bool {
	for info := object_class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil {continue}
		for &entry in custom.properties {
			if entry.name == property {return entry.replicate}
		}
	}
	return true
}

custom_find_property :: proc(object: ^Object, key: string) -> ^Custom_Property {
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil {continue}
		for &entry in custom.properties {
			if entry.name == key {return &entry}
		}
	}
	return nil
}

custom_find_private :: proc(object: ^Object, key: string) -> ^Custom_Class {
	if custom_classes == nil {return nil}
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil {continue}
		for &entry in custom.properties {
			if entry.name == key {return custom if entry.private else nil}
		}
	}
	return nil
}

custom_property_is_private :: proc(custom: ^Custom_Class, name: string) -> bool {
	for &entry in custom.properties {
		if entry.name == name {return entry.private}
	}
	return false
}

custom_private_denied :: proc(L: ^vm.State, object: ^Object, key: string) -> ^Custom_Class {
	owner := custom_find_private(object, key)
	if owner == nil || vm.CapabilitiesRevoked(owner.capabilities) {return owner}
	for ref in owner.hooks {
		if ref <= 0 {continue}
		vm.PushRegistryReference(L, ref)
		inside := vm.CallerIsWithin(L, -1)
		vm.Pop(L)
		if inside {return nil}
	}
	if owner.methods_ref <= 0 {return owner}
	inside := false
	vm.PushRegistryReference(L, owner.methods_ref)
	vm.PushNil(L)
	for vm.Next(L, -2) {
		inside = vm.CallerIsWithin(L, -1)
		if inside {
			vm.Pop(L, 2)
			break
		}
		vm.Pop(L)
	}
	vm.Pop(L)
	return nil if inside else owner
}

custom_raise_private :: proc(L: ^vm.State, owner: ^Custom_Class, key: string) {
	_ = vm.RaiseError(
		L,
		fmt.tprintf(
			"%s is a private property of %s; only its own methods and hooks can use it",
			key,
			owner.info.name,
		),
	)
}

custom_find_event :: proc(object: ^Object, key: string) -> ^Custom_Class {
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil {continue}
		for event in custom.events {
			if event == key {return custom}
		}
	}
	return nil
}

custom_push_method :: proc(L: ^vm.State, object: ^Object, key: string) -> (^Custom_Class, bool) {
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil || custom.methods_ref <= 0 {continue}
		vm.PushRegistryReference(L, custom.methods_ref)
		_ = vm.GetField(L, -1, key)
		if vm.TypeOf(L, -1) == .Function {
			vm.Remove(L, -2)
			return custom, true
		}
		vm.Pop(L, 2)
	}
	return nil, false
}

custom_value_type_name :: proc(L: ^vm.State, index: int) -> string {
	#partial switch vm.TypeOf(L, index) {
	case .Nil, .None:
		return "nil"
	case .Boolean:
		return "boolean"
	case .Number, .Integer:
		return "number"
	case .String:
		return "string"
	case .Vector:
		return "Vector3"
	case .Userdata:
		header := vm.userdata_header(L, index)
		if header != nil && header.binding != nil {return header.binding.name}
		return "userdata"
	}
	return vm.TypeName(L, index)
}

custom_value_matches :: proc(
	L: ^vm.State,
	registry: ^Registry,
	property: ^Custom_Property,
	index: int,
) -> bool {
	actual := custom_value_type_name(L, index)
	if property.type_name == "Instance" {
		if actual == "nil" {return true}
		if actual != "Instance" {return false}
		object := object_from_argument(L, index)
		if object == nil {return false}
		return property.class_filter == "" || Is_A(object, property.class_filter)
	}
	if strings.has_prefix(property.type_name, "Enum.") {
		if registry == nil ||
		   registry.enums == nil ||
		   !vm.IsUserdataType(L, index, &registry.enums.item_binding) {return false}
		item := cast(^enums.Enum_Item)vm.UserdataValue(L, index)
		return(
			item != nil &&
			item.enum_type != nil &&
			item.enum_type.name == property.type_name[5:] \
		)
	}
	return actual == property.type_name
}

custom_type_supported :: proc(registry: ^Registry, type_name: string) -> bool {
	switch type_name {
	case "boolean", "number", "string", "Instance", "Vector3":
		return true
	}
	if strings.has_prefix(type_name, "Enum.") {return len(type_name) > 5}
	switch type_name {
	case "CFrame",
	     "Color3",
	     "Vector2",
	     "UDim",
	     "UDim2",
	     "Rect",
	     "NumberSequence",
	     "ColorSequence",
	     "Font",
	     "Spline":
		return true
	}
	return false
}

custom_valid_identifier :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > CUSTOM_CLASS_MAX_NAME {return false}
	if !(name[0] >= 'A' && name[0] <= 'Z') {return false}
	for c in transmute([]u8)name {
		if !((c >= 'A' && c <= 'Z') ||
			   (c >= 'a' && c <= 'z') ||
			   (c >= '0' && c <= '9') ||
			   c == '_') {
			return false
		}
	}
	return true
}

custom_base_allowed :: proc(base: ^Class_Descriptor) -> bool {
	if base == nil || !base.creatable {return false}
	if Custom_Class_Of_Info(base.info) != nil {return true}
	for name in CUSTOM_CLASS_BASES {
		if base.info.name == name {return true}
	}
	return false
}

custom_member_taken :: proc(registry: ^Registry, base: ^Class_Descriptor, name: string) -> bool {
	for info := base.info; info != nil; info = info.parent {
		descriptor := Find_Class(registry, info.name)
		if descriptor == nil {continue}
		for entry in descriptor.properties {if entry == name {return true}}
		for entry in descriptor.methods {if entry == name {return true}}
		for entry in descriptor.events {if entry == name {return true}}
		if name in descriptor.imported_properties {return true}
		if custom := Custom_Class_Of_Info(info); custom != nil {
			for &entry in custom.properties {if entry.name == name {return true}}
			for entry in custom.events {if entry == name {return true}}
		}
	}
	return false
}

custom_inherited_method_exists :: proc(
	L: ^vm.State,
	base: ^Class_Descriptor,
	name: string,
) -> bool {
	if L == nil || base == nil {return false}
	top := vm.StackTop(L)
	for info := base.info; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil || custom.methods_ref <= 0 {continue}
		vm.PushRegistryReference(L, custom.methods_ref)
		_ = vm.GetField(L, -1, name)
		found := vm.TypeOf(L, -1) == .Function
		vm.SetStackTop(L, top)
		if found {return true}
	}
	return false
}

custom_spec_release :: proc(L: ^vm.State, spec: ^Custom_Class_Spec) {
	for &property in spec.properties {
		if property.default_ref > 0 && L != nil {vm.ReleaseValue(L, property.default_ref)}
		delete(property.name)
		delete(property.type_name)
		delete(property.class_filter)
	}
	for event in spec.events {delete(event)}
	delete(spec.properties)
	delete(spec.events)
	delete(spec.name)
	delete(spec.base)
	spec^ = {}
}

custom_spec_matches :: proc(
	L: ^vm.State,
	custom: ^Custom_Class,
	spec: ^Custom_Class_Spec,
) -> bool {
	if custom.base.info.name != spec.base ||
	   len(custom.properties) != len(spec.properties) ||
	   len(custom.events) != len(spec.events) {return false}
	for &existing, i in custom.properties {
		incoming := &spec.properties[i]
		if existing.name != incoming.name ||
		   existing.type_name != incoming.type_name ||
		   existing.class_filter != incoming.class_filter ||
		   existing.replicate != incoming.replicate ||
		   existing.private != incoming.private {return false}
		vm.PushRegistryReference(L, existing.default_ref)
		vm.PushRegistryReference(L, incoming.default_ref)
		same := vm.ValuesEqual(L, -2, -1) || (vm.IsNil(L, -2) && vm.IsNil(L, -1))
		vm.Pop(L, 2)
		if !same {return false}
	}
	for event, i in custom.events {
		if event != spec.events[i] {return false}
	}
	return true
}

Custom_Class_Define :: proc(
	registry: ^Registry,
	L: ^vm.State,
	spec: ^Custom_Class_Spec,
	methods_ref: i32,
	capabilities: vm.Thread_Security_Capabilities,
	hooks: Custom_Hook_Refs = {},
) -> (
	^Custom_Class,
	string,
) {
	has_hooks := custom_hook_refs_any(hooks)
	if registry == nil || L == nil {return nil, "the class registry is unavailable"}
	if !custom_valid_identifier(spec.name) {
		return nil,
			"class names must start with an uppercase letter and use only letters, digits and underscores"
	}
	if existing := Find_Class(registry, spec.name); existing != nil {
		custom := Custom_Class_Of_Info(existing.info)
		if custom == nil {return nil, fmt.tprintf("%q is a built-in class", spec.name)}
		if !custom_spec_matches(L, custom, spec) {
			return nil, fmt.tprintf(
				"class %q is already defined with a different schema",
				spec.name,
			)
		}
		if methods_ref > 0 || has_hooks {
			if (custom.methods_ref > 0 || custom_hook_refs_any(custom.hooks)) &&
			   !vm.CapabilitiesRevoked(custom.capabilities) &&
			   !vm.ThreadTrustAtLeast(L, custom.capabilities) {
				return nil, fmt.tprintf(
					"class %q's methods were defined by a more trusted script",
					spec.name,
				)
			}
			if methods_ref > 0 {
				if custom.methods_ref > 0 {vm.ReleaseValue(L, custom.methods_ref)}
				custom.methods_ref = methods_ref
			}
			if has_hooks {
				for ref in custom.hooks {if ref > 0 {vm.ReleaseValue(L, ref)}}
				custom.hooks = hooks
				custom_hooks_enabled = true
			}
			custom.capabilities = capabilities
			custom_refresh_methods(custom, L)
		}
		custom_spec_release(L, spec)
		return custom, ""
	}
	base := Find_Class(registry, spec.base)
	if !custom_base_allowed(base) {
		return nil, fmt.tprintf(
			"%q can't be extended; use Folder, Model, Configuration, Part, Frame or another custom class",
			spec.base,
		)
	}
	if len(spec.properties) > CUSTOM_CLASS_MAX_PROPERTIES {return nil, "too many properties"}
	if len(spec.events) > CUSTOM_CLASS_MAX_EVENTS {return nil, "too many events"}
	seen: map[string]bool
	defer delete(seen)
	for &property in spec.properties {
		if !custom_valid_identifier(property.name) {
			return nil, fmt.tprintf("invalid property name %q", property.name)
		}
		if property.name in seen || custom_member_taken(registry, base, property.name) {
			return nil, fmt.tprintf("property %q clashes with an existing member", property.name)
		}
		seen[property.name] = true
		if !custom_type_supported(registry, property.type_name) {
			return nil, fmt.tprintf(
				"property %q has unsupported type %q",
				property.name,
				property.type_name,
			)
		}
		if strings.has_prefix(property.type_name, "Enum.") {
			if registry.enums == nil ||
			   enums.find_type(registry.enums, property.type_name[5:]) == nil {
				return nil, fmt.tprintf(
					"property %q uses unknown enum %q",
					property.name,
					property.type_name,
				)
			}
		}
		vm.PushRegistryReference(L, property.default_ref)
		matches := custom_value_matches(L, registry, &property, -1)
		missing := vm.IsNil(L, -1) && property.type_name != "Instance"
		vm.Pop(L)
		if missing {return nil, fmt.tprintf("property %q needs a Default", property.name)}
		if !matches {
			return nil, fmt.tprintf(
				"the Default of %q isn't a %s",
				property.name,
				property.type_name,
			)
		}
	}
	for event in spec.events {
		if !custom_valid_identifier(
			event,
		) {return nil, fmt.tprintf("invalid event name %q", event)}
		if event in seen || custom_member_taken(registry, base, event) {
			return nil, fmt.tprintf("event %q clashes with an existing member", event)
		}
		seen[event] = true
	}

	custom := new(Custom_Class)
	custom.base = base
	custom.root = base
	if parent_custom := Custom_Class_Of_Info(base.info);
	   parent_custom != nil {custom.root = parent_custom.root}
	custom.properties = spec.properties
	custom.events = spec.events
	custom.methods_ref = methods_ref
	custom.capabilities = capabilities
	custom.hooks = hooks
	if has_hooks {custom_hooks_enabled = true}
	custom.info = new(Class_Info)
	custom.info^ = Class_Info {
		name        = spec.name,
		parent      = base.info,
		gui_render  = base.info.gui_render,
		gui_input   = base.info.gui_input,
		render_kind = base.info.render_kind,
	}
	delete(spec.base)
	spec^ = {}

	property_names: [dynamic]string
	defer delete(property_names)
	for &property in custom.properties {append(&property_names, property.name)}
	if custom_classes == nil {custom_classes = make(map[^Class_Info]^Custom_Class)}
	custom_classes[custom.info] = custom

	Register_Class(
		registry,
		custom.info,
		custom_class_unbound,
		custom_class_destroy,
		creatable = true,
		get = custom_class_get,
		set = custom_class_set,
		namecall = custom_class_namecall,
		_step = base._step,
		_step_phase = base._step_phase,
		clone = custom_class_clone,
		properties = property_names[:],
		events = custom.events[:],
		construct_with_ctx = custom_class_create,
		construct_ctx = custom,
		parallel_get = custom_class_parallel_get,
		parallel_set = custom_class_parallel_set,
		render_state = base.render_state,
	)
	custom.descriptor = Find_Class(registry, custom.info.name)
	for info := base.info; info != nil; info = info.parent {
		ancestor := Find_Class(registry, info.name)
		if ancestor == nil {continue}
		for rule in ancestor.member_security {append(&custom.descriptor.member_security, rule)}
	}
	custom_refresh_methods(custom, L)
	Custom_Class_Adopt_Placeholders(registry, L, custom)
	if registry.custom_class_defined != nil {
		registry.custom_class_defined(registry.custom_class_defined_ctx, custom.info.name)
	}
	return custom, ""
}

custom_refresh_methods :: proc(custom: ^Custom_Class, L: ^vm.State) {
	if custom.descriptor == nil {return}
	clear(&custom.descriptor.methods)
	if custom.methods_ref <= 0 {return}
	vm.PushRegistryReference(L, custom.methods_ref)
	vm.PushNil(L)
	for vm.Next(L, -2) {
		if vm.TypeOf(L, -2) == .String && vm.TypeOf(L, -1) == .Function {
			name, _ := vm.ToString(L, -2)
			append(&custom.descriptor.methods, strings.clone(name))
		}
		vm.Pop(L)
	}
	vm.Pop(L)
}

custom_class_unbound :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	return nil
}

custom_class_create :: proc(
	ctx: rawptr,
	renderer: ^Renderer_Object,
	data_model: rawptr,
) -> ^Object {
	custom := cast(^Custom_Class)ctx
	if custom == nil {return nil}
	base := custom.base
	object: ^Object
	if base.construct_with_ctx != nil {
		object = base.construct_with_ctx(base.construct_ctx, renderer, data_model)
	} else if base.construct != nil {
		object = base.construct(renderer, data_model)
	}
	if object == nil {return nil}
	object.class = custom.info
	object.name = custom.info.name
	return object
}

custom_class_release_signals :: proc(object: ^Object) {
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil {continue}
		if events, found := custom.signals[object]; found {
			for _, signal in events {signals.Destroy(signal)}
			delete(events)
			delete_key(&custom.signals, object)
		}
	}
}

custom_class_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	custom := Custom_Class_Of(object)
	if custom == nil {
		Object_Destroy(object)
		free(object)
		return
	}
	custom_class_release_signals(object)
	object.class = custom.root.info
	custom.root.destroy(object, renderer)
}

custom_class_clone :: proc(source, destination: ^Object) {
	custom := Custom_Class_Of(source)
	if custom != nil && custom.root.clone != nil {custom.root.clone(source, destination)}
}

custom_push_property :: proc(L: ^vm.State, object: ^Object, property: ^Custom_Property) {
	if ref, stored := object_imported_value(object, property.name); stored {
		vm.PushRegistryReference(L, ref)
		if property.type_name == "Instance" {
			value := object_from_argument(L, -1)
			vm.Pop(L)
			if value == nil || value.destroyed {vm.PushNil(L)} else {Push_Object(L, value)}
		}
		return
	}
	vm.PushRegistryReference(L, property.default_ref)
}

custom_event_signal :: proc(
	custom: ^Custom_Class,
	object: ^Object,
	name: string,
) -> ^signals.Signal {
	if object.signal_registry == nil || object.signal_registry.signal_registry == nil {return nil}
	if custom.signals == nil {custom.signals = make(map[^Object]map[string]^signals.Signal)}
	events := custom.signals[object]
	signal := events[name]
	if signal == nil {
		signal = signals.Create(object.signal_registry.signal_registry)
		events[name] = signal
		custom.signals[object] = events
	}
	return signal
}

custom_class_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	if property := custom_find_property(object, key); property != nil {
		custom_push_property(L, object, property)
		return true
	}
	if owner := custom_find_event(object, key); owner != nil {
		signal := custom_event_signal(owner, object, key)
		if signal == nil {return false}
		signals.Push(L, signal)
		return true
	}
	if _, found := custom_push_method(L, object, key); found {
		vm.Pop(L)
		vm.PushUserdataMethod(L, key)
		return true
	}
	custom := Custom_Class_Of(object)
	if custom != nil && custom.root.get != nil {
		return custom.root.get(L, object, datatype_registry, enum_registry, key)
	}
	return false
}

custom_class_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	if property := custom_find_property(object, key); property != nil {
		if !custom_value_matches(L, object.signal_registry, property, value_index) {
			_ = vm.RaiseError(
				L,
				fmt.tprintf(
					"%s.%s expects %s, got %s",
					object.class.name,
					key,
					property.type_name,
					custom_value_type_name(L, value_index),
				),
			)
			return true
		}
		if previous, stored := object_imported_value(object, key); stored {
			vm.ReleaseValue(L, previous)
		}
		values := Object_Ensure_Imported_Values(object)
		values^[property.name] = vm.RetainValue(L, value_index)
		return true
	}
	if custom_find_event(object, key) != nil {
		_ = vm.RaiseError(L, fmt.tprintf("%s is an event and can't be assigned", key))
		return true
	}
	custom := Custom_Class_Of(object)
	if custom != nil && custom.root.set != nil {
		return custom.root.set(L, object, datatype_registry, enum_registry, key, value_index)
	}
	return false
}

custom_class_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	base := vm.StackTop(L)
	if owner, found := custom_push_method(L, object, method); found {
		if vm.CapabilitiesRevoked(owner.capabilities) {
			vm.Pop(L)
			return vm.RaiseError(
					L,
					fmt.tprintf(
						"%s:%s can't run because the mod that defined %s was unloaded",
						object.class.name,
						method,
						owner.info.name,
					),
				),
				true
		}
		for index in 1 ..= base {vm.PushValue(L, index)}
		previous := vm.GetThreadSecurityCapabilities(L)
		vm.SetThreadSecurityCapabilities(L, owner.capabilities)
		ok, err := vm.ProtectedCall(L, base, vm.MULTIPLE_RESULTS)
		vm.SetThreadSecurityCapabilities(L, previous)
		if !ok {
			vm.SetStackTop(L, base)
			return vm.RaiseError(L, err), true
		}
		return i32(vm.StackTop(L) - base), true
	}
	custom := Custom_Class_Of(object)
	if custom != nil && custom.root.namecall != nil {
		return custom.root.namecall(L, object, datatype_registry, enum_registry, method)
	}
	return 0, false
}

custom_class_parallel_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	custom := Custom_Class_Of(object)
	if custom != nil && custom.root.parallel_get != nil {
		return custom.root.parallel_get(L, object, datatype_registry, enum_registry, key)
	}
	return false
}

custom_class_parallel_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	custom := Custom_Class_Of(object)
	if custom != nil && custom.root.parallel_set != nil {
		return custom.root.parallel_set(
			L,
			object,
			datatype_registry,
			enum_registry,
			key,
			value_index,
		)
	}
	return false
}

custom_placeholders: map[^Object]string

CUSTOM_INTERNED_KEY_LIMIT :: 4096

custom_interned_keys: map[string]string

custom_intern_key :: proc(key: string) -> (string, bool) {
	if existing, found := custom_interned_keys[key]; found {return existing, true}
	if len(custom_interned_keys) >= CUSTOM_INTERNED_KEY_LIMIT {return "", false}
	owned := strings.clone(key)
	custom_interned_keys[owned] = owned
	return owned, true
}

Custom_Class_Mark_Placeholder :: proc(object: ^Object, class_name: string) {
	if object == nil {return}
	if previous, found := custom_placeholders[object]; found {delete(previous)}
	custom_placeholders[object] = strings.clone(class_name)
}

Custom_Class_Placeholder_Name :: proc(object: ^Object) -> (string, bool) {
	if object == nil || len(custom_placeholders) == 0 {return "", false}
	name, found := custom_placeholders[object]
	return name, found
}

Custom_Class_Forget_Placeholder :: proc(object: ^Object) {
	if object == nil || len(custom_placeholders) == 0 {return}
	if name, found := custom_placeholders[object]; found {
		delete(name)
		delete_key(&custom_placeholders, object)
	}
}

Custom_Class_Serialized_Name :: proc(object: ^Object) -> (string, string) {
	if custom := Custom_Class_Of(object); custom != nil {
		return custom.info.name, custom.root.info.name
	}
	if name, found := Custom_Class_Placeholder_Name(object); found {
		return name, object.class.name
	}
	return object.class.name, ""
}

rebind_handles :: proc(
	registry: ^Registry,
	object: ^Object,
	binding: ^vm.Userdata_Binding,
) {
	object.handle_binding = binding
	if !object.actor_handles || registry.actor_handles_rebind == nil {return}
	registry.actor_handles_rebind(registry.actor_handles_ctx, object)
}

Custom_Class_Adopt_Placeholders :: proc(registry: ^Registry, L: ^vm.State, custom: ^Custom_Class) {
	adopt: [dynamic]^Object
	defer delete(adopt)
	for object, name in custom_placeholders {
		if name == custom.info.name {append(&adopt, object)}
	}
	for object in adopt {
		Custom_Class_Forget_Placeholder(object)
		if object.destroyed || object.class != custom.root.info {continue}
		root_descriptor := Find_Class(registry, custom.root.info.name)
		if root_descriptor != nil {
			for instance, index in root_descriptor.instances {
				if instance == object {ordered_remove(&root_descriptor.instances, index); break}
			}
		}
		object.class = custom.info
		append(&custom.descriptor.instances, object)
		if object.lua_ref > 0 {
			vm.PushRegistryReference(L, object.lua_ref)
			vm.RebindUserdata(L, -1, &custom.descriptor.binding)
			vm.Pop(L)
		}
		rebind_handles(registry, object, &custom.descriptor.binding)
		if object.imported_values != nil {
			for &property in custom.properties {
				ref, stored := object.imported_values^[property.name]
				if !stored {continue}
				vm.PushRegistryReference(L, ref)
				valid := custom_value_matches(L, registry, &property, -1)
				vm.Pop(L)
				if !valid {
					vm.ReleaseValue(L, ref)
					delete_key(object.imported_values, property.name)
				}
			}
		}
		if registry.custom_class_adopted != nil {
			registry.custom_class_adopted(registry.custom_class_adopted_ctx, object)
		}
		Custom_Class_Run_Init_Logged(L, object)
	}
}

custom_hook_refs_any :: proc(hooks: Custom_Hook_Refs) -> bool {
	for ref in hooks {if ref > 0 {return true}}
	return false
}

custom_release_hook_refs :: proc(L: ^vm.State, hooks: ^Custom_Hook_Refs) {
	for &ref in hooks {
		if ref > 0 {vm.ReleaseValue(L, ref)}
		ref = 0
	}
}

custom_find_hook :: proc(object: ^Object, hook: Custom_Hook) -> (^Custom_Class, i32) {
	if !custom_hooks_enabled || object == nil {return nil, 0}
	if object.destroyed && hook != .Destroying {return nil, 0}
	for info := object.class; info != nil; info = info.parent {
		custom := Custom_Class_Of_Info(info)
		if custom == nil || custom.hooks[hook] <= 0 {continue}
		if vm.CapabilitiesRevoked(custom.capabilities) {continue}
		return custom, custom.hooks[hook]
	}
	return nil, 0
}

custom_extended_by :: proc(custom: ^Custom_Class) -> ^Custom_Class {
	for _, other in custom_classes {
		if other != custom && !other.undefined && other.base == custom.descriptor {return other}
	}
	return nil
}

custom_strip_instance :: proc(L: ^vm.State, custom: ^Custom_Class, object: ^Object) {
	if object.imported_values != nil {
		for &property in custom.properties {
			ref, stored := object.imported_values^[property.name]
			if !stored {continue}
			vm.ReleaseValue(L, ref)
			delete_key(object.imported_values, property.name)
		}
	}
	if events, found := custom.signals[object]; found {
		for _, signal in events {signals.Destroy(signal)}
		delete(events)
		delete_key(&custom.signals, object)
	}
}

Custom_Class_Undefine :: proc(registry: ^Registry, L: ^vm.State, custom: ^Custom_Class) -> string {
	if registry == nil ||
	   L == nil ||
	   custom == nil ||
	   custom.undefined {return "the class isn't defined"}
	if child := custom_extended_by(custom); child != nil {
		return fmt.tprintf(
			"class %q is extended by %q; undefine %q first",
			custom.info.name,
			child.info.name,
			child.info.name,
		)
	}
	base := custom.base
	descriptor := custom.descriptor
	converted := slice.clone(descriptor.instances[:])
	defer delete(converted)
	clear(&descriptor.instances)
	for object in converted {
		if object == nil {continue}
		custom_strip_instance(L, custom, object)
		object.class = base.info
		append(&base.instances, object)
		if object.lua_ref > 0 {
			vm.PushRegistryReference(L, object.lua_ref)
			vm.RebindUserdata(L, -1, &base.binding)
			vm.Pop(L)
		}
		rebind_handles(registry, object, &base.binding)
	}

	for entry, index in registry.classes {
		if entry == descriptor {
			ordered_remove(&registry.classes, index)
			break
		}
	}
	registry.schema_generation += 1
	if registry.classes_by_name[custom.info.name] == descriptor {
		delete_key(&registry.classes_by_name, custom.info.name)
	}
	delete_key(&custom_classes, custom.info)
	custom.undefined = true
	if custom.methods_ref > 0 {vm.ReleaseValue(L, custom.methods_ref)}
	custom.methods_ref = 0
	custom_release_hook_refs(L, &custom.hooks)
	clear(&descriptor.methods)

	if registry.custom_class_undefined != nil {
		registry.custom_class_undefined(registry.custom_class_undefined_ctx, custom.info.name)
	}
	if registry.custom_class_adopted != nil {
		for object in converted {
			if object != nil && !object.destroyed {
				registry.custom_class_adopted(registry.custom_class_adopted_ctx, object)
			}
		}
	}
	return ""
}

Custom_Class_Undefine_Name :: proc(registry: ^Registry, L: ^vm.State, name: string) -> string {
	descriptor := Find_Class(registry, name)
	custom := descriptor != nil ? Custom_Class_Of_Info(descriptor.info) : nil
	if custom == nil {return fmt.tprintf("%q isn't a custom class", name)}
	return Custom_Class_Undefine(registry, L, custom)
}

Custom_Class_Undefine_Sandbox :: proc(registry: ^Registry, L: ^vm.State, sandbox_id: u16) {
	for {
		progress := false
		owned: [dynamic]^Custom_Class
		for _, custom in custom_classes {
			id, sandboxed := vm.CapabilitiesSandboxId(custom.capabilities)
			if sandboxed && id == sandbox_id {append(&owned, custom)}
		}
		for custom in owned {
			if custom_extended_by(custom) != nil {continue}
			if Custom_Class_Undefine(registry, L, custom) == "" {progress = true}
		}
		delete(owned)
		if !progress {return}
	}
}

custom_hook_busy :: proc(object: ^Object) -> bool {
	return custom_hook_active != nil && custom_hook_active[object] > 0
}

custom_invoke_hook :: proc(
	L: ^vm.State,
	owner: ^Custom_Class,
	object: ^Object,
	hook: Custom_Hook,
	argument_count: int,
	result_count: int,
) -> string {
	if custom_hook_active == nil {custom_hook_active = make(map[^Object]int)}
	custom_hook_active[object] += 1
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, owner.capabilities)
	ok, err := vm.ProtectedCall(L, argument_count, result_count)
	vm.SetThreadSecurityCapabilities(L, previous)
	depth := custom_hook_active[object] - 1
	if depth <=
	   0 {delete_key(&custom_hook_active, object)} else {custom_hook_active[object] = depth}
	if ok {return ""}
	message := fmt.tprintf("%s.%s hook: %s", owner.info.name, CUSTOM_HOOK_NAMES[hook], err)
	delete(err)
	return message
}

Custom_Class_Run_Init :: proc(L: ^vm.State, object: ^Object) -> string {
	owner, ref := custom_find_hook(object, .Init)
	if ref <= 0 || L == nil {return ""}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	return custom_invoke_hook(L, owner, object, .Init, 1, 0)
}

Custom_Class_Run_Init_Logged :: proc(L: ^vm.State, object: ^Object) {
	if err := Custom_Class_Run_Init(L, object); err != "" {
		fmt.eprintf("%s\n", err)
	}
}

Custom_Class_Run_Init_Tree :: proc(L: ^vm.State, root: ^Object, created: map[^Object]^Object) {
	if !custom_hooks_enabled || root == nil {return}
	created_set: map[^Object]bool
	defer delete(created_set)
	for _, copy in created {created_set[copy] = true}
	custom_run_init_walk(L, root, &created_set)
}

custom_run_init_walk :: proc(L: ^vm.State, object: ^Object, created: ^map[^Object]bool) {
	if object == nil || object.destroyed {return}
	if object in created^ {Custom_Class_Run_Init_Logged(L, object)}
	children := make([dynamic]^Object, 0, len(object.children), context.temp_allocator)
	for child in object.children {append(&children, child)}
	for child in children {custom_run_init_walk(L, child, created)}
}

Custom_Class_Run_Init_List :: proc(L: ^vm.State, objects: []^Object) {
	if !custom_hooks_enabled {return}
	for object in objects {Custom_Class_Run_Init_Logged(L, object)}
}

Custom_Hook_Get :: proc(L: ^vm.State, object: ^Object, key: string) -> bool {
	owner, ref := custom_find_hook(object, .Get)
	if ref <= 0 || custom_hook_busy(object) {return false}
	top := vm.StackTop(L)
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	vm.PushString(L, key)
	if err := custom_invoke_hook(L, owner, object, .Get, 2, vm.MULTIPLE_RESULTS); err != "" {
		vm.SetStackTop(L, top)
		_ = vm.RaiseError(L, err)
		return true
	}
	count := vm.StackTop(L) - top
	if count == 0 {return false}
	if count > 1 {vm.SetStackTop(L, top + 1)}
	return true
}

Custom_Hook_Set :: proc(
	L: ^vm.State,
	object: ^Object,
	key: string,
	value_index: int,
) -> (
	cancelled: bool,
) {
	owner, ref := custom_find_hook(object, .Set)
	if ref <= 0 || custom_hook_busy(object) {return false}
	top := vm.StackTop(L)
	absolute := value_index if value_index > 0 else top + 1 + value_index
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	vm.PushString(L, key)
	vm.PushValue(L, absolute)
	if err := custom_invoke_hook(L, owner, object, .Set, 3, 1); err != "" {
		vm.SetStackTop(L, top)
		_ = vm.RaiseError(L, err)
		return true
	}
	cancelled = vm.TypeOf(L, -1) == .Boolean && !vm.ArgBoolean(L, -1)
	vm.SetStackTop(L, top)
	return cancelled
}

Custom_Hook_Changed :: proc(L: ^vm.State, object: ^Object, key: string) {
	owner, ref := custom_find_hook(object, .Changed)
	if ref <= 0 || custom_hook_busy(object) {return}
	top := vm.StackTop(L)
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	vm.PushString(L, key)
	if err := custom_invoke_hook(L, owner, object, .Changed, 2, 0); err != "" {
		vm.SetStackTop(L, top)
		_ = vm.RaiseError(L, err)
		return
	}
	vm.SetStackTop(L, top)
}

Custom_Hook_Namecall :: proc(L: ^vm.State, object: ^Object, method: string) -> (i32, bool) {
	owner, ref := custom_find_hook(object, .Namecall)
	if ref <= 0 || custom_hook_busy(object) {return 0, false}
	top := vm.StackTop(L)
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	vm.PushString(L, method)
	for index in 2 ..= top {vm.PushValue(L, index)}
	argument_count := top + 1
	if top < 1 {argument_count = 2}
	if err := custom_invoke_hook(L, owner, object, .Namecall, argument_count, vm.MULTIPLE_RESULTS);
	   err != "" {
		vm.SetStackTop(L, top)
		return vm.RaiseError(L, err), true
	}
	count := vm.StackTop(L) - top
	if count == 0 {return 0, false}
	return i32(count), true
}

Custom_Hook_Destroying :: proc(object: ^Object) {
	owner, ref := custom_find_hook(object, .Destroying)
	if ref <= 0 || custom_hook_busy(object) {return}
	if object.signal_registry == nil || object.signal_registry.signal_registry == nil {return}
	L := object.signal_registry.signal_registry.L
	if L == nil {return}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushRegistryReference(L, ref)
	Push_Object(L, object)
	if err := custom_invoke_hook(L, owner, object, .Destroying, 1, 0); err != "" {
		fmt.eprintf("%s\n", err)
	}
}

classes_define :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if vm.ThreadIsParallel(L) {
		return vm.RaiseError(
			L,
			"Classes.define can't run in parallel; call task.synchronize() first",
		)
	}
	if denied := Sandbox_Check_Define(L); denied != "" {
		return vm.RaiseError(L, denied)
	}
	name := vm.ArgString(L, 1)
	if !vm.IsTable(L, 2) {return vm.RaiseError(L, "Classes.define expects a spec table")}
	spec := Custom_Class_Spec {
		name = strings.clone(name),
		base = strings.clone("Folder"),
	}
	if vm.GetField(L, 2, "Extends") == .String {
		base, _ := vm.ToString(L, -1)
		delete(spec.base)
		spec.base = strings.clone(base)
	}
	vm.Pop(L)

	failure := ""
	if vm.GetField(L, 2, "Properties") == .Table {
		names: [dynamic]string
		defer {for n in names {delete(n)}; delete(names)}
		vm.PushNil(L)
		for vm.Next(L, -2) {
			if vm.TypeOf(L, -2) == .String {
				key, _ := vm.ToString(L, -2)
				append(&names, strings.clone(key))
			} else if failure == "" {failure = "property names must be strings"}
			vm.Pop(L)
		}
		custom_sort_strings(names[:])
		for property_name in names {
			if failure != "" {break}
			_ = vm.GetField(L, -1, property_name)
			if !vm.IsTable(L, -1) {
				failure = fmt.tprintf("property %q must be a table with a Type", property_name)
				vm.Pop(L)
				break
			}
			property := Custom_Property {
				name      = strings.clone(property_name),
				replicate = true,
			}
			if vm.GetField(L, -1, "Type") == .String {
				type_name, _ := vm.ToString(L, -1)
				property.type_name = strings.clone(type_name)
			}
			vm.Pop(L)
			if vm.GetField(L, -1, "Class") == .String {
				filter, _ := vm.ToString(L, -1)
				property.class_filter = strings.clone(filter)
			}
			vm.Pop(L)
			if vm.GetField(L, -1, "Private") == .Boolean {property.private = vm.ArgBoolean(L, -1)}
			vm.Pop(L)
			property.replicate = !property.private
			if vm.GetField(L, -1, "Replicate") ==
			   .Boolean {property.replicate = vm.ArgBoolean(L, -1)}
			vm.Pop(L)
			_ = vm.GetField(L, -1, "Default")
			property.default_ref = vm.RetainValue(L, -1)
			vm.Pop(L)
			vm.Pop(L)
			append(&spec.properties, property)
			if property.type_name ==
			   "" {failure = fmt.tprintf("property %q needs a Type", property_name)}
		}
	}
	vm.Pop(L)

	if failure == "" {
		if vm.GetField(L, 2, "Events") == .Table {
			count := vm.RawLen(L, -1)
			for i in 1 ..= count {
				if vm.RawGetIndex(L, -1, i) == .String {
					event, _ := vm.ToString(L, -1)
					append(&spec.events, strings.clone(event))
				} else {failure = "Events must be a list of names"}
				vm.Pop(L)
			}
		}
		vm.Pop(L)
	}

	hooks: Custom_Hook_Refs
	if failure == "" {
		if vm.GetField(L, 2, "Hooks") == .Table {
			vm.PushNil(L)
			for vm.Next(L, -2) {
				hook_name := ""
				if vm.TypeOf(L, -2) == .String {hook_name, _ = vm.ToString(L, -2)}
				found := false
				for name, hook in CUSTOM_HOOK_NAMES {
					if name != hook_name {continue}
					found = true
					if vm.TypeOf(L, -1) != .Function {
						failure = fmt.tprintf("hook %q must be a function", hook_name)
					} else {
						hooks[hook] = vm.RetainValue(L, -1)
					}
				}
				if !found && failure == "" {
					failure = fmt.tprintf(
						"unknown hook %q; use Init, Get, Set, Changed, Namecall or Destroying",
						hook_name,
					)
				}
				vm.Pop(L)
				if failure != "" {
					vm.Pop(L)
					break
				}
			}
		} else if !vm.IsNil(L, -1) {
			failure = "Hooks must be a table of functions"
		}
		vm.Pop(L)
	}

	methods_ref: i32 = 0
	if failure == "" {
		if vm.GetField(L, 2, "Methods") == .Table {
			vm.NewTable(L)
			copy_table := vm.StackTop(L)
			vm.PushNil(L)
			for vm.Next(L, -3) {
				if vm.TypeOf(L, -2) != .String || vm.TypeOf(L, -1) != .Function {
					failure = "Methods must map names to functions"
					vm.Pop(L, 2)
					break
				}
				method_name, _ := vm.ToString(L, -2)
				if !custom_valid_identifier(method_name) {
					failure = fmt.tprintf("invalid method name %q", method_name)
					vm.Pop(L, 2)
					break
				}
				vm.PushValue(L, -2)
				vm.PushValue(L, -2)
				vm.RawSet(L, copy_table)
				vm.Pop(L)
			}
			if failure == "" {
				vm.SetReadOnly(L, copy_table)
				methods_ref = vm.RetainValue(L, copy_table)
			}
			vm.Pop(L)
		}
		vm.Pop(L)
	}

	if failure != "" {
		custom_spec_release(L, &spec)
		custom_release_hook_refs(L, &hooks)
		if methods_ref > 0 {vm.ReleaseValue(L, methods_ref)}
		return vm.RaiseError(L, failure)
	}
	if methods_ref > 0 {
		vm.PushRegistryReference(L, methods_ref)
		vm.PushNil(L)
		clash := ""
		for vm.Next(L, -2) {
			method_name, _ := vm.ToString(L, -2)
			for &property in spec.properties {if property.name == method_name {clash = property.name}}
			for event in spec.events {if event == method_name {clash = event}}
			if base := Find_Class(registry, spec.base);
			   base != nil &&
			   clash == "" &&
			   custom_member_taken(registry, base, method_name) &&
			   !custom_inherited_method_exists(L, base, method_name) {
				clash = method_name
			}
			vm.Pop(L)
		}
		vm.Pop(L)
		if clash != "" {
			custom_spec_release(L, &spec)
			custom_release_hook_refs(L, &hooks)
			vm.ReleaseValue(L, methods_ref)
			return vm.RaiseError(
				L,
				fmt.tprintf("method %q clashes with an existing member", clash),
			)
		}
	}

	custom, err := Custom_Class_Define(
		registry,
		L,
		&spec,
		methods_ref,
		vm.GetThreadSecurityCapabilities(L),
		hooks,
	)
	if custom == nil {
		custom_spec_release(L, &spec)
		custom_release_hook_refs(L, &hooks)
		if methods_ref > 0 {vm.ReleaseValue(L, methods_ref)}
		return vm.RaiseError(L, err)
	}
	return 0
}

custom_sort_strings :: proc(values: []string) {
	for i in 1 ..< len(values) {
		for j := i; j > 0 && values[j] < values[j - 1]; j -= 1 {
			values[j], values[j - 1] = values[j - 1], values[j]
		}
	}
}

Push_Custom_Class_Schema :: proc(L: ^vm.State, custom: ^Custom_Class) {
	vm.NewTable(L, 0, 5)
	vm.PushString(L, custom.info.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, custom.base.info.name)
	vm.SetField(L, -2, "Extends")
	vm.NewTable(L, len(custom.properties), 0)
	for &property, i in custom.properties {
		vm.NewTable(L, 0, 6)
		vm.PushString(L, property.name)
		vm.SetField(L, -2, "Name")
		vm.PushString(L, property.type_name)
		vm.SetField(L, -2, "Type")
		if property.class_filter != "" {
			vm.PushString(L, property.class_filter)
			vm.SetField(L, -2, "Class")
		}
		vm.PushBoolean(L, property.replicate)
		vm.SetField(L, -2, "Replicate")
		vm.PushBoolean(L, property.private)
		vm.SetField(L, -2, "Private")
		vm.PushRegistryReference(L, property.default_ref)
		vm.SetField(L, -2, "Default")
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "Properties")
	vm.NewTable(L, len(custom.events), 0)
	for event, i in custom.events {
		vm.PushString(L, event)
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "Events")
	methods: [dynamic]string
	defer delete(methods)
	if custom.descriptor !=
	   nil {for method in custom.descriptor.methods {append(&methods, method)}}
	custom_sort_strings(methods[:])
	vm.NewTable(L, len(methods), 0)
	for method, i in methods {
		vm.PushString(L, method)
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "Methods")
	vm.NewTable(L)
	hook_index := 1
	for name, hook in CUSTOM_HOOK_NAMES {
		if custom.hooks[hook] <= 0 {continue}
		vm.PushString(L, name)
		vm.RawSetIndex(L, -2, hook_index)
		hook_index += 1
	}
	vm.SetField(L, -2, "Hooks")
}

classes_get :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	descriptor := Find_Class(registry, vm.ArgString(L, 1))
	custom := descriptor != nil ? Custom_Class_Of_Info(descriptor.info) : nil
	if custom == nil {
		vm.PushNil(L)
		return 1
	}
	Push_Custom_Class_Schema(L, custom)
	return 1
}

classes_undefine :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if vm.ThreadIsParallel(L) {
		return vm.RaiseError(
			L,
			"Classes.undefine can't run in parallel; call task.synchronize() first",
		)
	}
	if denied := Sandbox_Check_Define(L); denied != "" {
		return vm.RaiseError(L, denied)
	}
	name := vm.ArgString(L, 1)
	descriptor := Find_Class(registry, name)
	custom := descriptor != nil ? Custom_Class_Of_Info(descriptor.info) : nil
	if custom == nil {return vm.RaiseError(L, fmt.tprintf("%q isn't a custom class", name))}
	if !vm.CapabilitiesRevoked(custom.capabilities) &&
	   !vm.ThreadTrustAtLeast(L, custom.capabilities) {
		return vm.RaiseError(L, fmt.tprintf("class %q was defined by a more trusted script", name))
	}
	if err := Custom_Class_Undefine(registry, L, custom); err != "" {
		return vm.RaiseError(L, err)
	}
	return 0
}

classes_list :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	names: [dynamic]string
	defer delete(names)
	for descriptor in registry.classes {
		if Custom_Class_Of_Info(descriptor.info) != nil {append(&names, descriptor.info.name)}
	}
	custom_sort_strings(names[:])
	vm.NewTable(L, len(names), 0)
	for name, i in names {
		vm.PushString(L, name)
		vm.RawSetIndex(L, -2, i + 1)
	}
	return 1
}

classes_fire :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	object := object_from_argument(L, 1)
	if object == nil {return vm.RaiseError(L, "Classes.fire expects an instance")}
	name := vm.ArgString(L, 2)
	owner := custom_find_event(object, name)
	if owner == nil {
		return vm.RaiseError(L, fmt.tprintf("%s has no custom event %q", object.class.name, name))
	}
	if !vm.ThreadTrustAtLeast(L, owner.capabilities) {
		return vm.RaiseError(
			L,
			fmt.tprintf("this script can't fire %s.%s", object.class.name, name),
		)
	}
	signal := custom_event_signal(owner, object, name)
	if signal == nil {return 0}
	count := vm.StackTop(L) - 2
	if count <= 0 {signals.Fire(L, signal, 0)} else {signals.Fire_From_Stack(L, signal, count)}
	return 0
}

classes_placeholder :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if !vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS) {
		return vm.RaiseError(L, "Classes.placeholder is only available to the editor")
	}
	object := object_from_argument(L, 1)
	if object == nil {return vm.RaiseError(L, "Classes.placeholder expects an instance")}
	if !vm.IsNoneOrNil(L, 2) {
		name := vm.ArgString(L, 2)
		if !custom_valid_identifier(name) || Find_Class(registry, name) != nil {
			return vm.RaiseError(L, fmt.tprintf("%q can't be used as a custom class name", name))
		}
		if Custom_Class_Of(object) != nil ||
		   !custom_base_allowed(Find_Class(registry, object.class.name)) {
			return vm.RaiseError(
				L,
				fmt.tprintf("a custom class can't extend %s", object.class.name),
			)
		}
		Custom_Class_Mark_Placeholder(object, name)
	}
	if name, found := Custom_Class_Placeholder_Name(object); found {
		vm.PushString(L, name)
	} else {
		vm.PushNil(L)
	}
	return 1
}

Install_Classes_Library :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	L := vm_state.L
	vm.NewTable(L, 0, 6)
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.define", classes_define, 1)
	vm.SetField(L, -2, "define")
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.undefine", classes_undefine, 1)
	vm.SetField(L, -2, "undefine")
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.get", classes_get, 1)
	vm.SetField(L, -2, "get")
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.list", classes_list, 1)
	vm.SetField(L, -2, "list")
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.fire", classes_fire, 1)
	vm.SetField(L, -2, "fire")
	vm.PushLightUserdata(L, registry)
	vm.PushFunction(L, "Classes.placeholder", classes_placeholder, 1)
	vm.SetField(L, -2, "placeholder")
	vm.SetReadOnly(L, -1)
	vm.SetGlobalFromStack(vm_state, "Classes")
}

custom_class_lists_property :: proc(registry: ^Registry, object: ^Object, key: string) -> bool {
	properties := Get_Properties(registry, object)
	defer delete(properties)
	for property in properties {
		if property == key {return true}
	}
	return false
}

Custom_Property_Is_Instance :: proc(registry: ^Registry, object: ^Object, key: string) -> bool {
	if object == nil {return false}
	if property := custom_find_property(object, key); property != nil {
		return property.type_name == "Instance"
	}
	if _, placeholder := Custom_Class_Placeholder_Name(object); placeholder {
		return !custom_class_lists_property(registry, object, key)
	}
	return false
}

Custom_Class_Store_Placeholder_Value :: proc(
	L: ^vm.State,
	registry: ^Registry,
	object: ^Object,
	key: string,
	value_index: int,
) -> bool {
	if _, placeholder := Custom_Class_Placeholder_Name(object); !placeholder {return false}
	if !custom_valid_identifier(key) || custom_class_lists_property(registry, object, key) {
		return false
	}
	interned, interned_ok := custom_intern_key(key)
	if !interned_ok {return false}
	values := Object_Ensure_Imported_Values(object)
	if previous, stored := values^[interned]; stored {
		vm.ReleaseValue(L, previous)
		delete_key(values, interned)
	} else if len(values^) >= CUSTOM_CLASS_MAX_PROPERTIES {
		return false
	}
	if vm.IsNil(L, value_index) {return true}
	values^[interned] = vm.RetainValue(L, value_index)
	return true
}

Custom_Class_Placeholder_Extras :: proc(registry: ^Registry, object: ^Object) -> [dynamic]string {
	result: [dynamic]string
	if _, placeholder := Custom_Class_Placeholder_Name(object); !placeholder {return result}
	if object.imported_values == nil {return result}
	for key in object.imported_values^ {
		if !custom_class_lists_property(registry, object, key) {append(&result, key)}
	}
	custom_sort_strings(result[:])
	return result
}

Custom_Class_Remap_Cloned :: proc(L: ^vm.State, copy: ^Object, clones: map[^Object]^Object) {
	if copy == nil || copy.imported_values == nil {return}
	_, placeholder := Custom_Class_Placeholder_Name(copy)
	for name, &value_ref in copy.imported_values^ {
		if !placeholder {
			property := custom_find_property(copy, name)
			if property == nil || property.type_name != "Instance" {continue}
		}
		vm.PushRegistryReference(L, value_ref)
		mapped := clones[object_from_argument(L, -1)]
		vm.Pop(L)
		if mapped == nil {continue}
		vm.ReleaseValue(L, value_ref)
		Push_Object(L, mapped)
		value_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
}
