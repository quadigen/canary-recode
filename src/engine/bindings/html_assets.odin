package kineffi

import "base:runtime"
import "core:strings"

html_embedded_registered := false

when ODIN_OS != .JS && !#config(KINE_ANDROID, false) {
	when #exists("../assets/monaco/vs/loader.js") {
		MONACO_ROOT_FILES := #load_directory("../assets/monaco")
		MONACO_VS_FILES := #load_directory("../assets/monaco/vs")
		MONACO_ASSETS_FILES := #load_directory("../assets/monaco/vs/assets")
		MONACO_BASIC_LANGUAGES_FILES := #load_directory("../assets/monaco/vs/basic-languages")
		MONACO_EDITOR_FILES := #load_directory("../assets/monaco/vs/editor")
		MONACO_LANGUAGE_CSS_FILES := #load_directory("../assets/monaco/vs/language/css")
		MONACO_LANGUAGE_HTML_FILES := #load_directory("../assets/monaco/vs/language/html")
		MONACO_LANGUAGE_JSON_FILES := #load_directory("../assets/monaco/vs/language/json")
		MONACO_LANGUAGE_TYPESCRIPT_FILES := #load_directory(
			"../assets/monaco/vs/language/typescript",
		)
	}
}

html_register_bytes :: proc(path: string, data: []u8) -> bool {
	if len(data) == 0 {return false}
	name := strings.clone_to_cstring(path)
	defer delete(name)
	return Kine_Html_Register_Embedded_File(name, raw_data(data), u64(len(data)))
}

html_register_directory :: proc(prefix: string, files: []runtime.Load_Directory_File) {
	for file in files {
		path := strings.concatenate({prefix, file.name})
		html_register_bytes(path, file.data)
		delete(path)
	}
}

Kine_Html_Ensure_Embedded :: proc() -> bool {
	if html_embedded_registered {return Kine_Html_Available()}
	html_embedded_registered = true
	when ODIN_OS != .JS && !#config(KINE_ANDROID, false) {
		when #exists("../assets/monaco/vs/loader.js") {
			html_register_directory("monaco/", MONACO_ROOT_FILES)
			html_register_directory("monaco/vs/", MONACO_VS_FILES)
			html_register_directory("monaco/vs/assets/", MONACO_ASSETS_FILES)
			html_register_directory(
				"monaco/vs/basic-languages/",
				MONACO_BASIC_LANGUAGES_FILES,
			)
			html_register_directory("monaco/vs/editor/", MONACO_EDITOR_FILES)
			html_register_directory("monaco/vs/language/css/", MONACO_LANGUAGE_CSS_FILES)
			html_register_directory("monaco/vs/language/html/", MONACO_LANGUAGE_HTML_FILES)
			html_register_directory("monaco/vs/language/json/", MONACO_LANGUAGE_JSON_FILES)
			html_register_directory(
				"monaco/vs/language/typescript/",
				MONACO_LANGUAGE_TYPESCRIPT_FILES,
			)
		}
		when #exists("../assets/monaco-kinemium.js") {
			html_register_bytes("kinemium-monaco.js", #load("../assets/monaco-kinemium.js"))
		}
	}
	return Kine_Html_Available()
}
