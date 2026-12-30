#+build !js

package services
// wire:service

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import tracy "../util/odin-tracy"
import vm "../vm"
import "base:runtime"
import "core:crypto/sha2"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:thread"
import "core:time"

Filesystem_Class := classes.Class_Info {
	name   = "Filesystem",
	parent = &Service_Class,
}

Filesystem :: struct {
	using service: Service,
	call_count:    i64,
	async_jobs:    [dynamic]^Filesystem_Async_Job,
	next_async_id: i64,
}

Filesystem_Async_Operation :: enum {
	Path_Exists,
	Is_Directory,
	Create_File,
	Create_Folder,
	Delete_Path,
	Rename_Path,
	Move_Path,
	Copy_Path,
	Read_File,
	Get_File_Version,
	Write_File,
	Write_File_Atomic,
	Delete_File,
	Extract_Zip,
	List_Directory,
}

Filesystem_Async_Job :: struct {
	id:            i64,
	operation:     Filesystem_Async_Operation,
	path:          string,
	argument:      string,
	content:       string,
	worker:        ^thread.Thread,
	complete:      bool,
	result_bool:   bool,
	result_nil:    bool,
	result_string: string,
	result_bytes:  []u8,
	entries:       []Project_Entry,
	error:         string,
}

FILESYSTEM_ASYNC_MAX_WORKERS :: 4

filesystem_async_operation :: proc(name: string) -> (Filesystem_Async_Operation, bool) {
	switch name {
	case "PathExists":
		return .Path_Exists, true
	case "IsDirectory":
		return .Is_Directory, true
	case "CreateFile":
		return .Create_File, true
	case "CreateFolder":
		return .Create_Folder, true
	case "DeletePath":
		return .Delete_Path, true
	case "RenamePath":
		return .Rename_Path, true
	case "MovePath":
		return .Move_Path, true
	case "CopyPath":
		return .Copy_Path, true
	case "ReadFile":
		return .Read_File, true
	case "GetFileVersion":
		return .Get_File_Version, true
	case "WriteFile":
		return .Write_File, true
	case "WriteFileAtomic":
		return .Write_File_Atomic, true
	case "DeleteFile":
		return .Delete_File, true
	case "ExtractZip":
		return .Extract_Zip, true
	case "ListDirectory":
		return .List_Directory, true
	}
	return {}, false
}

filesystem_async_worker :: proc(worker: ^thread.Thread) {
	tracy.ZoneNC("Filesystem Request Worker", 0x59B6D8)
	context.allocator = runtime.heap_allocator()
	job := cast(^Filesystem_Async_Job)worker.data
	switch job.operation {
	case .Path_Exists:
		job.result_bool = fsutil.Exists(job.path)
	case .Is_Directory:
		job.result_bool = fsutil.Is_Directory(job.path)
	case .Create_File, .Create_Folder:
		if Project_Name_Is_Valid(job.argument) {
			path, ok := Project_Join_Path(job.path, job.argument)
			if ok {
				defer delete(path)
				if !os.exists(path) {
					if job.operation == .Create_File {
						if fsutil.Write_File(path, []u8{}) == nil {
							job.result_string = strings.clone(path, runtime.heap_allocator())
						}
					} else if fsutil.Make_Directory_All(path) == nil {
						job.result_string = strings.clone(path, runtime.heap_allocator())
					}
				}
			}
		}
	case .Delete_Path:
		if os.exists(job.path) {
			if os.is_directory(job.path) {
				job.result_bool = fsutil.Remove_All(job.path) == nil
			} else {
				job.result_bool = fsutil.Remove(job.path) == nil
			}
		}
	case .Rename_Path:
		if fsutil.Exists(job.path) && Project_Name_Is_Valid(job.argument) {
			parent, parent_ok := Project_Entry_Parent(job.path)
			if parent_ok {
				destination, join_ok := Project_Join_Path(parent, job.argument)
				if join_ok {
					defer delete(destination)
					if !os.exists(destination) ||
					   Project_Is_Case_Only_Rename(job.path, destination) {
						job.result_bool = fsutil.Rename(job.path, destination) == nil
					}
				}
			}
		}
	case .Move_Path:
		if fsutil.Exists(job.path) &&
		   fsutil.Is_Directory(job.argument) &&
		   !Project_Is_Same_Or_Descendant(job.argument, job.path) {
			destination, ok := Project_Join_Path(job.argument, Project_Entry_Name(job.path))
			if ok {
				defer delete(destination)
				if !os.exists(destination) || Project_Is_Case_Only_Rename(job.path, destination) {
					job.result_bool = fsutil.Rename(job.path, destination) == nil
				}
			}
		}
	case .Copy_Path:
		if fsutil.Exists(job.path) &&
		   fsutil.Is_Directory(job.argument) &&
		   !Project_Is_Same_Or_Descendant(job.argument, job.path) {
			destination, ok := Project_Unique_Child_Path(
				job.argument,
				Project_Entry_Name(job.path),
			)
			if ok {
				defer delete(destination)
				if Project_Copy_Entry(job.path, destination) {
					job.result_string = strings.clone(destination, runtime.heap_allocator())
				}
			}
		}
	case .Read_File:
		if !fsutil.Is_File(job.path) {
			job.result_nil = true
		} else if data, err := os.read_entire_file(job.path, runtime.heap_allocator());
		   err == nil {
			job.result_bytes = data
		} else {
			job.result_nil = true
		}
	case .Get_File_Version:
		info, err := os.stat(job.path, context.allocator)
		if err != nil || info.type != .Regular {
			job.result_nil = true
		} else {
			job.result_string = fmt.aprintf(
				"%d:%d:%d:%d",
				info.device,
				info.inode,
				info.size,
				time.time_to_unix_nano(info.modification_time),
			)
		}
		if err == nil {os.file_info_delete(info, context.allocator)}
	case .Write_File:
		content := job.content
		if content == "" {content = job.argument}
		job.result_bool = fsutil.Write_File(job.path, transmute([]u8)content) == nil
	case .Write_File_Atomic:
		content := job.content
		if content == "" {content = job.argument}
		job.result_bool = project_write_atomic(job.path, content)
	case .Delete_File:
		info, err := os.lstat(job.path, context.allocator)
		if err == nil {
			job.result_bool = info.type == .Regular && os.remove(job.path) == nil
			os.file_info_delete(info, context.allocator)
		}
	case .Extract_Zip:
		archive, ok := kineffi.Zip_Open(job.path)
		if ok {
			defer kineffi.Zip_Close(archive)
			job.result_bool = kineffi.Zip_Extract_All(archive, job.argument)
		}
	case .List_Directory:
		entries, ok := project_directory_scan(job.path, runtime.heap_allocator())
		job.entries = entries
		job.result_nil = !ok
	}
}

