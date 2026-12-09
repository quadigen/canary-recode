package datatypes

// SharedTable: a table shared between Actors. Values live in native memory
// behind a mutex, so serial and parallel phases (and every Actor) see the
// same data. Keys are strings or numbers; values are nil, booleans, numbers,
// vectors, strings or other SharedTables. Plain tables are converted to
// SharedTables on assignment.

import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:math"
import "core:slice"
import "core:strings"
import "core:sync"

Shared_Key :: struct {
	is_number: bool,
	number:    f64,
	text:      string,
}

Shared_Vector :: distinct [3]f64

Shared_Value :: union {
	bool,
	f64,
	string,
	Shared_Vector,
	^Shared_Table,
}

Shared_Table :: struct {
	mutex:    sync.Mutex,
	by_name:  map[string]Shared_Value,
	by_index: map[f64]Shared_Value,
	frozen:   bool,
	refcount: i32,
}

// Visits every entry; the caller holds the lock.
shared_table_each :: proc(t: ^Shared_Table, out: ^[dynamic]Shared_Key) {
	for k in t.by_index {append(out, Shared_Key{is_number = true, number = k})}
	for k in t.by_name {append(out, Shared_Key{text = k})}
}

shared_table_clear_locked :: proc(t: ^Shared_Table) {
	for k, v in t.by_name {delete(k); shared_value_free(v)}
	for _, v in t.by_index {shared_value_free(v)}
	clear(&t.by_name)
	clear(&t.by_index)
}

// Looks a key up; the caller holds the lock. The value stays owned by t.
shared_table_lookup :: proc(t: ^Shared_Table, key: Shared_Key) -> (Shared_Value, bool) {
	if key.is_number {
		v, found := t.by_index[key.number]
		return v, found
	}
	v, found := t.by_name[key.text]
	return v, found
}

// Removes a key and frees its stored key and value; the caller holds the lock.
shared_table_remove_locked :: proc(t: ^Shared_Table, key: Shared_Key) {
	if key.is_number {
		if key.number in t.by_index {
			_, v := delete_key(&t.by_index, key.number)
			shared_value_free(v)
		}
	} else if key.text in t.by_name {
		stored_key, v := delete_key(&t.by_name, key.text)
		delete(stored_key)
		shared_value_free(v)
	}
}

// Inserts an owned value under key, cloning string keys; the caller holds the lock.
shared_table_insert_locked :: proc(t: ^Shared_Table, key: Shared_Key, value: Shared_Value) {
	if key.is_number {
		t.by_index[key.number] = value
	} else {
		t.by_name[strings.clone(key.text)] = value
	}
}

SHARED_TABLE_MAX_DEPTH :: 64

Shared_Table_New :: proc() -> ^Shared_Table {
	t := new(Shared_Table)
	t.refcount = 1
	return t
}

Shared_Table_Retain :: proc(t: ^Shared_Table) -> ^Shared_Table {
	if t != nil {sync.atomic_add(&t.refcount, 1)}
	return t
}

Shared_Table_Release :: proc(t: ^Shared_Table) {
	if t == nil || sync.atomic_sub(&t.refcount, 1) != 1 {return}
	shared_table_clear_locked(t)
	delete(t.by_name)
	delete(t.by_index)
	free(t)
}

shared_value_free :: proc(value: Shared_Value) {
	switch v in value {
	case string:
		delete(v)
	case ^Shared_Table:
		Shared_Table_Release(v)
	case bool, f64, Shared_Vector:
	}
}

shared_value_clone :: proc(value: Shared_Value) -> Shared_Value {
	switch v in value {
	case string:
		return strings.clone(v)
	case ^Shared_Table:
		return Shared_Table_Retain(v)
	case bool, f64, Shared_Vector:
	}
	return value
}

