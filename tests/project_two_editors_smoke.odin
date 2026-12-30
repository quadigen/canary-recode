package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

Editor :: struct {
	vm:      vm.VM,
	env:     engine_runtime.Environment,
	project: ^services.ProjectService,
}

editor_open :: proc(editor: ^Editor, path: string) {
	editor.vm = vm.New()
	engine_runtime.Environment_Init(&editor.env, &editor.vm, nil, .Editor)
	editor.project = cast(^services.ProjectService)services.Ensure_Service(
		&editor.env.services,
		"Project",
	)
	assert(editor.project != nil)
	services.Project_Bind_State(editor.project, editor.vm.L)
	_ = services.Project_Register(editor.project, path, "TwoEditors")
	assert(services.Project_Open(editor.project, path), "the project did not open")
}

run :: proc(editor: ^Editor, source: string) {
	ok, err := vm.RunInternal(&editor.vm, source, "two_editors")
	if !ok {
		fmt.eprintln(err)
		panic("script failed")
	}
}

add_part :: proc(editor: ^Editor, name: string) {
	run(
		editor,
		fmt.tprintf(
			`local p = Instance.new("Part") p.Name = %q p.Parent = game:GetService("Workspace")`,
			name,
		),
	)
}

autosave :: proc(editor: ^Editor) {
	services.Project_Autosave(&editor.env.services, editor.vm.L, 10000)
	assert(services.project_finish_autosave(editor.project, true))
}

saved :: proc(path, name: string) -> bool {
	reader: Editor
	editor_open(&reader, path)
	run(&reader, fmt.tprintf(`FOUND = game:GetService("Workspace"):FindFirstChild(%q) and 1 or 0`, name))
	found, _ := vm.GetGlobalNumber(&reader.vm, "FOUND")
	return found == 1
}

backup_count :: proc(path: string) -> int {return len(services.project_backup_names(path))}

main :: proc() {
	root, err := os.make_directory_temp("", "kine-two-editors-*", context.allocator)
	assert(err == nil)
	assert(os.set_env("HOME", root) == nil)
	assert(os.set_env("XDG_DATA_HOME", root) == nil)
	path := strings.concatenate({root, "/game"})
	assert(os.make_directory(path) == nil)
	assert(
		os.write_entire_file_from_string(
			strings.concatenate({path, "/default.project.json"}),
			`{"name":"TwoEditors","tree":{"$className":"DataModel"}}`,
		) == nil,
	)

	first, second: Editor
	editor_open(&first, path)
	add_part(&first, "Base")
	assert(services.Project_Save_To_File(first.project))
	editor_open(&second, path)
	time.sleep(20 * time.Millisecond)

	// The second window saves work that the first one, still open, doesn't have.
	add_part(&second, "NewWork")
	assert(services.Project_Save_To_File(second.project))
	assert(saved(path, "NewWork"))
	time.sleep(20 * time.Millisecond)

	// The first window's automatic saves used to put its older map back over it.
	add_part(&first, "OldWindow")
	for _ in 0 ..< 8 {autosave(&first)}
	assert(saved(path, "NewWork"), "an automatic save replaced newer work from another window")
	count := backup_count(path)
	assert(count >= 1 && count <= 3, "the older window's version should be one backup")

	services.Project_Autosave(&first.env.services, first.vm.L, closing = true)
	assert(saved(path, "NewWork"), "closing a window replaced newer work from another window")

	// The window that owns the file goes on saving by itself.
	add_part(&second, "More")
	autosave(&second)
	assert(saved(path, "More"), "a normal automatic save stopped working")

	// Saving by hand is a choice, so it replaces the file, and the replaced one is a backup.
	assert(services.Project_Save_To_File(first.project))
	assert(saved(path, "OldWindow"))
	assert(!saved(path, "NewWork"))
	assert(backup_count(path) >= 2)
	_ = os.remove_all(root)
	fmt.println("PROJECT_TWO_EDITORS_SMOKE_PASSED")
	os.exit(0)
}
