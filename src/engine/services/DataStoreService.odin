#+build !js
// wire:service

package services


import "core:bytes"
import "core:encoding/base64"
import "core:encoding/endian"
import "core:encoding/json"
import "core:fmt"
import "core:math"
import "core:net"
import "core:os"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:time"

import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import rocksdb "../rocksdb"
import target "../target"
import http "../util/odin-http"
import http_client "../util/odin-http/client"
import vm "../vm"

DATASTORE_DEFAULT_SCOPE :: "global"
DATASTORE_GLOBAL_NAME :: "global"
DATASTORE_REQUEST_BUDGET :: 60
DATASTORE_MAX_PAGE_SIZE :: 100
DATASTORE_DEFAULT_PATH :: "./kinemium_datastore"
DATASTORE_TAG :: 51
DATASTORE_KEY_INFO_TAG :: 52
DATASTORE_PAGES_TAG :: 53

DataStore_Backend_Kind :: enum {
	RocksDB,
	Http,
}

DataStore_Backend_Op :: enum {
	Get,
	GetVersion,
	Write,
	Delete,
	ListVersions,
	DeleteVersion,
	ListSorted,
	Clear,
}

DATASTORE_BACKEND_OP_COUNT :: 8

DataStore_Backend_Schematic :: struct {
	base_url:         string,
	headers_ref:      i32,
	request_ref:      i32,
	encode_key_ref:   i32,
	table_ref:        i32,
	op_refs:          [DATASTORE_BACKEND_OP_COUNT]i32,
	parse_refs:       [DATASTORE_BACKEND_OP_COUNT]i32,
	timeout_seconds:  f64,
	retries:          int,
	not_found_status: int,
}

DataStore_Backend_Params :: struct {
	name:               string,
	scope:              string,
	key:                string,
	version:            i64,
	has_version:        bool,
	record:             ^DataStore_Record,
	old:                ^DataStore_Record,
	include_version:    bool,
	datatypes_registry: ^datatypes.Registry,
	enums_registry:     ^enums.Registry,
}

DataStoreService :: struct {
	using service:    Service,
	db:               ^rocksdb.rocksdb_t,
	path:             string,
	mutex:            sync.Mutex,
	limit_reached:    bool,
	backend_kind:     DataStore_Backend_Kind,
	backend_resolved: bool,
	schematic:        DataStore_Backend_Schematic,
}

DataStore_Handle :: struct {
	service:            ^DataStoreService,
	name:               string,
	scope:              string,
	ordered:            bool,
	datatypes_registry: ^datatypes.Registry,
	enums_registry:     ^enums.Registry,
}

DataStore_Key_Info :: struct {
	version:      i64,
	created_time: f64,
	updated_time: f64,
	metadata:     string,
	user_ids:     string,
}

DataStore_Record :: struct {
	key:          string,
	value:        string,
	version:      i64,
	created_time: f64,
	updated_time: f64,
	metadata:     string,
	user_ids:     string,
	sort_value:   f64,
	has_sort:     bool,
}

DataStore_Page_Entry :: struct {
	key:          string,
	value:        string,
	version:      i64,
	created_time: f64,
	updated_time: f64,
	metadata:     string,
	user_ids:     string,
	sort_value:   f64,
}

DataStore_Pages :: struct {
	entries:            []DataStore_Page_Entry,
	page_size:          int,
	page:               int,
	datatypes_registry: ^datatypes.Registry,
	enums_registry:     ^enums.Registry,
}

data_store_binding := vm.Userdata_Binding {
	name     = "DataStore",
	tag      = DATASTORE_TAG,
	get      = data_store_get,
	namecall = data_store_namecall,
	string   = data_store_string,
	destroy  = data_store_destroy,
}

data_store_key_info_binding := vm.Userdata_Binding {
	name     = "DataStoreKeyInfo",
	tag      = DATASTORE_KEY_INFO_TAG,
	get      = data_store_key_info_get,
	namecall = data_store_key_info_namecall,
	string   = data_store_key_info_string,
	destroy  = data_store_key_info_destroy,
}

data_store_pages_binding := vm.Userdata_Binding {
	name     = "DataStorePages",
	tag      = DATASTORE_PAGES_TAG,
	get      = data_store_pages_get,
	namecall = data_store_pages_namecall,
	string   = data_store_pages_string,
	destroy  = data_store_pages_destroy,
}

DataStoreService_Class := classes.Class_Info {
	name   = "DataStoreService",
	parent = &Service_Class,
}

data_store_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(DataStoreService)
	service.service = Service_Init(&DataStoreService_Class, "DataStoreService", data_model)
	data_store_schematic_init(&service.schematic)
	return &service.object
}

data_store_schematic_init :: proc(schematic: ^DataStore_Backend_Schematic) {
	schematic.headers_ref = -1
	schematic.request_ref = -1
	schematic.encode_key_ref = -1
	schematic.table_ref = -1
	for &op_ref in schematic.op_refs {op_ref = -1}
	for &parse_ref in schematic.parse_refs {parse_ref = -1}
	schematic.timeout_seconds = 0
	schematic.retries = 0
	schematic.not_found_status = 404
}

data_store_mode_allowed :: proc(service: ^DataStoreService) -> bool {
	if service == nil || service.destroyed {
		return false
	}
	mode := target.current_mode
	if service.data_model != nil && service.data_model.registry != nil {
		mode = service.data_model.registry.mode
	}
	switch mode {
	case .Client, .Editor:
		return false
	case .Server, .Standalone, .Singleplayer:
		return true
	}
	return false
}

data_store_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^DataStoreService)object
	switch key {
	case "LimitReached":
		vm.PushBoolean(L, service.limit_reached)
		return true
	case "Backend":
		vm.PushString(L, service.backend_kind == .Http ? "http" : "rocksdb")
		return true
	case "GetDataStore",
	     "GetGlobalDataStore",
	     "GetOrderedDataStore",
	     "CreateDataStore",
	     "CreateGlobalDataStore",
	     "CreateOrderedDataStore",
	     "RemoveDataStore",
	     "GetRequestBudgetForRequestType":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

data_store_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^DataStoreService)object
	is_data_store_method :=
		method == "GetDataStore" ||
		method == "CreateDataStore" ||
		method == "GetGlobalDataStore" ||
		method == "CreateGlobalDataStore" ||
		method == "GetOrderedDataStore" ||
		method == "CreateOrderedDataStore" ||
		method == "RemoveDataStore" ||
		method == "GetRequestBudgetForRequestType" ||
		method == "SetBackend" ||
		method == "GetBackend"
	if is_data_store_method && !data_store_mode_allowed(service) {
		return data_store_raise(
			L,
			"DataStoreService: DataStores are only available to the server runtime",
		)
	}
	switch method {
	case "GetDataStore", "CreateDataStore":
		name := vm.ArgString(L, 2)
		scope := vm.ArgOptionalString(L, 3, DATASTORE_DEFAULT_SCOPE)
		if name == "" {
			return data_store_raise(L, "DataStoreService:GetDataStore requires a name")
		}
		data_store_push(L, service, name, scope, false, datatype_registry, enum_registry)
		return 1, true

	case "GetGlobalDataStore", "CreateGlobalDataStore":
		data_store_push(
			L,
			service,
			DATASTORE_GLOBAL_NAME,
			DATASTORE_DEFAULT_SCOPE,
			false,
			datatype_registry,
			enum_registry,
		)
		return 1, true

	case "GetOrderedDataStore", "CreateOrderedDataStore":
		name := vm.ArgString(L, 2)
		scope := vm.ArgOptionalString(L, 3, DATASTORE_DEFAULT_SCOPE)
		if name == "" {
			return data_store_raise(L, "DataStoreService:GetOrderedDataStore requires a name")
		}
		data_store_push(L, service, name, scope, true, datatype_registry, enum_registry)
		return 1, true

	case "RemoveDataStore":
		name := vm.ArgString(L, 2)
		scope := vm.ArgOptionalString(L, 3, DATASTORE_DEFAULT_SCOPE)
		if name == "" {
			return data_store_raise(L, "DataStoreService:RemoveDataStore requires a name")
		}
		if err := data_store_remove_all(service, L, name, scope); err != "" {
			return data_store_raise_owned(L, err)
		}
		return 0, true

	case "GetRequestBudgetForRequestType":
		vm.PushNumber(L, DATASTORE_REQUEST_BUDGET)
		return 1, true

	case "SetBackend":
		kind_name := vm.ArgString(L, 2)
		if strings.equal_fold(kind_name, "rocksdb") {
			data_store_backend_set_rocksdb(L, service)
			return 0, true
		}
		if !strings.equal_fold(kind_name, "http") {
			return data_store_raise(
				L,
				"DataStoreService:SetBackend expects \"rocksdb\" or \"http\"",
			)
		}
		has_schematic := service.schematic.table_ref >= 0 || service.schematic.base_url != ""
		if vm.StackTop(L) >= 3 && vm.IsTable(L, 3) {
			if err := data_store_backend_configure_http(L, service, 3); err != "" {
				return data_store_raise_owned(L, err)
			}
		} else if !has_schematic {
			return data_store_raise(
				L,
				"DataStoreService:SetBackend(\"http\", schematic) requires a schematic table",
			)
		}
		service.backend_kind = .Http
		service.backend_resolved = true
		return 0, true

	case "GetBackend":
		vm.PushString(L, service.backend_kind == .Http ? "http" : "rocksdb")
		return 1, true
	}
	return 0, false
}

data_store_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^DataStoreService)object
	if service.db != nil {
		rocksdb.rocksdb_close(service.db)
		service.db = nil
	}
	if !vm.Is_Closing() &&
	   service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil &&
	   service.data_model.registry.vm_state.L != nil {
		data_store_schematic_release(service.data_model.registry.vm_state.L, &service.schematic)
	}
	delete(service.path)
	classes.Object_Destroy(object)
	free(service)
}

Register_DataStoreService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&DataStoreService_Class,
		data_store_service_construct,
		data_store_service_destroy,
		creatable = false,
		get = data_store_service_get,
		namecall = data_store_service_namecall,
		properties = []string{"Backend"},
		methods = []string {
			"GetDataStore",
			"GetGlobalDataStore",
			"GetOrderedDataStore",
			"GetRequestBudgetForRequestType",
			"SetBackend",
			"GetBackend",
		},
	)
}

data_store_raise :: proc(L: ^vm.State, message: string) -> (i32, bool) {
	return vm.RaiseError(L, message), true
}

data_store_raise_owned :: proc(L: ^vm.State, message: string) -> (i32, bool) {
	result := vm.RaiseError(L, message)
	delete(message)
	return result, true
}

data_store_push :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	name: string,
	scope: string,
	ordered: bool,
	datatypes_registry: ^datatypes.Registry,
	enums_registry: ^enums.Registry,
) {
	handle := new(DataStore_Handle)
	handle^ = DataStore_Handle {
		service            = service,
		name               = strings.clone(name),
		scope              = strings.clone(scope),
		ordered            = ordered,
		datatypes_registry = datatypes_registry,
		enums_registry     = enums_registry,
	}
	vm.PushUserdata(&vm.VM{L = L}, handle, &data_store_binding)
}

