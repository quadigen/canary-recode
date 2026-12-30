#+build !js
package services

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

import classes "../classes"
import enums "../enum"
import fsutil "../fsutil"
import serializer "../serializer"
import signals "../signals"
import vm "../vm"

LOCAL_PLUGIN_NAMESPACE :: "local"
LOCAL_PLUGIN_VERSION :: "1.0.0"

local_plugin_source_error :: proc(target: ^classes.Object) -> string {
	if target == nil || target.destroyed {
		return "Select a server Script to turn into a plugin."
	}
	kind, is_script := classes.Script_Kind_Of(target)
	if !is_script || kind != .Script {
		return "Only a server Script can be turned into a plugin."
	}
	if (cast(^classes.Script)target).run_context == enums.RunContext.Client {
		return "This Script runs on the client. Only a server Script can be turned into a plugin."
	}
	if !classes.Script_Common_Has_Code(classes.Script_Common_Of(target)) {
		return "This Script is empty. Add some code before turning it into a plugin."
	}
	return ""
}

local_plugin_directory_is_replaceable :: proc(plugin_dir, version_dir: string) -> bool {
	if !os.exists(plugin_dir) {return true}
	metadata_path, path_ok := packages_join_path(
		[]string{version_dir, PACKAGES_METADATA_DIR, PACKAGES_METADATA_FILE},
	)
	if !path_ok {return false}
	defer delete(metadata_path)
	bytes, read_error := os.read_entire_file(metadata_path, context.allocator)
	if read_error != nil {return false}
	defer delete(bytes)
	value, parse_error := json.parse_string(
		string(bytes),
		parse_integers = true,
		allocator = context.allocator,
	)
	if parse_error != nil {return false}
	defer json.destroy_value(value)
	metadata, is_object := value.(json.Object)
	if !is_object {return false}
	is_local, has_marker := metadata["local"].(json.Boolean)
	return has_marker && bool(is_local)
}

local_plugin_serialize :: proc(
	service: ^Packages,
	L: ^vm.State,
	target: ^classes.Object,
) -> (
	data: []byte,
	message: string,
) {
	registry := service.service.data_model.registry.classes
	clone, cloned := classes.Clone_Object(L, registry, target)
	if !cloned || clone == nil {return nil, "The script could not be copied."}
	defer classes.Destroy_Hierarchy(clone)
	classes.Script_Common_Of(clone).enabled = true

	serialized, serialize_error := serializer.Serialize(registry, L, clone)
	if !serializer.Error_Is_None(serialize_error) {
		detail := serializer.Error_String(serialize_error)
		defer delete(detail)
		serializer.Error_Delete(&serialize_error)
		return nil, fmt.tprintf("The script could not be saved: %s", detail)
	}
	return serialized, ""
}

local_plugin_write_files :: proc(directory, name: string, data: []byte) -> bool {
	entrypoint := fmt.tprintf("%s.kine", name)
	entrypoint_path, entrypoint_ok := packages_join_path([]string{directory, entrypoint})
	if !entrypoint_ok {return false}
	defer delete(entrypoint_path)
	metadata_dir, metadata_dir_ok := packages_join_path([]string{directory, PACKAGES_METADATA_DIR})
	if !metadata_dir_ok {return false}
	defer delete(metadata_dir)
	metadata_path, metadata_ok := packages_join_path([]string{metadata_dir, PACKAGES_METADATA_FILE})
	if !metadata_ok {return false}
	defer delete(metadata_path)

	if error := fsutil.Make_Directory_All(metadata_dir);
	   error != nil && !os.is_directory(metadata_dir) {
		return false
	}
	if os.write_entire_file(entrypoint_path, data) != nil {return false}
	metadata := fmt.tprintf(
		`{{"namespace":"%s","name":"%s","version":"%s","local":true,"downloadedAt":%d,"size":%d,"packageData":{{"package":{{"tags":["plugin"]}},"version":{{"entrypoint":"%s","manifest":{{"entrypoint":"%s","type":"plugin"}}}}}}}}`,
		LOCAL_PLUGIN_NAMESPACE,
		name,
		LOCAL_PLUGIN_VERSION,
		time.to_unix_seconds(time.now()),
		len(data),
		entrypoint,
		entrypoint,
	)
	return os.write_entire_file_from_string(metadata_path, metadata) == nil
}

