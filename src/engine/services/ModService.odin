package services
// wire:service

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import serializer "../serializer"
import signals "../signals"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:os"
import "core:strings"

MOD_MAX_FILE_SIZE :: 64 * 1024 * 1024
MOD_MAX_MODULES :: 512
MOD_MAX_LOADED :: 256

MOD_SAFE_GLOBALS := [?]string {
	"assert",
	"error",
	"ipairs",
	"next",
	"pairs",
	"pcall",
	"xpcall",
	"print",
	"warn",
	"rawequal",
	"rawget",
	"rawset",
	"rawlen",
	"select",
	"tonumber",
	"tostring",
	"type",
	"typeof",
	"unpack",
	"setmetatable",
	"tick",
	"time",
	"elapsedTime",
	"Enum",
}

MOD_SAFE_LIBRARIES := [?]string {
	"math",
	"string",
	"table",
	"coroutine",
	"bit32",
	"utf8",
	"buffer",
	"vector",
	"task",
	"Vector3",
	"Vector2",
	"Vector3int16",
	"Vector2int16",
	"CFrame",
	"Color3",
	"UDim",
	"UDim2",
	"Rect",
	"Ray",
	"Region3",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"BrickColor",
	"TweenInfo",
	"Random",
	"DateTime",
	"Font",
	"Spline",
	"PhysicalProperties",
	"Axes",
	"Faces",
	"RaycastParams",
	"OverlapParams",
}

ModService_Class := classes.Class_Info {
	name   = "ModService",
	parent = &Service_Class,
}

Mod_Record :: struct {
	id:          string,
	sandbox_id:  u16,
	name:        string,
	version:     string,
	author:      string,
	description: string,
	modules:     map[string]string,
	loading:     map[string]bool,
	env_ref:     i32,
	cache_ref:   i32,
	from_server: bool,
	pack:        []u8,
}

ModService :: struct {
	using service: Service,
	mods_folder:          string,
	mods:                 [dynamic]^Mod_Record,
	loaded_signal:        ^signals.Signal,
	handler_ref:          i32,
	handler_capabilities: vm.Thread_Security_Capabilities,
}

mod_service_default_folder :: proc() -> string {
	when ODIN_OS == .JS {
		return ""
	} else {
		data_dir, err := os.user_data_dir(context.temp_allocator)
		if err != nil {return ""}
		joined, join_err := os.join_path({data_dir, "Kinemium", "Mods"}, context.allocator)
		if join_err != nil {return ""}
		return joined
	}
}

mod_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(ModService)
	service^ = ModService {
		service     = Service_Init(&ModService_Class, "ModService", data_model),
		mods_folder = mod_service_default_folder(),
	}
	return &service.object
}

mod_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^ModService)object
	L := mod_service_lua(service)
	for len(service.mods) > 0 {
		mod_record_unload(service, L, service.mods[len(service.mods) - 1], false)
	}
	delete(service.mods)
	delete(service.mods_folder)
	if service.loaded_signal != nil {signals.Destroy(service.loaded_signal)}
	if service.handler_ref > 0 && L != nil {vm.ReleaseValue(L, service.handler_ref)}
	classes.Object_Destroy(object)
	free(service)
}

mod_service_lua :: proc(service: ^ModService) -> ^vm.State {
	registry := service.object.signal_registry
	if registry == nil || registry.vm_state == nil {return nil}
	return registry.vm_state.L
}

mod_find :: proc(service: ^ModService, id: string) -> (^Mod_Record, int) {
	for record, index in service.mods {
		if record.id == id {return record, index}
	}
	return nil, -1
}

mod_find_sandbox :: proc(service: ^ModService, sandbox_id: u16) -> ^Mod_Record {
	for record in service.mods {
		if record.sandbox_id == sandbox_id {return record}
	}
	return nil
}

mod_id_valid :: proc(id: string) -> bool {
	if len(id) == 0 || len(id) > 128 || id == "." || id == ".." {return false}
	for c in transmute([]u8)id {
		if !((c >= 'A' && c <= 'Z') ||
			   (c >= 'a' && c <= 'z') ||
			   (c >= '0' && c <= '9') ||
			   c == '_' ||
			   c == '-' ||
			   c == '.' ||
			   c == ' ') {return false}
	}
	return true
}