data_store_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	handle := cast(^DataStore_Handle)value
	switch key {
	case "Name":
		vm.PushString(L, handle.name)
		return true
	case "Scope":
		vm.PushString(L, handle.scope)
		return true
	case "GetAsync",
	     "SetAsync",
	     "UpdateAsync",
	     "RemoveAsync",
	     "IncrementAsync",
	     "GetVersionAsync",
	     "ListVersionsAsync",
	     "RemoveVersionAsync",
	     "GetSortedAsync":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

data_store_namecall :: proc(L: ^vm.State, value, ctx: rawptr, method: string) -> (i32, bool) {
	handle := cast(^DataStore_Handle)value

	switch method {
	case "GetAsync":
		return data_store_get_async(L, handle, vm.ArgString(L, 2))
	case "SetAsync":
		return data_store_set_async(L, handle, vm.ArgString(L, 2))
	case "UpdateAsync":
		return data_store_update_async(L, handle, vm.ArgString(L, 2))
	case "RemoveAsync":
		return data_store_remove_async(L, handle, vm.ArgString(L, 2))
	case "IncrementAsync":
		return data_store_increment_async(L, handle, vm.ArgString(L, 2))
	case "GetVersionAsync":
		return data_store_get_version_async(L, handle, vm.ArgString(L, 2))
	case "ListVersionsAsync":
		return data_store_list_versions_async(L, handle, vm.ArgString(L, 2))
	case "RemoveVersionAsync":
		return data_store_remove_version_async(L, handle, vm.ArgString(L, 2))
	case "GetSortedAsync":
		return data_store_get_sorted_async(L, handle)
	}
	return data_store_raise(L, "DataStore: unknown method")
}

data_store_string :: proc(value, ctx: rawptr) -> string {
	handle := cast(^DataStore_Handle)value
	return fmt.tprintf("DataStore(%s)", handle.name)
}

data_store_destroy :: proc(value, ctx: rawptr) {
	handle := cast(^DataStore_Handle)value
	delete(handle.name)
	delete(handle.scope)
	free(handle)
}

data_store_key_info_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	info := cast(^DataStore_Key_Info)value
	switch key {
	case "Version":
		vm.PushString(L, fmt.tprintf("%d", info.version))
		return true
	case "CreatedTime":
		vm.PushNumber(L, info.created_time)
		return true
	case "UpdatedTime":
		vm.PushNumber(L, info.updated_time)
		return true
	case "GetMetadata", "GetUserIds":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

data_store_key_info_namecall :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	method: string,
) -> (
	i32,
	bool,
) {
	info := cast(^DataStore_Key_Info)value
	switch method {
	case "GetMetadata":
		data_store_push_json_text(L, info.metadata)
		return 1, true
	case "GetUserIds":
		data_store_push_json_text(L, info.user_ids)
		return 1, true
	}
	return data_store_raise(L, "DataStoreKeyInfo: unknown method")
}

data_store_key_info_string :: proc(value, ctx: rawptr) -> string {
	return "DataStoreKeyInfo"
}

data_store_key_info_destroy :: proc(value, ctx: rawptr) {
	info := cast(^DataStore_Key_Info)value
	delete(info.metadata)
	delete(info.user_ids)
	free(info)
}

data_store_pages_get :: proc(L: ^vm.State, value, ctx: rawptr, key: string) -> bool {
	switch key {
	case "GetCurrentPage", "AdvanceToNextPageAsync":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

data_store_pages_namecall :: proc(
	L: ^vm.State,
	value, ctx: rawptr,
	method: string,
) -> (
	i32,
	bool,
) {
	pages := cast(^DataStore_Pages)value
	switch method {
	case "GetCurrentPage":
		data_store_pages_push_current(L, pages)
		return 1, true
	case "AdvanceToNextPageAsync":
		pages.page += 1
		return 0, true
	}
	return data_store_raise(L, "DataStorePages: unknown method")
}

data_store_pages_string :: proc(value, ctx: rawptr) -> string {
	return "DataStorePages"
}

data_store_pages_destroy :: proc(value, ctx: rawptr) {
	pages := cast(^DataStore_Pages)value
	for entry in pages.entries {
		delete(entry.key)
		delete(entry.value)
		delete(entry.metadata)
		delete(entry.user_ids)
	}
	delete(pages.entries)
	free(pages)
}

data_store_pages_push_current :: proc(L: ^vm.State, pages: ^DataStore_Pages) {
	start := pages.page * pages.page_size
	if start < 0 {
		start = 0
	}
	end := start + pages.page_size
	if end > len(pages.entries) {
		end = len(pages.entries)
	}
	if start > end {
		start = end
	}

	vm.NewTable(L, 0, 0)
	for entry, index in pages.entries[start:end] {
		vm.NewTable(L, 0, 3)
		vm.PushString(L, entry.key)
		vm.SetField(L, -2, "key")
		data_store_push_value_text(L, pages.datatypes_registry, pages.enums_registry, entry.value)
		vm.SetField(L, -2, "value")
		data_store_push_key_info(
			L,
			entry.version,
			entry.created_time,
			entry.updated_time,
			entry.metadata,
			entry.user_ids,
		)
		vm.SetField(L, -2, "keyInfo")
		vm.SetArrayValue(L, -2, index + 1)
	}
}

DATASTORE_MAX_VALUE_DEPTH :: 20
DATASTORE_TYPE_KEY :: "__kinemium_type"

data_store_json_put :: proc(object: ^json.Object, key: string, value: json.Value) {
	object^[strings.clone(key)] = value
}

data_store_json_put_number :: proc(object: ^json.Object, key: string, value: f64) {
	data_store_json_put(object, key, json.Float(value))
}

data_store_json_put_integer :: proc(object: ^json.Object, key: string, value: i64) {
	data_store_json_put(object, key, json.Integer(value))
}

data_store_json_put_boolean :: proc(object: ^json.Object, key: string, value: bool) {
	data_store_json_put(object, key, json.Boolean(value))
}

data_store_json_put_string :: proc(object: ^json.Object, key: string, value: string) {
	data_store_json_put(object, key, json.String(strings.clone(value)))
}

data_store_json_typed_object :: proc(type_name: string) -> ^json.Object {
	object := new(json.Object, context.temp_allocator)
	object^ = make(json.Object)
	data_store_json_put_string(object, DATASTORE_TYPE_KEY, type_name)
	return object
}

data_store_json_put_vector2 :: proc(object: ^json.Object, key: string, x, y: f32) {
	nested := make(json.Object)
	data_store_json_put_number(&nested, "X", f64(x))
	data_store_json_put_number(&nested, "Y", f64(y))
	data_store_json_put(object, key, nested)
}

data_store_json_put_vector3 :: proc(object: ^json.Object, key: string, x, y, z: f32) {
	nested := make(json.Object)
	data_store_json_put_number(&nested, "X", f64(x))
	data_store_json_put_number(&nested, "Y", f64(y))
	data_store_json_put_number(&nested, "Z", f64(z))
	data_store_json_put(object, key, nested)
}

data_store_json_put_color3 :: proc(object: ^json.Object, key: string, color: datatypes.Color3) {
	nested := make(json.Object)
	data_store_json_put_number(&nested, "R", f64(color.R))
	data_store_json_put_number(&nested, "G", f64(color.G))
	data_store_json_put_number(&nested, "B", f64(color.B))
	data_store_json_put(object, key, nested)
}

data_store_lua_to_json :: proc(
	L: ^vm.State,
	index: int,
	depth: int,
) -> (
	value: json.Value,
	err: string,
) {
	if depth > DATASTORE_MAX_VALUE_DEPTH {
		return nil, "DataStore value is nested too deeply (is there a cycle?)"
	}

	#partial switch vm.TypeOf(L, index) {
	case .Nil:
		return json.Null(nil), ""

	case .Boolean:
		return json.Boolean(vm.ArgBoolean(L, index)), ""

	case .Integer:
		return json.Integer(vm.ArgInteger(L, index)), ""

	case .Number:
		number, _ := vm.ToNumber(L, index)
		if number != number || math.is_inf(number) {
			return nil, "DataStore values cannot contain NaN or infinity"
		}
		return json.Float(number), ""

	case .String:
		text, _ := vm.ToString(L, index)
		return json.String(strings.clone(text)), ""

	case .Vector:
		x, y, z := vm.ArgVector3(L, index)
		object := data_store_json_typed_object("Vector3")
		data_store_json_put_number(object, "X", f64(x))
		data_store_json_put_number(object, "Y", f64(y))
		data_store_json_put_number(object, "Z", f64(z))
		return object^, ""

	case .Table:
		return data_store_lua_table_to_json(L, index, depth)

	case .Userdata:
		return data_store_lua_userdata_to_json(L, index)
	}

	return nil, fmt.aprintf("cannot store a %s value in a DataStore", vm.TypeName(L, index))
}

data_store_lua_table_to_json :: proc(
	L: ^vm.State,
	index: int,
	depth: int,
) -> (
	value: json.Value,
	err: string,
) {
	count := 0

	vm.PushNil(L)

	for vm.Next(L, index) {
		count += 1

		vm.Pop(L)
	}

	length := vm.RawLen(L, index)

	if count > 0 && count == length {
		array := make(json.Array, 0, length)

		for position in 1 ..= length {
			vm.RawGetIndex(L, index, position)

			item, item_err := data_store_lua_to_json(L, vm.StackTop(L), depth + 1)

			vm.Pop(L)

			if item_err != "" {
				return nil, item_err
			}

			append(&array, item)
		}

		return array, ""
	}

	object := make(json.Object)

	vm.PushNil(L)

	for vm.Next(L, index) {
		value_index := vm.StackTop(L)
		key_index := value_index - 1

		key: string

		#partial switch vm.TypeOf(L, key_index) {
		case .Integer:
			key = fmt.tprintf("%d", vm.ArgInteger(L, key_index))

		case .Number:
			number, _ := vm.ToNumber(L, key_index)

			if number == math.floor(number) && abs(number) < 1e15 {
				key = fmt.tprintf("%d", i64(number))
			} else {
				key = fmt.tprintf("%v", number)
			}

		case .String:
			raw_key, _ := vm.ToString(L, key_index)
			key = strings.clone(raw_key)

		case:
			return nil, "DataStore table keys must be strings or numbers"
		}

		item, item_err := data_store_lua_to_json(L, value_index, depth + 1)

		if item_err != "" {
			return nil, item_err
		}

		object[key] = item

		vm.Pop(L)
	}

	return object, ""
}

data_store_lua_userdata_to_json :: proc(
	L: ^vm.State,
	index: int,
) -> (
	value: json.Value,
	err: string,
) {
	binding := vm.UserdataBindingOf(L, index)
	if binding == nil {
		return nil, "cannot store a userdata with no registered binding in a DataStore"
	}

	ptr := vm.UserdataValue(L, index)
	if ptr == nil {
		return nil, fmt.aprintf("cannot store a %s value in a DataStore", binding.name)
	}

	switch binding.name {
	case "Axes":
		value := cast(^datatypes.Axes)ptr
		object := data_store_json_typed_object("Axes")
		data_store_json_put_boolean(object, "X", value.X)
		data_store_json_put_boolean(object, "Y", value.Y)
		data_store_json_put_boolean(object, "Z", value.Z)
		return object^, ""

	case "BrickColor":
		value := cast(^datatypes.BrickColor)ptr
		object := data_store_json_typed_object("BrickColor")
		data_store_json_put_integer(object, "Number", i64(value.number))
		data_store_json_put_string(object, "Name", value.name)
		data_store_json_put_color3(object, "Color", value.color)
		return object^, ""

	case "CFrame":
		value := cast(^datatypes.CFrame)ptr
		object := data_store_json_typed_object("CFrame")
		data_store_json_put_number(object, "X", f64(value.x))
		data_store_json_put_number(object, "Y", f64(value.y))
		data_store_json_put_number(object, "Z", f64(value.z))
		data_store_json_put_number(object, "R00", f64(value.r00))
		data_store_json_put_number(object, "R01", f64(value.r01))
		data_store_json_put_number(object, "R02", f64(value.r02))
		data_store_json_put_number(object, "R10", f64(value.r10))
		data_store_json_put_number(object, "R11", f64(value.r11))
		data_store_json_put_number(object, "R12", f64(value.r12))
		data_store_json_put_number(object, "R20", f64(value.r20))
		data_store_json_put_number(object, "R21", f64(value.r21))
		data_store_json_put_number(object, "R22", f64(value.r22))
		return object^, ""

	case "Color3":
		value := cast(^datatypes.Color3)ptr
		object := data_store_json_typed_object("Color3")
		data_store_json_put_number(object, "R", f64(value.R))
		data_store_json_put_number(object, "G", f64(value.G))
		data_store_json_put_number(object, "B", f64(value.B))
		return object^, ""

	case "ColorSequence":
		value := cast(^datatypes.ColorSequence)ptr
		object := data_store_json_typed_object("ColorSequence")
		keypoints := make(json.Array, 0, len(value.Keypoints))
		for keypoint in value.Keypoints {
			item := make(json.Object)
			data_store_json_put_number(&item, "Time", f64(keypoint.Time))
			data_store_json_put_color3(&item, "Value", keypoint.Value)
			append(&keypoints, item)
		}
		data_store_json_put(object, "Keypoints", keypoints)
		return object^, ""

	case "Content":
		value := cast(^datatypes.Content)ptr
		object := data_store_json_typed_object("Content")
		data_store_json_put_string(object, "URI", value.uri)
		data_store_json_put_integer(object, "ObjectId", i64(value.object_id))
		data_store_json_put_integer(object, "ObjectKind", i64(value.object_kind))
		return object^, ""

	case "DateTime":
		value := cast(^datatypes.DateTime)ptr
		object := data_store_json_typed_object("DateTime")
		data_store_json_put_number(object, "UnixTimestampMillis", value.UnixTimestampMillis)
		return object^, ""

	case "Faces":
		value := cast(^datatypes.Faces)ptr
		object := data_store_json_typed_object("Faces")
		data_store_json_put_boolean(object, "Top", value.Top)
		data_store_json_put_boolean(object, "Bottom", value.Bottom)
		data_store_json_put_boolean(object, "Left", value.Left)
		data_store_json_put_boolean(object, "Right", value.Right)
		data_store_json_put_boolean(object, "Front", value.Front)
		data_store_json_put_boolean(object, "Back", value.Back)
		return object^, ""

	case "Font":
		value := cast(^datatypes.Font)ptr
		object := data_store_json_typed_object("Font")
		data_store_json_put_string(object, "Family", value.Family)
		data_store_json_put_integer(object, "Weight", i64(value.Weight))
		data_store_json_put_integer(object, "Style", i64(value.Style))
		if len(value.Data) > 0 {
			encoded := base64.encode(value.Data, allocator = context.temp_allocator)
			data_store_json_put_string(object, "Data", encoded)
		}
		return object^, ""

	case "NumberRange":
		value := cast(^datatypes.NumberRange)ptr
		object := data_store_json_typed_object("NumberRange")
		data_store_json_put_number(object, "Min", f64(value.Min))
		data_store_json_put_number(object, "Max", f64(value.Max))
		return object^, ""

	case "NumberSequence":
		value := cast(^datatypes.NumberSequence)ptr
		object := data_store_json_typed_object("NumberSequence")
		keypoints := make(json.Array, 0, len(value.Keypoints))
		for keypoint in value.Keypoints {
			item := make(json.Object)
			data_store_json_put_number(&item, "Time", f64(keypoint.Time))
			data_store_json_put_number(&item, "Value", f64(keypoint.Value))
			data_store_json_put_number(&item, "Envelope", f64(keypoint.Envelope))
			append(&keypoints, item)
		}
		data_store_json_put(object, "Keypoints", keypoints)
		return object^, ""

	case "Spline":
		value := cast(^datatypes.Spline)ptr
		object := data_store_json_typed_object("Spline")
		points := make(json.Array, 0, len(value.Points))
		for point in value.Points {
			item := make(json.Object)
			data_store_json_put_number(&item, "X", point.x)
			data_store_json_put_number(&item, "Y", point.y)
			data_store_json_put_number(&item, "Z", point.z)
			append(&points, item)
		}
		data_store_json_put(object, "Points", points)
		data_store_json_put(object, "Closed", json.Boolean(value.Closed))
		data_store_json_put(object, "Linear", json.Boolean(value.Linear))
		return object^, ""

	case "PathWaypoint":
		value := cast(^datatypes.PathWaypoint)ptr
		object := data_store_json_typed_object("PathWaypoint")
		data_store_json_put_vector3(
			object,
			"Position",
			f32(value.Position.x),
			f32(value.Position.y),
			f32(value.Position.z),
		)
		data_store_json_put_integer(object, "Action", i64(value.Action))
		data_store_json_put_string(object, "Label", value.Label)
		return object^, ""

	case "PhysicalProperties":
		value := cast(^datatypes.PhysicalProperties)ptr
		object := data_store_json_typed_object("PhysicalProperties")
		data_store_json_put_number(object, "Density", f64(value.Density))
		data_store_json_put_number(object, "Friction", f64(value.Friction))
		data_store_json_put_number(object, "Elasticity", f64(value.Elasticity))
		data_store_json_put_number(object, "FrictionWeight", f64(value.FrictionWeight))
		data_store_json_put_number(object, "ElasticityWeight", f64(value.ElasticityWeight))
		return object^, ""

	case "Quaternion":
		value := cast(^datatypes.Quaternion)ptr
		object := data_store_json_typed_object("Quaternion")
		data_store_json_put_number(object, "X", f64(value.X))
		data_store_json_put_number(object, "Y", f64(value.Y))
		data_store_json_put_number(object, "Z", f64(value.Z))
		data_store_json_put_number(object, "W", f64(value.W))
		return object^, ""

	case "Ray":
		value := cast(^datatypes.Ray)ptr
		object := data_store_json_typed_object("Ray")
		data_store_json_put_vector3(
			object,
			"Origin",
			f32(value.Origin.x),
			f32(value.Origin.y),
			f32(value.Origin.z),
		)
		data_store_json_put_vector3(
			object,
			"Direction",
			f32(value.Direction.x),
			f32(value.Direction.y),
			f32(value.Direction.z),
		)
		return object^, ""

	case "Rect":
		value := cast(^datatypes.Rect)ptr
		object := data_store_json_typed_object("Rect")
		data_store_json_put_vector2(object, "Min", value.Min.X, value.Min.Y)
		data_store_json_put_vector2(object, "Max", value.Max.X, value.Max.Y)
		return object^, ""

	case "Region3":
		value := cast(^datatypes.Region3)ptr
		object := data_store_json_typed_object("Region3")
		data_store_json_put_vector3(
			object,
			"Min",
			f32(value.Min.x),
			f32(value.Min.y),
			f32(value.Min.z),
		)
		data_store_json_put_vector3(
			object,
			"Max",
			f32(value.Max.x),
			f32(value.Max.y),
			f32(value.Max.z),
		)
		return object^, ""

	case "Region3int16":
		value := cast(^datatypes.Region3int16)ptr
		object := data_store_json_typed_object("Region3int16")
		data_store_json_put_vector3(
			object,
			"Min",
			f32(value.Min.X),
			f32(value.Min.Y),
			f32(value.Min.Z),
		)
		data_store_json_put_vector3(
			object,
			"Max",
			f32(value.Max.X),
			f32(value.Max.Y),
			f32(value.Max.Z),
		)
		return object^, ""

	case "SecurityCapabilities":
		value := cast(^datatypes.SecurityCapabilities)ptr
		object := data_store_json_typed_object("SecurityCapabilities")
		data_store_json_put_integer(object, "BitsLow", i64(value.bits_low))
		data_store_json_put_integer(object, "BitsHigh", i64(value.bits_high))
		return object^, ""

	case "TweenInfo":
		value := cast(^datatypes.TweenInfo)ptr
		object := data_store_json_typed_object("TweenInfo")
		data_store_json_put_number(object, "Time", f64(value.Time))
		data_store_json_put_integer(object, "EasingStyle", i64(value.EasingStyle))
		data_store_json_put_integer(object, "EasingDirection", i64(value.EasingDirection))
		data_store_json_put_integer(object, "RepeatCount", i64(value.RepeatCount))
		data_store_json_put_boolean(object, "Reverses", value.Reverses)
		data_store_json_put_number(object, "DelayTime", f64(value.DelayTime))
		return object^, ""

	case "UDim":
		value := cast(^datatypes.UDim)ptr
		object := data_store_json_typed_object("UDim")
		data_store_json_put_number(object, "Scale", f64(value.Scale))
		data_store_json_put_number(object, "Offset", f64(value.Offset))
		return object^, ""

	case "UDim2":
		value := cast(^datatypes.UDim2)ptr
		object := data_store_json_typed_object("UDim2")
		data_store_json_put_number(object, "XScale", f64(value.X_Scale))
		data_store_json_put_number(object, "XOffset", f64(value.X_Offset))
		data_store_json_put_number(object, "YScale", f64(value.Y_Scale))
		data_store_json_put_number(object, "YOffset", f64(value.Y_Offset))
		return object^, ""

	case "UniqueId":
		value := cast(^datatypes.UniqueId)ptr
		object := data_store_json_typed_object("UniqueId")
		data_store_json_put_integer(object, "Random", value.Random)
		data_store_json_put_integer(object, "Time", i64(value.Time))
		data_store_json_put_integer(object, "Index", i64(value.Index))
		return object^, ""

	case "Vector2":
		value := cast(^datatypes.Vector2)ptr
		object := data_store_json_typed_object("Vector2")
		data_store_json_put_number(object, "X", f64(value.X))
		data_store_json_put_number(object, "Y", f64(value.Y))
		return object^, ""

	case "Vector2int16":
		value := cast(^datatypes.Vector2int16)ptr
		object := data_store_json_typed_object("Vector2int16")
		data_store_json_put_integer(object, "X", i64(value.X))
		data_store_json_put_integer(object, "Y", i64(value.Y))
		return object^, ""

	case "Vector3":
		value := cast(^datatypes.Vector3)ptr
		object := data_store_json_typed_object("Vector3")
		data_store_json_put_number(object, "X", f64(value.x))
		data_store_json_put_number(object, "Y", f64(value.y))
		data_store_json_put_number(object, "Z", f64(value.z))
		return object^, ""

	case "Vector3int16":
		value := cast(^datatypes.Vector3int16)ptr
		object := data_store_json_typed_object("Vector3int16")
		data_store_json_put_integer(object, "X", i64(value.X))
		data_store_json_put_integer(object, "Y", i64(value.Y))
		data_store_json_put_integer(object, "Z", i64(value.Z))
		return object^, ""

	case "EnumItem":
		item := cast(^enums.Enum_Item)ptr
		if item == nil || item.enum_type == nil {
			return nil, "cannot store an EnumItem with no Enum behind it"
		}
		object := data_store_json_typed_object("EnumItem")
		data_store_json_put_string(object, "Enum", item.enum_type.name)
		data_store_json_put_string(object, "Name", item.name)
		data_store_json_put_integer(object, "Value", item.value)
		return object^, ""
	}

	return nil, fmt.aprintf("cannot store a %s value in a DataStore", binding.name)
}

data_store_json_number :: proc(object: json.Object, key: string) -> f64 {
	value, ok := object[key]
	if !ok {
		return 0
	}
	#partial switch number in value {
	case json.Integer:
		return f64(number)
	case json.Float:
		return f64(number)
	}
	return 0
}

