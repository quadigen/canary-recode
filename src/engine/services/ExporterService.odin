#+build !js

package services
// wire:service

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import serializer "../serializer"
import target "../target"
import vm "../vm"
import "core:fmt"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:thread"

ExporterService_Class := classes.Class_Info {
	name   = "ExporterService",
	parent = &Service_Class,
}

Export_Bake_Job :: struct {
	folder:           string,
	address:          string,
	port:             u16,
	game_name:        string,
	game_file:        string,
	compression:      Exporter_Compression,
	map_bytes:        []u8,
	client_map_bytes: []u8,
	preloaded:        bool,
	kind:             Exporter_Kind,
	platform:         Target_Platform,
	options:          Exporter_Options,
	message:          string,
	progress:         f32,
	ok:               bool,
	done:             bool,
}

ExporterService :: struct {
	using service: Service,
	job:           ^Export_Bake_Job,
	worker:        ^thread.Thread,
	progress:      f32,
	finished:      bool,
	last_message:  string,
	last_ok:       bool,
}

Exporter_Compression :: enum {
	Keep,
	None,
	Best,
}


exporter_job_load_game :: proc(job: ^Export_Bake_Job) -> (ok: bool, message: string) {
	data: []u8
	if job.preloaded {
		data = job.map_bytes
		job.map_bytes = nil
	} else {
		file_data, read_err := os.read_entire_file_from_path(job.game_file, context.allocator)
		if read_err != nil {
			return false, "could not read the exported kine file"
		}
		data = file_data
		if job.compression == .Keep {
			job.map_bytes = data
			return true, ""
		}
	}
	if job.progress < 0.02 {job.progress = 0.02}
	repacked, repack_err := serializer.Repack_File_Data(
		data,
		19 if job.compression == .Best else 0,
	)
	delete(data)
	defer serializer.Error_Delete(&repack_err)
	if !serializer.Error_Is_None(repack_err) {
		delete(repacked)
		return false, "Could not apply export compression"
	}
	job.map_bytes = repacked
	if job.client_map_bytes != nil {
		client_repacked, client_repack_err := serializer.Repack_File_Data(
			job.client_map_bytes,
			19 if job.compression == .Best else 0,
		)
		delete(job.client_map_bytes)
		defer serializer.Error_Delete(&client_repack_err)
		if !serializer.Error_Is_None(client_repack_err) {
			delete(client_repacked)
			return false, "Could not apply export compression to the client payload"
		}
		job.client_map_bytes = client_repacked
	}
	return true, ""
}

exporter_job_execute :: proc(job: ^Export_Bake_Job) {
	if loaded, problem := exporter_job_load_game(job); !loaded {
		job.ok = false
		job.message = strings.clone(problem)
		job.progress = 1
		job.done = true
		return
	}
	ok, message := Exporter_Bake(
		job.folder,
		job.address,
		job.port,
		job.game_name,
		job.map_bytes,
		job.kind,
		job.platform,
		job.options,
		&job.progress,
		job.client_map_bytes,
	)
	job.ok = ok
	job.message = strings.clone(message)
	job.progress = 1
	job.done = true
}

exporter_bake_run :: proc(t: ^thread.Thread) {
	exporter_job_execute(cast(^Export_Bake_Job)t.data)
}

exporter_job_destroy :: proc(job: ^Export_Bake_Job) {
	delete(job.platform.os_name)
	delete(job.platform.arch_name)
	delete(job.folder)
	delete(job.address)
	delete(job.game_name)
	delete(job.game_file)
	delete(job.map_bytes)
	delete(job.client_map_bytes)
	delete(job.options.output_name)
	delete(job.options.icon_path)
	delete(job.options.android_package)
	for archive_path in job.options.native_extensions {delete(archive_path)}
	delete(job.options.native_extensions)
	free(job)
}

exporter_service_collect :: proc(service: ^ExporterService) {
	worker := service.worker
	if worker == nil {return}
	if !thread.is_done(worker) {return}
	thread.join(worker)
	thread.destroy(worker)
	service.worker = nil
	job := service.job
	service.job = nil
	if job == nil {return}
	service.progress = job.progress
	service.last_ok = job.ok
	delete(service.last_message)
	service.last_message = job.message
	exporter_job_destroy(job)
	service.finished = true
}

Exporter_Kind :: enum {
	Server,
	Client,
	Both,
	Singleplayer,
}

Exporter_Options :: struct {
	output_name:       string,
	icon_path:         string,
	console:           Export_Console,
	clean:             bool,
	native_extensions: [dynamic]string,
	android_package:   string,
	render:            Render_Settings,
}