mod_attribute_string :: proc(L: ^vm.State, object: ^classes.Object, name: string) -> string {
	for attribute in object.attributes {
		if attribute.name != name {continue}
		vm.PushRegistryReference(L, attribute.value_ref)
		defer vm.Pop(L)
		if vm.TypeOf(L, -1) != .String {return ""}
		text, _ := vm.ToString(L, -1)
		return strings.clone(text)
	}
	return ""
}

mod_relative_path :: proc(root, object: ^classes.Object) -> string {
	names: [dynamic]string
	defer delete(names)
	for current := object; current != nil && current != root; current = current.parent {
		append(&names, current.name)
	}
	builder := strings.builder_make()
	for i := len(names) - 1; i >= 0; i -= 1 {
		if i != len(names) - 1 {strings.write_byte(&builder, '/')}
		strings.write_string(&builder, names[i])
	}
	return strings.to_string(builder)
}

mod_strip_content :: proc(record: ^Mod_Record, root, object: ^classes.Object) -> string {
	children := make([dynamic]^classes.Object, 0, len(object.children))
	defer delete(children)
	for child in object.children {append(&children, child)}
	for child in children {
		if kind, is_script := classes.Script_Kind_Of(child); is_script {
			if kind == .ModuleScript {
				if len(record.modules) >= MOD_MAX_MODULES {return "the mod has too many modules"}
				common := classes.Script_Common_Of(child)
				path := mod_relative_path(root, child)
				if path in record.modules {
					delete(path)
					return fmt.tprintf("two modules share the path %q", mod_relative_path(root, child))
				}
				record.modules[path] = strings.clone(common.source if common != nil else "")
			}
			if err := mod_strip_content(record, root, child); err != "" {return err}
			classes.Destroy_Hierarchy(child)
			continue
		}
		if classes.Sandbox_Class_Forbidden(child.class) {
			classes.Destroy_Hierarchy(child)
			continue
		}
		if err := mod_strip_content(record, root, child); err != "" {return err}
	}
	return ""
}

mod_read_pack :: proc(
	service: ^ModService,
	L: ^vm.State,
	data: []u8,
) -> (
	^classes.Object,
	string,
) {
	if len(data) > MOD_MAX_FILE_SIZE {return nil, "the mod is larger than 64 MiB"}
	root, err := serializer.Deserialize(service.object.signal_registry, L, nil, data)
	if !serializer.Error_Is_None(err) {
		message := serializer.Error_String(err)
		text := fmt.tprintf("the mod pack is invalid: %s", message)
		delete(message)
		serializer.Error_Delete(&err)
		return nil, text
	}
	if root.class == &classes.Folder_Class && root.name == "SerializedInstances" {
		if len(root.children) != 1 {
			classes.Destroy_Hierarchy(root)
			return nil, "a mod pack must contain exactly one root instance"
		}
		child := root.children[0]
		classes.Set_Parent(child, nil)
		classes.Destroy_Hierarchy(root)
		root = child
	}
	if classes.Sandbox_Class_Forbidden(root.class) || classes.Script_Is_Script(root) {
		classes.Destroy_Hierarchy(root)
		return nil, "a mod pack's root can't be a script or service"
	}
	return root, ""
}

mod_read_file :: proc(service: ^ModService, id: string) -> ([]u8, string) {
	when ODIN_OS == .JS {
		return nil, "mods can't be read from files in the web build"
	} else {
		if service.mods_folder == "" {return nil, "ModService.ModsFolder isn't set"}
		if !mod_id_valid(id) {return nil, "invalid mod id"}
		path, join_err := os.join_path({service.mods_folder, fmt.tprintf("%s.kine", id)}, context.temp_allocator)
		if join_err != nil {return nil, "invalid mod path"}
		info, stat_err := os.stat(path, context.temp_allocator)
		if stat_err != nil {return nil, fmt.tprintf("mod %q wasn't found", id)}
		if info.size > MOD_MAX_FILE_SIZE {return nil, "the mod is larger than 64 MiB"}
		data, read_err := os.read_entire_file(path, context.allocator)
		if read_err != nil {return nil, fmt.tprintf("mod %q couldn't be read", id)}
		return data, ""
	}
}

