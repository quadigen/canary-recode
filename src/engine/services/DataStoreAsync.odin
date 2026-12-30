#+build !js
package services

import "core:fmt"
import "core:hash"
import "core:mem"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"

import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"

// DataStore calls yield the script that made them. Disk and network work runs on
// worker threads, and everything that touches Luau stays on the main thread.
// Calls on the same key run in the order they were made. Code that cannot yield,
// such as an UpdateAsync transform, waits for the answer as it always did.

DATASTORE_WORKERS :: 8
DATASTORE_START_NOW_LIMIT :: 64

DataStore_Op_Kind :: enum {
	Get,
	Set,
	Update,
	Remove,
	Increment,
	Get_Version,
	Remove_Version,
	List_Versions,
	Get_Sorted,
	Clear,
}

DataStore_Op_Stage :: enum {
	Read,
	Read_Version,
	List_Versions,
	List_Sorted,
	Transform,
	Write,
	Delete,
	Delete_Version,
	Clear,
	Done,
}

DataStore_Op_State :: enum {
	Queued,
	Running,
	Finished,
}

DataStore_Page_Query :: struct {
	size:       int,
	descending: bool,
	has_min:    bool,
	has_max:    bool,
	min:        f64,
	max:        f64,
}

DataStore_Http_Response :: struct {
	status: int,
	body:   string,
	err:    string,
}

DataStore_Op :: struct {
	kind:               DataStore_Op_Kind,
	stage:              DataStore_Op_Stage,
	service:            ^DataStoreService,
	allocator:          mem.Allocator,
	http:               bool,
	name:               string,
	scope:              string,
	key:                string,
	version:            i64,
	value_json:         string,
	user_ids_json:      string,
	delta:              f64,
	query:              DataStore_Page_Query,
	transform_ref:      i32,
	datatypes_registry: ^datatypes.Registry,
	enums_registry:     ^enums.Registry,

	// Progress
	old:                DataStore_Record,
	found:              bool,
	record:             DataStore_Record,
	written:            bool,
	records:            [dynamic]DataStore_Record,
	entries:            []DataStore_Page_Entry,
	err:                string,
	spec:               DataStore_Http_Spec,
	response:           DataStore_Http_Response,

	// Scheduling
	state:              DataStore_Op_State,
	io_done:            bool,
	busy:               bool,
	store_hash:         u64,
	key_hash:           u64,
	thread:             ^vm.State,
	thread_ref:         i32,
	capabilities:       vm.Thread_Security_Capabilities,
	actor:              u64,
	parallel:           bool,
}

DataStore_Async :: struct {
	ops:           [dynamic]^DataStore_Op,
	mutex:         sync.Mutex,
	ready:         [dynamic]^DataStore_Op,
	workers:       [DATASTORE_WORKERS]^thread.Thread,
	worker_active: [DATASTORE_WORKERS]bool,
	callbacks:     ^vm.State,
	callbacks_ref: i32,
	pump_depth:    int,
	calling:       ^vm.State,
}

DataStore_Worker :: struct {
	service: ^DataStoreService,
	slot:    int,
}

@(private = "file")
op_new :: proc(
	service: ^DataStoreService,
	kind: DataStore_Op_Kind,
	name, scope, key: string,
) -> ^DataStore_Op {
	op := new(DataStore_Op)
	op.kind = kind
	op.service = service
	op.allocator = context.allocator
	op.name = strings.clone(name)
	op.scope = strings.clone(scope)
	op.key = strings.clone(key)
	op.transform_ref = -1
	op.thread_ref = -1
	op.store_hash = hash.fnv64a(transmute([]u8)scope, hash.fnv64a(transmute([]u8)name) + 1)
	op.key_hash = hash.fnv64a(transmute([]u8)key, op.store_hash + 1)
	switch kind {
	case .Get, .Set, .Update, .Remove, .Increment:
		op.stage = .Read
	case .Get_Version:
		op.stage = .Read_Version
	case .Remove_Version:
		op.stage = .Delete_Version
	case .List_Versions:
		op.stage = .List_Versions
	case .Get_Sorted:
		op.stage = .List_Sorted
	case .Clear:
		op.stage = .Clear
	}
	return op
}