local_plugin_install :: proc(root, plugin_dir, version_dir, name: string, data: []byte) -> bool {
	staging, staging_error := os.make_directory_temp(root, "local-plugin-*", context.allocator)
	if staging_error != nil {return false}
	defer {
		_ = os.remove_all(staging)
		delete(staging)
	}
	fresh, fresh_ok := packages_join_path([]string{staging, "new"})
	if !fresh_ok {return false}
	defer delete(fresh)
	previous, previous_ok := packages_join_path([]string{staging, "old"})
	if !previous_ok {return false}
	defer delete(previous)

	if !local_plugin_write_files(fresh, name, data) {return false}
	if error := fsutil.Make_Directory_All(plugin_dir);
	   error != nil && !os.is_directory(plugin_dir) {
		return false
	}
	replacing := os.exists(version_dir)
	if replacing && os.rename(version_dir, previous) != nil {return false}
	if os.rename(fresh, version_dir) != nil {
		if replacing {_ = os.rename(previous, version_dir)}
		return false
	}
	return true
}

packages_create_local_plugin :: proc(
	service: ^Packages,
	L: ^vm.State,
	target: ^classes.Object,
	name: string,
) -> string {
	if service == nil ||
	   service.service.data_model == nil ||
	   service.service.data_model.registry == nil ||
	   service.service.data_model.registry.classes == nil {
		return "No active DataModel is available."
	}
	if message := local_plugin_source_error(target); message != "" {return message}

	safe_name, name_ok := packages_safe_component(name)
	if !name_ok {
		return "Use only letters, numbers, dots, dashes, underscores, and plus signs in the plugin name."
	}
	defer delete(safe_name)

	root, root_ok := packages_downloads_root()
	if !root_ok {return "The plugin folder is unavailable."}
	defer delete(root)
	plugin_dir, plugin_dir_ok := packages_join_path(
		[]string{root, LOCAL_PLUGIN_NAMESPACE, safe_name},
	)
	if !plugin_dir_ok {return "The plugin folder is unavailable."}
	defer delete(plugin_dir)
	version_dir, version_dir_ok := packages_join_path([]string{plugin_dir, LOCAL_PLUGIN_VERSION})
	if !version_dir_ok {return "The plugin folder is unavailable."}
	defer delete(version_dir)
	if !local_plugin_directory_is_replaceable(plugin_dir, version_dir) {
		return "A downloaded package already uses this name. Choose another name."
	}

	data, serialize_message := local_plugin_serialize(service, L, target)
	if serialize_message != "" {return serialize_message}
	defer delete(data)

	if !local_plugin_install(root, plugin_dir, version_dir, safe_name, data) {
		return "The plugin files could not be written."
	}

	packages_unload_plugin(service, LOCAL_PLUGIN_NAMESPACE, safe_name, LOCAL_PLUGIN_VERSION)
	if !packages_set_plugin_enabled(
		service,
		LOCAL_PLUGIN_NAMESPACE,
		safe_name,
		LOCAL_PLUGIN_VERSION,
		true,
	) {
		return "The plugin was saved but could not be started."
	}
	return ""
}

packages_directory_is_luau_plugin :: proc(plugin_dir: string) -> bool {
	versions, versions_error := os.read_directory_by_path(plugin_dir, -1, context.allocator)
	if versions_error != nil {return false}
	defer os.file_info_slice_delete(versions, context.allocator)

	found := false
	for version_entry in versions {
		if version_entry.type != .Directory {continue}
		metadata_path, path_ok := packages_join_path(
			[]string{version_entry.fullpath, PACKAGES_METADATA_DIR, PACKAGES_METADATA_FILE},
		)
		if !path_ok {continue}
		defer delete(metadata_path)
		bytes, read_error := os.read_entire_file(metadata_path, context.allocator)
		if read_error != nil {continue}
		defer delete(bytes)
		value, parse_error := json.parse_string(
			string(bytes),
			parse_integers = true,
			allocator = context.allocator,
		)
		if parse_error != nil {continue}
		defer json.destroy_value(value)
		info, info_ok := packages_metadata_plugin_info(value)
		if !info_ok {continue}
		defer package_plugin_metadata_destroy(&info)
		if info.is_native {return false}
		if info.is_plugin {found = true}
	}
	return found
}