mod_push_info :: proc(L: ^vm.State, id, name, version, author, description: string) {
	vm.NewTable(L, 0, 5)
	vm.PushString(L, id)
	vm.SetField(L, -2, "Id")
	vm.PushString(L, name)
	vm.SetField(L, -2, "Name")
	vm.PushString(L, version)
	vm.SetField(L, -2, "Version")
	vm.PushString(L, author)
	vm.SetField(L, -2, "Author")
	vm.PushString(L, description)
	vm.SetField(L, -2, "Description")
}

mod_available :: proc(service: ^ModService, L: ^vm.State) -> i32 {
	vm.NewTable(L)
	result := vm.StackTop(L)
	when ODIN_OS != .JS {
		if service.mods_folder == "" {return 1}
		entries, read_err := os.read_directory_by_path(service.mods_folder, -1, context.allocator)
		if read_err != nil {return 1}
		defer os.file_info_slice_delete(entries, context.allocator)
		count := 0
		for entry in entries {
			if os.is_directory(entry.fullpath) || !strings.has_suffix(entry.name, ".kine") {continue}
			id := entry.name[:len(entry.name) - 5]
			if !mod_id_valid(id) {continue}
			data, err := mod_read_file(service, id)
			if err != "" {continue}
			root, pack_err := mod_read_pack(service, L, data)
			delete(data)
			if pack_err != "" {continue}
			name := mod_attribute_string(L, root, "ModName")
			version := mod_attribute_string(L, root, "Version")
			author := mod_attribute_string(L, root, "Author")
			description := mod_attribute_string(L, root, "Description")
			mod_push_info(L, id, name if name != "" else id, version, author, description)
			delete(name)
			delete(version)
			delete(author)
			delete(description)
			classes.Destroy_Hierarchy(root)
			count += 1
			vm.RawSetIndex(L, result, count)
		}
	}
	return 1
}

mod_require :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	service := cast(^ModService)vm.UpvaluePointer(L, 1)
	sandbox_id := u16(vm.ArgNumber(L, int(vm.UpvalueIndex(2))))
	record := mod_find_sandbox(service, sandbox_id)
	if record == nil {return vm.RaiseError(L, "this mod has been unloaded")}
	path := vm.ArgString(L, 1)
	vm.PushRegistryReference(L, record.cache_ref)
	_ = vm.GetField(L, -1, path)
	if !vm.IsNil(L, -1) {return 1}
	vm.Pop(L, 2)
	source, found := record.modules[path]
	if !found {return vm.RaiseError(L, fmt.tprintf("the mod has no module %q", path))}
	if record.loading[path] {return vm.RaiseError(L, fmt.tprintf("module %q requires itself", path))}
	registry := service.object.signal_registry
	vm.PushRegistryReference(L, record.env_ref)
	env_index := vm.StackTop(L)
	ok, err := vm.LoadSource(
		registry.vm_state,
		L,
		source,
		fmt.tprintf("%s/%s", record.name, path),
		env_index,
	)
	if !ok {
		message := strings.clone(err, context.temp_allocator)
		delete(err)
		return vm.RaiseError(L, message)
	}
	vm.Remove(L, env_index)
	stable_path: string
	for key in record.modules {if key == path {stable_path = key; break}}
	record.loading[stable_path] = true
	call_ok, call_err := vm.ProtectedCall(L, 0, 1)
	delete_key(&record.loading, stable_path)
	if !call_ok {
		message := strings.clone(call_err, context.temp_allocator)
		delete(call_err)
		return vm.RaiseError(L, message)
	}
	if vm.IsNil(L, -1) {
		vm.Pop(L)
		vm.PushBoolean(L, true)
	}
	vm.PushRegistryReference(L, record.cache_ref)
	vm.PushValue(L, -2)
	vm.SetField(L, -2, stable_path)
	vm.Pop(L)
	return 1
}

