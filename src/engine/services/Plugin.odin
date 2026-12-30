#+build !js

package services
// wire:service global="plugin"


import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import signals "../signals"
import vm "../vm"
import fmt "core:fmt"

import "core:encoding/json"
import "core:os"
import "core:reflect"
import "core:strings"

Plugin_Class := classes.Class_Info {
	name   = "Plugin",
	parent = &Service_Class,
}

Plugin :: struct {
	using service:       Service,
	call_count:          i64,
	active:              bool,
	exclusive_mouse:     bool,
	deactivation:        ^signals.Signal,
	unloading:           ^signals.Signal,
	settings:            map[string]Studio_Setting,
	setting_definitions: map[string]Plugin_Setting_Definition,
	setting_changed:     map[string]^signals.Signal,
	buttons:             [dynamic]^PluginButton,
	toolbars:            [dynamic]^PluginToolbar,
	menus:               [dynamic]^PluginMenu,
	dock_widgets:        [dynamic]^DockWidgetPluginGui,
	next_button_id:      i64,
	next_dock_id:        i64,
	themes:              [dynamic]string,
	theme:               string,
	theme_changed:       ^signals.Signal,
}

PluginButton_Kind :: enum {
	Action,
	ToolbarButton,
}

PluginButton :: struct {
	plugin:                         ^Plugin,
	id:                             i64,
	kind:                           PluginButton_Kind,
	toolbar:                        ^PluginToolbar,
	action_id:                      string,
	text:                           string,
	tooltip:                        string,
	status_tip:                     string,
	icon:                           string,
	enabled:                        bool,
	allow_binding:                  bool,
	active:                         bool,
	clickable_when_viewport_hidden: bool,
	triggered:                      ^signals.Signal,
	clicked:                        ^signals.Signal,
	shortcut:                       string,
	shortcut_key:                   enums.KeyCode,
	shortcut_mods:                  bit_set[enums.ModifierKey],
	plugin_id:                      string,
}

PluginAction :: struct {
	using object: classes.Object,
	button:       PluginButton,
}

PluginToolbarButton :: struct {
	using object: classes.Object,
	button:       PluginButton,
}

PluginToolbar :: struct {
	using object: classes.Object,
	plugin:       ^Plugin,
	title:        string,
	buttons:      [dynamic]^PluginToolbarButton,
	plugin_id:    string,
}

PluginMenu_Item :: struct {
	separator: bool,
	action:    ^PluginAction,
	menu:      ^PluginMenu,
}

PluginMenu :: struct {
	using object: classes.Object,
	plugin:       ^Plugin,
	title:        string,
	icon:         string,
	items:        [dynamic]PluginMenu_Item,
	plugin_id:    string,
}

DockWidgetPluginGui_Class := classes.Class_Info {
	name   = "DockWidgetPluginGui",
	parent = &classes.Frame_Class,
}

DockWidgetPluginGui :: struct {
	using frame:        classes.Frame,
	plugin:             ^Plugin,
	id:                 i64,
	title:              string,
	z_index_behavior:   i64,
	title_bar:          bool,
	close_callback_ref: i32,
	focused:            bool,
	closed:             bool,
	plugin_id:          string,
}

PluginAction_Class := classes.Class_Info {
	name   = "PluginAction",
	parent = &classes.Instance_Class,
}

PluginToolbarButton_Class := classes.Class_Info {
	name   = "PluginToolbarButton",
	parent = &classes.Instance_Class,
}

PluginToolbar_Class := classes.Class_Info {
	name   = "PluginToolbar",
	parent = &classes.Instance_Class,
}

PluginMenu_Class := classes.Class_Info {
	name   = "PluginMenu",
	parent = &classes.Instance_Class,
}

Plugin_Engine :: struct {
	min_version: string `json:"minVersion"`,
}

Plugin_Assets :: struct {
	icon_url:      string `json:"iconUrl"`,
	thumbnail_url: string `json:"thumbnailUrl"`,
}

Plugin_Download :: struct {
	name:   string `json:"name"`,
	url:    string `json:"url"`,
	size:   i64 `json:"size"`,
	sha256: string `json:"sha256"`,
}

Plugin_Manifest :: struct {
	name:         string `json:"name"`,
	id:           string `json:"id"`,
	version:      string `json:"version"`,
	description:  string `json:"description"`,
	icon:         string `json:"icon"`,
	thumbnail:    string `json:"thumbnail"`,
	homepage:     string `json:"homepage"`,
	repository:   string `json:"repository"`,
	keywords:     []string `json:"keywords"`,
	author:       string `json:"author"`,
	license:      string `json:"license"`,
	main:         string `json:"main"`,
	engine:       Plugin_Engine `json:"engine"`,
	dependencies: map[string]string `json:"dependencies"`,
	intents:      []string `json:"intents"`,
	execution:    string `json:"execution"`,
	capabilities: []string `json:"capabilities"`,
}

KinemiumPlugin :: struct {
	slug:         string `json:"slug"`,
	generated_at: string `json:"generatedAt"`,
	updated_at:   string `json:"updatedAt"`,
	manifest:     Plugin_Manifest `json:"manifest"`,
	assets:       Plugin_Assets `json:"assets"`,
	download:     Plugin_Download `json:"download"`,
	details_url:  string `json:"detailsUrl"`,
	file_count:   int `json:"fileCount"`,
}

Plugin_List :: struct {
	version:      int `json:"version"`,
	generated_at: string `json:"generatedAt"`,
	plugin_count: int `json:"pluginCount"`,
	plugins:      []KinemiumPlugin `json:"plugins"`,
}

PLUGIN_THEME_COLORS := [?]string {
	"Canvas",
	"Panel",
	"PanelRaised",
	"Surface",
	"SurfaceAlt",
	"RowEven",
	"RowOdd",
	"Hover",
	"Pressed",
	"Input",
	"Border",
	"BorderStrong",
	"Text",
	"Subtext",
	"Muted",
	"Accent",
	"AccentSoft",
	"Selection",
	"SelectionHover",
	"Focus",
	"Warning",
	"Error",
	"Success",
}

PLUGIN_BUILTIN_THEMES := [?]string {
	"Dark",
	"Light",
	"Blue",
	"Night",
	"Catppuccin Mocha",
	"Void",
	"Red",
}

Studio_Window :: struct {
	Content:     ^classes.Object,
	Name:        string,
	Id:          string,
	Tabs:        ^classes.Object,
	selectedTab: string,
	Size:        ^datatypes.UDim2,
	Position:    ^datatypes.UDim2,
}

Studio_Topbar_Button_Type :: enum {
	Default,
	Separator,
	Custom,
}

Studio_Topbar_Button :: struct {
	Name:     string,
	Type:     Studio_Topbar_Button_Type,
	Icon:     string,
	Route:    string,
	Shortcut: string,
	Width:    f64,
	Enabled:  bool,
}

Studio_Topbar_Category :: struct {
	Name:    string,
	Buttons: []Studio_Topbar_Button,
}

Studio_Topbar_New_Category :: struct {
	Name:    string,
	Buttons: []Studio_Topbar_Button,
}

Studio_Topbar_Remove_Category :: struct {
	Name: string,
}

Studio_Topbar_New_Button :: struct {
	Category: string,
	Button:   Studio_Topbar_Button,
	Index:    i64,
}

Studio_Topbar_Remove_Button :: struct {
	Category: string,
	Name:     string,
}

Studio_Topbar_Update_Button :: struct {
	Category:   string,
	Name:       string,
	Properties: Studio_Topbar_Button,
}

Studio_Topbar_Move_Button :: struct {
	Category: string,
	Name:     string,
	Index:    i64,
}

Studio_Topbar_Add_Separator :: struct {
	Category: string,
	Index:    i64,
}

Studio_Topbar_Select_Category :: struct {
	Name: string,
}

Studio_Topbar_Set_Expanded :: struct {
	Value: bool,
}

Studio_Window_Visibility :: struct {
	Name:    string,
	Visible: bool,
}

Studio_Toast :: struct {
	Name:         string,
	Type:         string,
	Title:        string,
	Message:      string,
	Details:      string,
	DetailsTitle: string,
	Duration:     f64,
}

Studio_File_Open :: struct {
	Path: string,
	Name: string,
}

Studio_Snap :: struct {
	Tool:  string,
	Value: f64,
}

Studio_File_Type :: struct {
	Name:       string,
	Extensions: []string,
	Icon:       string,
}

Studio_Window_Background :: struct {
	Name:         string,
	Image:        string,
	Transparency: f64,
	Color:        datatypes.Color3,
	ScaleType:    string,
}

plugins: Plugin_List

plugin_settings_path :: proc() -> (string, bool) {
	data_dir, err := os.user_data_dir(context.allocator)
	if err != nil {
		return "", false
	}
	defer delete(data_dir)

	kinemium_dir, join_err := os.join_path({data_dir, "Kinemium"}, context.allocator)
	if join_err != nil {
		return "", false
	}
	if !os.exists(kinemium_dir) {
		if make_err := fsutil.Make_Directory_All(kinemium_dir); make_err != nil {
			delete(kinemium_dir)
			return "", false
		}
	}
	path, path_err := os.join_path({kinemium_dir, "plugin-settings.json"}, context.allocator)
	delete(kinemium_dir)
	if path_err != nil {
		return "", false
	}
	return path, true
}

