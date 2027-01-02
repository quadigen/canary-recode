#+build !js

package services
// wire:service

import assetstore "../assetstore"
import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import serializer "../serializer"
import tracy "../util/odin-tracy"
import vm "../vm"
import "core:fmt"
import "core:path/filepath"
import strings "core:strings"
import "core:sync"
import "core:thread"

ExportService_Class := classes.Class_Info {
	name   = "ExportService",
	parent = &Service_Class,
}

Export_Job :: struct {
	path:     string,
	data:     []u8,
	progress: f32,
	done:     bool,
	failed:   bool,
	error:    serializer.Error,
	mutex:    sync.Mutex,
}

ExportService :: struct {
	using service: Service,
	job:           ^Export_Job,
	worker:        ^thread.Thread,
	progress:      f32,
	finished:      bool,
	last_error:    string,
}

export_job_update_progress :: proc(value: f32, userdata: rawptr) {
	job := cast(^Export_Job)userdata
	sync.mutex_lock(&job.mutex)
	job.progress = value
	sync.mutex_unlock(&job.mutex)
}

export_job_run :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	job := cast(^Export_Job)t.data
	err := serializer.Write_File_Data_Progress(
		job.path,
		job.data,
		nil,
		export_job_update_progress,
		job,
	)
	sync.mutex_lock(&job.mutex)
	job.error = err
	job.failed = !serializer.Error_Is_None(err)
	if !job.failed {job.progress = 1}
	job.done = true
	sync.mutex_unlock(&job.mutex)
}

export_service_collect :: proc(service: ^ExportService) {
	worker := service.worker
	if worker == nil {return}
	if !thread.is_done(worker) {return}
	thread.join(worker)
	thread.destroy(worker)
	service.worker = nil
	job := service.job
	if job == nil {return}
	service.job = nil
	sync.mutex_lock(&job.mutex)
	failed := job.failed
	err := job.error
	service.progress = job.progress
	sync.mutex_unlock(&job.mutex)
	delete(service.last_error)
	service.last_error = ""
	if failed {service.last_error = serializer.Error_String(err)}
	serializer.Error_Delete(&err)
	delete(job.path)
	delete(job.data)
	free(job)
	service.finished = true
}

export_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(ExportService)
	service.service = Service_Init(&ExportService_Class, "ExportService", data_model)
	return &service.object
}

export_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^ExportService)object
	if worker := service.worker; worker != nil {
		thread.join(worker)
		thread.destroy(worker)
		service.worker = nil
	}
	if job := service.job; job != nil {
		serializer.Error_Delete(&job.error)
		delete(job.path)
		delete(job.data)
		free(job)
		service.job = nil
	}
	delete(service.last_error)
	classes.Object_Destroy(object)
	free(service)
}

export_datamodel_to_file :: proc(
	service: ^ExportService,
	L: ^vm.State,
	path: string,
	output_directory := "",
	exported := false,
) -> serializer.Error {
	if path == "" {
		return serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the service, VM, or destination path is missing",
		)
	}
	export_service_collect(service)
	if service.worker != nil {
		return serializer.Error_Make(.Invalid_Argument, -1, "an export is already running")
	}
	data, err := export_datamodel_snapshot(service, L, path, output_directory, exported)
	if !serializer.Error_Is_None(err) {return err}
	defer delete(data)
	tracy.ZoneNC("KINE Compress and Write", 0xD19A66)
	return serializer.Write_File_Data(path, data)
}

export_datamodel_to_file_async :: proc(
	service: ^ExportService,
	L: ^vm.State,
	path: string,
	output_directory := "",
	exported := false,
) -> serializer.Error {
	if path == "" {
		return serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the service, VM, or destination path is missing",
		)
	}
	export_service_collect(service)
	if service.worker != nil {
		return serializer.Error_Make(.Invalid_Argument, -1, "an export is already running")
	}
	data, err := export_datamodel_snapshot(service, L, path, output_directory, exported)
	if !serializer.Error_Is_None(err) {return err}
	job := new(Export_Job)
	job.path = strings.clone(path)
	job.data = data
	worker := thread.create(export_job_run)
	if worker == nil {
		fallback := serializer.Write_File_Data(path, data)
		delete(job.path)
		delete(job.data)
		free(job)
		service.progress = 1 if serializer.Error_Is_None(fallback) else 0
		service.finished = true
		delete(service.last_error)
		service.last_error = ""
		if !serializer.Error_Is_None(
			fallback,
		) {service.last_error = serializer.Error_String(fallback)}
		return fallback
	}
	worker.data = job
	thread.start(worker)
	service.job = job
	service.worker = worker
	service.progress = 0
	service.finished = false
	delete(service.last_error)
	service.last_error = ""
	return serializer.Error_None
}