filesystem_async_pump :: proc(service: ^Filesystem) {
	if service == nil {return}
	active := 0
	for job in service.async_jobs {
		if job.worker != nil && !job.complete {
			active += 1
			if thread.is_done(job.worker) {
				thread.join(job.worker)
				thread.destroy(job.worker)
				job.worker = nil
				job.complete = true
				active -= 1
			}
		}
	}
	for job in service.async_jobs {
		if active >= FILESYSTEM_ASYNC_MAX_WORKERS {break}
		if job.complete || job.worker != nil {continue}
		worker := thread.create(filesystem_async_worker)
		if worker == nil {
			job.error = strings.clone(
				"Could not start filesystem worker",
				runtime.heap_allocator(),
			)
			job.complete = true
			continue
		}
		job.worker = worker
		worker.data = job
		thread.start(worker)
		active += 1
	}
}

Filesystem_Request_Async :: proc(
	service: ^Filesystem,
	method, path, argument, content: string,
) -> (
	i64,
	bool,
) {
	if service == nil {return 0, false}
	operation, ok := filesystem_async_operation(method)
	if !ok {return 0, false}
	allocator := runtime.heap_allocator()
	job := new(Filesystem_Async_Job)
	job.id = service.next_async_id + 1
	service.next_async_id = job.id
	job.operation = operation
	job.path = strings.clone(path, allocator)
	job.argument = strings.clone(argument, allocator)
	job.content = strings.clone(content, allocator)
	append(&service.async_jobs, job)
	filesystem_async_pump(service)
	return job.id, true
}

Filesystem_Poll_Async :: proc(service: ^Filesystem, id: i64) -> (^Filesystem_Async_Job, bool) {
	if service == nil || id <= 0 {return nil, false}
	filesystem_async_pump(service)
	for job in service.async_jobs {
		if job.id == id {return job, true}
	}
	return nil, false
}

filesystem_async_job_destroy :: proc(job: ^Filesystem_Async_Job) {
	if job == nil {return}
	allocator := runtime.heap_allocator()
	if job.worker != nil {
		thread.join(job.worker)
		thread.destroy(job.worker)
	}
	delete(job.path, allocator)
	delete(job.argument, allocator)
	delete(job.content, allocator)
	delete(job.result_string, allocator)
	delete(job.result_bytes, allocator)
	project_directory_entries_free(job.entries)
	delete(job.error, allocator)
	free(job)
}

Filesystem_Consume_Async :: proc(service: ^Filesystem, job: ^Filesystem_Async_Job) {
	if service == nil || job == nil {return}
	for index in 0 ..< len(service.async_jobs) {
		candidate := service.async_jobs[index]
		if candidate == job {
			filesystem_async_job_destroy(job)
			ordered_remove(&service.async_jobs, index)
			return
		}
	}
}

