package classes

import assetstore "../assetstore"
import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import sdl3 "../platform"
import signals "../signals"
import vm "../vm"
import "core:math"
import "core:strings"

ClickDetector_Class := Class_Info {
	name   = "ClickDetector",
	parent = &Instance_Class,
}

ClickDetector_Action :: enum u8 {
	MouseClick,
	RightMouseClick,
	MouseHoverEnter,
	MouseHoverLeave,
}

ClickDetector :: struct {
	using object:            Object,
	cursor_icon:             string,
	cursor_icon_content:     datatypes.Content,
	max_activation_distance: f64,
	mouse_click:             ^signals.Signal,
	right_mouse_click:       ^signals.Signal,
	mouse_hover_enter:       ^signals.Signal,
	mouse_hover_leave:       ^signals.Signal,
	hovered:                 bool,
	cursor_image:            ^kineffi.KineSkiaImage,
	cursor_image_uri:        string,
}

CLICK_DETECTOR_DEFAULT_MAX_ACTIVATION_DISTANCE :: f64(32)
CLICK_DETECTOR_CURSOR_MAX_SIZE :: f32(64)

ClickDetector_Init :: proc() -> ClickDetector {
	return ClickDetector {
		object = Object_Init(&ClickDetector_Class, "ClickDetector"),
		max_activation_distance = CLICK_DETECTOR_DEFAULT_MAX_ACTIVATION_DISTANCE,
	}
}

click_detector_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	detector := new(ClickDetector)
	detector^ = ClickDetector_Init()
	return &detector.object
}

click_detector_ensure_signals :: proc(d: ^ClickDetector) {
	if d == nil ||
	   d.object.signal_registry == nil ||
	   d.object.signal_registry.signal_registry == nil {
		return
	}

	registry := d.object.signal_registry.signal_registry

	if d.mouse_click == nil {d.mouse_click = signals.Create(registry)}
	if d.right_mouse_click == nil {d.right_mouse_click = signals.Create(registry)}
	if d.mouse_hover_enter == nil {d.mouse_hover_enter = signals.Create(registry)}
	if d.mouse_hover_leave == nil {d.mouse_hover_leave = signals.Create(registry)}
}

click_detector_free_signals :: proc(d: ^ClickDetector) {
	if d == nil {return}
	if d.mouse_click != nil {
		signals.Destroy(d.mouse_click)
		d.mouse_click = nil
	}
	if d.right_mouse_click != nil {
		signals.Destroy(d.right_mouse_click)
		d.right_mouse_click = nil
	}
	if d.mouse_hover_enter != nil {
		signals.Destroy(d.mouse_hover_enter)
		d.mouse_hover_enter = nil
	}
	if d.mouse_hover_leave != nil {
		signals.Destroy(d.mouse_hover_leave)
		d.mouse_hover_leave = nil
	}
}

click_detector_destroy_cursor_image :: proc(d: ^ClickDetector) {
	if d == nil {return}
	if d.cursor_image != nil {
		kineffi.Kine_Skia_Image_Destroy(d.cursor_image)
		d.cursor_image = nil
	}
	delete(d.cursor_image_uri)
	d.cursor_image_uri = ""
}

click_detector_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	detector := cast(^ClickDetector)object
	click_detector_free_signals(detector)
	click_detector_destroy_cursor_image(detector)
	delete(detector.cursor_icon)
	delete(detector.cursor_icon_content.uri)
	Object_Destroy(object)
	free(detector)
}

ClickDetector_Set_Cursor_Icon :: proc(d: ^ClickDetector, uri: string, content: datatypes.Content) {
	if d == nil {return}
	delete(d.cursor_icon)
	delete(d.cursor_icon_content.uri)
	d.cursor_icon = strings.clone(uri)
	d.cursor_icon_content = datatypes.Content_Clone(content)
	if d.cursor_image_uri != d.cursor_icon {
		click_detector_destroy_cursor_image(d)
	}
}

click_detector_load_cursor_image :: proc(path: string) -> ^kineffi.KineSkiaImage {
	if strings.has_prefix(path, "builtin://") {
		data, found := ImageLabel_Resolve_Builtin_Image(path)
		if !found || len(data) == 0 {return nil}
		return kineffi.Kine_Skia_Image_LoadFromMemory(raw_data(data), uintptr(len(data)))
	}
	if strings.has_prefix(path, RUNTIME_IMAGE_PREFIX) {
		data, found := ImageLabel_Find_Runtime_Image(path)
		if !found || data == "" {return nil}
		return kineffi.Kine_Skia_Image_LoadFromMemory(raw_data(data), uintptr(len(data)))
	}
	DATA_SVG_PREFIX :: "data:image/svg+xml;utf8,"
	if strings.has_prefix(path, DATA_SVG_PREFIX) {
		data := path[len(DATA_SVG_PREFIX):]
		if data == "" {return nil}
		return kineffi.Kine_Skia_Image_LoadFromMemory(raw_data(data), uintptr(len(data)))
	}
	if data, found := assetstore.Resolve_Bytes(path); found && len(data) > 0 {
		return kineffi.Kine_Skia_Image_LoadFromMemory(raw_data(data), uintptr(len(data)))
	}
	if assetstore.Is_Uri(path) ||
	   strings.has_prefix(path, "rbxassetid://") ||
	   strings.has_prefix(path, "rbxasset://") ||
	   strings.has_prefix(path, "http://") ||
	   strings.has_prefix(path, "https://") {return nil}
	cpath := assetstore.Resolve_C_Path(path)
	if cpath == nil {return nil}
	defer delete(cpath)
	return kineffi.Kine_Skia_Image_LoadFromFile(cpath)
}