data_store_json_integer :: proc(object: json.Object, key: string) -> i64 {
	value, ok := object[key]
	if !ok {
		return 0
	}
	#partial switch number in value {
	case json.Integer:
		return i64(number)
	case json.Float:
		return i64(number)
	}
	return 0
}

data_store_json_boolean :: proc(object: json.Object, key: string) -> bool {
	value, ok := object[key]
	if !ok {
		return false
	}
	#partial switch boolean in value {
	case json.Boolean:
		return bool(boolean)
	}
	return false
}

data_store_json_string :: proc(object: json.Object, key: string) -> string {
	value, ok := object[key]
	if !ok {
		return ""
	}
	#partial switch text in value {
	case json.String:
		return string(text)
	}
	return ""
}

data_store_json_type_name :: proc(object: json.Object) -> (string, bool) {
	value, ok := object[DATASTORE_TYPE_KEY]
	if !ok {
		return "", false
	}
	#partial switch text in value {
	case json.String:
		return string(text), true
	}
	return "", false
}

data_store_json_vector2 :: proc(object: json.Object, key: string) -> datatypes.Vector2 {
	value, ok := object[key]
	if !ok {
		return {}
	}
	#partial switch nested in value {
	case json.Object:
		return {
			X = f32(data_store_json_number(nested, "X")),
			Y = f32(data_store_json_number(nested, "Y")),
		}
	}
	return {}
}

data_store_json_vector3 :: proc(object: json.Object, key: string) -> datatypes.Vector3 {
	value, ok := object[key]
	if !ok {
		return {}
	}
	#partial switch nested in value {
	case json.Object:
		return {
			x = data_store_json_number(nested, "X"),
			y = data_store_json_number(nested, "Y"),
			z = data_store_json_number(nested, "Z"),
		}
	}
	return {}
}

data_store_json_color3 :: proc(object: json.Object, key: string) -> datatypes.Color3 {
	value, ok := object[key]
	if !ok {
		return {}
	}
	#partial switch nested in value {
	case json.Object:
		return {
			R = f32(data_store_json_number(nested, "R")),
			G = f32(data_store_json_number(nested, "G")),
			B = f32(data_store_json_number(nested, "B")),
		}
	}
	return {}
}

data_store_push_datatype :: proc(
	L: ^vm.State,
	datatypes_registry: ^datatypes.Registry,
	enums_registry: ^enums.Registry,
	type_name: string,
	object: json.Object,
) -> bool {
	if type_name == "Vector3" {
		vm.PushVector3(
			L,
			data_store_json_number(object, "X"),
			data_store_json_number(object, "Y"),
			data_store_json_number(object, "Z"),
		)
		return true
	}

	if type_name == "EnumItem" {
		if enums_registry == nil {
			vm.PushNil(L)
			return true
		}
		enums.Push_Item_By_Value(
			L,
			enums_registry,
			data_store_json_string(object, "Enum"),
			data_store_json_integer(object, "Value"),
		)
		return true
	}

	if datatypes_registry == nil {
		vm.PushNil(L)
		return true
	}

	switch type_name {
	case "Axes":
		datatypes.Push_Axes(
			L,
			datatypes_registry,
			{
				X = data_store_json_boolean(object, "X"),
				Y = data_store_json_boolean(object, "Y"),
				Z = data_store_json_boolean(object, "Z"),
			},
		)

	case "BrickColor":
		datatypes.Push_BrickColor(
			L,
			datatypes_registry,
			datatypes.BrickColor_From_Number(i32(data_store_json_integer(object, "Number"))),
		)

	case "CFrame":
		datatypes.Push_CFrame(
			L,
			datatypes_registry,
			datatypes.CFrame_New_Matrix(
				data_store_json_number(object, "X"),
				data_store_json_number(object, "Y"),
				data_store_json_number(object, "Z"),
				data_store_json_number(object, "R00"),
				data_store_json_number(object, "R01"),
				data_store_json_number(object, "R02"),
				data_store_json_number(object, "R10"),
				data_store_json_number(object, "R11"),
				data_store_json_number(object, "R12"),
				data_store_json_number(object, "R20"),
				data_store_json_number(object, "R21"),
				data_store_json_number(object, "R22"),
			),
		)

	case "Color3":
		datatypes.Push_Color3(
			L,
			datatypes_registry,
			{
				R = f32(data_store_json_number(object, "R")),
				G = f32(data_store_json_number(object, "G")),
				B = f32(data_store_json_number(object, "B")),
			},
		)

	case "ColorSequence":
		keypoints := make([dynamic]datatypes.ColorSequenceKeypoint, 0)
		if value, ok := object["Keypoints"]; ok {
			#partial switch array in value {
			case json.Array:
				for item in array {
					#partial switch keypoint in item {
					case json.Object:
						append(
							&keypoints,
							datatypes.ColorSequenceKeypoint {
								Time = f32(data_store_json_number(keypoint, "Time")),
								Value = data_store_json_color3(keypoint, "Value"),
							},
						)
					}
				}
			}
		}
		datatypes.Push_ColorSequence(
			L,
			datatypes_registry,
			datatypes.ColorSequence{Keypoints = keypoints[:]},
		)

	case "Content":
		uri := data_store_json_string(object, "URI")
		datatypes.Push_Content(
			L,
			datatypes_registry,
			datatypes.Content {
				uri = strings.clone(uri),
				object_id = u32(data_store_json_integer(object, "ObjectId")),
				object_kind = u8(data_store_json_integer(object, "ObjectKind")),
			},
		)

	case "DateTime":
		datatypes.Push_DateTime(
			L,
			datatypes_registry,
			datatypes.DateTime {
				UnixTimestampMillis = data_store_json_number(object, "UnixTimestampMillis"),
			},
		)

	case "Faces":
		datatypes.Push_Faces(
			L,
			datatypes_registry,
			{
				Top = data_store_json_boolean(object, "Top"),
				Bottom = data_store_json_boolean(object, "Bottom"),
				Left = data_store_json_boolean(object, "Left"),
				Right = data_store_json_boolean(object, "Right"),
				Front = data_store_json_boolean(object, "Front"),
				Back = data_store_json_boolean(object, "Back"),
			},
		)

	case "Font":
		font := datatypes.Font {
			Family = data_store_json_string(object, "Family"),
			Weight = enums.FontWeight(data_store_json_integer(object, "Weight")),
			Style  = enums.FontStyle(data_store_json_integer(object, "Style")),
		}
		if data := data_store_json_string(object, "Data"); data != "" {
			decoded, decode_err := base64.decode(data, allocator = context.temp_allocator)
			if decode_err == nil {
				font.Data = decoded
			}
		}
		datatypes.Push_Font(L, datatypes_registry, font)

	case "NumberRange":
		datatypes.Push_NumberRange(
			L,
			datatypes_registry,
			{
				Min = f32(data_store_json_number(object, "Min")),
				Max = f32(data_store_json_number(object, "Max")),
			},
		)

	case "NumberSequence":
		keypoints := make([dynamic]datatypes.NumberSequenceKeypoint, 0)
		if value, ok := object["Keypoints"]; ok {
			#partial switch array in value {
			case json.Array:
				for item in array {
					#partial switch keypoint in item {
					case json.Object:
						append(
							&keypoints,
							datatypes.NumberSequenceKeypoint {
								Time = f32(data_store_json_number(keypoint, "Time")),
								Value = f32(data_store_json_number(keypoint, "Value")),
								Envelope = f32(data_store_json_number(keypoint, "Envelope")),
							},
						)
					}
				}
			}
		}
		datatypes.Push_NumberSequence(
			L,
			datatypes_registry,
			datatypes.NumberSequence{Keypoints = keypoints[:]},
		)

	case "Spline":
		points := make([dynamic]datatypes.Vector3, 0)
		defer delete(points)
		if value, ok := object["Points"]; ok {
			#partial switch array in value {
			case json.Array:
				for item in array {
					#partial switch point in item {
					case json.Object:
						append(
							&points,
							datatypes.Vector3 {
								data_store_json_number(point, "X"),
								data_store_json_number(point, "Y"),
								data_store_json_number(point, "Z"),
							},
						)
					}
				}
			}
		}
		closed, linear := false, false
		if value, ok := object["Closed"].(json.Boolean); ok {closed = bool(value)}
		if value, ok := object["Linear"].(json.Boolean); ok {linear = bool(value)}
		spline, ok := datatypes.Spline_New(points[:], closed, linear)
		if !ok {
			vm.PushNil(L)
		} else {
			datatypes.Push_Spline(L, datatypes_registry, spline)
			datatypes.Spline_Destroy(spline)
		}

	case "PathWaypoint":
		datatypes.Push_PathWaypoint(
			L,
			datatypes_registry,
			{
				Position = data_store_json_vector3(object, "Position"),
				Action = enums.PathWaypointAction(data_store_json_integer(object, "Action")),
				Label = data_store_json_string(object, "Label"),
			},
		)

	case "PhysicalProperties":
		datatypes.Push_PhysicalProperties(
			L,
			datatypes_registry,
			{
				Density = f32(data_store_json_number(object, "Density")),
				Friction = f32(data_store_json_number(object, "Friction")),
				Elasticity = f32(data_store_json_number(object, "Elasticity")),
				FrictionWeight = f32(data_store_json_number(object, "FrictionWeight")),
				ElasticityWeight = f32(data_store_json_number(object, "ElasticityWeight")),
			},
		)

	case "Quaternion":
		datatypes.Push_Quaternion(
			L,
			datatypes_registry,
			{
				X = f32(data_store_json_number(object, "X")),
				Y = f32(data_store_json_number(object, "Y")),
				Z = f32(data_store_json_number(object, "Z")),
				W = f32(data_store_json_number(object, "W")),
			},
		)

	case "Ray":
		datatypes.Push_Ray(
			L,
			datatypes_registry,
			{
				Origin = data_store_json_vector3(object, "Origin"),
				Direction = data_store_json_vector3(object, "Direction"),
			},
		)

	case "Rect":
		datatypes.Push_Rect(
			L,
			datatypes_registry,
			{
				Min = data_store_json_vector2(object, "Min"),
				Max = data_store_json_vector2(object, "Max"),
			},
		)

	case "Region3":
		datatypes.Push_Region3(
			L,
			datatypes_registry,
			{
				Min = data_store_json_vector3(object, "Min"),
				Max = data_store_json_vector3(object, "Max"),
			},
		)

	case "Region3int16":
		min := data_store_json_vector3(object, "Min")
		max := data_store_json_vector3(object, "Max")
		datatypes.Push_Region3int16(
			L,
			datatypes_registry,
			{
				Min = {X = i16(min.x), Y = i16(min.y), Z = i16(min.z)},
				Max = {X = i16(max.x), Y = i16(max.y), Z = i16(max.z)},
			},
		)

	case "SecurityCapabilities":
		datatypes.Push_SecurityCapabilities(
			L,
			datatypes_registry,
			{
				bits_low = u64(data_store_json_integer(object, "BitsLow")) &
				((u64(1) << u64(i64(enums.SecurityCapability.LoadUnownedAsset) + 1)) - 1),
				bits_high = u64(data_store_json_integer(object, "BitsHigh")) &
				(u64(1) << u64(i64(enums.SecurityCapability.UnreliableRemoteEvent) - 64)),
			},
		)

	case "TweenInfo":
		datatypes.Push_TweenInfo(
			L,
			datatypes_registry,
			{
				Time = f32(data_store_json_number(object, "Time")),
				EasingStyle = enums.EasingStyle(data_store_json_integer(object, "EasingStyle")),
				EasingDirection = enums.EasingDirection(
					data_store_json_integer(object, "EasingDirection"),
				),
				RepeatCount = i32(data_store_json_integer(object, "RepeatCount")),
				Reverses = data_store_json_boolean(object, "Reverses"),
				DelayTime = f32(data_store_json_number(object, "DelayTime")),
			},
		)

	case "UDim":
		datatypes.Push_UDim(
			L,
			datatypes_registry,
			{
				Scale = f32(data_store_json_number(object, "Scale")),
				Offset = f32(data_store_json_number(object, "Offset")),
			},
		)

	case "UDim2":
		datatypes.Push_UDim2(
			L,
			datatypes_registry,
			{
				X_Scale = f32(data_store_json_number(object, "XScale")),
				X_Offset = f32(data_store_json_number(object, "XOffset")),
				Y_Scale = f32(data_store_json_number(object, "YScale")),
				Y_Offset = f32(data_store_json_number(object, "YOffset")),
			},
		)

	case "UniqueId":
		datatypes.Push_UniqueId(
			L,
			datatypes_registry,
			{
				Random = data_store_json_integer(object, "Random"),
				Time = u32(data_store_json_integer(object, "Time")),
				Index = u32(data_store_json_integer(object, "Index")),
			},
		)

	case "Vector2":
		datatypes.Push_Vector2(
			L,
			datatypes_registry,
			{
				X = f32(data_store_json_number(object, "X")),
				Y = f32(data_store_json_number(object, "Y")),
			},
		)

	case "Vector2int16":
		datatypes.Push_Vector2int16(
			L,
			datatypes_registry,
			{
				X = i16(data_store_json_integer(object, "X")),
				Y = i16(data_store_json_integer(object, "Y")),
			},
		)

	case "Vector3int16":
		datatypes.Push_Vector3int16(
			L,
			datatypes_registry,
			{
				X = i16(data_store_json_integer(object, "X")),
				Y = i16(data_store_json_integer(object, "Y")),
				Z = i16(data_store_json_integer(object, "Z")),
			},
		)

	case:
		return false
	}

	return true
}

