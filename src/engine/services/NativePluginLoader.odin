#+build !js
// wire:service
package services

import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import vm "../vm"
import "core:dynlib"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:sync"
import "core:time"

NATIVE_PLUGIN_ABI_MAJOR :: u32(1)
NATIVE_PLUGIN_ABI_MINOR :: u32(0)
NATIVE_PLUGIN_MANIFEST_FILE :: "extension.json"
NATIVE_PLUGIN_EXTENSIONS_DIR :: "extensions"
NATIVE_PLUGIN_CACHE_DIR :: "native-plugin-cache"
NATIVE_PLUGIN_MANIFEST_MAX_BYTES :: u64(1024 * 1024)
NATIVE_PLUGIN_LIBRARY_MAX_BYTES :: u64(256 * 1024 * 1024)
NATIVE_PLUGIN_MARKETPLACE_INFO_FILE :: "marketplace-package.txt"
NATIVE_PLUGIN_USER_SETTINGS_FILE :: "native-plugin-settings.json"
NATIVE_PLUGIN_PROJECT_SETTINGS_DIR :: ".kinemium"
NATIVE_PLUGIN_PROJECT_SETTINGS_FILE :: "native-extensions.json"
NATIVE_PLUGIN_MAX_SETTINGS :: 64
NATIVE_PLUGIN_MAX_SETTING_OPTIONS :: 32

native_plugin_owned_error :: proc(message: string) -> string {
	return strings.clone(message)
}

Native_Plugin_Desc :: struct {
	size:      u32,
	abi_major: u32,
	abi_minor: u32,
	name:      cstring,
	start:     proc "c" (_: rawptr) -> bool,
	update:    proc "c" (_: f64),
	stop:      proc "c" (),
}

Native_Plugin_Entry :: proc "c" () -> ^Native_Plugin_Desc

Native_Plugin_Setting :: struct {
	key:             string,
	label:           string,
	description:     string,
	kind:            string,
	default_string:  string,
	default_number:  f64,
	default_boolean: bool,
	minimum:         f64,
	maximum:         f64,
	step:            f64,
	options:         [dynamic]string,
}

Native_Plugin_Manifest :: struct {
	id:              string,
	name:            string,
	version:         string,
	description:     string,
	author:          string,
	icon:            string,
	windows_library: string,
	macos_library:   string,
	linux_library:   string,
	linux_deepbind:  bool,
	execution:       string,
	capabilities:    [dynamic]string,
	classes:         [dynamic]string,
	languages:       [dynamic]Native_Plugin_Language,
	files:           [dynamic]Native_Plugin_File,
	settings:        [dynamic]Native_Plugin_Setting,
}

Native_Plugin :: struct {
	id:                   string,
	name:                 string,
	version:              string,
	description:          string,
	author:               string,
	abi_name:             string,
	archive_path:         string,
	library_path:         string,
	library_name:         string,
	library_is_temporary: bool,
	files_path:           string,
	execution:            string,
	capabilities:         [dynamic]string,
	classes:              [dynamic]string,
	languages:            [dynamic]Native_Plugin_Language,
	service_registry:     ^Registry,
	http_service:         ^HttpService,
	library:              dynlib.Library,
	desc:                 ^Native_Plugin_Desc,
	worker_process:       os.Process,
	worker_stdin:         ^os.File,
	worker_stdout:        ^os.File,
	worker_in_flight:     bool,
	worker_last_tick:     time.Tick,
	settings:             [dynamic]Native_Plugin_Setting,
	stopped:              bool,
}

NativePluginLoader_Class := classes.Class_Info {
	name   = "NativePluginLoader",
	parent = &Service_Class,
}

NativePluginLoader :: struct {
	using service:          Service,
	native_context:         rawptr,
	callback_active:        bool,
	active_plugin_id:       string,
	active_plugin_settings: []Native_Plugin_Setting,
	starting_languages:     []Native_Plugin_Language,
	starting_files_path:    string,
	plugins:                [dynamic]Native_Plugin,
	project_extensions:     [dynamic]Native_Project_Extension,
	keep_loaded:            bool,
	project_settings_error: string,
	safe_mode:              bool,
}

native_plugin_json_string :: proc(value: json.Value) -> string {
	#partial switch v in value {
	case json.String:
		return string(v)
	}
	return ""
}

native_plugin_json_number :: proc(value: json.Value) -> (f64, bool) {
	#partial switch v in value {
	case json.Integer:
		return f64(i64(v)), true
	case json.Float:
		return f64(v), true
	}
	return 0, false
}

native_plugin_has_capability :: proc(capabilities: []string, requested: string) -> bool {
	for capability in capabilities {
		if capability == requested {return true}
	}
	return false
}

native_plugin_safe_capability :: proc(capability: string) -> bool {
	if len(capability) == 0 || len(capability) > 64 {return false}
	for character in capability {
		if !((character >= 'a' && character <= 'z') ||
			   (character >= '0' && character <= '9') ||
			   character == '-' ||
			   character == '.' ||
			   character == '_') {
			return false
		}
	}
	return true
}

native_plugin_safe_setting_key :: proc(key: string) -> bool {
	if len(key) == 0 || len(key) > 64 {return false}
	for character in key {
		if !((character >= 'a' && character <= 'z') ||
			   (character >= 'A' && character <= 'Z') ||
			   (character >= '0' && character <= '9') ||
			   character == '_' ||
			   character == '-') {
			return false
		}
	}
	return true
}

native_plugin_setting_destroy :: proc(setting: ^Native_Plugin_Setting) {
	if setting == nil {return}
	delete(setting.key)
	delete(setting.label)
	delete(setting.description)
	delete(setting.kind)
	delete(setting.default_string)
	for option in setting.options {delete(option)}
	delete(setting.options)
	setting^ = {}
}

native_plugin_setting_clone :: proc(source: Native_Plugin_Setting) -> Native_Plugin_Setting {
	clone := Native_Plugin_Setting {
		key             = strings.clone(source.key),
		label           = strings.clone(source.label),
		description     = strings.clone(source.description),
		kind            = strings.clone(source.kind),
		default_string  = strings.clone(source.default_string),
		default_number  = source.default_number,
		default_boolean = source.default_boolean,
		minimum         = source.minimum,
		maximum         = source.maximum,
		step            = source.step,
	}
	for option in source.options {
		append(&clone.options, strings.clone(option))
	}
	return clone
}

native_plugin_manifest_destroy :: proc(manifest: ^Native_Plugin_Manifest) {
	if manifest == nil {return}
	delete(manifest.id)
	delete(manifest.name)
	delete(manifest.version)
	delete(manifest.description)
	delete(manifest.author)
	delete(manifest.icon)
	delete(manifest.windows_library)
	delete(manifest.macos_library)
	delete(manifest.linux_library)
	delete(manifest.execution)
	for capability in manifest.capabilities {delete(capability)}
	delete(manifest.capabilities)
	for class_name in manifest.classes {delete(class_name)}
	delete(manifest.classes)
	for language in manifest.languages {native_plugin_language_destroy(language)}
	delete(manifest.languages)
	native_plugin_files_destroy(&manifest.files)
	for &setting in manifest.settings {
		delete(setting.key)
		delete(setting.label)
		delete(setting.description)
		delete(setting.kind)
		delete(setting.default_string)
		for option in setting.options {delete(option)}
		delete(setting.options)
	}
	delete(manifest.settings)
	manifest^ = {}
}

native_plugin_safe_library_path :: proc(path, extension: string) -> bool {
	if path == "" ||
	   len(path) > 256 ||
	   strings.has_prefix(path, "/") ||
	   strings.has_prefix(path, "\\") ||
	   strings.contains(path, "\\") ||
	   strings.contains(path, ":") ||
	   strings.contains(path, "\x00") ||
	   strings.contains(path, "..") {
		return false
	}
	return strings.has_suffix(path, extension)
}

native_plugin_parse_manifest :: proc(data: []u8) -> (Native_Plugin_Manifest, bool, string) {
	if len(data) == 0 || len(data) > int(NATIVE_PLUGIN_MANIFEST_MAX_BYTES) {
		return {}, false, native_plugin_owned_error("extension.json is empty or exceeds the 1 MiB limit")
	}
	value, parse_err := json.parse_string(
		string(data),
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_err != nil {
		return {}, false, native_plugin_owned_error("extension.json contains invalid JSON")
	}
	defer json.destroy_value(value)

	object, is_object := value.(json.Object)
	if !is_object {
		return {}, false, native_plugin_owned_error("extension.json must contain a JSON object")
	}

	schema, schema_ok := object["schemaVersion"].(json.Integer)
	if !schema_ok || i64(schema) != 1 {
		return {}, false, native_plugin_owned_error("unsupported extension.json schemaVersion; expected 1")
	}
	if !strings.equal_fold(native_plugin_json_string(object["type"]), "native-plugin") {
		return {}, false, native_plugin_owned_error("extension.json type must be native-plugin")
	}

	id := native_plugin_json_string(object["id"])
	name := native_plugin_json_string(object["name"])
	version := native_plugin_json_string(object["version"])
	id_component, id_ok := packages_safe_component(id)
	version_component, version_ok := packages_safe_component(version)
	defer delete(id_component)
	defer delete(version_component)
	if !id_ok || !version_ok || name == "" || len(name) > 128 {
		return {}, false, native_plugin_owned_error("extension.json requires a safe id, name, and version")
	}

	libraries, has_libraries := object["libraries"].(json.Object)
	if !has_libraries {
		return {}, false, native_plugin_owned_error("extension.json must define a libraries object")
	}

	windows_library := native_plugin_json_string(libraries["windows"])
	macos_library := native_plugin_json_string(libraries["macos"])
	linux_library := native_plugin_json_string(libraries["linux"])
	if windows_library != "" && !native_plugin_safe_library_path(windows_library, ".dll") {
		return {}, false, native_plugin_owned_error("libraries.windows must be a safe relative .dll path")
	}
	if macos_library != "" && !native_plugin_safe_library_path(macos_library, ".dylib") {
		return {}, false, native_plugin_owned_error("libraries.macos must be a safe relative .dylib path")
	}
	if linux_library != "" && !native_plugin_safe_library_path(linux_library, ".so") {
		return {}, false, native_plugin_owned_error("libraries.linux must be a safe relative .so path")
	}

	linux_deepbind := false
	if deepbind_value, exists := object["linuxDeepBind"]; exists {
		deepbind_flag, is_boolean := deepbind_value.(json.Boolean)
		if !is_boolean {
			return {}, false, native_plugin_owned_error("linuxDeepBind must be true or false")
		}
		linux_deepbind = bool(deepbind_flag)
	}

	manifest := Native_Plugin_Manifest {
		id              = strings.clone(id),
		name            = strings.clone(name),
		version         = strings.clone(version),
		description     = strings.clone(native_plugin_json_string(object["description"])),
		author          = strings.clone(native_plugin_json_string(object["author"])),
		icon            = strings.clone(native_plugin_json_string(object["icon"])),
		windows_library = strings.clone(windows_library),
		macos_library   = strings.clone(macos_library),
		linux_library   = strings.clone(linux_library),
		linux_deepbind  = linux_deepbind,
		execution       = strings.clone(native_plugin_json_string(object["execution"])),
	}

	if manifest.execution == "" {
		manifest.execution = strings.clone("worker")
	} else if manifest.execution != "worker" && manifest.execution != "trusted-in-process" {
		native_plugin_manifest_destroy(&manifest)
		return {}, false, native_plugin_owned_error("execution must be worker or trusted-in-process")
	}
	if manifest.linux_deepbind && manifest.execution != "trusted-in-process" {
		native_plugin_manifest_destroy(&manifest)
		return {}, false, native_plugin_owned_error("linuxDeepBind is only valid for trusted-in-process extensions")
	}

	if capabilities, ok := object["capabilities"].(json.Array); ok {
		if len(capabilities) > 64 {
			native_plugin_manifest_destroy(&manifest)
			return {}, false, native_plugin_owned_error("capabilities may contain at most 64 entries")
		}
		for capability_value in capabilities {
			capability := native_plugin_json_string(capability_value)
			if !native_plugin_safe_capability(capability) {
				native_plugin_manifest_destroy(&manifest)
				return {}, false, native_plugin_owned_error("capabilities must be lowercase service identifiers")
			}
			if !native_plugin_has_capability(manifest.capabilities[:], capability) {
				append(&manifest.capabilities, strings.clone(capability))
			}
		}
	}
	if manifest.icon != "" &&
	   (len(manifest.icon) > 2048 ||
			   !(strings.has_prefix(manifest.icon, "https://") ||
					   strings.has_prefix(manifest.icon, "http://") ||
					   strings.has_prefix(manifest.icon, "builtin://"))) {
		native_plugin_manifest_destroy(&manifest)
		return {}, false, native_plugin_owned_error("icon must be an HTTP(S) or builtin:// URL no longer than 2048 bytes")
	}
	if class_values, ok := object["classes"].(json.Array); ok {
		for class_value in class_values {
			class_name := native_plugin_json_string(class_value)
			if class_name == "" || len(class_name) > 128 || len(manifest.classes) >= 128 {
				continue
			}
			duplicate := false
			for existing in manifest.classes {
				if existing == class_name {duplicate = true; break}
			}
			if !duplicate {append(&manifest.classes, strings.clone(class_name))}
		}
	}
	if language_values, languages_present := object["languages"]; languages_present {
		values, is_array := language_values.(json.Array)
		problem := ""
		if !is_array || len(values) > 16 {
			problem = "languages must be an array of at most 16 entries"
		} else if len(values) > 0 && manifest.execution != "trusted-in-process" {
			problem = "languages need execution to be trusted-in-process"
		} else {
			for language_value in values {
				language: Native_Plugin_Language
				language, problem = native_plugin_parse_language(language_value)
				if problem != "" {break}
				append(&manifest.languages, language)
			}
		}
		if problem != "" {
			native_plugin_manifest_destroy(&manifest)
			return {}, false, native_plugin_owned_error(problem)
		}
	}
	for files_key in ([2]string{"files", "editorFiles"}) {
		files_value, files_present := object[files_key]
		if !files_present {continue}
		problem := native_plugin_parse_files(
			files_value,
			&manifest.files,
			files_key == "editorFiles",
		)
		if problem == "" && len(manifest.files) > 0 && manifest.execution != "trusted-in-process" {
			problem = "files need execution to be trusted-in-process"
		}
		if problem != "" {
			native_plugin_manifest_destroy(&manifest)
			return {}, false, native_plugin_owned_error(problem)
		}
	}
	if setting_values, settings_present := object["settings"].(json.Array); settings_present {
		if len(setting_values) > NATIVE_PLUGIN_MAX_SETTINGS {
			native_plugin_manifest_destroy(&manifest)
			return {}, false, native_plugin_owned_error("settings may contain at most 64 entries")
		}
		for setting_value in setting_values {
			setting_object, setting_is_object := setting_value.(json.Object)
			if !setting_is_object {
				native_plugin_manifest_destroy(&manifest)
				return {}, false, native_plugin_owned_error("every settings entry must be an object")
			}
			key := native_plugin_json_string(setting_object["key"])
			label := native_plugin_json_string(setting_object["label"])
			if label == "" {label = native_plugin_json_string(setting_object["name"])}
			kind := native_plugin_json_string(setting_object["type"])
			if !native_plugin_safe_setting_key(key) || label == "" || len(label) > 128 {
				native_plugin_manifest_destroy(&manifest)
				return {}, false, native_plugin_owned_error("settings entries require a safe key and a label no longer than 128 bytes")
			}
			for existing in manifest.settings {
				if existing.key == key {
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("setting keys must be unique within an extension")
				}
			}
			if kind == "enum" {kind = "select"}
			if kind != "boolean" && kind != "number" && kind != "string" && kind != "select" {
				native_plugin_manifest_destroy(&manifest)
				return {}, false, native_plugin_owned_error("setting type must be boolean, number, string, or select")
			}
			setting := Native_Plugin_Setting {
				key         = strings.clone(key),
				label       = strings.clone(label),
				description = strings.clone(
					native_plugin_json_string(setting_object["description"]),
				),
				kind        = strings.clone(kind),
				minimum     = -1000000,
				maximum     = 1000000,
				step        = 1,
			}
			if len(setting.description) > 512 {
				native_plugin_setting_destroy(&setting)
				native_plugin_manifest_destroy(&manifest)
				return {}, false, native_plugin_owned_error("setting descriptions cannot exceed 512 bytes")
			}
			switch kind {
			case "boolean":
				setting.default_boolean = false
				if default_value, exists := setting_object["default"]; exists {
					if boolean_value, is_boolean := default_value.(json.Boolean); is_boolean {
						setting.default_boolean = bool(boolean_value)
					} else {
						native_plugin_setting_destroy(&setting)
						native_plugin_manifest_destroy(&manifest)
						return {}, false, native_plugin_owned_error("boolean setting defaults must be true or false")
					}
				}
			case "number":
				setting.default_number = 0
				if minimum, valid := native_plugin_json_number(setting_object["min"]);
				   valid {setting.minimum = minimum}
				if maximum, valid := native_plugin_json_number(setting_object["max"]);
				   valid {setting.maximum = maximum}
				if step, valid := native_plugin_json_number(setting_object["step"]);
				   valid {setting.step = step}
				if setting.minimum > setting.maximum || setting.step <= 0 {
					native_plugin_setting_destroy(&setting)
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("number setting min/max/step values are invalid")
				}
				if default_value, exists := setting_object["default"]; exists {
					default_number, valid := native_plugin_json_number(default_value)
					if !valid ||
					   default_number < setting.minimum ||
					   default_number > setting.maximum {
						native_plugin_setting_destroy(&setting)
						native_plugin_manifest_destroy(&manifest)
						return {}, false, native_plugin_owned_error("number setting default must be within its min/max bounds")
					}
					step_index := (default_number - setting.minimum) / setting.step
					nearest_step := f64(i64(step_index + 0.5))
					step_error := step_index - nearest_step
					if step_error < 0 {step_error = -step_error}
					if step_error > 0.000001 {
						native_plugin_setting_destroy(&setting)
						native_plugin_manifest_destroy(&manifest)
						return {}, false, native_plugin_owned_error("number setting default must align with its declared step")
					}
					setting.default_number = default_number
				} else {
					if setting.default_number <
					   setting.minimum {setting.default_number = setting.minimum}
					if setting.default_number >
					   setting.maximum {setting.default_number = setting.maximum}
				}
			case "string":
				setting.default_string = strings.clone(
					native_plugin_json_string(setting_object["default"]),
				)
				if len(setting.default_string) > 4096 {
					native_plugin_setting_destroy(&setting)
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("string setting defaults cannot exceed 4096 bytes")
				}
			case "select":
				options, has_options := setting_object["options"].(json.Array)
				if !has_options ||
				   len(options) == 0 ||
				   len(options) > NATIVE_PLUGIN_MAX_SETTING_OPTIONS {
					native_plugin_setting_destroy(&setting)
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("select settings require 1 to 32 options")
				}
				for option_value in options {
					option := native_plugin_json_string(option_value)
					if option == "" || len(option) > 128 {
						native_plugin_setting_destroy(&setting)
						native_plugin_manifest_destroy(&manifest)
						return {}, false, native_plugin_owned_error("select setting options must be non-empty strings up to 128 bytes")
					}
					duplicate := false
					for existing in setting.options {if existing == option {duplicate = true; break}}
					if !duplicate {append(&setting.options, strings.clone(option))}
				}
				if len(setting.options) == 0 {
					native_plugin_setting_destroy(&setting)
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("select settings contain no valid options")
				}
				default_value := native_plugin_json_string(setting_object["default"])
				if default_value == "" {default_value = setting.options[0]}
				valid_default := false
				for option in setting.options {if option == default_value {valid_default = true; break}}
				if !valid_default {
					native_plugin_setting_destroy(&setting)
					native_plugin_manifest_destroy(&manifest)
					return {}, false, native_plugin_owned_error("select setting default must be one of its declared options")
				}
				setting.default_string = strings.clone(default_value)
			}
			append(&manifest.settings, setting)
		}
	}
	if len(manifest.settings) > 0 &&
	   !native_plugin_has_capability(manifest.capabilities[:], "settings") {
		if len(manifest.capabilities) >= 64 {
			native_plugin_manifest_destroy(&manifest)
			return {}, false, native_plugin_owned_error("settings capability would exceed the 64-capability limit")
		}
		append(&manifest.capabilities, strings.clone("settings"))
	}
	return manifest, true, ""
}

native_plugin_current_platform :: proc() -> string {
	when #config(KINE_ANDROID, false) {
		return "android"
	}
	when ODIN_OS == .Windows {
		return "windows"
	}
	when ODIN_OS == .Darwin {
		return "macos"
	}
	when ODIN_OS == .Linux {
		return "linux"
	}
	return "unsupported"
}