exporter_output_name :: proc(
	kind, candidate: Exporter_Kind,
	p: Target_Platform,
	output_name: string,
) -> string {
	if output_name == "" {
		base := "KinemiumClient"
		switch candidate {
		case .Server:
			base = "KinemiumServer"
		case .Singleplayer:
			base = "KinemiumGame"
		case .Client, .Both:
		}
		return fmt.tprintf("%s%s", base, p.ext)
	}
	name := output_name
	if p.ext != "" &&
	   len(name) > len(p.ext) &&
	   strings.equal_fold(name[len(name) - len(p.ext):], p.ext) {
		name = name[:len(name) - len(p.ext)]
	}
	suffix := "-server" if kind == .Both && candidate == .Server else ""
	return fmt.tprintf("%s%s%s", name, suffix, p.ext)
}

exporter_sync_native_extensions :: proc(
	folder: string,
	archives: []string,
	platform: Target_Platform,
) -> (
	bool,
	string,
) {
	extension_root, join_err := filepath.join([]string{folder, "extensions"}, context.allocator)
	if join_err != nil {return false, "could not build the native extensions output path"}
	defer delete(extension_root)
	if len(archives) == 0 && !os.is_directory(extension_root) {return true, ""}
	if err := fsutil.Make_Directory_All(extension_root);
	   err != nil && !os.is_directory(extension_root) {
		return false, "could not create the native extensions output directory"
	}

	desired: [dynamic]string
	defer {
		for id in desired {delete(id)}
		delete(desired)
	}
	for archive_path in archives {
		if archive_path == "" || !os.is_file(archive_path) {
			return false, fmt.aprintf("native extension package does not exist: %s", archive_path)
		}
		manifest, valid, manifest_error := native_plugin_archive_manifest(archive_path)
		if !valid {
			message := fmt.aprintf("invalid native extension %s: %s", archive_path, manifest_error)
			delete(manifest_error)
			return false, message
		}
		defer native_plugin_manifest_destroy(&manifest)

		duplicate := false
		for existing_id in desired {
			if existing_id == manifest.id {duplicate = true; break}
		}
		if duplicate {
			return false, fmt.aprintf(
				"duplicate native extension id in export dependencies: %s",
				manifest.id,
			)
		}

		target_library := ""
		switch platform.os_name {
		case "windows":
			target_library = manifest.windows_library
		case "macos", "darwin":
			target_library = manifest.macos_library
		case "linux":
			target_library = manifest.linux_library
		}
		if target_library == "" {
			return false, fmt.aprintf(
				"native extension %s does not declare a library for target platform %s",
				manifest.id,
				platform.os_name,
			)
		}

		archive, archive_opened := kineffi.Zip_Open(archive_path)
		if !archive_opened {
			return false, fmt.aprintf("could not open native extension package %s", archive_path)
		}
		archive_valid := true
		for library_path in ([]string{manifest.windows_library, manifest.macos_library, manifest.linux_library}) {
			if library_path != "" && !kineffi.Zip_Has_File(archive, library_path) {
				archive_valid = false
				break
			}
		}
		_ = kineffi.Zip_Close(archive)
		if !archive_valid {
			return false, fmt.aprintf(
				"native extension %s is missing one or more platform libraries declared by extension.json",
				manifest.id,
			)
		}

		staging_name := fmt.aprintf("%s.staging", manifest.id)
		staging_dir, staging_err := filepath.join(
			[]string{extension_root, staging_name},
			context.allocator,
		)
		delete(staging_name)
		if staging_err != nil {
			return false, "could not build the native extension staging path"
		}
		if os.exists(staging_dir) {_ = os.remove_all(staging_dir)}
		if !native_plugin_extract_archive(archive_path, staging_dir) {
			delete(staging_dir)
			return false, fmt.aprintf("could not extract native extension package %s", manifest.id)
		}

		staged_manifest, staged_ok, staged_error := native_plugin_directory_manifest(staging_dir)
		if !staged_ok || staged_manifest.id != manifest.id {
			if staged_ok {native_plugin_manifest_destroy(&staged_manifest)}
			if staged_error != "" {delete(staged_error)}
			_ = os.remove_all(staging_dir)
			delete(staging_dir)
			return false, fmt.aprintf(
				"extracted native extension %s has an invalid manifest",
				manifest.id,
			)
		}
		native_plugin_manifest_destroy(&staged_manifest)
		if staged_error != "" {delete(staged_error)}

		for library_path in ([]string{manifest.windows_library, manifest.macos_library, manifest.linux_library}) {
			if library_path == "" {continue}
			resolved_library, library_join_err := filepath.join(
				[]string{staging_dir, library_path},
				context.temp_allocator,
			)
			if library_join_err != nil || !os.is_file(resolved_library) {
				_ = os.remove_all(staging_dir)
				delete(staging_dir)
				return false, fmt.aprintf(
					"extracted native extension %s is missing library %s",
					manifest.id,
					library_path,
				)
			}
		}

		destination_dir, destination_err := filepath.join(
			[]string{extension_root, manifest.id},
			context.allocator,
		)
		if destination_err != nil {
			_ = os.remove_all(staging_dir)
			delete(staging_dir)
			return false, "could not build the native extension destination path"
		}
		if os.exists(destination_dir) {
			if err := os.remove_all(destination_dir); err != nil {
				_ = os.remove_all(staging_dir)
				delete(staging_dir)
				delete(destination_dir)
				return false, fmt.aprintf(
					"could not replace existing native extension %s: %v",
					manifest.id,
					err,
				)
			}
		}
		if err := os.rename(staging_dir, destination_dir); err != nil {
			_ = os.remove_all(staging_dir)
			delete(staging_dir)
			delete(destination_dir)
			return false, fmt.aprintf(
				"could not install unpacked native extension %s: %v",
				manifest.id,
				err,
			)
		}
		delete(staging_dir)
		delete(destination_dir)
		append(&desired, strings.clone(manifest.id))
	}


	entries, read_err := os.read_directory_by_path(extension_root, -1, context.allocator)
	if read_err != nil {
		return false, "could not verify the packaged native extension directory"
	}
	defer os.file_info_slice_delete(entries, context.allocator)
	for entry in entries {
		if entry.type == .Regular && strings.has_suffix(entry.name, ".zip") {
			if err := os.remove(entry.fullpath); err != nil {
				return false, fmt.aprintf(
					"could not remove previous native extension archive %s",
					entry.name,
				)
			}
			continue
		}
		if !os.is_directory(entry.fullpath) {continue}
		stale_manifest, manifest_ok, stale_error := native_plugin_directory_manifest(
			entry.fullpath,
		)
		if !manifest_ok {
			if stale_error != "" {delete(stale_error)}
			continue
		}
		if stale_error != "" {delete(stale_error)}
		keep := false
		for id in desired {
			if id == stale_manifest.id {keep = true; break}
		}
		stale_id := strings.clone(stale_manifest.id)
		native_plugin_manifest_destroy(&stale_manifest)
		if !keep {
			if err := os.remove_all(entry.fullpath); err != nil {
				delete(stale_id)
				return false, fmt.aprintf("could not remove stale native extension %s", stale_id)
			}
		}
		delete(stale_id)
	}
	return true, ""
}

