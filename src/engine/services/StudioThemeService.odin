package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import gui "../gui"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"

THEME_BASE_COLOR := Studio_Theme_Color{15, 15, 15, 255}
THEME_BACKGROUND_COLOR := Studio_Theme_Color{35, 35, 35, 255}
THEME_ACCENT_COLOR := Studio_Theme_Color{214, 133, 37, 255}
THEME_SECONDARY_COLOR := Studio_Theme_Color{43, 43, 43, 255}
THEME_THIRD_COLOR := Studio_Theme_Color{25, 25, 25, 255}
THEME_TEXT_COLOR := Studio_Theme_Color{220, 220, 220, 255}
THEME_SECONDARY_TEXT_COLOR := Studio_Theme_Color{180, 180, 180, 255}
THEME_DIMMED_TEXT_COLOR := Studio_Theme_Color{170, 170, 170, 255}
THEME_INPUT_COLOR := Studio_Theme_Color{38, 38, 38, 255}
THEME_INPUT_FOCUS_COLOR := Studio_Theme_Color{51, 51, 64, 255}
THEME_INPUT_TEXT_COLOR := Studio_Theme_Color{255, 255, 255, 255}
THEME_INPUT_PLACEHOLDER_COLOR := Studio_Theme_Color{128, 128, 128, 255}
THEME_ROW_EVEN_COLOR := Studio_Theme_Color{50, 50, 50, 255}
THEME_ROW_ODD_COLOR := Studio_Theme_Color{45, 45, 45, 255}
THEME_CODE_EDITOR_BACKGROUND := Studio_Theme_Color{0, 0, 0, 204}

Studio_Theme_Color :: struct {
	r: f64,
	g: f64,
	b: f64,
	a: f64,
}

theme_color :: proc(r, g, b: f64, a: f64 = 255) -> Studio_Theme_Color {
	return Studio_Theme_Color{r = r, g = g, b = b, a = a}
}

StudioThemeService_Class := classes.Class_Info {
	name   = "StudioThemeService",
	parent = &Service_Class,
}

StudioThemeService :: struct {
	using service:        Service,
	explorer_hidden:      bool,
	selected_theme_ref:   i32,
	theme_object_ref:     i32,
	theme_changed:        ^signals.Signal,
	studio_theme:         ^classes.StudioTheme,
	studio_theme_changed: ^signals.Signal,
	padding:              f64,
	header_height:        f64,
	bottom_padding:       f64,
	show_output:          bool,
	layout_width:         f32,
	layout_height:        f32,
	dock:                 gui.Dock_State,
}

studio_theme_color :: proc(L: ^vm.State, r, g, b: f64, a: f64 = 255) {

	vm.NewTable(L, 0, 4)

	vm.PushNumber(L, r / 255.0)

	vm.SetField(L, -2, "R")

	vm.PushNumber(L, g / 255.0)

	vm.SetField(L, -2, "G")

	vm.PushNumber(L, b / 255.0)

	vm.SetField(L, -2, "B")

	vm.PushNumber(L, a / 255.0)

	vm.SetField(L, -2, "A")

}

StudioThemeService_Update_Layout :: proc(
	registry: ^Registry,
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
	width, height: i32,
) {

	if registry == nil || L == nil || datatype_registry == nil || width <= 0 || height <= 0 {

		return

	}

	descriptor := Find_Service(registry, "StudioThemeService")

	if descriptor == nil || descriptor.object == nil {

		return

	}

	service := cast(^StudioThemeService)descriptor.object

	size_changed := service.layout_width != f32(width) || service.layout_height != f32(height)

	service.layout_width = f32(width)

	service.layout_height = f32(height)

	studio_theme_ensure_initialized(L, service, datatype_registry)

	vm.PushRegistryReference(L, service.selected_theme_ref)

	studio_theme_set_coordinates(L, service, datatype_registry)

	if size_changed {

		fmt.printf(
			"[StudioTheme Resize] %gx%g -> %dx%d\n",
			service.layout_width,
			service.layout_height,
			width,
			height,
		)

		studio_theme_fire_changed(L, service)

	}

	vm.Pop(L)

}

studio_theme_set_color :: proc(L: ^vm.State, name: string, r, g, b: f64, a: f64 = 255) {

	studio_theme_color(L, r, g, b, a)

	vm.SetField(L, -2, name)

}

studio_theme_push_udim2 :: proc(
	L: ^vm.State,
	registry: ^datatypes.Registry,
	x_scale, x_offset, y_scale, y_offset: f32,
) {

	datatypes.Push_UDim2(L, registry, datatypes.UDim2_New(x_scale, x_offset, y_scale, y_offset))

}

