package classes

import vm "../vm"
import "core:fmt"
import "core:strings"

SCRIPT_LANGUAGE_LUAU :: "Luau"
SCRIPT_LANGUAGE_NAME_MAX :: 64

Script_Language :: struct {
	name:        string,
	assistant:   i32,
	export:      proc(language: ^Script_Language, object: ^Object) -> (string, bool),
	compile:     proc(language: ^Script_Language, object: ^Object) -> bool,
	start:       proc(language: ^Script_Language, object: ^Object) -> bool,
	push_module: proc(language: ^Script_Language, L: ^vm.State, object: ^Object) -> bool,
	reload:      proc(language: ^Script_Language, script: u64, object: ^Object) -> bool,
	stop:        proc(language: ^Script_Language, script: u64),
}

Script_Language_Name_Valid :: proc(name: string) -> bool {
	if name == "" || len(name) > SCRIPT_LANGUAGE_NAME_MAX {return false}
	for character in name {
		switch character {
		case 'a' ..= 'z', 'A' ..= 'Z', '0' ..= '9', '_', '-', '+', '#', '.':
		case:
			return false
		}
	}
	return true
}

Script_Language_Find :: proc(registry: ^Registry, name: string) -> ^Script_Language {
	if registry == nil {return nil}
	for language in registry.script_languages {
		if language.name == name {return language}
	}
	return nil
}

Script_Language_Name :: proc(common: ^Script_Common) -> string {
	if common == nil || common.language == "" {return SCRIPT_LANGUAGE_LUAU}
	return common.language
}

Script_Language_For :: proc(
	registry: ^Registry,
	object: ^Object,
	common: ^Script_Common,
) -> (
	language: ^Script_Language,
	err: string,
) {
	if common.remote_source {
		return nil, fmt.aprintf(
			"%s was sent by the server, and only Luau scripts can come from a server",
			Get_Full_Name(object),
		)
	}
	language = Script_Language_Find(registry, common.language)
	if language == nil {
		return nil, fmt.aprintf(
			"%s is written in %s, but no loaded extension adds that language",
			Get_Full_Name(object),
			common.language,
		)
	}
	return language, ""
}

Script_Language_Compile :: proc(
	registry: ^Registry,
	object: ^Object,
	common: ^Script_Common,
) -> (
	ok: bool,
	err: string,
) {
	language: ^Script_Language
	language, err = Script_Language_For(registry, object, common)
	if language == nil {return false, err}
	return language->compile(object), ""
}

Script_Language_Start :: proc(
	registry: ^Registry,
	object: ^Object,
	common: ^Script_Common,
) -> (
	ok: bool,
	err: string,
) {
	language: ^Script_Language
	language, err = Script_Language_For(registry, object, common)
	if language == nil {return false, err}
	return language->compile(object) && language->start(object), ""
}

Script_Language_Push_Module :: proc(
	registry: ^Registry,
	L: ^vm.State,
	object: ^Object,
	common: ^Script_Common,
) -> (
	ok: bool,
	err: string,
) {
	language: ^Script_Language
	language, err = Script_Language_For(registry, object, common)
	if language == nil {return false, err}
	if !language->compile(object) || !language->push_module(L, object) {
		return false, fmt.aprintf("%s could not be loaded", Get_Full_Name(object))
	}
	return true, ""
}

Script_Language_Stop :: proc(common: ^Script_Common) {
	if common == nil || common.language_active == nil {return}
	language, script := common.language_active, common.language_script
	common.language_active, common.language_script, common.language_object = nil, 0, nil
	language->stop(script)
}

Script_Common_Set_Language :: proc(L: ^vm.State, common: ^Script_Common, name: string) -> bool {
	if common == nil {return false}
	resolved := name
	if resolved == SCRIPT_LANGUAGE_LUAU {resolved = ""}
	if resolved != "" && !Script_Language_Name_Valid(resolved) {return false}
	if common.language == resolved {return true}
	Script_Reset(L, common)
	delete(common.language)
	common.language = strings.clone(resolved)
	common.source_revision += 1
	return true
}

Require_Resolve_Path :: proc(registry: ^Registry, caller: ^Object, path: string) -> ^Object {
	switch {
	case strings.has_prefix(path, "./"), strings.has_prefix(path, "../"):
		if caller == nil {return nil}
		return require_walk_children(caller.parent, path, relative = true)
	case strings.has_prefix(path, "@self/"):
		return require_walk_children(caller, path[len("@self/"):])
	case strings.has_prefix(path, "@game/"):
		if registry == nil || registry.data_model == nil {return nil}
		return require_walk_children(cast(^Object)registry.data_model, path[len("@game/"):])
	}
	return nil
}

Script_Language_Export :: proc(
	registry: ^Registry,
	object: ^Object,
	common: ^Script_Common,
) -> (
	source: string,
	ok: bool,
	err: string,
) {
	language := Script_Language_Find(registry, common.language)
	if language != nil && language.export != nil && !common.remote_source {
		source, ok = language.export(language, object)
		return
	}
	ok, err = Script_Language_Compile(registry, object, common)
	if ok {source = strings.clone(common.source)}
	return
}