export_datamodel_snapshot :: proc(
	service: ^ExportService,
	L: ^vm.State,
	output_file := "",
	output_directory := "",
	exported := false,
) -> (
	[]u8,
	serializer.Error,
) {
	scenes: ^SceneService
	if service != nil &&
	   service.data_model != nil {scenes = Scene_Service_Of(service.data_model.registry)}
	data: []u8
	err: serializer.Error
	if scenes == nil || scenes.active == "" {
		data, err = export_datamodel_stream(
			service,
			L,
			output_file,
			output_directory,
			Scene_Entries(scenes),
			Scene_Start(scenes),
		)
	} else {
		current: []u8
		current, err = export_datamodel_stream(service, L, output_file, output_directory, nil, "")
		if serializer.Error_Is_None(err) {
			defer delete(current)
			data, err = Scene_Compose(scenes, current)
		}
	}
	if !serializer.Error_Is_None(err) {
		delete(data)
		return nil, err
	}
	if !exported {
		return data, serializer.Error_None
	}
	model := service.data_model
	if model == nil || model.registry == nil || model.registry.classes == nil {
		delete(data)
		return nil, serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the ExportService has no DataModel registry",
		)
	}
	converted, convert_err := serializer.Convert_To_Exported(model.registry.classes, L, data)
	delete(data)
	if !serializer.Error_Is_None(convert_err) {return nil, convert_err}
	return converted, serializer.Error_None
}

export_service_exported_arg :: proc(L: ^vm.State) -> bool {
	if !vm.IsTable(L, 4) {return false}
	exported := vm.GetField(L, 4, "exported") == .Boolean && vm.ArgBoolean(L, -1)
	vm.Pop(L, 1)
	return exported
}

export_datamodel_stream :: proc(
	service: ^ExportService,
	L: ^vm.State,
	output_file: string,
	output_directory: string,
	scenes: []serializer.Kine_Scene,
	start_scene: string,
) -> (
	[]u8,
	serializer.Error,
) {
	tracy.ZoneNC("KINE Scene Snapshot", 0xD19A66)
	if service == nil || L == nil {
		return nil, serializer.Error_Make(.Invalid_Argument, -1, "the service or VM is missing")
	}
	model := service.data_model
	if model == nil || model.registry == nil || model.registry.classes == nil {
		return nil, serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the ExportService has no DataModel registry",
		)
	}


	terrain_table: serializer.Kine_Terrain
	defer serializer.Kine_Terrain_Destroy(&terrain_table)
	terrain_object := DataModel_Get_Service(model, "Terrain")
	if terrain_object != nil {
		tracy.ZoneNC("KINE Collect Terrain Cells", 0xD19A66)
		Terrain_Write_Kine_Table(cast(^Terrain)terrain_object, &terrain_table)
	}

	project_path := ""
	if project := cast(^ProjectService)DataModel_Get_Service(model, "Project"); project != nil {
		if active := Project_Get_Active(project); active != nil {project_path = active.path}
	}

	kept := Embedded_Kept_Assets(Scene_Service_Of(model.registry))
	defer delete(kept)
	return serializer.Serialize(
		model.registry.classes,
		L,
		&model.object,
		export_content_service_filter,
		&terrain_table,
		project_path,
		output_file,
		output_directory,
		scenes = scenes,
		start_scene = start_scene,
		kept_assets = kept[:],
	)
}

export_content_service_filter :: proc(parent: ^classes.Object, object: ^classes.Object) -> bool {
	if object == nil || object.class == nil {
		return true
	}

	if parent == nil || !classes.Is_A(parent, "DataModel") {
		return false
	}
	if !classes.Is_A(object, "Service") {
		return false
	}
	return !Map_Content_Service(classes.Get_Class_Name(object))
}