studio_theme_push_vector2 :: proc(L: ^vm.State, registry: ^datatypes.Registry, x, y: f32) {

	datatypes.Push_Vector2(L, registry, datatypes.Vector2{x, y})

}

studio_theme_set_coordinate :: proc(
	L: ^vm.State,
	registry: ^datatypes.Registry,
	name: string,
	coordinate: gui.Layout_Coordinate,
) {

	vm.NewTable(L, 0, 2)

	datatypes.Push_UDim2(L, registry, coordinate.Size)

	vm.SetField(L, -2, "Size")

	datatypes.Push_UDim2(L, registry, coordinate.Position)

	vm.SetField(L, -2, "Position")

	vm.SetField(L, -2, name)

}

studio_theme_parse_anchor :: proc(name: string) -> (gui.Dock_Anchor, bool) {

	switch name {

	case "TopLeft":
		return .Top_Left, true

	case "TopCenter":
		return .Top_Center, true

	case "TopRight":
		return .Top_Right, true

	case "MiddleLeft":
		return .Middle_Left, true

	case "Center":
		return .Middle_Center, true

	case "MiddleRight":
		return .Middle_Right, true

	case "BottomLeft":
		return .Bottom_Left, true

	case "BottomCenter":
		return .Bottom_Center, true

	case "BottomRight":
		return .Bottom_Right, true

	}

	return .Top_Left, false

}

studio_theme_anchor_name :: proc(a: gui.Dock_Anchor) -> string {

	switch a {

	case .Top_Left:
		return "TopLeft"

	case .Top_Center:
		return "TopCenter"

	case .Top_Right:
		return "TopRight"

	case .Middle_Left:
		return "MiddleLeft"

	case .Middle_Center:
		return "Center"

	case .Middle_Right:
		return "MiddleRight"

	case .Bottom_Left:
		return "BottomLeft"

	case .Bottom_Center:
		return "BottomCenter"

	case .Bottom_Right:
		return "BottomRight"

	}

	return ""

}

studio_theme_dock_target :: proc(name: string) -> (gui.Dock_Panel, bool) {

	switch name {

	case "Topbar":
		return .Topbar, true

	case "Viewport", "CodeEditor":
		return .Viewport, true

	case "Explorer":
		return .Explorer, true

	case "Inspector":
		return .Inspector, true

	case "Output":
		return .Output, true

	}

	return .Explorer, false

}

studio_theme_refresh_layout :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	registry: ^datatypes.Registry,
) {

	studio_theme_ensure_initialized(L, service, registry)

	vm.PushRegistryReference(L, service.selected_theme_ref)

	studio_theme_set_coordinates(L, service, registry)

	vm.Pop(L)

	studio_theme_fire_changed(L, service)

}

studio_theme_set_coordinates :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	registry: ^datatypes.Registry,
) {

	if registry == nil {

		return

	}

	config := gui.Editor_Layout_Default_Config()

	config.P = f32(service.padding)

	config.TopH = f32(service.header_height)

	config.show_output = service.show_output

	service.dock.slots[.Output].visible = service.show_output

	all_panels: [gui.Dock_Panel]gui.Layout_Coordinate
	coordinates, _ := gui.Editor_Layout_Compute_Docked(
		&config,
		&service.dock,
		service.layout_width,
		service.layout_height,
		&all_panels,
	)

	studio_theme_set_coordinate(L, registry, "TopbarCoordinates", coordinates.TopbarCoordinates)

	studio_theme_set_coordinate(
		L,
		registry,
		"ViewportCoordinates",
		coordinates.ViewportCoordinates,
	)

	studio_theme_set_coordinate(
		L,
		registry,
		"CodeEditorCoordinates",
		coordinates.CodeEditorCoordinates,
	)

	studio_theme_set_coordinate(L, registry, "OutputCoordinates", coordinates.OutputCoordinates)

	studio_theme_set_coordinate(
		L,
		registry,
		"ExplorerCoordinates",
		coordinates.ExplorerCoordinates,
	)

	studio_theme_set_coordinate(
		L,
		registry,
		"InspectorCoordinates",
		coordinates.InspectorCoordinates,
	)

	vm.NewTable(L, 0, 16)
	for panel in gui.Dock_Panel {
		if panel < .Custom_0 ||
		   service.dock.names[panel] == "" ||
		   !service.dock.slots[panel].visible {continue}
		studio_theme_set_coordinate(L, registry, service.dock.names[panel], all_panels[panel])
	}
	vm.SetField(L, -2, "DockedWindows")

}

