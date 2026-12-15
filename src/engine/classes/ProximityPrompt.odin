package classes

import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:strings"

ProximityPrompt_Class := Class_Info {
	name   = "ProximityPrompt",
	parent = &Instance_Class,
}

ProximityPrompt_Event :: enum u8 {
	Triggered,
	PromptShown,
	PromptHidden,
	PromptButtonHoldBegan,
	PromptButtonHoldEnded,
}

ProximityPrompt :: struct {
	using object:            Object,
	action_text:             string,
	object_text:             string,
	hold_duration:           f64,
	max_activation_distance: f64,
	key_code:                enums.KeyCode,
	enabled:                 bool,
	triggered:               ^signals.Signal,
	prompt_shown:            ^signals.Signal,
	prompt_hidden:           ^signals.Signal,
	hold_began:              ^signals.Signal,
	hold_ended:              ^signals.Signal,
	shown:                   bool,
	holding:                 bool,
	hold_progress:           f64,
	key_was_down:            bool,
	ui_ensured:              bool,
}

PROXIMITY_PROMPT_DEFAULT_MAX_ACTIVATION_DISTANCE :: f64(10)
PROXIMITY_PROMPT_ROLE_TAG_PREFIX :: "ProximityPromptRole:"

ProximityPrompt_Init :: proc() -> ProximityPrompt {
	return ProximityPrompt {
		object = Object_Init(&ProximityPrompt_Class, "ProximityPrompt"),
		action_text = strings.clone("Interact"),
		max_activation_distance = PROXIMITY_PROMPT_DEFAULT_MAX_ACTIVATION_DISTANCE,
		key_code = .E,
		enabled = true,
	}
}

proximity_prompt_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	prompt := new(ProximityPrompt)
	prompt^ = ProximityPrompt_Init()
	return &prompt.object
}

proximity_prompt_ensure_signals :: proc(d: ^ProximityPrompt) {
	if d == nil ||
	   d.object.signal_registry == nil ||
	   d.object.signal_registry.signal_registry == nil {
		return
	}

	registry := d.object.signal_registry.signal_registry

	if d.triggered == nil {d.triggered = signals.Create(registry)}
	if d.prompt_shown == nil {d.prompt_shown = signals.Create(registry)}
	if d.prompt_hidden == nil {d.prompt_hidden = signals.Create(registry)}
	if d.hold_began == nil {d.hold_began = signals.Create(registry)}
	if d.hold_ended == nil {d.hold_ended = signals.Create(registry)}
}

proximity_prompt_free_signals :: proc(d: ^ProximityPrompt) {
	if d == nil {return}
	if d.triggered != nil {
		signals.Destroy(d.triggered)
		d.triggered = nil
	}
	if d.prompt_shown != nil {
		signals.Destroy(d.prompt_shown)
		d.prompt_shown = nil
	}
	if d.prompt_hidden != nil {
		signals.Destroy(d.prompt_hidden)
		d.prompt_hidden = nil
	}
	if d.hold_began != nil {
		signals.Destroy(d.hold_began)
		d.hold_began = nil
	}
	if d.hold_ended != nil {
		signals.Destroy(d.hold_ended)
		d.hold_ended = nil
	}
}

proximity_prompt_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	prompt := cast(^ProximityPrompt)object
	proximity_prompt_free_signals(prompt)
	delete(prompt.action_text)
	delete(prompt.object_text)
	Object_Destroy(object)
	free(prompt)
}

ProximityPrompt_Set_Action_Text :: proc(d: ^ProximityPrompt, value: string) {
	if d == nil {return}
	delete(d.action_text)
	d.action_text = strings.clone(value)
}

ProximityPrompt_Set_Object_Text :: proc(d: ^ProximityPrompt, value: string) {
	if d == nil {return}
	delete(d.object_text)
	d.object_text = strings.clone(value)
}