plugin_load_settings :: proc(service: ^Plugin) {
	path, ok := plugin_settings_path()
	if !ok {
		return
	}
	defer delete(path)

	if !os.exists(path) {
		return
	}

	data, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {
		return
	}
	defer delete(data, context.allocator)

	value, parse_err := json.parse_string(
		string(data),
		parse_integers = false,
		allocator = context.allocator,
	)
	if parse_err != nil {
		return
	}
	defer json.destroy_value(value)

	obj, is_obj := value.(json.Object)
	if !is_obj {
		return
	}

	for key, v in obj {
		#partial switch typed in v {
		case json.Boolean:
			service.settings[strings.clone(key)] = Studio_Setting {
				kind    = .Boolean,
				boolean = typed,
			}
		case json.Float:
			service.settings[strings.clone(key)] = Studio_Setting {
				kind   = .Number,
				number = typed,
			}
		case json.Integer:
			service.settings[strings.clone(key)] = Studio_Setting {
				kind   = .Number,
				number = f64(typed),
			}
		case json.String:
			service.settings[strings.clone(key)] = Studio_Setting {
				kind       = .String,
				string_val = strings.clone(typed),
			}
		}
	}
}

plugin_save_settings :: proc(service: ^Plugin) {
	path, ok := plugin_settings_path()
	if !ok {
		return
	}
	defer delete(path)

	obj := make(json.Object, context.temp_allocator)
	for key, setting in service.settings {
		switch setting.kind {
		case .Boolean:
			obj[key] = json.Boolean(setting.boolean)
		case .Number:
			obj[key] = json.Float(setting.number)
		case .String:
			obj[key] = json.String(setting.string_val)
		}
	}

	marshalled, err := json.marshal(json.Value(obj), {spec = .JSON}, context.temp_allocator)
	if err != nil {
		return
	}

	_ = os.write_entire_file(path, marshalled)
}

plugin_free_settings :: proc(service: ^Plugin) {
	if service == nil {
		return
	}
	for key, value in service.settings {
		delete(key)
		studio_setting_clear(value)
	}
	delete(service.settings)
	service.settings = nil
}

plugin_pipe_send :: proc(studio: ^Studio, L: ^vm.State, event: string, ref: i32) {
	Studio_Send_Through_Pipe(studio, event, ref)
	vm.ReleaseValue(L, ref)
	vm.Pop(L, 1)
}

plugin_studio :: proc(service: ^Plugin) -> ^Studio {
	if service == nil || service.data_model == nil || service.data_model.registry == nil {
		return nil
	}
	descriptor := Find_Service(service.data_model.registry, "Studio")
	if descriptor == nil || descriptor.object == nil {
		return nil
	}
	return cast(^Studio)descriptor.object
}

plugin_next_button_id :: proc(service: ^Plugin) -> i64 {
	service.next_button_id += 1
	return service.next_button_id
}

plugin_arg_string :: proc(L: ^vm.State, index: int) -> string {
	if vm.IsNoneOrNil(L, index) {
		return ""
	}
	return vm.ArgString(L, index)
}

plugin_register_button :: proc(service: ^Plugin, L: ^vm.State, button: ^PluginButton) {
	button.plugin_id = strings.clone(vm.ThreadPluginContext(L))
	button.plugin = service
	button.id = plugin_next_button_id(service)
	append(&service.buttons, button)
}

plugin_find_button :: proc(service: ^Plugin, id: i64) -> ^PluginButton {
	for button in service.buttons {
		if button != nil && button.id == id {
			return button
		}
	}
	return nil
}

Plugin_Parse_Shortcut :: proc(
	text: string,
) -> (
	key: enums.KeyCode,
	mods: bit_set[enums.ModifierKey],
	ok: bool,
) {
	trimmed := strings.trim_space(text)
	if trimmed == "" {return .None, {}, true}
	parts := strings.split(trimmed, "+", context.temp_allocator)
	for part, index in parts {
		token := strings.trim_space(part)
		if index < len(parts) - 1 {
			switch strings.to_lower(token, context.temp_allocator) {
			case "ctrl", "control":
				mods += {.Ctrl}
			case "shift":
				mods += {.Shift}
			case "alt", "option":
				mods += {.Alt}
			case "meta", "cmd", "command", "super":
				mods += {.Meta}
			case:
				return .None, {}, false
			}
			continue
		}
		digits := [10]string {
			"Zero",
			"One",
			"Two",
			"Three",
			"Four",
			"Five",
			"Six",
			"Seven",
			"Eight",
			"Nine",
		}
		if len(token) == 1 && token[0] >= '0' && token[0] <= '9' {token = digits[token[0] - '0']}
		if len(token) == 1 &&
		   token[0] >= 'a' &&
		   token[0] <= 'z' {token = strings.to_upper(token, context.temp_allocator)}
		value, found := reflect.enum_from_name(enums.KeyCode, token)
		if !found || value == .None || plugin_is_modifier_key(value) {return .None, {}, false}
		key = value
	}
	return key, mods, key != .None
}

plugin_is_modifier_key :: proc(key: enums.KeyCode) -> bool {
	#partial switch key {
	case .LeftShift,
	     .RightShift,
	     .LeftControl,
	     .RightControl,
	     .LeftAlt,
	     .RightAlt,
	     .LeftSuper,
	     .RightSuper:
		return true
	}
	return false
}

plugin_shortcut_owner :: proc(
	service: ^Plugin,
	key: enums.KeyCode,
	mods: bit_set[enums.ModifierKey],
) -> ^PluginButton {
	if service == nil {return nil}
	for button in service.buttons {
		if button != nil &&
		   button.kind == .Action &&
		   button.shortcut_key == key &&
		   button.shortcut_mods == mods {
			return button
		}
	}
	return nil
}

plugin_dispatch_shortcut :: proc(
	registry: ^Registry,
	L: ^vm.State,
	key: enums.KeyCode,
	mods: bit_set[enums.ModifierKey],
) -> bool {
	if registry == nil || key == .None || plugin_is_modifier_key(key) {return false}
	descriptor := Find_Service(registry, "Plugin")
	if descriptor == nil || descriptor.object == nil {return false}
	service := cast(^Plugin)descriptor.object
	button := plugin_shortcut_owner(service, key, mods)
	if button == nil || !button.enabled {return false}
	plugin_emit_button_clicked(service, button, L)
	return true
}

plugin_emit_button_clicked :: proc(service: ^Plugin, button: ^PluginButton, L: ^vm.State) {
	if button == nil {
		return
	}

	signal := button.clicked
	if button.kind == .Action {
		signal = button.triggered
	}

	if signal != nil {
		signals.Fire(L, signal, 0)
	}
}

Plugin_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(Plugin)
	service^ = Plugin {
		service             = Service_Init(&Plugin_Class, "Plugin", data_model),
		settings            = make(map[string]Studio_Setting),
		setting_definitions = make(map[string]Plugin_Setting_Definition),
		setting_changed     = make(map[string]^signals.Signal),
	}

	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.signal_registry != nil {
		service.deactivation = signals.Create(service.data_model.registry.signal_registry)
		service.unloading = signals.Create(service.data_model.registry.signal_registry)
		service.theme_changed = signals.Create(service.data_model.registry.signal_registry)
	}
	for theme in PLUGIN_BUILTIN_THEMES {append(&service.themes, strings.clone(theme))}

	plugin_load_settings(service)

	return &service.object
}

Plugin_New_Window :: proc(Studio: ^Studio, L: ^vm.State, window: Studio_Window, service: ^Plugin) {
	registry := service.data_model.registry
	dt := registry.classes.datatypes

	vm.NewTable(L, 0, 7)

	vm.PushString(L, window.Name)
	vm.SetField(L, -2, "Name")

	vm.PushString(L, window.Id)
	vm.SetField(L, -2, "Id")

	vm.PushString(L, window.selectedTab)
	vm.SetField(L, -2, "selectedTab")

	if window.Content != nil {
		classes.Push_Object(L, window.Content)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "Content")

	if window.Tabs != nil {
		classes.Push_Object(L, window.Tabs)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "Tabs")

	if window.Size != nil {
		datatypes.Push_UDim2(L, dt, window.Size^)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "Size")

	if window.Position != nil {
		datatypes.Push_UDim2(L, dt, window.Position^)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "Position")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "NewWindow", ref)
}

Studio_Push_Topbar_Button :: proc(Studio: ^Studio, L: ^vm.State, button: Studio_Topbar_Button) {
	vm.NewTable(L, 0, 7)

	vm.PushString(L, button.Name)
	vm.SetField(L, -2, "name")

	switch button.Type {
	case .Default:
		vm.PushNil(L)
	case .Separator:
		vm.PushString(L, "separator")
	case .Custom:
		vm.PushString(L, "custom")
	}
	vm.SetField(L, -2, "type")

	vm.PushString(L, button.Icon)
	vm.SetField(L, -2, "icon")

	vm.PushString(L, button.Route)
	vm.SetField(L, -2, "route")

	vm.PushString(L, button.Shortcut)
	vm.SetField(L, -2, "shortcut")

	vm.PushNumber(L, button.Width)
	vm.SetField(L, -2, "width")

	vm.PushBoolean(L, button.Enabled)
	vm.SetField(L, -2, "enabled")
}

Plugin_Topbar_New_Category :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	category: Studio_Topbar_Category,
) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, category.Name)
	vm.SetField(L, -2, "Name")

	vm.NewTable(L, len(category.Buttons), 0)

	for button, index in category.Buttons {
		Studio_Push_Topbar_Button(Studio, L, button)
		vm.RawSetIndex(L, -2, index + 1)
	}

	vm.SetField(L, -2, "Buttons")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "NewCategory", ref)
}

Plugin_Topbar_Remove_Category :: proc(Studio: ^Studio, L: ^vm.State, categoryName: string) {
	vm.PushString(L, categoryName)
	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "RemoveCategory", ref)
}

Plugin_Topbar_New_Button :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_Topbar_New_Button) {
	vm.NewTable(L, 0, 3)

	vm.PushString(L, data.Category)
	vm.SetField(L, -2, "Category")

	Studio_Push_Topbar_Button(Studio, L, data.Button)
	vm.SetField(L, -2, "Button")

	vm.PushNumber(L, f64(data.Index))
	vm.SetField(L, -2, "Index")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "NewTopbarButton", ref)
}