// Stores an owned value under key (the key is copied); nil removes the key.
Shared_Table_Set :: proc(t: ^Shared_Table, key: Shared_Key, value: Maybe(Shared_Value)) {
	sync.mutex_lock(&t.mutex)
	defer sync.mutex_unlock(&t.mutex)
	shared_table_remove_locked(t, key)
	if v, ok := value.?; ok {shared_table_insert_locked(t, key, v)}
}

// Returns a copy of the stored value, owned by the caller.
Shared_Table_Get :: proc(t: ^Shared_Table, key: Shared_Key) -> (Shared_Value, bool) {
	sync.mutex_lock(&t.mutex)
	defer sync.mutex_unlock(&t.mutex)
	if value, found := shared_table_lookup(t, key); found {return shared_value_clone(value), true}
	return nil, false
}

Shared_Table_Size :: proc(t: ^Shared_Table) -> int {
	sync.mutex_lock(&t.mutex)
	defer sync.mutex_unlock(&t.mutex)
	return len(t.by_name) + len(t.by_index)
}

Shared_Table_Clone :: proc(t: ^Shared_Table, deep, freeze: bool, depth := 0) -> ^Shared_Table {
	copy := Shared_Table_New()
	sync.mutex_lock(&t.mutex)
	defer sync.mutex_unlock(&t.mutex)
	keys: [dynamic]Shared_Key
	defer delete(keys)
	shared_table_each(t, &keys)
	for key in keys {
		value, _ := shared_table_lookup(t, key)
		v := shared_value_clone(value)
		if nested, is_table := v.(^Shared_Table); is_table && deep && depth < SHARED_TABLE_MAX_DEPTH {
			v = Shared_Table_Clone(nested, true, freeze, depth + 1)
			Shared_Table_Release(nested)
		}
		shared_table_insert_locked(copy, key, v)
	}
	copy.frozen = freeze
	return copy
}

// ---- Lua binding

push_shared_table :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, t: ^Shared_Table) {
	push_value(L, binding, t)
}

Push_Shared_Table :: proc(L: ^vm.State, registry: ^Registry, t: ^Shared_Table) {
	push_shared_table(L, &registry.shared_table, Shared_Table_Retain(t))
}

Arg_Shared_Table :: proc(L: ^vm.State, index: int, registry: ^Registry) -> ^Shared_Table {
	if registry == nil {return nil}
	return arg_shared_table(L, index, &registry.shared_table)
}

Is_Shared_Table :: proc(L: ^vm.State, index: int, registry: ^Registry) -> bool {
	return registry != nil && vm.IsUserdataType(L, index, &registry.shared_table)
}

arg_shared_table :: proc(L: ^vm.State, index: int, binding: ^vm.Userdata_Binding) -> ^Shared_Table {
	if !vm.IsUserdataType(L, index, binding) {
		_ = vm.RaiseError(L, "expected SharedTable")
		return nil
	}
	return (cast(^^Shared_Table)vm.UserdataValue(L, index))^
}

shared_key_from_lua :: proc(L: ^vm.State, index: int) -> (key: Shared_Key, ok: bool) {
	#partial switch vm.TypeOf(L, index) {
	case .Number:
		n, _ := vm.ToNumber(L, index)
		if n != n {return {}, false}
		return Shared_Key{is_number = true, number = n}, true
	case .String:
		text, _ := vm.ToString(L, index)
		return Shared_Key{text = text}, true
	}
	return {}, false
}

shared_key_push :: proc(L: ^vm.State, key: Shared_Key) {
	if key.is_number {vm.PushNumber(L, key.number)} else {vm.PushString(L, key.text)}
}

shared_value_push :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, value: Shared_Value) {
	switch v in value {
	case bool:
		vm.PushBoolean(L, v)
	case f64:
		vm.PushNumber(L, v)
	case string:
		vm.PushString(L, v)
	case Shared_Vector:
		vm.PushVector3(L, v.x, v.y, v.z)
	case ^Shared_Table:
		push_shared_table(L, binding, Shared_Table_Retain(v))
	case:
		vm.PushNil(L)
	}
}