ClickDetector_Ensure_Cursor_Image :: proc(d: ^ClickDetector) -> bool {
	if d == nil || d.destroyed || d.cursor_icon == "" {return false}
	if d.cursor_image_uri == d.cursor_icon {return d.cursor_image != nil}
	click_detector_destroy_cursor_image(d)
	d.cursor_image_uri = strings.clone(d.cursor_icon)
	d.cursor_image = click_detector_load_cursor_image(d.cursor_icon)
	return d.cursor_image != nil
}

ClickDetector_Cursor_Image :: proc(d: ^ClickDetector) -> ^kineffi.KineSkiaImage {
	if d == nil {return nil}
	return d.cursor_image
}

ClickDetector_Has_Working_Parent :: proc(parent: ^Object) -> bool {
	if parent == nil || parent.destroyed {return false}
	return(
		Is_A_Class(parent, &BasePart_Class) ||
		Is_A_Class(parent, &Model_Class) ||
		Is_A_Class(parent, &Folder_Class) \
	)
}

ClickDetector_For_Target :: proc(target: ^Object) -> ^ClickDetector {
	for node := target; node != nil; node = node.parent {
		if node.destroyed {return nil}
		if !ClickDetector_Has_Working_Parent(node) {continue}
		for child in node.children {
			if child == nil ||
			   child.destroyed ||
			   !Is_A_Class(child, &ClickDetector_Class) {continue}
			return cast(^ClickDetector)child
		}
	}
	return nil
}

click_detector_first_part_descendant :: proc(object: ^Object) -> ^Part {
	if object == nil {return nil}
	for child in object.children {
		if child == nil || child.destroyed {continue}
		if Is_A_Class(child, &Part_Class) {return cast(^Part)child}
		if part := click_detector_first_part_descendant(child); part != nil {return part}
	}
	return nil
}

click_detector_part_position :: proc(part: ^Part) -> datatypes.Vector3 {
	return datatypes.CFrame_Position(Part_Get_Pivot(part))
}

ClickDetector_Anchor_Position :: proc(
	d: ^ClickDetector,
	hit_part: ^Object,
) -> (
	datatypes.Vector3,
	bool,
) {
	if d == nil || d.destroyed {return {}, false}
	parent := d.object.parent
	if !ClickDetector_Has_Working_Parent(parent) {return {}, false}

	if Is_A_Class(parent, &BasePart_Class) {
		if !Is_A_Class(parent, &Part_Class) {return {}, false}
		return click_detector_part_position(cast(^Part)parent), true
	}

	if hit_part != nil &&
	   !hit_part.destroyed &&
	   Is_A_Class(hit_part, &Part_Class) &&
	   Is_Descendant_Of(hit_part, parent) {
		return click_detector_part_position(cast(^Part)hit_part), true
	}

	if Is_A_Class(parent, &Model_Class) {
		model := cast(^Model)parent
		if part := Model_Primary_Part(model); part != nil {
			return click_detector_part_position(part), true
		}
		low, high: datatypes.Vector3
		found := false
		Model_Bounds(parent, &low, &high, &found)
		if !found {return {}, false}
		return {(low.x + high.x) / 2, (low.y + high.y) / 2, (low.z + high.z) / 2}, true
	}

	if part := click_detector_first_part_descendant(parent); part != nil {
		return click_detector_part_position(part), true
	}
	return {}, false
}

ClickDetector_Fire :: proc(
	L: ^vm.State,
	d: ^ClickDetector,
	player: ^Object,
	action: ClickDetector_Action,
) {
	if L == nil || d == nil || d.destroyed || player == nil || player.destroyed {return}
	click_detector_ensure_signals(d)

	signal: ^signals.Signal
	switch action {
	case .MouseClick:
		signal = d.mouse_click
	case .RightMouseClick:
		signal = d.right_mouse_click
	case .MouseHoverEnter:
		signal = d.mouse_hover_enter
	case .MouseHoverLeave:
		signal = d.mouse_hover_leave
	}
	if signal == nil {return}

	Push_Object(L, player)
	signals.Fire(L, signal, 1)
	vm.Pop(L)
}