Plugin_Topbar_Remove_Button :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	data: Studio_Topbar_Remove_Button,
) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Category)
	vm.SetField(L, -2, "Category")

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "Name")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "RemoveTopbarButton", ref)
}

Plugin_Topbar_Move_Button :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_Topbar_Move_Button) {
	vm.NewTable(L, 0, 3)

	vm.PushString(L, data.Category)
	vm.SetField(L, -2, "Category")

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "Name")

	vm.PushNumber(L, f64(data.Index))
	vm.SetField(L, -2, "Index")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "MoveTopbarButton", ref)
}

Plugin_Topbar_Add_Separator :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	data: Studio_Topbar_Add_Separator,
) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Category)
	vm.SetField(L, -2, "Category")

	vm.PushNumber(L, f64(data.Index))
	vm.SetField(L, -2, "Index")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "AddTopbarSeparator", ref)
}

Plugin_Topbar_Select_Category :: proc(Studio: ^Studio, L: ^vm.State, categoryName: string) {
	vm.PushString(L, categoryName)
	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SelectTopbarCategory", ref)
}

Plugin_Topbar_Set_Expanded :: proc(Studio: ^Studio, L: ^vm.State, expanded: bool) {
	vm.PushBoolean(L, expanded)
	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SetTopbarExpanded", ref)
}

plugin_theme_known :: proc(service: ^Plugin, name: string) -> bool {
	for theme in service.themes {
		if theme == name {return true}
	}
	return false
}

plugin_theme_builtin :: proc(name: string) -> bool {
	for theme in PLUGIN_BUILTIN_THEMES {
		if theme == name {return true}
	}
	return false
}

plugin_theme_current :: proc(service: ^Plugin) -> string {
	if service.theme != "" {return service.theme}
	if studio := plugin_studio(service); studio != nil {
		if setting, ok := studio.settings["theme"];
		   ok && setting.kind == .String && setting.string_val != "" {
			return setting.string_val
		}
	}
	return "Dark"
}

plugin_theme_set_current :: proc(service: ^Plugin, L: ^vm.State, name: string) {
	changed := plugin_theme_current(service) != name
	if service.theme != name {
		delete(service.theme)
		service.theme = strings.clone(name)
	}
	if changed && service.theme_changed != nil {
		vm.PushString(L, name)
		signals.Fire(L, service.theme_changed, 1)
		vm.Pop(L)
	}
}

plugin_theme_apply :: proc(service: ^Plugin, L: ^vm.State, name: string) {
	if studio := plugin_studio(service); studio != nil {
		vm.NewTable(L, 0, 1)
		vm.PushString(L, name)
		vm.SetField(L, -2, "Name")
		plugin_pipe_send(studio, L, "ChangeTheme", vm.RetainValue(L))
	}
	plugin_theme_set_current(service, L, name)
}

plugin_new_theme :: proc(
	service: ^Plugin,
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
) -> i32 {
	if !vm.IsTable(L, 2) {
		return vm.RaiseError(L, "Plugin:NewTheme expects a table")
	}
	if vm.GetField(L, 2, "Name") != .String {
		return vm.RaiseError(L, "Plugin:NewTheme requires a Name string")
	}
	name := vm.ArgString(L, -1)
	if name == "" {
		return vm.RaiseError(L, "Plugin:NewTheme requires a non-empty Name")
	}
	if plugin_theme_builtin(name) {
		return vm.RaiseError(L, "Plugin:NewTheme cannot replace a built-in theme")
	}

	based_on := vm.GetField(L, 2, "BasedOn")
	if based_on != .Nil {
		if based_on != .String || !plugin_theme_known(service, vm.ArgString(L, -1)) {
			return vm.RaiseError(L, "Plugin:NewTheme BasedOn must be the name of an existing theme")
		}
	}

	vm.NewTable(L, 0, 3)
	vm.PushValue(L, -3)
	vm.SetField(L, -2, "Name")
	vm.PushValue(L, -2)
	vm.SetField(L, -2, "BasedOn")
	vm.NewTable(L, 0, len(PLUGIN_THEME_COLORS))
	for field in PLUGIN_THEME_COLORS {
		if vm.GetField(L, 2, field) == .Nil {
			vm.Pop(L)
			continue
		}
		if datatype_registry == nil || !vm.IsUserdataType(L, -1, &datatype_registry.color3) {
			return vm.RaiseError(
				L,
				fmt.tprintf("Plugin:NewTheme %s must be a Color3", field),
			)
		}
		vm.SetField(L, -2, field)
	}
	vm.SetField(L, -2, "Color")

	if !plugin_theme_known(service, name) {
		append(&service.themes, strings.clone(name))
	}
	if studio := plugin_studio(service); studio != nil {
		plugin_pipe_send(studio, L, "NewTheme", vm.RetainValue(L))
	} else {
		vm.Pop(L)
	}
	plugin_theme_apply(service, L, name)
	return 0
}

plugin_sync_themes :: proc(service: ^Plugin, L: ^vm.State) -> i32 {
	if !vm.IsTable(L, 2) {
		return vm.RaiseError(L, "Theme names must be an array")
	}
	current := vm.ArgString(L, 3)
	for theme in service.themes {delete(theme)}
	clear(&service.themes)
	for index in 1 ..= vm.RawLen(L, 2) {
		if vm.RawGetIndex(L, 2, index) == .String {
			append(&service.themes, strings.clone(vm.ArgString(L, -1)))
		}
		vm.Pop(L)
	}
	plugin_theme_set_current(service, L, current)
	return 0
}

Studio_Push_String_Array :: proc(L: ^vm.State, values: []string) {
	vm.NewTable(L, len(values), 0)

	for value, index in values {
		vm.PushString(L, value)
		vm.RawSetIndex(L, -2, index + 1)
	}
}

Plugin_Toggle_Window :: proc(Studio: ^Studio, window: string) {
	Studio_Send_Through_Pipe(Studio, "ToggleWindow", window)
}

Plugin_Set_Window_Visible :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_Window_Visibility) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "Name")

	vm.PushBoolean(L, data.Visible)
	vm.SetField(L, -2, "Visible")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SetWindowVisible", ref)
}

Plugin_Send_Toast :: proc(Studio: ^Studio, L: ^vm.State, toast: Studio_Toast) {
	vm.NewTable(L, 0, 7)

	vm.PushString(L, toast.Name)
	vm.SetField(L, -2, "name")

	vm.PushString(L, toast.Type)
	vm.SetField(L, -2, "type")

	vm.PushString(L, toast.Title)
	vm.SetField(L, -2, "title")

	vm.PushString(L, toast.Message)
	vm.SetField(L, -2, "message")

	vm.PushString(L, toast.Details)
	vm.SetField(L, -2, "details")

	vm.PushString(L, toast.DetailsTitle)
	vm.SetField(L, -2, "detailsTitle")

	vm.PushNumber(L, toast.Duration)
	vm.SetField(L, -2, "duration")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "Toast", ref)
}

Plugin_Set_Reduce_Motion :: proc(Studio: ^Studio, value: bool) {
	Studio_Send_Through_Pipe(Studio, "SetReduceMotion", value)
}

Plugin_Open_Script :: proc(Studio: ^Studio, object: ^classes.Object) {
	Studio_Send_Through_Pipe(Studio, "OpenScript", object)
}

Plugin_Close_Script :: proc(Studio: ^Studio, object: ^classes.Object) {
	Studio_Send_Through_Pipe(Studio, "CloseScript", object)
}

Plugin_Close_All_Scripts :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "CloseAllScripts", true)
}

Plugin_Open_File :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_File_Open) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Path)
	vm.SetField(L, -2, "Path")

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "Name")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "OpenFile", ref)
}

Plugin_Close_File :: proc(Studio: ^Studio, path: string) {
	Studio_Send_Through_Pipe(Studio, "CloseFile", path)
}

Plugin_Activate_Tool :: proc(Studio: ^Studio, tool: string) {
	Studio_Send_Through_Pipe(Studio, "ActivateTool", tool)
}

Plugin_Set_Snap :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_Snap) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Tool)
	vm.SetField(L, -2, "Tool")

	vm.PushNumber(L, data.Value)
	vm.SetField(L, -2, "Value")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SetSnap", ref)
}

Plugin_Set_Drop_Highlight :: proc(Studio: ^Studio, visible: bool) {
	Studio_Send_Through_Pipe(Studio, "SetDropHighlight", visible)
}

Plugin_Refresh_Files :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "RefreshFiles", true)
}

Plugin_Register_File_Type :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_File_Type) {
	vm.NewTable(L, 0, 3)

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "name")

	Studio_Push_String_Array(L, data.Extensions)
	vm.SetField(L, -2, "extensions")

	vm.PushString(L, data.Icon)
	vm.SetField(L, -2, "icon")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "RegisterFileType", ref)
}

Plugin_Toggle_Explorer :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleExplorer", true)
}

Plugin_Toggle_Inspector :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleInspector", true)
}

Plugin_Toggle_Output :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleOutput", true)
}

Plugin_Set_Exporter_Visible :: proc(Studio: ^Studio, visible: bool) {
	if visible {
		Studio_Send_Through_Pipe(Studio, "ShowExporter", true)
	} else {
		Studio_Send_Through_Pipe(Studio, "HideExporter", true)
	}
}

Plugin_Toggle_Exporter :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleExporter", true)
}

Plugin_Set_Terrain_Editor_Visible :: proc(Studio: ^Studio, visible: bool) {
	if visible {
		Studio_Send_Through_Pipe(Studio, "ShowTerrainEditor", true)
	} else {
		Studio_Send_Through_Pipe(Studio, "HideTerrainEditor", true)
	}
}

Plugin_Toggle_Terrain_Editor :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleTerrainEditor", true)
}