packages_delete_plugin :: proc(service: ^Packages, namespace, name: string) -> string {
	if service == nil || service.service.data_model == nil {return "No active DataModel is available."}
	safe_namespace, namespace_ok := packages_safe_component(namespace)
	if !namespace_ok {return "The plugin name is not valid."}
	defer delete(safe_namespace)
	safe_name, name_ok := packages_safe_component(name)
	if !name_ok {return "The plugin name is not valid."}
	defer delete(safe_name)

	root, root_ok := packages_downloads_root()
	if !root_ok {return "The plugin folder is unavailable."}
	defer delete(root)
	plugin_dir, plugin_dir_ok := packages_join_path([]string{root, safe_namespace, safe_name})
	if !plugin_dir_ok {return "The plugin folder is unavailable."}
	defer delete(plugin_dir)
	if !os.is_directory(plugin_dir) {return "This plugin is not installed."}
	if !packages_directory_is_luau_plugin(plugin_dir) {return "This package is not a Luau plugin."}

	staging, staging_error := os.make_directory_temp(root, "deleted-plugin-*", context.allocator)
	if staging_error != nil {return "The plugin files could not be deleted."}
	defer {
		_ = os.remove_all(staging)
		delete(staging)
	}
	removed, removed_ok := packages_join_path([]string{staging, "plugin"})
	if !removed_ok {return "The plugin files could not be deleted."}
	defer delete(removed)
	if os.rename(plugin_dir, removed) != nil {return "The plugin files could not be deleted."}

	prefix := fmt.tprintf("%s/%s@", safe_namespace, safe_name)
	versions := make([dynamic]string, context.temp_allocator)
	for key in service.plugin_scripts {
		if strings.has_prefix(key, prefix) {
			append(&versions, strings.clone(key[len(prefix):], context.temp_allocator))
		}
	}
	for version in versions {packages_unload_plugin(service, safe_namespace, safe_name, version)}

	plugin_id := packages_luau_plugin_id(safe_namespace, safe_name)
	defer delete(plugin_id)
	if plugin_id in service.plugin_enabled_settings {
		stored_key, _ := delete_key(&service.plugin_enabled_settings, plugin_id)
		delete(stored_key)
		packages_save_plugin_settings(service)
	}
	plugin_forget_settings(
		cast(^Plugin)Service_Get_Service(&service.service, "Plugin"),
		plugin_id,
	)
	return ""
}

plugin_forget_settings :: proc(service: ^Plugin, plugin_id: string) {
	if service == nil || plugin_id == "" {return}
	prefix := plugin_setting_storage_key(plugin_id, "")
	defer delete(prefix)
	stale := make([dynamic]string, context.temp_allocator)
	for key in service.settings {
		if strings.has_prefix(key, prefix) {append(&stale, key)}
	}
	if len(stale) == 0 {return}
	for key in stale {
		stored_key, setting := delete_key(&service.settings, key)
		studio_setting_clear(setting)
		delete(stored_key)
	}
	plugin_save_settings(service)
}

packages_unload_plugin :: proc(service: ^Packages, namespace, name, version: string) {
	key := fmt.tprintf("%s/%s@%s", namespace, name, version)
	script, loaded := service.plugin_scripts[key]
	if !loaded {return}

	plugin_id := packages_luau_plugin_id(namespace, name)
	defer delete(plugin_id)

	stored_key, _ := delete_key(&service.plugin_scripts, key)
	delete(stored_key)
	stored_key, _ = delete_key(&service.loaded_plugins, key)
	delete(stored_key)

	root := script
	for root != nil && root.parent != nil {root = root.parent}
	for candidate, index in service.plugin_roots {
		if candidate == root {
			ordered_remove(&service.plugin_roots, index)
			break
		}
	}

	data_model := service.service.data_model
	signals.Expire_Plugin(data_model.registry.signal_registry, plugin_id)
	script_context := cast(^ScriptContext)Service_Get_Service(&service.service, "ScriptContext")
	packages_forget_scripts(script_context, root)
	if scheduler := script_context_task_scheduler(script_context); scheduler != nil {
		TaskScheduler_Cancel_Plugin(scheduler, plugin_id)
	}
	run_service := cast(^RunService)Service_Get_Service(&service.service, "RunService")
	RunService_Unbind_Plugin(run_service, plugin_id)
	plugin_service := cast(^Plugin)Service_Get_Service(&service.service, "Plugin")
	plugin_unload_owned(plugin_service, plugin_id)
	classes.Destroy_Hierarchy(root)
}