mod_build_environment :: proc(
	service: ^ModService,
	L: ^vm.State,
	record: ^Mod_Record,
	options_index: int,
) {
	vm.NewTable(L)
	safe := vm.StackTop(L)
	for name in MOD_SAFE_GLOBALS {
		_ = vm.GetGlobal(L, name)
		if vm.IsNil(L, -1) {vm.Pop(L); continue}
		vm.SetField(L, safe, name)
	}
	for name in MOD_SAFE_LIBRARIES {
		_ = vm.GetGlobal(L, name)
		if vm.IsTable(L, -1) {
			vm.PushFrozenTableCopy(L, -1)
			vm.Remove(L, -2)
		}
		if vm.IsNil(L, -1) {vm.Pop(L); continue}
		vm.SetField(L, safe, name)
	}
	vm.NewTable(L, 0, 3)
	if vm.GetGlobal(L, "os") == .Table {
		for field in ([3]string{"clock", "time", "date"}) {
			_ = vm.GetField(L, -1, field)
			vm.SetField(L, -3, field)
		}
	}
	vm.Pop(L)
	vm.SetReadonly(L, -1, true)
	vm.SetField(L, safe, "os")
	vm.PushFunction(L, "getmetatable", vm.SandboxGetMetatable)
	vm.SetField(L, safe, "getmetatable")
	vm.PushLightUserdata(L, service)
	vm.PushNumber(L, f64(record.sandbox_id))
	vm.PushFunction(L, "require", mod_require, 2)
	vm.SetField(L, safe, "require")

	policy := classes.sandbox_policies[record.sandbox_id]
	if policy != nil && policy.create_instances {
		for name in ([2]string{"Instance", "Classes"}) {
			if name == "Classes" && !policy.define_classes {continue}
			_ = vm.GetGlobal(L, name)
			if vm.IsTable(L, -1) {
				vm.PushFrozenTableCopy(L, -1)
				vm.Remove(L, -2)
				vm.SetField(L, safe, name)
			} else {
				vm.Pop(L)
			}
		}
	}

	vm.NewTable(L, 0, 8)
	mod_table := vm.StackTop(L)
	vm.PushString(L, record.id)
	vm.SetField(L, mod_table, "Id")
	vm.PushString(L, record.name)
	vm.SetField(L, mod_table, "Name")
	vm.PushString(L, record.version)
	vm.SetField(L, mod_table, "Version")
	vm.PushString(L, record.author)
	vm.SetField(L, mod_table, "Author")
	if policy != nil {classes.Push_Object(L, policy.root)} else {vm.PushNil(L)}
	vm.SetField(L, mod_table, "Content")
	vm.NewTable(L)
	services_index := vm.StackTop(L)
	if policy != nil && service.data_model != nil {
		for name in policy.services {
			object := DataModel_Get_Service(service.data_model, name)
			if object == nil {continue}
			classes.Push_Object(L, object)
			vm.SetField(L, services_index, name)
		}
	}
	vm.SetReadonly(L, services_index, true)
	vm.SetField(L, mod_table, "Services")
	if options_index > 0 && vm.IsTable(L, options_index) {
		_ = vm.GetField(L, options_index, "Api")
		vm.SetField(L, mod_table, "Api")
	}
	vm.SetReadonly(L, mod_table, true)
	vm.SetField(L, safe, "mod")
	vm.SetReadonly(L, safe, true)

	vm.NewTable(L)
	vm.NewTable(L, 0, 2)
	vm.PushValue(L, safe)
	vm.SetField(L, -2, "__index")
	vm.PushBoolean(L, false)
	vm.SetField(L, -2, "__metatable")
	vm.SetReadonly(L, -1, true)
	_ = vm.SetMetatable(L, -2)
	record.env_ref = vm.RetainValue(L, -1)
	vm.Pop(L, 2)
	vm.NewTable(L)
	record.cache_ref = vm.RetainValue(L, -1)
	vm.Pop(L)
}

