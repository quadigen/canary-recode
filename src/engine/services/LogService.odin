package services
// wire:service

import "core:strings"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import signals "../signals"
import target "../target"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:bytes"
import "core:time"

LogService_Class := classes.Class_Info {
	name   = "LogService",
	parent = &Service_Class,
}

LogService :: struct {
	using service:      Service,
	message_count:      i64,
	history_generation: i64,
	info_count:         i64,
	warning_count:      i64,
	error_count:        i64,
	history:            [dynamic]LogEntry,
	message_out:        ^signals.Signal,
}

LOG_HISTORY_LIMIT :: 4000

playtest_pause_on_error: bool
playtest_paused: bool

Log_Pause_On_Playtest_Error :: proc(enabled: bool) {playtest_pause_on_error = enabled}
Log_Is_Playtest_Paused :: proc() -> bool {return playtest_paused}
Log_Resume_Playtest :: proc() {playtest_paused = false}


LogEntry :: struct {
	message:   []u8,
	log_type:  string,
	timestamp: i64,
}

log_service_add_entry :: proc(service: ^LogService, message: string, log_type: string) {
	append(
		&service.history,
		LogEntry {
			message = bytes.clone(transmute([]u8)message),
			log_type = log_type,
			timestamp = time.to_unix_seconds(time.now()),
		},
	)

	if len(service.history) > LOG_HISTORY_LIMIT {
		overflow := len(service.history) - LOG_HISTORY_LIMIT
		for index in 0 ..< overflow {
			delete(service.history[index].message)
		}
		remove_range(&service.history, 0, overflow)
	}
}

log_service_fire_message_out :: proc(service: ^LogService, message: string) {
	if service == nil || service.message_out == nil {
		return
	}
	model := service.service.data_model
	if model == nil || model.registry == nil || model.registry.vm_state == nil {
		return
	}
	L := model.registry.vm_state.L
	if L == nil {
		return
	}
	vm.PushString(L, message)
	signals.Fire(L, service.message_out, 1)
	vm.Pop(L)
}

log_service_emit_tagged :: proc(tag, message: string) {
	if tag == "ERROR" && playtest_pause_on_error && !playtest_paused {
		playtest_paused = true
		log_service_console_output(
			"WARN",
			"Paused on error. Press F6 in the playtest window to resume, or stop the playtest.",
			true,
		)
	}
	line_start := 0
	for index in 0 ..= len(message) {
		if index < len(message) && message[index] != '\n' {
			continue
		}

		line := message[line_start:index]
		if len(line) > 0 && line[len(line) - 1] == '\r' {
			line = line[:len(line) - 1]
		}

		log_service_console_output(tag, line, true)
		line_start = index + 1
	}
}

log_service_write_forwarded :: proc(service: ^LogService, message: string, log_type: string) {
	if service == nil {
		return
	}
	service.message_count += 1
	switch log_type {
	case "Info":
		service.info_count += 1
	case "Warn":
		service.warning_count += 1
	case "Error":
		service.error_count += 1
	}
	log_service_add_entry(service, message, log_type)
	log_service_fire_message_out(service, message)
}

log_service_write :: proc(service: ^LogService, message: string, log_type: string) {
	if service == nil {
		return
	}
	service.message_count += 1
	switch log_type {
	case "Info":
		service.info_count += 1
	case "Warn":
		service.warning_count += 1
	case "Error":
		service.error_count += 1
	}
	log_service_add_entry(service, message, log_type)
	log_service_fire_message_out(service, message)
	if target.is_playtest() {


		switch log_type {
		case "Info":
			log_service_emit_tagged("INFO", message)
			return
		case "Warn":
			log_service_emit_tagged("WARN", message)
			return
		case "Error":
			log_service_emit_tagged("ERROR", message)
			return
		case "Log":
			log_service_emit_tagged("LOG", message)
			return
		}
	}
	switch log_type {
	case "Info":
		log_service_console_output("INFO", message)
	case "Warn":
		log_service_console_output("WARN", message)
	case "Error":
		log_service_console_output("ERROR", message)
	case:
		log_service_console_output("", message)
	}
}

log_service_report_runtime_error :: proc(owner: ^Service, message: string) {
	if owner != nil && owner.data_model != nil && owner.data_model.registry != nil {
		service := cast(^LogService)Ensure_Service(owner.data_model.registry, "LogService")
		if service != nil {
			log_service_write(service, message, "Error")
			return
		}
	}
	if target.is_playtest() {
		log_service_emit_tagged("ERROR", message)
	} else {
		log_service_console_output("ERROR", message)
	}
}

log_service_luau_print :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if registry == nil {
		return 0
	}
	service_descriptor := Find_Service(registry, "LogService")
	if service_descriptor == nil {
		return 0
	}
	service := cast(^LogService)Ensure_Service(registry, "LogService")
	if service == nil {
		return 0
	}
	parts: [dynamic]string
	for index := 1; index <= vm.StackTop(L); index += 1 {
		append(&parts, vm.DisplayString(L, i32(index)))
	}
	message := strings.join(parts[:], "	")
	defer delete(message)
	delete(parts)
	log_service_write(service, message, "Log")
	return 0
}