packages_forget_scripts :: proc(script_context: ^ScriptContext, object: ^classes.Object) {
	if script_context == nil || object == nil {return}
	if common := classes.Script_Common_Of(object); common != nil && common.thread != nil {
		ScriptContext_Forget_Script(script_context, object)
	}
	for child in classes.Get_Children(object) {
		packages_forget_scripts(script_context, child)
	}
}

plugin_unload_owned :: proc(service: ^Plugin, plugin_id: string) {
	if service == nil || plugin_id == "" {return}
	owned := make([dynamic]^classes.Object, context.temp_allocator)
	#reverse for button in service.buttons {
		if button == nil || button.plugin_id != plugin_id {continue}
		switch button.kind {
		case .Action:
			action := container_of(button, PluginAction, "button")
			plugin_menus_forget_action(action)
			append(&owned, &action.object)
		case .ToolbarButton:
			append(&owned, &(container_of(button, PluginToolbarButton, "button")).object)
		}
		plugin_remove_button(button)
		button.plugin = nil
	}
	for menu in service.menus {
		if menu != nil && menu.plugin_id == plugin_id {append(&owned, &menu.object)}
	}
	for dock in service.dock_widgets {
		if dock != nil && dock.plugin_id == plugin_id {append(&owned, &dock.frame.object)}
	}
	for toolbar in service.toolbars {
		if toolbar != nil && toolbar.plugin_id == plugin_id {append(&owned, &toolbar.object)}
	}
	for object in owned {classes.Destroy_Hierarchy(object)}

	stale := make([dynamic]string, context.temp_allocator)
	for key, definition in service.setting_definitions {
		if definition.plugin_id == plugin_id {append(&stale, key)}
	}
	for key in stale {
		stored_key, definition := delete_key(&service.setting_definitions, key)
		plugin_setting_definition_clear(&definition)
		delete(stored_key)
	}
}

TaskScheduler_Cancel_Plugin :: proc(scheduler: ^TaskScheduler, plugin_id: string) {
	if scheduler == nil || plugin_id == "" {return}
	for index := len(scheduler.tasks) - 1; index >= 0; index -= 1 {
		if index >= len(scheduler.tasks) {continue}
		thread := scheduler.tasks[index].thread
		if vm.ThreadPluginContext(thread) == plugin_id {
			TaskScheduler_Cancel_Thread(scheduler, thread)
		}
	}
	for index := len(scheduler.instance_waiters) - 1; index >= 0; index -= 1 {
		waiter := scheduler.instance_waiters[index]
		if vm.ThreadPluginContext(waiter.thread) != plugin_id {continue}
		ordered_remove(&scheduler.instance_waiters, index)
		vm.ReleaseValue(scheduler.L, waiter.thread_ref)
	}
	for index := len(scheduler.child_waiters) - 1; index >= 0; index -= 1 {
		waiter := scheduler.child_waiters[index]
		if vm.ThreadPluginContext(waiter.thread) != plugin_id {continue}
		ordered_remove(&scheduler.child_waiters, index)
		delete(waiter.target)
		vm.ReleaseValue(scheduler.L, waiter.thread_ref)
	}
}

RunService_Unbind_Plugin :: proc(service: ^RunService, plugin_id: string) {
	if service == nil || plugin_id == "" {return}
	for index := len(service.callbacks) - 1; index >= 0; index -= 1 {
		binding := service.callbacks[index]
		if binding.plugin_id != plugin_id {continue}
		ordered_remove(&service.callbacks, index)
		vm.ReleaseValue(
			service.data_model.registry.classes.vm_state.L,
			binding.callback_ref,
		)
		delete(binding.name)
		delete(binding.plugin_id)
		vm.ScriptRun_Release(binding.script_run)
	}
}
