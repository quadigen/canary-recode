#+build !js
package services

import classes "../classes"
import vm "../vm"
import "core:encoding/json"
import "core:strings"

Native_Plugin_Language :: struct {
	name:  string,
	entry: string,
}

@(private = "file")
language_suffix_valid :: proc(suffix: string) -> bool {
	if len(suffix) < 2 || len(suffix) > 32 || suffix[0] != '.' {return false}
	for i in 1 ..< len(suffix) {
		switch suffix[i] {
		case 'a' ..= 'z', '0' ..= '9', '_', '-', '+':
		case '.':
			if suffix[i - 1] == '.' || i == len(suffix) - 1 {return false}
		case:
			return false
		}
	}
	for reserved in ([?]string{".luau", ".lua", ".json", ".kine", ".zip"}) {
		if strings.has_suffix(suffix, reserved) {return false}
	}
	return true
}

@(private = "file")
language_class_valid :: proc(class: string) -> bool {
	return class == "Script" || class == "LocalScript" || class == "ModuleScript"
}

native_plugin_parse_language :: proc(
	value: json.Value,
) -> (
	language: Native_Plugin_Language,
	problem: string,
) {
	object, is_object := value.(json.Object)
	name := native_plugin_json_string(object["name"])
	if !is_object ||
	   !classes.Script_Language_Name_Valid(name) ||
	   strings.equal_fold(name, classes.SCRIPT_LANGUAGE_LUAU) {
		return {}, "every languages entry needs a name made of letters, digits, or _ - + # . that is not Luau"
	}
	if files, present := object["files"]; present {
		by_class, is_map := files.(json.Object)
		if !is_map {return {}, "a language's files must map Script, LocalScript and ModuleScript to file endings"}
		for class, suffix in by_class {
			if !language_class_valid(class) || !language_suffix_valid(native_plugin_json_string(suffix)) {
				return {}, "a language's files must map Script, LocalScript and ModuleScript to file endings"
			}
			for other, other_suffix in by_class {
				if other != class &&
				   native_plugin_json_string(other_suffix) == native_plugin_json_string(suffix) {
					return {}, "a language can't use one file ending for two kinds of script"
				}
			}
		}
	}
	if templates, present := object["templates"]; present {
		by_class, is_map := templates.(json.Object)
		if !is_map {return {}, "a language's templates must map script classes to text"}
		for class, template in by_class {
			text, is_text := template.(json.String)
			if !language_class_valid(class) || !is_text || len(text) > 64 * 1024 {
				return {}, "a language's templates must map script classes to text"
			}
		}
	}
	if syntax, present := object["syntax"]; present {
		parsed, syntax_problem := classes.code_syntax_parse(name, syntax)
		if syntax_problem != "" {return {}, syntax_problem}
		classes.code_syntax_destroy(parsed)
	}
	entry, marshal_error := json.marshal(value)
	if marshal_error != nil {return {}, "a language could not be read"}
	return {strings.clone(name), string(entry)}, ""
}

native_plugin_language_destroy :: proc(language: Native_Plugin_Language) {
	delete(language.name)
	delete(language.entry)
}

native_plugin_languages_add_syntax :: proc(languages: []Native_Plugin_Language) {
	for language in languages {
		value, parse_error := json.parse(transmute([]u8)language.entry, parse_integers = false)
		if parse_error != nil {continue}
		defer json.destroy_value(value)
		object, _ := value.(json.Object)
		syntax, present := object["syntax"]
		if !present {continue}
		parsed, problem := classes.code_syntax_parse(language.name, syntax)
		if problem == "" {classes.code_syntax_add(parsed)}
	}
}

native_plugin_languages_remove_syntax :: proc(languages: []Native_Plugin_Language) {
	for language in languages {classes.code_syntax_remove(language.name)}
}

native_plugin_languages_push :: proc(L: ^vm.State, service: ^NativePluginLoader) {
	vm.NewTable(L)
	registry := service.data_model != nil ? service.data_model.registry : nil
	index := 0
	for plugin in service.plugins {
		for language in plugin.languages {
			vm.NewTable(L, 0, 4)
			vm.PushString(L, language.name)
			vm.SetField(L, -2, "Name")
			vm.PushString(L, plugin.id)
			vm.SetField(L, -2, "Extension")
			vm.PushString(L, language.entry)
			vm.SetField(L, -2, "Info")
			if registry != nil && registry.classes != nil {
				found := classes.Script_Language_Find(registry.classes, language.name)
				if found != nil && found.assistant > 0 {
					vm.PushRegistryReference(L, found.assistant)
					vm.SetField(L, -2, "Assist")
				}
			}
			index += 1
			vm.RawSetIndex(L, -2, index)
		}
	}
}