data_store_push_typed_json :: proc(
	L: ^vm.State,
	datatypes_registry: ^datatypes.Registry,
	enums_registry: ^enums.Registry,
	value: json.Value,
) {
	#partial switch current in value {
	case json.Null:
		vm.PushNil(L)

	case json.Integer:
		vm.PushNumber(L, f64(i64(current)))

	case json.Float:
		vm.PushNumber(L, f64(current))

	case json.Boolean:
		vm.PushBoolean(L, bool(current))

	case json.String:
		vm.PushString(L, string(current))

	case json.Array:
		vm.NewTable(L, 0, 0)
		for item, index in current {
			data_store_push_typed_json(L, datatypes_registry, enums_registry, item)
			vm.SetArrayValue(L, -2, index + 1)
		}

	case json.Object:
		if type_name, ok := data_store_json_type_name(current); ok {
			if data_store_push_datatype(
				L,
				datatypes_registry,
				enums_registry,
				type_name,
				current,
			) {
				return
			}
		}
		vm.NewTable(L, 0, 0)
		for key, item in current {
			data_store_push_typed_json(L, datatypes_registry, enums_registry, item)
			vm.SetField(L, -2, string(key))
		}
	}
}

data_store_encode_value :: proc(L: ^vm.State, index: int) -> (encoded: string, err: string) {
	if vm.IsNoneOrNil(L, index) {
		return strings.clone("null"), ""
	}

	absolute_index := index
	if absolute_index < 0 {
		absolute_index = vm.StackTop(L) + absolute_index + 1
	}

	tree, convert_err := data_store_lua_to_json(L, absolute_index, 0)
	if convert_err != "" {
		return "", convert_err
	}
	defer json.destroy_value(tree)

	data, marshal_err := json.marshal(
		tree,
		json.Marshal_Options{spec = .JSON, sort_maps_by_key = true},
		context.temp_allocator,
	)
	if marshal_err != nil {
		return "", fmt.aprintf("DataStore value could not be encoded as JSON: %v", marshal_err)
	}

	return strings.clone(string(data)), ""
}

data_store_push_json_text :: proc(L: ^vm.State, text: string) {
	if text == "" || text == "null" {
		vm.PushNil(L)
		return
	}

	decoded, decode_err := json.parse_string(
		text,
		parse_integers = false,
		allocator = context.temp_allocator,
	)
	if decode_err != nil {
		vm.PushNil(L)
		return
	}
	defer json.destroy_value(decoded, context.temp_allocator)

	http_push_json_value(L, decoded)
}

data_store_push_value_text :: proc(
	L: ^vm.State,
	datatypes_registry: ^datatypes.Registry,
	enums_registry: ^enums.Registry,
	text: string,
) {
	if text == "" || text == "null" {
		vm.PushNil(L)
		return
	}

	decoded, decode_err := json.parse_string(
		text,
		parse_integers = false,
		allocator = context.temp_allocator,
	)
	if decode_err != nil {
		vm.PushNil(L)
		return
	}
	defer json.destroy_value(decoded, context.temp_allocator)

	data_store_push_typed_json(L, datatypes_registry, enums_registry, decoded)
}

data_store_push_key_info :: proc(
	L: ^vm.State,
	version: i64,
	created_time: f64,
	updated_time: f64,
	metadata: string,
	user_ids: string,
) {
	info := new(DataStore_Key_Info)
	info^ = DataStore_Key_Info {
		version      = version,
		created_time = created_time,
		updated_time = updated_time,
		metadata     = strings.clone(metadata == "" ? "{}" : metadata),
		user_ids     = strings.clone(user_ids == "" ? "[]" : user_ids),
	}
	vm.PushUserdata(&vm.VM{L = L}, info, &data_store_key_info_binding)
}

data_store_now :: proc() -> f64 {
	return f64(time.to_unix_seconds(time.now()))
}

data_store_append_u32 :: proc(b: ^strings.Builder, value: u32) {
	buffer: [4]u8
	endian.unchecked_put_u32be(buffer[:], value)
	strings.write_bytes(b, buffer[:])
}

data_store_append_u64 :: proc(b: ^strings.Builder, value: u64) {
	buffer: [8]u8
	endian.unchecked_put_u64be(buffer[:], value)
	strings.write_bytes(b, buffer[:])
}

data_store_append_component :: proc(b: ^strings.Builder, value: string) {
	data_store_append_u32(b, u32(len(value)))
	strings.write_string(b, value)
}

data_store_prefix_builder :: proc(kind: u8, name, scope: string) -> strings.Builder {
	builder := strings.builder_make()
	strings.write_byte(&builder, kind)
	data_store_append_component(&builder, name)
	data_store_append_component(&builder, scope)
	return builder
}

data_store_key_record :: proc(name, scope, key: string) -> string {
	builder := data_store_prefix_builder('d', name, scope)
	data_store_append_component(&builder, key)
	return strings.to_string(builder)
}

data_store_key_version :: proc(name, scope, key: string, version: i64) -> string {
	builder := data_store_prefix_builder('v', name, scope)
	data_store_append_component(&builder, key)
	data_store_append_u64(&builder, u64(version))
	return strings.to_string(builder)
}

data_store_sort_bits :: proc(value: f64) -> u64 {
	bits := transmute(u64)value
	sign := u64(1) << 63
	if bits & sign != 0 {
		return ~bits
	}
	return bits ~ sign
}

data_store_key_sorted :: proc(name, scope: string, sort_value: f64, key: string) -> string {
	builder := data_store_prefix_builder('s', name, scope)
	data_store_append_u64(&builder, data_store_sort_bits(sort_value))
	data_store_append_component(&builder, key)
	return strings.to_string(builder)
}

data_store_prefix_end :: proc(prefix: string) -> string {
	builder := strings.builder_make()
	if len(prefix) == 0 {
		return strings.to_string(builder)
	}
	last := prefix[len(prefix) - 1]
	if last < 0xff {
		prefix_bytes := transmute([]u8)prefix
		strings.write_bytes(&builder, prefix_bytes[:len(prefix) - 1])
		strings.write_byte(&builder, last + 1)
	} else {
		strings.write_string(&builder, prefix)
		strings.write_byte(&builder, 0xff)
	}
	return strings.to_string(builder)
}

data_store_take_error :: proc(err: ^cstring) -> string {
	if err == nil || err^ == nil {
		return ""
	}
	message, _ := strings.clone_from_cstring(err^)
	rocksdb.rocksdb_free(cast(rawptr)err^)
	err^ = nil
	return message
}

data_store_error :: proc(err: ^cstring, fallback: string) -> string {
	message := data_store_take_error(err)
	if message != "" {
		return message
	}
	return strings.clone(fallback)
}

data_store_resolve_backend :: proc(service: ^DataStoreService) {
	if service.backend_resolved {return}
	service.backend_resolved = true
	want := os.get_env("KINEMIUM_DATASTORE_BACKEND", context.temp_allocator)
	if strings.equal_fold(want, "http") {
		service.backend_kind = .Http
		url := os.get_env("KINEMIUM_DATASTORE_BACKEND_URL", context.temp_allocator)
		if url != "" {
			delete(service.schematic.base_url)
			service.schematic.base_url = strings.clone(url)
		}
	}
}

data_store_ensure_db :: proc(service: ^DataStoreService) -> string {
	if service == nil || service.destroyed {
		return strings.clone("DataStoreService is unavailable")
	}
	if !data_store_mode_allowed(service) {
		return strings.clone(
			"DataStoreService: DataStores are only available to the server runtime",
		)
	}
	data_store_resolve_backend(service)
	if service.backend_kind == .Http {
		if service.schematic.base_url == "" &&
		   service.schematic.request_ref < 0 &&
		   service.schematic.table_ref < 0 {
			return strings.clone(
				"DataStoreService: the HTTP backend is not configured; call SetBackend(\"http\", schematic) or set KINEMIUM_DATASTORE_BACKEND_URL",
			)
		}
		return ""
	}
	if service.db != nil {
		return ""
	}

	path := os.get_env("KINEMIUM_DATASTORE_PATH", context.temp_allocator)
	if path == "" {
		path = DATASTORE_DEFAULT_PATH
	}
	_ = os.make_directory_all(path)

	options := rocksdb.rocksdb_options_create()
	if options == nil {
		return strings.clone("DataStoreService: could not create RocksDB options")
	}
	defer rocksdb.rocksdb_options_destroy(options)
	rocksdb.rocksdb_options_set_create_if_missing(options, 1)

	c_path := strings.clone_to_cstring(path, context.temp_allocator)
	err: cstring
	db := rocksdb.rocksdb_open(options, c_path, &err)
	if db == nil {
		return data_store_error(&err, "DataStoreService: could not open the RocksDB database")
	}

	service.db = db
	service.path = strings.clone(path)
	return ""
}

data_store_get_bytes :: proc(
	service: ^DataStoreService,
	key: string,
) -> (
	value: string,
	found: bool,
	err: string,
) {
	options := rocksdb.rocksdb_readoptions_create()
	if options == nil {
		return "", false, strings.clone("DataStoreService: could not create RocksDB read options")
	}
	defer rocksdb.rocksdb_readoptions_destroy(options)

	value_len: uint
	c_err: cstring
	ptr := rocksdb.rocksdb_get(
		service.db,
		options,
		raw_data(key),
		uint(len(key)),
		&value_len,
		&c_err,
	)
	if c_err != nil {
		return "", false, data_store_take_error(&c_err)
	}
	if ptr == nil {
		return "", false, ""
	}

	value = strings.clone(string(ptr[:int(value_len)]))
	rocksdb.rocksdb_free(cast(rawptr)ptr)
	return value, true, ""
}

data_store_put_bytes :: proc(service: ^DataStoreService, key: string, value: string) -> string {
	options := rocksdb.rocksdb_writeoptions_create()
	if options == nil {
		return strings.clone("DataStoreService: could not create RocksDB write options")
	}
	defer rocksdb.rocksdb_writeoptions_destroy(options)

	c_err: cstring
	rocksdb.rocksdb_put(
		service.db,
		options,
		raw_data(key),
		uint(len(key)),
		raw_data(value),
		uint(len(value)),
		&c_err,
	)
	if c_err != nil {
		return data_store_take_error(&c_err)
	}
	return ""
}

data_store_write_batch :: proc(
	service: ^DataStoreService,
	batch: ^rocksdb.rocksdb_writebatch_t,
) -> string {
	options := rocksdb.rocksdb_writeoptions_create()
	if options == nil {
		return strings.clone("DataStoreService: could not create RocksDB write options")
	}
	defer rocksdb.rocksdb_writeoptions_destroy(options)

	c_err: cstring
	rocksdb.rocksdb_write(service.db, options, batch, &c_err)
	if c_err != nil {
		return data_store_take_error(&c_err)
	}
	return ""
}

data_store_encode_record :: proc(record: ^DataStore_Record) -> (encoded: string, err: string) {
	data, marshal_err := json.marshal(
		record^,
		json.Marshal_Options{spec = .JSON, sort_maps_by_key = true},
		context.temp_allocator,
	)
	if marshal_err != nil {
		return "", fmt.aprintf("DataStore record could not be encoded: %v", marshal_err)
	}
	return strings.clone(string(data)), ""
}

data_store_decode_record :: proc(data: string) -> (record: DataStore_Record, ok: bool) {
	if json.unmarshal_string(data, &record) != nil {
		return DataStore_Record{}, false
	}
	if record.metadata == "" {
		record.metadata = strings.clone("{}")
	}
	if record.user_ids == "" {
		record.user_ids = strings.clone("[]")
	}
	return record, true
}

data_store_free_record :: proc(record: ^DataStore_Record) {
	delete(record.key)
	delete(record.value)
	delete(record.metadata)
	delete(record.user_ids)
	record^ = DataStore_Record{}
}