export_object_to_file :: proc(
	service: ^ExportService,
	L: ^vm.State,
	object: ^classes.Object,
	path: string,
) -> serializer.Error {
	if service == nil || L == nil || object == nil || path == "" {
		return serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the service, VM, instance, or destination path is missing",
		)
	}
	model := service.data_model
	if model == nil || model.registry == nil || model.registry.classes == nil {
		return serializer.Error_Make(
			.Invalid_Argument,
			-1,
			"the ExportService has no DataModel registry",
		)
	}
	return serializer.Serialize_To_File(model.registry.classes, L, object, path)
}

export_raise :: proc(L: ^vm.State, method: string, err: ^serializer.Error) -> (i32, bool) {
	detail := serializer.Error_String(err^)
	serializer.Error_Delete(err)
	message := strings.clone(fmt.tprintf("ExportService:%s failed: %s", method, detail))
	delete(detail)
	return vm.RaiseOwnedError(L, &message), true
}

export_object_from_argument :: proc(L: ^vm.State, index: int) -> ^classes.Object {
	binding := vm.UserdataBindingOf(L, index)
	if binding == nil || binding.name != "Instance" {
		return nil
	}
	object := cast(^classes.Object)vm.UserdataValue(L, index)
	if !classes.Object_Is_Accessible(L, object) {
		return nil
	}
	return object
}

export_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "ExportToFile",
	     "ExportToFileSync",
	     "Export",
	     "ImportFile",
	     "GetExportProgress",
	     "IsExporting",
	     "GetExportError":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

export_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^ExportService)object
	switch method {
	case "ExportToFile", "ExportToFileSync", "Export", "ImportFile":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "File import/export requires Internals capability"), true
		}
	}
	switch method {
	case "GetExportProgress":
		export_service_collect(service)
		progress := service.progress
		if job := service.job; job != nil {
			sync.mutex_lock(&job.mutex)
			progress = job.progress
			sync.mutex_unlock(&job.mutex)
		}
		vm.PushNumber(L, f64(progress))
		return 1, true
	case "IsExporting":
		export_service_collect(service)
		vm.PushBoolean(L, service.worker != nil)
		return 1, true
	case "GetExportError":
		export_service_collect(service)
		vm.PushString(L, service.last_error)
		return 1, true
	case "ExportToFileSync":
		path := vm.ArgString(L, 2)
		if path == "" {
			return vm.RaiseError(L, "ExportService:ExportToFileSync expects a file path"), true
		}
		err := export_datamodel_to_file(
			service,
			L,
			path,
			"" if vm.IsNoneOrNil(L, 3) else vm.ArgString(L, 3),
			export_service_exported_arg(L),
		)
		if !serializer.Error_Is_None(err) {
			return export_raise(L, method, &err)
		}
		serializer.Error_Delete(&err)
		vm.PushBoolean(L, true)
		return 1, true
	case "ExportToFile":
		path := vm.ArgString(L, 2)
		if path == "" {
			return vm.RaiseError(L, "ExportService:ExportToFile expects a file path"), true
		}
		err := export_datamodel_to_file_async(
			service,
			L,
			path,
			"" if vm.IsNoneOrNil(L, 3) else vm.ArgString(L, 3),
			export_service_exported_arg(L),
		)
		if !serializer.Error_Is_None(err) {
			return export_raise(L, method, &err)
		}
		serializer.Error_Delete(&err)
		vm.PushBoolean(L, true)
		return 1, true
	case "Export":
		target := export_object_from_argument(L, 2)
		if target == nil {
			return vm.RaiseError(L, "ExportService:Export expects an Instance"), true
		}
		path := vm.ArgString(L, 3)
		if path == "" {
			return vm.RaiseError(L, "ExportService:Export expects a file path"), true
		}
		err := export_object_to_file(service, L, target, path)
		if !serializer.Error_Is_None(err) {
			return export_raise(L, method, &err)
		}
		serializer.Error_Delete(&err)
		vm.PushBoolean(L, true)
		return 1, true
	case "ImportFile":
		path := vm.ArgString(L, 2)
		if path == "" {
			return vm.RaiseError(L, "ExportService:ImportFile expects a file path"), true
		}
		model := service.data_model
		if model == nil || model.registry == nil || model.registry.classes == nil {
			return vm.RaiseError(L, "ExportService:ImportFile has no DataModel"), true
		}
		source := path
		if assetstore.Is_Uri(path) {path = assetstore.Resolve_Path(path)}
		defer if raw_data(source) != raw_data(path) {delete(path)}
		extension := filepath.ext(path)
		mesh_extension := strings.to_lower(strings.trim_prefix(extension, "."), context.temp_allocator)
		if assetstore.Is_Mesh_Extension(mesh_extension) {
			if message := export_import_mesh_file(L, model.registry.classes, path, source); message != "" {
				return vm.RaiseError(L, message), true
			}
			return 1, true
		}
		imported, err := serializer.Deserialize_From_File(model.registry.classes, L, service, path)
		if imported == nil || !serializer.Error_Is_None(err) {
			return export_raise(L, method, &err)
		}
		serializer.Error_Delete(&err)
		imported.archivable = true
		classes.Push_Object(L, imported)
		return 1, true
	}
	return 0, false
}