exporter_payload_extensions_destroy :: proc(extensions: ^[dynamic]Payload_Native_Extension) {
	if extensions == nil {return}
	for extension in extensions^ {
		delete(extension.manifest_json)
		delete(extension.library_name)
	}
	delete(extensions^)
}

exporter_prepare_native_extensions :: proc(
	folder: string,
	archives: []string,
	platform: Target_Platform,
) -> (
	extensions: [dynamic]Payload_Native_Extension,
	ok: bool,
	message: string,
) {
	created_files: [dynamic]string
	desired_ids: [dynamic]string
	success := false
	defer {
		for path in created_files {
			if !success {_ = os.remove(path)}
			delete(path)
		}
		delete(created_files)
		for id in desired_ids {delete(id)}
		delete(desired_ids)
		if !success {exporter_payload_extensions_destroy(&extensions)}
	}

	library_prefix := "lib"
	library_suffix := ".so"
	if platform.os_name == "windows" {
		library_prefix = ""
		library_suffix = ".dll"
	} else if platform.os_name == "macos" || platform.os_name == "darwin" {
		library_suffix = ".dylib"
	} else if platform.os_name != "linux" {
		if len(archives) == 0 {
			success = true
			return extensions, true, ""
		}
		return extensions, false, fmt.aprintf(
			"native extensions are unsupported for target platform %s",
			platform.os_name,
		)
	}

	for archive_path in archives {
		if archive_path == "" || !os.is_file(archive_path) {
			return extensions, false, fmt.aprintf(
				"native extension package does not exist: %s",
				archive_path,
			)
		}
		archive, archive_opened := kineffi.Zip_Open(archive_path)
		if !archive_opened {
			return extensions, false, fmt.aprintf(
				"could not open native extension package %s",
				archive_path,
			)
		}
		manifest_bytes, manifest_read_ok := kineffi.Zip_Read_Limited(
			archive,
			NATIVE_PLUGIN_MANIFEST_FILE,
			NATIVE_PLUGIN_MANIFEST_MAX_BYTES,
		)
		if !manifest_read_ok {
			_ = kineffi.Zip_Close(archive)
			return extensions, false, fmt.aprintf(
				"native extension %s is missing a valid extension.json",
				archive_path,
			)
		}
		manifest, manifest_ok, manifest_error := native_plugin_parse_manifest(manifest_bytes)
		if !manifest_ok {
			_ = kineffi.Zip_Close(archive)
			delete(manifest_bytes)
			message = fmt.aprintf("invalid native extension %s: %s", archive_path, manifest_error)
			delete(manifest_error)
			return extensions, false, message
		}
		if manifest_error != "" {delete(manifest_error)}

		for existing_id in desired_ids {
			if existing_id == manifest.id {
				_ = kineffi.Zip_Close(archive)
				message = fmt.aprintf(
					"duplicate native extension id in export dependencies: %s",
					manifest.id,
				)
				native_plugin_manifest_destroy(&manifest)
				delete(manifest_bytes)
				return extensions, false, message
			}
		}

		target_library := ""
		switch platform.os_name {
		case "windows":
			target_library = manifest.windows_library
		case "macos", "darwin":
			target_library = manifest.macos_library
		case "linux":
			target_library = manifest.linux_library
		}
		if target_library == "" {
			_ = kineffi.Zip_Close(archive)
			message = fmt.aprintf(
				"native extension %s does not declare a library for target platform %s",
				manifest.id,
				platform.os_name,
			)
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, message
		}

		library_bytes, library_read_ok := kineffi.Zip_Read_Limited(
			archive,
			target_library,
			NATIVE_PLUGIN_LIBRARY_MAX_BYTES,
		)
		files_problem := native_plugin_files_export(archive, folder, platform, manifest)
		if files_problem != "" {
			_ = kineffi.Zip_Close(archive)
			if library_read_ok {delete(library_bytes)}
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, files_problem
		}
		archive_closed := kineffi.Zip_Close(archive)
		if !library_read_ok || !archive_closed {
			message = fmt.aprintf(
				"native extension %s is missing target library %s",
				manifest.id,
				target_library,
			)
			if library_read_ok {delete(library_bytes)}
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, message
		}

		library_name := fmt.aprintf("%s%s%s", library_prefix, manifest.id, library_suffix)
		if !native_plugin_safe_library_path(library_name, library_suffix) ||
		   len(library_name) > PAYLOAD_MAX_NATIVE_EXTENSION_NAME_BYTES {
			message = fmt.aprintf(
				"native extension id %q cannot be used as an exported library name",
				manifest.id,
			)
			delete(library_name)
			delete(library_bytes)
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, message
		}
		for existing in extensions {
			if strings.equal_fold(existing.library_name, library_name) {
				message = fmt.aprintf("native extension library name collision: %s", library_name)
				delete(library_name)
				delete(library_bytes)
				native_plugin_manifest_destroy(&manifest)
				delete(manifest_bytes)
				return extensions, false, message
			}
		}

		destination, destination_err := filepath.join(
			[]string{folder, library_name},
			context.allocator,
		)
		if destination_err != nil {
			delete(library_name)
			delete(library_bytes)
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, "could not construct native extension output path"
		}
		if os.is_directory(destination) {
			delete(destination)
			delete(library_name)
			delete(library_bytes)
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions,
				false,
				"native extension output path conflicts with an existing directory"
		}
		if err := os.write_entire_file(destination, library_bytes); err != nil {
			message = fmt.aprintf(
				"could not write native extension library %s: %v",
				library_name,
				err,
			)
			delete(destination)
			delete(library_name)
			delete(library_bytes)
			native_plugin_manifest_destroy(&manifest)
			delete(manifest_bytes)
			return extensions, false, message
		}
		append(&created_files, destination)
		if platform.format != .PE {
			_ = os.chmod(destination, transmute(os.Permissions)u32(0o755))
		}
		append(
			&extensions,
			Payload_Native_Extension {
				manifest_json = strings.clone(string(manifest_bytes)),
				library_name = strings.clone(library_name),
			},
		)
		append(&desired_ids, strings.clone(manifest.id))
		delete(library_name)
		delete(library_bytes)
		native_plugin_manifest_destroy(&manifest)
		delete(manifest_bytes)
	}


	legacy_root, legacy_err := filepath.join(
		[]string{folder, NATIVE_PLUGIN_EXTENSIONS_DIR},
		context.allocator,
	)
	if legacy_err != nil {
		return extensions, false, "could not construct the legacy native extension path"
	}
	if os.is_directory(legacy_root) {
		if err := os.remove_all(legacy_root); err != nil {
			delete(legacy_root)
			return extensions, false, fmt.aprintf(
				"could not remove the previous native extension directory: %v",
				err,
			)
		}
	}
	delete(legacy_root)

	success = true
	return extensions, true, ""
}