log_service_luau_warn :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	registry := cast(^Registry)vm.UpvaluePointer(L)
	if registry == nil {
		return 0
	}
	service := cast(^LogService)Ensure_Service(registry, "LogService")
	if service == nil {
		return 0
	}
	parts: [dynamic]string
	for index := 1; index <= vm.StackTop(L); index += 1 {
		append(&parts, vm.DisplayString(L, i32(index)))
	}
	message := strings.join(parts[:], "	")
	defer delete(message)
	delete(parts)
	log_service_write(service, message, "Warn")
	return 0
}

Log_Game_Message :: proc(registry: ^Registry, message: string) {
	service := cast(^LogService)Ensure_Service(registry, "LogService")
	log_service_write(service, message, "Log")
}

Install_Log_Globals :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "print", log_service_luau_print, 1)
	vm.SetGlobalFromStack(vm_state, "print")
	vm.PushLightUserdata(vm_state.L, registry)
	vm.PushFunction(vm_state.L, "warn", log_service_luau_warn, 1)
	vm.SetGlobalFromStack(vm_state, "warn")
}

log_service_clear_history :: proc(service: ^LogService) {
	for entry in service.history {
		delete(entry.message)
	}

	delete(service.history)
	service.history = nil
}

log_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(LogService)

	service.service = Service_Init(&LogService_Class, "LogService", data_model)

	model := cast(^DataModel)data_model
	if model != nil && model.registry != nil && model.registry.signal_registry != nil {
		service.message_out = signals.Create(model.registry.signal_registry)
	}

	return &service.object
}

log_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^LogService)object

	switch key {
	case "MessageCount", "HistoryGeneration", "InfoCount", "WarningCount", "ErrorCount":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			_ = vm.RaiseError(L, "LogService counters require internal Studio access")
			return true
		}
		switch key {
		case "MessageCount":
			vm.PushNumber(L, f64(service.message_count))
		case "HistoryGeneration":
			vm.PushNumber(L, f64(service.history_generation))
		case "InfoCount":
			vm.PushNumber(L, f64(service.info_count))
		case "WarningCount":
			vm.PushNumber(L, f64(service.warning_count))
		case "ErrorCount":
			vm.PushNumber(L, f64(service.error_count))
		}

	case "MessageOut":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			_ = vm.RaiseError(L, "LogService.MessageOut requires internal Studio access")
			return true
		}
		signals.Push(L, service.message_out)

	case "Clear", "ClearOutput", "GetLogHistory":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			_ = vm.RaiseError(L, "LogService history APIs require internal Studio access")
			return true
		}
		vm.PushUserdataMethod(L, key)
	case "Log", "Info", "Warn", "Error":
		vm.PushUserdataMethod(L, key)

	case:
		return false
	}

	return true
}

log_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^LogService)object

	switch method {
	case "Log":
		message := vm.ArgString(L, 2)
		log_service_write(service, message, "Log")
		return 0, true

	case "Info":
		message := vm.ArgString(L, 2)

		log_service_write(service, message, "Info")
		return 0, true

	case "Warn":
		message := vm.ArgString(L, 2)

		log_service_write(service, message, "Warn")
		return 0, true

	case "Error":
		message := vm.ArgString(L, 2)

		log_service_write(service, message, "Error")
		return 0, true

	case "Clear", "ClearOutput":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "LogService history APIs require internal Studio access"), true
		}
		service.history_generation += 1
		service.message_count = 0
		service.info_count = 0
		service.warning_count = 0
		service.error_count = 0
		log_service_clear_history(service)

		return 0, true
	case "GetLogHistory":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "LogService history APIs require internal Studio access"), true
		}
		vm.NewTable(L, len(service.history), 0)

		for entry, i in service.history {
			vm.NewTable(L, 0, 3)

			vm.PushString(L, string(entry.message))
			vm.SetField(L, -2, "message")

			vm.PushString(L, entry.log_type)
			vm.SetField(L, -2, "type")

			message_type := enums.MessageType.MessageOutput
			switch entry.log_type {
			case "Info":
				message_type = .MessageInfo
			case "Warn":
				message_type = .MessageWarning
			case "Error":
				message_type = .MessageError
			}
			if enums.Push_Item_By_Value(L, enum_registry, "MessageType", i64(message_type)) {
				vm.SetField(L, -2, "messageType")
			}

			vm.PushNumber(L, f64(entry.timestamp))
			vm.SetField(L, -2, "timestamp")

			vm.RawSetIndex(L, -2, i + 1)
		}

		return 1, true
	}

	return 0, false
}

log_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	log_service_clear_history(cast(^LogService)object)
	classes.Object_Destroy(object)
	free(cast(^LogService)object)
}

Register_LogService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&LogService_Class,
		log_service_construct,
		log_service_destroy,
		creatable = false,
		get = log_service_get,
		namecall = log_service_namecall,
		methods = []string {
			"Log",
			"Info",
			"Warn",
			"Error",
			"Clear",
			"ClearOutput",
			"GetLogHistory",
		},
		member_security = []classes.Member_Security {
			classes.Property_Read_Security(
				"MessageCount",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Property_Read_Security(
				"HistoryGeneration",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Property_Read_Security(
				"InfoCount",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Property_Read_Security(
				"WarningCount",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Property_Read_Security(
				"ErrorCount",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Property_Read_Security(
				"MessageOut",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"MessageOut",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"Clear",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"ClearOutput",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
			classes.Method_Security(
				"GetLogHistory",
				vm.SecurityRequirementFromValue(PROJECT_INTERNALS_CAPABILITY),
			),
		},
		events = []string{"MessageOut"},
	)
}
