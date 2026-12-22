package main

import assetstore "../src/engine/assetstore"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import enums "../src/engine/enum"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:bytes"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

EXPORT_PATH :: "build/kine-export-smoke.kine"
CLIENT_EXPORT_PATH :: "build/kine-export-client-smoke.kine"

MODULE_SOURCE :: `-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
-- EXPORT_COMMENT_MARKER padded comment line in the module source
return { value = 41 }
`

SERVER_SOURCE :: `-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
-- EXPORT_COMMENT_MARKER padded comment line in the server source
local module = require(game.ServerScriptService.ExportModule)
script:SetAttribute("ExportModuleValue", module.value)
script:SetAttribute("ExportRan", true)
`

LOCAL_SOURCE :: `-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
-- EXPORT_COMMENT_MARKER padded comment line in the local source
script:SetAttribute("ExportRan", true)
`

failures := 0

fail :: proc(message: string) {
	failures += 1
	fmt.eprintln("FAILED:", message)
}

expect :: proc(condition: bool, message: string) {
	if !condition {
		fail(message)
	}
}

expect_error_none :: proc(err: ^serializer.Error, what: string) {
	if serializer.Error_Is_None(err^) {
		return
	}
	message := serializer.Error_String(err^)
	detail := fmt.tprintf("%s: %s", what, message)
	delete(message)
	fail(detail)
	serializer.Error_Delete(err)
}

make_child :: proc(
	registry: ^classes.Registry,
	v: ^vm.VM,
	parent: ^classes.Object,
	class_name: string,
	name: string,
) -> ^classes.Object {
	object, ok := classes.Push_New(registry, v, class_name)
	expect(ok && object != nil, "could not create the exported test instance")
	if object == nil {
		return nil
	}
	classes.Set_Name(object, name)
	classes.Set_Parent(object, parent)
	vm.Pop(v.L)
	return object
}

boot_exported :: proc(
	environment: ^engine_runtime.Environment,
	v: ^vm.VM,
	path: string,
	mode: target.Mode,
) {
	engine_runtime.Environment_Init(environment, v, nil, mode)
	expect(engine_runtime.Load_Map(environment, v, path), "the exported map should load")
}

run_loaded_script :: proc(
	environment: ^engine_runtime.Environment,
	v: ^vm.VM,
	parent_name: string,
	script_name: string,
) -> ^classes.Object {
	sc := services.ScriptContext_From_Registry(&environment.services)
	expect(sc != nil, "ScriptContext missing in the exported runtime")
	if sc == nil {
		return nil
	}
	parent := services.Ensure_Service(&environment.services, parent_name)
	expect(parent != nil, fmt.tprintf("%s service missing after load", parent_name))
	if parent == nil {
		return nil
	}
	object := classes.Find_First_Child(parent, script_name)
	expect(object != nil, fmt.tprintf("script %s exists after load", script_name))
	if object == nil {
		return nil
	}
	common := classes.Script_Common_Of(object)
	expect(common != nil, fmt.tprintf("script %s has script state", script_name))
	if common != nil {
		expect(len(common.bytecode) > 0, fmt.tprintf("script %s carries bytecode", script_name))
		expect(len(common.source) == 0, fmt.tprintf("script %s carries no source", script_name))
	}
	expect(
		services.ScriptContext_Run_Script(sc, object),
		fmt.tprintf("script %s started from bytecode", script_name),
	)
	_ = v
	return object
}

attribute_number :: proc(v: ^vm.VM, object: ^classes.Object, name: string) -> (f64, bool) {
	for attribute in object.attributes {
		if attribute.name == name {
			vm.PushRegistryReference(v.L, attribute.value_ref)
			defer vm.Pop(v.L)
			if !vm.IsNumber(v.L, -1) {return 0, false}
			return vm.ArgNumber(v.L, -1), true
		}
	}
	return 0, false
}

attribute_bool :: proc(v: ^vm.VM, object: ^classes.Object, name: string) -> bool {
	for attribute in object.attributes {
		if attribute.name == name {
			vm.PushRegistryReference(v.L, attribute.value_ref)
			defer vm.Pop(v.L)
			return vm.ArgBoolean(v.L, -1)
		}
	}
	return false
}