@(private = "file")
op_from_handle :: proc(
	handle: ^DataStore_Handle,
	kind: DataStore_Op_Kind,
	key: string,
) -> ^DataStore_Op {
	op := op_new(handle.service, kind, handle.name, handle.scope, key)
	op.datatypes_registry = handle.datatypes_registry
	op.enums_registry = handle.enums_registry
	return op
}

@(private = "file")
op_free :: proc(op: ^DataStore_Op, L: ^vm.State) {
	context.allocator = op.allocator
	delete(op.name)
	delete(op.scope)
	delete(op.key)
	delete(op.value_json)
	delete(op.user_ids_json)
	delete(op.err)
	delete(op.response.body)
	delete(op.response.err)
	data_store_free_record(&op.old)
	data_store_free_record(&op.record)
	data_store_free_records(&op.records)
	data_store_free_page_entries(op.entries)
	data_store_http_spec_free(&op.spec)
	if L != nil {
		if op.transform_ref >= 0 {vm.ReleaseValue(L, op.transform_ref)}
		if op.thread_ref >= 0 {vm.ReleaseValue(L, op.thread_ref)}
	}
	free(op)
}

@(private = "file")
op_writes :: proc(op: ^DataStore_Op) -> bool {
	#partial switch op.kind {
	case .Get, .Get_Version, .List_Versions, .Get_Sorted:
		return false
	}
	return true
}

@(private = "file")
op_whole_store :: proc(op: ^DataStore_Op) -> bool {
	return op.kind == .Get_Sorted || op.kind == .Clear
}

@(private = "file")
ops_conflict :: proc(a, b: ^DataStore_Op) -> bool {
	if a.store_hash != b.store_hash {return false}
	if !op_writes(a) && !op_writes(b) {return false}
	return op_whole_store(a) || op_whole_store(b) || a.key_hash == b.key_hash
}

@(private = "file")
op_params :: proc(op: ^DataStore_Op) -> (params: DataStore_Backend_Params) {
	params.name = op.name
	params.scope = op.scope
	params.key = op.key
	#partial switch op.stage {
	case .Read_Version, .Delete_Version:
		params.version = op.version
		params.has_version = true
	case .Write:
		params.record = &op.record
		params.old = op.found ? &op.old : nil
		params.include_version = true
	case .Delete:
		params.record = &op.old
	}
	return
}

@(private = "file")
op_backend :: proc(op: ^DataStore_Op) -> DataStore_Backend_Op {
	#partial switch op.stage {
	case .Read_Version:
		return .GetVersion
	case .List_Versions:
		return .ListVersions
	case .List_Sorted:
		return .ListSorted
	case .Write:
		return .Write
	case .Delete:
		return .Delete
	case .Delete_Version:
		return .DeleteVersion
	case .Clear:
		return .Clear
	}
	return .Get
}

@(private = "file")
op_build_record :: proc(op: ^DataStore_Op, value: string) {
	sort_value, has_sort := data_store_value_sort_value(value)
	now := data_store_now()
	data_store_free_record(&op.record)
	op.record = DataStore_Record {
		key          = strings.clone(op.key),
		value        = strings.clone(value),
		version      = op.found ? op.old.version + 1 : 1,
		created_time = op.found ? op.old.created_time : now,
		updated_time = now,
		metadata     = strings.clone(op.found ? op.old.metadata : "{}"),
		sort_value   = sort_value,
		has_sort     = has_sort,
	}
	if op.kind == .Set {
		op.record.user_ids = strings.clone(op.user_ids_json)
	} else {
		op.record.user_ids = strings.clone(op.found ? op.old.user_ids : "[]")
	}
}

// Decides what follows a finished read or write. Runs on any thread.
@(private = "file")
op_advance :: proc(op: ^DataStore_Op) {
	if op.err != "" {
		op.stage = .Done
		return
	}
	#partial switch op.stage {
	case .Read:
		#partial switch op.kind {
		case .Set:
			op_build_record(op, op.value_json)
			op.stage = .Write
		case .Increment:
			base := op.found && op.old.has_sort ? op.old.sort_value : 0
			value := fmt.aprintf("%v", base + op.delta)
			defer delete(value)
			op_build_record(op, value)
			op.record.sort_value = base + op.delta
			op.record.has_sort = true
			op.stage = .Write
		case .Update:
			op.stage = .Transform
		case .Remove:
			op.stage = op.found ? .Delete : .Done
		case:
			op.stage = .Done
		}
	case .List_Versions, .List_Sorted:
		op_build_pages(op)
		op.stage = .Done
	case .Write:
		op.written = true
		op.stage = .Done
	case:
		op.stage = .Done
	}
}