Plugin_Set_Font_Picker_Visible :: proc(Studio: ^Studio, visible: bool) {
	if visible {
		Studio_Send_Through_Pipe(Studio, "ShowFontPicker", true)
	} else {
		Studio_Send_Through_Pipe(Studio, "HideFontPicker", true)
	}
}

Plugin_Toggle_Font_Picker :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleFontPicker", true)
}

Plugin_Set_Icon_Picker_Visible :: proc(Studio: ^Studio, visible: bool) {
	if visible {
		Studio_Send_Through_Pipe(Studio, "ShowIconPicker", true)
	} else {
		Studio_Send_Through_Pipe(Studio, "HideIconPicker", true)
	}
}

Plugin_Toggle_Icon_Picker :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "ToggleIconPicker", true)
}

Plugin_Show_Image :: proc(Studio: ^Studio, L: ^vm.State, data: Studio_File_Open) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, data.Path)
	vm.SetField(L, -2, "Path")

	vm.PushString(L, data.Name)
	vm.SetField(L, -2, "Name")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "ShowImage", ref)
}

Plugin_Open_Login :: proc(Studio: ^Studio, L: ^vm.State) {
	vm.NewTable(L, 0, 0)
	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "Login", ref)
}

Plugin_Open_Sign_Up :: proc(Studio: ^Studio, L: ^vm.State) {
	vm.NewTable(L, 0, 0)
	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SignUp", ref)
}

Plugin_Send_Module_Call :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	module_name, method_name: string,
	args_ref: i32 = 0,
) {
	vm.NewTable(L, 0, 3)

	vm.PushString(L, module_name)
	vm.SetField(L, -2, "Module")

	vm.PushString(L, method_name)
	vm.SetField(L, -2, "Method")

	if args_ref != 0 {
		vm.PushRegistryReference(L, args_ref)
	} else {
		vm.NewTable(L, 0, 0)
	}
	vm.SetField(L, -2, "Args")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "ModuleCall", ref)
}

Plugin_Refresh_Component :: proc(Studio: ^Studio, component: string) {
	Studio_Send_Through_Pipe(Studio, "RefreshComponent", component)
}

Plugin_Refresh_Component_With_Props :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	component: string,
	props_ref: i32,
) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, component)
	vm.SetField(L, -2, "Component")

	if props_ref != 0 {
		vm.PushRegistryReference(L, props_ref)
	} else {
		vm.NewTable(L, 0, 0)
	}
	vm.SetField(L, -2, "Props")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "RefreshComponent", ref)
}

Plugin_Set_Component_Props :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	component: string,
	props_ref: i32,
) {
	vm.NewTable(L, 0, 2)

	vm.PushString(L, component)
	vm.SetField(L, -2, "Component")

	if props_ref != 0 {
		vm.PushRegistryReference(L, props_ref)
	} else {
		vm.NewTable(L, 0, 0)
	}
	vm.SetField(L, -2, "Props")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SetComponentProps", ref)
}

Plugin_Refresh_Components :: proc(Studio: ^Studio) {
	Studio_Send_Through_Pipe(Studio, "RefreshComponents", true)
}

Plugin_Refresh_Module :: proc(Studio: ^Studio, L: ^vm.State, module_name: string) {
	vm.NewTable(L, 0, 1)

	vm.PushString(L, module_name)
	vm.SetField(L, -2, "Module")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "RefreshModule", ref)
}

Plugin_Set_Window_Background :: proc(
	Studio: ^Studio,
	L: ^vm.State,
	background: Studio_Window_Background,
	service: ^Plugin,
) {
	registry := service.data_model.registry
	dt := registry.classes.datatypes

	component := strings.concatenate({"window:", background.Name})
	defer delete(component)

	vm.NewTable(L, 0, 2)

	vm.PushString(L, component)
	vm.SetField(L, -2, "Component")

	vm.NewTable(L, 0, 4)

	vm.PushString(L, background.Image)
	vm.SetField(L, -2, "backgroundImage")

	vm.PushNumber(L, background.Transparency)
	vm.SetField(L, -2, "backgroundImageTransparency")

	datatypes.Push_Color3(L, dt, background.Color)
	vm.SetField(L, -2, "backgroundImageColor")

	if background.ScaleType != "" {
		vm.PushString(L, background.ScaleType)
		vm.SetField(L, -2, "backgroundImageScaleType")
	}

	vm.SetField(L, -2, "Props")

	ref := vm.RetainValue(L)
	Studio_Send_Through_Pipe(Studio, "SetComponentProps", ref)
}

Plugin_Send_Dock_Title :: proc(studio: ^Studio, L: ^vm.State, dock: ^DockWidgetPluginGui) {
	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, f64(dock.id))
	vm.SetField(L, -2, "Id")

	vm.PushString(L, dock.title)
	vm.SetField(L, -2, "Title")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginDockWidgetTitle", ref)
}

PLUGIN_MENU_MAX_DEPTH :: 32

plugin_push_menu_items :: proc(L: ^vm.State, menu: ^PluginMenu, depth := 0) {
	if menu == nil || depth > PLUGIN_MENU_MAX_DEPTH {
		vm.NewTable(L, 0, 0)
		return
	}

	items := menu.items
	vm.NewTable(L, len(items), 0)

	for item, index in items {
		if item.separator {
			vm.NewTable(L, 0, 1)
			vm.PushBoolean(L, true)
			vm.SetField(L, -2, "Separator")
		} else if item.menu != nil {
			vm.NewTable(L, 0, 3)
			vm.PushString(L, item.menu.title)
			vm.SetField(L, -2, "Label")
			if len(item.menu.icon) > 0 {
				vm.PushString(L, item.menu.icon)
				vm.SetField(L, -2, "Icon")
			}
			plugin_push_menu_items(L, item.menu, depth + 1)
			vm.SetField(L, -2, "Children")
		} else if item.action != nil {
			vm.NewTable(L, 0, 4)
			vm.PushString(L, item.action.button.text)
			vm.SetField(L, -2, "Label")
			vm.PushString(L, item.action.button.icon)
			vm.SetField(L, -2, "Icon")
			vm.PushBoolean(L, item.action.button.enabled)
			vm.SetField(L, -2, "Enabled")
			vm.PushNumber(L, f64(item.action.button.id))
			vm.SetField(L, -2, "ActionId")
		} else {
			vm.NewTable(L, 0, 0)
		}

		vm.RawSetIndex(L, -2, index + 1)
	}
}

Plugin_Send_Menu :: proc(studio: ^Studio, L: ^vm.State, menu: ^PluginMenu) {
	vm.NewTable(L, 0, 1)
	plugin_push_menu_items(L, menu)
	vm.SetField(L, -2, "Items")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginMenuShow", ref)
}

Plugin_Send_Dock_Created :: proc(studio: ^Studio, L: ^vm.State, dock: ^DockWidgetPluginGui) {
	vm.NewTable(L, 0, 6)

	vm.PushNumber(L, f64(dock.id))
	vm.SetField(L, -2, "Id")

	vm.PushString(L, dock.title)
	vm.SetField(L, -2, "Title")

	vm.PushBoolean(L, dock.frame.gui_object.visible)
	vm.SetField(L, -2, "Visible")

	classes.Push_Object(L, &dock.frame.object)
	vm.SetField(L, -2, "Object")

	vm.PushNumber(L, f64(dock.frame.gui_object.size.X_Offset))
	vm.SetField(L, -2, "Width")

	vm.PushNumber(L, f64(dock.frame.gui_object.size.Y_Offset))
	vm.SetField(L, -2, "Height")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginDockWidgetCreated", ref)
}

Plugin_Send_Dock_Closed :: proc(studio: ^Studio, L: ^vm.State, dock: ^DockWidgetPluginGui) {
	vm.NewTable(L, 0, 1)

	vm.PushNumber(L, f64(dock.id))
	vm.SetField(L, -2, "Id")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginDockWidgetClosed", ref)
}

Plugin_Send_Dock_Visible :: proc(studio: ^Studio, L: ^vm.State, dock: ^DockWidgetPluginGui) {
	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, f64(dock.id))
	vm.SetField(L, -2, "Id")

	vm.PushBoolean(L, dock.frame.gui_object.visible)
	vm.SetField(L, -2, "Visible")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginDockWidgetVisible", ref)
}

Plugin_Send_Button_Added :: proc(studio: ^Studio, L: ^vm.State, button: ^PluginButton) {
	vm.NewTable(L, 0, 8)

	vm.PushNumber(L, f64(button.id))
	vm.SetField(L, -2, "Id")

	vm.PushString(L, button.text)
	vm.SetField(L, -2, "Text")

	vm.PushString(L, plugin_button_toolbar_title(button))
	vm.SetField(L, -2, "Toolbar")

	vm.PushString(L, button.tooltip)
	vm.SetField(L, -2, "ToolTip")

	vm.PushString(L, button.icon)
	vm.SetField(L, -2, "Icon")

	vm.PushBoolean(L, button.enabled)
	vm.SetField(L, -2, "Enabled")

	vm.PushBoolean(L, button.active)
	vm.SetField(L, -2, "Active")

	vm.PushBoolean(L, button.clickable_when_viewport_hidden)
	vm.SetField(L, -2, "ClickableWhenViewportHidden")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginToolbarButtonAdded", ref)
}

plugin_button_toolbar_title :: proc(button: ^PluginButton) -> string {
	if button.toolbar == nil {
		return ""
	}

	return button.toolbar.title
}