exporter_remove_previous :: proc(folder: string, written: []string) -> bool {
	entries, err := os.read_directory_by_path(folder, -1, context.allocator)
	if err != nil {
		return false
	}
	defer os.file_info_slice_delete(entries, context.allocator)
	outer: for entry in entries {
		if entry.type != .Regular {
			continue
		}
		for current in written {
			if strings.equal_fold(entry.name, current) {
				continue outer
			}
		}
		path, join_err := filepath.join([]string{folder, entry.name}, context.temp_allocator)
		if join_err != nil {
			continue
		}
		file, open_err := os.open(path)
		if open_err != nil {
			continue
		}
		size, size_err := os.file_size(file)
		tail: [PAYLOAD_TAIL_SIZE]u8
		count: int
		if size_err == nil && size >= PAYLOAD_TAIL_SIZE {
			count, _ = os.read_at(file, tail[:], size - PAYLOAD_TAIL_SIZE)
		}
		os.close(file)
		if count == PAYLOAD_TAIL_SIZE &&
		   string(tail[PAYLOAD_LEN_FIELD:]) == PAYLOAD_MAGIC &&
		   payload_read_le_u64(tail[:], 0) <= u64(size - PAYLOAD_TAIL_SIZE) &&
		   os.remove(path) != nil {
			return false
		}
	}
	return true
}