@(private = "file")
op_build_pages :: proc(op: ^DataStore_Op) {
	entries := make([dynamic]DataStore_Page_Entry, 0, len(op.records))
	sorted := op.kind == .Get_Sorted
	for &record in op.records {
		value := sorted ? record.sort_value : record.created_time
		include :=
			(!sorted || record.has_sort) &&
			!(op.query.has_min && value < op.query.min) &&
			!(op.query.has_max && value > op.query.max)
		if include {append(&entries, data_store_move_record_to_entry(&record))}
	}
	data_store_free_records(&op.records)
	if sorted {
		slice.sort_by(entries[:], proc(a, b: DataStore_Page_Entry) -> bool {
			if a.sort_value != b.sort_value {return a.sort_value < b.sort_value}
			return a.key < b.key
		})
	} else {
		slice.sort_by(entries[:], proc(a, b: DataStore_Page_Entry) -> bool {
			if a.created_time != b.created_time {return a.created_time < b.created_time}
			return a.version < b.version
		})
	}
	if op.query.descending {slice.reverse(entries[:])}
	op.entries = entries[:]
}

// One round of disk or network work. Runs on any thread and never touches Luau.
@(private = "file")
op_execute :: proc(op: ^DataStore_Op) {
	service := op.service
	if op.http {
		op.response.status, op.response.body, op.response.err = data_store_http_execute(
			service,
			&op.spec,
		)
		return
	}

	// Held from the read to the write, so a native plugin cannot write in between.
	sync.mutex_lock(&service.mutex)
	defer sync.mutex_unlock(&service.mutex)
	if op.err = data_store_ensure_db(service); op.err != "" {
		op.stage = .Done
		return
	}
	for op.stage != .Transform && op.stage != .Done {
		#partial switch op.stage {
		case .Read:
			op.old, op.found, op.err = data_store_rocksdb_read_current(
				service,
				op.name,
				op.scope,
				op.key,
			)
		case .Read_Version:
			op.old, op.found, op.err = data_store_rocksdb_read_version(
				service,
				op.name,
				op.scope,
				op.key,
				op.version,
			)
		case .List_Versions:
			op.records, op.err = data_store_rocksdb_list_versions(
				service,
				op.name,
				op.scope,
				op.key,
			)
		case .List_Sorted:
			op.records, op.err = data_store_rocksdb_list_sorted(service, op.name, op.scope)
		case .Write:
			if op.kind == .Update && op_changed_since_read(op) {continue}
			op.err = data_store_rocksdb_write_record(
				service,
				op.name,
				op.scope,
				&op.record,
				&op.old,
				op.found,
				true,
			)
		case .Delete:
			op.err = data_store_rocksdb_delete_current(
				service,
				op.name,
				op.scope,
				op.key,
				&op.old,
			)
		case .Delete_Version:
			op.err = data_store_rocksdb_delete_version(
				service,
				op.name,
				op.scope,
				op.key,
				op.version,
			)
		case .Clear:
			op.err = data_store_rocksdb_clear(service, op.name, op.scope)
		}
		op_advance(op)
	}
}

// The transform ran without the lock. If something else wrote the key meanwhile,
// it runs again on the new value.
@(private = "file")
op_changed_since_read :: proc(op: ^DataStore_Op) -> bool {
	current, found, err := data_store_rocksdb_read_current(op.service, op.name, op.scope, op.key)
	if err != "" {
		op.err = err
		op.stage = .Done
		return true
	}
	if found == op.found && (!found || current.version == op.old.version) {
		data_store_free_record(&current)
		return false
	}
	data_store_free_record(&op.old)
	op.old, op.found = current, found
	op.stage = .Transform
	return true
}