mod_run_main :: proc(service: ^ModService, L: ^vm.State, record: ^Mod_Record) {
	source, found := record.modules["Main"]
	if !found {return}
	registry := service.object.signal_registry
	thread := vm.NewThread(L)
	thread_ref := vm.RetainValue(L)
	vm.Pop(L)
	defer vm.ReleaseValue(L, thread_ref)
	vm.SetThreadSecurityCapabilities(thread, vm.SandboxCapabilities(record.sandbox_id))
	vm.PushRegistryReference(thread, record.env_ref)
	ok, err := vm.LoadSource(
		registry.vm_state,
		thread,
		source,
		fmt.tprintf("%s/Main", record.name),
		vm.StackTop(thread),
	)
	if !ok {
		log_service_report_runtime_error(&service.service, fmt.tprintf("[Mod %s] %s", record.name, err))
		delete(err)
		return
	}
	vm.Remove(thread, -2)
	record.loading["Main"] = true
	_, _, resume_error, traceback := vm.ResumeThreadTraceback(thread, L, 0)
	delete_key(&record.loading, "Main")
	if resume_error != "" {
		detail := traceback if len(traceback) > 0 else resume_error
		log_service_report_runtime_error(&service.service, fmt.tprintf("[Mod %s] %s", record.name, detail))
		delete(resume_error)
		delete(traceback)
	}
}

mod_load_root :: proc(
	service: ^ModService,
	L: ^vm.State,
	id: string,
	root: ^classes.Object,
	options_index: int,
	from_server: bool,
	pack: []u8,
) -> string {
	main_L := mod_service_lua(service)
	if !mod_id_valid(id) {
		classes.Destroy_Hierarchy(root)
		return "invalid mod id"
	}
	if existing, _ := mod_find(service, id); existing != nil {
		classes.Destroy_Hierarchy(root)
		return fmt.tprintf("mod %q is already loaded", id)
	}
	if len(service.mods) >= MOD_MAX_LOADED {
		classes.Destroy_Hierarchy(root)
		return "too many mods are loaded"
	}
	sandbox_id, id_ok := vm.NewSandboxId()
	if !id_ok {
		classes.Destroy_Hierarchy(root)
		return "no more mod slots are available"
	}

	record := new(Mod_Record)
	record.id = strings.clone(id)
	record.sandbox_id = sandbox_id
	record.from_server = from_server
	record.name = mod_attribute_string(main_L, root, "ModName")
	if record.name == "" {record.name = strings.clone(id)}
	record.version = mod_attribute_string(main_L, root, "Version")
	record.author = mod_attribute_string(main_L, root, "Author")
	record.description = mod_attribute_string(main_L, root, "Description")
	if strip_err := mod_strip_content(record, root, root); strip_err != "" {
		message := strings.clone(strip_err, context.temp_allocator)
		mod_record_free(main_L, record)
		classes.Destroy_Hierarchy(root)
		return message
	}

	policy := new(classes.Sandbox_Policy)
	policy.id = sandbox_id
	policy.root = root
	if options_index > 0 && vm.IsTable(L, options_index) {
		if vm.GetField(L, options_index, "Grants") == .Table {
			count := vm.RawLen(L, -1)
			for i in 1 ..= count {
				if vm.RawGetIndex(L, -1, i) == .String {
					name, _ := vm.ToString(L, -1)
					if name not_in policy.services {policy.services[strings.clone(name)] = true}
				}
				vm.Pop(L)
			}
		}
		vm.Pop(L)
		if vm.GetField(L, options_index, "CreateInstances") == .Boolean {
			policy.create_instances = vm.ArgBoolean(L, -1)
		}
		vm.Pop(L)
		if vm.GetField(L, options_index, "DefineClasses") == .Boolean {
			policy.define_classes = vm.ArgBoolean(L, -1)
		}
		vm.Pop(L)
		replicate := vm.GetField(L, options_index, "Replicate") == .Boolean && vm.ArgBoolean(L, -1)
		vm.Pop(L)
		if replicate && !from_server {
			record.pack = make([]u8, len(pack))
			copy(record.pack, pack)
		}
	}
	classes.Sandbox_Register_Policy(policy)
	append(&service.mods, record)

	mod_build_environment(service, L, record, options_index)
	mod_run_main(service, L, record)
	if !root.destroyed {mod_fire_loaded(service, L, record.id, root)}
	return ""
}

mod_load :: proc(
	service: ^ModService,
	L: ^vm.State,
	id: string,
	data: []u8,
	options_index: int,
) -> i32 {
	if !mod_id_valid(id) {return vm.RaiseError(L, "invalid mod id")}
	if existing, _ := mod_find(service, id); existing != nil {
		return vm.RaiseError(L, fmt.tprintf("mod %q is already loaded", id))
	}
	root, pack_err := mod_read_pack(service, mod_service_lua(service), data)
	if pack_err != "" {return vm.RaiseError(L, pack_err)}
	if err := mod_load_root(service, L, id, root, options_index, false, data); err != "" {
		return vm.RaiseError(L, err)
	}
	if root.destroyed {vm.PushNil(L)} else {classes.Push_Object(L, root)}
	return 1
}