native_plugin_platform_library :: proc(manifest: Native_Plugin_Manifest) -> string {
	switch native_plugin_current_platform() {
	case "windows":
		return manifest.windows_library
	case "macos":
		return manifest.macos_library
	case "linux":
		return manifest.linux_library
	}
	return ""
}

native_plugin_embedded_library_name_valid :: proc(name: string) -> bool {
	extension := ".so"
	platform := native_plugin_current_platform()
	if platform == "windows" {
		extension = ".dll"
	} else if platform == "macos" {
		extension = ".dylib"
	} else if platform != "linux" {
		return false
	}
	return(
		native_plugin_safe_library_path(name, extension) &&
		!strings.contains(name, "/") &&
		!strings.contains(name, "\\") &&
		!strings.contains(name, "..") &&
		len(name) <= PAYLOAD_MAX_NATIVE_EXTENSION_NAME_BYTES \
	)
}

native_plugin_extensions_directory :: proc() -> (string, bool) {
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, join_err := filepath.join(
		[]string{data_dir, "Kinemium", NATIVE_PLUGIN_EXTENSIONS_DIR},
		context.allocator,
	)
	if join_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	return root, true
}

native_plugin_cache_directory :: proc() -> (string, bool) {
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, join_err := filepath.join(
		[]string{data_dir, "Kinemium", NATIVE_PLUGIN_CACHE_DIR},
		context.allocator,
	)
	if join_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	return root, true
}

NativePluginLoader_Extensions_Directory :: proc() -> (string, bool) {
	return native_plugin_extensions_directory()
}

// Marketplace downloads are installed as an extracted extension directory
// plus a retained ZIP archive for compatibility with the native loader.
// This stages files for user review only; it never loads or executes native code.
NativePluginLoader_Install_Archive :: proc(archive_path: string) -> (bool, string) {
	manifest, valid, manifest_error := native_plugin_archive_manifest(archive_path)
	if !valid {return false, manifest_error}
	defer native_plugin_manifest_destroy(&manifest)

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false, native_plugin_owned_error("could not create the native extensions directory")}
	defer delete(root)

	directory_name := manifest.id
	staging_name := fmt.aprintf("%s.installing", manifest.id, allocator = context.allocator)
	backup_name := fmt.aprintf("%s.previous", manifest.id, allocator = context.allocator)
	archive_name := fmt.aprintf("%s.zip", manifest.id, allocator = context.allocator)
	staging_archive_name := fmt.aprintf(
		"%s.zip.installing",
		manifest.id,
		allocator = context.allocator,
	)
	backup_archive_name := fmt.aprintf(
		"%s.zip.previous",
		manifest.id,
		allocator = context.allocator,
	)
	defer delete(staging_name)
	defer delete(backup_name)
	defer delete(archive_name)
	defer delete(staging_archive_name)
	defer delete(backup_archive_name)

	destination_dir, destination_dir_err := filepath.join(
		[]string{root, directory_name},
		context.allocator,
	)
	if destination_dir_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin directory path")}
	defer delete(destination_dir)
	staging_dir, staging_dir_err := filepath.join([]string{root, staging_name}, context.allocator)
	if staging_dir_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin staging directory")}
	defer delete(staging_dir)
	backup_dir, backup_dir_err := filepath.join([]string{root, backup_name}, context.allocator)
	if backup_dir_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin backup directory")}
	defer delete(backup_dir)

	destination_archive, destination_archive_err := filepath.join(
		[]string{root, archive_name},
		context.allocator,
	)
	if destination_archive_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin archive path")}
	defer delete(destination_archive)
	staging_archive, staging_archive_err := filepath.join(
		[]string{root, staging_archive_name},
		context.allocator,
	)
	if staging_archive_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin archive staging path")}
	defer delete(staging_archive)
	backup_archive, backup_archive_err := filepath.join(
		[]string{root, backup_archive_name},
		context.allocator,
	)
	if backup_archive_err !=
	   nil {return false, native_plugin_owned_error("could not construct native plugin archive backup path")}
	defer delete(backup_archive)

	// Extract into a fresh sibling directory first. Zip_Extract_All validates
	// every entry path and enforces per-file and total decompression limits.
	if os.exists(staging_dir) {_ = os.remove_all(staging_dir)}
	if os.exists(staging_archive) {_ = os.remove(staging_archive)}
	if os.exists(backup_dir) {_ = os.remove_all(backup_dir)}
	if os.exists(backup_archive) {_ = os.remove(backup_archive)}

	archive, archive_opened := kineffi.Zip_Open(archive_path)
	if !archive_opened {
		return false, native_plugin_owned_error("could not open downloaded native plugin archive")
	}
	extracted := kineffi.Zip_Extract_All(archive, staging_dir, false)
	_ = kineffi.Zip_Close(archive)
	if !extracted {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error(
			"native plugin archive contains invalid paths or could not be extracted",
		)
	}

	staged_manifest, staged_manifest_ok := filepath.join(
		[]string{staging_dir, NATIVE_PLUGIN_MANIFEST_FILE},
		context.allocator,
	)
	if staged_manifest_ok != nil {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error(
			"could not verify extracted native plugin manifest path",
		)
	}
	defer delete(staged_manifest)
	if !os.is_file(staged_manifest) {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error(
			"extracted native plugin is missing extension.json",
		)
	}

	for reserved in ([]string{NATIVE_PLUGIN_MARKETPLACE_INFO_FILE, NATIVE_PLUGIN_FILES_LINK}) {
		path := fmt.tprintf("%s/%s", staging_dir, reserved)
		if !os.exists(path) {continue}
		if os.remove(path) != nil {_ = os.remove_all(path)}
	}

	data, read_err := os.read_entire_file(archive_path, context.allocator)
	if read_err != nil {
		_ = os.remove_all(staging_dir)
		return false, native_plugin_owned_error("could not read downloaded native plugin archive")
	}
	defer delete(data)
	if err := os.write_entire_file(staging_archive, data); err != nil {
		_ = os.remove_all(staging_dir)
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not stage native plugin archive: %v", err)
	}

	// Back up any previous install so a failed update can restore it.
	backed_up_dir := false
	backed_up_archive := false
	if os.exists(destination_dir) {
		if err := os.rename(destination_dir, backup_dir); err != nil {
			_ = os.remove_all(staging_dir)
			_ = os.remove(staging_archive)
			return false, fmt.aprintf(
				"could not back up the existing native plugin directory: %v",
				err,
			)
		}
		backed_up_dir = true
	}
	if os.exists(destination_archive) {
		if err := os.rename(destination_archive, backup_archive); err != nil {
			if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
			_ = os.remove_all(staging_dir)
			_ = os.remove(staging_archive)
			return false, fmt.aprintf(
				"could not back up the existing native plugin archive: %v",
				err,
			)
		}
		backed_up_archive = true
	}

	if err := os.rename(staging_dir, destination_dir); err != nil {
		if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
		if backed_up_archive {_ = os.rename(backup_archive, destination_archive)}
		_ = os.remove_all(staging_dir)
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not install native plugin directory: %v", err)
	}
	if err := os.rename(staging_archive, destination_archive); err != nil {
		_ = os.remove_all(destination_dir)
		if backed_up_dir {_ = os.rename(backup_dir, destination_dir)}
		if backed_up_archive {_ = os.rename(backup_archive, destination_archive)}
		_ = os.remove(staging_archive)
		return false, fmt.aprintf("could not install native plugin archive: %v", err)
	}

	if backed_up_dir {_ = os.remove_all(backup_dir)}
	if backed_up_archive {_ = os.remove(backup_archive)}
	return true, ""
}

// Keep Marketplace identity separate from extension.json because package names
// and native extension manifest names/IDs do not have to match.
NativePluginLoader_Set_Marketplace_Package :: proc(id, namespace, name, version: string) -> bool {
	id_component, id_ok := packages_safe_component(id)
	namespace_component, namespace_ok := packages_safe_component(namespace)
	name_component, name_ok := packages_safe_component(name)
	version_component, version_ok := packages_safe_component(version)
	defer delete(id_component)
	defer delete(namespace_component)
	defer delete(name_component)
	defer delete(version_component)
	if !id_ok || !namespace_ok || !name_ok || !version_ok {return false}

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false}
	defer delete(root)
	extension_dir, directory_err := filepath.join([]string{root, id_component}, context.allocator)
	if directory_err != nil {return false}
	defer delete(extension_dir)
	if !os.is_directory(extension_dir) {return false}

	info_path, info_err := filepath.join(
		[]string{extension_dir, NATIVE_PLUGIN_MARKETPLACE_INFO_FILE},
		context.allocator,
	)
	if info_err != nil {return false}
	defer delete(info_path)
	package_reference := fmt.aprintf(
		"%s/%s@%s",
		namespace_component,
		name_component,
		version_component,
		allocator = context.allocator,
	)
	defer delete(package_reference)
	return os.write_entire_file_from_string(info_path, package_reference) == nil
}

native_plugin_archive_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	archive, opened := kineffi.Zip_Open(path)
	if !opened {
		return {}, false, native_plugin_owned_error("could not open extension ZIP archive")
	}
	defer kineffi.Zip_Close(archive)
	data, read_ok := kineffi.Zip_Read_Limited(
		archive,
		NATIVE_PLUGIN_MANIFEST_FILE,
		NATIVE_PLUGIN_MANIFEST_MAX_BYTES,
	)
	if !read_ok {
		return {}, false, native_plugin_owned_error("ZIP archive is missing extension.json or it exceeds the size limit")
	}
	defer delete(data)
	return native_plugin_parse_manifest(data)
}

native_plugin_directory_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	if path == "" || !os.is_directory(path) {
		return {}, false, native_plugin_owned_error("native plugin package directory does not exist")
	}
	manifest_path, join_err := filepath.join(
		[]string{path, NATIVE_PLUGIN_MANIFEST_FILE},
		context.allocator,
	)
	if join_err != nil {
		return {}, false, native_plugin_owned_error("could not construct native plugin manifest path")
	}
	defer delete(manifest_path)
	data, read_err := os.read_entire_file(manifest_path, context.allocator)
	if read_err != nil {
		return {}, false, native_plugin_owned_error("native plugin package directory is missing extension.json")
	}
	defer delete(data)
	return native_plugin_parse_manifest(data)
}

native_plugin_package_manifest :: proc(path: string) -> (Native_Plugin_Manifest, bool, string) {
	if os.is_directory(path) {
		return native_plugin_directory_manifest(path)
	}
	return native_plugin_archive_manifest(path)
}

native_plugin_extract_archive :: proc(
	archive_path, destination: string,
	files: ^[dynamic]Native_Plugin_File = nil,
) -> bool {
	if archive_path == "" || destination == "" || os.exists(destination) {return false}
	archive, opened := kineffi.Zip_Open(archive_path)
	if !opened {return false}
	extracted := kineffi.Zip_Extract_All(
		archive,
		destination,
		false,
		files != nil ? native_plugin_files_skip : nil,
		files,
	)
	_ = kineffi.Zip_Close(archive)
	return extracted
}

native_plugin_archive_warning :: proc(path: string, manifest: Native_Plugin_Manifest) -> string {
	platform := native_plugin_current_platform()
	if platform == "unsupported" || platform == "android" {
		return fmt.aprintf("Native plugins are not supported on this platform (%s)", platform)
	}
	library_relative_path := native_plugin_platform_library(manifest)
	if library_relative_path == "" {
		return fmt.aprintf("extension.json does not declare a %s native library", platform)
	}
	if os.is_directory(path) {
		library_path, join_err := filepath.join(
			[]string{path, library_relative_path},
			context.temp_allocator,
		)
		if join_err != nil || !os.is_file(library_path) {
			return fmt.aprintf(
				"native plugin package directory is missing its %s library: %s",
				platform,
				library_relative_path,
			)
		}
		return ""
	}
	archive, opened := kineffi.Zip_Open(path)
	if !opened {
		return native_plugin_owned_error("could not open extension ZIP archive")
	}
	defer kineffi.Zip_Close(archive)
	if !kineffi.Zip_Has_File(archive, library_relative_path) {
		return fmt.aprintf(
			"ZIP archive is missing its %s library: %s",
			platform,
			library_relative_path,
		)
	}
	return ""
}

native_plugin_loader_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(NativePluginLoader)
	service.service = Service_Init(&NativePluginLoader_Class, "NativePluginLoader", data_model)
	if service.data_model != nil && service.data_model.registry != nil {
		service.native_context = service.data_model.registry.native_context
	}
	return &service.object
}