Filesystem_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(Filesystem)
	service.service = Service_Init(&Filesystem_Class, "Filesystem", data_model)
	return &service.object
}

Filesystem_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^Filesystem)object
	switch key {
	case "RequestAsync",
	     "PollAsync",
	     "PathExists",
	     "IsDirectory",
	     "CreateFile",
	     "CreateFolder",
	     "DeletePath",
	     "RenamePath",
	     "MovePath",
	     "CopyPath",
	     "ReadFile",
	     "GetFileVersion",
	     "HashSource",
	     "WriteFile",
	     "WriteFileAtomic",
	     "DeleteFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return false
		}

		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

Filesystem_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^Filesystem)object
	switch method {
	case "RequestAsync":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:RequestAsync() requires Internals capability"),
				true
		}
		request_id, ok := Filesystem_Request_Async(
			service,
			vm.ArgString(L, 2),
			vm.ArgString(L, 3),
			vm.ArgString(L, 4),
			vm.ArgString(L, 5),
		)
		if ok {
			vm.PushNumber(L, f64(request_id))
		} else {
			vm.PushNil(L)
		}
		return 1, true
	case "PollAsync":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:PollAsync() requires Internals capability"), true
		}
		request_id := i64(vm.ArgNumber(L, 2))
		job, found := Filesystem_Poll_Async(service, request_id)
		if !found {
			vm.PushBoolean(L, true)
			vm.PushNil(L)
			vm.PushString(L, "Unknown filesystem request")
			return 3, true
		}
		if !job.complete {
			vm.PushBoolean(L, false)
			vm.PushNil(L)
			vm.PushNil(L)
			return 3, true
		}
		vm.PushBoolean(L, true)
		if job.error != "" {
			vm.PushNil(L)
			vm.PushString(L, job.error)
		} else {
			switch job.operation {
			case .Path_Exists,
			     .Is_Directory,
			     .Delete_Path,
			     .Rename_Path,
			     .Move_Path,
			     .Write_File,
			     .Write_File_Atomic,
			     .Delete_File,
			     .Extract_Zip:
				vm.PushBoolean(L, job.result_bool)
				vm.PushNil(L)
			case .Create_File, .Create_Folder, .Copy_Path:
				vm.PushString(L, job.result_string)
				vm.PushNil(L)
			case .Read_File:
				if job.result_nil {
					vm.PushNil(L)
				} else {
					vm.PushBytes(L, job.result_bytes)
				}
				vm.PushNil(L)
			case .Get_File_Version:
				if job.result_nil {
					vm.PushNil(L)
				} else {
					vm.PushString(L, job.result_string)
				}
				vm.PushNil(L)
			case .List_Directory:
				if job.result_nil {
					vm.PushNil(L)
				} else {
					Project_Push_Entries(L, job.entries)
				}
				vm.PushNil(L)
			}
		}
		Filesystem_Consume_Async(service, job)
		return 3, true
	case "PathExists":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:PathExists() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)

		vm.PushBoolean(L, fsutil.Exists(path))
		return 1, true
	case "IsDirectory":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:IsDirectory() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)

		vm.PushBoolean(L, fsutil.Is_Directory(path))
		return 1, true
	case "CreateFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:CreateFile() requires Internals capability"), true
		}

		parent := vm.ArgString(L, 2)
		name := vm.ArgString(L, 3)

		if !Project_Name_Is_Valid(name) {
			vm.PushString(L, "")
			return 1, true
		}

		path, ok := Project_Join_Path(parent, name)
		if !ok {
			vm.PushString(L, "")
			return 1, true
		}
		defer delete(path)

		if os.exists(path) || fsutil.Write_File(path, []byte{}) != nil {
			vm.PushString(L, "")
			return 1, true
		}

		vm.PushString(L, path)
		return 1, true
	case "CreateFolder":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:CreateFolder() requires Internals capability"),
				true
		}

		parent := vm.ArgString(L, 2)
		name := vm.ArgString(L, 3)

		if !Project_Name_Is_Valid(name) {
			vm.PushString(L, "")
			return 1, true
		}

		path, ok := Project_Join_Path(parent, name)
		if !ok {
			vm.PushString(L, "")
			return 1, true
		}
		defer delete(path)

		if os.exists(path) || fsutil.Make_Directory_All(path) != nil {
			vm.PushString(L, "")
			return 1, true
		}

		vm.PushString(L, path)
		return 1, true
	case "DeletePath":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:DeletePath() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)

		if !os.exists(path) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		if os.is_directory(path) {
			vm.PushBoolean(L, fsutil.Remove_All(path) == nil)
		} else {
			vm.PushBoolean(L, fsutil.Remove(path) == nil)
		}

		return 1, true
	case "RenamePath":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:RenamePath() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)
		new_name := vm.ArgString(L, 3)

		if !fsutil.Exists(path) || !Project_Name_Is_Valid(new_name) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		parent, ok := Project_Entry_Parent(path)
		if !ok {
			vm.PushBoolean(L, false)
			return 1, true
		}

		destination, join_ok := Project_Join_Path(parent, new_name)
		if !join_ok {
			vm.PushBoolean(L, false)
			return 1, true
		}
		defer delete(destination)

		if os.exists(destination) && !Project_Is_Case_Only_Rename(path, destination) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		vm.PushBoolean(L, fsutil.Rename(path, destination) == nil)
		return 1, true
	case "MovePath":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:MovePath() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)
		new_parent := vm.ArgString(L, 3)

		if !fsutil.Exists(path) || !fsutil.Is_Directory(new_parent) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		if Project_Is_Same_Or_Descendant(new_parent, path) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		destination, ok := Project_Join_Path(new_parent, Project_Entry_Name(path))
		if !ok {
			vm.PushBoolean(L, false)
			return 1, true
		}
		defer delete(destination)

		if os.exists(destination) && !Project_Is_Case_Only_Rename(path, destination) {
			vm.PushBoolean(L, false)
			return 1, true
		}

		vm.PushBoolean(L, fsutil.Rename(path, destination) == nil)
		return 1, true
	case "CopyPath":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:CopyPath() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)
		new_parent := vm.ArgString(L, 3)

		if !fsutil.Exists(path) || !fsutil.Is_Directory(new_parent) {
			vm.PushString(L, "")
			return 1, true
		}

		if Project_Is_Same_Or_Descendant(new_parent, path) {
			vm.PushString(L, "")
			return 1, true
		}

		destination, ok := Project_Unique_Child_Path(new_parent, Project_Entry_Name(path))
		if !ok {
			vm.PushString(L, "")
			return 1, true
		}
		defer delete(destination)

		if !Project_Copy_Entry(path, destination) {
			vm.PushString(L, "")
			return 1, true
		}

		vm.PushString(L, destination)
		return 1, true
	case "GetFileVersion":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:GetFileVersion() requires Internals capability"),
				true
		}


		path := vm.ArgString(L, 2)
		info, err := os.stat(path, context.temp_allocator)
		if err != nil {
			vm.PushNil(L)
			return 1, true
		}
		defer os.file_info_delete(info, context.temp_allocator)
		if info.type != .Regular {
			vm.PushNil(L)
			return 1, true
		}
		vm.PushString(
			L,
			fmt.tprintf(
				"%d:%d:%d:%d",
				info.device,
				info.inode,
				info.size,
				time.time_to_unix_nano(info.modification_time),
			),
		)
		return 1, true
	case "HashSource":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:HashSource() requires Internals capability"), true
		}


		data := vm.ArgString(L, 2)
		ctx: sha2.Context_256
		sha2.init_256(&ctx)
		sha2.update(&ctx, transmute([]u8)data)
		digest: [32]u8
		sha2.final(&ctx, digest[:])
		hex := "0123456789abcdef"
		result: [64]u8
		for b, i in digest {
			result[i * 2] = hex[b >> 4]
			result[i * 2 + 1] = hex[b & 15]
		}
		vm.PushString(L, string(result[:]))
		return 1, true
	case "ReadFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:ReadFile() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)

		if !fsutil.Is_File(path) {
			vm.PushNil(L)
			return 1, true
		}

		data, err := os.read_entire_file(path, context.allocator)
		if err != nil {
			vm.PushNil(L)
			return 1, true
		}
		defer delete(data, context.allocator)

		vm.PushBytes(L, data)
		return 1, true
	case "WriteFileAtomic", "DeleteFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem mutation requires Internals capability"), true
		}
		path := vm.ArgString(L, 2)
		ok: bool
		if method == "DeleteFile" {
			info, err := os.lstat(path, context.allocator)
			if err == nil {
				defer os.file_info_delete(info, context.allocator)
				ok = info.type == .Regular && os.remove(path) == nil
			}
		} else {
			ok = project_write_atomic(path, vm.ArgString(L, 3))
		}
		vm.PushBoolean(L, ok)
		return 1, true
	case "WriteFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "Filesystem:WriteFile() requires Internals capability"), true
		}

		path := vm.ArgString(L, 2)
		content := vm.ArgString(L, 3)

		vm.PushBoolean(L, fsutil.Write_File(path, transmute([]byte)content) == nil)
		return 1, true
	}
	return 0, false
}

Filesystem_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^Filesystem)object
	for job in service.async_jobs {
		filesystem_async_job_destroy(job)
	}
	delete(service.async_jobs)
	classes.Object_Destroy(object)
	free(service)
}

Register_Filesystem_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&Filesystem_Class,
		Filesystem_construct,
		Filesystem_destroy,
		creatable = false,
		get = Filesystem_get,
		namecall = Filesystem_namecall,
	)
}