mod_loaded_signal :: proc(service: ^ModService) -> ^signals.Signal {
	if service.loaded_signal == nil {
		registry := service.object.signal_registry
		if registry == nil || registry.signal_registry == nil {return nil}
		service.loaded_signal = signals.Create(registry.signal_registry)
	}
	return service.loaded_signal
}

mod_fire_loaded :: proc(service: ^ModService, L: ^vm.State, id: string, root: ^classes.Object) {
	if service.loaded_signal == nil {return}
	vm.PushString(L, id)
	classes.Push_Object(L, root)
	signals.Fire(L, service.loaded_signal, 2)
	vm.Pop(L, 2)
}

Mod_Receive_Replicated :: proc(service: ^ModService, L: ^vm.State, id: string, data: []u8) {
	if existing, _ := mod_find(service, id); existing != nil {
		log_service_report_runtime_error(
			&service.service,
			fmt.tprintf("[Mod] the server sent mod %q, but a mod with that id is already loaded", id),
		)
		return
	}
	root, pack_err := mod_read_pack(service, L, data)
	if pack_err != "" {
		log_service_report_runtime_error(&service.service, fmt.tprintf("[Mod %s] %s", id, pack_err))
		return
	}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	options_index := 0
	if service.handler_ref > 0 {
		vm.PushRegistryReference(L, service.handler_ref)
		name := mod_attribute_string(L, root, "ModName")
		version := mod_attribute_string(L, root, "Version")
		author := mod_attribute_string(L, root, "Author")
		description := mod_attribute_string(L, root, "Description")
		mod_push_info(L, id, name if name != "" else id, version, author, description)
		delete(name)
		delete(version)
		delete(author)
		delete(description)
		previous := vm.GetThreadSecurityCapabilities(L)
		vm.SetThreadSecurityCapabilities(L, service.handler_capabilities)
		ok, err := vm.ProtectedCall(L, 1, 1)
		vm.SetThreadSecurityCapabilities(L, previous)
		if !ok {
			log_service_report_runtime_error(
				&service.service,
				fmt.tprintf("[Mod %s] the replicated mod handler failed: %s", id, err),
			)
			delete(err)
			classes.Destroy_Hierarchy(root)
			return
		}
		if vm.TypeOf(L, -1) == .Boolean && !vm.ArgBoolean(L, -1) {
			classes.Destroy_Hierarchy(root)
			return
		}
		if vm.IsTable(L, -1) {options_index = vm.StackTop(L)}
	}
	if err := mod_load_root(service, L, id, root, options_index, true, nil); err != "" {
		log_service_report_runtime_error(&service.service, fmt.tprintf("[Mod %s] %s", id, err))
	}
}

Mod_Unload_Replicated :: proc(service: ^ModService, L: ^vm.State, id: string) {
	record, _ := mod_find(service, id)
	if record == nil || !record.from_server {return}
	mod_record_unload(service, L, record, true)
}

Mod_Unload_All_Replicated :: proc(service: ^ModService, L: ^vm.State) {
	for i := len(service.mods) - 1; i >= 0; i -= 1 {
		if service.mods[i].from_server {mod_record_unload(service, L, service.mods[i], true)}
	}
}

mod_record_free :: proc(L: ^vm.State, record: ^Mod_Record) {
	for path, source in record.modules {
		delete(path)
		delete(source)
	}
	delete(record.modules)
	delete(record.loading)
	if L != nil {
		if record.env_ref > 0 {vm.ReleaseValue(L, record.env_ref)}
		if record.cache_ref > 0 {vm.ReleaseValue(L, record.cache_ref)}
	}
	delete(record.pack)
	delete(record.id)
	delete(record.name)
	delete(record.version)
	delete(record.author)
	delete(record.description)
	free(record)
}