// A skinned character is often split into one mesh per material. Every piece
// carries the whole skeleton, so separate MeshParts would each need the same
// animation. Such a file becomes one MeshPart (MeshIndex 0 is the whole file).
export_meshes_share_skeleton :: proc(registry: ^classes.Registry, path: cstring) -> bool {
	if registry == nil || registry.renderer == nil {return false}
	ctx := registry.renderer.Filament
	if ctx == nil {return false}
	bundle := kineffi.Kine_Filament_CreateMeshBundleFromPath(ctx, path)
	if bundle == nil {return false}
	defer kineffi.Kine_Filament_DestroyMeshBundle(ctx, bundle)
	count := kineffi.Kine_Filament_GetMeshBundleCount(bundle)
	for index in 1 ..= count {
		mesh := kineffi.Kine_Filament_TakeMeshBundleMesh(ctx, bundle, u32(index))
		if mesh == nil {return false}
		bones := kineffi.Kine_Filament_GetMeshBoneCount(mesh)
		kineffi.Kine_Filament_DestroyMesh(ctx, mesh)
		if bones <= 0 {return false}
	}
	return count > 1
}

export_import_mesh_file :: proc(
	L: ^vm.State,
	registry: ^classes.Registry,
	path, source: string,
) -> string {
	absolute, path_err := filepath.abs(path)
	if path_err != nil {
		return "ExportService:ImportFile could not resolve the model path"
	}
	defer delete(absolute)
	c_path := strings.clone_to_cstring(absolute)
	defer delete(c_path)
	meshes := kineffi.Kine_Filament_ListMeshes(c_path)
	if meshes == nil {
		return "ExportService:ImportFile could not read any triangle meshes"
	}
	defer kineffi.Kine_Filament_DestroyMeshList(meshes)

	model, ok := classes.Push_New(registry, &vm.VM{L = L}, "Model", false)
	if !ok || model == nil {
		return "ExportService:ImportFile could not create a Model"
	}
	name := filepath.base(path)
	classes.Set_Name(model, name[:len(name) - len(filepath.ext(name))])
	count := kineffi.Kine_Filament_GetMeshListCount(meshes)
	first := i32(1)
	if count > 1 && export_meshes_share_skeleton(registry, c_path) {
		first, count = 0, 0
	}
	for index in first ..= count {
		object, part_ok := classes.Push_New(registry, &vm.VM{L = L}, "MeshPart", false)
		if !part_ok || object == nil {
			classes.Destroy_Hierarchy(model)
			return "ExportService:ImportFile could not create a MeshPart"
		}
		vm.Pop(L)
		part := cast(^classes.MeshPart)object
		part.mesh_id = strings.clone(source if assetstore.Is_Uri(source) else absolute)
		part.mesh_index = u32(index)

		part.size = datatypes.Vector3{2, 2, 2}
		mesh_name: string
		if index == 0 {
			mesh_name = classes.Get_Name(model)
		} else {
			mesh_name = string(kineffi.Kine_Filament_GetMeshListName(meshes, u32(index)))
		}
		if mesh_name == "" {
			mesh_name = fmt.tprintf("MeshPart %d", index)
		}
		classes.Set_Name(object, mesh_name)
		classes.Set_Parent(object, model)
	}
	return ""
}

Register_ExportService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&ExportService_Class,
		export_service_construct,
		export_service_destroy,
		creatable = false,
		get = export_service_get,
		namecall = export_service_namecall,
	)
}
