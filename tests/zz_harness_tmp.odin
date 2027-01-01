package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"

failed := 0

run :: proc(v: ^vm.VM, source, name: string) {
	if strings.trim_space(source) == "" {return}
	ok, err := vm.Run(v, source, name)
	if !ok {
		failed += 1
		fmt.printfln("CHUNK ERROR %s: %s", name, err)
		delete(err)
	}
}

main :: proc() {
	path := os.args[1]
	data, _ := os.read_entire_file(path, context.allocator)
	net := strings.contains(string(data), "---server")
	a := vm.New()
	ea: engine_runtime.Environment
	b: vm.VM
	eb: engine_runtime.Environment
	if net {
		engine_runtime.Environment_Init(&ea, &a, nil, .Server)
		b = vm.New()
		engine_runtime.Environment_Init(&eb, &b, nil, .Client)
	} else {
		engine_runtime.Environment_Init(&ea, &a)
	}
	target := &a
	chunk: strings.Builder
	line_no := 0
	text := string(data)
	for line in strings.split_lines_iterator(&text) {
		line_no += 1
		if !strings.has_prefix(line, "---") {
			strings.write_string(&chunk, line)
			strings.write_string(&chunk, "\n")
			continue
		}
		run(target, strings.to_string(chunk), fmt.tprintf("%s<%d", path, line_no))
		strings.builder_reset(&chunk)
		switch {
		case line == "---server":
			target = &a
		case line == "---client":
			target = &b
		case strings.has_prefix(line, "---step "):
			count, _ := strconv.parse_int(strings.trim_space(line[8:]))
			for _ in 0 ..< count {
				if net {
					engine_runtime.Environment_Render_Step(&ea, &a, 1.0 / 60.0)
					engine_runtime.Environment_Render_Step(&eb, &b, 1.0 / 60.0)
					time.sleep(4 * time.Millisecond)
				} else {
					engine_runtime.Environment_Update_Step(&ea, &a, 1.0 / 60.0)
				}
			}
		}
	}
	run(target, strings.to_string(chunk), path)
	fmt.printfln("done %s failed=%d", path, failed)
	if failed > 0 {os.exit(1)}
}