Exporter_Bake :: proc(
	folder, address: string,
	port: u16,
	game_name: string,
	map_bytes: []u8,
	kind: Exporter_Kind,
	p: Target_Platform,
	options: Exporter_Options = {},
	progress: ^f32 = nil,
	client_map_bytes: []u8 = nil,
) -> (
	ok: bool,
	message: string,
) {
	if kind != .Singleplayer && address == "" {
		return false, "Address must not be empty"
	}
	if kind != .Singleplayer && port == 0 {
		return false, "Port must be between 1 and 65535"
	}
	if folder == "" {
		return false, "Destination folder must not be empty"
	}
	if options.output_name != "" && !Project_Name_Is_Valid(options.output_name) {
		return false, "Output name must be a file name"
	}
	if fsutil.Make_Directory_All(folder) != nil && !os.is_directory(folder) {
		return false, fmt.tprintf("Could not create the destination folder %s", folder)
	}
	targets: [dynamic]Exporter_Kind
	defer delete(targets)
	if kind == .Both {
		append(&targets, Exporter_Kind.Server, Exporter_Kind.Client)
	} else {
		append(&targets, kind)
	}
	native_payload_extensions, extensions_ok, extensions_error :=
		exporter_prepare_native_extensions(folder, options.native_extensions[:], p)
	defer exporter_payload_extensions_destroy(&native_payload_extensions)
	if !extensions_ok {return false, extensions_error}

	written: [dynamic]string
	defer delete(written)
	for candidate, index in targets {
		if progress != nil {progress^ = 0.05 + 0.9 * f32(index) / f32(len(targets))}
		template_kind := Template_Kind.Server if candidate == .Server else Template_Kind.Client
		mode := target.Mode.Server if candidate == .Server else target.Mode.Client
		if candidate == .Singleplayer {
			mode = .Singleplayer
		}
		file_name := exporter_output_name(kind, candidate, p, options.output_name)
		destination, join_err := filepath.join([]string{folder, file_name}, context.allocator)
		if join_err != nil {
			return false, fmt.tprintf("Could not build the destination path for %v", candidate)
		}
		exe_ok, exe_problem := ExportToExecutable(
			template_kind,
			p,
			destination,
			mode,
			address,
			port,
			game_name,
			client_map_bytes if candidate == .Client && client_map_bytes != nil else map_bytes,
			options.console,
			options.icon_path,
			native_payload_extensions[:],
			options.android_package,
			options.render,
		)
		delete(destination)
		if !exe_ok {
			return false, exe_problem
		}
		append(&written, file_name)
	}
	if options.clean && !exporter_remove_previous(folder, written[:]) {
		return false, "Could not remove a previous export"
	}
	if progress != nil {progress^ = 1}
	return true, ""
}

EXPORTER_INTERNALS_CAPABILITY :: datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS

exporter_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(ExporterService)
	service.service = Service_Init(&ExporterService_Class, "ExporterService", data_model)
	return &service.object
}

exporter_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^ExporterService)object
	if worker := service.worker; worker != nil {
		thread.join(worker)
		thread.destroy(worker)
		service.worker = nil
	}
	if job := service.job; job != nil {
		delete(job.message)
		exporter_job_destroy(job)
		service.job = nil
	}
	delete(service.last_message)
	classes.Object_Destroy(object)
	free(service)
}

exporter_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "ExportExecutable":
		if !vm.ThreadHasSecurityCapability(L, EXPORTER_INTERNALS_CAPABILITY) {
			return false
		}
		vm.PushUserdataMethod(L, key)
	case "GetExportProgress", "IsExporting", "GetExportError":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