studio_theme_push_layout_config :: proc(L: ^vm.State, service: ^StudioThemeService) {

	vm.NewTable(L, 0, 12)

	vm.PushNumber(L, service.padding)

	vm.SetField(L, -2, "P")

	vm.PushNumber(L, service.header_height)

	vm.SetField(L, -2, "TopH")

	vm.PushNumber(L, service.bottom_padding)

	vm.SetField(L, -2, "BottomPad")

	vm.NewTable(L, 0, 1)

	vm.PushNumber(L, 0)

	vm.SetField(L, -2, "flexGrow")

	vm.SetField(L, -2, "Topbar")

	vm.NewTable(L, 0, 1)

	vm.PushNumber(L, 1)

	vm.SetField(L, -2, "flexGrow")

	vm.SetField(L, -2, "Content")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.78)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 0)

	vm.SetField(L, -2, "minWidth")

	vm.SetField(L, -2, "Left")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.22)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 0)

	vm.SetField(L, -2, "minWidth")

	vm.SetField(L, -2, "Right")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.7)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 1)

	vm.SetField(L, -2, "layoutOrder")

	vm.SetField(L, -2, "Viewport")

	vm.NewTable(L, 0, 1)

	vm.PushString(L, "Viewport")

	vm.SetField(L, -2, "target")

	vm.SetField(L, -2, "CodeEditor")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.3)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 2)

	vm.SetField(L, -2, "layoutOrder")

	vm.SetField(L, -2, "Output")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.5)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 1)

	vm.SetField(L, -2, "layoutOrder")

	vm.SetField(L, -2, "Explorer")

	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, 0.5)

	vm.SetField(L, -2, "flexGrow")

	vm.PushNumber(L, 2)

	vm.SetField(L, -2, "layoutOrder")

	vm.SetField(L, -2, "Inspector")

}

studio_theme_push_padded_window_config :: proc(L: ^vm.State, registry: ^datatypes.Registry) {

	vm.NewTable(L, 0, 6)

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 1, -20, 0, 40)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 1, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, 400, 0.38, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Explorer")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.5, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0.5, 0.5)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.7, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "GameSettings")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.5, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0.5, 0.5)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0.6, 0, 0.7, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Toolbox")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 1, -20, 0.44, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 1, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, 400, 0.55, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Inspector")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 20, 0.99, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 1)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 1, -444, 0, 200)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Output")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 0, 0, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 1, 0, 0, 170)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Toolbar")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 20, 0, 40)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, 800, 0, 600)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "CodeEditor")

}

studio_theme_push_boxed_window_config :: proc(L: ^vm.State, registry: ^datatypes.Registry) {

	X_SIZE :: f32(350)

	vm.NewTable(L, 0, 7)

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 0, 0, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 1, 0, 0, 200)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Toolbar")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 1, 0, 0, 30)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 1, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, X_SIZE, 0.5, -50)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Explorer")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 1, 0, 0.5, -20)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 1, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, X_SIZE, 0.5, 20)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Inspector")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, X_SIZE, 0, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 0)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 1, -X_SIZE * 2, 1, -200)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "CodeEditor")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 0, 1, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 1)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 1, -X_SIZE, 0, 200)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Output")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.5, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0.5, 0.5)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.7, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "GameSettings")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0.5, 0, 0.5, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0.5, 0.5)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0.6, 0, 0.7, 0)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "Toolbox")

	vm.NewTable(L, 0, 3)

	studio_theme_push_udim2(L, registry, 0, 0, 1, 0)

	vm.SetField(L, -2, "position")

	studio_theme_push_vector2(L, registry, 0, 1)

	vm.SetField(L, -2, "anchorPoint")

	studio_theme_push_udim2(L, registry, 0, X_SIZE, 1, -20)

	vm.SetField(L, -2, "size")

	vm.SetField(L, -2, "FileBrowser")

}

studio_theme_push_theme_object :: proc(L: ^vm.State, registry: ^datatypes.Registry) {

	vm.NewTable(L, 0, 7)

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(35, 35, 35))

	vm.SetField(L, -2, "MainBackground")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(25, 25, 25))

	vm.SetField(L, -2, "Titlebar")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(43, 43, 43))

	vm.SetField(L, -2, "Button")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(214, 133, 37))

	vm.SetField(L, -2, "MainButton")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(220, 220, 220))

	vm.SetField(L, -2, "MainText")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(180, 180, 180))

	vm.SetField(L, -2, "SubText")

	datatypes.Push_Color3(L, registry, datatypes.FromRGB(38, 38, 38))

	vm.SetField(L, -2, "InputFieldBackground")

}