mod_record_unload :: proc(service: ^ModService, L: ^vm.State, record: ^Mod_Record, destroy_content: bool) {
	vm.RevokeSandbox(record.sandbox_id)
	if service.object.signal_registry != nil {
		classes.Custom_Class_Undefine_Sandbox(service.object.signal_registry, L, u16(record.sandbox_id))
	}
	root: ^classes.Object
	if policy := classes.sandbox_policies[record.sandbox_id]; policy != nil {root = policy.root}
	classes.Sandbox_Forget_Policy(record.sandbox_id)
	for entry, index in service.mods {
		if entry == record {ordered_remove(&service.mods, index); break}
	}
	if destroy_content && root != nil && !root.destroyed {
		classes.Destroy_Hierarchy(root)
	}
	mod_record_free(L, record)
}

mod_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^ModService)object
	switch key {
	case "ModsFolder":
		vm.PushString(L, service.mods_folder)
		return true
	case "ModLoaded":
		signal := mod_loaded_signal(service)
		if signal == nil {return false}
		signals.Push(L, signal)
		return true
	case "GetAvailableMods",
	     "LoadMod",
	     "LoadModFromBuffer",
	     "UnloadMod",
	     "GetLoadedMods",
	     "SetReplicatedModHandler":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

mod_service_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	service := cast(^ModService)object
	if key == "ModsFolder" {
		delete(service.mods_folder)
		service.mods_folder = strings.clone(vm.ArgString(L, value_index))
		return true
	}
	return false
}

mod_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	dt: ^datatypes.Registry,
	en: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^ModService)object
	if _, sandboxed := vm.ThreadSandboxId(L); sandboxed {
		return vm.RaiseError(L, "mods can't use ModService"), true
	}
	if vm.ThreadIsParallel(L) {
		return vm.RaiseError(L, "ModService requires task.synchronize()"), true
	}
	switch method {
	case "GetAvailableMods":
		return mod_available(service, L), true
	case "LoadMod":
		id := vm.ArgString(L, 2)
		data, err := mod_read_file(service, id)
		if err != "" {return vm.RaiseError(L, err), true}
		defer delete(data)
		return mod_load(service, L, id, data, 3 if vm.IsTable(L, 3) else 0), true
	case "LoadModFromBuffer":
		id := vm.ArgString(L, 2)
		data := vm.ArgBuffer(L, 3)
		return mod_load(service, L, id, data, 4 if vm.IsTable(L, 4) else 0), true
	case "UnloadMod":
		record, _ := mod_find(service, vm.ArgString(L, 2))
		if record == nil {
			vm.PushBoolean(L, false)
			return 1, true
		}
		mod_record_unload(service, mod_service_lua(service), record, true)
		vm.PushBoolean(L, true)
		return 1, true
	case "SetReplicatedModHandler":
		if !vm.IsNoneOrNil(L, 2) && !vm.IsFunction(L, 2) {
			return vm.RaiseError(L, "SetReplicatedModHandler expects a function or nil"), true
		}
		if service.handler_ref > 0 {vm.ReleaseValue(L, service.handler_ref)}
		service.handler_ref = 0
		if vm.IsFunction(L, 2) {
			service.handler_ref = vm.RetainValue(L, 2)
			service.handler_capabilities = vm.GetThreadSecurityCapabilities(L)
		}
		return 0, true
	case "GetLoadedMods":
		vm.NewTable(L, len(service.mods), 0)
		for record, index in service.mods {
			mod_push_info(L, record.id, record.name, record.version, record.author, record.description)
			vm.PushBoolean(L, record.from_server)
			vm.SetField(L, -2, "FromServer")
			vm.PushBoolean(L, record.pack != nil)
			vm.SetField(L, -2, "Replicated")
			vm.RawSetIndex(L, -2, index + 1)
		}
		return 1, true
	}
	return 0, false
}

Register_ModService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&ModService_Class,
		mod_service_construct,
		mod_service_destroy,
		creatable = false,
		get = mod_service_get,
		set = mod_service_set,
		namecall = mod_service_namecall,
		properties = []string{"ModsFolder"},
		methods = []string {
			"GetAvailableMods",
			"LoadMod",
			"LoadModFromBuffer",
			"UnloadMod",
			"GetLoadedMods",
			"SetReplicatedModHandler",
		},
		events = []string{"ModLoaded"},
	)
}