exporter_kind_from_string :: proc(kind_name: string) -> (Exporter_Kind, bool) {
	switch kind_name {
	case "Server":
		return .Server, true
	case "Client":
		return .Client, true
	case "Both":
		return .Both, true
	case "Singleplayer":
		return .Singleplayer, true
	}
	return .Server, false
}

exporter_string_option :: proc(L: ^vm.State, key: string) -> string {
	vm.GetField(L, 9, key)
	value := vm.ArgOptionalString(L, -1)
	vm.Pop(L, 1)
	return value
}

exporter_native_extensions_destroy :: proc(paths: ^[dynamic]string) {
	if paths == nil {return}
	for path in paths^ {delete(path)}
	delete(paths^)
}

exporter_read_native_extensions :: proc(L: ^vm.State, index: int) -> ([dynamic]string, bool) {
	paths: [dynamic]string
	if vm.IsNoneOrNil(L, index) {return paths, true}
	if !vm.IsTable(L, index) {return paths, false}
	count := vm.RawLen(L, index)
	if count > 128 {return paths, false}
	for item_index in 0 ..< count {
		if vm.RawGetIndex(L, index, item_index + 1) != .String {
			vm.Pop(L, 1)
			exporter_native_extensions_destroy(&paths)
			return paths, false
		}
		path := vm.ArgString(L, -1)
		if path == "" || len(path) > 4096 {
			vm.Pop(L, 1)
			exporter_native_extensions_destroy(&paths)
			return paths, false
		}
		append(&paths, strings.clone(path))
		vm.Pop(L, 1)
	}
	return paths, true
}

@(private)
exporter_language_problem :: proc(
	service: ^ExporterService,
	L: ^vm.State,
	game_file: string,
	client_data, optimized_data: []u8,
) -> string {
	model := service.data_model
	if model == nil || model.registry == nil || model.registry.classes == nil {return ""}
	data := client_data != nil ? client_data : optimized_data
	owned: []u8
	defer delete(owned)
	if data == nil {
		read_err: os.Error
		owned, read_err = os.read_entire_file_from_path(game_file, context.allocator)
		if read_err != nil {return ""}
		data = owned
	}
	names, err := serializer.Script_Language_Users(model.registry.classes, L, data)
	defer {
		for name in names {delete(name)}
		delete(names)
	}
	if !serializer.Error_Is_None(err) {
		serializer.Error_Delete(&err)
		return ""
	}
	if len(names) == 0 {return ""}
	shown := names[:min(len(names), 10)]
	list := strings.join(shown, ", ", context.temp_allocator)
	if len(names) > len(shown) {
		list = fmt.tprintf("%s and %d more", list, len(names) - len(shown))
	}
	return fmt.tprintf(
		"Web and Android exports can only run Luau scripts. Remove or rewrite: %s",
		list,
	)
}