// Main thread. Works out the HTTP request, which can call schematic functions.
@(private = "file")
op_prepare_http :: proc(op: ^DataStore_Op, L: ^vm.State) {
	if op.err = data_store_ensure_db(op.service); op.err != "" {return}
	if op.err = data_store_http_thread_error(L, op.service); op.err != "" {return}
	data_store_http_spec_free(&op.spec)
	op.spec = {}
	delete(op.response.body)
	delete(op.response.err)
	op.response = {}
	params := op_params(op)
	op.err = data_store_http_resolve(L, op.service, op_backend(op), &params, &op.spec)
	data_store_http_limits(op.service, &op.spec)
}

// Main thread. Reads the response, which can call schematic functions.
@(private = "file")
op_finish_http :: proc(op: ^DataStore_Op, L: ^vm.State) {
	params := op_params(op)
	backend := op_backend(op)
	#partial switch op.stage {
	case .Read, .Read_Version:
		data_store_free_record(&op.old)
		op.old, op.found, op.err = data_store_http_read_record(
			L,
			op.service,
			backend,
			&params,
			&op.response,
		)
	case .List_Versions, .List_Sorted:
		op.records, op.err = data_store_http_list_records(
			L,
			op.service,
			backend,
			&params,
			&op.response,
		)
	case:
		op.err = data_store_http_op_only(L, op.service, backend, &params, &op.response)
	}
	op_advance(op)
}

// Main thread. Runs the UpdateAsync function on the value that was read.
@(private = "file")
op_transform :: proc(op: ^DataStore_Op, L: ^vm.State) {
	op.stage = .Done
	if L == nil {
		op.err = strings.clone("DataStore:UpdateAsync was interrupted by shutdown")
		return
	}
	top := vm.StackTop(L)
	defer vm.SetStackTop(L, top)
	vm.PushRegistryReference(L, op.transform_ref)
	if op.found {
		data_store_push_value_text(L, op.datatypes_registry, op.enums_registry, op.old.value)
	} else {
		vm.PushNil(L)
	}
	ok, call_err := vm.ProtectedCall(L, 1, 1)
	if !ok {
		op.err = call_err
		return
	}
	if vm.IsNoneOrNil(L, -1) {return}
	value, encode_err := data_store_encode_value(L, -1)
	if encode_err != "" {
		op.err = strings.clone(encode_err)
		return
	}
	defer delete(value)
	op_build_record(op, value)
	op.stage = .Write
}

// Main thread. Carries an operation on until it needs a worker or is done.
// With `inline`, the disk or network work happens here and now instead.
@(private = "file")
op_drive :: proc(op: ^DataStore_Op, L: ^vm.State, inline: bool) {
	for {
		if op.err != "" {op.stage = .Done}
		#partial switch op.stage {
		case .Done:
			return
		case .Transform:
			op_transform(op, L)
			continue
		}
		if op.http {
			op_prepare_http(op, L)
			if op.err != "" {continue}
		}
		if !inline {
			op_enqueue(op)
			return
		}
		op_execute(op)
		if op.http {op_finish_http(op, L)}
	}
}

@(private = "file")
op_push_info :: proc(L: ^vm.State, record: ^DataStore_Record) {
	data_store_push_key_info(
		L,
		record.version,
		record.created_time,
		record.updated_time,
		record.metadata,
		record.user_ids,
	)
}

@(private = "file")
op_push_results :: proc(op: ^DataStore_Op, L: ^vm.State) -> i32 {
	switch op.kind {
	case .Get, .Get_Version, .Remove:
		if !op.found {
			vm.PushNil(L)
			if op.kind == .Remove {return 1}
			vm.PushNil(L)
			return 2
		}
		data_store_push_value_text(L, op.datatypes_registry, op.enums_registry, op.old.value)
		op_push_info(L, &op.old)
		return 2
	case .Update, .Increment:
		if !op.written {
			vm.PushNil(L)
			return 1
		}
		data_store_push_value_text(L, op.datatypes_registry, op.enums_registry, op.record.value)
		op_push_info(L, &op.record)
		return 2
	case .List_Versions, .Get_Sorted:
		pages := new(DataStore_Pages)
		pages^ = DataStore_Pages {
			entries            = op.entries,
			page_size          = op.query.size,
			datatypes_registry = op.datatypes_registry,
			enums_registry     = op.enums_registry,
		}
		op.entries = nil
		vm.PushUserdata(&vm.VM{L = L}, pages, &data_store_pages_binding)
		return 1
	case .Set, .Remove_Version, .Clear:
	}
	return 0
}

