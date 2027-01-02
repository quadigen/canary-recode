package luau

import tracy "../util/odin-tracy"
import "core:strings"
import "core:unicode/utf8"

import luauh "luauh"

State :: luauh.lua_State
CFunction :: luauh.lua_CFunction


MULTIPLE_RESULTS :: -1

Compile_Options :: struct {
	optimization_level: i32,
	debug_level:        i32,
	type_info_level:    i32,
	coverage_level:     i32,
	vector_precision:   i32,
	native_code:        bool,
}

VM :: struct {
	L:                     ^State,
	compile_options:       Compile_Options,
	native_code_available: bool,
	loader:                ^State,
	loader_ref:            i32,
}


VECTOR_LIBRARY :: cstring("Vector3")
VECTOR_CONSTRUCTOR :: cstring("new")
VECTOR_TYPE :: cstring("Vector3")


ALWAYS_MUTABLE_GLOBALS := [?]cstring {
	"script",
	"plugin",
	"shared",
	"game",
	"workspace",
	"Game",
	"Workspace",
}


prepare_import_environment :: proc(vm: ^VM) -> [^]cstring {
	loader := vm.loader
	names := make([dynamic]cstring, 0, 64, context.temp_allocator)
	for name in ALWAYS_MUTABLE_GLOBALS {append(&names, name)}

	luauh.lua_settop(loader, 0)
	luauh.lua_pushthread(loader)
	luauh.lua_createtable(loader, 0, 128)
	luauh.lua_xpush(vm.L, loader, luauh.LUA_GLOBALSINDEX)
	luauh.lua_pushnil(loader)
	for luauh.lua_next(loader, 3) != 0 {
		if Value_Type(luauh.lua_type(loader, -2)) == .String {
			stable, mutable_members: bool
			#partial switch Value_Type(luauh.lua_type(loader, -1)) {
			case .Function:
				stable = true
			case .Table:
				readonly := luauh.lua_getreadonly(loader, -1) != 0
				stable = readonly
				mutable_members = !readonly
			case .Userdata, .LightUserdata:
				stable = true
				mutable_members = true
			case .Nil, .Boolean, .Number, .Integer, .Vector, .String:
			case:
				mutable_members = true
			}
			if mutable_members {
				length: uintptr
				key := luauh.lua_tolstring(loader, -2, &length)
				append(&names, strings.clone_to_cstring(string(key), context.temp_allocator))
			}
			if stable {
				luauh.lua_pushvalue(loader, -2)
				luauh.lua_pushvalue(loader, -2)
				luauh.lua_rawset(loader, 2)
			}
		}
		luauh.lua_settop(loader, -2)
	}
	luauh.lua_settop(loader, 2)
	luauh.lua_setsafeenv(loader, 2, 1)
	_ = luauh.lua_setfenv(loader, 1)
	luauh.lua_settop(loader, 0)
	append(&names, nil)
	return raw_data(names)
}


SetSafeEnvironment :: proc(L: ^State, index: int, enabled: bool) {
	luauh.lua_setsafeenv(L, i32(index), enabled ? 1 : 0)
}

Value_Type :: enum i32 {
	None          = -1,
	Nil           = 0,
	Boolean       = 1,
	LightUserdata = 2,
	Number        = 3,
	Integer       = 4,
	Vector        = 13,
	String        = 5,
	Table         = 6,
	Function      = 7,
	Userdata      = 8,
	Thread        = 9,
	Buffer        = 10,
	Class         = 11,
	Object        = 12,
}

Userdata_Get_Proc :: proc(L: ^State, value, ctx: rawptr, key: string) -> bool
Userdata_Set_Proc :: proc(L: ^State, value, ctx: rawptr, key: string, value_index: int) -> bool
Userdata_Namecall_Proc :: proc(
	L: ^State,
	value, ctx: rawptr,
	method: string,
) -> (
	result_count: i32,
	handled: bool,
)
Userdata_String_Proc :: proc(value, ctx: rawptr) -> string
Userdata_Destroy_Proc :: proc(value, ctx: rawptr)
Userdata_Binary_Proc :: proc(L: ^State, value, ctx: rawptr, self_index, other_index: int) -> bool
Userdata_Unary_Proc :: proc(L: ^State, value, ctx: rawptr) -> bool
Userdata_Equal_Proc :: proc(value, other, ctx: rawptr) -> bool
Userdata_Raw_Proc :: proc(L: ^State, value, ctx: rawptr) -> i32

Userdata_Binding :: struct {
	name:         string,
	tag:          i32,
	ctx:          rawptr,
	owner:        rawptr,
	get:          Userdata_Get_Proc,
	set:          Userdata_Set_Proc,
	namecall:     Userdata_Namecall_Proc,
	// Runs instead of a plain return when a method yielded and is resumed.
	continuation: luauh.lua_Continuation,
	string:       Userdata_String_Proc,
	destroy:      Userdata_Destroy_Proc,
	add:          Userdata_Binary_Proc,
	subtract:     Userdata_Binary_Proc,
	multiply:     Userdata_Binary_Proc,
	divide:       Userdata_Binary_Proc,
	negate:       Userdata_Unary_Proc,
	equal:        Userdata_Equal_Proc,
	index_raw:    Userdata_Raw_Proc,
	newindex_raw: Userdata_Raw_Proc,
	length:       Userdata_Raw_Proc,
	iterate:      Userdata_Raw_Proc,
	track_values: bool,
	values:       [dynamic]^Userdata_Header,
}

Userdata_Header :: struct {
	value:   rawptr,
	binding: ^Userdata_Binding,
}

NATIVE_USERDATA_TAG :: 42
NATIVE_USERDATA_MAX_TAG :: 127

Struct_Field_Kind :: enum {
	Nil,
	Number,
	Integer,
	Boolean,
	String,
	Function,
}

Struct_Field :: struct {
	name:         string,
	kind:         Struct_Field_Kind,
	number:       f64,
	integer:      i64,
	boolean:      bool,
	string_value: string,
	function:     CFunction,
}