// Converts the Lua value at index into an owned Shared_Value. Returns
// an error message on unsupported values.
shared_value_from_lua :: proc(
	L: ^vm.State,
	binding: ^vm.Userdata_Binding,
	index: int,
	depth := 0,
) -> (
	value: Maybe(Shared_Value),
	err: string,
) {
	index := index
	if index < 0 {index = vm.StackTop(L) + index + 1}
	#partial switch vm.TypeOf(L, index) {
	case .Nil, .None:
		return nil, ""
	case .Boolean:
		return Shared_Value(vm.ArgBoolean(L, index)), ""
	case .Number:
		n, _ := vm.ToNumber(L, index)
		return Shared_Value(n), ""
	case .String:
		text, _ := vm.ToString(L, index)
		return Shared_Value(strings.clone(text)), ""
	case .Vector:
		x, y, z := vm.ArgVector3(L, index)
		return Shared_Value(Shared_Vector{x, y, z}), ""
	case .Userdata:
		if vm.IsUserdataType(L, index, binding) {
			return Shared_Value(Shared_Table_Retain(arg_shared_table(L, index, binding))), ""
		}
	case .Table:
		if depth >= SHARED_TABLE_MAX_DEPTH {return nil, "SharedTable nesting is too deep"}
		t, table_err := shared_table_from_lua_table(L, binding, index, depth + 1)
		if table_err != "" {return nil, table_err}
		return Shared_Value(t), ""
	}
	return nil, fmt.tprintf("SharedTable cannot hold a %s value", vm.TypeName(L, index))
}

shared_table_from_lua_table :: proc(
	L: ^vm.State,
	binding: ^vm.Userdata_Binding,
	index: int,
	depth := 0,
) -> (
	^Shared_Table,
	string,
) {
	t := Shared_Table_New()
	vm.PushNil(L)
	for vm.Next(L, index) {
		key, key_ok := shared_key_from_lua(L, -2)
		if !key_ok {
			vm.Pop(L, 2)
			Shared_Table_Release(t)
			return nil, "SharedTable keys must be strings or numbers"
		}
		value, err := shared_value_from_lua(L, binding, -1, depth)
		if err != "" {
			vm.Pop(L, 2)
			Shared_Table_Release(t)
			return nil, err
		}
		Shared_Table_Set(t, key, value)
		vm.Pop(L)
	}
	return t, ""
}

shared_table_index :: proc(L: ^vm.State, value, ctx: rawptr) -> i32 {
	t := (cast(^^Shared_Table)value)^
	key, ok := shared_key_from_lua(L, 2)
	if !ok {vm.PushNil(L); return 1}
	stored, found := Shared_Table_Get(t, key)
	if !found {vm.PushNil(L); return 1}
	shared_value_push(L, cast(^vm.Userdata_Binding)ctx, stored)
	shared_value_free(stored)
	return 1
}

shared_table_assign :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding, t: ^Shared_Table, key_index, value_index: int) -> i32 {
	if t.frozen {return vm.RaiseError(L, "attempt to modify a frozen SharedTable")}
	key, ok := shared_key_from_lua(L, key_index)
	if !ok {return vm.RaiseError(L, "SharedTable keys must be strings or numbers")}
	value, err := shared_value_from_lua(L, binding, value_index)
	if err != "" {return vm.RaiseError(L, err)}
	if nested, is_table := value.?; is_table {
		if child, is_shared := nested.(^Shared_Table); is_shared && shared_table_contains(child, t) {
			Shared_Table_Release(child)
			return vm.RaiseError(L, "SharedTable cannot contain itself")
		}
	}
	Shared_Table_Set(t, key, value)
	return 0
}