@(private = "file")
op_enqueue :: proc(op: ^DataStore_Op) {
	service := op.service
	state := &service.async
	sync.atomic_store(&op.io_done, false)
	op.state = .Running

	sync.mutex_lock(&state.mutex)
	append(&state.ready, op)
	free_slot := -1
	active := 0
	for running, slot in state.worker_active {
		if running {active += 1} else if free_slot < 0 {free_slot = slot}
	}
	// RocksDB calls take turns anyway, so one worker is enough for them.
	start := free_slot >= 0 && (active == 0 || op.http)
	if start {state.worker_active[free_slot] = true}
	sync.mutex_unlock(&state.mutex)
	if !start {return}

	if state.workers[free_slot] != nil {thread.destroy(state.workers[free_slot])}
	worker := new(DataStore_Worker)
	worker^ = {service, free_slot}
	state.workers[free_slot] = thread.create_and_start_with_data(
		worker,
		data_store_worker,
		name = "Kinemium DataStore",
	)
	if state.workers[free_slot] == nil {
		// No thread to be had: do the work here rather than lose it.
		data_store_worker(worker)
	}
}

@(private = "file")
data_store_worker :: proc(data: rawptr) {
	worker := cast(^DataStore_Worker)data
	state := &worker.service.async
	slot := worker.slot
	free(worker)
	for {
		sync.mutex_lock(&state.mutex)
		if len(state.ready) == 0 {
			state.worker_active[slot] = false
			sync.mutex_unlock(&state.mutex)
			return
		}
		op := state.ready[0]
		ordered_remove(&state.ready, 0)
		sync.mutex_unlock(&state.mutex)

		{
			context.allocator = op.allocator
			op_execute(op)
		}
		sync.atomic_store(&op.io_done, true)
	}
}

@(private = "file")
data_store_scheduler :: proc(service: ^DataStoreService) -> ^TaskScheduler {
	scheduler := cast(^TaskScheduler)DataModel_Get_Service(service.data_model, "TaskScheduler")
	if scheduler == nil || scheduler.destroyed || scheduler.L == nil {return nil}
	return scheduler
}

// The coroutine that schematic functions and transforms run on while the script
// that made the call is suspended.
@(private = "file")
data_store_callback_state :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	op: ^DataStore_Op,
) -> ^vm.State {
	if L == nil {return nil}
	state := &service.async
	if state.callbacks == nil {
		state.callbacks = vm.NewThread(L)
		state.callbacks_ref = vm.RetainValue(L)
		vm.Pop(L)
	}
	vm.SetThreadSecurityCapabilities(state.callbacks, op.capabilities)
	vm.SetThreadActorPhase(state.callbacks, op.actor, false)
	return state.callbacks
}

@(private = "file")
data_store_resume :: proc(op: ^DataStore_Op, L: ^vm.State) {
	op.state = .Finished
	if op.thread == nil || L == nil {return}
	scheduler := data_store_scheduler(op.service)
	if scheduler == nil ||
	   vm.CapabilitiesRevoked(op.capabilities) ||
	   vm.ThreadStatus(L, op.thread) != .Suspended {return}
	// data_store_finish_call reads this back on the script's own coroutine.
	arguments := i32(1)
	vm.PushBoolean(op.thread, op.err == "")
	if op.err != "" {
		vm.PushString(op.thread, op.err)
		arguments += 1
	} else {
		arguments += op_push_results(op, op.thread)
	}
	queue_task(
		scheduler,
		Scheduled_Task {
			thread = op.thread,
			thread_ref = op.thread_ref,
			capabilities = op.capabilities,
			argument_count = arguments,
			wake_time = scheduler.elapsed,
			wake_frame = scheduler.frame,
			parallel = op.parallel,
		},
	)
	op.thread_ref = -1
}

// Runs when a waiting script resumes: returns the answer, or raises the error
// inside the call so that pcall around it works.
data_store_finish_call :: proc "c" (L: ^vm.State, status: i32) -> i32 {
	context = tracy.DefaultContext()
	count := vm.StackTop(L)
	if count == 0 || !vm.IsBoolean(L, 1) {return i32(count)}
	if vm.ArgBoolean(L, 1) {return i32(count - 1)}
	message, _ := vm.ToString(L, 2)
	return vm.RaiseError(L, message)
}