New :: proc(open_libraries := true) -> VM {
	L := luauh.luaL_newstate()
	if L == nil {
		panic("Failed to create Luau VM")
	}


	InitializeThreadSecurity(L)

	if open_libraries {

		luauh.luaL_openlibs(L)
		install_debug_compatibility(L)
		install_utf8_compatibility(L)


		luauh.lua_pushnil(L)
		luauh.lua_setfield(L, luauh.LUA_GLOBALSINDEX, "os")
		if Value_Type(luauh.lua_getfield(L, luauh.LUA_REGISTRYINDEX, "_LOADED")) == .Table {
			luauh.lua_pushnil(L)
			luauh.lua_setfield(L, -2, "os")
		}
		luauh.lua_settop(L, -2)


		libraries := [8]cstring {
			"math",
			"string",
			"table",
			"coroutine",
			"utf8",
			"bit32",
			"debug",
			"buffer",
		}
		for library in libraries {
			if Value_Type(luauh.lua_getfield(L, luauh.LUA_GLOBALSINDEX, library)) == .Table {
				luauh.lua_setreadonly(L, -1, 1)
			}
			luauh.lua_settop(L, -2)
		}


		if Value_Type(luauh.lua_getfield(L, luauh.LUA_GLOBALSINDEX, "getmetatable")) == .Function {
			PushString(L, "")
			if luauh.lua_pcall(L, 1, 1, 0) == 0 {
				if Value_Type(luauh.lua_type(L, -1)) == .Table {
					luauh.lua_setreadonly(L, -1, 1)
				}
			}
		}
		luauh.lua_settop(L, -2)
	}

	install_shared_script_globals(L)
	Debugger_Init(L)

	loader := luauh.lua_newthread(L)
	loader_ref := luauh.lua_ref(L, -1)
	luauh.lua_settop(L, -2)

	native_code_available := false
	when ODIN_OS != .JS {
		if luauh.luau_codegen_supported() != 0 && !native_code_disabled_by_env() {
			luauh.luau_codegen_create(L)
			native_code_available = true
		}
	}

	return VM {
		L = L,
		compile_options = Compile_Options {
			optimization_level = 2,
			debug_level = 1,
			type_info_level = 1,
			vector_precision = 1,
			native_code = true,
		},
		native_code_available = native_code_available,
		loader = loader,
		loader_ref = loader_ref,
	}
}

install_shared_script_globals :: proc(L: ^State) {


	luauh.lua_createtable(L, 0, 0)
	luauh.lua_createtable(L, 0, 2)
	luauh.lua_pushvalue(L, luauh.LUA_GLOBALSINDEX)
	luauh.lua_setfield(L, -2, "__index")
	luauh.lua_pushboolean(L, 0)
	luauh.lua_setfield(L, -2, "__metatable")
	luauh.lua_setreadonly(L, -1, 1)
	_ = luauh.lua_setmetatable(L, -2)
	luauh.lua_setfield(L, luauh.LUA_GLOBALSINDEX, "_G")
}

install_utf8_compatibility :: proc(L: ^State) {
	if GetGlobal(L, "utf8") == .Table {
		PushFunction(L, "graphemes", utf8_graphemes, 0)
		SetField(L, -2, "graphemes")
	}
	Pop(L)
}

utf8_graphemes :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	value, ok := ToString(L, 1)
	if !ok {return RaiseError(L, "utf8.graphemes expects a string")}
	if !utf8.valid_string(value) {return RaiseError(L, "invalid UTF-8 code")}
	PushValue(L, 1)
	NewTable(L, 1, 0)
	PushInteger(L, 1)
	RawSetIndex(L, -2, 1)
	PushFunction(L, "graphemeIterator", utf8_graphemes_next, 2)
	return 1
}

utf8_graphemes_next :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	value, ok := ToString(L, int(UpvalueIndex(1)))
	if !ok {return 0}
	RawGetIndex(L, int(UpvalueIndex(2)), 1)
	start := int(ArgInteger(L, -1))
	Pop(L)
	if start <= 0 || start > len(value) {return 0}
	iterator := utf8.decode_grapheme_iterator_make(value[start - 1:])
	grapheme, _, valid := utf8.decode_grapheme_iterate(&iterator)
	if !valid || len(grapheme) == 0 {return 0}
	last := start + len(grapheme) - 1
	PushInteger(L, i64(last + 1))
	RawSetIndex(L, int(UpvalueIndex(2)), 1)
	PushNumber(L, f64(start))
	PushNumber(L, f64(last))
	return 2
}

install_debug_compatibility :: proc(L: ^State) {
	if GetGlobal(L, "debug") == .Table {
		PushFunction(L, "setmemorycategory", debug_set_memory_category, 0)
		SetField(L, -2, "setmemorycategory")
		PushFunction(L, "resetmemorycategory", debug_reset_memory_category, 0)
		SetField(L, -2, "resetmemorycategory")
		PushFunction(L, "profilebegin", debug_profile_begin, 0)
		SetField(L, -2, "profilebegin")
		PushFunction(L, "profileend", debug_profile_end, 0)
		SetField(L, -2, "profileend")
	}
	Pop(L)
}

debug_set_memory_category :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	name := ArgString(L, 1)
	hash: u32 = 2166136261
	for byte in transmute([]u8)name {
		hash = (hash ~ u32(byte)) * 16777619
	}

	luauh.lua_setmemcat(L, i32(hash % 255) + 1)
	return 0
}

debug_reset_memory_category :: proc "c" (L: ^State) -> i32 {
	luauh.lua_setmemcat(L, 0)
	return 0
}


debug_profile_begin :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	_ = ArgString(L, 1)
	return 0
}

debug_profile_end :: proc "c" (L: ^State) -> i32 {
	return 0
}

@(thread_local)
closing: bool

Is_Closing :: proc() -> bool {
	return closing
}

Close :: proc(vm: ^VM) {
	if vm == nil || vm.L == nil {
		return
	}

	previously_closing := closing
	closing = true
	defer closing = previously_closing
	Debugger_Shutdown(vm.L)
	ShutdownThreadSecurity(vm.L)
	luauh.lua_close(vm.L)
	vm.L = nil
}

RawState :: proc(vm: ^VM) -> ^State {
	assert_open(vm)
	return vm.L
}

assert_open :: proc(vm: ^VM) {
	if vm == nil || vm.L == nil {
		panic("Luau VM is closed")
	}
}


set_global_from_stack :: proc(vm: ^VM, name: string) {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)

	luauh.lua_setfield(vm.L, luauh.LUA_GLOBALSINDEX, c_name)
}

SetGlobalFromStack :: proc(vm: ^VM, name: string) {
	assert_open(vm)
	set_global_from_stack(vm, name)
}

GetGlobal :: proc(L: ^State, name: string) -> Value_Type {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	return Value_Type(luauh.lua_getfield(L, luauh.LUA_GLOBALSINDEX, c_name))
}

SetGlobal :: proc(L: ^State, name: string) {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	luauh.lua_setfield(L, luauh.LUA_GLOBALSINDEX, c_name)
}

push_struct_field :: proc(L: ^State, field: Struct_Field) {
	switch field.kind {
	case .Nil:
		luauh.lua_pushnil(L)

	case .Number:
		luauh.lua_pushnumber(L, field.number)

	case .Integer:
		luauh.lua_pushinteger64(L, field.integer)

	case .Boolean:
		value: i32 = 0
		if field.boolean {
			value = 1
		}

		luauh.lua_pushboolean(L, value)

	case .String:
		value := strings.clone_to_cstring(field.string_value)
		defer delete(value)

		luauh.lua_pushlstring(L, value, uintptr(len(field.string_value)))

	case .Function:
		debug_name := strings.clone_to_cstring(field.name)
		defer delete(debug_name)

		luauh.lua_pushcclosurek(L, field.function, debug_name, 0, nil)
	}
}


AddGlobal_Number :: proc(vm: ^VM, name: string, value: f64) {
	assert_open(vm)

	luauh.lua_pushnumber(vm.L, value)
	set_global_from_stack(vm, name)
}