studio_theme_set_color_value :: proc(L: ^vm.State, name: string, color: Studio_Theme_Color) {

	studio_theme_set_color(L, name, color.r, color.g, color.b, color.a)

}

studio_theme_push_default_theme :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	registry: ^datatypes.Registry,
) {

	vm.NewTable(L, 0, 32)

	studio_theme_set_color_value(L, "BaseColor", THEME_BASE_COLOR)

	studio_theme_set_color_value(L, "BgColor", THEME_BACKGROUND_COLOR)

	studio_theme_set_color_value(L, "AccentColor", THEME_ACCENT_COLOR)

	studio_theme_set_color_value(L, "SecondaryColor", THEME_SECONDARY_COLOR)

	studio_theme_set_color_value(L, "ThirdColor", THEME_THIRD_COLOR)

	studio_theme_set_color_value(L, "SecondaryTextColor", THEME_SECONDARY_TEXT_COLOR)

	studio_theme_set_color_value(L, "TextColor", THEME_TEXT_COLOR)

	studio_theme_set_color_value(L, "TextColorDimmed", THEME_DIMMED_TEXT_COLOR)

	studio_theme_set_color_value(L, "InputColor", THEME_INPUT_COLOR)

	studio_theme_set_color_value(L, "InputFocusColor", THEME_INPUT_FOCUS_COLOR)

	studio_theme_set_color_value(L, "InputTextColor", THEME_INPUT_TEXT_COLOR)

	studio_theme_set_color_value(L, "InputPlaceholderColor", THEME_INPUT_PLACEHOLDER_COLOR)

	studio_theme_set_color_value(L, "AlternatingColor1", THEME_ROW_EVEN_COLOR)

	studio_theme_set_color_value(L, "AlternatingColor2", THEME_ROW_ODD_COLOR)

	studio_theme_set_color_value(L, "CodeEditorBgColor", THEME_CODE_EDITOR_BACKGROUND)

	vm.PushNumber(L, 6)

	vm.SetField(L, -2, "CornerRadius")

	vm.PushNumber(L, 4)

	vm.SetField(L, -2, "ButtonCornerRadius")

	vm.PushString(L, "./src/engine/assets/fonts/Montserrat-Regular.ttf")

	vm.SetField(L, -2, "Font")

	vm.PushString(L, "./src/engine/assets/fonts/Montserrat-Regular.ttf")

	vm.SetField(L, -2, "FontBold")

	studio_theme_set_coordinates(L, service, registry)

	studio_theme_push_layout_config(L, service)

	vm.SetField(L, -2, "LayoutConfig")

	studio_theme_push_padded_window_config(L, registry)

	vm.SetField(L, -2, "WindowConfig")

}

studio_theme_release_ref :: proc(L: ^vm.State, ref: ^i32) {

	if ref == nil || ref^ <= 0 {

		return

	}

	vm.ReleaseValue(L, ref^)

	ref^ = -1

}

studio_theme_native_is_live :: proc(service: ^StudioThemeService) -> bool {

	if service == nil || service.studio_theme == nil {return false}

	model := service.data_model

	if model == nil || model.registry == nil || model.registry.classes == nil {return false}

	descriptor := classes.Find_Class(model.registry.classes, "StudioTheme")

	if descriptor == nil {return false}

	for object in descriptor.instances {

		if object == cast(^classes.Object)service.studio_theme {

			return !object.destroyed

		}

	}

	return false

}

studio_theme_ensure_native :: proc(L: ^vm.State, service: ^StudioThemeService) {

	if studio_theme_native_is_live(service) {return}

	service.studio_theme = nil

	model := service.data_model

	if model == nil ||
	   model.registry == nil ||
	   model.registry.classes == nil ||
	   model.registry.vm_state == nil {return}

	object, ok := classes.Push_New(
		model.registry.classes,
		model.registry.vm_state,
		"StudioTheme",
		false,
	)

	if !ok || object == nil {return}

	service.studio_theme = cast(^classes.StudioTheme)object

	classes.StudioTheme_Set_Palette(service.studio_theme, &service.selected_theme_ref)

	vm.Pop(L)

}