data_store_read_current :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope, key: string,
) -> (
	record: DataStore_Record,
	found: bool,
	err: string,
) {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name  = name,
			scope = scope,
			key   = key,
		}
		return data_store_http_read_record(L, service, .Get, &params)
	}
	return data_store_rocksdb_read_current(service, name, scope, key)
}

data_store_rocksdb_read_current :: proc(
	service: ^DataStoreService,
	name, scope, key: string,
) -> (
	record: DataStore_Record,
	found: bool,
	err: string,
) {
	record_key := data_store_key_record(name, scope, key)
	defer delete(record_key)

	raw, exists, read_err := data_store_get_bytes(service, record_key)
	if read_err != "" {
		return DataStore_Record{}, false, read_err
	}
	if !exists {
		return DataStore_Record{}, false, ""
	}
	defer delete(raw)

	decoded, ok := data_store_decode_record(raw)
	if !ok {
		return DataStore_Record{}, false, strings.clone("DataStore record is corrupt")
	}
	return decoded, true, ""
}

data_store_read_version :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope, key: string,
	version: i64,
) -> (
	record: DataStore_Record,
	found: bool,
	err: string,
) {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name        = name,
			scope       = scope,
			key         = key,
			version     = version,
			has_version = true,
		}
		return data_store_http_read_record(L, service, .GetVersion, &params)
	}
	return data_store_rocksdb_read_version(service, name, scope, key, version)
}

data_store_rocksdb_read_version :: proc(
	service: ^DataStoreService,
	name, scope, key: string,
	version: i64,
) -> (
	record: DataStore_Record,
	found: bool,
	err: string,
) {
	version_key := data_store_key_version(name, scope, key, version)
	defer delete(version_key)

	raw, exists, read_err := data_store_get_bytes(service, version_key)
	if read_err != "" {
		return DataStore_Record{}, false, read_err
	}
	if !exists {
		return DataStore_Record{}, false, ""
	}
	defer delete(raw)

	decoded, ok := data_store_decode_record(raw)
	if !ok {
		return DataStore_Record{}, false, strings.clone("DataStore version record is corrupt")
	}
	return decoded, true, ""
}

data_store_value_sort_value :: proc(value_json: string) -> (value: f64, ok: bool) {
	parsed, parse_err := json.parse_string(
		value_json,
		parse_integers = false,
		allocator = context.temp_allocator,
	)
	if parse_err != nil {
		return 0, false
	}
	defer json.destroy_value(parsed, context.temp_allocator)

	#partial switch number in parsed {
	case json.Float:
		return f64(number), true
	case json.Integer:
		return f64(number), true
	}
	return 0, false
}

data_store_write_record :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope: string,
	record: ^DataStore_Record,
	old: ^DataStore_Record,
	has_old: bool,
	include_version: bool,
) -> string {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name            = name,
			scope           = scope,
			key             = record.key,
			record          = record,
			old             = has_old ? old : nil,
			include_version = include_version,
		}
		return data_store_http_write(L, service, &params)
	}
	return data_store_rocksdb_write_record(
		service,
		name,
		scope,
		record,
		old,
		has_old,
		include_version,
	)
}

data_store_rocksdb_write_record :: proc(
	service: ^DataStoreService,
	name, scope: string,
	record: ^DataStore_Record,
	old: ^DataStore_Record,
	has_old: bool,
	include_version: bool,
) -> string {
	encoded, encode_err := data_store_encode_record(record)
	if encode_err != "" {
		return encode_err
	}
	defer delete(encoded)

	batch := rocksdb.rocksdb_writebatch_create()
	if batch == nil {
		return strings.clone("DataStoreService: could not create a RocksDB write batch")
	}
	defer rocksdb.rocksdb_writebatch_destroy(batch)

	current_key := data_store_key_record(name, scope, record.key)
	defer delete(current_key)
	rocksdb.rocksdb_writebatch_put(
		batch,
		raw_data(current_key),
		uint(len(current_key)),
		raw_data(encoded),
		uint(len(encoded)),
	)

	if include_version {
		version_key := data_store_key_version(name, scope, record.key, record.version)
		defer delete(version_key)
		rocksdb.rocksdb_writebatch_put(
			batch,
			raw_data(version_key),
			uint(len(version_key)),
			raw_data(encoded),
			uint(len(encoded)),
		)
	}

	if has_old && old.has_sort {
		old_sorted_key := data_store_key_sorted(name, scope, old.sort_value, old.key)
		defer delete(old_sorted_key)
		rocksdb.rocksdb_writebatch_delete(
			batch,
			raw_data(old_sorted_key),
			uint(len(old_sorted_key)),
		)
	}

	if record.has_sort {
		sorted_key := data_store_key_sorted(name, scope, record.sort_value, record.key)
		defer delete(sorted_key)
		rocksdb.rocksdb_writebatch_put(
			batch,
			raw_data(sorted_key),
			uint(len(sorted_key)),
			raw_data(encoded),
			uint(len(encoded)),
		)
	}

	return data_store_write_batch(service, batch)
}

data_store_get_async :: proc(L: ^vm.State, handle: ^DataStore_Handle, key: string) -> (i32, bool) {
	if key == "" {
		return data_store_raise(L, "DataStore:GetAsync requires a key")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	record, found, err := data_store_read_current(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if err != "" {
		return data_store_raise_owned(L, err)
	}
	if !found {
		vm.PushNil(L)
		vm.PushNil(L)
		return 2, true
	}
	defer data_store_free_record(&record)

	data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, record.value)
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
	return 2, true
}

data_store_set_async :: proc(L: ^vm.State, handle: ^DataStore_Handle, key: string) -> (i32, bool) {
	if key == "" {
		return data_store_raise(L, "DataStore:SetAsync requires a key")
	}

	value_json, encode_err := data_store_encode_value(L, 3)
	if encode_err != "" {
		return data_store_raise(L, encode_err)
	}
	defer delete(value_json)

	user_ids_json: string
	if vm.IsTable(L, 4) {
		encoded, err := data_store_encode_value(L, 4)
		if err != "" {
			return data_store_raise(L, err)
		}
		user_ids_json = encoded
	} else {
		user_ids_json = strings.clone("[]")
	}
	defer delete(user_ids_json)

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	old, found, read_err := data_store_read_current(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if read_err != "" {
		return data_store_raise_owned(L, read_err)
	}
	defer data_store_free_record(&old)
	now := data_store_now()
	sort_value, has_sort := data_store_value_sort_value(value_json)
	record := DataStore_Record {
		key          = strings.clone(key),
		value        = strings.clone(value_json),
		version      = found ? old.version + 1 : 1,
		created_time = found ? old.created_time : now,
		updated_time = now,
		metadata     = strings.clone(found ? old.metadata : "{}"),
		user_ids     = strings.clone(user_ids_json),
		sort_value   = sort_value,
		has_sort     = has_sort,
	}
	defer data_store_free_record(&record)

	if err := data_store_write_record(
		handle.service,
		L,
		handle.name,
		handle.scope,
		&record,
		&old,
		found,
		true,
	); err != "" {
		return data_store_raise_owned(L, err)
	}

	return 0, true
}

data_store_update_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:UpdateAsync requires a key")
	}
	if !vm.IsFunction(L, 3) {
		return data_store_raise(L, "DataStore:UpdateAsync requires a transform function")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	old, found, read_err := data_store_read_current(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if read_err != "" {
		return data_store_raise_owned(L, read_err)
	}
	defer data_store_free_record(&old)

	vm.PushValue(L, 3)
	if found {
		data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, old.value)
	} else {
		vm.PushNil(L)
	}

	call_ok, call_err := vm.ProtectedCall(L, 1, 1)
	if !call_ok {
		return data_store_raise_owned(L, call_err)
	}

	if vm.IsNoneOrNil(L, -1) {
		vm.Pop(L)
		vm.PushNil(L)
		return 1, true
	}

	new_json, encode_err := data_store_encode_value(L, -1)
	vm.Pop(L)
	if encode_err != "" {
		return data_store_raise(L, encode_err)
	}
	defer delete(new_json)

	now := data_store_now()
	sort_value, has_sort := data_store_value_sort_value(new_json)
	record := DataStore_Record {
		key          = strings.clone(key),
		value        = strings.clone(new_json),
		version      = found ? old.version + 1 : 1,
		created_time = found ? old.created_time : now,
		updated_time = now,
		metadata     = strings.clone(found ? old.metadata : "{}"),
		user_ids     = strings.clone(found ? old.user_ids : "[]"),
		sort_value   = sort_value,
		has_sort     = has_sort,
	}
	defer data_store_free_record(&record)

	if err := data_store_write_record(
		handle.service,
		L,
		handle.name,
		handle.scope,
		&record,
		&old,
		found,
		true,
	); err != "" {
		return data_store_raise_owned(L, err)
	}

	data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, new_json)
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
	return 2, true
}

data_store_delete_current_record :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope, key: string,
	record: ^DataStore_Record,
) -> string {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name   = name,
			scope  = scope,
			key    = key,
			record = record,
		}
		return data_store_http_op_only(L, service, .Delete, &params)
	}
	batch := rocksdb.rocksdb_writebatch_create()
	if batch == nil {
		return strings.clone("DataStoreService: could not create a RocksDB write batch")
	}
	defer rocksdb.rocksdb_writebatch_destroy(batch)

	current_key := data_store_key_record(name, scope, key)
	defer delete(current_key)
	rocksdb.rocksdb_writebatch_delete(batch, raw_data(current_key), uint(len(current_key)))

	if record != nil && record.has_sort {
		sorted_key := data_store_key_sorted(name, scope, record.sort_value, key)
		defer delete(sorted_key)
		rocksdb.rocksdb_writebatch_delete(batch, raw_data(sorted_key), uint(len(sorted_key)))
	}

	return data_store_write_batch(service, batch)
}

data_store_remove_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:RemoveAsync requires a key")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	record, found, read_err := data_store_read_current(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if read_err != "" {
		return data_store_raise_owned(L, read_err)
	}
	if !found {
		vm.PushNil(L)
		return 1, true
	}
	defer data_store_free_record(&record)

	if err := data_store_delete_current_record(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
		&record,
	); err != "" {
		return data_store_raise_owned(L, err)
	}

	data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, record.value)
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
	return 2, true
}

data_store_increment_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:IncrementAsync requires a key")
	}

	delta := vm.ArgNumber(L, 3)
	if delta != delta {
		return data_store_raise(L, "DataStore:IncrementAsync delta must be a number")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	old, found, read_err := data_store_read_current(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if read_err != "" {
		return data_store_raise_owned(L, read_err)
	}
	defer data_store_free_record(&old)

	base := f64(0)
	if found && old.has_sort {
		base = old.sort_value
	}
	new_value := base + delta
	now := data_store_now()

	record := DataStore_Record {
		key          = strings.clone(key),
		value        = fmt.aprintf("%v", new_value),
		version      = found ? old.version + 1 : 1,
		created_time = found ? old.created_time : now,
		updated_time = now,
		metadata     = strings.clone(found ? old.metadata : "{}"),
		user_ids     = strings.clone(found ? old.user_ids : "[]"),
		sort_value   = new_value,
		has_sort     = true,
	}
	defer data_store_free_record(&record)

	if err := data_store_write_record(
		handle.service,
		L,
		handle.name,
		handle.scope,
		&record,
		&old,
		found,
		true,
	); err != "" {
		return data_store_raise_owned(L, err)
	}

	data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, record.value)
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
	return 2, true
}

data_store_get_version_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:GetVersionAsync requires a key")
	}

	version_text := vm.ArgString(L, 3)
	version, version_ok := strconv.parse_i64(version_text)
	if !version_ok {
		return data_store_raise(L, "DataStore:GetVersionAsync requires a valid version")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	record, found, read_err := data_store_read_version(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
		version,
	)
	if read_err != "" {
		return data_store_raise_owned(L, read_err)
	}
	if !found {
		vm.PushNil(L)
		vm.PushNil(L)
		return 2, true
	}
	defer data_store_free_record(&record)

	data_store_push_value_text(L, handle.datatypes_registry, handle.enums_registry, record.value)
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
	return 2, true
}

data_store_page_entry_from_record :: proc(record: ^DataStore_Record) -> DataStore_Page_Entry {
	return DataStore_Page_Entry {
		key = record.key,
		value = record.value,
		version = record.version,
		created_time = record.created_time,
		updated_time = record.updated_time,
		metadata = record.metadata,
		user_ids = record.user_ids,
		sort_value = record.sort_value,
	}
}

data_store_move_record_to_entry :: proc(record: ^DataStore_Record) -> DataStore_Page_Entry {
	entry := data_store_page_entry_from_record(record)
	record.key = ""
	record.value = ""
	record.metadata = ""
	record.user_ids = ""
	return entry
}

data_store_rocksdb_scan_prefix :: proc(
	service: ^DataStoreService,
	prefix: string,
) -> (
	records: [dynamic]DataStore_Record,
	err: string,
) {
	read_options := rocksdb.rocksdb_readoptions_create()
	if read_options == nil {
		return nil, strings.clone("DataStoreService: could not create RocksDB read options")
	}
	defer rocksdb.rocksdb_readoptions_destroy(read_options)

	iter := rocksdb.rocksdb_create_iterator(service.db, read_options)
	if iter == nil {
		return nil, strings.clone("DataStoreService: could not create a RocksDB iterator")
	}
	defer rocksdb.rocksdb_iter_destroy(iter)

	records = make([dynamic]DataStore_Record, 0, 16)
	rocksdb.rocksdb_iter_seek(iter, raw_data(prefix), uint(len(prefix)))
	for rocksdb.rocksdb_iter_valid(iter) != 0 {
		key_len: uint
		key_ptr := rocksdb.rocksdb_iter_key(iter, &key_len)
		current_key := string(key_ptr[:int(key_len)])
		if !strings.has_prefix(current_key, prefix) {
			break
		}

		value_len: uint
		value_ptr := rocksdb.rocksdb_iter_value(iter, &value_len)
		raw := strings.clone(string(value_ptr[:int(value_len)]))
		decoded, ok := data_store_decode_record(raw)
		delete(raw)
		if ok {
			append(&records, decoded)
		}

		rocksdb.rocksdb_iter_next(iter)
	}
	return records, ""
}

data_store_list_version_records :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope, key: string,
) -> (
	records: [dynamic]DataStore_Record,
	err: string,
) {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name  = name,
			scope = scope,
			key   = key,
		}
		return data_store_http_list_records(L, service, .ListVersions, &params)
	}
	prefix_builder := data_store_prefix_builder('v', name, scope)
	data_store_append_component(&prefix_builder, key)
	prefix := strings.to_string(prefix_builder)
	defer delete(prefix)
	return data_store_rocksdb_scan_prefix(service, prefix)
}

data_store_list_sorted_records :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope: string,
) -> (
	records: [dynamic]DataStore_Record,
	err: string,
) {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name  = name,
			scope = scope,
		}
		return data_store_http_list_records(L, service, .ListSorted, &params)
	}
	prefix := strings.to_string(data_store_prefix_builder('s', name, scope))
	defer delete(prefix)
	return data_store_rocksdb_scan_prefix(service, prefix)
}