AddGlobal_Integer :: proc(vm: ^VM, name: string, value: int) {
	assert_open(vm)

	luauh.lua_pushinteger64(vm.L, i64(value))
	set_global_from_stack(vm, name)
}

AddGlobal_Boolean :: proc(vm: ^VM, name: string, value: bool) {
	assert_open(vm)

	raw_value: i32 = 0
	if value {
		raw_value = 1
	}

	luauh.lua_pushboolean(vm.L, raw_value)
	set_global_from_stack(vm, name)
}

AddGlobal_String :: proc(vm: ^VM, name: string, value: string) {
	assert_open(vm)

	c_value := strings.clone_to_cstring(value)
	defer delete(c_value)

	luauh.lua_pushstring(vm.L, c_value)
	set_global_from_stack(vm, name)
}

Field_Number :: proc(name: string, value: f64) -> Struct_Field {
	return Struct_Field{name = name, kind = .Number, number = value}
}

Field_Integer :: proc(name: string, value: int) -> Struct_Field {
	return Struct_Field{name = name, kind = .Integer, integer = i64(value)}
}

Field_Boolean :: proc(name: string, value: bool) -> Struct_Field {
	return Struct_Field{name = name, kind = .Boolean, boolean = value}
}

Field_String :: proc(name: string, value: string) -> Struct_Field {
	return Struct_Field{name = name, kind = .String, string_value = value}
}

Field_Function :: proc(name: string, value: CFunction) -> Struct_Field {
	return Struct_Field{name = name, kind = .Function, function = value}
}

Field_Nil :: proc(name: string) -> Struct_Field {
	return Struct_Field{name = name, kind = .Nil}
}

Field :: proc {
	Field_Number,
	Field_Integer,
	Field_Boolean,
	Field_String,
	Field_Function,
	Field_Nil,
}

AddGlobal_Nil :: proc(vm: ^VM, name: string) {
	assert_open(vm)

	luauh.lua_pushnil(vm.L)
	set_global_from_stack(vm, name)
}

AddGlobal_Function :: proc(vm: ^VM, name: string, fn: CFunction) {
	assert_open(vm)

	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)


	luauh.lua_pushcclosurek(vm.L, fn, c_name, 0, nil)

	set_global_from_stack(vm, name)
}

AddGlobal :: proc {
	AddGlobal_Number,
	AddGlobal_Integer,
	AddGlobal_Boolean,
	AddGlobal_String,
	AddGlobal_Nil,
	AddGlobal_Function,
}

AddFunction :: AddGlobal_Function

RemoveGlobal :: proc(vm: ^VM, name: string) {
	AddGlobal_Nil(vm, name)
}


GetGlobalNumber :: proc(vm: ^VM, name: string) -> (value: f64, ok: bool) {
	assert_open(vm)

	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)

	luauh.lua_getfield(vm.L, luauh.LUA_GLOBALSINDEX, c_name)

	is_number: i32
	value = luauh.lua_tonumberx(vm.L, -1, &is_number)


	luauh.lua_settop(vm.L, -2)

	return value, is_number != 0
}


ArgNumber :: proc(L: ^State, index: int) -> f64 {
	return luauh.luaL_checknumber(L, i32(index))
}

ArgInteger :: proc(L: ^State, index: int) -> i64 {
	return luauh.luaL_checkinteger64(L, i32(index))
}

ArgBoolean :: proc(L: ^State, index: int) -> bool {
	return luauh.luaL_checkboolean(L, i32(index)) != 0
}

SetCompileOptions :: proc(vm: ^VM, options: Compile_Options) {
	assert_open(vm)
	vm.compile_options = options
}

SetNativeCode :: proc(vm: ^VM, enabled: bool) {
	vm.compile_options.native_code = enabled
}

SetOptimizationLevel :: proc(vm: ^VM, level: i32) {
	assert(level >= 0 && level <= 2)
	vm.compile_options.optimization_level = level
}

SetDebugLevel :: proc(vm: ^VM, level: i32) {
	assert(level >= 0 && level <= 2)
	vm.compile_options.debug_level = level
}

SetTypeInfoLevel :: proc(vm: ^VM, level: i32) {
	assert(level >= 0 && level <= 1)
	vm.compile_options.type_info_level = level
}

SetCoverageLevel :: proc(vm: ^VM, level: i32) {
	assert(level >= 0 && level <= 2)
	vm.compile_options.coverage_level = level
}

SetVectorPrecision :: proc(vm: ^VM, use_f64: bool) {
	vm.compile_options.vector_precision = use_f64 ? 1 : 0
}

ArgString :: proc(L: ^State, index: int) -> string {
	size: uintptr

	ptr := luauh.luaL_checklstring(L, i32(index), &size)

	return strings.string_from_ptr(cast(^u8)ptr, int(size))
}

AddStruct :: proc(vm: ^VM, name: string, fields: ..Struct_Field) {
	assert_open(vm)

	luauh.lua_createtable(vm.L, 0, i32(len(fields)))

	for field in fields {
		push_struct_field(vm.L, field)

		field_name := strings.clone_to_cstring(field.name)

		luauh.lua_setfield(vm.L, -2, field_name)

		delete(field_name)
	}

	set_global_from_stack(vm, name)
}

ClearYieldedValues :: proc(thread: ^State) {
	luauh.lua_settop(thread, 0)
}

IsThread :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Thread
}

PushNumber :: proc(L: ^State, value: f64) {
	luauh.lua_pushnumber(L, value)
}

PushInteger :: proc(L: ^State, value: i64) {
	luauh.lua_pushinteger64(L, value)
}

PushBoolean :: proc(L: ^State, value: bool) {
	raw_value: i32 = 0
	if value {
		raw_value = 1
	}

	luauh.lua_pushboolean(L, raw_value)
}

PushString :: proc(L: ^State, value: string) {
	PushBytes(L, transmute([]u8)value)
}

PushBytes :: proc(L: ^State, value: []u8) {
	if len(value) == 0 {
		luauh.lua_pushstring(L, "")
		return
	}

	luauh.lua_pushlstring(L, cstring(raw_data(value)), uintptr(len(value)))
}

PushNil :: proc(L: ^State) {
	luauh.lua_pushnil(L)
}

PushVector3 :: proc(L: ^State, x, y, z: f64) {
	luauh.lua_pushvector(L, x, y, z)
}

PushValue :: proc(L: ^State, index: int) {
	luauh.lua_pushvalue(L, i32(index))
}


Remove :: proc(L: ^State, index: int) {
	luauh.lua_remove(L, i32(index))
}

RebindUserdata :: proc(L: ^State, index: int, binding: ^Userdata_Binding) -> bool {
	header := userdata_header(L, index)
	if header == nil ||
	   binding == nil ||
	   header.binding == nil ||
	   header.binding.name != binding.name {
		return false
	}
	header.binding = binding
	return true
}