studio_theme_sync_native_name :: proc(L: ^vm.State, service: ^StudioThemeService) {
	if service == nil || service.studio_theme == nil {return}

	name := "Dark"
	has_name := false

	if service.theme_object_ref > 0 {
		vm.PushRegistryReference(L, service.theme_object_ref)
		if vm.GetField(L, -1, "Name") == .String {
			value := vm.ArgString(L, -1)
			if value == "Dark" || value == "Light" {
				name = value
				has_name = true
			}
		}
		vm.Pop(L)
		vm.Pop(L)
	}

	if !has_name && service.selected_theme_ref > 0 {
		vm.PushRegistryReference(L, service.selected_theme_ref)
		if vm.GetField(L, -1, "Name") == .String {
			value := vm.ArgString(L, -1)
			if value == "Dark" || value == "Light" {
				name = value
				has_name = true
			}
		}
		vm.Pop(L)
		vm.Pop(L)
	}

	when ODIN_OS != .JS {
		if !has_name && service.data_model != nil {
			if studio_object := DataModel_Get_Service(service.data_model, "Studio");
			   studio_object != nil {
				studio := cast(^Studio)studio_object
				if setting, ok := studio.settings["theme"]; ok && setting.kind == .String {
					if setting.string_val == "Light" {
						name = "Light"
					}
				}
			}
		}
	}

	classes.StudioTheme_Set_Kind(service.studio_theme, name)
}

studio_theme_fire_native_changed :: proc(L: ^vm.State, service: ^StudioThemeService) {

	studio_theme_ensure_native(L, service)

	studio_theme_sync_native_name(L, service)

	if service.studio_theme_changed == nil {return}

	signals.Fire(L, service.studio_theme_changed, 0)

}

studio_theme_ensure_initialized :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	registry: ^datatypes.Registry,
) {

	if service.selected_theme_ref > 0 {

		return

	}

	studio_theme_push_default_theme(L, service, registry)

	service.selected_theme_ref = vm.RetainValue(L)

	vm.Pop(L)

	studio_theme_push_theme_object(L, registry)

	service.theme_object_ref = vm.RetainValue(L)

	vm.Pop(L)

	studio_theme_ensure_native(L, service)

	studio_theme_sync_native_name(L, service)

}

studio_theme_reset_default :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	registry: ^datatypes.Registry,
) {

	studio_theme_release_ref(L, &service.selected_theme_ref)

	studio_theme_release_ref(L, &service.theme_object_ref)

	studio_theme_push_default_theme(L, service, registry)

	service.selected_theme_ref = vm.RetainValue(L)

	vm.Pop(L)

	studio_theme_push_theme_object(L, registry)

	service.theme_object_ref = vm.RetainValue(L)

	vm.Pop(L)

	studio_theme_ensure_native(L, service)

	studio_theme_sync_native_name(L, service)

}

studio_theme_set_selected :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	value_index: int,
) -> bool {

	if !vm.IsTable(L, value_index) {

		_ = vm.RaiseError(L, "StudioThemeService theme must be a table")

		return false

	}

	studio_theme_release_ref(L, &service.selected_theme_ref)

	vm.PushValue(L, value_index)

	service.selected_theme_ref = vm.RetainValue(L)

	vm.Pop(L)

	return true

}

studio_theme_set_theme_object :: proc(
	L: ^vm.State,
	service: ^StudioThemeService,
	value_index: int,
) {

	studio_theme_release_ref(L, &service.theme_object_ref)

	vm.PushValue(L, value_index)

	service.theme_object_ref = vm.RetainValue(L)

	vm.Pop(L)

}

studio_theme_fire_changed :: proc(L: ^vm.State, service: ^StudioThemeService) {

	if service.theme_changed == nil {

		return

	}

	if service.theme_object_ref > 0 {

		vm.PushRegistryReference(L, service.theme_object_ref)

	} else {

		vm.PushNil(L)

	}

	signals.Fire(L, service.theme_changed, 1)

	vm.Pop(L)

}