data_store_free_records :: proc(records: ^[dynamic]DataStore_Record) {
	for &record in records {
		data_store_free_record(&record)
	}
	delete(records^)
	records^ = nil
}

data_store_list_versions_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:ListVersionsAsync requires a key")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	page_size := int(vm.ArgOptionalNumber(L, 6, 25))
	if page_size < 1 {
		page_size = 1
	}
	if page_size > DATASTORE_MAX_PAGE_SIZE {
		page_size = DATASTORE_MAX_PAGE_SIZE
	}

	sort_direction := vm.ArgOptionalString(L, 3, "")
	descending := strings.contains(sort_direction, "Descending")

	has_min_date := !vm.IsNoneOrNil(L, 4)
	min_date := has_min_date ? vm.ArgNumber(L, 4) : 0
	has_max_date := !vm.IsNoneOrNil(L, 5)
	max_date := has_max_date ? vm.ArgNumber(L, 5) : 0

	records, list_err := data_store_list_version_records(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
	)
	if list_err != "" {
		return data_store_raise_owned(L, list_err)
	}
	defer delete(records)

	entries := make([dynamic]DataStore_Page_Entry, 0, 16)
	for &decoded in records {
		include := true
		if has_min_date && decoded.created_time < min_date {
			include = false
		}
		if has_max_date && decoded.created_time > max_date {
			include = false
		}
		if include {
			append(&entries, data_store_move_record_to_entry(&decoded))
		} else {
			data_store_free_record(&decoded)
		}
	}

	slice.sort_by(entries[:], proc(a, b: DataStore_Page_Entry) -> bool {
		if a.created_time != b.created_time {
			return a.created_time < b.created_time
		}
		return a.version < b.version
	})
	if descending {
		slice.reverse(entries[:])
	}

	pages := new(DataStore_Pages)
	pages^ = DataStore_Pages {
		entries            = entries[:],
		page_size          = page_size,
		page               = 0,
		datatypes_registry = handle.datatypes_registry,
		enums_registry     = handle.enums_registry,
	}
	vm.PushUserdata(&vm.VM{L = L}, pages, &data_store_pages_binding)
	return 1, true
}

data_store_remove_version_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {
		return data_store_raise(L, "DataStore:RemoveVersionAsync requires a key")
	}

	version_text := vm.ArgString(L, 3)
	version, version_ok := strconv.parse_i64(version_text)
	if !version_ok {
		return data_store_raise(L, "DataStore:RemoveVersionAsync requires a valid version")
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	if err := data_store_delete_version_record(
		handle.service,
		L,
		handle.name,
		handle.scope,
		key,
		version,
	); err != "" {
		return data_store_raise_owned(L, err)
	}
	return 0, true
}

data_store_delete_version_record :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope, key: string,
	version: i64,
) -> string {
	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name        = name,
			scope       = scope,
			key         = key,
			version     = version,
			has_version = true,
		}
		return data_store_http_op_only(L, service, .DeleteVersion, &params)
	}
	batch := rocksdb.rocksdb_writebatch_create()
	if batch == nil {
		return strings.clone("DataStoreService: could not create a RocksDB write batch")
	}
	defer rocksdb.rocksdb_writebatch_destroy(batch)

	version_key := data_store_key_version(name, scope, key, version)
	defer delete(version_key)
	rocksdb.rocksdb_writebatch_delete(batch, raw_data(version_key), uint(len(version_key)))

	return data_store_write_batch(service, batch)
}

data_store_get_sorted_async :: proc(L: ^vm.State, handle: ^DataStore_Handle) -> (i32, bool) {
	if !handle.ordered {
		return data_store_raise(
			L,
			"DataStore:GetSortedAsync is only available on OrderedDataStore",
		)
	}

	sync.mutex_lock(&handle.service.mutex)
	defer sync.mutex_unlock(&handle.service.mutex)

	if err := data_store_ensure_db(handle.service); err != "" {
		return data_store_raise_owned(L, err)
	}

	ascending := vm.ArgOptionalBoolean(L, 2, true)
	page_size := int(vm.ArgOptionalNumber(L, 3, 25))
	if page_size < 1 {
		page_size = 1
	}
	if page_size > DATASTORE_MAX_PAGE_SIZE {
		page_size = DATASTORE_MAX_PAGE_SIZE
	}

	has_min_value := !vm.IsNoneOrNil(L, 4)
	min_value := has_min_value ? vm.ArgNumber(L, 4) : 0
	has_max_value := !vm.IsNoneOrNil(L, 5)
	max_value := has_max_value ? vm.ArgNumber(L, 5) : 0

	records, list_err := data_store_list_sorted_records(
		handle.service,
		L,
		handle.name,
		handle.scope,
	)
	if list_err != "" {
		return data_store_raise_owned(L, list_err)
	}
	defer delete(records)

	entries := make([dynamic]DataStore_Page_Entry, 0, 16)
	for &decoded in records {
		include := decoded.has_sort
		if include && has_min_value && decoded.sort_value < min_value {
			include = false
		}
		if include && has_max_value && decoded.sort_value > max_value {
			include = false
		}
		if include {
			append(&entries, data_store_move_record_to_entry(&decoded))
		} else {
			data_store_free_record(&decoded)
		}
	}

	slice.sort_by(entries[:], proc(a, b: DataStore_Page_Entry) -> bool {
		if a.sort_value != b.sort_value {
			return a.sort_value < b.sort_value
		}
		return a.key < b.key
	})
	if !ascending {
		slice.reverse(entries[:])
	}

	pages := new(DataStore_Pages)
	pages^ = DataStore_Pages {
		entries            = entries[:],
		page_size          = page_size,
		page               = 0,
		datatypes_registry = handle.datatypes_registry,
		enums_registry     = handle.enums_registry,
	}
	vm.PushUserdata(&vm.VM{L = L}, pages, &data_store_pages_binding)
	return 1, true
}

data_store_remove_all :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name: string,
	scope: string,
) -> string {
	sync.mutex_lock(&service.mutex)
	defer sync.mutex_unlock(&service.mutex)

	if err := data_store_ensure_db(service); err != "" {
		return err
	}

	if service.backend_kind == .Http {
		params := DataStore_Backend_Params {
			name  = name,
			scope = scope,
		}
		return data_store_http_op_only(L, service, .Clear, &params)
	}

	batch := rocksdb.rocksdb_writebatch_create()
	if batch == nil {
		return strings.clone("DataStoreService: could not create a RocksDB write batch")
	}
	defer rocksdb.rocksdb_writebatch_destroy(batch)

	prefixes := [3]u8{'d', 'v', 's'}
	for kind in prefixes {
		prefix := strings.to_string(data_store_prefix_builder(kind, name, scope))
		end := data_store_prefix_end(prefix)
		rocksdb.rocksdb_writebatch_delete_range(
			batch,
			raw_data(prefix),
			uint(len(prefix)),
			raw_data(end),
			uint(len(end)),
		)
		delete(prefix)
		delete(end)
	}

	return data_store_write_batch(service, batch)
}

data_store_backend_op_names := [DATASTORE_BACKEND_OP_COUNT]string {
	"get",
	"getVersion",
	"write",
	"delete",
	"listVersions",
	"deleteVersion",
	"listSorted",
	"clear",
}

data_store_backend_op_aliases := [DATASTORE_BACKEND_OP_COUNT][]string {
	{"get", "getAsync", "read", "getRecord"},
	{"getVersion", "getVersionAsync", "readVersion"},
	{"write", "set", "setAsync", "put"},
	{"delete", "remove", "removeAsync", "deleteAsync"},
	{"listVersions", "listVersionsAsync"},
	{"deleteVersion", "removeVersion", "removeVersionAsync"},
	{"listSorted", "getSorted", "getSortedAsync", "sorted"},
	{"clear", "clearAsync", "removeAll", "removeDataStore"},
}

data_store_backend_default_method :: proc(op: DataStore_Backend_Op) -> string {
	switch op {
	case .Get, .GetVersion, .ListVersions, .ListSorted:
		return "GET"
	case .Write:
		return "PUT"
	case .Delete, .DeleteVersion, .Clear:
		return "DELETE"
	}
	return "GET"
}

data_store_backend_default_path :: proc(op: DataStore_Backend_Op) -> string {
	switch op {
	case .Get:
		return "/{datastore}/{scope}/{key}"
	case .GetVersion:
		return "/{datastore}/{scope}/{key}/versions/{version}"
	case .Write, .Delete:
		return "/{datastore}/{scope}/{key}"
	case .ListVersions:
		return "/{datastore}/{scope}/{key}/versions"
	case .DeleteVersion:
		return "/{datastore}/{scope}/{key}/versions/{version}"
	case .ListSorted:
		return "/{datastore}/{scope}/sorted"
	case .Clear:
		return "/{datastore}/{scope}"
	}
	return "/{datastore}/{scope}/{key}"
}

data_store_lua_retain_field :: proc(L: ^vm.State, table_index: int, field: string) -> i32 {
	vm.GetField(L, table_index, field)
	defer vm.Pop(L)
	if vm.IsNoneOrNil(L, -1) {return -1}
	vm.PushValue(L, -1)
	reference := vm.RetainValue(L)
	vm.Pop(L)
	return reference
}

data_store_lua_release_ref :: proc(L: ^vm.State, reference: ^i32) {
	if reference^ >= 0 {
		if L != nil {vm.ReleaseValue(L, reference^)}
		reference^ = -1
	}
}

data_store_schematic_release :: proc(L: ^vm.State, schematic: ^DataStore_Backend_Schematic) {
	data_store_lua_release_ref(L, &schematic.headers_ref)
	data_store_lua_release_ref(L, &schematic.request_ref)
	data_store_lua_release_ref(L, &schematic.encode_key_ref)
	data_store_lua_release_ref(L, &schematic.table_ref)
	for &op_ref in schematic.op_refs {data_store_lua_release_ref(L, &op_ref)}
	for &parse_ref in schematic.parse_refs {data_store_lua_release_ref(L, &parse_ref)}
	delete(schematic.base_url)
	schematic.base_url = ""
	data_store_schematic_init(schematic)
}

data_store_backend_set_rocksdb :: proc(L: ^vm.State, service: ^DataStoreService) {
	data_store_schematic_release(L, &service.schematic)
	service.backend_kind = .RocksDB
	service.backend_resolved = true
}

data_store_backend_configure_http :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	schematic_index: int,
) -> string {
	if !vm.IsTable(L, schematic_index) {
		return strings.clone(
			"DataStoreService:SetBackend(\"http\", schematic) requires a schematic table",
		)
	}
	data_store_schematic_release(L, &service.schematic)
	schematic := &service.schematic
	vm.PushValue(L, schematic_index)
	schematic.table_ref = vm.RetainValue(L)
	vm.Pop(L)

	for field in ([?]string{"baseUrl", "base_url", "url", "endpoint"}) {
		vm.GetField(L, schematic_index, field)
		if text, ok := vm.ToString(L, -1); ok && text != "" {
			delete(schematic.base_url)
			schematic.base_url = strings.clone(text)
		}
		vm.Pop(L)
		if schematic.base_url != "" {break}
	}

	vm.GetField(L, schematic_index, "timeout")
	if vm.IsNumber(L, -1) {
		schematic.timeout_seconds = clamp(vm.ArgNumber(L, -1), 0.1, 600)
	}
	vm.Pop(L)
	vm.GetField(L, schematic_index, "retries")
	if vm.IsNumber(L, -1) {
		schematic.retries = clamp(int(vm.ArgNumber(L, -1)), 0, 5)
	}
	vm.Pop(L)
	vm.GetField(L, schematic_index, "notFoundStatus")
	if vm.IsNumber(L, -1) {
		schematic.not_found_status = clamp(int(vm.ArgNumber(L, -1)), 100, 599)
	}
	vm.Pop(L)

	for field in ([?]string{"headers"}) {
		schematic.headers_ref = data_store_lua_retain_field(L, schematic_index, field)
	}
	schematic.request_ref = data_store_lua_retain_field(L, schematic_index, "request")
	schematic.encode_key_ref = data_store_lua_retain_field(L, schematic_index, "encodeKey")
	if schematic.encode_key_ref < 0 {
		schematic.encode_key_ref = data_store_lua_retain_field(L, schematic_index, "encode_key")
	}

	vm.GetField(L, schematic_index, "parse")
	if vm.IsFunction(L, -1) {
		for &parse_ref in schematic.parse_refs {
			vm.PushValue(L, -1)
			parse_ref = vm.RetainValue(L)
			vm.Pop(L)
		}
	} else if vm.IsTable(L, -1) {
		parse_index := vm.StackTop(L)
		for op_name, op in data_store_backend_op_names {
			_ = op_name
			for alias in data_store_backend_op_aliases[op] {
				reference := data_store_lua_retain_field(L, parse_index, alias)
				if reference >= 0 {
					schematic.parse_refs[op] = reference
					break
				}
			}
		}
	}
	vm.Pop(L)

	vm.GetField(L, schematic_index, "ops")
	ops_index := schematic_index
	ops_pushed := false
	if vm.IsTable(L, -1) {
		ops_index = vm.StackTop(L)
		ops_pushed = true
	}
	for op in DataStore_Backend_Op {
		for alias in data_store_backend_op_aliases[op] {
			reference := data_store_lua_retain_field(L, ops_index, alias)
			if reference < 0 {continue}
			schematic.op_refs[op] = reference
			vm.PushRegistryReference(L, reference)
			if vm.IsTable(L, -1) {
				spec_parse := data_store_lua_retain_field(L, vm.StackTop(L), "parse")
				if spec_parse >= 0 {
					data_store_lua_release_ref(L, &schematic.parse_refs[op])
					schematic.parse_refs[op] = spec_parse
				}
			}
			vm.Pop(L)
			break
		}
	}
	if ops_pushed {vm.Pop(L)}

	if schematic.base_url == "" && schematic.request_ref < 0 && schematic.table_ref < 0 {
		return strings.clone(
			"DataStoreService HTTP schematic needs a baseUrl or a request function",
		)
	}
	return ""
}

data_store_push_record_table :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	record: ^DataStore_Record,
) {
	vm.NewTable(L, 0, 9)
	vm.PushString(L, record.key)
	vm.SetField(L, -2, "key")
	datatypes_registry := service.signal_registry.datatypes
	enums_registry := service.signal_registry.enums
	data_store_push_value_text(L, datatypes_registry, enums_registry, record.value)
	vm.SetField(L, -2, "value")
	vm.PushNumber(L, f64(record.version))
	vm.SetField(L, -2, "version")
	vm.PushNumber(L, record.created_time)
	vm.SetField(L, -2, "createdTime")
	vm.PushNumber(L, record.created_time)
	vm.SetField(L, -2, "created_time")
	vm.PushNumber(L, record.updated_time)
	vm.SetField(L, -2, "updatedTime")
	vm.PushNumber(L, record.updated_time)
	vm.SetField(L, -2, "updated_time")
	data_store_push_json_text(L, record.metadata == "" ? "{}" : record.metadata)
	vm.SetField(L, -2, "metadata")
	data_store_push_json_text(L, record.user_ids == "" ? "[]" : record.user_ids)
	vm.SetField(L, -2, "userIds")
	if record.has_sort {
		vm.PushNumber(L, record.sort_value)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "sortValue")
	vm.PushBoolean(L, record.has_sort)
	vm.SetField(L, -2, "hasSort")
}