PushLightUserdata :: proc(L: ^State, value: rawptr, tag: i32 = 0) {
	luauh.lua_pushlightuserdatatagged(L, value, tag)
}

PushFunction :: proc(L: ^State, name: string, function: CFunction, upvalue_count: int = 0) {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	luauh.lua_pushcclosurek(L, function, c_name, i32(upvalue_count), nil)
}


PushFunctionWithContinuation :: proc(
	L: ^State,
	name: string,
	function: CFunction,
	continuation: luauh.lua_Continuation,
	upvalue_count: int = 0,
) {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	luauh.lua_pushcclosurek(L, function, c_name, i32(upvalue_count), continuation)
}

UpvalueIndex :: proc(index: int) -> i32 {
	return luauh.LUA_GLOBALSINDEX - i32(index)
}

UpvaluePointer :: proc(L: ^State, index: int = 1) -> rawptr {
	return luauh.lua_tolightuserdata(L, UpvalueIndex(index))
}

ArgVector3 :: proc(L: ^State, index: int) -> (x, y, z: f64) {
	value := luauh.luaL_checkvector(L, i32(index))
	components := cast([^]f64)value
	return components[0], components[1], components[2]
}

StackTop :: proc(L: ^State) -> int {
	return int(luauh.lua_gettop(L))
}

SetStackTop :: proc(L: ^State, index: int) {
	luauh.lua_settop(L, i32(index))
}

Pop :: proc(L: ^State, count: int = 1) {
	if count > 0 {
		luauh.lua_settop(L, -i32(count) - 1)
	}
}

NewThread :: proc(L: ^State) -> ^State {
	if L == nil {return nil}
	thread := luauh.lua_newthread(L)
	if thread != nil {


		luauh.lua_createtable(L, 0, 1)
		luauh.lua_createtable(L, 0, 2)
		luauh.lua_createtable(L, 0, 0)
		luauh.lua_createtable(L, 0, 2)
		luauh.lua_pushvalue(L, luauh.LUA_GLOBALSINDEX)
		luauh.lua_setfield(L, -2, "__index")
		luauh.lua_pushboolean(L, 0)
		luauh.lua_setfield(L, -2, "__metatable")
		luauh.lua_setreadonly(L, -1, 1)
		_ = luauh.lua_setmetatable(L, -2)


		luauh.lua_pushvalue(L, -1)
		luauh.lua_setfield(L, -3, "__index")
		luauh.lua_setfield(L, -3, "_G")
		luauh.lua_pushboolean(L, 0)
		luauh.lua_setfield(L, -2, "__metatable")
		luauh.lua_setreadonly(L, -1, 1)
		_ = luauh.lua_setmetatable(L, -2)


		luauh.lua_setsafeenv(L, -1, 1)
		_ = luauh.lua_setfenv(L, -2)
	}
	return thread
}

ThreadFromArgument :: proc(L: ^State, index: int) -> ^State {
	return luauh.lua_tothread(L, i32(index))
}

PushCurrentThread :: proc(L: ^State) {
	_ = luauh.lua_pushthread(L)
}

CopyValueToThread :: proc(from, to: ^State, index: int) {
	luauh.lua_xpush(from, to, i32(index))
}

IsYieldable :: proc(L: ^State) -> bool {
	return luauh.lua_isyieldable(L) != 0
}

YieldThread :: proc(L: ^State, result_count: int = 0) -> i32 {
	return luauh.lua_yield(L, i32(result_count))
}

thread_is_dead :: proc(thread: ^State, argument_count: int) -> bool {
	if luauh.lua_status(thread) != 0 || int(luauh.lua_gettop(thread)) > argument_count {return false}
	main := luauh.lua_mainthread(thread)
	if thread == main {return false}
	#partial switch ThreadStatus(main, thread) {
	case .Suspended, .Finished:
		return true
	}
	return false
}

CloseThread :: proc(thread: ^State) {
	if thread == nil {return}
	main := luauh.lua_mainthread(thread)
	if thread == main || ThreadStatus(main, thread) != .Suspended {return}
	Debugger_ForgetThread(thread)
	luauh.lua_resetthread(thread)
}

ResumeThread :: proc(
	thread, from: ^State,
	argument_count: int = 0,
) -> (
	finished, yielded: bool,
	err: string,
) {
	if ScriptRun_Ended(ThreadScriptRun(thread)) {
		Debugger_ForgetThread(thread)
		return true, false, ""
	}
	if thread_is_dead(thread, argument_count) {
		luauh.lua_settop(thread, 0)
		return true, false, ""
	}
	status := luauh.lua_Status(luauh.lua_resume(thread, from, i32(argument_count)))
	#partial switch status {
	case .OK:
		Debugger_ForgetThread(thread)
		luauh.lua_resetthread(thread)
		return true, false, ""
	case .YIELD, .BREAK:
		return false, true, ""
	case:
		err = get_stack_error(thread)
		Debugger_ForgetThread(thread)
		luauh.lua_resetthread(thread)
		return false, false, err
	}
}

ClearStack :: proc(L: ^State) {
	luauh.lua_settop(L, 0)
}


ResumeThreadTraceback :: proc(
	thread, from: ^State,
	argument_count: int = 0,
	raise := false,
) -> (
	finished, yielded: bool,
	err: string,
	traceback: string,
) {
	if ScriptRun_Ended(ThreadScriptRun(thread)) {
		Debugger_ForgetThread(thread)
		return true, false, "", ""
	}
	if thread_is_dead(thread, argument_count) {
		luauh.lua_settop(thread, 0)
		return true, false, "", ""
	}
	status: luauh.lua_Status
	if raise {
		status = luauh.lua_Status(luauh.lua_resumeerror(thread, from))
	} else {
		status = luauh.lua_Status(luauh.lua_resume(thread, from, i32(argument_count)))
	}
	#partial switch status {
	case .OK:
		Debugger_ForgetThread(thread)
		luauh.lua_resetthread(thread)
		return true, false, "", ""
	case .YIELD, .BREAK:
		return false, true, "", ""
	case:
		err = get_stack_error(thread)
		traceback = Traceback(thread, err)
		Debugger_ForgetThread(thread)
		luauh.lua_resetthread(thread)
		return false, false, err, traceback
	}
}

PushGlobals :: proc(L: ^State) {
	luauh.lua_pushvalue(L, luauh.LUA_GLOBALSINDEX)
}

SetMetatable :: proc(L: ^State, index: int) -> bool {
	return luauh.lua_setmetatable(L, i32(index)) != 0
}

SetReadonly :: proc(L: ^State, index: int, readonly: bool) {
	luauh.lua_setreadonly(L, i32(index), 1 if readonly else 0)
}

SetFunctionEnvironment :: proc(L: ^State, function_index: int) -> bool {
	return luauh.lua_setfenv(L, i32(function_index)) != 0
}

ProtectedCall :: proc(
	L: ^State,
	argument_count: int,
	result_count: int = 0,
) -> (
	ok: bool,
	err: string,
) {
	status := luauh.lua_pcall(L, i32(argument_count), i32(result_count), 0)
	if status == 0 {
		return true, ""
	}

	err = get_stack_error(L)
	Pop(L)
	return false, err
}