@(private = "file")
data_store_step_op :: proc(op: ^DataStore_Op, L: ^vm.State, finished_io: bool) {
	op.busy = true
	context.allocator = op.allocator
	callbacks := L
	if op.http || op.stage == .Transform {
		callbacks = data_store_callback_state(op.service, L, op)
	}
	if finished_io && op.http && op.stage != .Done {op_finish_http(op, callbacks)}
	op_drive(op, callbacks, inline = false)
	op.busy = false
	if op.stage != .Done {return}
	if op.thread != nil && op.thread == op.service.async.calling {
		// It ended before its script even yielded. The next pump resumes it.
		op.state = .Running
		sync.atomic_store(&op.io_done, true)
		return
	}
	data_store_resume(op, L)
}

DataStore_Pending_Access :: struct {
	reads:  bool,
	writes: bool,
}

// Starts every queued operation that no earlier one has to finish before.
@(private = "file")
data_store_start_ready :: proc(service: ^DataStoreService, L: ^vm.State) {
	state := &service.async
	keys := make(map[u64]DataStore_Pending_Access, context.temp_allocator)
	stores := make(map[u64]DataStore_Pending_Access, context.temp_allocator)
	whole := make(map[u64]DataStore_Pending_Access, context.temp_allocator)
	for index := 0; index < len(state.ops); index += 1 {
		op := state.ops[index]
		if op.state == .Finished {continue}
		writes := op_writes(op)
		if op.state == .Queued {
			earlier: DataStore_Pending_Access
			if op_whole_store(op) {
				earlier = stores[op.store_hash]
			} else {
				key, store := keys[op.key_hash], whole[op.store_hash]
				earlier = {key.reads || store.reads, key.writes || store.writes}
			}
			if !earlier.writes && !(writes && earlier.reads) {
				data_store_step_op(op, L, false)
				if op.state == .Finished {continue}
			}
		}
		note :: proc(pending: ^map[u64]DataStore_Pending_Access, key: u64, writes: bool) {
			access := pending[key]
			if writes {access.writes = true} else {access.reads = true}
			pending[key] = access
		}
		note(&stores, op.store_hash, writes)
		if op_whole_store(op) {
			note(&whole, op.store_hash, writes)
		} else {
			note(&keys, op.key_hash, writes)
		}
	}
}

@(private = "file")
data_store_pump :: proc(service: ^DataStoreService, L: ^vm.State) {
	state := &service.async
	state.pump_depth += 1
	for index := 0; index < len(state.ops); index += 1 {
		op := state.ops[index]
		if op.state != .Running || op.busy || !sync.atomic_load(&op.io_done) {continue}
		data_store_step_op(op, L, true)
	}
	data_store_start_ready(service, L)
	state.pump_depth -= 1
	if state.pump_depth > 0 {return}
	kept := 0
	for op in state.ops {
		if op.state == .Finished {
			op_free(op, L)
		} else {
			state.ops[kept] = op
			kept += 1
		}
	}
	resize(&state.ops, kept)
}

// For calls that cannot yield. Returns an error where waiting would never end.
@(private = "file")
data_store_wait_for_earlier :: proc(op: ^DataStore_Op, L: ^vm.State) -> bool {
	state := &op.service.async
	for {
		conflict, working := false, false
		for other in state.ops {
			if other.state == .Finished {continue}
			if other.state == .Running && !other.busy {working = true}
			if ops_conflict(other, op) {
				if other.busy {return false}
				conflict = true
			}
		}
		if !conflict {return true}
		if state.pump_depth > 0 && !working {return false}
		data_store_pump(op.service, L)
		time.sleep(200 * time.Microsecond)
	}
}