Plugin_Send_Button_Updated :: proc(
	studio: ^Studio,
	L: ^vm.State,
	button: ^PluginButton,
	old_text: string,
) {
	vm.NewTable(L, 0, 9)

	vm.PushNumber(L, f64(button.id))
	vm.SetField(L, -2, "Id")

	vm.PushString(L, button.text)
	vm.SetField(L, -2, "Text")

	vm.PushString(L, old_text)
	vm.SetField(L, -2, "OldText")

	vm.PushString(L, plugin_button_toolbar_title(button))
	vm.SetField(L, -2, "Toolbar")

	vm.PushString(L, button.tooltip)
	vm.SetField(L, -2, "ToolTip")

	vm.PushString(L, button.icon)
	vm.SetField(L, -2, "Icon")

	vm.PushBoolean(L, button.enabled)
	vm.SetField(L, -2, "Enabled")

	vm.PushBoolean(L, button.active)
	vm.SetField(L, -2, "Active")

	vm.PushBoolean(L, button.clickable_when_viewport_hidden)
	vm.SetField(L, -2, "ClickableWhenViewportHidden")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginToolbarButtonUpdated", ref)
}

Plugin_Send_Button_Removed :: proc(studio: ^Studio, L: ^vm.State, button: ^PluginButton) {
	vm.NewTable(L, 0, 2)

	vm.PushNumber(L, f64(button.id))
	vm.SetField(L, -2, "Id")

	vm.PushString(L, button.text)
	vm.SetField(L, -2, "Text")

	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "PluginToolbarButtonRemoved", ref)
}

plugin_button_free_strings :: proc(button: ^PluginButton) {
	if button == nil {
		return
	}
	if len(button.text) > 0 {
		delete(button.text)
	}
	if len(button.tooltip) > 0 {
		delete(button.tooltip)
	}
	if len(button.status_tip) > 0 {
		delete(button.status_tip)
	}
	if len(button.icon) > 0 {
		delete(button.icon)
	}
	if len(button.action_id) > 0 {
		delete(button.action_id)
	}
	if len(button.shortcut) > 0 {
		delete(button.shortcut)
	}
	delete(button.plugin_id)
	button.plugin_id = ""
	button.shortcut = ""
	button.text = ""
	button.tooltip = ""
	button.status_tip = ""
	button.icon = ""
	button.action_id = ""
}

plugin_remove_button :: proc(button: ^PluginButton) {
	if button == nil || button.plugin == nil {
		return
	}
	service := button.plugin
	for candidate, index in service.buttons {
		if candidate == button {
			ordered_remove(&service.buttons, index)
			break
		}
	}
	if studio := plugin_studio(service); studio != nil {
		if registry := service.data_model.registry;
		   registry != nil && registry.vm_state != nil && registry.vm_state.L != nil {
			Plugin_Send_Button_Removed(studio, registry.vm_state.L, button)
		}
	}
	if button.triggered != nil {
		signals.Destroy(button.triggered)
		button.triggered = nil
	}
	if button.clicked != nil {
		signals.Destroy(button.clicked)
		button.clicked = nil
	}
	plugin_button_free_strings(button)
}

plugin_button_get :: proc(L: ^vm.State, button: ^PluginButton, key: string) -> bool {
	switch key {
	case "ActionId":
		vm.PushString(L, button.action_id)
	case "AllowBinding":
		vm.PushBoolean(L, button.allow_binding)
	case "Text":
		vm.PushString(L, button.text)
	case "ToolTip":
		vm.PushString(L, button.tooltip)
	case "StatusTip":
		vm.PushString(L, button.status_tip)
	case "Icon":
		vm.PushString(L, button.icon)
	case "Enabled":
		vm.PushBoolean(L, button.enabled)
	case "Active":
		vm.PushBoolean(L, button.active)
	case "Shortcut":
		vm.PushString(L, button.shortcut)
	case "Trigger":
		vm.PushUserdataMethod(L, key)
	case "Triggered":
		if button.triggered == nil {
			button.triggered = signals.Create(button.plugin.object.signal_registry.signal_registry)
		}
		signals.Push(L, button.triggered)
	case "Click", "Clicked":
		if button.clicked == nil {
			button.clicked = signals.Create(button.plugin.object.signal_registry.signal_registry)
		}
		signals.Push(L, button.clicked)
	case:
		return false
	}
	return true
}

plugin_button_set :: proc(
	L: ^vm.State,
	button: ^PluginButton,
	key: string,
	value_index: int,
) -> bool {
	studio := plugin_studio(button.plugin)
	old_text := button.text

	old_value := ""
	switch key {
	case "Text":
		old_value = button.text
		button.text = strings.clone(vm.ArgString(L, value_index))
	case "ToolTip":
		old_value = button.tooltip
		button.tooltip = strings.clone(vm.ArgString(L, value_index))
	case "StatusTip":
		old_value = button.status_tip
		button.status_tip = strings.clone(vm.ArgString(L, value_index))
	case "Icon":
		old_value = button.icon
		button.icon = strings.clone(vm.ArgString(L, value_index))
	case "Enabled":
		button.enabled = vm.ArgBoolean(L, value_index)
	case "Shortcut":
		text := vm.ArgString(L, value_index)
		key, mods, ok := Plugin_Parse_Shortcut(text)
		if !ok {
			_ = vm.RaiseError(
				L,
				fmt.tprintf(
					"invalid shortcut %q: use modifiers and a KeyCode name, like \"Ctrl+Shift+K\"",
					text,
				),
			)
			return true
		}
		if conflict := plugin_shortcut_owner(button.plugin, key, mods);
		   conflict != nil && conflict != button && key != .None {
			_ = vm.RaiseError(
				L,
				fmt.tprintf("shortcut %q is already used by %q", text, conflict.action_id),
			)
			return true
		}
		old_value = button.shortcut
		button.shortcut = strings.clone(text)
		button.shortcut_key, button.shortcut_mods = key, mods
	case:
		return false
	}

	if studio != nil {
		Plugin_Send_Button_Updated(studio, L, button, old_text)
	}

	if len(old_value) > 0 {
		delete(old_value)
	}

	return true
}

plugin_action_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	action := new(PluginAction)
	action^ = PluginAction {
		object = classes.Object_Init(&PluginAction_Class, "PluginAction"),
		button = PluginButton{kind = .Action, enabled = true, allow_binding = true},
	}
	return &action.object
}

plugin_menus_forget_action :: proc(action: ^PluginAction) {
	if action.button.plugin == nil {return}
	for menu in action.button.plugin.menus {
		if menu == nil {
			continue
		}
		for index := len(menu.items) - 1; index >= 0; index -= 1 {
			if menu.items[index].action == action {
				ordered_remove(&menu.items, index)
			}
		}
	}
}

plugin_action_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	action := cast(^PluginAction)object
	plugin_menus_forget_action(action)
	plugin_remove_button(&action.button)
	classes.Object_Destroy(object)
	free(action)
}

plugin_action_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	action := cast(^PluginAction)object
	return plugin_button_get(L, &action.button, key)
}

plugin_action_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	action := cast(^PluginAction)object
	return plugin_button_set(L, &action.button, key, value_index)
}

plugin_action_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	action := cast(^PluginAction)object
	switch method {
	case "SetActive":
		action.button.active = vm.ArgBoolean(L, 2)
		return 0, true
	case "Trigger":
		if action.button.enabled && action.button.plugin != nil {
			plugin_emit_button_clicked(action.button.plugin, &action.button, L)
		}
		return 0, true
	}
	return 0, false
}

plugin_toolbar_button_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	button := new(PluginToolbarButton)
	button^ = PluginToolbarButton {
		object = classes.Object_Init(&PluginToolbarButton_Class, "PluginToolbarButton"),
		button = PluginButton{kind = .ToolbarButton, enabled = true},
	}
	return &button.object
}

plugin_toolbar_button_destroy :: proc(
	object: ^classes.Object,
	renderer: ^classes.Renderer_Object,
) {
	button := cast(^PluginToolbarButton)object
	plugin_remove_button(&button.button)
	if button.button.toolbar != nil {
		for candidate, index in button.button.toolbar.buttons {
			if candidate == button {
				ordered_remove(&button.button.toolbar.buttons, index)
				break
			}
		}
	}
	classes.Object_Destroy(object)
	free(button)
}

plugin_toolbar_button_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	button := cast(^PluginToolbarButton)object
	if key == "ClickableWhenViewportHidden" {
		vm.PushBoolean(L, button.button.clickable_when_viewport_hidden)
		return true
	}
	return plugin_button_get(L, &button.button, key)
}

plugin_toolbar_button_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	button := cast(^PluginToolbarButton)object
	if key == "ClickableWhenViewportHidden" {
		button.button.clickable_when_viewport_hidden = vm.ArgBoolean(L, value_index)
		if studio := plugin_studio(button.button.plugin); studio != nil {
			Plugin_Send_Button_Updated(studio, L, &button.button, button.button.text)
		}
		return true
	}
	return plugin_button_set(L, &button.button, key, value_index)
}

plugin_toolbar_button_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	button := cast(^PluginToolbarButton)object
	switch method {
	case "SetActive":
		button.button.active = vm.ArgBoolean(L, 2)
		if studio := plugin_studio(button.button.plugin); studio != nil {
			Plugin_Send_Button_Updated(studio, L, &button.button, button.button.text)
		}
		return 0, true
	}
	return 0, false
}

plugin_toolbar_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	toolbar := new(PluginToolbar)
	toolbar^ = PluginToolbar {
		object = classes.Object_Init(&PluginToolbar_Class, "PluginToolbar"),
	}
	return &toolbar.object
}

plugin_toolbar_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	toolbar := cast(^PluginToolbar)object
	for child in toolbar.buttons {
		if child != nil && child.button.toolbar == toolbar {
			child.button.toolbar = nil
		}
	}
	if toolbar.plugin != nil {
		for candidate, index in toolbar.plugin.toolbars {
			if candidate == toolbar {
				ordered_remove(&toolbar.plugin.toolbars, index)
				break
			}
		}
	}
	if len(toolbar.title) > 0 {
		delete(toolbar.title)
	}
	delete(toolbar.plugin_id)
	delete(toolbar.buttons)
	classes.Object_Destroy(object)
	free(toolbar)
}