CallYieldableProtected :: proc(L: ^State, argument_count: int, result_count: int = 0) -> i32 {
	return luauh.lua_pcallyieldable(L, i32(argument_count), i32(result_count), 0)
}

C_CALL_YIELD :: -1


DidCallYield :: proc(status: i32) -> bool {
	return status == C_CALL_YIELD
}

DisplayString :: proc(L: ^State, index: i32, depth: i32 = 0) -> string {
	if depth >= 8 {
		return "{ ... }"
	}

	if !IsTable(L, int(index)) {
		cstr := luauh.luaL_tolstring(L, index, nil)

		if cstr == nil {
			return TypeName(L, int(index))
		}

		result := strings.clone(string(cstr))
		Pop(L)

		return result
	}

	table_index := luauh.lua_absindex(L, index)

	parts: [dynamic]string
	defer delete(parts)

	indent := strings.repeat("    ", int(depth))
	child_indent := strings.repeat("    ", int(depth + 1))

	append(&parts, "{")

	luauh.lua_pushnil(L)

	has_entries := false

	for luauh.lua_next(L, table_index) != 0 {
		has_entries = true

		key := DisplayString(L, -2, depth + 1)
		value := DisplayString(L, -1, depth + 1)

		append(&parts, "\n")
		append(&parts, child_indent)
		append(&parts, "[")
		append(&parts, key)
		append(&parts, "] = ")
		append(&parts, value)
		append(&parts, ",")

		Pop(L)
	}

	if has_entries {
		append(&parts, "\n")
		append(&parts, indent)
	}

	append(&parts, "}")

	result := strings.concatenate(parts[:])

	delete(indent)
	delete(child_indent)

	return result
}

TypeOf :: proc(L: ^State, index: int) -> Value_Type {
	return Value_Type(luauh.lua_type(L, i32(index)))
}

TypeName :: proc(L: ^State, index: int) -> string {
	name := luauh.lua_typename(L, luauh.lua_type(L, i32(index)))
	if name == nil {
		return "none"
	}
	return string(name)
}

IsNil :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Nil
}

IsNoneOrNil :: proc(L: ^State, index: int) -> bool {
	type := TypeOf(L, index)
	return type == .None || type == .Nil
}

IsBoolean :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Boolean
}

IsNumber :: proc(L: ^State, index: int) -> bool {
	return luauh.lua_isnumber(L, i32(index)) != 0
}

IsString :: proc(L: ^State, index: int) -> bool {
	return luauh.lua_isstring(L, i32(index)) != 0
}

IsBuffer :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Buffer
}


ToBuffer :: proc(L: ^State, index: int) -> ([]u8, bool) {
	if TypeOf(L, index) != .Buffer {
		return nil, false
	}
	size: uintptr
	ptr := luauh.lua_tobuffer(L, i32(index), &size)
	if size == 0 {
		return nil, true
	}
	if ptr == nil {
		return nil, false
	}


	raw := ([^]u8)(ptr)
	return raw[:int(size)], true
}

PushBuffer :: proc(L: ^State, data: []u8) {
	buffer := cast([^]u8)luauh.lua_newbuffer(L, uintptr(len(data)))
	copy(buffer[:len(data)], data)
}

ArgBuffer :: proc(L: ^State, index: int) -> []u8 {
	if data, ok := ToBuffer(L, index); ok {
		return data
	}
	_ = RaiseError(L, "expected a buffer")
	return nil
}

IsTable :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Table
}

IsFunction :: proc(L: ^State, index: int) -> bool {
	return TypeOf(L, index) == .Function
}

ArgOptionalString :: proc(L: ^State, index: int, default: string = "") -> string {
	if IsNoneOrNil(L, index) {
		return default
	}
	return ArgString(L, index)
}

ArgOptionalNumber :: proc(L: ^State, index: int, default: f64 = 0) -> f64 {
	if IsNoneOrNil(L, index) {
		return default
	}
	return ArgNumber(L, index)
}

ArgOptionalInteger :: proc(L: ^State, index: int, default: i64 = 0) -> i64 {
	if IsNoneOrNil(L, index) {
		return default
	}
	return ArgInteger(L, index)
}

ArgOptionalBoolean :: proc(L: ^State, index: int, default: bool = false) -> bool {
	if IsNoneOrNil(L, index) {
		return default
	}
	return ArgBoolean(L, index)
}

ToNumber :: proc(L: ^State, index: int) -> (f64, bool) {
	is_number: i32
	value := luauh.lua_tonumberx(L, i32(index), &is_number)
	return value, is_number != 0
}

ToString :: proc(L: ^State, index: int) -> (string, bool) {
	if TypeOf(L, index) != .String {
		return "", false
	}
	size: uintptr
	ptr := luauh.lua_tolstring(L, i32(index), &size)
	if ptr == nil {
		return "", false
	}
	return strings.string_from_ptr(cast(^u8)ptr, int(size)), true
}

NewTable :: proc(L: ^State, array_capacity: int = 0, field_capacity: int = 0) {
	luauh.lua_createtable(L, i32(array_capacity), i32(field_capacity))
}

GetField :: proc(L: ^State, index: int, name: string) -> Value_Type {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	return Value_Type(luauh.lua_getfield(L, i32(index), c_name))
}

SetField :: proc(L: ^State, index: int, name: string) {
	c_name := strings.clone_to_cstring(name)
	defer delete(c_name)
	luauh.lua_setfield(L, i32(index), c_name)
}

SetReadOnly :: proc(L: ^State, index: int, read_only := true) {
	luauh.lua_setreadonly(L, i32(index), read_only ? 1 : 0)
}

SetArrayValue :: proc(L: ^State, table_index, array_index: int) {
	luauh.lua_rawseti(L, i32(table_index), i32(array_index))
}

CheckStack :: proc(L: ^State, extra: int) -> bool {
	return luauh.lua_checkstack(L, i32(extra)) != 0
}

RawLen :: proc(L: ^State, index: int) -> int {
	return int(luauh.lua_objlen(L, i32(index)))
}

RawGetIndex :: proc(L: ^State, table_index, array_index: int) -> Value_Type {
	return Value_Type(luauh.lua_rawgeti(L, i32(table_index), i32(array_index)))
}

RawSet :: proc(L: ^State, table_index: int) {
	luauh.lua_rawset(L, i32(table_index))
}

RawSetIndex :: proc(L: ^State, table_index, array_index: int) {
	luauh.lua_rawseti(L, i32(table_index), i32(array_index))
}

Next :: proc(L: ^State, table_index: int) -> bool {
	return luauh.lua_next(L, i32(table_index)) != 0
}

PushRegistryReference :: proc(L: ^State, reference: i32) {
	luauh.lua_rawgeti(L, luauh.LUA_REGISTRYINDEX, reference)
}