exporter_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^ExporterService)object
	switch method {
	case "GetExportProgress":
		exporter_service_collect(service)
		progress := service.progress
		if job := service.job; job != nil {progress = job.progress}
		vm.PushNumber(L, f64(progress))
		return 1, true
	case "IsExporting":
		exporter_service_collect(service)
		vm.PushBoolean(L, service.worker != nil)
		return 1, true
	case "GetExportError":
		exporter_service_collect(service)
		vm.PushString(L, service.last_ok ? "" : service.last_message)
		return 1, true
	case "ExportExecutable":
		if !vm.ThreadHasSecurityCapability(L, EXPORTER_INTERNALS_CAPABILITY) {
			return vm.RaiseError(
					L,
					"ExporterService:ExportExecutable() requires Internals capability",
				),
				true
		}
		kind_name := vm.ArgString(L, 2)
		folder := vm.ArgString(L, 3)
		address := vm.ArgString(L, 4)
		port := i32(vm.ArgNumber(L, 5))
		game_file := vm.ArgString(L, 6)
		platform := Template_Host_Platform()
		if !vm.IsNoneOrNil(L, 7) {
			os_name := vm.ArgString(L, 7)
			arch_name := vm.ArgString(L, 8)
			p, ok := Template_Platform_From(os_name, arch_name)
			if !ok {
				return vm.RaiseError(
						L,
						fmt.tprintf("ExporterService: unknown platform %s", os_name),
					),
					true
			}
			platform = p
		}
		kind, kind_ok := exporter_kind_from_string(kind_name)
		if folder == "" ||
		   game_file == "" ||
		   !kind_ok ||
		   (kind != .Singleplayer && address == "") {
			return vm.RaiseError(
					L,
					"ExporterService:ExportExecutable(target, folder, address, port, fileName) expects target Server|Client|Both|Singleplayer, a folder, network settings for multiplayer, and a .kine file",
				),
				true
		}
		if kind != .Singleplayer && (port < 1 || port > 65535) {
			return vm.RaiseError(
					L,
					"ExporterService:ExportExecutable port must be between 1 and 65535",
				),
				true
		}
		if !os.is_file(game_file) {
			return vm.RaiseError(
					L,
					"ExporterService:ExportExecutable could not read the exported kine file",
				),
				true
		}
		game_name := filepath.base(game_file)
		options: Exporter_Options
		defer exporter_native_extensions_destroy(&options.native_extensions)
		compression := Exporter_Compression.Keep
		optimized := true
		if vm.IsTable(L, 9) {
			options.output_name = exporter_string_option(L, "outputName")
			options.icon_path = exporter_string_option(L, "icon")
			options.android_package = exporter_string_option(L, "androidPackage")
			if title := exporter_string_option(L, "title"); title != "" {
				game_name = title
			}
			if vm.GetField(L, 9, "console") == .Boolean {
				options.console = .Show if vm.ArgBoolean(L, -1) else .Hide
			}
			vm.Pop(L, 1)
			vm.GetField(L, 9, "clean")
			options.clean = vm.ArgOptionalBoolean(L, -1)
			vm.Pop(L, 1)
			vm.GetField(L, 9, "nativeExtensions")
			valid_extensions: bool
			options.native_extensions, valid_extensions = exporter_read_native_extensions(L, -1)
			vm.Pop(L, 1)
			if !valid_extensions {
				return vm.RaiseError(
						L,
						"ExporterService nativeExtensions must be an array of at most 128 native extension package paths",
					),
					true
			}
			switch exporter_string_option(L, "compression") {
			case "None":
				compression = .None
			case "Best":
				compression = .Best
			}
			if vm.GetField(L, 9, "optimized") == .Boolean {
				optimized = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
		}


		if registry := service.data_model.registry; registry != nil {
			if render, render_ok := Project_Render_Settings(registry); render_ok {
				options.render = render
			}
		}
		if vm.IsTable(L, 9) {
			if vm.GetField(L, 9, "vsync") == .Boolean {
				options.render.vsync = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "maxFPS") == .Number {
				options.render.max_fps = clamp(int(vm.ArgNumber(L, -1)), 0, 1000)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "backend") == .String {
				if backend, backend_ok := Render_Backend_From_String(vm.ArgString(L, -1));
				   backend_ok && backend != .Default {
					options.render.backend = backend
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "potato") == .Boolean {
				options.render.potato = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "presentMode") == .String {
				if mode, mode_ok := Render_Present_Mode_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.present = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "swapchainImages") == .Number {
				images := int(vm.ArgNumber(L, -1))
				if Render_Swapchain_Images_Valid(images) {
					options.render.swapchain_images = images
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "qualityPreset") == .String {
				if mode, mode_ok := Render_Quality_Preset_From_String(vm.ArgString(L, -1));
				   mode_ok {
					options.render.quality_preset = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "renderScale") == .Number {
				value := f32(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 2 {options.render.render_scale = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "dynamicResolution") == .String {
				if mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.dynamic_res = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "aaMode") == .String {
				if mode, mode_ok := Render_AA_Mode_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.aa_mode = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "shadowQuality") == .String {
				if mode, mode_ok := Render_Shadow_Quality_From_String(vm.ArgString(L, -1));
				   mode_ok {
					options.render.shadow_quality = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "bloom") == .String {
				if mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.bloom = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "ambientOcclusion") == .String {
				if mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.ambient_occlusion = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "screenReflections") == .String {
				if mode, mode_ok := Render_Toggle_From_String(vm.ArgString(L, -1)); mode_ok {
					options.render.screen_reflections = mode
				}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "fullscreen") == .Boolean {
				options.render.window_fullscreen = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "borderless") == .Boolean {
				options.render.window_borderless = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "lockWindowSize") == .Boolean {
				options.render.window_lock_size = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "windowWidth") == .Number {
				value := int(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 65535 {options.render.window_width = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "windowHeight") == .Number {
				value := int(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 65535 {options.render.window_height = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "uiScale") == .Number {
				value := f32(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 3 {options.render.ui_scale = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "crashReporting") == .Boolean {
				options.render.crash_reporting = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "audioVolume") == .Number {
				value := int(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 100 {options.render.audio_volume = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "audioMuted") == .Boolean {
				options.render.audio_muted = vm.ArgBoolean(L, -1)
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "physicsSubsteps") == .Number {
				value := int(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 8 {options.render.physics_substeps = value}
			}
			vm.Pop(L, 1)
			if vm.GetField(L, 9, "physicsMaxDt") == .Number {
				value := f32(vm.ArgNumber(L, -1))
				if value >= 0 && value <= 1 {options.render.physics_max_dt = value}
			}
			vm.Pop(L, 1)
		}
		exporter_service_collect(service)
		if service.worker != nil {
			return vm.RaiseError(L, "ExporterService:ExportExecutable is already running"), true
		}
		optimized_data: []u8
		client_data: []u8
		needs_client_filter := kind == .Client || kind == .Both
		if optimized || needs_client_filter {
			model := service.data_model
			if model == nil || model.registry == nil || model.registry.classes == nil {
				return vm.RaiseError(
						L,
						"ExporterService:ExportExecutable requires a DataModel registry to prepare this export",
					),
					true
			}
			raw_game, read_err := os.read_entire_file_from_path(game_file, context.allocator)
			if read_err != nil {
				return vm.RaiseError(
						L,
						"ExporterService:ExportExecutable could not read the exported kine file",
					),
					true
			}

			if optimized {
				converted_game, convert_err := serializer.Convert_To_Exported(
					model.registry.classes,
					L,
					raw_game,
				)
				if !serializer.Error_Is_None(convert_err) {
					delete(raw_game)
					detail := serializer.Error_String(convert_err)
					serializer.Error_Delete(&convert_err)
					message := fmt.tprintf(
						"ExporterService:ExportExecutable could not optimize the game: %s",
						detail,
					)
					delete(detail)
					return vm.RaiseError(L, message), true
				}
				optimized_data = converted_game
			}

			if needs_client_filter {
				filtered_client, filter_err := serializer.Filter_Data(
					model.registry.classes,
					L,
					raw_game,
					serializer.Client_Export_Exclude_Child,
				)
				if !serializer.Error_Is_None(filter_err) {
					delete(raw_game)
					delete(optimized_data)
					detail := serializer.Error_String(filter_err)
					serializer.Error_Delete(&filter_err)
					message := fmt.tprintf(
						"ExporterService:ExportExecutable could not isolate the client payload: %s",
						detail,
					)
					delete(detail)
					return vm.RaiseError(L, message), true
				}
				if optimized {
					converted_client, client_convert_err := serializer.Convert_To_Exported(
						model.registry.classes,
						L,
						filtered_client,
					)
					delete(filtered_client)
					if !serializer.Error_Is_None(client_convert_err) {
						delete(raw_game)
						delete(optimized_data)
						detail := serializer.Error_String(client_convert_err)
						serializer.Error_Delete(&client_convert_err)
						message := fmt.tprintf(
							"ExporterService:ExportExecutable could not optimize the client payload: %s",
							detail,
						)
						delete(detail)
						return vm.RaiseError(L, message), true
					}
					client_data = converted_client
				} else {
					client_data = filtered_client
				}
			}
			delete(raw_game)
		}
		if platform.os_name == WEB_PLATFORM_OS || platform.os_name == ANDROID_PLATFORM_OS {
			problem := exporter_language_problem(service, L, game_file, client_data, optimized_data)
			if problem != "" {
				delete(optimized_data)
				delete(client_data)
				return vm.RaiseError(L, problem), true
			}
		}
		job := new(Export_Bake_Job)
		job.folder = strings.clone(folder)
		job.address = strings.clone(address)
		job.port = u16(port)
		job.game_name = strings.clone(game_name)
		job.game_file = strings.clone(game_file)
		job.compression = compression
		job.map_bytes = optimized_data
		job.client_map_bytes = client_data
		job.preloaded = optimized_data != nil
		job.kind = kind
		job.platform = platform


		job.platform.os_name = strings.clone(platform.os_name)
		job.platform.arch_name = strings.clone(platform.arch_name)
		job.options = options
		job.options.native_extensions = nil
		job.options.output_name = strings.clone(options.output_name)
		job.options.icon_path = strings.clone(options.icon_path)
		job.options.android_package = strings.clone(options.android_package)
		for archive_path in options.native_extensions {
			append(&job.options.native_extensions, strings.clone(archive_path))
		}
		worker := thread.create(exporter_bake_run)
		if worker == nil {
			exporter_job_execute(job)
			bake_ok := job.ok
			message := strings.clone(job.message, context.temp_allocator)
			delete(job.message)
			exporter_job_destroy(job)
			if !bake_ok {
				return vm.RaiseError(
						L,
						fmt.tprintf("ExporterService:ExportExecutable failed: %s", message),
					),
					true
			}
			vm.PushString(L, message)
			return 1, true
		}
		worker.data = job
		thread.start(worker)
		service.job = job
		service.worker = worker
		service.progress = 0
		service.finished = false
		delete(service.last_message)
		service.last_message = ""
		vm.PushString(L, "Export started")
		return 1, true
	}
	return 0, false
}

Register_ExporterService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&ExporterService_Class,
		exporter_service_construct,
		exporter_service_destroy,
		creatable = false,
		get = exporter_service_get,
		namecall = exporter_service_namecall,
	)
}