native_plugin_loader_find :: proc(service: ^NativePluginLoader, name_or_id: string) -> int {
	if service == nil {return -1}
	for plugin, index in service.plugins {
		if plugin.name == name_or_id ||
		   plugin.id == name_or_id ||
		   plugin.abi_name == name_or_id {return index}
	}
	return -1
}

native_plugin_loader_error :: proc(L: ^vm.State, message: string) -> (i32, bool) {
	vm.PushBoolean(L, false)
	vm.PushString(L, message)
	return 2, true
}

native_plugin_loader_resolve_archive :: proc(input: string) -> (string, bool, string) {
	if input == "" || len(input) > 4096 {
		return "", false, native_plugin_owned_error(
			"plugin id or package path is empty or too long",
		)
	}
	if os.is_directory(input) {
		return strings.clone(input), true, ""
	}
	if strings.has_suffix(input, ".zip") {
		if !os.is_file(input) {
			return "", false, native_plugin_owned_error("native plugin ZIP archive does not exist")
		}
		return strings.clone(input), true, ""
	}
	return native_plugin_resolve_installed(input)
}

native_plugin_resolve_installed :: proc(input: string) -> (string, bool, string) {
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {
		return "", false, native_plugin_owned_error(
			"could not create the native extensions directory",
		)
	}
	defer delete(root)
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {
		return "", false, native_plugin_owned_error(
			"could not read the native extensions directory",
		)
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Prefer an unpacked package over its retained Marketplace ZIP.
	for entry in entries {
		if !os.is_directory(entry.fullpath) {continue}
		manifest, ok, manifest_error := native_plugin_directory_manifest(entry.fullpath)
		if !ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		matches := manifest.id == input
		native_plugin_manifest_destroy(&manifest)
		if matches {return strings.clone(entry.fullpath), true, ""}
	}
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, ok, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		matches := manifest.id == input
		native_plugin_manifest_destroy(&manifest)
		if matches {return strings.clone(entry.fullpath), true, ""}
	}
	return "", false, fmt.aprintf("no installed native plugin with id %q was found", input)
}

native_plugin_user_settings_path :: proc() -> (string, bool) {
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, root_err := filepath.join([]string{data_dir, "Kinemium"}, context.allocator)
	if root_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	path, path_err := filepath.join(
		[]string{root, NATIVE_PLUGIN_USER_SETTINGS_FILE},
		context.allocator,
	)
	delete(root)
	return path, path_err == nil
}

native_plugin_setting_push_default :: proc(L: ^vm.State, setting: Native_Plugin_Setting) {
	switch setting.kind {
	case "boolean":
		vm.PushBoolean(L, setting.default_boolean)
	case "number":
		vm.PushNumber(L, setting.default_number)
	case "string", "select":
		vm.PushString(L, setting.default_string)
	}
}