PushRegistryPointer :: proc(L: ^State, key: rawptr) -> Value_Type {
	return Value_Type(luauh.lua_rawgetptagged(L, luauh.LUA_REGISTRYINDEX, key, 0))
}

SetRegistryPointer :: proc(L: ^State, key: rawptr) {
	luauh.lua_rawsetptagged(L, luauh.LUA_REGISTRYINDEX, key, 0)
}

ValuesEqual :: proc(L: ^State, a, b: int) -> bool {
	return luauh.lua_equal(L, i32(a), i32(b)) != 0
}

RetainValue :: proc(L: ^State, index: int = -1) -> i32 {
	return luauh.lua_ref(L, i32(index))
}

ReleaseValue :: proc(L: ^State, reference: i32) {
	if closing {
		return
	}
	if reference > 0 {
		_ = luauh.lua_unref(L, reference)
	}
}

// Releases a reference to a thread in the VM that the thread belongs to.
ReleaseThread :: proc(thread: ^State, reference: i32) {
	if closing || thread == nil || reference <= 0 {return}
	_ = luauh.lua_unref(luauh.lua_mainthread(thread), reference)
}

RaiseError :: proc(L: ^State, message: string) -> i32 {
	c_message := strings.clone_to_cstring(message, context.temp_allocator)
	return luauh.luaL_error(L, c_message)
}

RaiseOwnedError :: proc(L: ^State, message: ^string) -> i32 {
	if message == nil {return RaiseError(L, "Unknown Luau error")}
	luauh.lua_pushlstring(L, cast(cstring)raw_data(message^), uintptr(len(message^)))
	delete(message^)
	message^ = ""
	luauh.lua_error(L)
	return 0
}


StackError :: proc(L: ^State) -> string {
	message := get_stack_error(L)
	Pop(L)
	return message
}


Reraise :: proc(L: ^State) -> i32 {
	return luauh.lua_error(L)
}


Traceback :: proc(L: ^State, message: string, level: i32 = 1) -> string {
	c_message := strings.clone_to_cstring(message)
	defer delete(c_message)

	luauh.luaL_traceback(L, L, c_message, level)

	size: uintptr
	ptr := luauh.lua_tolstring(L, -1, &size)
	if ptr == nil {
		Pop(L)
		return strings.clone(message)
	}
	result := strings.clone_from_ptr(cast(^u8)ptr, int(size))
	Pop(L)
	return result
}


Thread_Status :: enum i32 {
	Running   = 0,
	Suspended = 1,
	Normal    = 2,
	Finished  = 3,
	Error     = 4,
}

ThreadStatus :: proc(L: ^State, thread: ^State) -> Thread_Status {
	if L == nil || thread == nil {
		return .Finished
	}
	return Thread_Status(luauh.lua_costatus(L, thread))
}

userdata_header :: proc(L: ^State, index: int) -> ^Userdata_Header {
	if TypeOf(L, index) != .Userdata {
		return nil
	}
	actual_tag := luauh.lua_userdatatag(L, i32(index))
	if actual_tag < NATIVE_USERDATA_TAG || actual_tag > NATIVE_USERDATA_MAX_TAG {
		return nil
	}
	header := cast(^Userdata_Header)luauh.lua_touserdata(L, i32(index))
	if header == nil || header.binding == nil {
		return nil
	}
	tag := header.binding.tag
	if tag == 0 {
		tag = NATIVE_USERDATA_TAG
	}
	if actual_tag != tag {
		return nil
	}
	return header
}

IsNativeUserdata :: proc(L: ^State, index: int) -> bool {
	return userdata_header(L, index) != nil
}

DetachUserdata :: proc(L: ^State, index: int) {
	header := userdata_header(L, index)
	if header != nil {
		header.value = nil
	}
}

UserdataValue :: proc(L: ^State, index: int) -> rawptr {
	header := userdata_header(L, index)
	if header == nil {
		return nil
	}
	return header.value
}

UserdataBindingOf :: proc(L: ^State, index: int) -> ^Userdata_Binding {
	header := userdata_header(L, index)
	if header == nil {
		return nil
	}
	return header.binding
}

IsUserdataType :: proc(L: ^State, index: int, binding: ^Userdata_Binding) -> bool {
	return binding != nil && UserdataBindingOf(L, index) == binding
}


userdata_detached :: proc(L: ^State, header: ^Userdata_Header) -> bool {
	if header == nil || header.value != nil {
		return false
	}
	_ = RaiseError(L, "attempt to access a destroyed Instance")
	return true
}

userdata_index :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil {
		return RaiseError(L, "invalid native instance")
	}
	if header.binding.index_raw != nil {
		return header.binding.index_raw(L, header.value, header.binding.ctx)
	}
	key := ArgString(L, 2)
	if header.value == nil && header.binding.name == "Instance" {
		if key == "Parent" {PushNil(L); return 1}
		if key == "Destroy" || key == "IsA" {PushUserdataMethod(L, key); return 1}
	}
	if userdata_detached(L, header) {
		return 0
	}

	if header.binding.get != nil && header.binding.get(L, header.value, header.binding.ctx, key) {
		return 1
	}

	PushNil(L)
	return 1
}

userdata_newindex :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil {
		return RaiseError(L, "invalid native instance")
	}
	if userdata_detached(L, header) {
		return 0
	}

	if header.binding.newindex_raw != nil {
		return header.binding.newindex_raw(L, header.value, header.binding.ctx)
	}
	key := ArgString(L, 2)
	if header.binding.set != nil &&
	   header.binding.set(L, header.value, header.binding.ctx, key, 3) {
		return 0
	}

	message := strings.concatenate({"property \"", key, "\" cannot be assigned"}, context.temp_allocator)
	return RaiseError(L, message)
}

userdata_len :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil || header.binding.length == nil {
		return RaiseError(L, "attempt to get length of a userdata value")
	}
	return header.binding.length(L, header.value, header.binding.ctx)
}

userdata_iter :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil || header.binding.iterate == nil {
		return RaiseError(L, "attempt to iterate over a userdata value")
	}
	return header.binding.iterate(L, header.value, header.binding.ctx)
}

userdata_namecall :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil {
		return RaiseError(L, "invalid native instance")
	}
	atom: i32
	method_value := luauh.lua_namecallatom(L, &atom)
	if method_value == nil {
		return RaiseError(L, "missing method name")
	}
	method := string(method_value)
	if header.value == nil && header.binding.name == "Instance" {
		if method == "Destroy" {return 0}
		if method != "IsA" && userdata_detached(L, header) {return 0}
	} else if userdata_detached(L, header) {
		return 0
	}

	if header.binding.namecall != nil {
		result_count, handled := header.binding.namecall(
			L,
			header.value,
			header.binding.ctx,
			method,
		)
		if handled {
			return result_count
		}
	}

	return RaiseError(L, "unknown method")
}