author_game :: proc(environment: ^engine_runtime.Environment, v: ^vm.VM) {
	engine_runtime.Environment_Init(environment, v, nil, .Server)

	server_scripts := services.Ensure_Service(&environment.services, "ServerScriptService")
	module := make_child(&environment.classes, v, server_scripts, "ModuleScript", "ExportModule")
	if module != nil {
		classes.ModuleScript_Set_Source(cast(^classes.ModuleScript)module, MODULE_SOURCE)
	}
	server := make_child(&environment.classes, v, server_scripts, "Script", "FixtureServer")
	if server != nil {
		classes.Script_Set_Source(cast(^classes.Script)server, SERVER_SOURCE)
	}

	server_storage := services.Ensure_Service(&environment.services, "ServerStorage")
	private_module := make_child(
		&environment.classes,
		v,
		server_storage,
		"ModuleScript",
		"PrivateServerModule",
	)
	if private_module != nil {
		classes.ModuleScript_Set_Source(
			cast(^classes.ModuleScript)private_module,
			"return {secret = \"SERVER_ONLY_MODULE_SECRET\"}",
		)
	}
	private_cache := make_child(
		&environment.classes,
		v,
		server_storage,
		"Folder",
		"PrivateServerCache",
	)
	_ = private_cache

	workspace := services.Ensure_Service(&environment.services, "Workspace")
	server_workspace_script := make_child(
		&environment.classes,
		v,
		workspace,
		"Script",
		"FixtureServerWorld",
	)
	if server_workspace_script != nil {
		classes.Script_Set_Source(
			cast(^classes.Script)server_workspace_script,
			"script:SetAttribute(\"ServerWorldScript\", true)",
		)
	}
	client_context_script := make_child(
		&environment.classes,
		v,
		workspace,
		"Script",
		"FixtureClientContext",
	)
	if client_context_script != nil {
		client_context := cast(^classes.Script)client_context_script
		client_context.run_context = enums.RunContext.Client
		classes.Script_Set_Source(
			client_context,
			"script:SetAttribute(\"ClientContextRan\", true)",
		)
	}
	local := make_child(&environment.classes, v, workspace, "LocalScript", "FixtureLocal")
	if local != nil {
		classes.LocalScript_Set_Source(cast(^classes.LocalScript)local, LOCAL_SOURCE)
	}
	local_copy := make_child(&environment.classes, v, workspace, "LocalScript", "FixtureLocalCopy")
	if local_copy != nil {
		classes.LocalScript_Set_Source(cast(^classes.LocalScript)local_copy, LOCAL_SOURCE)
	}
	texture_bytes := make([]u8, 9)
	texture_bytes[0] = 9
	texture_bytes[1] = 8
	texture_bytes[2] = 7
	texture_bytes[3] = 6
	texture_bytes[4] = 5
	texture_bytes[5] = 4
	texture_bytes[6] = 3
	texture_bytes[7] = 2
	texture_bytes[8] = 1
	texture_id := assetstore.Register(texture_bytes, "authored-texture-path.png", .Texture)
	expect(texture_id != "", "could not register the texture asset")
	if texture_id != "" {
		textured := make_child(&environment.classes, v, workspace, "MeshPart", "Textured")
		if textured != nil {
			part := cast(^classes.MeshPart)textured
			part.texture_id = assetstore.Make_Uri(texture_id)
		}
		delete(texture_id)
	}
}

