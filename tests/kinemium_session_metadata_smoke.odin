package main

import "core:fmt"
import "core:os"
import "core:strings"

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"

expect :: proc(ok: bool, message: string) {
	if !ok {panic(message)}
}

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("Kinemium session metadata smoke test failed")
	}
}

main :: proc() {
	temp_dir, temp_err := os.make_directory_temp("", "kinemium-oauth-session-*", context.allocator)
	expect(temp_err == nil, "failed to create temporary directory")
	session_path, join_err := os.join_path({temp_dir, "session.json"}, context.allocator)
	expect(join_err == nil, "failed to build session path")

	services.Matrix_Session_Path_Override = session_path

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_script(
		&script_vm,
		`
local Matrix = game:GetService("MatrixService")
Matrix:SetSession({
	homeserver = "https://accounts.example",
	userId = "account-123",
	accessToken = "knm_test-token",
	deviceId = "oauth",
	username = "devcell",
	displayName = "Dev Cell",
	authType = "kinemium",
})
assert(Matrix.Session.username == "devcell")
assert(Matrix.Session.displayName == "Dev Cell")
assert(Matrix.Session.authType == "kinemium")
`,
		"kinemium_session_set",
	)

	descriptor := services.Find_Service(&environment.services, "MatrixService")
	expect(descriptor != nil && descriptor.object != nil, "MatrixService descriptor missing")
	stored_service := cast(^services.MatrixService)descriptor.object
	expect(stored_service.session != nil, "session was not stored")
	expect(stored_service.session.username == "devcell", "username was not stored")
	expect(stored_service.session.display_name == "Dev Cell", "display name was not stored")
	expect(stored_service.session.auth_type == "kinemium", "auth type was not stored")

	data, read_err := os.read_entire_file(session_path, context.allocator)
	expect(read_err == nil, "session file was not written")
	expect(strings.contains(string(data), `"username":"devcell"`), "username was not persisted")
	expect(strings.contains(string(data), `"displayName":"Dev Cell"`), "display name was not persisted")
	expect(strings.contains(string(data), `"authType":"kinemium"`), "auth type was not persisted")
	delete(data)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)

	restored_vm := vm.New()
	restored_environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&restored_environment, &restored_vm)
	restored_descriptor := services.Find_Service(&restored_environment.services, "MatrixService")
	expect(restored_descriptor != nil && restored_descriptor.object != nil, "restored MatrixService missing")
	restored_service := cast(^services.MatrixService)restored_descriptor.object
	expect(restored_service.session != nil, "session was not restored")
	expect(restored_service.session.username == "devcell", "username was not restored")
	expect(restored_service.session.display_name == "Dev Cell", "display name was not restored")
	expect(restored_service.session.auth_type == "kinemium", "auth type was not restored")

	vm.Close(&restored_vm)
	engine_runtime.Environment_Destroy(&restored_environment)

	_ = os.remove_all(temp_dir)
	delete(session_path)
	delete(temp_dir)

	fmt.println("KINEMIUM_SESSION_METADATA_SMOKE_PASSED")
	os.exit(0)
}