plugin_toolbar_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	toolbar := cast(^PluginToolbar)object
	switch key {
	case "Title":
		vm.PushString(L, toolbar.title)
	case "CreateButton":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

plugin_toolbar_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	toolbar := cast(^PluginToolbar)object
	service := toolbar.plugin

	switch method {
	case "CreateButton":
		if service == nil || service.data_model == nil || service.data_model.registry == nil {
			return 0, false
		}
		registry := service.data_model.registry

		button_id := vm.ArgString(L, 2)
		tooltip := plugin_arg_string(L, 3)
		icon := plugin_arg_string(L, 4)
		text := plugin_arg_string(L, 5)
		if text == "" {
			text = button_id
		}

		button_object, ok := classes.Push_New(
			registry.classes,
			&vm.VM{L = L},
			"PluginToolbarButton",
			false,
		)
		if !ok || button_object == nil {
			return 0, false
		}

		button := cast(^PluginToolbarButton)button_object
		button.button.toolbar = toolbar
		button.button.text = strings.clone(text)
		button.button.tooltip = strings.clone(tooltip)
		button.button.icon = strings.clone(icon)
		plugin_register_button(service, L, &button.button)
		append(&toolbar.buttons, button)

		if studio := plugin_studio(service); studio != nil {
			Plugin_Send_Button_Added(studio, L, &button.button)
		}

		return 1, true
	}

	return 0, false
}

plugin_menu_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	menu := new(PluginMenu)
	menu^ = PluginMenu {
		object = classes.Object_Init(&PluginMenu_Class, "PluginMenu"),
	}
	return &menu.object
}

plugin_menu_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	menu := cast(^PluginMenu)object
	if menu.plugin != nil {
		for other in menu.plugin.menus {
			if other == nil || other == menu {
				continue
			}
			for index := len(other.items) - 1; index >= 0; index -= 1 {
				if other.items[index].menu == menu {
					ordered_remove(&other.items, index)
				}
			}
		}
		for candidate, index in menu.plugin.menus {
			if candidate == menu {
				ordered_remove(&menu.plugin.menus, index)
				break
			}
		}
	}
	if len(menu.title) > 0 {
		delete(menu.title)
	}
	if len(menu.icon) > 0 {
		delete(menu.icon)
	}
	delete(menu.plugin_id)
	delete(menu.items)
	classes.Object_Destroy(object)
	free(menu)
}

plugin_menu_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	menu := cast(^PluginMenu)object
	switch key {
	case "Title":
		vm.PushString(L, menu.title)
	case "Icon":
		vm.PushString(L, menu.icon)
	case "AddAction", "AddMenu", "AddNewAction", "AddSeparator", "Clear", "ShowAsync":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

plugin_menu_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	menu := cast(^PluginMenu)object

	switch method {
	case "AddAction":
		target := cast(^classes.Object)vm.UserdataValue(L, 2)
		if target == nil || !classes.Is_A(target, "PluginAction") {
			_ = vm.RaiseError(L, "PluginMenu:AddAction expects a PluginAction")
			return 0, false
		}
		append(&menu.items, PluginMenu_Item{action = cast(^PluginAction)target})
		return 0, true
	case "AddMenu":
		target := cast(^classes.Object)vm.UserdataValue(L, 2)
		if target == nil || !classes.Is_A(target, "PluginMenu") {
			_ = vm.RaiseError(L, "PluginMenu:AddMenu expects a PluginMenu")
			return 0, false
		}
		append(&menu.items, PluginMenu_Item{menu = cast(^PluginMenu)target})
		return 0, true
	case "AddNewAction":
		service := menu.plugin
		if service == nil || service.data_model == nil || service.data_model.registry == nil {
			return 0, false
		}

		action_id := vm.ArgString(L, 2)
		text := plugin_arg_string(L, 3)
		icon := plugin_arg_string(L, 4)

		object, ok := classes.Push_New(
			service.data_model.registry.classes,
			&vm.VM{L = L},
			"PluginAction",
			false,
		)
		if !ok || object == nil {
			return 0, false
		}
		action := cast(^PluginAction)object
		action.button.action_id = strings.clone(action_id)
		action.button.text = strings.clone(text)
		action.button.icon = strings.clone(icon)
		if len(action.button.text) == 0 {
			action.button.text = strings.clone(action.button.action_id)
		}
		plugin_register_button(service, L, &action.button)
		append(&menu.items, PluginMenu_Item{action = action})
		return 1, true
	case "AddSeparator":
		append(&menu.items, PluginMenu_Item{separator = true})
		return 0, true
	case "Clear":
		clear(&menu.items)
		return 0, true
	case "ShowAsync":
		if studio := plugin_studio(menu.plugin); studio != nil {
			Plugin_Send_Menu(studio, L, menu)
		}
		vm.PushNil(L)
		return 1, true
	}

	return 0, false
}

plugin_dock_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	dock := new(DockWidgetPluginGui)
	dock^ = DockWidgetPluginGui {
		frame              = classes.Frame_Init(),
		title_bar          = true,
		z_index_behavior   = 1,
		close_callback_ref = -1,
	}
	dock.frame.object.class = &DockWidgetPluginGui_Class
	dock.frame.object.name = "DockWidgetPluginGui"
	return &dock.frame.object
}

plugin_dock_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	dock := cast(^DockWidgetPluginGui)object
	if dock.plugin != nil {
		if !dock.closed {
			if studio := plugin_studio(dock.plugin); studio != nil {
				if registry := dock.plugin.data_model.registry;
				   registry != nil && registry.vm_state != nil && registry.vm_state.L != nil {
					Plugin_Send_Dock_Closed(studio, registry.vm_state.L, dock)
				}
			}
		}
		for candidate, index in dock.plugin.dock_widgets {
			if candidate == dock {
				ordered_remove(&dock.plugin.dock_widgets, index)
				break
			}
		}
	}
	if dock.close_callback_ref > 0 &&
	   dock.plugin != nil &&
	   dock.plugin.data_model != nil &&
	   dock.plugin.data_model.registry != nil &&
	   dock.plugin.data_model.registry.vm_state != nil &&
	   dock.plugin.data_model.registry.vm_state.L != nil {
		vm.ReleaseValue(dock.plugin.data_model.registry.vm_state.L, dock.close_callback_ref)
		dock.close_callback_ref = -1
	}
	if len(dock.title) > 0 {
		delete(dock.title)
	}
	delete(dock.plugin_id)
	classes.GuiObject_Free_Signals(cast(^classes.GuiObject)object)
	classes.Object_Destroy(object)
	free(dock)
}

plugin_dock_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	dock := cast(^DockWidgetPluginGui)object
	switch key {
	case "Title":
		vm.PushString(L, dock.title)
	case "ZIndexBehavior":
		if enum_registry != nil {
			_ = enums.Push_Item_By_Value(L, enum_registry, "ZIndexBehavior", dock.z_index_behavior)
		} else {
			vm.PushNil(L)
		}
	case "TitleBar":
		vm.PushBoolean(L, dock.title_bar)
	case "BindToClose":
		vm.PushUserdataMethod(L, key)
	case "IsFocused":
		vm.PushBoolean(L, dock.focused)
	case "Enabled":
		vm.PushBoolean(L, dock.frame.gui_object.visible)
	case "Close":
		vm.PushUserdataMethod(L, key)
	case:
		return classes.Frame_get(L, object, datatype_registry, enum_registry, key)
	}
	return true
}

plugin_dock_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	dock := cast(^DockWidgetPluginGui)object
	studio := plugin_studio(dock.plugin)

	switch key {
	case "Name":
		classes.Set_Name(object, vm.ArgString(L, value_index))
		return true
	case "ZIndexBehavior":
		if enum_registry == nil {
			_ = vm.RaiseError(L, "ZIndexBehavior enum registry is unavailable")
			return true
		}
		item := enums.Arg_Item(L, value_index, enum_registry, "ZIndexBehavior")
		if item == nil {
			return true
		}
		switch item.name {
		case "Global":
			dock.z_index_behavior = 0
		case "Sibling":
			dock.z_index_behavior = 1
		case:
			_ = vm.RaiseError(L, "unsupported ZIndexBehavior")
		}
		return true
	case "Title":
		title := strings.clone(vm.ArgString(L, value_index))
		if len(dock.title) > 0 {
			delete(dock.title)
		}
		dock.title = title
		if studio != nil {
			Plugin_Send_Dock_Title(studio, L, dock)
		}
		return true
	case "TitleBar":
		dock.title_bar = vm.ArgBoolean(L, value_index)
		return true
	case "Enabled":
		dock.frame.gui_object.visible = vm.ArgBoolean(L, value_index)
		if studio != nil {
			Plugin_Send_Dock_Visible(studio, L, dock)
		}
		return true
	}

	return classes.Frame_set(L, object, datatype_registry, enum_registry, key, value_index)
}

plugin_dock_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	dock := cast(^DockWidgetPluginGui)object

	switch method {
	case "BindToClose":
		if !vm.IsNoneOrNil(L, 2) && vm.TypeOf(L, 2) != .Function {
			return vm.RaiseError(L, "BindToClose expects a function or nil"), true
		}
		if dock.close_callback_ref > 0 {
			vm.ReleaseValue(L, dock.close_callback_ref)
			dock.close_callback_ref = -1
		}
		if !vm.IsNoneOrNil(L, 2) {
			vm.PushValue(L, 2)
			dock.close_callback_ref = vm.RetainValue(L)
			vm.Pop(L)
		}
		return 0, true
	case "Close":
		dock.closed = true
		dock.frame.gui_object.visible = false
		if studio := plugin_studio(dock.plugin); studio != nil {
			Plugin_Send_Dock_Closed(studio, L, dock)
		}
		return 0, true
	}

	return 0, false
}

