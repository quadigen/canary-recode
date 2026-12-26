package main

import kineffi "../src/engine/bindings"
import "core:fmt"

main :: proc() {
	plain := kineffi.Kine_Skia_Surface_MeasureText("pasta", 16, nil)
	assert(plain > 0)
	for text in ([]cstring{"caf\xe9 pasta", "\xff", "pasta\xf0\x9f", "\xc0\x80pasta", "\xed\xa0\x80"}) {
		width := kineffi.Kine_Skia_Surface_MeasureText(text, 16, nil)
		assert(width > 0 && width < plain * 10)
	}
	assert(kineffi.Kine_Skia_Surface_MeasureText("caf\xc3\xa9", 16, nil) > 0)
	fmt.println("text_invalid_utf8_smoke passed")
}