studio_theme_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {

	service := cast(^StudioThemeService)object

	switch key {

	case "ExplorerHidden":
		vm.PushBoolean(L, service.explorer_hidden)

	case "_Intents":
		if enum_registry == nil {

			vm.PushNil(L)

			return true

		}

		_ = enums.Push_Item_By_Value(
			L,
			enum_registry,
			"PluginIntents",
			i64(enums.PluginIntents.UI),
		)

	case "ThemeChanged":
		signals.Push(L, service.theme_changed)

	case "SelectedTheme":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		vm.PushRegistryReference(L, service.selected_theme_ref)

	case "Theme", "StudioTheme":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		studio_theme_ensure_native(L, service)

		if service.studio_theme != nil {

			classes.Push_Object(L, &service.studio_theme.object)

		} else {

			vm.PushNil(L)

		}

	case "StudioThemeChanged":
		if service.studio_theme_changed != nil {

			signals.Push(L, service.studio_theme_changed)

		} else {

			vm.PushNil(L)

		}

	case "ThemeObject":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		if service.theme_object_ref > 0 {

			vm.PushRegistryReference(L, service.theme_object_ref)

		} else {

			vm.PushNil(L)

		}

	case "InitRenderer",
	     "GetTheme",
	     "SetTheme",
	     "ChangeLayoutSettings",
	     "MakeUIPadded",
	     "MakeUIBoxed",
	     "ExportThemeAsJson",
	     "LoadThemeJson",
	     "DockWindow",
	     "GetWindowDock",
	     "ResizeDockWindow",
	     "GetDockResizeState",
	     "SetDockResizeState",
	     "UndockWindow",
	     "SetDockWindowVisible",
	     "ResetDocking":
		vm.PushUserdataMethod(L, key)

	case:
		return false

	}

	return true

}

studio_theme_service_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {

	service := cast(^StudioThemeService)object

	switch key {

	case "ExplorerHidden":
		service.explorer_hidden = vm.ArgBoolean(L, value_index)

	case "SelectedTheme":
		_ = studio_theme_set_selected(L, service, value_index)

	case "ThemeObject":
		studio_theme_set_theme_object(L, service, value_index)

	case:
		return false

	}

	return true

}