native_plugin_setting_push_current :: proc(
	L: ^vm.State,
	plugin_id: string,
	setting: Native_Plugin_Setting,
) {
	path, path_ok := native_plugin_user_settings_path()
	if !path_ok {
		native_plugin_setting_push_default(L, setting)
		return
	}
	defer delete(path)
	if !os.is_file(path) {
		native_plugin_setting_push_default(L, setting)
		return
	}
	data, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {
		native_plugin_setting_push_default(L, setting)
		return
	}
	defer delete(data)
	value, parse_err := json.parse_string(
		string(data),
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_err != nil {
		native_plugin_setting_push_default(L, setting)
		return
	}
	defer json.destroy_value(value)
	root, is_root := value.(json.Object)
	if !is_root {
		native_plugin_setting_push_default(L, setting)
		return
	}
	plugin_values, has_plugin_values := root[plugin_id].(json.Object)
	if !has_plugin_values {
		native_plugin_setting_push_default(L, setting)
		return
	}
	stored, exists := plugin_values[setting.key]
	if !exists {
		native_plugin_setting_push_default(L, setting)
		return
	}
	valid := false
	switch setting.kind {
	case "boolean":
		if boolean_value, ok := stored.(json.Boolean); ok {
			vm.PushBoolean(L, bool(boolean_value))
			valid = true
		}
	case "number":
		if number_value, ok := native_plugin_json_number(stored);
		   ok && number_value >= setting.minimum && number_value <= setting.maximum {
			vm.PushNumber(L, number_value)
			valid = true
		}
	case "string":
		if string_value, ok := stored.(json.String); ok && len(string(string_value)) <= 4096 {
			vm.PushString(L, string(string_value))
			valid = true
		}
	case "select":
		if string_value, ok := stored.(json.String); ok {
			for option in setting.options {
				if option == string(string_value) {
					vm.PushString(L, string(string_value))
					valid = true
					break
				}
			}
		}
	}
	if !valid {native_plugin_setting_push_default(L, setting)}
}

native_plugin_setting_json_text :: proc(
	plugin_id: string,
	setting: Native_Plugin_Setting,
) -> (
	string,
	bool,
) {
	value: json.Value
	switch setting.kind {
	case "boolean":
		value = json.Boolean(setting.default_boolean)
	case "number":
		value = json.Float(setting.default_number)
	case "string", "select":
		value = json.String(setting.default_string)
	case:
		return "", false
	}

	path, path_ok := native_plugin_user_settings_path()
	if !path_ok {return "", false}
	defer delete(path)
	if os.is_file(path) {
		data, read_err := os.read_entire_file(path, context.allocator)
		if read_err != nil {return "", false}
		defer delete(data)
		stored_root, parse_err := json.parse_string(
			string(data),
			parse_integers = true,
			allocator = context.allocator,
		)
		if parse_err == nil {
			defer json.destroy_value(stored_root)
			if root, root_ok := stored_root.(json.Object); root_ok {
				if plugin_values, plugin_ok := root[plugin_id].(json.Object); plugin_ok {
					if stored, exists := plugin_values[setting.key]; exists {
						valid := false
						switch setting.kind {
						case "boolean":
							if _, ok := stored.(json.Boolean); ok {valid = true}
						case "number":
							if number, ok := native_plugin_json_number(stored);
							   ok && number >= setting.minimum && number <= setting.maximum {
								valid = true
							}
						case "string":
							if text, ok := stored.(json.String); ok && len(string(text)) <= 4096 {
								valid = true
							}
						case "select":
							if text, ok := stored.(json.String); ok {
								for option in setting.options {
									if option == string(text) {valid = true; break}
								}
							}
						}
						if valid {value = stored}
					}
				}
			}
		}
	}

	encoded, marshal_err := json.marshal(value, {spec = .JSON}, context.allocator)
	if marshal_err != nil {return "", false}
	defer delete(encoded)
	return strings.clone(string(encoded)), true
}

native_plugin_settings_write_value :: proc(plugin_id, key: string, value: json.Value) -> bool {
	path, path_ok := native_plugin_user_settings_path()
	if !path_ok {return false}
	defer delete(path)

	root: json.Object
	parsed: json.Value
	parsed_ok := false
	if os.is_file(path) {
		data, read_err := os.read_entire_file(path, context.allocator)
		if read_err != nil {return false}
		defer delete(data)
		candidate, parse_err := json.parse_string(
			string(data),
			parse_integers = true,
			allocator = context.allocator,
		)
		if parse_err == nil {
			parsed = candidate
			if object, is_object := parsed.(json.Object); is_object {
				root = object
				parsed_ok = true
			} else {
				json.destroy_value(parsed)
			}
		}
	}
	defer if parsed_ok {json.destroy_value(parsed)}
	if !parsed_ok {root = make(json.Object, context.temp_allocator)}

	plugin_values: json.Object
	if existing, ok := root[plugin_id].(json.Object); ok {
		plugin_values = existing
	} else {
		plugin_values = make(json.Object, context.temp_allocator)
	}
	plugin_values[key] = value
	root[plugin_id] = plugin_values
	encoded, marshal_err := json.marshal(json.Value(root), {spec = .JSON}, context.temp_allocator)
	if marshal_err != nil {return false}
	return os.write_entire_file(path, encoded) == nil
}

native_plugin_setting_store_from_lua :: proc(
	L: ^vm.State,
	plugin_id: string,
	setting: Native_Plugin_Setting,
	value_index: int,
) -> (
	bool,
	string,
) {
	value: json.Value
	switch setting.kind {
	case "boolean":
		if !vm.IsBoolean(L, value_index) {
			return false, native_plugin_owned_error("setting value must be a boolean")
		}
		value = json.Boolean(vm.ArgBoolean(L, value_index))
	case "number":
		if !vm.IsNumber(L, value_index) {
			return false, native_plugin_owned_error("setting value must be a number")
		}
		number := vm.ArgNumber(L, value_index)
		if number < setting.minimum || number > setting.maximum {
			return false, fmt.aprintf(
				"setting value must be between %v and %v",
				setting.minimum,
				setting.maximum,
			)
		}
		step_index := (number - setting.minimum) / setting.step
		nearest_step := f64(i64(step_index + 0.5))
		step_error := step_index - nearest_step
		if step_error < 0 {step_error = -step_error}
		if step_error > 0.000001 {
			return false, fmt.aprintf("setting value must use increments of %v", setting.step)
		}
		value = json.Float(number)
	case "string":
		if !vm.IsString(L, value_index) {
			return false, native_plugin_owned_error("setting value must be a string")
		}
		string_value := vm.ArgString(L, value_index)
		if len(string_value) >
		   4096 {return false, native_plugin_owned_error("setting string cannot exceed 4096 bytes")}
		value = json.String(string_value)
	case "select":
		if !vm.IsString(L, value_index) {
			return false, native_plugin_owned_error(
				"setting value must be one of the declared options",
			)
		}
		string_value := vm.ArgString(L, value_index)
		matched := false
		for option in setting.options {if option == string_value {matched = true; break}}
		if !matched {return false, native_plugin_owned_error("setting value is not one of the declared options")}
		value = json.String(string_value)
	}
	if !native_plugin_settings_write_value(plugin_id, setting.key, value) {
		return false, native_plugin_owned_error("could not persist native plugin setting")
	}
	return true, ""
}

native_plugin_setting_store_from_json :: proc(
	plugin_id: string,
	setting: Native_Plugin_Setting,
	json_text: string,
) -> (
	bool,
	string,
) {
	if len(json_text) == 0 || len(json_text) > 8192 {
		return false, native_plugin_owned_error("setting JSON must contain 1 to 8192 bytes")
	}
	value, parse_err := json.parse_string(
		json_text,
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_err != nil {
		return false, native_plugin_owned_error("setting value must be valid JSON")
	}
	defer json.destroy_value(value)

	switch setting.kind {
	case "boolean":
		if _, ok := value.(json.Boolean); !ok {
			return false, native_plugin_owned_error("setting value must be a JSON boolean")
		}
	case "number":
		number, ok := native_plugin_json_number(value)
		if !ok || number < setting.minimum || number > setting.maximum {
			return false, native_plugin_owned_error("setting number is outside the declared range")
		}
		step_index := (number - setting.minimum) / setting.step
		nearest_step := f64(i64(step_index + 0.5))
		step_error := step_index - nearest_step
		if step_error < 0 {step_error = -step_error}
		if step_error > 0.000001 {
			return false, native_plugin_owned_error(
				"setting number does not match the declared step",
			)
		}
	case "string":
		text, ok := value.(json.String)
		if !ok || len(string(text)) > 4096 {
			return false, native_plugin_owned_error(
				"setting value must be a string no longer than 4096 bytes",
			)
		}
	case "select":
		text, ok := value.(json.String)
		if !ok {
			return false, native_plugin_owned_error(
				"setting value must be one of the declared options",
			)
		}
		matched := false
		for option in setting.options {
			if option == string(text) {matched = true; break}
		}
		if !matched {
			return false, native_plugin_owned_error(
				"setting value is not one of the declared options",
			)
		}
	case:
		return false, native_plugin_owned_error("unsupported declared setting type")
	}
	if !native_plugin_settings_write_value(plugin_id, setting.key, value) {
		return false, native_plugin_owned_error("could not persist native plugin setting")
	}
	return true, ""
}

NativePlugin_Get_Setting_JSON :: proc(
	service: ^NativePluginLoader,
	plugin_id, key: string,
) -> (
	string,
	bool,
) {
	if service == nil || plugin_id == "" || key == "" {return "", false}
	if service.active_plugin_id != plugin_id {return "", false}
	for setting in service.active_plugin_settings {
		if setting.key == key {
			return native_plugin_setting_json_text(plugin_id, setting)
		}
	}
	return "", false
}

NativePlugin_Set_Setting_JSON :: proc(
	service: ^NativePluginLoader,
	plugin_id, key, json_text: string,
) -> bool {
	if service == nil || plugin_id == "" || key == "" {return false}
	if service.active_plugin_id != plugin_id {return false}
	for setting in service.active_plugin_settings {
		if setting.key == key {
			stored, error := native_plugin_setting_store_from_json(plugin_id, setting, json_text)
			defer delete(error)
			return stored
		}
	}
	return false
}

native_plugin_project_settings_path :: proc(
	project_path: string,
	create_directory: bool,
) -> (
	string,
	bool,
) {
	if project_path == "" || !os.is_directory(project_path) {return "", false}
	settings_dir, dir_err := filepath.join(
		[]string{project_path, NATIVE_PLUGIN_PROJECT_SETTINGS_DIR},
		context.allocator,
	)
	if dir_err != nil {return "", false}
	if create_directory && !os.is_directory(settings_dir) {
		if err := fsutil.Make_Directory_All(settings_dir);
		   err != nil && !os.is_directory(settings_dir) {
			delete(settings_dir)
			return "", false
		}
	}
	if !os.is_directory(settings_dir) {
		delete(settings_dir)
		return "", false
	}
	path, path_err := filepath.join(
		[]string{settings_dir, NATIVE_PLUGIN_PROJECT_SETTINGS_FILE},
		context.allocator,
	)
	delete(settings_dir)
	return path, path_err == nil
}

native_plugin_project_enabled_ids :: proc(
	project_path: string,
) -> (
	ids: [dynamic]string,
	ok: bool,
) {
	if project_path == "" {return ids, true}
	path, path_ok := native_plugin_project_settings_path(project_path, false)
	if !path_ok {
		// A project without a .kinemium settings directory has no opt-in extensions.
		return ids, true
	}
	defer delete(path)
	if !os.is_file(path) {return ids, true}
	data, read_err := os.read_entire_file(path, context.allocator)
	if read_err != nil {return ids, false}
	defer delete(data)
	value, parse_err := json.parse_string(
		string(data),
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_err != nil {return ids, false}
	defer json.destroy_value(value)
	object, is_object := value.(json.Object)
	if !is_object {return ids, false}
	schema, schema_ok := object["schemaVersion"].(json.Integer)
	if !schema_ok || i64(schema) != 1 {return ids, false}
	values, is_array := object["enabled"].(json.Array)
	if !is_array {return ids, false}
	for entry in values {
		id := native_plugin_json_string(entry)
		component, valid := packages_safe_component(id)
		if !valid {
			for existing in ids {delete(existing)}
			delete(ids)
			return nil, false
		}
		delete(component)
		if !native_plugin_project_id_contains(ids[:], id) {
			append(&ids, strings.clone(id))
		}
	}
	return ids, true
}

native_plugin_project_id_contains :: proc(ids: []string, id: string) -> bool {
	for existing in ids {if existing == id {return true}}
	return false
}

native_plugin_project_save_enabled_ids :: proc(
	project_path: string,
	ids: []string,
	refresh := "",
) -> bool {
	path, path_ok := native_plugin_project_settings_path(project_path, true)
	if !path_ok {return false}
	defer delete(path)
	values := make(json.Array, len(ids), context.temp_allocator)
	for id, index in ids {
		component, valid := packages_safe_component(id)
		if !valid {delete(component); return false}
		delete(component)
		values[index] = json.String(id)
	}
	object := make(json.Object, context.temp_allocator)
	object["schemaVersion"] = json.Integer(1)
	object["enabled"] = values
	previous_packages := native_extension_project_packages(project_path)
	previous_locks := native_extension_project_locks(project_path)
	packages := make(json.Object, context.temp_allocator)
	locks := make(json.Object, context.temp_allocator)
	for id in ids {
		if id == refresh {
			if lock, locked := native_extension_lock_installed(id); locked {locks[id] = lock}
		} else if lock, locked := previous_locks[id]; locked {
			locks[id] = lock
			if previous := native_plugin_json_string(previous_packages[id]); previous != "" {
				packages[id] = json.String(previous)
			}
			continue
		}
		reference := native_plugin_loader_marketplace_package(id)
		if reference != "" {
			packages[id] = json.String(strings.clone(reference, context.temp_allocator))
			delete(reference)
		} else if previous := native_plugin_json_string(previous_packages[id]);
		   previous != "" && id != refresh {
			packages[id] = json.String(previous)
		}
	}
	if len(packages) > 0 {object["packages"] = packages}
	if len(locks) > 0 {object["lock"] = locks}
	encoded, marshal_err := json.marshal(
		json.Value(object),
		{spec = .JSON},
		context.temp_allocator,
	)
	if marshal_err != nil {return false}
	pending := fmt.aprintf("%s.pending", path, allocator = context.allocator)
	defer delete(pending)
	backup := fmt.aprintf("%s.backup", path, allocator = context.allocator)
	defer delete(backup)

	// Recover an interrupted previous replacement before starting a new write.
	if os.is_file(backup) {
		if os.is_file(path) {
			_ = os.remove(backup)
		} else if os.rename(backup, path) != nil {
			return false
		}
	}
	if os.write_entire_file(pending, encoded) != nil {
		_ = os.remove(pending)
		return false
	}
	had_existing := os.is_file(path)
	if had_existing {
		if err := os.rename(path, backup); err != nil {
			_ = os.remove(pending)
			return false
		}
	}
	if err := os.rename(pending, path); err != nil {
		if had_existing {_ = os.rename(backup, path)}
		_ = os.remove(pending)
		return false
	}
	if had_existing {_ = os.remove(backup)}
	return true
}

native_plugin_project_is_enabled :: proc(ids: []string, id: string) -> bool {
	return native_plugin_project_id_contains(ids, id)
}

native_plugin_active_project_path :: proc(registry: ^Registry) -> string {
	if registry == nil {return ""}
	descriptor := Find_Service(registry, "Project")
	if descriptor == nil || descriptor.object == nil {return ""}
	project_service := cast(^ProjectService)descriptor.object
	project := Project_Get_Active(project_service)
	if project == nil {return ""}
	return strings.clone(project.path)
}

native_plugin_remove_cached_library :: proc(library_path: string) {
	if library_path == "" {return}
	_ = os.remove(library_path)
	instance_dir := filepath.dir(library_path)
	// filepath.dir returns a view into library_path, not an owned string.
	if instance_dir != "" {_ = os.remove_all(instance_dir)}
}

native_plugin_cleanup_failed_load :: proc(
	library: dynlib.Library,
	library_path: string,
	library_is_temporary: bool,
) {
	if library != nil {_ = dynlib.unload_library(library)}
	if library_is_temporary {native_plugin_remove_cached_library(library_path)}
}

NATIVE_PLUGIN_WORKER_MAX_MESSAGE :: 1024 * 1024
NATIVE_PLUGIN_WORKER_HTTP_REQUEST :: u8(0x90)
NATIVE_PLUGIN_WORKER_HTTP_RESPONSE :: u8(0x91)
NATIVE_PLUGIN_WORKER_SERVICE_REQUEST :: u8(0x92)
NATIVE_PLUGIN_WORKER_SERVICE_RESPONSE :: u8(0x93)
NATIVE_PLUGIN_WORKER_MAX_HTTP_BODY :: 256 * 1024
NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY :: 1024 * 1024

native_plugin_worker_read_u32 :: proc(data: []u8, offset: int) -> u32 {
	return(
		u32(data[offset]) |
		(u32(data[offset + 1]) << 8) |
		(u32(data[offset + 2]) << 16) |
		(u32(data[offset + 3]) << 24) \
	)
}

native_plugin_worker_write_all :: proc(file: ^os.File, data: []u8) -> bool {
	offset := 0
	for offset < len(data) {
		written, write_err := os.write(file, data[offset:])
		if write_err != nil || written <= 0 {return false}
		offset += written
	}
	return true
}

native_plugin_worker_write_frame :: proc(file: ^os.File, frame_type: u8, payload: []u8) -> bool {
	if file == nil || len(payload) > NATIVE_PLUGIN_WORKER_MAX_MESSAGE - 1 {return false}
	frame_size := u32(len(payload) + 1)
	header := [4]u8 {
		u8(frame_size),
		u8(frame_size >> 8),
		u8(frame_size >> 16),
		u8(frame_size >> 24),
	}
	type_bytes := [1]u8{frame_type}
	return(
		native_plugin_worker_write_all(file, header[:]) &&
		native_plugin_worker_write_all(file, type_bytes[:]) &&
		native_plugin_worker_write_all(file, payload) \
	)
}

native_plugin_worker_broker_http :: proc(plugin: ^Native_Plugin, frame: []u8) -> bool {
	if plugin == nil || len(frame) < 13 || frame[0] != NATIVE_PLUGIN_WORKER_HTTP_REQUEST {
		return false
	}
	method_size := int(native_plugin_worker_read_u32(frame, 1))
	url_size := int(native_plugin_worker_read_u32(frame, 5))
	body_size := int(native_plugin_worker_read_u32(frame, 9))
	if method_size <= 0 ||
	   method_size > 16 ||
	   url_size <= 0 ||
	   url_size > 8192 ||
	   body_size < 0 ||
	   body_size > NATIVE_PLUGIN_WORKER_MAX_HTTP_BODY ||
	   13 + method_size + url_size + body_size != len(frame) {
		return false
	}

	method := string(frame[13:13 + method_size])
	url_start := 13 + method_size
	url := string(frame[url_start:url_start + url_size])
	body_start := url_start + url_size
	request_body := frame[body_start:body_start + body_size]

	status_code: u32 = 403
	response_body := "native extension is missing the \"http\" capability"
	response_owned := false
	if native_plugin_has_capability(plugin.capabilities[:], "http") {
		if plugin.http_service == nil {
			status_code = 503
			response_body = "HttpService is unavailable"
		} else {
			body, status, request_ok := HttpService_Worker_Request(
				plugin.http_service,
				method,
				url,
				request_body,
			)
			if request_ok {
				status_code = u32(status)
				response_body = body
				response_owned = true
			} else {
				status_code = 502
				response_body = "HttpService request failed or exceeded the response limit"
			}
		}
	}
	defer if response_owned {delete(response_body)}

	payload := make([]u8, 8 + len(response_body), context.allocator)
	defer delete(payload)
	payload[0] = u8(status_code)
	payload[1] = u8(status_code >> 8)
	payload[2] = u8(status_code >> 16)
	payload[3] = u8(status_code >> 24)
	response_size := u32(len(response_body))
	payload[4] = u8(response_size)
	payload[5] = u8(response_size >> 8)
	payload[6] = u8(response_size >> 16)
	payload[7] = u8(response_size >> 24)
	copy(payload[8:], transmute([]u8)response_body)
	return native_plugin_worker_write_frame(
		plugin.worker_stdin,
		NATIVE_PLUGIN_WORKER_HTTP_RESPONSE,
		payload,
	)
}

native_plugin_worker_read_u64 :: proc(data: []u8, offset: int) -> u64 {
	return(
		u64(native_plugin_worker_read_u32(data, offset)) |
		(u64(native_plugin_worker_read_u32(data, offset + 4)) << 32) \
	)
}

native_plugin_worker_read_f64 :: proc(data: []u8, offset: int) -> f64 {
	return transmute(f64)native_plugin_worker_read_u64(data, offset)
}

native_plugin_worker_write_service_response :: proc(
	plugin: ^Native_Plugin,
	status: u32,
	body: []u8,
) -> bool {
	if plugin == nil || len(body) > NATIVE_PLUGIN_WORKER_MAX_MESSAGE - 9 {return false}
	payload := make([]u8, 8 + len(body), context.allocator)
	defer delete(payload)
	payload[0] = u8(status)
	payload[1] = u8(status >> 8)
	payload[2] = u8(status >> 16)
	payload[3] = u8(status >> 24)
	body_size := u32(len(body))
	payload[4] = u8(body_size)
	payload[5] = u8(body_size >> 8)
	payload[6] = u8(body_size >> 16)
	payload[7] = u8(body_size >> 24)
	copy(payload[8:], body)
	return native_plugin_worker_write_frame(
		plugin.worker_stdin,
		NATIVE_PLUGIN_WORKER_SERVICE_RESPONSE,
		payload,
	)
}

native_plugin_service_literal :: proc(value: string) -> []u8 {
	return transmute([]u8)value
}

native_plugin_service_capability :: proc(operation: u8) -> string {
	switch operation {
	case 1:
		return "logging"
	case 2, 3, 4:
		return "filesystem"
	case 5, 6:
		return "datastore"
	case 7:
		return "assets"
	case 8:
		return "input"
	case 9:
		return "workspace"
	case 10:
		return "gui"
	case 11:
		return "physics"
	case 12:
		return "camera"
	case 13:
		return "lighting"
	case 14:
		return "collection"
	case 15:
		return "terrain"
	case 16:
		return "audio"
	case 17:
		return "instances"
	case 18, 19:
		return "settings"
	}
	return ""
}

native_plugin_service_safe_name :: proc(name: string, max_length: int) -> bool {
	if len(name) == 0 || len(name) > max_length || name == "." || name == ".." {return false}
	for character in name {
		if !((character >= 'a' && character <= 'z') ||
			   (character >= 'A' && character <= 'Z') ||
			   (character >= '0' && character <= '9') ||
			   character == '-' ||
			   character == '_' ||
			   character == '.') {
			return false
		}
	}
	return true
}

native_plugin_data_directory :: proc(plugin_id: string) -> (string, bool) {
	component, component_ok := packages_safe_component(plugin_id)
	if !component_ok {return "", false}
	defer delete(component)
	data_dir, data_err := os.user_data_dir(context.allocator)
	if data_err != nil {return "", false}
	defer delete(data_dir)
	root, root_err := filepath.join(
		[]string{data_dir, "Kinemium", "native-plugin-data"},
		context.allocator,
	)
	if root_err != nil {return "", false}
	if !os.is_directory(root) {
		if err := fsutil.Make_Directory_All(root); err != nil && !os.is_directory(root) {
			delete(root)
			return "", false
		}
	}
	directory, directory_err := filepath.join([]string{root, component}, context.allocator)
	delete(root)
	if directory_err != nil {return "", false}
	info, stat_err := os.lstat(directory, context.allocator)
	if stat_err == nil {
		valid := info.type == .Directory
		os.file_info_delete(info, context.allocator)
		if !valid {delete(directory); return "", false}
	} else {
		if err := fsutil.Make_Directory_All(directory); err != nil && !os.is_directory(directory) {
			delete(directory)
			return "", false
		}
		info, stat_err = os.lstat(directory, context.allocator)
		if stat_err != nil {delete(directory); return "", false}
		valid := info.type == .Directory
		os.file_info_delete(info, context.allocator)
		if !valid {delete(directory); return "", false}
	}
	return directory, true
}

native_plugin_service_filesystem :: proc(
	plugin: ^Native_Plugin,
	operation: u8,
	name: string,
	data: []u8,
) -> (
	body: []u8,
	status: u32,
) {
	if !native_plugin_service_safe_name(name, 128) {
		return native_plugin_service_literal("invalid file name"), 2
	}
	directory, directory_ok := native_plugin_data_directory(plugin.id)
	if !directory_ok {return native_plugin_service_literal("could not open extension data directory"), 2}
	defer delete(directory)
	path, path_err := filepath.join([]string{directory, name}, context.allocator)
	if path_err !=
	   nil {return native_plugin_service_literal("could not construct extension data path"), 2}
	defer delete(path)

	info, stat_err := os.lstat(path, context.allocator)
	exists := stat_err == nil
	if exists {
		defer os.file_info_delete(info, context.allocator)
		if info.type !=
		   .Regular {return native_plugin_service_literal("extension data entry is not a regular file"), 2}
	}
	switch operation {
	case 2:
		if !exists {return nil, 0}
		if info.size < 0 || info.size > i64(NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY) {
			return native_plugin_service_literal("extension data file exceeds the 1 MiB limit"), 2
		}
		bytes, read_err := os.read_entire_file(path, context.allocator)
		if read_err !=
		   nil {return native_plugin_service_literal("could not read extension data file"), 2}
		return bytes, 0
	case 3:
		if len(data) > NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY {
			return native_plugin_service_literal("extension data write exceeds the 1 MiB limit"), 2
		}
		if os.write_entire_file(path, data) != nil {
			return native_plugin_service_literal("could not write extension data file"), 2
		}
		return nil, 0
	case 4:
		if !exists {return nil, 0}
		if os.remove(path) !=
		   nil {return native_plugin_service_literal("could not delete extension data file"), 2}
		return nil, 0
	}
	return native_plugin_service_literal("unknown filesystem operation"), 2
}

native_plugin_service_datastore :: proc(
	plugin: ^Native_Plugin,
	operation: u8,
	store_name, key, value_json: string,
) -> (
	body: []u8,
	status: u32,
) {
	if !native_plugin_service_safe_name(store_name, 64) ||
	   key == "" ||
	   len(key) > 256 ||
	   strings.contains(key, "\x00") {
		return native_plugin_service_literal("invalid datastore name or key"), 2
	}
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	descriptor := Find_Service(plugin.service_registry, "DataStoreService")
	if descriptor ==
	   nil {return native_plugin_service_literal("DataStoreService is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "DataStoreService")
	if object == nil {return native_plugin_service_literal("DataStoreService is unavailable"), 2}
	service := cast(^DataStoreService)object
	if !data_store_mode_allowed(service) {
		return native_plugin_service_literal(
				"DataStoreService is unavailable in this runtime mode",
			),
			2
	}
	namespace := fmt.aprintf(
		"NativePlugin.%s.%s",
		plugin.id,
		store_name,
		allocator = context.allocator,
	)
	defer delete(namespace)

	sync.mutex_lock(&service.mutex)
	defer sync.mutex_unlock(&service.mutex)
	if err := data_store_ensure_db(service); err != "" {
		defer delete(err)
		return transmute([]u8)err, 2
	}
	old, found, read_err := data_store_read_current(service, nil, namespace, "worker", key)
	if read_err != "" {
		defer delete(read_err)
		return transmute([]u8)read_err, 2
	}
	defer data_store_free_record(&old)

	switch operation {
	case 5:
		if !found {return transmute([]u8)strings.clone("null"), 0}
		return transmute([]u8)strings.clone(old.value), 0
	case 6:
		if len(value_json) == 0 || len(value_json) > NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY {
			return native_plugin_service_literal("datastore JSON value is empty or exceeds 1 MiB"),
				2
		}
		parsed, parse_err := json.parse_string(value_json, allocator = context.temp_allocator)
		if parse_err !=
		   nil {return native_plugin_service_literal("datastore value must be valid JSON"), 2}
		json.destroy_value(parsed, context.temp_allocator)
		sort_value, has_sort := data_store_value_sort_value(value_json)
		now := data_store_now()
		record := DataStore_Record {
			key          = strings.clone(key),
			value        = strings.clone(value_json),
			version      = found ? old.version + 1 : 1,
			created_time = found ? old.created_time : now,
			updated_time = now,
			metadata     = strings.clone(found ? old.metadata : "{}"),
			user_ids     = strings.clone(found ? old.user_ids : "[]"),
			sort_value   = sort_value,
			has_sort     = has_sort,
		}
		defer data_store_free_record(&record)
		if err := data_store_write_record(
			service,
			nil,
			namespace,
			"worker",
			&record,
			&old,
			found,
			true,
		); err != "" {
			defer delete(err)
			return transmute([]u8)err, 2
		}
		return nil, 0
	}
	return native_plugin_service_literal("unknown datastore operation"), 2
}

native_plugin_service_asset_read :: proc(uri: string) -> (body: []u8, status: u32, owned: bool) {
	if uri == "" ||
	   len(uri) > 8192 {return native_plugin_service_literal("invalid asset URI"), 2, false}
	if bytes, found := assetstore.Resolve_Bytes(uri); found {
		if len(bytes) > NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY {
			return native_plugin_service_literal("asset exceeds the 1 MiB service read limit"),
				2,
				false
		}
		return bytes, 0, false
	}
	if !strings.has_prefix(uri, assetstore.PROJECT_ASSET_SCHEME) {
		return native_plugin_service_literal("asset is not available in the loaded asset store"),
			2,
			false
	}
	path := assetstore.Resolve_Path(uri)
	if path ==
	   "" {return native_plugin_service_literal("project asset path is invalid or unavailable"), 2, false}
	defer delete(path)
	bytes, found := assetstore.Read_Asset_File(path)
	if !found {return native_plugin_service_literal("project asset could not be read"), 2, false}
	if len(bytes) > NATIVE_PLUGIN_WORKER_MAX_SERVICE_BODY {
		delete(bytes)
		return native_plugin_service_literal("asset exceeds the 1 MiB service read limit"),
			2,
			false
	}
	return bytes, 0, true
}

native_plugin_service_input_snapshot :: proc(plugin: ^Native_Plugin) -> (body: []u8, status: u32) {
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "UserInputService")
	if object == nil {return native_plugin_service_literal("UserInputService is unavailable"), 2}
	service := cast(^UserInputService)object
	snapshot := fmt.aprintf(
		"{{\"keyboardEnabled\":{},\"mouseEnabled\":{},\"touchEnabled\":{},\"gamepadEnabled\":{},\"lastInputType\":{},\"mouseX\":{},\"mouseY\":{},\"mouseDeltaX\":{},\"mouseDeltaY\":{},\"mouseButtons\":[{},{},{}]}}",
		service.keyboard_enabled,
		service.mouse_enabled,
		service.touch_enabled,
		service.gamepad_enabled,
		i64(service.last_input_type),
		service.mouse_location.X,
		service.mouse_location.Y,
		service.frame_mouse_delta.X,
		service.frame_mouse_delta.Y,
		service.mouse_down[0],
		service.mouse_down[1],
		service.mouse_down[2],
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_workspace_snapshot :: proc(
	plugin: ^Native_Plugin,
) -> (
	body: []u8,
	status: u32,
) {
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "Workspace")
	if object == nil {return native_plugin_service_literal("Workspace is unavailable"), 2}
	workspace := cast(^Workspace)object
	snapshot := fmt.aprintf(
		"{{\"simulatePhysics\":{},\"dimension\":{},\"gameTime\":{},\"globalWind\":[{},{},{}],\"fallHeightEnabled\":{},\"fallenPartsDestroyHeight\":{}}}",
		workspace.simulate_physics,
		i64(workspace.dimension),
		workspace.distributed_game_time,
		workspace.global_wind.x,
		workspace.global_wind.y,
		workspace.global_wind.z,
		workspace.fall_height_enabled,
		workspace.fallen_parts_destroy_height,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_gui_snapshot :: proc(plugin: ^Native_Plugin) -> (body: []u8, status: u32) {
	if plugin.service_registry == nil || plugin.service_registry.classes == nil {
		return native_plugin_service_literal("engine GUI registry is unavailable"), 2
	}
	selected := classes.Gui_Get_Selected(plugin.service_registry.classes)
	if selected == nil {return native_plugin_service_literal("null"), 0}
	return native_plugin_service_literal("true"), 0
}

native_plugin_service_physics_raycast :: proc(
	plugin: ^Native_Plugin,
	origin_bytes, direction_bytes: []u8,
) -> (
	body: []u8,
	status: u32,
) {
	if len(origin_bytes) != 24 || len(direction_bytes) != 24 {
		return native_plugin_service_literal("raycast requires two Vector3 values"), 2
	}
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	physics_object := Ensure_Service(plugin.service_registry, "Physics")
	workspace_object := Ensure_Service(plugin.service_registry, "Workspace")
	if physics_object == nil || workspace_object == nil {
		return native_plugin_service_literal("Physics or Workspace service is unavailable"), 2
	}
	origin := datatypes.Vector3 {
		x = native_plugin_worker_read_f64(origin_bytes, 0),
		y = native_plugin_worker_read_f64(origin_bytes, 8),
		z = native_plugin_worker_read_f64(origin_bytes, 16),
	}
	direction := datatypes.Vector3 {
		x = native_plugin_worker_read_f64(direction_bytes, 0),
		y = native_plugin_worker_read_f64(direction_bytes, 8),
		z = native_plugin_worker_read_f64(direction_bytes, 16),
	}
	result, hit := Physics_Raycast(
		cast(^Physics)physics_object,
		workspace_object,
		origin,
		direction,
		nil,
		true,
	)
	response := make([]u8, 53, context.allocator)
	response[0] = 1 if hit else 0
	if hit {
		position_x := transmute([8]u8)result.Position.x
		position_y := transmute([8]u8)result.Position.y
		position_z := transmute([8]u8)result.Position.z
		normal_x := transmute([8]u8)result.Normal.x
		normal_y := transmute([8]u8)result.Normal.y
		normal_z := transmute([8]u8)result.Normal.z
		copy(response[1:9], position_x[:])
		copy(response[9:17], position_y[:])
		copy(response[17:25], position_z[:])
		copy(response[25:33], normal_x[:])
		copy(response[33:41], normal_y[:])
		copy(response[41:49], normal_z[:])
		material := u32(result.Material)
		response[49] = u8(material)
		response[50] = u8(material >> 8)
		response[51] = u8(material >> 16)
		response[52] = u8(material >> 24)
	}
	return response, 0
}

native_plugin_service_camera_snapshot :: proc(
	plugin: ^Native_Plugin,
) -> (
	body: []u8,
	status: u32,
) {
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	workspace_object := Ensure_Service(plugin.service_registry, "Workspace")
	if workspace_object ==
	   nil {return native_plugin_service_literal("Workspace is unavailable"), 2}
	camera := (cast(^Workspace)workspace_object).current_camera
	if camera == nil {return native_plugin_service_literal("null"), 0}
	snapshot := fmt.aprintf(
		"{{\"position\":[{},{},{}],\"rotation\":[{},{},{},{},{},{},{},{},{}],\"focus\":[{},{},{}],\"fieldOfView\":{},\"viewport\":[{},{}]}}",
		camera.CFrame.x,
		camera.CFrame.y,
		camera.CFrame.z,
		camera.CFrame.r00,
		camera.CFrame.r01,
		camera.CFrame.r02,
		camera.CFrame.r10,
		camera.CFrame.r11,
		camera.CFrame.r12,
		camera.CFrame.r20,
		camera.CFrame.r21,
		camera.CFrame.r22,
		camera.Focus.x,
		camera.Focus.y,
		camera.Focus.z,
		camera.field_of_view,
		camera.viewport_width,
		camera.viewport_height,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_lighting_snapshot :: proc(
	plugin: ^Native_Plugin,
) -> (
	body: []u8,
	status: u32,
) {
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "Lighting")
	if object == nil {return native_plugin_service_literal("Lighting is unavailable"), 2}
	lighting := cast(^Lighting)object
	snapshot := fmt.aprintf(
		"{{\"clockTime\":{},\"brightness\":{},\"ambient\":[{},{},{}],\"outdoorAmbient\":[{},{},{}],\"sunColor\":[{},{},{}],\"globalShadows\":{},\"shadowSoftness\":{},\"exposureCompensation\":{}}}",
		lighting.clock_time,
		lighting.brightness,
		lighting.ambient.R,
		lighting.ambient.G,
		lighting.ambient.B,
		lighting.outdoor_ambient.R,
		lighting.outdoor_ambient.G,
		lighting.outdoor_ambient.B,
		lighting.sun_color.R,
		lighting.sun_color.G,
		lighting.sun_color.B,
		lighting.global_shadows,
		lighting.shadow_softness,
		lighting.exposure_compensation,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_collection_has_tag :: proc(
	plugin: ^Native_Plugin,
	tag: string,
) -> (
	body: []u8,
	status: u32,
) {
	if !classes.Tag_Name_Is_Valid(
		tag,
	) {return native_plugin_service_literal("invalid collection tag"), 2}
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "CollectionService")
	if object == nil {return native_plugin_service_literal("CollectionService is unavailable"), 2}
	collection := cast(^CollectionService)object
	if collection.signal_registry ==
	   nil {return native_plugin_service_literal("CollectionService registry is unavailable"), 2}
	for item in collection.signal_registry.tagged_objects {
		if item == nil || item.destroyed {continue}
		if classes.Object_Has_Tag(item, tag) {return native_plugin_service_literal("true"), 0}
	}
	return native_plugin_service_literal("false"), 0
}

native_plugin_service_terrain_snapshot :: proc(
	plugin: ^Native_Plugin,
) -> (
	body: []u8,
	status: u32,
) {
	if plugin.service_registry ==
	   nil {return native_plugin_service_literal("engine service registry is unavailable"), 2}
	object := Ensure_Service(plugin.service_registry, "Terrain")
	if object == nil {return native_plugin_service_literal("Terrain is unavailable"), 2}
	terrain := cast(^Terrain)object
	snapshot := fmt.aprintf(
		"{{\"cells\":{},\"chunks\":{},\"drawItems\":{},\"dirtyChunks\":{},\"voxelSize\":{},\"meshLodEnabled\":{},\"meshLodDistance\":{},\"raymarching\":{}}}",
		Terrain_Cell_Count(terrain),
		Terrain_Chunk_Count(terrain),
		Terrain_Draw_Item_Count(terrain),
		Terrain_Dirty_Queue_Depth(terrain),
		terrain.voxel_size,
		terrain.mesh_lod_enabled,
		terrain.mesh_lod_distance,
		terrain.raymarching,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_audio_snapshot :: proc(plugin: ^Native_Plugin) -> (body: []u8, status: u32) {
	if plugin.service_registry == nil || plugin.service_registry.classes == nil {
		return native_plugin_service_literal("engine class registry is unavailable"), 2
	}
	sounds, loaded_sounds, playing_sounds, editable_sounds: u64
	for descriptor in plugin.service_registry.classes.classes {
		if descriptor == nil || descriptor.info == nil {continue}
		switch descriptor.info.name {
		case "Sound":
			for object in descriptor.instances {
				if object == nil || object.destroyed {continue}
				sounds += 1
				sound := cast(^classes.Sound)object
				if sound.is_loaded {loaded_sounds += 1}
				if sound.is_playing {playing_sounds += 1}
			}
		case "EditableSound":
			for object in descriptor.instances {
				if object != nil && !object.destroyed {editable_sounds += 1}
			}
		}
	}
	snapshot := fmt.aprintf(
		"{{\"sounds\":{},\"loadedSounds\":{},\"playingSounds\":{},\"editableSounds\":{}}}",
		sounds,
		loaded_sounds,
		playing_sounds,
		editable_sounds,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_service_instance_snapshot :: proc(
	plugin: ^Native_Plugin,
) -> (
	body: []u8,
	status: u32,
) {
	if plugin.service_registry == nil || plugin.service_registry.classes == nil {
		return native_plugin_service_literal("engine class registry is unavailable"), 2
	}
	live_instances, registered_classes: u64
	for descriptor in plugin.service_registry.classes.classes {
		if descriptor == nil || descriptor.info == nil {continue}
		registered_classes += 1
		for object in descriptor.instances {
			if object != nil && !object.destroyed {live_instances += 1}
		}
	}
	snapshot := fmt.aprintf(
		"{{\"liveInstances\":{},\"registeredClasses\":{}}}",
		live_instances,
		registered_classes,
		allocator = context.allocator,
	)
	return transmute([]u8)snapshot, 0
}

native_plugin_worker_broker_service :: proc(plugin: ^Native_Plugin, frame: []u8) -> bool {
	if plugin == nil || len(frame) < 14 || frame[0] != NATIVE_PLUGIN_WORKER_SERVICE_REQUEST {
		return false
	}
	operation := frame[1]
	field_a_size := int(native_plugin_worker_read_u32(frame, 2))
	field_b_size := int(native_plugin_worker_read_u32(frame, 6))
	field_c_size := int(native_plugin_worker_read_u32(frame, 10))
	total := 14 + field_a_size + field_b_size + field_c_size
	if total != len(frame) || total > NATIVE_PLUGIN_WORKER_MAX_MESSAGE {return false}
	offset_a := 14
	offset_b := offset_a + field_a_size
	offset_c := offset_b + field_b_size
	field_a := frame[offset_a:offset_b]
	field_b := frame[offset_b:offset_c]
	field_c := frame[offset_c:total]
	capability := native_plugin_service_capability(operation)
	if capability == "" {return false}
	if !native_plugin_has_capability(plugin.capabilities[:], capability) {
		body := fmt.aprintf("native extension is missing the %q capability", capability)
		defer delete(body)
		return native_plugin_worker_write_service_response(plugin, 1, transmute([]u8)body)
	}

	status: u32 = 0
	body: []u8
	body_owned := false
	switch operation {
	case 1:
		level := string(field_a)
		message := string(field_b)
		if level != "log" && level != "info" && level != "warn" && level != "error" {
			status, body = 2, native_plugin_service_literal("unsupported log level")
		} else if len(message) > 4096 {
			status, body = 2, native_plugin_service_literal("log message exceeds 4096 bytes")
		} else if plugin.service_registry == nil {
			status, body =
				2, native_plugin_service_literal("engine service registry is unavailable")
		} else {
			object := Ensure_Service(plugin.service_registry, "LogService")
			if object == nil {
				status, body = 2, native_plugin_service_literal("LogService is unavailable")
			} else {
				log_type := "Log"
				switch level {
				case "info":
					log_type = "Info"
				case "warn":
					log_type = "Warn"
				case "error":
					log_type = "Error"
				}
				log_service_write(cast(^LogService)object, message, log_type)
			}
		}
	case 2, 3, 4:
		body, status = native_plugin_service_filesystem(
			plugin,
			operation,
			string(field_a),
			field_b,
		)
		body_owned = operation == 2 && status == 0
	case 5, 6:
		body, status = native_plugin_service_datastore(
			plugin,
			operation,
			string(field_a),
			string(field_b),
			string(field_c),
		)
		body_owned = operation == 5 && status == 0
	case 7:
		body, status, body_owned = native_plugin_service_asset_read(string(field_a))
	case 8:
		body, status = native_plugin_service_input_snapshot(plugin)
		body_owned = status == 0
	case 9:
		body, status = native_plugin_service_workspace_snapshot(plugin)
		body_owned = status == 0
	case 10:
		body, status = native_plugin_service_gui_snapshot(plugin)
	case 11:
		body, status = native_plugin_service_physics_raycast(plugin, field_a, field_b)
		body_owned = status == 0
	case 12:
		body, status = native_plugin_service_camera_snapshot(plugin)
		body_owned = status == 0
	case 13:
		body, status = native_plugin_service_lighting_snapshot(plugin)
		body_owned = status == 0
	case 14:
		body, status = native_plugin_service_collection_has_tag(plugin, string(field_a))
	case 15:
		body, status = native_plugin_service_terrain_snapshot(plugin)
		body_owned = status == 0
	case 16:
		body, status = native_plugin_service_audio_snapshot(plugin)
		body_owned = status == 0
	case 17:
		body, status = native_plugin_service_instance_snapshot(plugin)
		body_owned = status == 0
	case 18:
		if !native_plugin_safe_setting_key(string(field_a)) ||
		   field_b_size != 0 ||
		   field_c_size != 0 {
			status, body =
				2, native_plugin_service_literal("settings_get expects a declared setting key")
		} else {
			setting_index := -1
			for setting, index in plugin.settings {
				if setting.key == string(field_a) {setting_index = index; break}
			}
			if setting_index < 0 {
				status, body =
					1, native_plugin_service_literal("extension does not declare this setting")
			} else {
				setting_json, setting_ok := native_plugin_setting_json_text(
					plugin.id,
					plugin.settings[setting_index],
				)
				if !setting_ok {
					status, body =
						2,
						native_plugin_service_literal("could not read the saved extension setting")
				} else {
					body = transmute([]u8)setting_json
					body_owned = true
				}
			}
		}
	case 19:
		if !native_plugin_safe_setting_key(string(field_a)) ||
		   field_b_size == 0 ||
		   field_b_size > 8192 ||
		   field_c_size != 0 {
			status, body =
				2,
				native_plugin_service_literal(
					"settings_set expects a declared key and a JSON scalar",
				)
		} else {
			setting_index := -1
			for setting, index in plugin.settings {
				if setting.key == string(field_a) {setting_index = index; break}
			}
			if setting_index < 0 {
				status, body =
					1, native_plugin_service_literal("extension does not declare this setting")
			} else {
				stored, store_error := native_plugin_setting_store_from_json(
					plugin.id,
					plugin.settings[setting_index],
					string(field_b),
				)
				if !stored {
					status = 2
					body = transmute([]u8)store_error
					body_owned = true
				} else {
					delete(store_error)
				}
			}
		}
	}
	defer if body_owned {delete(body)}
	return native_plugin_worker_write_service_response(plugin, status, body)
}

native_plugin_worker_executable :: proc() -> (string, bool) {
	configured := os.get_env("KINEMIUM_NATIVE_PLUGIN_WORKER", context.temp_allocator)
	if configured != "" {
		configured_absolute, configured_err := filepath.abs(configured, context.temp_allocator)
		if configured_err == nil && os.is_file(configured_absolute) {
			return strings.clone(configured_absolute), true
		}
	}
	executable, err := os.get_executable_path(context.temp_allocator)
	if err != nil {return "", false}
	name := "kinemium-native-plugin-worker"
	when ODIN_OS == .Windows {name = "kinemium-native-plugin-worker.exe"}
	path, join_err := filepath.join([]string{filepath.dir(executable), name}, context.allocator)
	if join_err != nil || !os.is_file(path) {
		delete(path)
		return "", false
	}
	return path, true
}

native_plugin_worker_read_frame :: proc(file: ^os.File) -> ([]u8, bool) {
	header: [4]u8
	n, read_err := os.read_full(file, header[:])
	if read_err != nil || n != len(header) {return nil, false}
	size :=
		u32(header[0]) | (u32(header[1]) << 8) | (u32(header[2]) << 16) | (u32(header[3]) << 24)
	if size == 0 || size > NATIVE_PLUGIN_WORKER_MAX_MESSAGE {return nil, false}
	frame := make([]u8, int(size), context.allocator)
	n, read_err = os.read_full(file, frame)
	if read_err != nil || n != len(frame) {
		delete(frame)
		return nil, false
	}
	return frame, true
}

native_plugin_worker_wait_frame :: proc(
	process: os.Process,
	output: ^os.File,
	timeout: time.Duration,
) -> (
	[]u8,
	bool,
) {
	started := time.tick_now()
	for {
		ready, pipe_err := os.pipe_has_data(output)
		if pipe_err == .Broken_Pipe || pipe_err != nil {return nil, false}
		if ready {return native_plugin_worker_read_frame(output)}
		if time.tick_since(started) >= timeout {return nil, false}
		state, wait_err := os.process_wait(process, 0)
		if wait_err != .Timeout {return nil, false}
		_ = state
		time.sleep(time.Millisecond)
	}
}

native_plugin_worker_start :: proc(
	library_path: string,
) -> (
	process: os.Process,
	input: ^os.File,
	output: ^os.File,
	name: string,
	ok: bool,
	error: string,
) {
	when ODIN_OS != .Linux && ODIN_OS != .Darwin && ODIN_OS != .Windows {
		error = native_plugin_owned_error(
			"isolated native workers require desktop Linux, macOS, or Windows; unsafe fallback is disabled",
		)
		return
	}
	if library_path == "" {
		error = fmt.aprintf("worker plugin library path is empty (resolved path=%q)", library_path)
		return
	}
	absolute_library_path, absolute_err := filepath.abs(library_path, context.allocator)
	if absolute_err != nil {
		error = native_plugin_owned_error(
			"could not resolve an absolute worker plugin library path",
		)
		return
	}
	defer delete(absolute_library_path)
	worker_path, worker_ok := native_plugin_worker_executable()
	if !worker_ok {
		error = native_plugin_owned_error(
			"native worker executable is missing; build and ship kinemium-native-plugin-worker beside Kinemium",
		)
		return
	}
	defer delete(worker_path)

	child_stdin, parent_stdin, stdin_err := os.pipe()
	if stdin_err != nil {
		error = native_plugin_owned_error("could not create worker input pipe")
		return
	}
	parent_stdout, child_stdout, stdout_err := os.pipe()
	if stdout_err != nil {
		_ = os.close(child_stdin)
		_ = os.close(parent_stdin)
		error = native_plugin_owned_error("could not create worker output pipe")
		return
	}

	command := []string{worker_path, "--plugin", absolute_library_path}
	started_process, process_err := os.process_start(
		os.Process_Desc {
			command = command,
			env = []string{},
			stdin = child_stdin,
			stdout = child_stdout,
			stderr = nil,
		},
	)
	_ = os.close(child_stdin)
	_ = os.close(child_stdout)
	if process_err != nil {
		_ = os.close(parent_stdin)
		_ = os.close(parent_stdout)
		error = fmt.aprintf("could not start native worker: %v", process_err)
		return
	}
	process = started_process

	frame, frame_ok := native_plugin_worker_wait_frame(process, parent_stdout, 5 * time.Second)
	if !frame_ok || len(frame) < 1 || frame[0] != 0x80 || len(frame) > 129 {
		if frame_ok && len(frame) > 0 && frame[0] == 0xff {
			error = fmt.aprintf("native worker rejected the plugin: %s", string(frame[1:]))
		} else {
			error = native_plugin_owned_error(
				"native worker failed to start or did not send a valid ready frame",
			)
		}
		delete(frame)
		_ = os.process_kill(process)
		_, _ = os.process_wait(process)
		_ = os.close(parent_stdin)
		_ = os.close(parent_stdout)
		return
	}
	name = strings.clone(string(frame[1:]))
	delete(frame)
	if name == "" {
		error = native_plugin_owned_error("native worker returned an empty plugin name")
		_ = os.process_kill(process)
		_, _ = os.process_wait(process)
		_ = os.close(parent_stdin)
		_ = os.close(parent_stdout)
		return
	}
	input, output = parent_stdin, parent_stdout
	ok = true
	return
}

native_plugin_worker_stop :: proc(plugin: ^Native_Plugin) {
	if plugin == nil {return}
	if plugin.worker_stdin != nil && plugin.worker_process.pid != 0 {
		header: [4]u8 = {1, 0, 0, 0}
		shutdown: [1]u8 = {2}
		_, _ = os.write(plugin.worker_stdin, header[:])
		_, _ = os.write(plugin.worker_stdin, shutdown[:])
	}
	if plugin.worker_process.pid != 0 {
		_, wait_err := os.process_wait(plugin.worker_process, 500 * time.Millisecond)
		if wait_err == .Timeout {
			_ = os.process_kill(plugin.worker_process)
			_, _ = os.process_wait(plugin.worker_process)
		}
		plugin.worker_process = {}
	}
	if plugin.worker_stdin != nil {
		_ = os.close(plugin.worker_stdin)
		plugin.worker_stdin = nil
	}
	if plugin.worker_stdout != nil {
		_ = os.close(plugin.worker_stdout)
		plugin.worker_stdout = nil
	}
	plugin.worker_in_flight = false
	plugin.stopped = true
}

native_plugin_worker_update :: proc(plugin: ^Native_Plugin, delta_seconds: f64) {
	if plugin == nil ||
	   plugin.stopped ||
	   plugin.worker_process.pid == 0 ||
	   plugin.worker_stdin == nil ||
	   plugin.worker_stdout == nil {return}

	if plugin.worker_in_flight {
		ready, pipe_err := os.pipe_has_data(plugin.worker_stdout)
		if pipe_err != nil {
			fmt.eprintln("[NativePluginLoader] worker pipe failed for ", plugin.id)
			native_plugin_worker_stop(plugin)
			return
		}
		if !ready {
			if time.tick_since(plugin.worker_last_tick) > 10 * time.Second {
				fmt.eprintln("[NativePluginLoader] worker timed out: ", plugin.id)
				native_plugin_worker_stop(plugin)
			}
			return
		}
		frame, frame_ok := native_plugin_worker_read_frame(plugin.worker_stdout)
		if !frame_ok || len(frame) < 1 {
			delete(frame)
			fmt.eprintln("[NativePluginLoader] worker returned an invalid response: ", plugin.id)
			native_plugin_worker_stop(plugin)
			return
		}
		if frame[0] == NATIVE_PLUGIN_WORKER_HTTP_REQUEST {
			broker_ok := native_plugin_worker_broker_http(plugin, frame)
			delete(frame)
			if !broker_ok {
				fmt.eprintln(
					"[NativePluginLoader] worker sent a malformed HTTP service request: ",
					plugin.id,
				)
				native_plugin_worker_stop(plugin)
			}
			// The worker is still inside update() waiting for the broker
			// response. Keep the update in flight until its final 0x81 frame.
			return
		}
		if frame[0] == NATIVE_PLUGIN_WORKER_SERVICE_REQUEST {
			broker_ok := native_plugin_worker_broker_service(plugin, frame)
			delete(frame)
			if !broker_ok {
				fmt.eprintln(
					"[NativePluginLoader] worker sent a malformed service request: ",
					plugin.id,
				)
				native_plugin_worker_stop(plugin)
			}
			return
		}
		if frame[0] == 0xff {
			fmt.eprintln(
				"[NativePluginLoader] worker error for ",
				plugin.id,
				": ",
				string(frame[1:]),
			)
			delete(frame)
			native_plugin_worker_stop(plugin)
			return
		}
		if frame[0] != 0x81 {
			delete(frame)
			fmt.eprintln("[NativePluginLoader] worker returned an unknown response: ", plugin.id)
			native_plugin_worker_stop(plugin)
			return
		}
		delete(frame)
		plugin.worker_in_flight = false
	}

	if !plugin.worker_in_flight && !plugin.stopped {
		header: [4]u8 = {9, 0, 0, 0}
		delta_bytes := transmute([8]u8)delta_seconds
		payload: [9]u8 = ---
		payload[0] = 1
		for i in 0 ..< 8 {payload[i + 1] = delta_bytes[i]}
		n1, err1 := os.write(plugin.worker_stdin, header[:])
		n2, err2 := os.write(plugin.worker_stdin, payload[:])
		if err1 != nil || err2 != nil || n1 != len(header) || n2 != len(payload) {
			fmt.eprintln("[NativePluginLoader] failed to send update to worker: ", plugin.id)
			native_plugin_worker_stop(plugin)
			return
		}
		plugin.worker_in_flight = true
		plugin.worker_last_tick = time.tick_now()
	}
}

native_plugin_loader_load :: proc(
	service: ^NativePluginLoader,
	id_or_path: string,
	embedded_manifest_json: string = "",
	embedded_library_name: string = "",
) -> (
	bool,
	string,
) {
	if service ==
	   nil {return false, native_plugin_owned_error("native plugin loader is unavailable")}
	if service.callback_active {return false, native_plugin_owned_error("native plugin lifecycle callbacks cannot be re-entered")}
	if service.data_model == nil || service.data_model.registry == nil {
		return false, native_plugin_owned_error("native plugin host context is unavailable")
	}
	service.native_context = service.data_model.registry.native_context

	embedded_package := embedded_manifest_json != "" || embedded_library_name != ""
	if embedded_package && (embedded_manifest_json == "" || embedded_library_name == "") {
		return false, native_plugin_owned_error("embedded extension metadata is incomplete")
	}
	package_path := ""
	manifest: Native_Plugin_Manifest
	manifest_ok := false
	manifest_error := ""
	if embedded_package {
		if !os.is_directory(id_or_path) ||
		   !native_plugin_embedded_library_name_valid(embedded_library_name) {
			return false, native_plugin_owned_error(
				"embedded extension directory or library filename is invalid",
			)
		}
		package_path = strings.clone(id_or_path)
		manifest, manifest_ok, manifest_error = native_plugin_parse_manifest(
			transmute([]u8)embedded_manifest_json,
		)
	} else {
		resolved_package_path, package_ok, package_error := native_plugin_loader_resolve_archive(
			id_or_path,
		)
		if !package_ok {return false, package_error}
		package_path = resolved_package_path
		manifest, manifest_ok, manifest_error = native_plugin_package_manifest(package_path)
	}
	defer delete(package_path)
	if !manifest_ok {return false, manifest_error}
	if manifest_error != "" {delete(manifest_error)}
	defer native_plugin_manifest_destroy(&manifest)

	if native_plugin_loader_find(service, manifest.id) >= 0 {
		return false, fmt.aprintf("native plugin %q is already loaded", manifest.id)
	}
	worker_mode := manifest.execution == "worker"
	if !worker_mode && service.native_context == nil {
		return false, native_plugin_owned_error(
			"trusted in-process plugin requires the native host context",
		)
	}
	http_service: ^HttpService
	if worker_mode && native_plugin_has_capability(manifest.capabilities[:], "http") {
		http_object := Ensure_Service(service.data_model.registry, "HttpService")
		if http_object == nil {
			return false, native_plugin_owned_error(
				"native extension requested the http capability but HttpService is unavailable",
			)
		}
		http_service = cast(^HttpService)http_object
	}
	warning := ""
	if !embedded_package {
		warning = native_plugin_archive_warning(package_path, manifest)
		if warning != "" {return false, warning}
	}
	defer delete(warning)

	library_relative_path := native_plugin_platform_library(manifest)
	if library_relative_path == "" {
		return false, fmt.aprintf(
			"extension.json does not declare a %s native library",
			native_plugin_current_platform(),
		)
	}
	files_path, files_problem := native_plugin_files_locate(
		package_path,
		embedded_package,
		manifest,
	)
	if files_problem != "" {return false, files_problem}
	files_path_kept := false
	defer if !files_path_kept {delete(files_path)}
	library_path := ""
	library_is_temporary := false
	library: dynlib.Library
	library_loaded := false

	if embedded_package {
		library_relative_path = embedded_library_name
		joined_library_path, join_err := filepath.join(
			[]string{package_path, embedded_library_name},
			context.allocator,
		)
		if join_err != nil || !os.is_file(joined_library_path) {
			delete(joined_library_path)
			return false, fmt.aprintf(
				"exported native extension library is missing: %s",
				embedded_library_name,
			)
		}
		library_path = joined_library_path
		if !worker_mode {
			when ODIN_OS == .Linux {
				library, library_loaded = native_plugin_load_library_linux(
					library_path,
					manifest.linux_deepbind,
				)
			} else {
				library, library_loaded = dynlib.load_library(library_path)
			}
		}
	} else if os.is_directory(package_path) {
		// Exported games and playtests load directly from their unpacked package.
		// Keeping the library in its original directory also preserves $ORIGIN,
		// @loader_path, and colocated dependency resolution.
		joined_library_path, join_err := filepath.join(
			[]string{package_path, library_relative_path},
			context.allocator,
		)
		if join_err != nil || !os.is_file(joined_library_path) {
			delete(joined_library_path)
			return false, fmt.aprintf(
				"native plugin package is missing library %q",
				library_relative_path,
			)
		}
		library_path = joined_library_path
		if !worker_mode {
			when ODIN_OS == .Linux {
				library, library_loaded = native_plugin_load_library_linux(
					library_path,
					manifest.linux_deepbind,
				)
			} else {
				library, library_loaded = dynlib.load_library(library_path)
			}
		}
	} else {
		archive, opened := kineffi.Zip_Open(package_path)
		if !opened {return false, native_plugin_owned_error("could not open extension ZIP archive")}
		library_data, read_ok := kineffi.Zip_Read_Limited(
			archive,
			library_relative_path,
			NATIVE_PLUGIN_LIBRARY_MAX_BYTES,
		)
		_ = kineffi.Zip_Close(archive)
		if !read_ok {
			return false, fmt.aprintf(
				"could not read native library %q (maximum size is 256 MiB)",
				library_relative_path,
			)
		}
		defer delete(library_data)

		cache_root, cache_ok := native_plugin_cache_directory()
		if !cache_ok {return false, native_plugin_owned_error("could not create the native plugin cache directory")}
		defer delete(cache_root)
		extension := ".so"
		switch native_plugin_current_platform() {
		case "windows":
			extension = ".dll"
		case "macos":
			extension = ".dylib"
		}
		cache_name := strings.concatenate({"plugin", extension}, context.allocator)
		defer delete(cache_name)
		cache_parent, parent_err := filepath.join(
			[]string{cache_root, manifest.id, manifest.version},
			context.allocator,
		)
		if parent_err !=
		   nil {return false, native_plugin_owned_error("could not construct the native plugin cache directory")}
		defer delete(cache_parent)
		if err := fsutil.Make_Directory_All(cache_parent);
		   err != nil && !os.is_directory(cache_parent) {
			return false, native_plugin_owned_error(
				"could not create the native plugin cache directory",
			)
		}
		// A unique directory per load lets the editor, server, and client process
		// load the same extension concurrently. In particular, Windows cannot
		// overwrite a DLL that is already mapped by another process.
		instance_dir, instance_err := os.make_directory_temp(
			cache_parent,
			"plugin-*",
			context.allocator,
		)
		if instance_err != nil {
			return false, native_plugin_owned_error(
				"could not create a unique native plugin cache directory",
			)
		}
		// Keep package resources next to the cached library. Plugins resolve
		// paths relative to their module, so extracting only the library breaks
		// RML, RCSS, image, font, and other package-relative resource loading.
		resource_archive, resource_archive_opened := kineffi.Zip_Open(package_path)
		if !resource_archive_opened {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error(
				"could not reopen native plugin archive to extract its resources",
			)
		}
		resources_extracted := kineffi.Zip_Extract_All(
			resource_archive,
			instance_dir,
			false,
			native_plugin_files_skip,
			&manifest.files,
		)
		_ = kineffi.Zip_Close(resource_archive)
		if !resources_extracted {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error(
				"native plugin resources contain invalid paths or exceed extraction limits",
			)
		}
		cache_path, cache_err := filepath.join(
			[]string{instance_dir, cache_name},
			context.allocator,
		)
		if cache_err != nil {
			_ = os.remove_all(instance_dir)
			delete(instance_dir)
			return false, native_plugin_owned_error(
				"could not construct the native plugin cache path",
			)
		}
		delete(instance_dir)
		if err := os.write_entire_file(cache_path, library_data); err != nil {
			native_plugin_remove_cached_library(cache_path)
			delete(cache_path)
			return false, fmt.aprintf("could not write native plugin library: %v", err)
		}
		library_path = cache_path
		library_is_temporary = true
		if !worker_mode {
			when ODIN_OS == .Linux {
				library, library_loaded = native_plugin_load_library_linux(
					library_path,
					manifest.linux_deepbind,
				)
			} else {
				library, library_loaded = dynlib.load_library(library_path)
			}
		}
	}

	defer delete(library_path)
	if worker_mode {
		worker_process, worker_input, worker_output, worker_name, worker_ok, worker_error :=
			native_plugin_worker_start(library_path)
		if !worker_ok {
			if library_is_temporary {native_plugin_remove_cached_library(library_path)}
			return false, worker_error
		}
		if native_plugin_loader_find(service, worker_name) >= 0 {
			worker_plugin := Native_Plugin {
					worker_process = worker_process,
					worker_stdin   = worker_input,
					worker_stdout  = worker_output,
				}
			native_plugin_worker_stop(&worker_plugin)
			if library_is_temporary {native_plugin_remove_cached_library(library_path)}
			delete(worker_name)
			return false, native_plugin_owned_error("native worker name is already loaded")
		}
		plugin := Native_Plugin {
				id                   = strings.clone(manifest.id),
				name                 = strings.clone(manifest.name),
				version              = strings.clone(manifest.version),
				abi_name             = strings.clone(worker_name),
				description          = strings.clone(manifest.description),
				author               = strings.clone(manifest.author),
				archive_path         = strings.clone(package_path),
				library_path         = strings.clone(library_path),
				library_name         = strings.clone(library_relative_path),
				library_is_temporary = library_is_temporary,
				execution            = strings.clone(manifest.execution),
				worker_process       = worker_process,
				worker_stdin         = worker_input,
				worker_stdout        = worker_output,
				service_registry     = service.data_model.registry,
				http_service         = http_service,
			}
		delete(worker_name)
		for capability in manifest.capabilities {append(&plugin.capabilities, strings.clone(capability))}
		for class_name in manifest.classes {append(&plugin.classes, strings.clone(class_name))}
		for setting in manifest.settings {append(&plugin.settings, native_plugin_setting_clone(setting))}
		append(&service.plugins, plugin)
		return true, ""
	}
	if !library_loaded {
		message := fmt.aprintf("could not load native plugin library: %s", dynlib.last_error())
		if library_is_temporary {native_plugin_remove_cached_library(library_path)}
		return false, message
	}
	symbol, found := dynlib.symbol_address(library, "Kinemium_PluginEntry")
	if !found {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error(
			"native plugin library does not export Kinemium_PluginEntry",
		)
	}
	entry := cast(Native_Plugin_Entry)symbol
	desc := entry()
	if desc == nil ||
	   desc.size < u32(size_of(Native_Plugin_Desc)) ||
	   desc.abi_major != NATIVE_PLUGIN_ABI_MAJOR ||
	   desc.abi_minor > NATIVE_PLUGIN_ABI_MINOR ||
	   desc.name == nil ||
	   desc.start == nil {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error(
			"invalid or unsupported Kinemium native plugin ABI descriptor",
		)
	}

	plugin_name := string(desc.name)
	if plugin_name == "" ||
	   len(plugin_name) > 128 ||
	   native_plugin_loader_find(service, plugin_name) >= 0 {
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, native_plugin_owned_error(
			"native plugin name is empty, too long, or already loaded",
		)
	}

	service.active_plugin_id = strings.clone(manifest.id)
	service.active_plugin_settings = manifest.settings[:]
	service.callback_active = true
	service.starting_languages = manifest.languages[:]
	service.starting_files_path = files_path
	native_plugin_languages_add_syntax(manifest.languages[:])
	started := desc.start(service.native_context)
	service.starting_languages = nil
	service.starting_files_path = ""
	service.callback_active = false
	if !started {
		native_plugin_stopping(service, manifest.id)
		native_plugin_languages_remove_syntax(manifest.languages[:])
	}
	if !started && desc.stop != nil {
		service.callback_active = true
		desc.stop()
		service.callback_active = false
	}
	delete(service.active_plugin_id)
	service.active_plugin_id = ""
	service.active_plugin_settings = nil
	if !started {
		// plugin_name points into the plugin library, so build the error
		// message before unloading it.
		message := fmt.aprintf("native plugin %q failed to start", plugin_name)
		if service.data_model != nil {
			_ = Native_Physics_Backend_Clear_Owner(service.data_model.registry, manifest.id)
			native_plugin_release_owner(service, manifest.id)
		}
		native_plugin_cleanup_failed_load(library, library_path, library_is_temporary)
		return false, message
	}

	plugin := Native_Plugin {
			id                   = strings.clone(manifest.id),
			name                 = strings.clone(manifest.name),
			version              = strings.clone(manifest.version),
			abi_name             = strings.clone(plugin_name),
			description          = strings.clone(manifest.description),
			author               = strings.clone(manifest.author),
			archive_path         = strings.clone(package_path),
			library_path         = strings.clone(library_path),
			library_name         = strings.clone(library_relative_path),
			library_is_temporary = library_is_temporary,
			execution            = strings.clone(manifest.execution),
			files_path           = files_path,
			library              = library,
			desc                 = desc,
		}
	for capability in manifest.capabilities {
		append(&plugin.capabilities, strings.clone(capability))
	}
	for class_name in manifest.classes {
		append(&plugin.classes, strings.clone(class_name))
	}
	files_path_kept = true
	for language in manifest.languages {
		append(
			&plugin.languages,
			Native_Plugin_Language{strings.clone(language.name), strings.clone(language.entry)},
		)
	}
	for setting in manifest.settings {
		append(&plugin.settings, native_plugin_setting_clone(setting))
	}
	append(&service.plugins, plugin)
	if len(plugin.languages) > 0 {classes.code_syntax_revision += 1}
	return true, ""
}

NativePluginLoader_Active_ID :: proc(registry: ^Registry) -> string {
	if registry == nil {return ""}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return ""}
	service := cast(^NativePluginLoader)descriptor.object
	return service.active_plugin_id
}

native_plugin_loader_service :: proc(registry: ^Registry) -> ^NativePluginLoader {
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil {return nil}
	return cast(^NativePluginLoader)descriptor.object
}

native_plugin_release_owner :: proc(service: ^NativePluginLoader, id: string) {
	if service.data_model == nil || service.data_model.registry == nil {return}
	registry := service.data_model.registry
	if registry.native_plugin_released != nil {
		registry.native_plugin_released(registry.native_context, id)
	}
}

native_plugin_stopping :: proc(service: ^NativePluginLoader, id: string) {
	if service.data_model == nil || service.data_model.registry == nil {return}
	registry := service.data_model.registry
	if registry.native_plugin_stopping != nil {
		registry.native_plugin_stopping(registry.native_context, id)
	}
}

NativePluginLoader_Declares_Language :: proc(registry: ^Registry, id, name: string) -> bool {
	service := native_plugin_loader_service(registry)
	if service == nil {return false}
	if service.active_plugin_id == id {
		for language in service.starting_languages {if language.name == name {return true}}
	}
	for plugin in service.plugins {
		if plugin.id != id {continue}
		for language in plugin.languages {if language.name == name {return true}}
	}
	return false
}

NativePluginLoader_Has_In_Process :: proc(registry: ^Registry) -> bool {
	service := native_plugin_loader_service(registry)
	if service == nil {return false}
	for plugin in service.plugins {if plugin.desc != nil {return true}}
	return false
}

NativePluginLoader_Begin_Callback :: proc(registry: ^Registry, id: string) -> bool {
	service := native_plugin_loader_service(registry)
	if service == nil || service.callback_active {return false}
	for &plugin in service.plugins {
		if plugin.id != id || plugin.stopped {continue}
		service.active_plugin_id = strings.clone(plugin.id)
		service.active_plugin_settings = plugin.settings[:]
		service.callback_active = true
		return true
	}
	return false
}

NativePluginLoader_End_Callback :: proc(registry: ^Registry) {
	service := native_plugin_loader_service(registry)
	if service == nil {return}
	service.callback_active = false
	delete(service.active_plugin_id)
	service.active_plugin_id = ""
	service.active_plugin_settings = nil
}

native_plugin_loader_unload_at :: proc(service: ^NativePluginLoader, index: int) -> bool {
	if service == nil ||
	   service.callback_active ||
	   index < 0 ||
	   index >= len(service.plugins) {return false}
	plugin := &service.plugins[index]
	if plugin.worker_process.pid != 0 {
		native_plugin_worker_stop(plugin)
	} else if !plugin.stopped && plugin.desc != nil && plugin.desc.stop != nil {
		native_plugin_stopping(service, plugin.id)
		service.active_plugin_id = strings.clone(plugin.id)
		service.active_plugin_settings = plugin.settings[:]
		service.callback_active = true
		plugin.desc.stop()
		service.callback_active = false
		delete(service.active_plugin_id)
		service.active_plugin_id = ""
		service.active_plugin_settings = nil
		plugin.stopped = true
	}
	// Remove backend callbacks before unloading the code that owns them.
	_ = Native_Physics_Backend_Clear_Owner(plugin.service_registry, plugin.id)
	native_plugin_release_owner(service, plugin.id)
	if plugin.library != nil && !dynlib.unload_library(plugin.library) {
		fmt.eprintln("NativePluginLoader: failed to unload ", plugin.id, ": ", dynlib.last_error())
		return false
	}
	if plugin.library_is_temporary {
		native_plugin_remove_cached_library(plugin.library_path)
	}
	delete(plugin.id)
	delete(plugin.name)
	delete(plugin.version)
	delete(plugin.description)
	delete(plugin.author)
	delete(plugin.abi_name)
	delete(plugin.archive_path)
	delete(plugin.library_path)
	delete(plugin.library_name)
	if plugin.execution != "" {delete(plugin.execution)}
	for capability in plugin.capabilities {delete(capability)}
	delete(plugin.capabilities)
	for class_name in plugin.classes {delete(class_name)}
	delete(plugin.classes)
	native_plugin_languages_remove_syntax(plugin.languages[:])
	if len(plugin.languages) > 0 {classes.code_syntax_revision += 1}
	for language in plugin.languages {native_plugin_language_destroy(language)}
	delete(plugin.languages)
	delete(plugin.files_path)
	for &setting in plugin.settings {native_plugin_setting_destroy(&setting)}
	delete(plugin.settings)
	ordered_remove(&service.plugins, index)
	return true
}

NativePluginLoader_Update :: proc(registry: ^Registry, delta_seconds: f64) {
	if registry == nil {return}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^NativePluginLoader)descriptor.object
	if service.callback_active {return}
	for &plugin in service.plugins {
		if plugin.worker_process.pid != 0 {
			native_plugin_worker_update(&plugin, f64(delta_seconds))
			continue
		}
		if !plugin.stopped && plugin.desc != nil && plugin.desc.update != nil {
			service.active_plugin_id = strings.clone(plugin.id)
			service.active_plugin_settings = plugin.settings[:]
			service.callback_active = true
			plugin.desc.update(delta_seconds)
			service.callback_active = false
			delete(service.active_plugin_id)
			service.active_plugin_id = ""
			service.active_plugin_settings = nil
		}
	}
}

NativePluginLoader_Unload_All :: proc(registry: ^Registry) {
	if registry == nil {return}
	descriptor := Find_Service(registry, "NativePluginLoader")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^NativePluginLoader)descriptor.object
	for index := len(service.plugins) - 1; index >= 0; index -= 1 {
		_ = native_plugin_loader_unload_at(service, index)
	}
}

// Load one extension whose manifest metadata is embedded in the executable.
// The shared library itself remains a sibling file so $ORIGIN/@loader_path
// dependency resolution continues to work.
NativePluginLoader_Load_Embedded :: proc(
	registry: ^Registry,
	executable_dir, manifest_json, library_name: string,
) -> (
	bool,
	string,
) {
	if registry == nil || executable_dir == "" || manifest_json == "" || library_name == "" {
		return false, native_plugin_owned_error(
			"embedded native extension parameters are incomplete",
		)
	}
	object := Ensure_Service(registry, "NativePluginLoader")
	if object == nil {
		return false, native_plugin_owned_error("NativePluginLoader service is unavailable")
	}
	service := cast(^NativePluginLoader)object
	return native_plugin_loader_load(service, executable_dir, manifest_json, library_name)
}

// Load every extension archive in a supplied directory. Exported games and
// playtests call this before map deserialization so native classes exist first.
NativePluginLoader_Load_From_Directory :: proc(
	registry: ^Registry,
	root: string,
	skip_failures := false,
) -> (
	bool,
	string,
) {
	if registry == nil || root == "" || !os.is_directory(root) {
		return false, native_plugin_owned_error("native extension directory does not exist")
	}
	object := Ensure_Service(registry, "NativePluginLoader")
	if object == nil {
		return false, native_plugin_owned_error("NativePluginLoader service is unavailable")
	}
	service := cast(^NativePluginLoader)object
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {
		return false, native_plugin_owned_error("could not scan native extension directory")
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Load unpacked packages first. Marketplace installations may retain a ZIP
	// beside the extracted folder; preferring the folder avoids an unnecessary
	// copy and uses the actual shared library in place.
	for entry in entries {
		if !os.is_directory(entry.fullpath) {continue}
		manifest, valid, manifest_error := native_plugin_directory_manifest(entry.fullpath)
		if !valid {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		if native_plugin_loader_find(service, manifest.id) >= 0 {
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		platform_warning := native_plugin_archive_warning(entry.fullpath, manifest)
		if platform_warning != "" {
			fmt.eprintf(
				"[NativePluginLoader] skipped %s on %s: %s\n",
				manifest.id,
				native_plugin_current_platform(),
				platform_warning,
			)
			delete(platform_warning)
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		delete(platform_warning)
		id := strings.clone(manifest.id)
		native_plugin_manifest_destroy(&manifest)
		loaded, load_error := native_plugin_loader_load(service, entry.fullpath)
		if !loaded {
			message := fmt.aprintf("could not load bundled extension %s: %s", id, load_error)
			delete(id)
			delete(load_error)
			if skip_failures {
				fmt.eprintf("[NativePluginLoader] %s; continuing without it\n", message)
				delete(message)
				continue
			}
			return false, message
		}
		delete(id)
		if load_error != "" {delete(load_error)}
		fmt.eprintf("[NativePluginLoader] loaded bundled extension %s\n", entry.name)
	}
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, valid, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !valid {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		if native_plugin_loader_find(service, manifest.id) >= 0 {
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		platform_warning := native_plugin_archive_warning(entry.fullpath, manifest)
		if platform_warning != "" {
			fmt.eprintf(
				"[NativePluginLoader] skipped %s on %s: %s\n",
				manifest.id,
				native_plugin_current_platform(),
				platform_warning,
			)
			delete(platform_warning)
			native_plugin_manifest_destroy(&manifest)
			continue
		}
		delete(platform_warning)
		id := strings.clone(manifest.id)
		native_plugin_manifest_destroy(&manifest)
		loaded, load_error := native_plugin_loader_load(service, entry.fullpath)
		if !loaded {
			message := fmt.aprintf("could not load bundled extension %s: %s", id, load_error)
			delete(id)
			delete(load_error)
			if skip_failures {
				fmt.eprintf("[NativePluginLoader] %s; continuing without it\n", message)
				delete(message)
				continue
			}
			return false, message
		}
		delete(id)
		if load_error != "" {delete(load_error)}
		fmt.eprintf("[NativePluginLoader] loaded bundled extension %s\n", entry.name)
	}
	return true, ""
}

// Resolve and load the runtime's sibling extensions directory. An explicit
// directory is treated as required; the default executable-relative directory
// is optional so ordinary engine launches still work without bundled plugins.
NativePluginLoader_Load_Startup :: proc(
	registry: ^Registry,
	explicit_root: string = "",
	use_executable_sibling := true,
	skip_failures := false,
) -> (
	bool,
	string,
) {
	if registry ==
	   nil {return false, native_plugin_owned_error("engine service registry is unavailable")}

	payload, payload_ok := Payload_Read_Self()
	if payload_ok {
		defer delete(payload.native_extensions)
		if len(payload.native_extensions) > 0 {
			executable_path, executable_error := os.get_executable_path(context.allocator)
			if executable_error != nil {
				return false, native_plugin_owned_error(
					"could not resolve the executable path for bundled native extensions",
				)
			}
			defer delete(executable_path)
			executable_dir := strings.clone(filepath.dir(executable_path))
			defer delete(executable_dir)
			for extension in payload.native_extensions {
				loaded, load_error := NativePluginLoader_Load_Embedded(
					registry,
					executable_dir,
					extension.manifest_json,
					extension.library_name,
				)
				if !loaded {
					message := fmt.aprintf(
						"could not load exported native extension %s: %s",
						extension.library_name,
						load_error,
					)
					delete(load_error)
					return false, message
				}
				if load_error != "" {delete(load_error)}
			}
		}
	}

	// Global extension directories are inventories only. A project explicitly
	// opts into the packages it uses through .kinemium/native-extensions.json.
	// Explicit roots remain supported for playtests and development tooling.
	_ = use_executable_sibling
	if explicit_root == "" {return true, ""}
	if !os.is_directory(explicit_root) {
		return false, fmt.aprintf("native extension directory does not exist: %s", explicit_root)
	}
	return NativePluginLoader_Load_From_Directory(registry, explicit_root, skip_failures)
}

native_plugin_loader_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^NativePluginLoader)object
	for index := len(service.plugins) - 1; index >= 0; index -= 1 {
		_ = native_plugin_loader_unload_at(service, index)
	}
	native_extension_clear_status(service)
	delete(service.project_extensions)
	delete(service.plugins)
	classes.Object_Destroy(object)
	free(service)
}

native_plugin_loader_marketplace_package :: proc(id: string) -> string {
	id_component, id_ok := packages_safe_component(id)
	if !id_ok {return ""}
	defer delete(id_component)

	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return ""}
	defer delete(root)
	extension_dir, directory_err := filepath.join([]string{root, id_component}, context.allocator)
	if directory_err != nil {return ""}
	defer delete(extension_dir)
	info_path, info_err := filepath.join(
		[]string{extension_dir, NATIVE_PLUGIN_MARKETPLACE_INFO_FILE},
		context.allocator,
	)
	if info_err != nil {return ""}
	defer delete(info_path)

	data, read_err := os.read_entire_file(info_path, context.allocator)
	if read_err != nil {return ""}
	defer delete(data)
	if len(data) == 0 || len(data) > 512 {return ""}
	return strings.clone(string(data))
}

native_plugin_loader_push_plugin_record :: proc(
	L: ^vm.State,
	manifest: Native_Plugin_Manifest,
	path, warning, marketplace_package: string,
	loaded, project_enabled: bool,
) {
	vm.NewTable(L, 0, 20)
	vm.PushString(L, manifest.id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, manifest.name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, marketplace_package)
	vm.SetField(L, -2, "MarketplacePackage")
	vm.PushString(L, manifest.version)
	vm.SetField(L, -2, "Version")
	vm.PushString(L, manifest.description)
	vm.SetField(L, -2, "Description")
	vm.PushString(L, manifest.author)
	vm.SetField(L, -2, "Author")
	vm.PushString(L, manifest.icon)
	vm.SetField(L, -2, "Icon")
	vm.PushString(L, path)
	vm.SetField(L, -2, "Path")
	vm.PushString(L, native_plugin_platform_library(manifest))
	vm.SetField(L, -2, "Library")
	vm.PushString(L, warning)
	vm.SetField(L, -2, "Warning")
	vm.PushString(L, manifest.execution)
	vm.SetField(L, -2, "Execution")
	vm.PushBoolean(L, loaded)
	vm.SetField(L, -2, "Loaded")
	vm.PushBoolean(L, project_enabled)
	vm.SetField(L, -2, "Enabled")
	vm.PushBoolean(L, project_enabled)
	vm.SetField(L, -2, "ProjectEnabled")
	missing_library :=
		strings.contains(warning, "does not declare") ||
		strings.contains(warning, "is missing its")
	vm.PushBoolean(L, missing_library)
	vm.SetField(L, -2, "MissingLibrary")
	vm.NewTable(L, len(manifest.capabilities), 0)
	for capability, index in manifest.capabilities {
		vm.PushString(L, capability)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Capabilities")
	vm.NewTable(L, len(manifest.classes), 0)
	for class_name, index in manifest.classes {
		vm.PushString(L, class_name)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Classes")
	vm.NewTable(L, len(manifest.languages), 0)
	for language, index in manifest.languages {
		vm.PushString(L, language.name)
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Languages")
	vm.NewTable(L, len(manifest.settings), 0)
	for setting, index in manifest.settings {
		vm.NewTable(L, 0, 10)
		vm.PushString(L, setting.key)
		vm.SetField(L, -2, "Key")
		vm.PushString(L, setting.label)
		vm.SetField(L, -2, "Label")
		vm.PushString(L, setting.description)
		vm.SetField(L, -2, "Description")
		vm.PushString(L, setting.kind)
		vm.SetField(L, -2, "Type")
		vm.PushNumber(L, setting.minimum)
		vm.SetField(L, -2, "Min")
		vm.PushNumber(L, setting.maximum)
		vm.SetField(L, -2, "Max")
		vm.PushNumber(L, setting.step)
		vm.SetField(L, -2, "Step")
		native_plugin_setting_push_default(L, setting)
		vm.SetField(L, -2, "Default")
		native_plugin_setting_push_current(L, manifest.id, setting)
		vm.SetField(L, -2, "Value")
		vm.NewTable(L, len(setting.options), 0)
		for option, option_index in setting.options {
			vm.PushString(L, option)
			vm.RawSetIndex(L, -2, option_index + 1)
		}
		vm.SetField(L, -2, "Options")
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "Settings")
}

native_plugin_loader_push_plugin_list :: proc(L: ^vm.State, service: ^NativePluginLoader) -> bool {
	registry := service.service.data_model.registry
	project_path := native_plugin_active_project_path(registry)
	defer if project_path != "" {delete(project_path)}
	project_ids, project_ids_ok := native_plugin_project_enabled_ids(project_path)
	_ = project_ids_ok
	defer {
		for id in project_ids {delete(id)}
		delete(project_ids)
	}
	root, root_ok := native_plugin_extensions_directory()
	if !root_ok {return false}
	defer delete(root)
	entries, read_err := os.read_directory_by_path(root, -1, context.allocator)
	if read_err != nil {return false}
	defer os.file_info_slice_delete(entries, context.allocator)

	// Keep the editor-facing path as the original package ZIP. Export and
	// playtest services consume this package and unpack it into runtime folders.
	vm.NewTable(L, len(entries), 0)
	output_index := 0
	for entry in entries {
		if entry.type != .Regular || !strings.has_suffix(entry.name, ".zip") {continue}
		manifest, manifest_ok, manifest_error := native_plugin_archive_manifest(entry.fullpath)
		if !manifest_ok {
			if manifest_error != "" {delete(manifest_error)}
			continue
		}
		if manifest_error != "" {delete(manifest_error)}
		warning := native_plugin_archive_warning(entry.fullpath, manifest)
		marketplace_package := native_plugin_loader_marketplace_package(manifest.id)
		loaded := service != nil && native_plugin_loader_find(service, manifest.id) >= 0
		project_enabled := native_plugin_project_is_enabled(project_ids[:], manifest.id)
		native_plugin_loader_push_plugin_record(
			L,
			manifest,
			entry.fullpath,
			warning,
			marketplace_package,
			loaded,
			project_enabled,
		)
		if marketplace_package != "" {delete(marketplace_package)}
		vm.RawSetIndex(L, -2, output_index + 1)
		output_index += 1
		native_plugin_manifest_destroy(&manifest)
		delete(warning)
	}
	return true
}

native_plugin_loader_internal_access :: proc(L: ^vm.State) -> bool {
	return vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_SECURITY_ADMIN)
}

native_plugin_loader_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	if !native_plugin_loader_internal_access(L) {return false}
	switch key {
	case "Load",
	     "LoadNativePlugin",
	     "Unload",
	     "UnloadNativePlugin",
	     "UnloadAll",
	     "GetLoadedPlugins",
	     "GetNativePlugins",
	     "GetPackagePlatforms",
	     "GetScriptLanguages",
	     "GetScriptLanguagesRevision",
	     "GetExtensionDirectory",
	     "SetProjectPluginEnabled",
	     "GetProjectStatus",
	     "ReviewPlugin",
	     "ApproveProjectPlugin",
	     "RetryProjectPlugin",
	     "UninstallPlugin",
	     "InspectPackage",
	     "ImportPackage",
	     "GetPluginSetting",
	     "SetPluginSetting":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

native_plugin_loader_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	if !native_plugin_loader_internal_access(L) {
		return vm.RaiseError(L, "NativePluginLoader requires Internal security capability"), true
	}
	service := cast(^NativePluginLoader)object
	switch method {
	case "Load", "LoadNativePlugin":
		ok, err := native_plugin_loader_load(service, vm.ArgString(L, 2))
		vm.PushBoolean(L, ok)
		vm.PushString(L, err)
		delete(err)
		return 2, true
	case "Unload", "UnloadNativePlugin":
		name := vm.ArgString(L, 2)
		index := native_plugin_loader_find(service, name)
		if index < 0 {return native_plugin_loader_error(L, "native plugin is not loaded")}
		vm.PushBoolean(L, native_plugin_loader_unload_at(service, index))
		return 1, true
	case "UnloadAll":
		all_unloaded := true
		for index := len(service.plugins) - 1; index >= 0; index -= 1 {
			if !native_plugin_loader_unload_at(service, index) {all_unloaded = false}
		}
		vm.PushBoolean(L, all_unloaded)
		return 1, true
	case "GetLoadedPlugins":
		vm.NewTable(L, len(service.plugins), 0)
		for plugin, index in service.plugins {
			vm.NewTable(L, 0, 8)
			vm.PushString(L, plugin.id)
			vm.SetField(L, -2, "Id")
			vm.PushString(L, plugin.name)
			vm.SetField(L, -2, "Name")
			vm.PushString(L, plugin.version)
			vm.SetField(L, -2, "Version")
			vm.PushString(L, plugin.archive_path)
			vm.SetField(L, -2, "Path")
			vm.PushString(L, plugin.library_name)
			vm.SetField(L, -2, "Library")
			vm.PushString(L, plugin.execution)
			vm.SetField(L, -2, "Execution")
			vm.NewTable(L, len(plugin.capabilities), 0)
			for capability, capability_index in plugin.capabilities {
				vm.PushString(L, capability)
				vm.RawSetIndex(L, -2, capability_index + 1)
			}
			vm.SetField(L, -2, "Capabilities")
			vm.NewTable(L, len(plugin.classes), 0)
			for class_name, class_index in plugin.classes {
				vm.PushString(L, class_name)
				vm.RawSetIndex(L, -2, class_index + 1)
			}
			vm.SetField(L, -2, "Classes")
			vm.NewTable(L, len(plugin.languages), 0)
			for language, language_index in plugin.languages {
				vm.PushString(L, language.name)
				vm.RawSetIndex(L, -2, language_index + 1)
			}
			vm.SetField(L, -2, "Languages")
			vm.RawSetIndex(L, -2, index + 1)
		}
		return 1, true
	case "GetNativePlugins":
		if !native_plugin_loader_push_plugin_list(L, service) {
			return vm.RaiseError(L, "could not scan the native extensions directory"), true
		}
		return 1, true
	case "GetPackagePlatforms":
		manifest, valid, manifest_error := native_plugin_package_manifest(vm.ArgString(L, 2))
		defer delete(manifest_error)
		if !valid {return vm.RaiseError(L, manifest_error), true}
		defer native_plugin_manifest_destroy(&manifest)
		platforms := native_extension_platforms(manifest)
		vm.NewTable(L, len(platforms), 0)
		for platform, index in platforms {
			vm.PushString(L, platform)
			vm.RawSetIndex(L, -2, index + 1)
		}
		return 1, true
	case "GetExtensionDirectory":
		root, ok := native_plugin_extensions_directory()
		if !ok {return vm.RaiseError(L, "could not create the native extensions directory"), true}
		vm.PushString(L, root)
		delete(root)
		return 1, true
	case "SetProjectPluginEnabled":
		plugin_id := vm.ArgString(L, 2)
		if !vm.IsBoolean(L, 3) {
			return vm.RaiseError(
					L,
					"SetProjectPluginEnabled expects an extension ID and a boolean",
				),
				true
		}
		message := native_extension_set_project_enabled(
			service,
			L,
			plugin_id,
			vm.ArgBoolean(L, 3),
			vm.ArgOptionalString(L, 4, ""),
		)
		vm.PushBoolean(L, message == "")
		vm.PushString(L, message)
		return 2, true
	case "GetScriptLanguages":
		native_plugin_languages_push(L, service)
		return 1, true
	case "GetScriptLanguagesRevision":
		vm.PushNumber(L, f64(classes.code_syntax_revision))
		return 1, true
	case "GetProjectStatus":
		native_extension_push_status(L, service)
		return 1, true
	case "ReviewPlugin":
		if message := native_extension_push_review(L, service, vm.ArgString(L, 2)); message != "" {
			vm.PushNil(L)
			vm.PushString(L, message)
			return 2, true
		}
		return 1, true
	case "ApproveProjectPlugin", "RetryProjectPlugin":
		plugin_id := vm.ArgString(L, 2)
		project_path := native_plugin_active_project_path(service.service.data_model.registry)
		defer delete(project_path)
		message := ""
		if native_extension_find(service, plugin_id) < 0 {
			message = "This project doesn't use that extension."
		} else if method == "ApproveProjectPlugin" {
			message = native_extension_approve(
				project_path,
				plugin_id,
				vm.ArgString(L, 3),
			)
		}
		if message == "" {message = native_extension_run(service, L, project_path, plugin_id)}
		vm.PushBoolean(L, message == "")
		vm.PushString(L, message)
		return 2, true
	case "UninstallPlugin":
		message := native_extension_uninstall(service, vm.ArgString(L, 2))
		vm.PushBoolean(L, message == "")
		vm.PushString(L, message)
		return 2, true
	case "InspectPackage":
		if message := native_extension_push_package(L, vm.ArgString(L, 2)); message != "" {
			vm.PushNil(L)
			vm.PushString(L, message)
			return 2, true
		}
		return 1, true
	case "ImportPackage":
		message := native_extension_import(service, L, vm.ArgString(L, 2), vm.ArgString(L, 3))
		vm.PushBoolean(L, message == "")
		vm.PushString(L, message)
		return 2, true
	case "GetPluginSetting", "SetPluginSetting":
		plugin_id := vm.ArgString(L, 2)
		setting_key := vm.ArgString(L, 3)
		archive_path, resolved, resolve_error := native_plugin_loader_resolve_archive(plugin_id)
		if !resolved {
			vm.PushNil(L)
			vm.PushString(L, resolve_error)
			delete(resolve_error)
			return 2, true
		}
		defer delete(archive_path)
		manifest, manifest_ok, manifest_error := native_plugin_package_manifest(archive_path)
		if !manifest_ok {
			vm.PushNil(L)
			vm.PushString(L, manifest_error)
			delete(manifest_error)
			return 2, true
		}
		if manifest_error != "" {delete(manifest_error)}
		setting_index := -1
		for setting, index in manifest.settings {
			if setting.key == setting_key {setting_index = index; break}
		}
		if setting_index < 0 {
			native_plugin_manifest_destroy(&manifest)
			vm.PushNil(L)
			vm.PushString(L, "the extension does not declare this setting")
			return 2, true
		}
		setting := manifest.settings[setting_index]
		if method == "GetPluginSetting" {
			native_plugin_setting_push_current(L, manifest.id, setting)
			native_plugin_manifest_destroy(&manifest)
			vm.PushString(L, "")
			return 2, true
		}
		stored, store_error := native_plugin_setting_store_from_lua(L, manifest.id, setting, 4)
		native_plugin_manifest_destroy(&manifest)
		vm.PushBoolean(L, stored)
		vm.PushString(L, store_error)
		delete(store_error)
		return 2, true
	}
	return 0, false
}

Register_NativePluginLoader_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&NativePluginLoader_Class,
		native_plugin_loader_construct,
		native_plugin_loader_destroy,
		creatable = false,
		get = native_plugin_loader_get,
		namecall = native_plugin_loader_namecall,
		methods = []string {
			"Load",
			"LoadNativePlugin",
			"Unload",
			"UnloadNativePlugin",
			"UnloadAll",
			"GetLoadedPlugins",
			"GetNativePlugins",
			"GetPackagePlatforms",
			"GetScriptLanguages",
			"GetScriptLanguagesRevision",
			"GetExtensionDirectory",
			"SetProjectPluginEnabled",
			"GetProjectStatus",
			"ReviewPlugin",
			"ApproveProjectPlugin",
			"RetryProjectPlugin",
			"UninstallPlugin",
			"GetPluginSetting",
			"SetPluginSetting",
		},
	)
}