@(private = "file")
data_store_run :: proc(L: ^vm.State, op: ^DataStore_Op) -> (i32, bool) {
	service := op.service
	data_store_resolve_backend(service)
	op.http = service.backend_kind == .Http
	op.capabilities = vm.GetThreadSecurityCapabilities(L)
	op.actor = vm.ThreadActor(L)
	op.parallel = vm.ThreadIsParallel(L)

	// RemoveDataStore belongs to the service and still returns when it is done.
	scheduler := data_store_scheduler(service)
	if thread.IS_SUPPORTED && op.kind != .Clear && vm.IsYieldable(L) && scheduler != nil {
		op.thread = L
		vm.PushCurrentThread(L)
		op.thread_ref = vm.RetainValue(L)
		vm.Pop(L)
		append(&service.async.ops, op)
		// Long queues start on the next frame, so a burst of calls stays cheap.
		if len(service.async.ops) <= DATASTORE_START_NOW_LIMIT && !op.parallel {
			service.async.calling = L
			data_store_start_ready(service, scheduler.L)
			service.async.calling = nil
		}
		vm.SetStackTop(L, 0)
		return vm.YieldThread(L), true
	}

	if !data_store_wait_for_earlier(op, L) {
		op_free(op, L)
		return data_store_raise(
			L,
			"DataStore: this key is being updated by the function that made this call",
		)
	}
	op_drive(op, L, inline = true)
	if op.err != "" {
		message := strings.clone(op.err, context.temp_allocator)
		op_free(op, L)
		return data_store_raise(L, message)
	}
	count := op_push_results(op, L)
	op_free(op, L)
	return count, true
}

DataStore_Update :: proc(registry: ^Registry, L: ^vm.State) {
	service := data_store_existing(registry)
	if service == nil || L == nil || len(service.async.ops) == 0 {return}
	data_store_pump(service, L)
}

// Finishes what scripts already asked for. Used before the runtime closes.
DataStore_Flush :: proc(registry: ^Registry, L: ^vm.State, timeout := 30 * time.Second) {
	service := data_store_existing(registry)
	if service == nil || L == nil {return}
	started := time.tick_now()
	for len(service.async.ops) > 0 && time.tick_since(started) < timeout {
		data_store_pump(service, L)
		time.sleep(time.Millisecond)
	}
	if left := len(service.async.ops); left > 0 {
		fmt.eprintfln("[DataStore] %d calls were still waiting at shutdown", left)
	}
}

// The script behind this thread was cancelled. Its call still completes.
DataStore_Forget_Thread :: proc(data_model: ^DataModel, L, target: ^vm.State) -> bool {
	if data_model == nil {return false}
	service := data_store_existing(data_model.registry)
	if service == nil {return false}
	forgotten := false
	for op in service.async.ops {
		if op.thread != target || target == nil {continue}
		op.thread = nil
		if op.thread_ref >= 0 && !vm.Is_Closing() {vm.ReleaseValue(L, op.thread_ref)}
		op.thread_ref = -1
		forgotten = true
	}
	return forgotten
}

data_store_existing :: proc(registry: ^Registry) -> ^DataStoreService {
	if registry == nil {return nil}
	descriptor := Find_Service(registry, "DataStoreService")
	if descriptor == nil || descriptor.object == nil {return nil}
	return cast(^DataStoreService)descriptor.object
}

// The backend is about to change, so let it answer what it was already asked.
data_store_drain :: proc(service: ^DataStoreService, L: ^vm.State) {
	for len(service.async.ops) > 0 && service.async.pump_depth == 0 {
		data_store_pump(service, L)
		time.sleep(200 * time.Microsecond)
	}
}

// Luau may be gone here. Writes that need no more Luau still reach the disk.
data_store_async_destroy :: proc(service: ^DataStoreService) {
	state := &service.async
	for op in state.ops {
		for op.state == .Running && !sync.atomic_load(&op.io_done) {
			time.sleep(200 * time.Microsecond)
		}
		context.allocator = op.allocator
		if op.state == .Running && op.http {op_finish_http(op, nil)}
		if op.state != .Finished && op_writes(op) {op_drive(op, nil, inline = true)}
		if op.err != "" {fmt.eprintln("[DataStore]", op.err)}
		op_free(op, nil)
	}
	for worker in state.workers {if worker != nil {thread.destroy(worker)}}
	delete(state.ops)
	delete(state.ready)
}

data_store_get_async :: proc(L: ^vm.State, handle: ^DataStore_Handle, key: string) -> (i32, bool) {
	if key == "" {return data_store_raise(L, "DataStore:GetAsync requires a key")}
	return data_store_run(L, op_from_handle(handle, .Get, key))
}