main :: proc() {
	source_vm := vm.New()
	source_env: engine_runtime.Environment
	author_game(&source_env, &source_vm)
	defer {
		vm.Close(&source_vm)
		engine_runtime.Environment_Destroy(&source_env)
	}

	data12, err12 := serializer.Serialize(
		&source_env.classes,
		source_vm.L,
		&source_env.services.data_model.object,
		format_version = 12,
	)
	expect_error_none(&err12, "serialize v12")
	defer delete(data12)
	expect(data12 != nil && data12[4] == 12, "legacy save is version 12")
	expect(
		strings.contains(string(data12), "EXPORT_COMMENT_MARKER"),
		"v12 keeps script source comments",
	)
	expect(
		strings.contains(string(data12), "authored-texture-path.png"),
		"v12 keeps authored asset paths",
	)

	data13, err13 := serializer.Serialize(
		&source_env.classes,
		source_vm.L,
		&source_env.services.data_model.object,
		format_version = u8(serializer.KINE_EXPORT_VERSION),
	)
	expect_error_none(&err13, "serialize v13")
	defer delete(data13)
	expect(
		data13 != nil && data13[4] == u8(serializer.KINE_EXPORT_VERSION),
		"exported save is version 13",
	)
	if data13 != nil {
		expect(
			!strings.contains(string(data13), "EXPORT_COMMENT_MARKER"),
			"v13 contains no script source",
		)
		expect(
			!strings.contains(string(data13), "authored-texture-path.png"),
			"v13 blanks authored asset paths",
		)
		expect(len(data13) < len(data12), "v13 is smaller than the v12 save of the same game")
	}

	legacy12, legacy12_err := serializer.Deserialize_From_Data(
		&source_env.classes,
		source_vm.L,
		nil,
		data12,
	)
	expect_error_none(&legacy12_err, "deserialize a version 12 stream")
	if legacy12 != nil {
		classes.Destroy_Hierarchy(legacy12)
	}

	export13, export13_err := serializer.Serialize(
		&source_env.classes,
		source_vm.L,
		&source_env.services.data_model.object,
		format_version = 13,
	)
	expect_error_none(&export13_err, "serialize a legacy exported stream")
	defer delete(export13)
	if export13 != nil {
		expect(export13[4] == 13, "legacy exported save is version 13")
		expect(
			!strings.contains(string(export13), "EXPORT_COMMENT_MARKER"),
			"legacy exported save contains no script source",
		)
		loaded13, loaded13_err := serializer.Deserialize_From_Data(
			&source_env.classes,
			source_vm.L,
			nil,
			export13,
		)
		expect_error_none(&loaded13_err, "deserialize a version 13 exported stream")
		if loaded13 != nil {
			classes.Destroy_Hierarchy(loaded13)
		}
	}

	packed13, pack_err := serializer.Repack_File_Data(data13, 19)
	expect_error_none(&pack_err, "repack v13 at best compression")
	defer delete(packed13)
	if packed13 != nil {
		expect(
			!strings.contains(string(packed13), "EXPORT_COMMENT_MARKER"),
			"packed v13 contains no script source",
		)
	}

	broken_vm := vm.New()
	broken_env: engine_runtime.Environment
	author_game(&broken_env, &broken_vm)
	defer {
		vm.Close(&broken_vm)
		engine_runtime.Environment_Destroy(&broken_env)
	}
	bad_scripts := services.Ensure_Service(&broken_env.services, "ServerScriptService")
	bad := make_child(&broken_env.classes, &broken_vm, bad_scripts, "Script", "Broken")
	if bad != nil {
		classes.Script_Set_Source(cast(^classes.Script)bad, "local = = broken (")
		broken13, broken_err := serializer.Serialize(
			&broken_env.classes,
			broken_vm.L,
			&broken_env.services.data_model.object,
			format_version = u8(serializer.KINE_EXPORT_VERSION),
		)
		if serializer.Error_Is_None(broken_err) {
			fail("exporting a game with an uncompilable script should fail")
			delete(broken13)
		} else {
			expect(
				broken_err.kind == .Script_Compile_Failed,
				"the failure names the script compile",
			)
			serializer.Error_Delete(&broken_err)
		}
		broken12, broken12_err := serializer.Serialize(
			&broken_env.classes,
			broken_vm.L,
			&broken_env.services.data_model.object,
		)
		expect_error_none(&broken12_err, "v12 save of a broken script still works")
		delete(broken12)
	}

	client_v12, client_v12_err := serializer.Filter_Data(
		&source_env.classes,
		source_vm.L,
		data12,
		serializer.Client_Export_Exclude_Child,
	)
	expect_error_none(&client_v12_err, "filter a source-preserving client payload")
	defer delete(client_v12)
	if client_v12 != nil {
		expect(client_v12[4] == 12, "filtering an unoptimized payload preserves KINE v12")
		client_v12_root, client_v12_load_err := serializer.Deserialize_From_Data(
			&source_env.classes,
			source_vm.L,
			nil,
			client_v12,
		)
		expect_error_none(&client_v12_load_err, "load the source-preserving client payload")
		if client_v12_root != nil {
			server_scripts := classes.Find_First_Child(client_v12_root, "ServerScriptService")
			expect(
				server_scripts == nil ||
				classes.Find_First_Child(server_scripts, "FixtureServer") == nil,
				"client payload excludes ServerScriptService scripts",
			)
			server_storage := classes.Find_First_Child(client_v12_root, "ServerStorage")
			expect(
				server_storage == nil ||
				classes.Find_First_Child(server_storage, "PrivateServerCache") == nil,
				"client payload excludes ServerStorage contents",
			)
			expect(
				server_storage == nil ||
				classes.Find_First_Child(server_storage, "PrivateServerModule") == nil,
				"client payload excludes nested ServerStorage modules",
			)
			expect(
				!strings.contains(string(client_v12), "SERVER_ONLY_MODULE_SECRET"),
				"client payload does not contain ServerStorage module source",
			)
			workspace := classes.Find_First_Child(client_v12_root, "Workspace")
			expect(
				workspace != nil &&
				classes.Find_First_Child(workspace, "FixtureServerWorld") == nil,
				"client payload excludes server-run Scripts outside server services",
			)
			local := classes.Find_First_Child(workspace, "FixtureLocal")
			local_common := classes.Script_Common_Of(local)
			expect(
				local_common != nil && len(local_common.source) > 0,
				"source-preserving client payload keeps LocalScript source",
			)
			client_context := classes.Find_First_Child(workspace, "FixtureClientContext")
			expect(
				client_context != nil &&
				(cast(^classes.Script)client_context).run_context == enums.RunContext.Client,
				"source-preserving client payload keeps client-run Scripts",
			)
			classes.Destroy_Hierarchy(client_v12_root)
		}
	}

	client_v13, client_v13_err := serializer.Filter_Data(
		&source_env.classes,
		source_vm.L,
		data13,
		serializer.Client_Export_Exclude_Child,
	)
	expect_error_none(&client_v13_err, "filter a bytecode client payload")
	defer delete(client_v13)
	if client_v13 != nil {
		expect(
			client_v13[4] == u8(serializer.KINE_EXPORT_VERSION),
			"filtering an optimized payload preserves the export format version",
		)
		expect(
			!strings.contains(string(client_v13), "EXPORT_COMMENT_MARKER"),
			"filtered optimized client payload remains source-free",
		)
		expect(
			!strings.contains(string(client_v13), "PrivateServerModule"),
			"optimized client payload excludes ServerStorage module names",
		)
		write_client_err := serializer.Write_File_Data(CLIENT_EXPORT_PATH, client_v13)
		expect_error_none(&write_client_err, "write the isolated client export")
	}

	write_err := serializer.Write_File_Data(EXPORT_PATH, data13)
	expect_error_none(&write_err, "write the exported file")

	server_vm := vm.New()
	server_env: engine_runtime.Environment
	boot_exported(&server_env, &server_vm, EXPORT_PATH, .Server)
	first_server_unique_id: datatypes.UniqueId
	server_storage_on_server := classes.Find_First_Child(
		&server_env.services.data_model.object,
		"ServerStorage",
	)
	expect(
		server_storage_on_server != nil &&
		classes.Find_First_Child(server_storage_on_server, "PrivateServerCache") != nil,
		"server runtime retains ServerStorage contents",
	)
	expect(
		server_storage_on_server != nil &&
		classes.Find_First_Child(server_storage_on_server, "PrivateServerModule") != nil,
		"server runtime retains nested ServerStorage modules",
	)
	server_workspace := classes.Find_First_Child(
		&server_env.services.data_model.object,
		"Workspace",
	)
	expect(
		server_workspace != nil &&
		classes.Find_First_Child(server_workspace, "FixtureServerWorld") != nil,
		"server runtime retains server-run Scripts in Workspace",
	)
	server_object := run_loaded_script(
		&server_env,
		&server_vm,
		"ServerScriptService",
		"FixtureServer",
	)
	if server_object != nil {
		first_server_unique_id = server_object.unique_id
	}
	if server_object != nil {
		expect(
			attribute_bool(&server_vm, server_object, "ExportRan"),
			"server Script ran from bytecode",
		)
		module_value, module_found := attribute_number(
			&server_vm,
			server_object,
			"ExportModuleValue",
		)
		expect(
			module_found && module_value == 41,
			"ModuleScript require returned its table from bytecode",
		)
	}
	vm.Close(&server_vm)
	engine_runtime.Environment_Destroy(&server_env)

	client_vm := vm.New()
	client_env: engine_runtime.Environment
	boot_exported(&client_env, &client_vm, CLIENT_EXPORT_PATH, .Client)
	client_server_scripts := classes.Find_First_Child(
		&client_env.services.data_model.object,
		"ServerScriptService",
	)
	expect(
		client_server_scripts == nil ||
		classes.Find_First_Child(client_server_scripts, "FixtureServer") == nil,
		"client runtime cannot inspect ServerScriptService scripts",
	)
	client_server_storage := classes.Find_First_Child(
		&client_env.services.data_model.object,
		"ServerStorage",
	)
	expect(
		client_server_storage == nil ||
		classes.Find_First_Child(client_server_storage, "PrivateServerCache") == nil,
		"client runtime cannot inspect ServerStorage contents",
	)
	expect(
		client_server_storage == nil ||
		classes.Find_First_Child(client_server_storage, "PrivateServerModule") == nil,
		"client runtime cannot inspect nested ServerStorage modules",
	)
	client_workspace := classes.Find_First_Child(
		&client_env.services.data_model.object,
		"Workspace",
	)
	expect(
		client_workspace != nil &&
		classes.Find_First_Child(client_workspace, "FixtureServerWorld") == nil,
		"client runtime cannot inspect server-run Scripts in Workspace",
	)
	client_context_object := run_loaded_script(
		&client_env,
		&client_vm,
		"Workspace",
		"FixtureClientContext",
	)
	if client_context_object != nil {
		expect(
			attribute_bool(&client_vm, client_context_object, "ClientContextRan"),
			"client runtime retains and executes client-run Script instances",
		)
	}
	local_object := run_loaded_script(&client_env, &client_vm, "Workspace", "FixtureLocal")
	if local_object != nil {
		expect(
			attribute_bool(&client_vm, local_object, "ExportRan"),
			"LocalScript ran from bytecode",
		)
	}
	local_copy := run_loaded_script(&client_env, &client_vm, "Workspace", "FixtureLocalCopy")
	if local_copy != nil {
		expect(
			attribute_bool(&client_vm, local_copy, "ExportRan"),
			"cloned LocalScript ran from bytecode",
		)
	}
	if local_object != nil && local_copy != nil {
		a := classes.Script_Common_Of(local_object)
		b := classes.Script_Common_Of(local_copy)
		expect(
			a != nil && b != nil && bytes.equal(a.bytecode, b.bytecode),
			"identical scripts carry identical pooled bytecode",
		)
	}

	reexported, reexport_err := serializer.Serialize(
		&client_env.classes,
		client_vm.L,
		&client_env.services.data_model.object,
		format_version = u8(serializer.KINE_EXPORT_VERSION),
	)
	expect_error_none(&reexport_err, "re-export the loaded game")
	if reexported != nil {
		expect(
			!strings.contains(string(reexported), "EXPORT_COMMENT_MARKER"),
			"re-exported v13 still contains no source",
		)
		reloaded, reload_err := serializer.Deserialize_From_Data(
			&client_env.classes,
			client_vm.L,
			nil,
			reexported,
		)
		expect_error_none(&reload_err, "reload the re-exported game")
		if reloaded != nil {
			classes.Destroy_Hierarchy(reloaded)
		}
	}
	delete(reexported)
	vm.Close(&client_vm)
	engine_runtime.Environment_Destroy(&client_env)


	template_dir := "build/client-export-security-templates"
	output_dir := "build/client-export-security-output"
	_ = os.remove_all(template_dir)
	_ = os.remove_all(output_dir)
	expect(os.make_directory_all(template_dir) == nil, "create client-export template directory")
	platform, platform_ok := services.Template_Platform_From("linux", "x86_64")
	expect(platform_ok, "resolve the Linux x86_64 export target")
	if platform_ok {
		server_template_name := services.Template_Asset_Name(.Server, platform)
		client_template_name := services.Template_Asset_Name(.Client, platform)
		server_template_path := strings.concatenate({template_dir, "/", server_template_name})
		client_template_path := strings.concatenate({template_dir, "/", client_template_name})
		template_bytes := make([]u8, 1_200_000)
		template_bytes[0] = 0x7f
		template_bytes[1] = 'E'
		template_bytes[2] = 'L'
		template_bytes[3] = 'F'
		cursor := 4
		marker_bytes := transmute([]u8)string(services.SINGLEPLAYER_EXPORT_MARKER)
		copy(template_bytes[cursor:], marker_bytes)
		cursor += len(marker_bytes)
		marker_bytes = transmute([]u8)string(services.PROJECT_ASSET_EXPORT_MARKER)
		copy(template_bytes[cursor:], marker_bytes)
		cursor += len(marker_bytes)
		marker_bytes = transmute([]u8)string(services.EXPORT_FORMAT_MARKER)
		copy(template_bytes[cursor:], marker_bytes)
		expect(
			os.write_entire_file(server_template_path, template_bytes) == nil,
			"write the server export template fixture",
		)
		expect(
			os.write_entire_file(client_template_path, template_bytes) == nil,
			"write the client export template fixture",
		)
		delete(template_bytes)
		delete(server_template_name)
		delete(client_template_name)
		delete(server_template_path)
		delete(client_template_path)

		os.set_env("KINEMIUM_LOCAL_TEMPLATES", "1")
		os.set_env("KINEMIUM_TEMPLATE_DIR", template_dir)

		internals := vm.ThreadSecurityAddCapability(
			vm.THREAD_SECURITY_NONE,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		)
		start_script := strings.concatenate(
			{
				`local exporter = game:GetService("ExporterService")
exporter:ExportExecutable("Both", "`,
				output_dir,
				`", "127.0.0.1", 28015, "`,
				EXPORT_PATH,
				`", "linux", "x86_64", { compression = "Best", optimized = true })
assert(exporter:IsExporting(), "Both export did not enter the asynchronous state")`,
			},
		)
		start_ok, start_error := vm.RunWithSecurityCapabilities(
			&source_vm,
			start_script,
			internals,
			"client/server export isolation integration",
		)
		expect(start_ok, fmt.tprintf("start Both export: %s", start_error))
		delete(start_script)

		export_finished := false
		export_error := ""
		if start_ok {
			for _ in 0 ..< 400 {
				poll_ok, poll_error := vm.RunWithSecurityCapabilities(
					&source_vm,
					`local exporter = game:GetService("ExporterService")
if exporter:IsExporting() then error("EXPORT_BUSY") end
assert(exporter:GetExportError() == "", exporter:GetExportError())`,
					internals,
					"poll Both export",
				)
				if poll_ok {
					export_finished = true
					delete(poll_error)
					break
				}
				if strings.contains(poll_error, "EXPORT_BUSY") {
					delete(poll_error)
					time.sleep(25 * time.Millisecond)
					continue
				}
				export_error = poll_error
				break
			}
		}
		expect(
			export_finished,
			fmt.tprintf("Both export completes without an error: %s", export_error),
		)
		if len(export_error) > 0 {delete(export_error)}

		if export_finished {
			server_output_path := strings.concatenate({output_dir, "/KinemiumServer"})
			client_output_path := strings.concatenate({output_dir, "/KinemiumClient"})
			server_executable, server_read_error := os.read_entire_file_from_path(
				server_output_path,
				context.allocator,
			)
			client_executable, client_read_error := os.read_entire_file_from_path(
				client_output_path,
				context.allocator,
			)
			expect(server_read_error == nil, "Both export writes the server executable")
			expect(client_read_error == nil, "Both export writes the client executable")
			if server_executable != nil {
				server_payload, server_payload_ok := services.Payload_Read_Back(server_executable)
				expect(server_payload_ok, "server executable contains a readable payload")
				if server_payload_ok {
					server_map, server_map_error := serializer.decompress_kine(
						server_payload.map_bytes,
					)
					expect_error_none(&server_map_error, "decompress the server executable map")
					if server_map != nil {
						expect(
							strings.contains(string(server_map), "PrivateServerModule"),
							"Both export retains ServerStorage modules in the server executable",
						)
						expect(
							strings.contains(string(server_map), "FixtureServerWorld"),
							"Both export retains server-run Workspace scripts in the server executable",
						)
						delete(server_map)
					}
				}
				delete(server_executable)
			}
			if client_executable != nil {
				client_payload, client_payload_ok := services.Payload_Read_Back(client_executable)
				expect(client_payload_ok, "client executable contains a readable payload")
				if client_payload_ok {
					client_map, client_map_error := serializer.decompress_kine(
						client_payload.map_bytes,
					)
					expect_error_none(&client_map_error, "decompress the client executable map")
					if client_map != nil {
						expect(
							!strings.contains(string(client_map), "PrivateServerModule"),
							"Both export excludes ServerStorage modules from the client executable",
						)
						expect(
							!strings.contains(string(client_map), "PrivateServerCache"),
							"Both export excludes ServerStorage contents from the client executable",
						)
						expect(
							!strings.contains(string(client_map), "FixtureServerWorld"),
							"Both export excludes server-run Workspace scripts from the client executable",
						)
						expect(
							strings.contains(string(client_map), "FixtureClientContext"),
							"Both export keeps client-run Scripts in the client executable",
						)
						expect(
							strings.contains(string(client_map), "FixtureLocal"),
							"Both export keeps LocalScripts in the client executable",
						)
						delete(client_map)
					}
				}
				delete(client_executable)
			}
			delete(server_output_path)
			delete(client_output_path)
		}
	}

	_ = os.remove_all("build/client-export-security-templates")
	_ = os.remove_all("build/client-export-security-output")

	converted, convert_err := serializer.Convert_To_Exported(
		&source_env.classes,
		source_vm.L,
		data12,
	)
	expect_error_none(&convert_err, "convert a v12 file to the exported format")
	defer delete(converted)
	if converted != nil {
		expect(
			converted[4] == u8(serializer.KINE_EXPORT_VERSION),
			"conversion produces version 13",
		)
		expect(
			!strings.contains(string(converted), "EXPORT_COMMENT_MARKER"),
			"conversion strips script source",
		)
		expect(
			!strings.contains(string(converted), "authored-texture-path.png"),
			"conversion blanks authored asset paths",
		)
		reconverted, reconvert_err := serializer.Convert_To_Exported(
			&source_env.classes,
			source_vm.L,
			converted,
		)
		expect_error_none(&reconvert_err, "converting an exported file again is a no-op")
		if reconverted != nil {
			expect(
				len(reconverted) >= 5 && reconverted[4] == u8(serializer.KINE_EXPORT_VERSION),
				"reconversion stays at version 13",
			)
			delete(reconverted)
		}
		converted_write_err := serializer.Write_File_Data(EXPORT_PATH, converted)
		expect_error_none(&converted_write_err, "write the converted file")
		conv_vm := vm.New()
		conv_env: engine_runtime.Environment
		boot_exported(&conv_env, &conv_vm, EXPORT_PATH, .Server)
		conv_object := run_loaded_script(
			&conv_env,
			&conv_vm,
			"ServerScriptService",
			"FixtureServer",
		)
		if conv_object != nil {
			expect(
				attribute_bool(&conv_vm, conv_object, "ExportRan"),
				"converted server Script ran",
			)
			module_value, module_found := attribute_number(
				&conv_vm,
				conv_object,
				"ExportModuleValue",
			)
			expect(module_found && module_value == 41, "converted ModuleScript require worked")
			expect(
				first_server_unique_id.Random != 0 &&
				conv_object.unique_id != first_server_unique_id,
				"exported instances get fresh unique ids on load",
			)
		}
		workspace := services.Ensure_Service(&conv_env.services, "Workspace")
		textured := classes.Find_First_Child(workspace, "Textured")
		expect(textured != nil, "the textured part survives conversion")
		if textured != nil {
			part := cast(^classes.MeshPart)textured
			id, parsed := assetstore.Parse_Uri(part.texture_id)
			expect(parsed, "the converted texture reference is an asset uri")
			if parsed {
				entry, found := assetstore.Find(id)
				expect(found, "the converted texture asset is registered")
				if found {
					expect(
						bytes.equal(entry.bytes, []u8{9, 8, 7, 6, 5, 4, 3, 2, 1}),
						"the converted texture bytes are intact",
					)
				}
			}
		}
		vm.Close(&conv_vm)
		engine_runtime.Environment_Destroy(&conv_env)
	}

	if failures > 0 {
		fmt.printf("kine_export_smoke failures: %d\n", failures)
		panic("KINE_EXPORT_SMOKE_FAILED")
	}
	fmt.printf(
		"KINE_EXPORT_SMOKE_PASSED v12=%d bytes v13=%d bytes packed=%d bytes\n",
		len(data12),
		len(data13),
		len(packed13),
	)
}