plugin_create_toolbar :: proc(service: ^Plugin, L: ^vm.State) -> (i32, bool) {
	if service.data_model == nil || service.data_model.registry == nil {
		return 0, false
	}
	registry := service.data_model.registry
	title := vm.ArgString(L, 2)

	object, ok := classes.Push_New(registry.classes, &vm.VM{L = L}, "PluginToolbar", false)
	if !ok || object == nil {
		return 0, false
	}

	toolbar := cast(^PluginToolbar)object
	toolbar.plugin = service
	toolbar.title = strings.clone(title)
	toolbar.plugin_id = strings.clone(vm.ThreadPluginContext(L))
	append(&service.toolbars, toolbar)

	return 1, true
}

plugin_create_action :: proc(service: ^Plugin, L: ^vm.State) -> (i32, bool) {
	if service.data_model == nil || service.data_model.registry == nil {
		return 0, false
	}
	registry := service.data_model.registry

	action_id := vm.ArgString(L, 2)
	text := plugin_arg_string(L, 3)
	status_tip := plugin_arg_string(L, 4)
	icon := plugin_arg_string(L, 5)
	allow_binding := !vm.IsNoneOrNil(L, 6) && vm.ArgBoolean(L, 6)

	object, ok := classes.Push_New(registry.classes, &vm.VM{L = L}, "PluginAction", false)
	if !ok || object == nil {
		return 0, false
	}

	action := cast(^PluginAction)object
	action.button.kind = .Action
	action.button.action_id = strings.clone(action_id)
	action.button.text = strings.clone(text)
	action.button.status_tip = strings.clone(status_tip)
	action.button.icon = strings.clone(icon)
	action.button.allow_binding = allow_binding
	if len(action.button.text) == 0 {
		action.button.text = strings.clone(action.button.action_id)
	}
	plugin_register_button(service, L, &action.button)

	return 1, true
}

plugin_create_menu :: proc(service: ^Plugin, L: ^vm.State) -> (i32, bool) {
	if service.data_model == nil || service.data_model.registry == nil {
		return 0, false
	}
	registry := service.data_model.registry

	title := plugin_arg_string(L, 3)
	icon := plugin_arg_string(L, 4)

	object, ok := classes.Push_New(registry.classes, &vm.VM{L = L}, "PluginMenu", false)
	if !ok || object == nil {
		return 0, false
	}

	menu := cast(^PluginMenu)object
	menu.plugin = service
	menu.title = strings.clone(title)
	menu.icon = strings.clone(icon)
	menu.plugin_id = strings.clone(vm.ThreadPluginContext(L))
	append(&service.menus, menu)

	return 1, true
}

plugin_create_dock_widget :: proc(service: ^Plugin, L: ^vm.State, async: bool) -> (i32, bool) {
	if service.data_model == nil || service.data_model.registry == nil {
		return 0, false
	}
	registry := service.data_model.registry
	if registry.classes == nil || registry.classes.datatypes == nil {
		return 0, false
	}

	plugin_gui_id := strings.clone(vm.ArgString(L, 2))
	info := datatypes.Arg_DockWidgetPluginGuiInfo(L, 3, registry.classes.datatypes)

	object, ok := classes.Push_New(registry.classes, &vm.VM{L = L}, "DockWidgetPluginGui", false)
	if !ok || object == nil {
		delete(plugin_gui_id)
		return 0, false
	}

	dock := cast(^DockWidgetPluginGui)object
	dock.plugin = service
	service.next_dock_id += 1
	dock.id = service.next_dock_id
	dock.title = plugin_gui_id
	classes.Set_Name(&dock.frame.object, plugin_gui_id)
	dock.frame.gui_object.visible = info.initial_enabled
	dock.frame.gui_object.size = datatypes.UDim2_FromOffset(
		f32(info.floating_x_size),
		f32(info.floating_y_size),
	)
	dock.plugin_id = strings.clone(vm.ThreadPluginContext(L))
	append(&service.dock_widgets, dock)

	if studio := plugin_studio(service); studio != nil {
		Plugin_Send_Dock_Created(studio, L, dock)
	}

	return 1, true
}

plugin_get_setting :: proc(service: ^Plugin, L: ^vm.State, key: string) {
	plugin_id, _ := plugin_setting_scope(service, L)
	if plugin_setting_migrate_legacy(service, plugin_id, key) {plugin_save_settings(service)}
	storage_key := plugin_setting_storage_key(plugin_id, key)
	if setting, ok := service.settings[storage_key]; ok {
		studio_push_setting(L, setting)
		delete(storage_key)
		return
	}
	delete(storage_key)
	if definition, exists := plugin_setting_definition_get(service, plugin_id, key); exists {
		studio_push_setting(L, definition.default_value)
		return
	}
	if vm.StackTop(L) >= 3 && !vm.IsNoneOrNil(L, 3) {
		vm.PushValue(L, 3)
	} else {
		vm.PushNil(L)
	}
}

plugin_remove_setting :: proc(service: ^Plugin, key: string) {
	existing, ok := service.settings[key]
	if !ok {
		return
	}

	studio_setting_clear(existing)

	stored_key := ""
	for candidate in service.settings {
		if candidate == key {
			stored_key = candidate
			break
		}
	}

	delete_key(&service.settings, key)
	if len(stored_key) > 0 {
		delete(stored_key)
	}
}

plugin_set_setting :: proc(service: ^Plugin, L: ^vm.State, key: string) {
	plugin_id, _ := plugin_setting_scope(service, L)
	if plugin_setting_migrate_legacy(service, plugin_id, key) {plugin_save_settings(service)}
	stored, error := plugin_setting_store_value(service, L, plugin_id, key, 3, false)
	vm.PushBoolean(L, stored)
	if stored {
		vm.PushNil(L)
	} else {
		vm.PushString(L, error)
	}
}

plugin_open_script :: proc(service: ^Plugin, L: ^vm.State) {
	script := cast(^classes.Object)vm.UserdataValue(L, 2)
	if script == nil {
		return
	}
	studio := plugin_studio(service)
	if studio == nil {
		return
	}

	vm.NewTable(L, 0, 2)
	classes.Push_Object(L, script)
	vm.SetField(L, -2, "Script")
	if !vm.IsNoneOrNil(L, 3) {
		vm.PushNumber(L, vm.ArgNumber(L, 3))
		vm.SetField(L, -2, "Line")
	}
	ref := vm.RetainValue(L)
	plugin_pipe_send(studio, L, "OpenScript", ref)
}

plugin_select_ribbon_tool :: proc(service: ^Plugin, L: ^vm.State, enum_registry: ^enums.Registry) {
	if enum_registry == nil {
		return
	}
	item := enums.Arg_Item(L, 2, enum_registry, "RibbonTool")
	if item == nil {
		return
	}

	tool := ""
	switch item.name {
	case "Select":
		tool = "select"
	case "Scale":
		tool = "size"
	case "Rotate":
		tool = "rotate"
	case "Move", "Transform":
		tool = "position"
	}

	if tool == "" {
		return
	}

	if studio := plugin_studio(service); studio != nil {
		Plugin_Activate_Tool(studio, tool)
	}
}

Plugin_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^Plugin)object
	switch key {
	case "CallCount":
		vm.PushNumber(L, f64(service.call_count))
	case "Deactivation":
		if service.deactivation != nil {
			signals.Push(L, service.deactivation)
		} else {
			vm.PushNil(L)
		}
	case "Unloading":
		if service.unloading != nil {
			signals.Push(L, service.unloading)
		} else {
			vm.PushNil(L)
		}
	case "ThemeChanged":
		if service.theme_changed != nil {
			signals.Push(L, service.theme_changed)
		} else {
			vm.PushNil(L)
		}
	case "SettingChanged":
		plugin_id, _ := plugin_setting_scope(service, L)
		signal := plugin_setting_signal(service, plugin_id, true)
		if signal != nil {signals.Push(L, signal)} else {vm.PushNil(L)}
	case "__GetLoadedPluginToolbars":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return false
		}
		vm.PushUserdataMethod(L, key)
	case "GetRegisteredSettings", "GetPluginSetting", "SetPluginSetting":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return false
		}
		vm.PushUserdataMethod(L, key)
	case "Add",
	     "Echo",
	     "MakeColor",
	     "GetService",
	     "Activate",
	     "IsActivated",
	     "Deactivate",
	     "CreateToolbar",
	     "CreatePluginAction",
	     "GetPluginActions",
	     "FindPluginAction",
	     "CreatePluginMenu",
	     "CreateDockWidgetPluginGui",
	     "CreateDockWidgetPluginGuiAsync",
	     "GetMouse",
	     "GetSetting",
	     "SetSetting",
	     "RegisterSetting",
	     "DefineSetting",
	     "GetSettings",
	     "OpenScript",
	     "NewTheme",
	     "GetThemes",
	     "GetTheme",
	     "SetTheme",
	     "SelectRibbonTool":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

