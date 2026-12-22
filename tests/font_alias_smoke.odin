package main

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import "core:fmt"
import "core:os"

SAMPLE :: "The quick brown fox jumps over 0123456789"

main :: proc() {
	compared := 0
	loaded := 0
	worst: f32 = 0
	worst_name := ""
	for &alias in classes.BUILTIN_FONT_ALIASES {
		variable, ok := classes.TextLabel_Find_Builtin_Font(alias.variable)
		if !ok {
			fmt.eprintln("missing variable font", alias.variable)
			os.exit(1)
		}
		face, found := classes.TextLabel_Load_Builtin_Typeface(alias.name)
		if !found || face == nil {
			fmt.eprintln("alias failed to load", alias.name)
			os.exit(1)
		}
		loaded += 1
		tags: [len(alias.axes)]u32
		values: [len(alias.axes)]f32
		for i in 0 ..< int(alias.axis_count) {
			tags[i] = alias.axes[i].tag
			values[i] = alias.axes[i].value
		}
		varied := kineffi.Kine_Skia_Typeface_LoadFromMemoryWithVariation(
			&variable[0],
			uintptr(len(variable)),
			&tags[0],
			&values[0],
			alias.axis_count,
		)
		varied_width := kineffi.Kine_Skia_Typeface_MeasureText(varied, SAMPLE, 100)
		if static_data, has_static := classes.TextLabel_Find_Builtin_Font(alias.name); has_static {
			static_face := kineffi.Kine_Skia_Typeface_LoadFromMemory(&static_data[0], uintptr(len(static_data)))
			static_width := kineffi.Kine_Skia_Typeface_MeasureText(static_face, SAMPLE, 100)
			diff := abs(static_width - varied_width) / max(static_width, 1)
			if diff > worst {
				worst = diff
				worst_name = alias.name
			}
			compared += 1
			kineffi.Kine_Skia_Typeface_Destroy(static_face)
		}
		kineffi.Kine_Skia_Typeface_Destroy(varied)
		kineffi.Kine_Skia_Typeface_Destroy(face)
	}
	plain_data, _ := classes.TextLabel_Find_Builtin_Font("SourceSans3-VariableFont_wght.ttf")
	plain := kineffi.Kine_Skia_Typeface_LoadFromMemory(&plain_data[0], uintptr(len(plain_data)))
	bold, _ := classes.TextLabel_Load_Builtin_Typeface("SourceSans3-Black.ttf")
	plain_width := kineffi.Kine_Skia_Typeface_MeasureText(plain, SAMPLE, 100)
	bold_width := kineffi.Kine_Skia_Typeface_MeasureText(bold, SAMPLE, 100)
	fmt.println("aliases loaded", loaded, "compared with static", compared)
	fmt.printfln("worst width difference %.3f%% (%s)", worst * 100, worst_name)
	fmt.println("SourceSans3 default width", plain_width, "black width", bold_width)
	if bold_width <= plain_width * 1.02 {
		fmt.eprintln("variation axes were not applied")
		os.exit(1)
	}
	if worst > 0.01 {
		fmt.eprintln("alias metrics differ from static fonts")
		os.exit(1)
	}
	fmt.println("FONT_ALIAS_SMOKE_PASSED")
}