studio_theme_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {

	service := cast(^StudioThemeService)object

	switch method {

	case "InitRenderer":
		service.padding = 4

		service.header_height = 33

		service.bottom_padding = 12

		service.show_output = true

		gui.dock_release_names(&service.dock)
		service.dock = gui.Dock_Default_State()

		studio_theme_reset_default(L, service, datatype_registry)

		studio_theme_fire_changed(L, service)

		studio_theme_fire_native_changed(L, service)

		return 0, true

	case "GetTheme":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		vm.PushRegistryReference(L, service.selected_theme_ref)

		return 1, true

	case "SetTheme":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		if !studio_theme_set_selected(L, service, 2) {

			return 0, true

		}

		if !vm.IsNoneOrNil(L, 3) {

			studio_theme_set_theme_object(L, service, 3)

		}

		studio_theme_fire_changed(L, service)

		studio_theme_fire_native_changed(L, service)

		return 0, true

	case "ChangeLayoutSettings":
		service.padding = vm.ArgOptionalNumber(L, 2, service.padding)

		service.header_height = vm.ArgOptionalNumber(L, 3, service.header_height)

		service.bottom_padding = vm.ArgOptionalNumber(L, 4, service.bottom_padding)

		studio_theme_ensure_initialized(L, service, datatype_registry)

		vm.PushRegistryReference(L, service.selected_theme_ref)

		studio_theme_set_coordinates(L, service, datatype_registry)

		if vm.GetField(L, -1, "LayoutConfig") == .Table {

			vm.PushNumber(L, service.padding)

			vm.SetField(L, -2, "P")

			vm.PushNumber(L, service.header_height)

			vm.SetField(L, -2, "TopH")

			vm.PushNumber(L, service.bottom_padding)

			vm.SetField(L, -2, "BottomPad")

		}

		vm.Pop(L)

		vm.Pop(L)

		return 0, true

	case "MakeUIPadded":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		vm.PushRegistryReference(L, service.selected_theme_ref)

		studio_theme_push_padded_window_config(L, datatype_registry)

		vm.SetField(L, -2, "WindowConfig")

		vm.Pop(L)

		return 0, true

	case "MakeUIBoxed":
		studio_theme_ensure_initialized(L, service, datatype_registry)

		vm.PushRegistryReference(L, service.selected_theme_ref)

		studio_theme_push_boxed_window_config(L, datatype_registry)

		vm.SetField(L, -2, "WindowConfig")

		vm.Pop(L)

		return 0, true

	case "ExportThemeAsJson":
		return vm.RaiseError(L, "ExportThemeAsJson requires the native JSON/filesystem bridge"),
			true

	case "LoadThemeJson":
		return vm.RaiseError(L, "LoadThemeJson requires the native JSON/filesystem bridge"), true

	case "DockWindow":
		name := vm.ArgString(L, 2)
		anchor, anchor_ok := studio_theme_parse_anchor(vm.ArgString(L, 3))

		if !anchor_ok {

			return vm.RaiseError(L, "DockWindow: unknown anchor, e.g. TopRight"), true

		}

		full_span := vm.ArgOptionalBoolean(L, 4, false)
		panel, ok := studio_theme_dock_target(name)
		if !ok {panel, ok = gui.dock_find_named(&service.dock, name, true)}
		if !ok {return vm.RaiseError(L, "DockWindow: invalid name or tool dock limit reached"), true}

		gui.dock_move_panel(&service.dock, panel, anchor, full_span)

		if panel == .Output {

			service.show_output = true

		}

		studio_theme_refresh_layout(L, service, datatype_registry)

		return 0, true

	case "PreviewDockWindow":
		// Where DockWindow would put this window, without moving anything.
		name := vm.ArgString(L, 2)
		anchor, anchor_ok := studio_theme_parse_anchor(vm.ArgString(L, 3))
		if !anchor_ok {
			return vm.RaiseError(L, "PreviewDockWindow: unknown anchor, e.g. TopRight"), true
		}
		full_span := vm.ArgOptionalBoolean(L, 4, false)
		weight := vm.ArgOptionalNumber(L, 5)

		dock := service.dock
		dock.slots[.Output].visible = service.show_output
		panel, ok := studio_theme_dock_target(name)
		if !ok {panel, ok = gui.dock_find_named(&dock, name)}
		created := false
		if !ok {
			panel, ok = gui.dock_find_named(&dock, name, true)
			created = ok
		}
		if !ok {vm.PushNil(L); return 1, true}
		// The copy shares its names with the real dock, so only a name added here is freed.
		defer if created {gui.dock_remove_named(&dock, panel)}

		gui.dock_move_panel(&dock, panel, anchor, full_span)
		if weight > 0 && weight <= 100 {dock.slots[panel].weight = f32(weight)}

		config := gui.Editor_Layout_Default_Config()
		config.P = f32(service.padding)
		config.TopH = f32(service.header_height)
		rects: [gui.Dock_Panel]gui.Layout_Coordinate
		gui.Editor_Layout_Compute_Docked(
			&config,
			&dock,
			service.layout_width,
			service.layout_height,
			&rects,
		)
		datatypes.Push_UDim2(L, datatype_registry, rects[panel].Position)
		datatypes.Push_UDim2(L, datatype_registry, rects[panel].Size)
		return 2, true

	case "ResizeDockWindow":
		name := vm.ArgString(L, 2)
		panel, ok := studio_theme_dock_target(name)
		if !ok {panel, ok = gui.dock_find_named(&service.dock, name)}
		if !ok {vm.PushBoolean(L, false); return 1, true}

		values: [4]f32
		for &value, i in values {
			v := vm.ArgNumber(L, i + 3)
			if math.is_nan(v) || abs(v) > 1000000 {vm.PushBoolean(L, false); return 1, true}
			value = f32(v)
		}
		edges := int(clamp(vm.ArgOptionalNumber(L, 7), 0, 15))
		config := gui.Editor_Layout_Default_Config()
		config.P = f32(service.padding)
		config.TopH = f32(service.header_height)

		changed := gui.dock_resize_panel(
			&service.dock,
			&config,
			panel,
			service.layout_width,
			service.layout_height,
			values[0],
			values[1],
			values[2],
			values[3],
			edges,
		)
		if changed {
			studio_theme_ensure_initialized(L, service, datatype_registry)
			vm.PushRegistryReference(L, service.selected_theme_ref)
			studio_theme_set_coordinates(L, service, datatype_registry)
			vm.Pop(L)
		}
		vm.PushBoolean(L, changed)
		return 1, true

	case "GetDockResizeState":
		vm.NewTable(L, 0, 12)
		for col in gui.Dock_Column {
			vm.PushNumber(L, f64(service.dock.column_weight[col]))
			vm.SetField(L, -2, fmt.tprintf("column.%v", col))
		}
		for row in gui.Dock_Row {
			vm.PushNumber(L, f64(service.dock.band_size[row]))
			vm.SetField(L, -2, fmt.tprintf("band.%v", row))
		}
		for panel in gui.Dock_Panel {
			name := gui.dock_panel_id(&service.dock, panel)
			if name == "" {continue}
			vm.PushNumber(L, f64(service.dock.slots[panel].weight))
			vm.SetField(L, -2, fmt.tprintf("window.%s", name))
		}
		return 1, true

	case "SetDockResizeState":
		if vm.TypeOf(L, 2) != .Table {return 0, true}
		for col in gui.Dock_Column {
			if vm.GetField(L, 2, fmt.tprintf("column.%v", col)) == .Number {
				value := vm.ArgNumber(L, -1)
				if value > 0 && value <= 100 {service.dock.column_weight[col] = f32(value)}
			}
			vm.Pop(L)
		}
		for row in gui.Dock_Row {
			if vm.GetField(L, 2, fmt.tprintf("band.%v", row)) == .Number {
				value := vm.ArgNumber(L, -1)
				// Older versions saved 0.1 for the top row before it had a height of its own.
				unused := row == .Top && abs(value - 0.1) < 0.0001
				if value >= 0 && value <= 1 && !unused {
					service.dock.band_size[row] = f32(value)
				}
			}
			vm.Pop(L)
		}
		for panel in gui.Dock_Panel {
			name := gui.dock_panel_id(&service.dock, panel)
			if name == "" {continue}
			if vm.GetField(L, 2, fmt.tprintf("window.%s", name)) == .Number {
				value := vm.ArgNumber(L, -1)
				if value > 0 && value <= 100 {service.dock.slots[panel].weight = f32(value)}
			}
			vm.Pop(L)
		}
		studio_theme_ensure_initialized(L, service, datatype_registry)
		vm.PushRegistryReference(L, service.selected_theme_ref)
		studio_theme_set_coordinates(L, service, datatype_registry)
		vm.Pop(L)
		return 0, true

	case "GetWindowDock":
		name := vm.ArgString(L, 2)
		panel, ok := studio_theme_dock_target(name)
		if !ok {panel, ok = gui.dock_find_named(&service.dock, name)}
		if !ok {vm.PushNil(L); return 1, true}

		vm.PushString(L, studio_theme_anchor_name(service.dock.slots[panel].anchor))

		return 1, true

	case "UndockWindow", "SetDockWindowVisible":
		name := vm.ArgString(L, 2)
		panel, ok := gui.dock_find_named(&service.dock, name)
		if !ok && method == "SetDockWindowVisible" {panel, ok = studio_theme_dock_target(name)}
		if !ok {return 0, true}
		if method == "UndockWindow" {
			gui.dock_remove_named(&service.dock, panel)
		} else {
			visible := vm.ArgBoolean(L, 3)
			if panel == .Output {service.show_output = visible}
			if service.dock.slots[panel].visible == visible {return 0, true}
			gui.dock_set_visible(&service.dock, panel, visible)
		}
		studio_theme_refresh_layout(L, service, datatype_registry)
		return 0, true

	case "ResetDocking":
		gui.dock_release_names(&service.dock)
		service.dock = gui.Dock_Default_State()

		service.show_output = true

		studio_theme_refresh_layout(L, service, datatype_registry)

		return 0, true

	}

	return 0, false

}