Plugin_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^Plugin)object
	switch method {
	case "Add":
		service.call_count += 1
		vm.PushNumber(L, vm.ArgNumber(L, 2) + vm.ArgNumber(L, 3))
		return 1, true
	case "Echo":
		service.call_count += 1
		vm.PushValue(L, 2)
		return 1, true
	case "MakeColor":
		service.call_count += 1
		if datatype_registry == nil {return 0, false}
		datatypes.Push_Color3(
			L,
			datatype_registry,
			datatypes.Color3 {
				f32(vm.ArgNumber(L, 2)),
				f32(vm.ArgNumber(L, 3)),
				f32(vm.ArgNumber(L, 4)),
			},
		)
		return 1, true
	case "GetService":
		classes.Push_Object(
			L,
			Service_Get_Service_Accessible(L, &service.service, vm.ArgString(L, 2)),
		)
		return 1, true
	case "Activate":
		service.active = true
		service.exclusive_mouse = !vm.IsNoneOrNil(L, 2) && vm.ArgBoolean(L, 2)
		return 0, true
	case "IsActivated":
		vm.PushBoolean(L, service.active)
		return 1, true
	case "Deactivate":
		if service.active {
			service.active = false
			if service.deactivation != nil {
				signals.Fire(L, service.deactivation, 0)
			}
		}
		return 0, true
	case "CreateToolbar":
		return plugin_create_toolbar(service, L)
	case "CreatePluginAction":
		return plugin_create_action(service, L)
	case "GetPluginActions":
		vm.NewTable(L)
		count := 0
		if descriptor := classes.Find_Class(service.signal_registry, "PluginAction");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil || object.destroyed {continue}
				if (cast(^PluginAction)object).button.plugin != service {continue}
				count += 1
				classes.Push_Object(L, object)
				vm.RawSetIndex(L, -2, count)
			}
		}
		return 1, true
	case "FindPluginAction":
		id := vm.ArgString(L, 2)
		if descriptor := classes.Find_Class(service.signal_registry, "PluginAction");
		   descriptor != nil {
			for object in descriptor.instances {
				if object == nil || object.destroyed {continue}
				action := cast(^PluginAction)object
				if action.button.plugin == service && action.button.action_id == id {
					classes.Push_Object(L, object)
					return 1, true
				}
			}
		}
		vm.PushNil(L)
		return 1, true
	case "CreatePluginMenu":
		return plugin_create_menu(service, L)
	case "CreateDockWidgetPluginGui":
		return plugin_create_dock_widget(service, L, false)
	case "CreateDockWidgetPluginGuiAsync":
		return plugin_create_dock_widget(service, L, true)
	case "GetMouse":
		if service.data_model != nil && service.data_model.registry != nil {
			descriptor := Find_Service(service.data_model.registry, "UserInputService")
			if descriptor != nil && descriptor.object != nil {
				user_input := cast(^UserInputService)descriptor.object
				mouse := User_Input_Service_Mouse(user_input)
				if mouse != nil {
					classes.Push_Object(L, &mouse.object)
					return 1, true
				}
			}
		}
		vm.PushNil(L)
		return 1, true
	case "GetSetting":
		plugin_get_setting(service, L, vm.ArgString(L, 2))
		return 1, true
	case "SetSetting":
		plugin_set_setting(service, L, vm.ArgString(L, 2))
		return 2, true
	case "RegisterSetting", "DefineSetting":
		plugin_id, plugin_name := plugin_setting_scope(service, L)
		registered, error := plugin_setting_register(
			service,
			L,
			plugin_id,
			plugin_name,
			vm.ArgString(L, 2),
			3,
		)
		vm.PushBoolean(L, registered)
		if registered {vm.PushNil(L)} else {vm.PushString(L, error)}
		return 2, true
	case "GetSettings":
		plugin_id, _ := plugin_setting_scope(service, L)
		plugin_get_scoped_settings(service, L, plugin_id)
		return 1, true
	case "GetPluginSetting":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(
					L,
					"Reading registered plugin settings from Studio requires Studio capability",
				),
				true
		}
		plugin_get_registered_setting(service, L, vm.ArgString(L, 2), vm.ArgString(L, 3))
		return 1, true
	case "GetRegisteredSettings":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "Registered plugin settings require Studio capability"), true
		}
		plugin_get_registered_settings(service, L)
		return 1, true
	case "SetPluginSetting":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(
					L,
					"Changing plugin settings from Studio requires Studio capability",
				),
				true
		}
		stored, error := plugin_setting_store_value(
			service,
			L,
			vm.ArgString(L, 2),
			vm.ArgString(L, 3),
			4,
			true,
		)
		vm.PushBoolean(L, stored)
		if stored {vm.PushNil(L)} else {vm.PushString(L, error)}
		return 2, true
	case "OpenScript":
		plugin_open_script(service, L)
		return 0, true
	case "NewTheme":
		return plugin_new_theme(service, L, datatype_registry), true
	case "GetThemes":
		Studio_Push_String_Array(L, service.themes[:])
		return 1, true
	case "GetTheme":
		vm.PushString(L, plugin_theme_current(service))
		return 1, true
	case "SetTheme":
		name := vm.ArgString(L, 2)
		if !plugin_theme_known(service, name) {
			vm.PushBoolean(L, false)
			vm.PushString(L, fmt.tprintf("unknown theme: %s", name))
			return 2, true
		}
		plugin_theme_apply(service, L, name)
		vm.PushBoolean(L, true)
		vm.PushNil(L)
		return 2, true
	case "__SyncThemes":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "Theme synchronization requires Studio capability"), true
		}
		return plugin_sync_themes(service, L), true
	case "SelectRibbonTool":
		plugin_select_ribbon_tool(service, L, enum_registry)
		return 0, true
	case "__GetLoadedPluginToolbars":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "Plugin toolbar inventory requires Studio capability"), true
		}
		vm.NewTable(L, 0, len(service.toolbars))
		toolbar_index := 0
		for toolbar in service.toolbars {
			if toolbar == nil || toolbar.object.destroyed {
				continue
			}
			toolbar_index += 1
			vm.NewTable(L, 0, 3)
			vm.PushString(L, toolbar.title)
			vm.SetField(L, -2, "title")
			vm.PushNumber(L, f64(len(toolbar.buttons)))
			vm.SetField(L, -2, "buttonCount")
			vm.NewTable(L, len(toolbar.buttons), 0)
			button_index := 0
			for button in toolbar.buttons {
				if button == nil || button.object.destroyed {
					continue
				}
				button_index += 1
				vm.PushString(L, button.button.text)
				vm.SetArrayValue(L, -2, button_index)
			}
			vm.SetField(L, -2, "buttons")
			vm.SetArrayValue(L, -2, toolbar_index)
		}
		return 1, true
	case "__SyncPluginToolbars":
		if studio := plugin_studio(service); studio != nil {
			for button in service.buttons {
				if button != nil && button.kind == .ToolbarButton {
					Plugin_Send_Button_Added(studio, L, button)
				}
			}
		}
		return 0, true
	case "__PluginActionClicked":
		id := i64(vm.ArgNumber(L, 2))
		if button := plugin_find_button(service, id); button != nil {
			plugin_emit_button_clicked(service, button, L)
		}
		return 0, true
	case "__PluginDockWidgetClosed":
		id := i64(vm.ArgNumber(L, 2))
		for dock in service.dock_widgets {
			if dock != nil && dock.id == id {
				dock.closed = true
				dock.frame.gui_object.visible = false
				break
			}
		}
		return 0, true
	}
	return 0, false
}

Plugin_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^Plugin)object
	if service == nil {
		classes.Object_Destroy(object)
		return
	}

	plugin_free_settings(service)
	plugin_free_setting_definitions(service)
	plugin_free_setting_signals(service)
	for button in service.buttons {
		if button != nil {
			button.plugin = nil
			button.toolbar = nil
		}
	}
	for toolbar in service.toolbars {
		if toolbar != nil {
			toolbar.plugin = nil
			for child in toolbar.buttons {
				if child != nil {
					child.button.toolbar = nil
				}
			}
		}
	}
	for menu in service.menus {
		if menu != nil {
			menu.plugin = nil
		}
	}
	for dock in service.dock_widgets {
		if dock != nil {
			if dock.close_callback_ref > 0 &&
			   service.data_model != nil &&
			   service.data_model.registry != nil &&
			   service.data_model.registry.vm_state != nil &&
			   service.data_model.registry.vm_state.L != nil {
				vm.ReleaseValue(service.data_model.registry.vm_state.L, dock.close_callback_ref)
				dock.close_callback_ref = -1
			}
			dock.plugin = nil
		}
	}
	delete(service.buttons)
	delete(service.toolbars)
	delete(service.menus)
	delete(service.dock_widgets)
	service.buttons = nil
	service.toolbars = nil
	service.menus = nil
	service.dock_widgets = nil
	service.deactivation = nil
	service.unloading = nil
	service.theme_changed = nil
	for theme in service.themes {delete(theme)}
	delete(service.themes)
	delete(service.theme)

	classes.Object_Destroy(object)
	free(service)
}

Register_Plugin_Class :: proc(registry: ^classes.Registry) {
	plugin_shortcut_handler = plugin_dispatch_shortcut
	classes.Script_Plugin_Provider = proc(data_model: rawptr) -> ^classes.Object {
		return DataModel_Get_Service(cast(^DataModel)data_model, "Plugin")
	}
	classes.Register_Class(
		registry,
		&Plugin_Class,
		Plugin_construct,
		Plugin_destroy,
		creatable = false,
		get = Plugin_get,
		namecall = Plugin_namecall,
	)

	classes.Register_Class(
		registry,
		&PluginToolbar_Class,
		plugin_toolbar_construct,
		plugin_toolbar_destroy,
		creatable = false,
		get = plugin_toolbar_get,
		namecall = plugin_toolbar_namecall,
	)

	classes.Register_Class(
		registry,
		&PluginToolbarButton_Class,
		plugin_toolbar_button_construct,
		plugin_toolbar_button_destroy,
		creatable = false,
		get = plugin_toolbar_button_get,
		set = plugin_toolbar_button_set,
		namecall = plugin_toolbar_button_namecall,
	)

	classes.Register_Class(
		registry,
		&PluginAction_Class,
		plugin_action_construct,
		plugin_action_destroy,
		creatable = false,
		get = plugin_action_get,
		set = plugin_action_set,
		namecall = plugin_action_namecall,
	)

	classes.Register_Class(
		registry,
		&PluginMenu_Class,
		plugin_menu_construct,
		plugin_menu_destroy,
		creatable = false,
		get = plugin_menu_get,
		namecall = plugin_menu_namecall,
	)

	classes.Register_Class(
		registry,
		&DockWidgetPluginGui_Class,
		plugin_dock_construct,
		plugin_dock_destroy,
		creatable = false,
		get = plugin_dock_get,
		set = plugin_dock_set,
		namecall = plugin_dock_namecall,
	)
}