shared_table_contains :: proc(haystack, needle: ^Shared_Table, depth := 0) -> bool {
	if haystack == needle {return true}
	if depth >= SHARED_TABLE_MAX_DEPTH {return true}
	sync.mutex_lock(&haystack.mutex)
	children: [dynamic]^Shared_Table
	defer delete(children)
	for _, v in haystack.by_name {
		if child, ok := v.(^Shared_Table); ok {append(&children, child)}
	}
	for _, v in haystack.by_index {
		if child, ok := v.(^Shared_Table); ok {append(&children, child)}
	}
	sync.mutex_unlock(&haystack.mutex)
	for child in children {
		if shared_table_contains(child, needle, depth + 1) {return true}
	}
	return false
}

shared_table_newindex :: proc(L: ^vm.State, value, ctx: rawptr) -> i32 {
	return shared_table_assign(L, cast(^vm.Userdata_Binding)ctx, (cast(^^Shared_Table)value)^, 2, 3)
}

shared_table_length :: proc(L: ^vm.State, value, ctx: rawptr) -> i32 {
	t := (cast(^^Shared_Table)value)^
	n := 0
	for {
		if _, found := Shared_Table_Get(t, Shared_Key{is_number = true, number = f64(n + 1)}); !found {break}
		n += 1
	}
	vm.PushNumber(L, f64(n))
	return 1
}

// Iteration walks a snapshot, so writes during the loop are safe.
shared_table_iterate :: proc(L: ^vm.State, value, ctx: rawptr) -> i32 {
	t := (cast(^^Shared_Table)value)^
	binding := cast(^vm.Userdata_Binding)ctx
	keys: [dynamic]Shared_Key
	defer delete(keys)
	sync.mutex_lock(&t.mutex)
	shared_table_each(t, &keys)
	for &k in keys {if !k.is_number {k.text = strings.clone(k.text, context.temp_allocator)}}
	sync.mutex_unlock(&t.mutex)
	slice.sort_by(keys[:], proc(a, b: Shared_Key) -> bool {
		if a.is_number != b.is_number {return a.is_number}
		return a.is_number ? a.number < b.number : a.text < b.text
	})
	_ = vm.GetGlobal(L, "next")
	vm.NewTable(L, len(keys), 0)
	snapshot := vm.StackTop(L)
	for key in keys {
		stored, found := Shared_Table_Get(t, key)
		if !found {continue}
		shared_key_push(L, key)
		shared_value_push(L, binding, stored)
		shared_value_free(stored)
		vm.RawSet(L, snapshot)
	}
	vm.PushNil(L)
	return 3
}

shared_table_string :: proc(value, ctx: rawptr) -> string {
	return "SharedTable"
}

shared_table_equal :: proc(value, other, ctx: rawptr) -> bool {
	return (cast(^^Shared_Table)value)^ == (cast(^^Shared_Table)other)^
}

shared_table_destroy :: proc(value, ctx: rawptr) {
	box := cast(^^Shared_Table)value
	Shared_Table_Release(box^)
	free(box)
}

// ---- library functions

shared_table_new :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	if vm.IsNoneOrNil(L, 1) {
		push_shared_table(L, binding, Shared_Table_New())
		return 1
	}
	if vm.TypeOf(L, 1) != .Table {return vm.RaiseError(L, "SharedTable.new expects a table")}
	t, err := shared_table_from_lua_table(L, binding, 1)
	if err != "" {return vm.RaiseError(L, err)}
	push_shared_table(L, binding, t)
	return 1
}

shared_table_clear :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	t := arg_shared_table(L, 1, binding_from_upvalue(L))
	if t.frozen {return vm.RaiseError(L, "attempt to modify a frozen SharedTable")}
	sync.mutex_lock(&t.mutex)
	shared_table_clear_locked(t)
	sync.mutex_unlock(&t.mutex)
	return 0
}

shared_table_clone_proc :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	t := arg_shared_table(L, 1, binding)
	deep := !vm.IsNoneOrNil(L, 2) && vm.ArgBoolean(L, 2)
	push_shared_table(L, binding, Shared_Table_Clone(t, deep, false))
	return 1
}