ProximityPrompt_Anchor_Position :: proc(
	d: ^ProximityPrompt,
) -> (
	datatypes.Vector3,
	^Object,
	bool,
) {
	if d == nil || d.destroyed {return {}, nil, false}
	parent := d.object.parent
	if !ClickDetector_Has_Working_Parent(parent) {return {}, nil, false}

	if Is_A_Class(parent, &BasePart_Class) {
		if !Is_A_Class(parent, &Part_Class) {return {}, nil, false}
		part := cast(^Part)parent
		return datatypes.CFrame_Position(Part_Get_Pivot(part)), parent, true
	}

	if Is_A_Class(parent, &Model_Class) {
		model := cast(^Model)parent
		if part := Model_Primary_Part(model); part != nil {
			return datatypes.CFrame_Position(Part_Get_Pivot(part)), &part.object, true
		}
		low, high: datatypes.Vector3
		found := false
		Model_Bounds(parent, &low, &high, &found)
		if !found {return {}, nil, false}
		return {(low.x + high.x) / 2, (low.y + high.y) / 2, (low.z + high.z) / 2}, nil, true
	}

	if part := click_detector_first_part_descendant(parent); part != nil {
		return datatypes.CFrame_Position(Part_Get_Pivot(part)), &part.object, true
	}
	return {}, nil, false
}

ProximityPrompt_Fire :: proc(
	L: ^vm.State,
	d: ^ProximityPrompt,
	player: ^Object,
	event: ProximityPrompt_Event,
) {
	if L == nil || d == nil || d.destroyed || player == nil || player.destroyed {return}
	proximity_prompt_ensure_signals(d)

	signal: ^signals.Signal
	switch event {
	case .Triggered:
		signal = d.triggered
	case .PromptShown:
		signal = d.prompt_shown
	case .PromptHidden:
		signal = d.prompt_hidden
	case .PromptButtonHoldBegan:
		signal = d.hold_began
	case .PromptButtonHoldEnded:
		signal = d.hold_ended
	}
	if signal == nil {return}

	Push_Object(L, player)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

proximity_prompt_find_container :: proc(d: ^ProximityPrompt) -> ^Object {
	if d == nil {return nil}
	for child in d.object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &BillboardGui_Class) {return child}
	}
	return nil
}

proximity_prompt_role_of :: proc(object: ^Object) -> string {
	if object == nil {return ""}
	for tag in object.tags {
		if strings.has_prefix(tag, PROXIMITY_PROMPT_ROLE_TAG_PREFIX) {
			return tag[len(PROXIMITY_PROMPT_ROLE_TAG_PREFIX):]
		}
	}
	return ""
}

proximity_prompt_key_name :: proc(d: ^ProximityPrompt) -> string {
	return fmt.tprintf("%v", d.key_code)
}

proximity_prompt_set_label_text :: proc(label: ^TextLabel, value: string) {
	if label == nil || label.text == value {return}
	copy := strings.clone(value)
	delete(label.owned_text)
	label.owned_text = copy
	label.text = copy
	text_render_layout_clear(&label.render_layout)
	Gui_Render_Mark_Dirty()
}

proximity_prompt_sync_labels_recursive :: proc(d: ^ProximityPrompt, object: ^Object) {
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &TextLabel_Class) {
			label := cast(^TextLabel)child
			switch proximity_prompt_role_of(child) {
			case "Action":
				proximity_prompt_set_label_text(label, d.action_text)
			case "Object":
				proximity_prompt_set_label_text(label, d.object_text)
			case "Key":
				proximity_prompt_set_label_text(label, proximity_prompt_key_name(d))
			}
		}
		proximity_prompt_sync_labels_recursive(d, child)
	}
}

ProximityPrompt_Sync_UI_Text :: proc(d: ^ProximityPrompt) {
	if d == nil || d.destroyed {return}
	container := proximity_prompt_find_container(d)
	if container == nil {return}
	proximity_prompt_sync_labels_recursive(d, container)
}