userdata_method :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil || header.binding.namecall == nil {
		return RaiseError(L, "invalid native method receiver")
	}
	method := ArgString(L, int(UpvalueIndex(1)))
	if header.value == nil && header.binding.name == "Instance" {
		if method == "Destroy" {return 0}
		if method != "IsA" && userdata_detached(L, header) {return 0}
	} else if userdata_detached(L, header) {
		return 0
	}
	result_count, handled := header.binding.namecall(L, header.value, header.binding.ctx, method)
	if handled {
		return result_count
	}
	return RaiseError(L, "unknown method")
}

PushUserdataMethod :: proc(L: ^State, name: string, continuation: luauh.lua_Continuation = nil) {
	PushString(L, name)
	if host := ActorHost(L); host != nil {
		PushFunctionWithContinuation(L, name, host.method, host.method_continuation, 1)
		return
	}
	PushFunctionWithContinuation(L, name, userdata_method, continuation, 1)
}

userdata_binary :: proc(L: ^State, operation: Userdata_Binary_Proc) -> i32 {
	header := userdata_header(L, 1)
	self_index, other_index := 1, 2
	if header == nil {
		header = userdata_header(L, 2)
		self_index, other_index = 2, 1
	}
	if header == nil ||
	   operation == nil ||
	   !operation(L, header.value, header.binding.ctx, self_index, other_index) {
		return RaiseError(L, "unsupported datatype operation")
	}
	return 1
}

userdata_add :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil {
		header = userdata_header(L, 2)
	}
	return userdata_binary(L, header != nil ? header.binding.add : nil)
}

userdata_subtract :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil {
		header = userdata_header(L, 2)
	}
	return userdata_binary(L, header != nil ? header.binding.subtract : nil)
}

userdata_multiply :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil {
		header = userdata_header(L, 2)
	}
	return userdata_binary(L, header != nil ? header.binding.multiply : nil)
}

userdata_divide :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil {
		header = userdata_header(L, 2)
	}
	return userdata_binary(L, header != nil ? header.binding.divide : nil)
}

userdata_negate :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil ||
	   header.binding.negate == nil ||
	   !header.binding.negate(L, header.value, header.binding.ctx) {
		return RaiseError(L, "unsupported datatype operation")
	}
	return 1
}

userdata_equal :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	left := userdata_header(L, 1)
	right := userdata_header(L, 2)
	if left == nil || right == nil || left.binding != right.binding || left.binding.equal == nil {
		PushBoolean(L, false)
		return 1
	}
	PushBoolean(L, left.binding.equal(left.value, right.value, left.binding.ctx))
	return 1
}

userdata_tostring :: proc "c" (L: ^State) -> i32 {
	context = tracy.DefaultContext()
	header := userdata_header(L, 1)
	if header == nil || header.binding == nil {
		PushString(L, "native instance")
		return 1
	}

	if header.binding.string != nil {
		PushString(L, header.binding.string(header.value, header.binding.ctx))
	} else {
		PushString(L, header.binding.name)
	}
	return 1
}

userdata_destroy :: proc "c" (L: ^State, userdata: rawptr) {
	context = tracy.DefaultContext()
	header := cast(^Userdata_Header)userdata
	if header != nil && header.binding != nil && header.binding.track_values {
		for entry, index in header.binding.values {
			if entry == header {ordered_remove(&header.binding.values, index); break}
		}
	}
	if header != nil &&
	   header.binding != nil &&
	   header.binding.destroy != nil &&
	   header.value != nil {
		value := header.value
		header.value = nil
		previous := finalizing
		finalizing = L
		header.binding.destroy(value, header.binding.ctx)
		finalizing = previous
	}
}

// The VM whose garbage collector is running a destroy proc on this thread.
@(thread_local, private)
finalizing: ^State

FinalizingState :: proc() -> ^State {
	return finalizing
}


DetachBinding :: proc(binding: ^Userdata_Binding) {
	for header in binding.values {
		value := header.value
		header.value = nil
		header.binding = nil
		if value != nil && binding.destroy != nil {binding.destroy(value, binding.ctx)}
	}
	delete(binding.values)
	binding.values = nil
}

ensure_userdata_support :: proc(vm: ^VM, binding: ^Userdata_Binding) {
	tag := binding.tag
	if tag == 0 {
		tag = NATIVE_USERDATA_TAG
	}
	luauh.lua_getuserdatametatable(vm.L, tag)
	if TypeOf(vm.L, -1) == .Table {
		Pop(vm.L)
		return
	}
	Pop(vm.L)

	NewTable(vm.L, 0, 11)
	PushString(vm.L, binding.name)
	SetField(vm.L, -2, "__type")
	PushFunction(vm.L, "__index", userdata_index)
	SetField(vm.L, -2, "__index")
	PushFunction(vm.L, "__newindex", userdata_newindex)
	SetField(vm.L, -2, "__newindex")
	PushFunctionWithContinuation(vm.L, "__namecall", userdata_namecall, binding.continuation)
	SetField(vm.L, -2, "__namecall")
	PushFunction(vm.L, "__tostring", userdata_tostring)
	SetField(vm.L, -2, "__tostring")
	if binding.add != nil {
		PushFunction(vm.L, "__add", userdata_add)
		SetField(vm.L, -2, "__add")
	}
	if binding.subtract != nil {
		PushFunction(vm.L, "__sub", userdata_subtract)
		SetField(vm.L, -2, "__sub")
	}
	if binding.multiply != nil {
		PushFunction(vm.L, "__mul", userdata_multiply)
		SetField(vm.L, -2, "__mul")
	}
	if binding.divide != nil {
		PushFunction(vm.L, "__div", userdata_divide)
		SetField(vm.L, -2, "__div")
	}
	if binding.negate != nil {
		PushFunction(vm.L, "__unm", userdata_negate)
		SetField(vm.L, -2, "__unm")
	}
	if binding.equal != nil {
		PushFunction(vm.L, "__eq", userdata_equal)
		SetField(vm.L, -2, "__eq")
	}
	if binding.length != nil {
		PushFunction(vm.L, "__len", userdata_len)
		SetField(vm.L, -2, "__len")
	}
	if binding.iterate != nil {
		PushFunction(vm.L, "__iter", userdata_iter)
		SetField(vm.L, -2, "__iter")
	}

	luauh.lua_setuserdatametatable(vm.L, tag)
	luauh.lua_setuserdatadtor(vm.L, tag, userdata_destroy)
}

PushUserdata :: proc(vm: ^VM, value: rawptr, binding: ^Userdata_Binding) {
	assert_open(vm)
	assert(value != nil)
	assert(binding != nil)
	ensure_userdata_support(vm, binding)
	tag := binding.tag
	if tag == 0 {
		tag = NATIVE_USERDATA_TAG
	}

	header := cast(^Userdata_Header)luauh.lua_newuserdatataggedwithmetatable(
		vm.L,
		size_of(Userdata_Header),
		tag,
	)
	header^ = Userdata_Header {
		value   = value,
		binding = binding,
	}
	if binding.track_values {append(&binding.values, header)}
}

