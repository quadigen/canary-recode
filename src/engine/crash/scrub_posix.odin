#+build linux, darwin
package crash

import "base:runtime"
import "core:mem"
import "core:os"
import "core:strings"
import "core:sys/posix"


scrub_process_strings :: proc() {
	original_args, is_cstrings := runtime.args__.([]cstring)
	if !is_cstrings {return}
	heap := runtime.heap_allocator()

	argument_cstrings := make([]cstring, len(original_args) + 1, heap)
	arguments := make([]string, len(original_args), heap)
	for argument, index in original_args {
		cloned := strings.clone_to_cstring(string(argument), heap)
		argument_cstrings[index] = cloned
		arguments[index] = string(cloned)
	}

	original_environment := posix.environ
	count := 0
	if original_environment != nil {
		for original_environment[count] != nil {count += 1}
	}
	environment := make([]cstring, count + 1, heap)
	for index in 0 ..< count {
		environment[index] = strings.clone_to_cstring(string(original_environment[index]), heap)
	}


	runtime.args__ = argument_cstrings[:len(original_args)]
	os.args = arguments
	posix.environ = raw_data(environment)

	for argument, index in original_args {
		if index == 0 || argument == nil {continue}
		mem.zero(rawptr(argument), len(argument))
	}
	for index in 0 ..< count {
		entry := original_environment[index]
		mem.zero(rawptr(entry), len(entry))
	}
}