data_store_push_backend_request :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
) {
	vm.NewTable(L, 0, 10)
	vm.PushString(L, data_store_backend_op_names[op])
	vm.SetField(L, -2, "op")
	vm.PushString(L, params.name)
	vm.SetField(L, -2, "datastore")
	vm.PushString(L, params.name)
	vm.SetField(L, -2, "name")
	vm.PushString(L, params.scope)
	vm.SetField(L, -2, "scope")
	if params.key != "" {
		vm.PushString(L, params.key)
		vm.SetField(L, -2, "key")
	}
	if params.has_version {
		vm.PushNumber(L, f64(params.version))
		vm.SetField(L, -2, "version")
	}
	vm.PushBoolean(L, params.include_version)
	vm.SetField(L, -2, "includeVersion")
	if params.record != nil {
		data_store_push_record_table(L, service, params.record)
		vm.SetField(L, -2, "record")
	}
	if params.old != nil {
		data_store_push_record_table(L, service, params.old)
		vm.SetField(L, -2, "old")
	}
}

data_store_record_field_number :: proc(L: ^vm.State, index: int, names: []string) -> (f64, bool) {
	for name in names {
		vm.GetField(L, index, name)
		if vm.IsNumber(L, -1) {
			value := vm.ArgNumber(L, -1)
			vm.Pop(L)
			return value, true
		}
		vm.Pop(L)
	}
	return 0, false
}

data_store_record_from_lua :: proc(
	L: ^vm.State,
	index: int,
	fallback_key: string,
) -> (
	record: DataStore_Record,
	err: string,
) {
	if !vm.IsTable(L, index) {
		return DataStore_Record{}, strings.clone("DataStore HTTP backend returned a record that is not a table")
	}
	vm.GetField(L, index, "key")
	if text, ok := vm.ToString(L, -1); ok {
		record.key = strings.clone(text)
	}
	vm.Pop(L)
	if record.key == "" {record.key = strings.clone(fallback_key)}

	vm.GetField(L, index, "value")
	value_text, value_err := data_store_encode_value(L, vm.StackTop(L))
	vm.Pop(L)
	if value_err != "" {
		data_store_free_record(&record)
		return DataStore_Record{}, value_err
	}
	record.value = value_text

	if number, ok := data_store_record_field_number(L, index, {"version"}); ok {
		record.version = i64(number)
	}
	if number, ok := data_store_record_field_number(L, index, {"createdTime", "created_time"});
	   ok {
		record.created_time = number
	}
	if number, ok := data_store_record_field_number(L, index, {"updatedTime", "updated_time"});
	   ok {
		record.updated_time = number
	}

	now := data_store_now()
	if record.created_time == 0 {record.created_time = now}
	if record.updated_time == 0 {record.updated_time = now}

	vm.GetField(L, index, "metadata")
	if vm.IsNoneOrNil(L, -1) {
		record.metadata = strings.clone("{}")
	} else {
		metadata_text, metadata_err := data_store_encode_value(L, vm.StackTop(L))
		if metadata_err != "" {
			vm.Pop(L)
			data_store_free_record(&record)
			return DataStore_Record{}, metadata_err
		}
		record.metadata = metadata_text
	}
	vm.Pop(L)

	vm.GetField(L, index, "userIds")
	if vm.IsNoneOrNil(L, -1) {
		vm.Pop(L)
		vm.GetField(L, index, "user_ids")
	}
	if vm.IsNoneOrNil(L, -1) {
		record.user_ids = strings.clone("[]")
	} else {
		user_ids_text, user_err := data_store_encode_value(L, vm.StackTop(L))
		if user_err != "" {
			vm.Pop(L)
			data_store_free_record(&record)
			return DataStore_Record{}, user_err
		}
		record.user_ids = user_ids_text
	}
	vm.Pop(L)

	sort_value, has_sort_number := data_store_record_field_number(
		L,
		index,
		{"sortValue", "sort_value"},
	)
	vm.GetField(L, index, "hasSort")
	has_sort_flag := vm.ArgOptionalBoolean(L, vm.StackTop(L), false)
	vm.Pop(L)
	if !has_sort_flag {
		vm.GetField(L, index, "has_sort")
		has_sort_flag = vm.ArgOptionalBoolean(L, vm.StackTop(L), false)
		vm.Pop(L)
	}
	if has_sort_flag || has_sort_number {
		record.sort_value = sort_value
		record.has_sort = true
	} else if value, ok := data_store_value_sort_value(record.value); ok {
		record.sort_value = value
		record.has_sort = true
	}
	return record, ""
}

data_store_backend_encode_value :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	field: string,
	value: string,
) -> string {
	reference := service.schematic.encode_key_ref
	if reference < 0 {
		return net.percent_encode(value, context.allocator)
	}
	vm.PushRegistryReference(L, reference)
	vm.PushString(L, value)
	vm.PushString(L, field)
	ok, call_err := vm.ProtectedCall(L, 2, 1)
	if !ok {
		delete(call_err)
		vm.Pop(L)
		return net.percent_encode(value, context.allocator)
	}
	if text, is_string := vm.ToString(L, -1); is_string {
		encoded := strings.clone(text)
		vm.Pop(L)
		return encoded
	}
	vm.Pop(L)
	return net.percent_encode(value, context.allocator)
}

data_store_expand_template :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	template: string,
	params: ^DataStore_Backend_Params,
) -> string {
	builder := strings.builder_make()
	text := template
	for {
		open := strings.index_byte(text, '{')
		if open < 0 {
			strings.write_string(&builder, text)
			break
		}
		close := strings.index_byte(text[open:], '}')
		if close < 0 {
			strings.write_string(&builder, text)
			break
		}
		strings.write_string(&builder, text[:open])
		inner := text[open + 1:open + close]
		raw := strings.has_suffix(inner, "!")
		field := raw ? inner[:len(inner) - 1] : inner
		value: string
		known := true
		switch field {
		case "datastore", "name":
			value = params.name
		case "scope":
			value = params.scope
		case "key":
			value = params.key
		case "version":
			value = params.has_version ? fmt.tprintf("%d", params.version) : ""
		case "op":
			value = data_store_backend_op_names[op]
		case:
			known = false
		}
		if known {
			if raw {
				strings.write_string(&builder, value)
			} else {
				encoded := data_store_backend_encode_value(L, service, field, value)
				strings.write_string(&builder, encoded)
				delete(encoded)
			}
		} else {
			strings.write_byte(&builder, '{')
			strings.write_string(&builder, inner)
			strings.write_byte(&builder, '}')
		}
		text = text[open + close + 1:]
	}
	return strings.to_string(builder)
}

DataStore_Http_Spec :: struct {
	method:        string,
	url:           string,
	body:          string,
	content_type:  string,
	header_keys:   [dynamic]string,
	header_values: [dynamic]string,
}

data_store_http_spec_free :: proc(spec: ^DataStore_Http_Spec) {
	delete(spec.method)
	delete(spec.url)
	delete(spec.body)
	delete(spec.content_type)
	for key in spec.header_keys {delete(key)}
	for value in spec.header_values {delete(value)}
	delete(spec.header_keys)
	delete(spec.header_values)
	spec^ = {}
}

data_store_collect_headers_from_table :: proc(
	L: ^vm.State,
	table_index: int,
	spec: ^DataStore_Http_Spec,
) {
	if !vm.IsTable(L, table_index) {return}
	vm.PushNil(L)
	for vm.Next(L, table_index) {
		key, key_ok := vm.ToString(L, -2)
		value, value_ok := vm.ToString(L, -1)
		if key_ok && value_ok {
			append(&spec.header_keys, strings.clone(key))
			append(&spec.header_values, strings.clone(value))
		}
		vm.Pop(L)
	}
}

data_store_collect_headers :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	index: int,
	spec: ^DataStore_Http_Spec,
) {
	if vm.IsTable(L, index) {
		data_store_collect_headers_from_table(L, index, spec)
		return
	}
	if !vm.IsFunction(L, index) {return}
	vm.PushValue(L, index)
	data_store_push_backend_request(L, service, op, params)
	ok, call_err := vm.ProtectedCall(L, 1, 1)
	if !ok {
		delete(call_err)
		vm.Pop(L)
		return
	}
	data_store_collect_headers_from_table(L, vm.StackTop(L), spec)
	vm.Pop(L)
}

data_store_http_body_of :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	index: int,
) -> string {
	if vm.IsNoneOrNil(L, index) {
		if params.record != nil {
			encoded, _ := data_store_encode_record(params.record)
			return encoded
		}
		return ""
	}
	if text, ok := vm.ToString(L, index); ok {
		return data_store_expand_template(L, service, op, text, params)
	}
	if vm.IsFunction(L, index) {
		vm.PushValue(L, index)
		data_store_push_backend_request(L, service, op, params)
		ok, call_err := vm.ProtectedCall(L, 1, 1)
		if !ok {
			delete(call_err)
			vm.Pop(L)
			return ""
		}
		result_index := vm.StackTop(L)
		body := ""
		if text, is_string := vm.ToString(L, result_index); is_string {
			body = strings.clone(text)
		} else if !vm.IsNoneOrNil(L, result_index) {
			encoded, encode_err := data_store_encode_value(L, result_index)
			body = encode_err == "" ? encoded : ""
			if encode_err != "" {delete(encode_err)}
		}
		vm.Pop(L)
		return body
	}
	encoded, encode_err := data_store_encode_value(L, index)
	if encode_err != "" {
		delete(encode_err)
		return ""
	}
	return encoded
}

data_store_http_spec_from_call_result :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	result_index: int,
	spec: ^DataStore_Http_Spec,
) {
	delete(spec.method)
	spec.method = strings.clone(data_store_backend_default_method(op))
	vm.GetField(L, result_index, "method")
	if text, ok := vm.ToString(L, -1); ok && text != "" {
		delete(spec.method)
		spec.method = strings.clone(text)
	}
	vm.Pop(L)

	vm.GetField(L, result_index, "url")
	if vm.IsNoneOrNil(L, -1) {
		vm.Pop(L)
		vm.GetField(L, result_index, "path")
	}
	if text, ok := vm.ToString(L, -1); ok {
		delete(spec.url)
		spec.url = data_store_expand_template(L, service, op, text, params)
	}
	vm.Pop(L)

	vm.GetField(L, result_index, "contentType")
	if text, ok := vm.ToString(L, -1); ok {
		spec.content_type = strings.clone(text)
	}
	vm.Pop(L)

	vm.GetField(L, result_index, "headers")
	data_store_collect_headers(L, service, op, params, vm.StackTop(L), spec)
	vm.Pop(L)

	vm.GetField(L, result_index, "body")
	delete(spec.body)
	spec.body = data_store_http_body_of(L, service, op, params, vm.StackTop(L))
	vm.Pop(L)
}

data_store_http_resolve_from_function :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	function_ref: i32,
	spec: ^DataStore_Http_Spec,
) -> string {
	vm.PushRegistryReference(L, function_ref)
	data_store_push_backend_request(L, service, op, params)
	ok, call_err := vm.ProtectedCall(L, 1, 1)
	if !ok {
		return call_err
	}
	result_index := vm.StackTop(L)
	if !vm.IsTable(L, result_index) {
		vm.Pop(L)
		return strings.clone(
			"DataStore HTTP backend request functions must return a request table",
		)
	}
	data_store_http_spec_from_call_result(L, service, op, params, result_index, spec)
	vm.Pop(L)
	return ""
}

data_store_http_resolve :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	spec: ^DataStore_Http_Spec,
) -> string {
	schematic := &service.schematic
	spec.method = strings.clone(data_store_backend_default_method(op))
	if params.record != nil && op == .Write {
		encoded, _ := data_store_encode_record(params.record)
		spec.body = encoded
	}

	if schematic.request_ref >= 0 {
		if err := data_store_http_resolve_from_function(
			L,
			service,
			op,
			params,
			schematic.request_ref,
			spec,
		); err != "" {
			return err
		}
	} else if schematic.op_refs[op] >= 0 {
		reference := schematic.op_refs[op]
		vm.PushRegistryReference(L, reference)
		kind := vm.TypeOf(L, -1)
		if kind == .Function {
			vm.Pop(L)
			if err := data_store_http_resolve_from_function(
				L,
				service,
				op,
				params,
				reference,
				spec,
			); err != "" {
				return err
			}
		} else if kind == .String {
			text, _ := vm.ToString(L, -1)
			expanded := data_store_expand_template(L, service, op, text, params)
			vm.Pop(L)
			spec.url = expanded
		} else if kind == .Table {
			table_index := vm.StackTop(L)
			vm.GetField(L, table_index, "method")
			if text, ok := vm.ToString(L, -1); ok && text != "" {
				delete(spec.method)
				spec.method = strings.clone(text)
			}
			vm.Pop(L)
			vm.GetField(L, table_index, "url")
			if vm.IsNoneOrNil(L, -1) {
				vm.Pop(L)
				vm.GetField(L, table_index, "path")
			}
			if text, ok := vm.ToString(L, -1); ok {
				delete(spec.url)
				spec.url = data_store_expand_template(L, service, op, text, params)
			}
			vm.Pop(L)
			vm.GetField(L, table_index, "contentType")
			if text, ok := vm.ToString(L, -1); ok {
				spec.content_type = strings.clone(text)
			}
			vm.Pop(L)
			vm.GetField(L, table_index, "headers")
			data_store_collect_headers(L, service, op, params, vm.StackTop(L), spec)
			vm.Pop(L)
			vm.GetField(L, table_index, "body")
			has_body := !vm.IsNoneOrNil(L, -1)
			custom_body := data_store_http_body_of(L, service, op, params, vm.StackTop(L))
			vm.Pop(L)
			if has_body {
				delete(spec.body)
				spec.body = custom_body
			} else {
				delete(custom_body)
			}
			vm.Pop(L)
		} else {
			vm.Pop(L)
			return fmt.aprintf(
				"DataStore HTTP backend operation %q must be a string, table, or function",
				data_store_backend_op_names[op],
			)
		}
	} else {
		spec.url = data_store_expand_template(
			L,
			service,
			op,
			data_store_backend_default_path(op),
			params,
		)
	}

	if schematic.headers_ref >= 0 {
		vm.PushRegistryReference(L, schematic.headers_ref)
		data_store_collect_headers(L, service, op, params, vm.StackTop(L), spec)
		vm.Pop(L)
	}

	if spec.url == "" {
		return fmt.aprintf(
			"DataStore HTTP backend operation %q produced no URL",
			data_store_backend_op_names[op],
		)
	}
	if !strings.has_prefix(spec.url, "http://") && !strings.has_prefix(spec.url, "https://") {
		if schematic.base_url == "" {
			return fmt.aprintf(
				"DataStore HTTP backend operation %q has no baseUrl",
				data_store_backend_op_names[op],
			)
		}
		base := data_store_expand_template(L, service, op, schematic.base_url, params)
		defer delete(base)
		joined: string
		if strings.has_suffix(base, "/") && strings.has_prefix(spec.url, "/") {
			joined = strings.concatenate({base, spec.url[1:]})
		} else if !strings.has_suffix(base, "/") && !strings.has_prefix(spec.url, "/") {
			joined = strings.concatenate({base, "/", spec.url})
		} else {
			joined = strings.concatenate({base, spec.url})
		}
		delete(spec.url)
		spec.url = joined
	}
	return ""
}