proximity_prompt_add_default_label :: proc(
	registry: ^Registry,
	L: ^vm.State,
	parent: ^Object,
	name: string,
	role: string,
	position: datatypes.UDim2,
	size: datatypes.UDim2,
	text_size: f32,
) {
	label_object := Add_Child(registry, L, parent, "TextLabel")
	if label_object == nil {return}
	Set_Name(label_object, name)
	append(
		&label_object.tags,
		strings.clone(strings.concatenate({PROXIMITY_PROMPT_ROLE_TAG_PREFIX, role})),
	)
	label := cast(^TextLabel)label_object
	label.position = position
	label.size = size
	label.bg_transparency = 1
	label.text_size = text_size
	label.text_color3 = {
		R = 1,
		G = 1,
		B = 1,
	}
	label.visible = true
}

ProximityPrompt_Ensure_UI :: proc(
	d: ^ProximityPrompt,
	registry: ^Registry,
	L: ^vm.State,
) -> ^Object {
	if d == nil || d.destroyed {return nil}
	if existing := proximity_prompt_find_container(d); existing != nil {return existing}
	if d.ui_ensured || registry == nil || L == nil {return nil}

	billboard_object := Add_Child(registry, L, &d.object, "BillboardGui")
	if billboard_object == nil {return nil}
	d.ui_ensured = true
	Set_Name(billboard_object, "PromptUI")
	billboard := cast(^BillboardGui)billboard_object
	billboard.enabled = false
	billboard.always_on_top = true
	billboard.size.X_Scale = 0
	billboard.size.X_Offset = 220
	billboard.size.Y_Scale = 0
	billboard.size.Y_Offset = 96

	container_object := Add_Child(registry, L, billboard_object, "Frame")
	if container_object == nil {return billboard_object}
	Set_Name(container_object, "Container")
	container := cast(^Frame)container_object
	container.position = {}
	container.size.X_Scale = 1
	container.size.X_Offset = 0
	container.size.Y_Scale = 1
	container.size.Y_Offset = 0
	container.bg_color = {
		R = 0.08,
		G = 0.08,
		B = 0.1,
	}
	container.bg_transparency = 0.25
	container.visible = true

	squircle_object := Add_Child(registry, L, container_object, "UISquircle")
	squircle := cast(^UISquircle)squircle_object

	backdrop_object := Add_Child(registry, L, container_object, "UIBackdrop")
	backdrop := cast(^UISquircle)backdrop_object

	proximity_prompt_add_default_label(
		registry,
		L,
		container_object,
		"KeyLabel",
		"Key",
		{X_Scale = 0, X_Offset = 8, Y_Scale = 0.5, Y_Offset = -16},
		{X_Scale = 0, X_Offset = 36, Y_Scale = 0, Y_Offset = 32},
		20,
	)
	proximity_prompt_add_default_label(
		registry,
		L,
		container_object,
		"ActionLabel",
		"Action",
		{X_Scale = 0, X_Offset = 52, Y_Scale = 0, Y_Offset = 8},
		{X_Scale = 1, X_Offset = -60, Y_Scale = 0, Y_Offset = 32},
		18,
	)
	proximity_prompt_add_default_label(
		registry,
		L,
		container_object,
		"ObjectLabel",
		"Object",
		{X_Scale = 0, X_Offset = 52, Y_Scale = 0, Y_Offset = 44},
		{X_Scale = 1, X_Offset = -60, Y_Scale = 0, Y_Offset = 28},
		14,
	)

	ProximityPrompt_Sync_UI_Text(d)
	return billboard_object
}

ProximityPrompt_Set_UI_Visible :: proc(d: ^ProximityPrompt, adornee: ^Object, visible: bool) {
	if d == nil || d.destroyed {return}
	container := proximity_prompt_find_container(d)
	if container == nil {return}
	billboard := cast(^BillboardGui)container
	if visible {
		if adornee != nil && !adornee.destroyed {billboard.adornee = adornee}
		billboard.enabled = true
	} else {
		billboard.enabled = false
	}
}