StudioThemeService_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {

	service := new(StudioThemeService)

	service.service = Service_Init(&StudioThemeService_Class, "StudioThemeService", data_model)

	service.explorer_hidden = true

	service.selected_theme_ref = -1

	service.theme_object_ref = -1

	service.padding = 4

	service.header_height = 33

	service.bottom_padding = 12

	service.show_output = true

	service.layout_width = 800

	service.layout_height = 600

	service.show_output = true

	service.dock = gui.Dock_Default_State()

	model := cast(^DataModel)data_model

	if model != nil && model.registry != nil && model.registry.signal_registry != nil {

		service.theme_changed = signals.Create(model.registry.signal_registry)

		service.studio_theme_changed = signals.Create(model.registry.signal_registry)

	}

	return &service.object

}

StudioThemeService_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {

	service := cast(^StudioThemeService)object
	gui.dock_release_names(&service.dock)

	if studio_theme_native_is_live(service) {

		classes.StudioTheme_Set_Palette(service.studio_theme, nil)

	}

	service.studio_theme = nil

	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil &&
	   service.data_model.registry.vm_state.L != nil {

		L := service.data_model.registry.vm_state.L

		studio_theme_release_ref(L, &service.selected_theme_ref)

		studio_theme_release_ref(L, &service.theme_object_ref)

	}

	service.theme_changed = nil

	service.studio_theme_changed = nil

	classes.Object_Destroy(object)

	free(service)

}

Register_StudioThemeService_Class :: proc(registry: ^classes.Registry) {

	classes.Register_Class(
		registry,
		&StudioThemeService_Class,
		StudioThemeService_construct,
		StudioThemeService_destroy,
		creatable = false,
		get = studio_theme_service_get,
		set = studio_theme_service_set,
		namecall = studio_theme_service_namecall,
	)

}