data_store_set_async :: proc(L: ^vm.State, handle: ^DataStore_Handle, key: string) -> (i32, bool) {
	if key == "" {return data_store_raise(L, "DataStore:SetAsync requires a key")}
	value_json, encode_err := data_store_encode_value(L, 3)
	if encode_err != "" {return data_store_raise(L, encode_err)}
	user_ids_json: string
	if vm.IsTable(L, 4) {
		user_ids_json, encode_err = data_store_encode_value(L, 4)
		if encode_err != "" {
			delete(value_json)
			return data_store_raise(L, encode_err)
		}
	} else {
		user_ids_json = strings.clone("[]")
	}
	op := op_from_handle(handle, .Set, key)
	op.value_json = value_json
	op.user_ids_json = user_ids_json
	return data_store_run(L, op)
}

data_store_update_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:UpdateAsync requires a key")}
	if !vm.IsFunction(L, 3) {
		return data_store_raise(L, "DataStore:UpdateAsync requires a transform function")
	}
	op := op_from_handle(handle, .Update, key)
	op.transform_ref = vm.RetainValue(L, 3)
	return data_store_run(L, op)
}

data_store_remove_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:RemoveAsync requires a key")}
	return data_store_run(L, op_from_handle(handle, .Remove, key))
}

data_store_increment_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:IncrementAsync requires a key")}
	delta := vm.ArgNumber(L, 3)
	if delta != delta {
		return data_store_raise(L, "DataStore:IncrementAsync delta must be a number")
	}
	op := op_from_handle(handle, .Increment, key)
	op.delta = delta
	return data_store_run(L, op)
}

data_store_get_version_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:GetVersionAsync requires a key")}
	version, version_ok := strconv.parse_i64(vm.ArgString(L, 3))
	if !version_ok {
		return data_store_raise(L, "DataStore:GetVersionAsync requires a valid version")
	}
	op := op_from_handle(handle, .Get_Version, key)
	op.version = version
	return data_store_run(L, op)
}

data_store_remove_version_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:RemoveVersionAsync requires a key")}
	version, version_ok := strconv.parse_i64(vm.ArgString(L, 3))
	if !version_ok {
		return data_store_raise(L, "DataStore:RemoveVersionAsync requires a valid version")
	}
	op := op_from_handle(handle, .Remove_Version, key)
	op.version = version
	return data_store_run(L, op)
}

@(private = "file")
data_store_page_query :: proc(
	L: ^vm.State,
	size_index, min_index, max_index: int,
) -> (
	query: DataStore_Page_Query,
) {
	query.size = clamp(int(vm.ArgOptionalNumber(L, size_index, 25)), 1, DATASTORE_MAX_PAGE_SIZE)
	query.has_min = !vm.IsNoneOrNil(L, min_index)
	if query.has_min {query.min = vm.ArgNumber(L, min_index)}
	query.has_max = !vm.IsNoneOrNil(L, max_index)
	if query.has_max {query.max = vm.ArgNumber(L, max_index)}
	return
}

data_store_list_versions_async :: proc(
	L: ^vm.State,
	handle: ^DataStore_Handle,
	key: string,
) -> (
	i32,
	bool,
) {
	if key == "" {return data_store_raise(L, "DataStore:ListVersionsAsync requires a key")}
	query := data_store_page_query(L, 6, 4, 5)
	query.descending = strings.contains(vm.ArgOptionalString(L, 3, ""), "Descending")
	op := op_from_handle(handle, .List_Versions, key)
	op.query = query
	return data_store_run(L, op)
}

data_store_get_sorted_async :: proc(L: ^vm.State, handle: ^DataStore_Handle) -> (i32, bool) {
	if !handle.ordered {
		return data_store_raise(
			L,
			"DataStore:GetSortedAsync is only available on OrderedDataStore",
		)
	}
	query := data_store_page_query(L, 3, 4, 5)
	query.descending = !vm.ArgOptionalBoolean(L, 2, true)
	op := op_from_handle(handle, .Get_Sorted, "")
	op.query = query
	return data_store_run(L, op)
}

data_store_remove_all :: proc(
	service: ^DataStoreService,
	L: ^vm.State,
	name, scope: string,
) -> (
	i32,
	bool,
) {
	return data_store_run(L, op_new(service, .Clear, name, scope, ""))
}