shared_table_clone_and_freeze :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	t := arg_shared_table(L, 1, binding)
	deep := !vm.IsNoneOrNil(L, 2) && vm.ArgBoolean(L, 2)
	push_shared_table(L, binding, Shared_Table_Clone(t, deep, true))
	return 1
}

shared_table_is_frozen :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushBoolean(L, arg_shared_table(L, 1, binding_from_upvalue(L)).frozen)
	return 1
}

shared_table_size :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	vm.PushNumber(L, f64(Shared_Table_Size(arg_shared_table(L, 1, binding_from_upvalue(L)))))
	return 1
}

// increment is atomic: the read and the write happen under one lock.
shared_table_increment :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	t := arg_shared_table(L, 1, binding_from_upvalue(L))
	if t.frozen {return vm.RaiseError(L, "attempt to modify a frozen SharedTable")}
	key, ok := shared_key_from_lua(L, 2)
	if !ok {return vm.RaiseError(L, "SharedTable keys must be strings or numbers")}
	delta := vm.ArgNumber(L, 3)
	sync.mutex_lock(&t.mutex)
	old: f64
	existing, found := shared_table_lookup(t, key)
	if found {
		number, is_number := existing.(f64)
		if !is_number {
			sync.mutex_unlock(&t.mutex)
			return vm.RaiseError(L, "SharedTable.increment expects a number value")
		}
		old = number
		if key.is_number {t.by_index[key.number] = old + delta} else {t.by_name[key.text] = old + delta}
	} else {
		shared_table_insert_locked(t, key, delta)
	}
	sync.mutex_unlock(&t.mutex)
	vm.PushNumber(L, old)
	return 1
}

// update calls fn(oldValue) and stores its result. The callback must not
// yield; it runs without the lock so it may read the table itself.
shared_table_update :: proc "c" (L: ^vm.State) -> i32 {
	context = tracy.DefaultContext()
	binding := binding_from_upvalue(L)
	t := arg_shared_table(L, 1, binding)
	if t.frozen {return vm.RaiseError(L, "attempt to modify a frozen SharedTable")}
	if _, ok := shared_key_from_lua(L, 2); !ok {
		return vm.RaiseError(L, "SharedTable keys must be strings or numbers")
	}
	if !vm.IsFunction(L, 3) {return vm.RaiseError(L, "SharedTable.update expects a function")}
	vm.PushValue(L, 3)
	_ = shared_table_index(L, rawptr(vm.UserdataValue(L, 1)), binding)
	if ok, err := vm.ProtectedCall(L, 1, 1); !ok {
		return vm.RaiseError(L, err)
	}
	result := vm.StackTop(L)
	return shared_table_assign(L, binding, t, 2, result)
}

SharedTable_Luau_Binding :: proc() -> vm.Userdata_Binding {
	return vm.Userdata_Binding {
		name = "SharedTable",
		index_raw = shared_table_index,
		newindex_raw = shared_table_newindex,
		length = shared_table_length,
		iterate = shared_table_iterate,
		string = shared_table_string,
		equal = shared_table_equal,
		destroy = shared_table_destroy,
	}
}

SharedTable_Install_Fields :: proc(L: ^vm.State, binding: ^vm.Userdata_Binding) {
	add_library_function(L, binding, "new", shared_table_new)
	add_library_function(L, binding, "clear", shared_table_clear)
	add_library_function(L, binding, "clone", shared_table_clone_proc)
	add_library_function(L, binding, "cloneAndFreeze", shared_table_clone_and_freeze)
	add_library_function(L, binding, "isFrozen", shared_table_is_frozen)
	add_library_function(L, binding, "size", shared_table_size)
	add_library_function(L, binding, "increment", shared_table_increment)
	add_library_function(L, binding, "update", shared_table_update)
}

_ :: math