proximity_prompt_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	d := cast(^ProximityPrompt)object
	if d == nil || d.destroyed {return}
	if d.shown && d.enabled {return}
	container := proximity_prompt_find_container(d)
	if container == nil {return}
	billboard := cast(^BillboardGui)container
	billboard.enabled = false
}

proximity_prompt_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	d := cast(^ProximityPrompt)object
	switch key {
	case "ActionText":
		vm.PushString(L, d.action_text)
	case "ObjectText":
		vm.PushString(L, d.object_text)
	case "KeyCode":
		_ = enums.Push_Item_By_Value(L, enum_registry, "KeyCode", i64(d.key_code))
	case "HoldDuration":
		vm.PushNumber(L, d.hold_duration)
	case "HoldProgress":
		vm.PushNumber(L, d.hold_progress)
	case "MaxActivationDistance":
		vm.PushNumber(L, d.max_activation_distance)
	case "Enabled":
		vm.PushBoolean(L, d.enabled)
	case "Triggered":
		proximity_prompt_ensure_signals(d)
		signals.Push(L, d.triggered)
	case "PromptShown":
		proximity_prompt_ensure_signals(d)
		signals.Push(L, d.prompt_shown)
	case "PromptHidden":
		proximity_prompt_ensure_signals(d)
		signals.Push(L, d.prompt_hidden)
	case "PromptButtonHoldBegan":
		proximity_prompt_ensure_signals(d)
		signals.Push(L, d.hold_began)
	case "PromptButtonHoldEnded":
		proximity_prompt_ensure_signals(d)
		signals.Push(L, d.hold_ended)
	case:
		return false
	}
	return true
}

proximity_prompt_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	d := cast(^ProximityPrompt)object
	switch key {
	case "ActionText":
		ProximityPrompt_Set_Action_Text(d, vm.ArgString(L, value_index))
	case "ObjectText":
		ProximityPrompt_Set_Object_Text(d, vm.ArgString(L, value_index))
	case "KeyCode":
		if enum_registry == nil {return false}
		item := enums.Arg_Item(L, value_index, enum_registry, "KeyCode")
		if item == nil {return true}
		d.key_code = enums.KeyCode(item.value)
	case "HoldDuration":
		value := vm.ArgNumber(L, value_index)
		if math.is_nan(value) || math.is_inf(value) {return true}
		d.hold_duration = max(value, 0)
	case "MaxActivationDistance":
		value := vm.ArgNumber(L, value_index)
		if math.is_nan(value) || math.is_inf(value) {return true}
		d.max_activation_distance = max(value, 0)
	case "Enabled":
		d.enabled = vm.ArgBoolean(L, value_index)
	case:
		return false
	}
	return true
}

proximity_prompt_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ProximityPrompt)source
	dst := cast(^ProximityPrompt)destination

	ProximityPrompt_Set_Action_Text(dst, src.action_text)
	ProximityPrompt_Set_Object_Text(dst, src.object_text)
	dst.hold_duration = src.hold_duration
	dst.max_activation_distance = src.max_activation_distance
	dst.key_code = src.key_code
	dst.enabled = src.enabled
	dst.triggered = nil
	dst.prompt_shown = nil
	dst.prompt_hidden = nil
	dst.hold_began = nil
	dst.hold_ended = nil
	dst.shown = false
	dst.holding = false
	dst.hold_progress = 0
	dst.key_was_down = false
	dst.ui_ensured = false
}

Register_ProximityPrompt :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ProximityPrompt_Class,
		proximity_prompt_construct,
		proximity_prompt_destroy,
		_step = proximity_prompt_step,
		clone = proximity_prompt_clone,
		get = proximity_prompt_get,
		set = proximity_prompt_set,
		properties = []string {
			"ActionText",
			"ObjectText",
			"KeyCode",
			"HoldDuration",
			"MaxActivationDistance",
			"Enabled",
		},
		events = []string {
			"Triggered",
			"PromptShown",
			"PromptHidden",
			"PromptButtonHoldBegan",
			"PromptButtonHoldEnded",
		},
	)
}