data_store_http_execute :: proc(
	service: ^DataStoreService,
	spec: ^DataStore_Http_Spec,
) -> (
	status: int,
	body: string,
	err: string,
) {
	method, method_ok := http.method_parse(spec.method)
	if !method_ok {
		return 0, "", fmt.aprintf("DataStore HTTP backend has an invalid method %q", spec.method)
	}
	allow_private := http_service_loopback_url(spec.url)
	if model := cast(^DataModel)service.data_model; model != nil {
		if http_object := DataModel_Get_Service(model, "HttpService"); http_object != nil {
			http_service := cast(^HttpService)http_object
			allow_private = allow_private || http_service.allow_private_network
		}
	}
	attempts := 1 + clamp(service.schematic.retries, 0, 5)
	for attempt in 0 ..< attempts {
		req: http_client.Request
		http_client.request_init(&req, method, context.temp_allocator)
		req.public_only = !allow_private
		if service.schematic.timeout_seconds > 0 {
			req.timeout = time.Duration(service.schematic.timeout_seconds * f64(time.Second))
		}
		allocated_keys := make([dynamic]string, 0, 16, context.temp_allocator)
		if len(spec.body) > 0 {
			content_type := spec.content_type != "" ? spec.content_type : "application/json"
			http.headers_set_content_type_string(&req.headers, content_type)
			_, _ = bytes.buffer_write_string(&req.body, spec.body)
		}
		for key, index in spec.header_keys {
			append(&allocated_keys, http.headers_set(&req.headers, key, spec.header_values[index]))
		}

		response, request_err := http_client.request(&req, spec.url, context.temp_allocator)
		if request_err != nil {
			http_client.request_destroy(&req)
			for key in allocated_keys {delete(key, context.temp_allocator)}
			if attempt + 1 < attempts {
				time.sleep(time.Duration(100 * (attempt + 1)) * time.Millisecond)
				continue
			}
			return 0, "", fmt.aprintf("DataStore HTTP backend request failed: %v", request_err)
		}
		status_code := int(response.status)
		response_body, body_allocated, body_err := http_client.response_body(
			&response,
			max_length = HTTP_SCRIPT_MAX_BODY,
			allocator = context.temp_allocator,
		)
		text := ""
		if body_err == nil {
			text = http_service_body_string(response_body)
		}
		cloned := strings.clone(text)
		if body_err == nil {
			http_client.body_destroy(response_body, body_allocated, context.temp_allocator)
		}
		http_client.response_destroy(&response)
		http_client.request_destroy(&req)
		for key in allocated_keys {delete(key, context.temp_allocator)}
		if body_err != nil {
			return status_code, cloned, fmt.aprintf(
				"DataStore HTTP backend could not read the response body: %v",
				body_err,
			)
		}
		if (status_code == 429 || status_code >= 500) && attempt + 1 < attempts {
			delete(cloned)
			time.sleep(time.Duration(100 * (attempt + 1)) * time.Millisecond)
			continue
		}
		return status_code, cloned, ""
	}
	return 0, "", strings.clone("DataStore HTTP backend request failed")
}

data_store_http_perform :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
) -> (
	status: int,
	body: string,
	err: string,
) {
	spec: DataStore_Http_Spec
	defer data_store_http_spec_free(&spec)
	if resolve_err := data_store_http_resolve(L, service, op, params, &spec); resolve_err != "" {
		data_store_http_spec_free(&spec)
		return 0, "", resolve_err
	}
	return data_store_http_execute(service, &spec)
}

data_store_wire_text_of :: proc(value: json.Value) -> string {
	#partial switch node in value {
	case json.String:
		return strings.clone(string(node))
	case:
		data, marshal_err := json.marshal(
			value,
			json.Marshal_Options{spec = .JSON},
			context.temp_allocator,
		)
		if marshal_err != nil {return strings.clone("null")}
		return strings.clone(string(data))
	}
}

data_store_wire_number_of :: proc(object: json.Object, names: []string) -> (f64, bool) {
	for name in names {
		node, ok := object[name]
		if !ok {continue}
		#partial switch number in node {
		case json.Float:
			return f64(number), true
		case json.Integer:
			return f64(number), true
		}
	}
	return 0, false
}

data_store_wire_bool_of :: proc(object: json.Object, names: []string) -> (bool, bool) {
	for name in names {
		node, ok := object[name]
		if !ok {continue}
		#partial switch flag in node {
		case json.Boolean:
			return bool(flag), true
		}
	}
	return false, false
}

data_store_record_from_wire_object :: proc(object: json.Object) -> (DataStore_Record, bool) {
	record: DataStore_Record
	if node, ok := object["key"]; ok {
		#partial switch key in node {
		case json.String:
			record.key = strings.clone(string(key))
		}
	}
	if node, ok := object["value"]; ok {
		record.value = data_store_wire_text_of(node)
	} else {
		record.value = strings.clone("null")
	}
	if number, ok := data_store_wire_number_of(object, {"version"}); ok {
		record.version = i64(number)
	}
	if number, ok := data_store_wire_number_of(object, {"created_time", "createdTime"}); ok {
		record.created_time = number
	}
	if number, ok := data_store_wire_number_of(object, {"updated_time", "updatedTime"}); ok {
		record.updated_time = number
	}
	if node, ok := object["metadata"]; ok {
		record.metadata = data_store_wire_text_of(node)
	} else {
		record.metadata = strings.clone("{}")
	}
	if node, ok := object["user_ids"]; ok {
		record.user_ids = data_store_wire_text_of(node)
	} else if node, ok := object["userIds"]; ok {
		record.user_ids = data_store_wire_text_of(node)
	} else {
		record.user_ids = strings.clone("[]")
	}
	if number, ok := data_store_wire_number_of(object, {"sort_value", "sortValue"}); ok {
		record.sort_value = number
		record.has_sort = true
	}
	if flag, ok := data_store_wire_bool_of(object, {"has_sort", "hasSort"}); ok {
		record.has_sort = flag
	}
	if !record.has_sort {
		if sort_value, ok := data_store_value_sort_value(record.value); ok {
			record.sort_value = sort_value
			record.has_sort = true
		}
	}
	return record, true
}

data_store_parse_wire_records :: proc(body: string) -> ([dynamic]DataStore_Record, bool) {
	parsed, parse_err := json.parse_string(
		body,
		parse_integers = false,
		allocator = context.temp_allocator,
	)
	if parse_err != nil {return nil, false}
	defer json.destroy_value(parsed, context.temp_allocator)
	records := make([dynamic]DataStore_Record, 0, 16)
	append_wire_array :: proc(array: json.Array, records: ^[dynamic]DataStore_Record) {
		for item in array {
			#partial switch node in item {
			case json.Object:
				record, _ := data_store_record_from_wire_object(node)
				append(records, record)
			}
		}
	}
	#partial switch root in parsed {
	case json.Array:
		append_wire_array(root, &records)
	case json.Object:
		for field in ([?]string{"entries", "records", "results", "items", "data"}) {
			if node, ok := root[field]; ok {
				#partial switch array in node {
				case json.Array:
					append_wire_array(array, &records)
					return records, true
				}
			}
		}
		record, _ := data_store_record_from_wire_object(root)
		append(&records, record)
		return records, true
	case:
		delete(records)
		return nil, false
	}
	return records, true
}

data_store_http_status_error :: proc(
	op: DataStore_Backend_Op,
	status: int,
	body: string,
) -> string {
	snippet := body
	if len(snippet) > 200 {snippet = snippet[:200]}
	return fmt.aprintf(
		"DataStore HTTP backend operation %q failed with HTTP %d: %s",
		data_store_backend_op_names[op],
		status,
		snippet,
	)
}

data_store_http_call_parse :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
	status: int,
	body: string,
) -> (
	handled: bool,
	err: string,
) {
	reference := service.schematic.parse_refs[op]
	if reference < 0 {return false, ""}
	vm.PushRegistryReference(L, reference)
	vm.NewTable(L, 0, 3)
	vm.PushNumber(L, f64(status))
	vm.SetField(L, -2, "status")
	vm.PushString(L, body)
	vm.SetField(L, -2, "Body")
	vm.PushString(L, body)
	vm.SetField(L, -2, "body")
	parsed, parse_err := json.parse_string(
		body,
		parse_integers = false,
		allocator = context.temp_allocator,
	)
	if parse_err == nil {
		http_push_json_value(L, parsed)
		json.destroy_value(parsed, context.temp_allocator)
	} else {
		vm.PushNil(L)
	}
	vm.SetField(L, -2, "json")
	data_store_push_backend_request(L, service, op, params)
	ok, call_err := vm.ProtectedCall(L, 2, 2)
	if !ok {
		return true, call_err
	}
	return true, ""
}

data_store_http_parse_error_result :: proc(L: ^vm.State) -> string {
	if text, ok := vm.ToString(L, -1); ok && text != "" {
		return strings.clone(text)
	}
	if text, ok := vm.ToString(L, vm.StackTop(L) - 1); ok && text != "" {
		return strings.clone(text)
	}
	return ""
}

data_store_http_callbacks_configured :: proc(service: ^DataStoreService) -> bool {
	schematic := &service.schematic
	if schematic.request_ref >= 0 || schematic.headers_ref >= 0 || schematic.encode_key_ref >= 0 {
		return true
	}
	for reference in schematic.op_refs {if reference >= 0 {return true}}
	for reference in schematic.parse_refs {if reference >= 0 {return true}}
	return false
}

data_store_http_thread_error :: proc(L: ^vm.State, service: ^DataStoreService) -> string {
	if L != nil {return ""}
	if data_store_http_callbacks_configured(service) {
		return strings.clone(
			"DataStore HTTP backend schematic callbacks cannot run on this thread",
		)
	}
	return ""
}

data_store_http_read_record :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
) -> (
	record: DataStore_Record,
	found: bool,
	err: string,
) {
	if thread_err := data_store_http_thread_error(L, service); thread_err != "" {
		return DataStore_Record{}, false, thread_err
	}
	status, body, transport_err := data_store_http_perform(L, service, op, params)
	defer delete(body)
	if transport_err != "" {return DataStore_Record{}, false, transport_err}

	handled, parse_err := data_store_http_call_parse(L, service, op, params, status, body)
	if parse_err != "" {return DataStore_Record{}, false, parse_err}
	if handled {
		defer vm.Pop(L, 2)
		if message := data_store_http_parse_error_result(L); message != "" {
			return DataStore_Record{}, false, message
		}
		if vm.IsNoneOrNil(L, -2) || vm.IsBoolean(L, -2) && !vm.ArgBoolean(L, -2) {
			return DataStore_Record{}, false, ""
		}
		parsed_record, record_err := data_store_record_from_lua(L, -2, params.key)
		if record_err != "" {return DataStore_Record{}, false, record_err}
		return parsed_record, true, ""
	}

	if status == service.schematic.not_found_status {
		return DataStore_Record{}, false, ""
	}
	if status < 200 || status >= 300 {
		return DataStore_Record{}, false, data_store_http_status_error(op, status, body)
	}
	records, ok := data_store_parse_wire_records(body)
	if !ok || len(records) == 0 {
		data_store_free_records(&records)
		return DataStore_Record{}, false, strings.clone("DataStore HTTP backend returned an unreadable record")
	}
	record = records[0]
	for &extra in records[1:] {
		data_store_free_record(&extra)
	}
	delete(records)
	if record.key == "" {record.key = strings.clone(params.key)}
	return record, true, ""
}

data_store_http_op_only :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
) -> string {
	if thread_err := data_store_http_thread_error(L, service); thread_err != "" {
		return thread_err
	}
	status, body, transport_err := data_store_http_perform(L, service, op, params)
	defer delete(body)
	if transport_err != "" {return transport_err}

	handled, parse_err := data_store_http_call_parse(L, service, op, params, status, body)
	if parse_err != "" {return parse_err}
	if handled {
		defer vm.Pop(L, 2)
		if message := data_store_http_parse_error_result(L); message != "" {
			return message
		}
		if vm.IsBoolean(L, -2) && !vm.ArgBoolean(L, -2) {
			return fmt.aprintf(
				"DataStore HTTP backend operation %q failed with HTTP %d",
				data_store_backend_op_names[op],
				status,
			)
		}
		return ""
	}
	if status == service.schematic.not_found_status {return ""}
	if status < 200 || status >= 300 {
		return data_store_http_status_error(op, status, body)
	}
	return ""
}

data_store_http_write :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	params: ^DataStore_Backend_Params,
) -> string {
	return data_store_http_op_only(L, service, .Write, params)
}

data_store_http_list_records :: proc(
	L: ^vm.State,
	service: ^DataStoreService,
	op: DataStore_Backend_Op,
	params: ^DataStore_Backend_Params,
) -> (
	records: [dynamic]DataStore_Record,
	err: string,
) {
	if thread_err := data_store_http_thread_error(L, service); thread_err != "" {
		return nil, thread_err
	}
	status, body, transport_err := data_store_http_perform(L, service, op, params)
	defer delete(body)
	if transport_err != "" {return nil, transport_err}

	handled, parse_err := data_store_http_call_parse(L, service, op, params, status, body)
	if parse_err != "" {return nil, parse_err}
	if handled {
		defer vm.Pop(L, 2)
		if message := data_store_http_parse_error_result(L); message != "" {
			return nil, message
		}
		records = make([dynamic]DataStore_Record, 0, 16)
		if vm.IsTable(L, -2) {
			array_index := vm.StackTop(L) - 1
			for item_index in 1 ..= vm.RawLen(L, array_index) {
				_ = vm.RawGetIndex(L, array_index, item_index)
				record, record_err := data_store_record_from_lua(L, vm.StackTop(L), params.key)
				vm.Pop(L)
				if record_err != "" {
					data_store_free_records(&records)
					return nil, record_err
				}
				append(&records, record)
			}
		}
		return records, ""
	}

	if status == service.schematic.not_found_status {
		return nil, ""
	}
	if status < 200 || status >= 300 {
		return nil, data_store_http_status_error(op, status, body)
	}
	parsed_records, ok := data_store_parse_wire_records(body)
	if !ok {
		return nil, strings.clone("DataStore HTTP backend returned an unreadable list")
	}
	return parsed_records, ""
}