ClickDetector_Hovered :: proc(registry: ^Registry) -> ^ClickDetector {
	if registry == nil {return nil}
	descriptor := Find_Class(registry, "ClickDetector")
	if descriptor == nil {return nil}
	for object in descriptor.instances {
		if object == nil || object.destroyed {continue}
		detector := cast(^ClickDetector)object
		if detector.hovered {return detector}
	}
	return nil
}

ClickDetector_Is_Hovered :: proc(d: ^ClickDetector) -> bool {
	return d != nil && !d.destroyed && d.hovered
}

click_detector_step :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	d := cast(^ClickDetector)object
	if d == nil ||
	   d.destroyed ||
	   !d.hovered ||
	   ctx == nil ||
	   ctx.renderer == nil ||
	   ctx.renderer.SkiaSurface == nil ||
	   d.cursor_icon == "" {
		return
	}
	if !ClickDetector_Ensure_Cursor_Image(d) {return}

	width := f32(kineffi.Kine_Skia_Image_GetWidth(d.cursor_image))
	height := f32(kineffi.Kine_Skia_Image_GetHeight(d.cursor_image))
	if width <= 0 || height <= 0 {return}
	if width > CLICK_DETECTOR_CURSOR_MAX_SIZE || height > CLICK_DETECTOR_CURSOR_MAX_SIZE {
		scale := min(
			CLICK_DETECTOR_CURSOR_MAX_SIZE / width,
			CLICK_DETECTOR_CURSOR_MAX_SIZE / height,
		)
		width *= scale
		height *= scale
	}

	mouse_x, mouse_y: f32
	_ = sdl3.GetMouseState(&mouse_x, &mouse_y)
	ui_scale := sdl3.UI_Scale > 0 ? sdl3.UI_Scale : 1
	x := (mouse_x - sdl3.UI_Safe_Left) / ui_scale
	y := (mouse_y - sdl3.UI_Safe_Top) / ui_scale

	kineffi.Kine_Skia_Surface_DrawImageSized(
		ctx.renderer.SkiaSurface,
		d.cursor_image,
		x,
		y,
		width,
		height,
		255,
	)
}

click_detector_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	d := cast(^ClickDetector)object
	switch key {
	case "CursorIcon":
		vm.PushString(L, d.cursor_icon)
	case "CursorIconContent":
		if datatype_registry == nil {return false}
		datatypes.Push_Content(
			L,
			datatype_registry,
			datatypes.Content_Clone(d.cursor_icon_content),
		)
	case "MaxActivationDistance":
		vm.PushNumber(L, d.max_activation_distance)
	case "MouseClick", "mouseClick":
		click_detector_ensure_signals(d)
		signals.Push(L, d.mouse_click)
	case "RightMouseClick":
		click_detector_ensure_signals(d)
		signals.Push(L, d.right_mouse_click)
	case "MouseHoverEnter":
		click_detector_ensure_signals(d)
		signals.Push(L, d.mouse_hover_enter)
	case "MouseHoverLeave":
		click_detector_ensure_signals(d)
		signals.Push(L, d.mouse_hover_leave)
	case:
		return false
	}
	return true
}

click_detector_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	d := cast(^ClickDetector)object
	switch key {
	case "CursorIcon":
		uri := vm.ArgString(L, value_index)
		ClickDetector_Set_Cursor_Icon(d, uri, datatypes.Content{uri = uri})
	case "CursorIconContent":
		if datatype_registry == nil {return false}
		content := datatypes.Arg_Content(L, value_index, datatype_registry)
		ClickDetector_Set_Cursor_Icon(d, content.uri, content)
	case "MaxActivationDistance":
		value := vm.ArgNumber(L, value_index)
		if math.is_nan(value) || math.is_inf(value) {return true}
		d.max_activation_distance = max(value, 0)
	case:
		return false
	}
	return true
}

click_detector_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^ClickDetector)source
	dst := cast(^ClickDetector)destination

	dst.max_activation_distance = src.max_activation_distance
	dst.hovered = false
	dst.mouse_click = nil
	dst.right_mouse_click = nil
	dst.mouse_hover_enter = nil
	dst.mouse_hover_leave = nil

	ClickDetector_Set_Cursor_Icon(dst, src.cursor_icon, src.cursor_icon_content)
}

Register_ClickDetector :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&ClickDetector_Class,
		click_detector_construct,
		click_detector_destroy,
		_step = click_detector_step,
		_step_phase = .Render_2D,
		clone = click_detector_clone,
		get = click_detector_get,
		set = click_detector_set,
		properties = []string{"CursorIcon", "CursorIconContent", "MaxActivationDistance"},
		events = []string {
			"MouseClick",
			"mouseClick",
			"RightMouseClick",
			"MouseHoverEnter",
			"MouseHoverLeave",
		},
	)
}