Compile_To_Bytecode :: proc(
	vm_instance: ^VM,
	L: ^State,
	source: string,
	chunk_name: string = "Kinemium",
	options_override: ^Compile_Options = nil,
) -> (
	bytecode: []u8,
	err: string,
) {
	assert_open(vm_instance)
	assert(L != nil)

	c_source := strings.clone_to_cstring(source)
	defer delete(c_source)

	c_chunk := strings.clone_to_cstring(chunk_name)
	defer delete(c_chunk)

	mutable_globals: [^]cstring = nil
	if vm_instance.loader != nil {
		mutable_globals = prepare_import_environment(vm_instance)
	}

	resolved := vm_instance.compile_options
	if options_override != nil {
		resolved = options_override^
	}

	options := luauh.lua_CompileOptions {
		optimizationLevel         = resolved.optimization_level,
		debugLevel                = resolved.debug_level,
		typeInfoLevel             = resolved.type_info_level,
		coverageLevel             = resolved.coverage_level,
		vectorPrecision           = resolved.vector_precision,
		vectorLib                 = VECTOR_LIBRARY,
		vectorCtor                = VECTOR_CONSTRUCTOR,
		vectorType                = VECTOR_TYPE,
		mutableGlobals            = mutable_globals,
		userdataTypes             = nil,
		librariesWithKnownMembers = nil,
		libraryMemberTypeCb       = nil,
		libraryMemberConstantCb   = nil,
		disabledBuiltins          = nil,
	}

	bytecode_size: uintptr
	compiled := luauh.luau_compile(c_source, uintptr(len(source)), &options, &bytecode_size)
	if compiled == nil {
		return nil, strings.clone("luau_compile returned nil")
	}
	defer luauh.luau_free(cast(rawptr)compiled)

	probe := luauh.luaL_newstate()
	if probe == nil {
		return nil, strings.clone("could not create a Luau state to validate the bytecode")
	}
	defer luauh.lua_close(probe)
	if luauh.luau_load(probe, c_chunk, compiled, bytecode_size, 0) != 0 {
		return nil, get_stack_error(probe)
	}

	result := make([]u8, int(bytecode_size))
	src := cast([^]u8)compiled
	copy(result, src[:int(bytecode_size)])
	return result, ""
}

load_bytecode_into :: proc(
	vm_instance: ^VM,
	L: ^State,
	bytecode: cstring,
	bytecode_size: uintptr,
	chunk_name: string,
	environment: int,
	loader_prepared := false,
) -> (
	ok: bool,
	err: string,
) {
	c_chunk := strings.clone_to_cstring(chunk_name)
	defer delete(c_chunk)

	use_loader := environment == 0 && L != vm_instance.L && vm_instance.loader != nil
	if use_loader {
		if !loader_prepared {
			prepare_import_environment(vm_instance)
		}
		loader := vm_instance.loader
		if luauh.luau_load(loader, c_chunk, bytecode, bytecode_size, 0) != 0 {
			err = get_stack_error(loader)
			luauh.lua_settop(loader, 0)
			return false, err
		}

		luauh.lua_xpush(loader, L, -1)
		luauh.lua_settop(loader, 0)
		luauh.lua_pushvalue(L, luauh.LUA_GLOBALSINDEX)
		_ = luauh.lua_setfenv(L, -2)
	} else {
		status := luauh.luau_load(L, c_chunk, bytecode, bytecode_size, i32(environment))
		if status != 0 {
			err = get_stack_error(L)
			luauh.lua_settop(L, -2)
			return false, err
		}
	}
	when ODIN_OS != .JS {
		if vm_instance.native_code_available &&
		   vm_instance.compile_options.native_code &&
		   !Debugger_Enabled(L) {
			luauh.luau_codegen_compile(L, -1)
		}
	}
	Debugger_ApplyBreakpoints(L, chunk_name)
	return true, ""
}

LoadSource :: proc(
	vm: ^VM,
	L: ^State,
	source: string,
	chunk_name: string = "Kinemium",
	environment: int = 0,
) -> (
	ok: bool,
	err: string,
) {
	assert_open(vm)
	assert(L != nil)

	c_source := strings.clone_to_cstring(source)
	defer delete(c_source)

	c_chunk := strings.clone_to_cstring(chunk_name)
	defer delete(c_chunk)

	bytecode_size: uintptr

	use_loader := environment == 0 && L != vm.L && vm.loader != nil
	mutable_globals: [^]cstring = nil
	if use_loader {
		mutable_globals = prepare_import_environment(vm)
	}

	options := luauh.lua_CompileOptions {
		optimizationLevel         = vm.compile_options.optimization_level,
		debugLevel                = vm.compile_options.debug_level,
		typeInfoLevel             = vm.compile_options.type_info_level,
		coverageLevel             = vm.compile_options.coverage_level,
		vectorPrecision           = vm.compile_options.vector_precision,
		vectorLib                 = VECTOR_LIBRARY,
		vectorCtor                = VECTOR_CONSTRUCTOR,
		vectorType                = VECTOR_TYPE,
		mutableGlobals            = mutable_globals,
		userdataTypes             = nil,
		librariesWithKnownMembers = nil,
		libraryMemberTypeCb       = nil,
		libraryMemberConstantCb   = nil,
		disabledBuiltins          = nil,
	}

	bytecode := luauh.luau_compile(c_source, uintptr(len(source)), &options, &bytecode_size)

	if bytecode == nil {
		return false, strings.clone("luau_compile returned nil")
	}

	defer luauh.luau_free(cast(rawptr)bytecode)

	return load_bytecode_into(vm, L, bytecode, bytecode_size, chunk_name, environment, use_loader)
}

LoadBytecode :: proc(
	vm_instance: ^VM,
	L: ^State,
	bytecode: []u8,
	chunk_name: string = "Kinemium",
	environment: int = 0,
) -> (
	ok: bool,
	err: string,
) {
	assert_open(vm_instance)
	assert(L != nil)
	if len(bytecode) == 0 {
		return false, strings.clone("cannot load empty bytecode")
	}
	return load_bytecode_into(
		vm_instance,
		L,
		cstring(raw_data(bytecode)),
		uintptr(len(bytecode)),
		chunk_name,
		environment,
	)
}

Run :: proc(vm: ^VM, source: string, chunk_name: string = "Kinemium") -> (ok: bool, err: string) {
	assert_open(vm)

	ok, err = LoadSource(vm, vm.L, source, chunk_name)
	if !ok {
		return
	}

	status := luauh.lua_pcall(vm.L, 0, 0, 0)

	if status != 0 {
		err = get_stack_error(vm.L)
		luauh.lua_settop(vm.L, -2)
		return false, err
	}

	return true, ""
}

get_stack_error :: proc(L: ^State) -> string {
	size: uintptr

	ptr := luauh.lua_tolstring(L, -1, &size)

	if ptr == nil {
		#partial switch TypeOf(L, -1) {
		case .Nil, .None:
			return strings.clone("error was called with no message")
		}
		return strings.concatenate({"error object is a ", TypeName(L, -1), " value"})
	}

	return strings.clone_from_ptr(cast(^u8)ptr, int(size))
}
