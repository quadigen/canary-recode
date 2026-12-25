#+build !js
// wire:service

package services

import tracy "../util/odin-tracy"

import "core:bytes"
import "core:crypto/sha2"
import json "core:encoding/json"
import "core:fmt"
import "core:io"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"

import kineffi "../bindings"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import fsutil "../fsutil"
import globals "../global"
import target "../target"
import vm "../vm"

import http "../util/odin-http"
import http_client "../util/odin-http/client"

UPDATE_ARCHIVE_EXT :: ".zip"
UPDATE_DIR_NAME :: "updates"
UPDATE_PENDING_NAME :: "pending"
UPDATE_PENDING_VERSION_NAME :: "pending.version"
UPDATE_STALE_SUFFIX :: ".kinemium-old"
UPDATE_CHECK_TTL_SECONDS :: 1800
UPDATE_MAX_REDIRECTS :: 5

UpdateService_Class := classes.Class_Info {
	name   = "UpdateService",
	parent = &Service_Class,
}

UpdateService :: struct {
	using service: Service,
	cached:        UpdateReport,
	cached_valid:  bool,
	cache_mutex:   sync.Mutex,
	cached_time:   i64,
	apply_mutex:   sync.Mutex,
	apply:         UpdateApply,
	stage_mutex:   sync.Mutex,
}

UpdateApply :: struct {
	running:    bool,
	status:     Update_Apply_Status,
	downloaded: i64,
	total:      i64,
	percent:    f64,
	message:    string,
	staged_tag: string,
}

Update_Apply_Status :: enum u8 {
	Idle,
	Fetching,
	Downloading,
	Extracting,
	Ready,
	Failed,
}

UpdateStatus :: enum u8 {
	Check_Failed,
	Up_To_Date,
	Update_Available,
}

UpdateReport :: struct {
	status:             UpdateStatus,
	available:          bool,
	current_display:    string,
	current_prerelease: string,
	current_git:        string,
	current_major:      int,
	current_minor:      int,
	current_patch:      int,
	latest_version:     string,
	latest_tag:         string,
	latest_url:         string,
	latest_published:   string,
	latest_notes:       string,
	latest_commit:      string,
	asset_name:         string,
	asset_url:          string,
	asset_size:         i64,
	asset_digest:       string,
	staged_ready:       bool,
	staged_version:     string,
	error:              string,
}

GitHub_Asset :: struct {
	name:                 string,
	browser_download_url: string,
	size:                 i64,
	digest:               string,
}

GitHub_Release :: struct {
	tag_name:         string,
	target_commitish: string,
	html_url:         string,
	published_at:     string,
	body:             string,
	assets:           []GitHub_Asset,
}

update_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(UpdateService)
	service.service = Service_Init(&UpdateService_Class, "UpdateService", data_model)
	return &service.object
}

update_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^UpdateService)object
	sync.mutex_lock(&service.apply_mutex)
	if len(service.apply.message) > 0 {
		delete(service.apply.message)
	}
	delete(service.apply.staged_tag)
	sync.mutex_unlock(&service.apply_mutex)
	update_report_destroy(&service.cached)
	classes.Object_Destroy(object)
	free(service)
}

update_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "IsUpdateAvailable", "ApplyUpdate", "GetUpdateProgress", "FinishUpdateRestart":
		vm.PushUserdataMethod(L, key)
		return true
	}
	return false
}

update_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^UpdateService)object
	switch method {
	case "IsUpdateAvailable":
		update_service_push_available(L, service, vm.ArgOptionalBoolean(L, 2, false))
		return 1, true
	case "ApplyUpdate":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "Engine update requires Studio capability"), true
		}
		vm.PushBoolean(L, update_service_apply_now(service))
		return 1, true
	case "GetUpdateProgress":
		update_service_push_progress(L, service)
		return 1, true
	case "FinishUpdateRestart":
		if !vm.ThreadHasSecurityCapability(
			L,
			datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
		) {
			return vm.RaiseError(L, "Engine update requires Studio capability"), true
		}
		return update_service_finish_restart(L, service)
	}
	return 0, false
}

Register_UpdateService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&UpdateService_Class,
		update_service_construct,
		update_service_destroy,
		creatable = false,
		get = update_service_get,
		namecall = update_service_namecall,
	)
}

update_service_enabled :: proc() -> bool {
	for argument in os.args[min(1, len(os.args)):] {
		if argument == "--no-update" {return false}
	}
	if target.is_server() || Linux_Package_Current() != .None {
		return false
	} else {
		return len(globals.RUNTIME_GIT_COMMIT) > 0 && len(globals.RUNTIME_UPDATE_URL) > 0
	}
}

update_status_string :: proc(status: UpdateStatus) -> string {
	switch status {
	case .Up_To_Date:
		return "up_to_date"
	case .Update_Available:
		return "update_available"
	case .Check_Failed:
		return "check_failed"
	}
	return "check_failed"
}

update_report_destroy :: proc(report: ^UpdateReport) {
	delete(report.current_display)
	delete(report.current_prerelease)
	delete(report.current_git)
	delete(report.latest_version)
	delete(report.latest_tag)
	delete(report.latest_url)
	delete(report.latest_published)
	delete(report.latest_notes)
	delete(report.latest_commit)
	delete(report.asset_name)
	delete(report.asset_url)
	delete(report.asset_digest)
	delete(report.staged_version)
	delete(report.error)
	report^ = {}
}

update_release_destroy :: proc(release: ^GitHub_Release) {
	for &asset in release.assets {
		delete(asset.name)
		delete(asset.browser_download_url)
		delete(asset.digest)
	}
	delete(release.assets)
	delete(release.tag_name)
	delete(release.target_commitish)
	delete(release.html_url)
	delete(release.published_at)
	delete(release.body)
	release^ = {}
}

update_os_tag :: proc() -> string {
	when ODIN_OS == .Windows {
		return "windows"
	} else when ODIN_OS == .Linux {
		return "linux"
	} else when ODIN_OS == .Darwin {
		return "macos"
	}
	return "unknown"
}

update_arch_tag :: proc() -> string {
	when ODIN_ARCH == .amd64 {
		return "x86_64"
	} else when ODIN_ARCH == .arm64 {
		return "arm64"
	}
	return "unknown"
}

Update_Asset_Name :: proc(os_name, arch_name: string) -> string {
	return strings.concatenate(
		{"kinemium-", os_name, "-", arch_name, UPDATE_ARCHIVE_EXT},
		context.allocator,
	)
}

Update_Asset_Name_Matches :: proc(name, os_name, arch_name: string) -> bool {
	expected := Update_Asset_Name(os_name, arch_name)
	defer delete(expected)
	if name == expected {
		return true
	}
	if os_name != "windows" {
		return false
	}
	stem := strings.trim_suffix(expected, UPDATE_ARCHIVE_EXT)
	legacy := strings.concatenate({stem, ".exe", UPDATE_ARCHIVE_EXT}, context.allocator)
	defer delete(legacy)
	return name == legacy
}

update_strip_v :: proc(version: string) -> string {
	if strings.has_prefix(version, "v") {
		return strings.clone(version[1:])
	}
	return strings.clone(version)
}

Update_Release_Is_Newer :: proc(
	latest_version, current_version, release_commit, current_commit: string,
) -> bool {
	if len(release_commit) >= 40 && release_commit == current_commit {
		return false
	}
	return Update_Version_Compare(latest_version, current_version) > 0
}

Update_Version_Compare :: proc(a, b: string) -> int {
	amajor, aminor, apatch, aprerelease, aok := update_parse_version(a)
	bmajor, bminor, bpatch, bprerelease, bok := update_parse_version(b)

	if aok != bok {
		if !aok {
			return -1
		}
		return 1
	}

	if !aok && !bok {
		return 0
	}

	if amajor != bmajor {
		return -1 if amajor < bmajor else 1
	}
	if aminor != bminor {
		return -1 if aminor < bminor else 1
	}
	if apatch != bpatch {
		return -1 if apatch < bpatch else 1
	}

	switch {
	case aprerelease == bprerelease:
		return 0
	case bprerelease == "":
		return -1
	case aprerelease == "":
		return 1
	case aprerelease > bprerelease:
		return 1
	case aprerelease < bprerelease:
		return -1
	}
	return 0
}

update_parse_version :: proc(
	version: string,
) -> (
	major, minor, patch: int,
	prerelease: string,
	ok: bool,
) {
	text := strings.trim_space(version)
	if len(text) == 0 {
		return 0, 0, 0, "", false
	}
	if strings.has_prefix(text, "v") {
		text = text[1:]
	}

	if dash := strings.index(text, "-"); dash >= 0 {
		prerelease = strings.trim_space(text[dash + 1:])
		text = text[:dash]
	}
	if plus := strings.index(text, "+"); plus >= 0 {
		text = text[:plus]
	}

	parts := strings.split(text, ".")
	defer delete(parts)
	if len(parts) == 0 || len(parts[0]) == 0 {
		return 0, 0, 0, prerelease, false
	}

	for index in 0 ..< min(len(parts), 3) {
		value, parsed := strconv.parse_int(parts[index], 10)
		if !parsed {
			return 0, 0, 0, prerelease, false
		}
		switch index {
		case 0:
			major = value
		case 1:
			minor = value
		case 2:
			patch = value
		}
	}
	return major, minor, patch, prerelease, true
}

update_curl_get_release :: proc(url: string) -> (body: string, status: int, ok: bool) {
	if url != globals.RUNTIME_UPDATE_URL ||
	   !strings.has_prefix(url, "https://api.github.com/repos/quadigen/canary-recode/releases/") {
		return "", 0, false
	}
	state, output, errors, exec_error := os.process_exec(
		os.Process_Desc {
			command = []string {
				"curl",
				"--fail",
				"--silent",
				"--show-error",
				"--location",
				"--proto",
				"=https",
				"--proto-redir",
				"=https",
				"--connect-timeout",
				"15",
				"--max-time",
				"45",
				"--header",
				"Accept: application/vnd.github+json",
				url,
			},
		},
		context.allocator,
	)
	defer delete(output)
	defer delete(errors)
	if exec_error != nil || !state.success || state.exit_code != 0 || len(output) == 0 {
		return "", 0, false
	}
	return strings.clone(string(output)), 200, true
}

update_curl_download_release :: proc(
	url: string,
	service: ^UpdateService,
) -> (
	body: string,
	ok: bool,
) {
	if !strings.has_prefix(url, "https://github.com/quadigen/canary-recode/releases/download/") {
		return "", false
	}
	temp_dir, dir_error := os.make_directory_temp(
		"",
		"kinemium-curl-download-*",
		context.allocator,
	)
	if dir_error != nil {return "", false}
	defer {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
	}
	archive := update_join_dir(temp_dir, "release.zip")
	if archive == "" {return "", false}
	defer delete(archive)

	process, start_error := os.process_start(
		os.Process_Desc {
			command = []string {
				"curl",
				"--fail",
				"--silent",
				"--show-error",
				"--location",
				"--proto",
				"=https",
				"--proto-redir",
				"=https",
				"--connect-timeout",
				"15",
				"--max-time",
				"1200",
				"--retry",
				"2",
				"--retry-delay",
				"2",
				"--output",
				archive,
				url,
			},
			stderr = os.stderr,
		},
	)
	if start_error != nil {return "", false}
	finished := false
	successful := false
	for _ in 0 ..< 12100 {
		state, wait_error := os.process_wait(process, timeout = 0)
		if wait_error == nil && state.exited {
			finished = true
			successful = state.success && state.exit_code == 0
			break
		}
		if file, stat_error := os.stat(archive, context.temp_allocator); stat_error == nil {
			if file.type == .Regular && file.size > 0 {
				update_apply_set_downloaded(service, file.size)
			}
			os.file_info_delete(file, context.temp_allocator)
		}
		time.sleep(100 * time.Millisecond)
	}
	if !finished {
		_ = os.process_kill(process)
		_, _ = os.process_wait(process)
		return "", false
	}
	if !successful {return "", false}
	data, read_error := os.read_entire_file(archive, context.allocator)
	if read_error != nil {return "", false}
	update_apply_set_downloaded(service, i64(len(data)))
	return string(data), true
}

update_http_get :: proc(url: string) -> (body: string, status: int, ok: bool) {
	req: http_client.Request
	http_client.request_init(&req, .Get)
	defer http_client.request_destroy(&req)

	user_agent := fmt.aprintf("Kinemium/%s", globals.RUNTIME_VERSION_DISPLAY)
	defer delete(user_agent)
	key := http.headers_set(&req.headers, "User-Agent", user_agent)
	defer delete(key)

	response, request_error := http_client.request(&req, url)
	if request_error != nil {
		if fallback, fallback_status, fallback_ok := update_curl_get_release(url); fallback_ok {
			return fallback, fallback_status, true
		}
		return "", 0, false
	}
	defer http_client.response_destroy(&response)

	response_body, body_allocated, body_error := http_client.response_body(
		&response,
		allocator = context.allocator,
	)
	if body_error != nil {
		return update_curl_get_release(url)
	}
	defer http_client.body_destroy(response_body, body_allocated, context.allocator)

	#partial switch value in response_body {
	case http_client.Body_Plain:
		return strings.clone(
			string(value),
			context.allocator,
		), int(response.status), http.status_is_success(response.status)
	case:
		return "", int(response.status), false
	}
}

update_decode_release :: proc(body: string) -> (GitHub_Release, bool) {
	release: GitHub_Release
	err := json.unmarshal_string(body, &release, allocator = context.allocator)
	if err != nil {
		update_release_destroy(&release)
		return release, false
	}
	return release, true
}

update_pick_asset :: proc(
	release: GitHub_Release,
) -> (
	name, url, digest: string,
	size: i64,
	ok: bool,
) {
	os_name := update_os_tag()
	arch_name := update_arch_tag()
	expected := Update_Asset_Name(os_name, arch_name)
	defer delete(expected)

	for asset in release.assets {
		if asset.name == expected {
			return strings.clone(asset.name),
				strings.clone(asset.browser_download_url),
				strings.clone(asset.digest),
				asset.size,
				true
		}
	}
	for asset in release.assets {
		if Update_Asset_Name_Matches(asset.name, os_name, arch_name) {
			return strings.clone(asset.name),
				strings.clone(asset.browser_download_url),
				strings.clone(asset.digest),
				asset.size,
				true
		}
	}
	return "", "", "", 0, false
}


update_update_roots :: proc() -> (updates_dir, pending_root: string, ok: bool) {
	data_dir, err := os.user_data_dir(context.allocator)
	if err != nil {
		return "", "", false
	}
	defer delete(data_dir)

	kinemium_dir, join_err := filepath.join([]string{data_dir, "Kinemium"}, context.allocator)
	if join_err != nil {
		return "", "", false
	}
	defer delete(kinemium_dir)

	updates_dir, join_err = filepath.join(
		[]string{kinemium_dir, UPDATE_DIR_NAME},
		context.allocator,
	)
	if join_err != nil {
		return "", "", false
	}

	pending_root, join_err = filepath.join(
		[]string{updates_dir, UPDATE_PENDING_NAME},
		context.allocator,
	)
	if join_err != nil {
		delete(updates_dir)
		return "", "", false
	}

	if fsutil.Make_Directory_All(pending_root) != nil && !os.is_directory(pending_root) {
		delete(updates_dir)
		delete(pending_root)
		return "", "", false
	}
	return updates_dir, pending_root, true
}

update_sanitize_tag :: proc(tag: string) -> string {
	builder := strings.builder_make()
	for rune_value in tag {
		switch {
		case 'a' <= rune_value &&
		     rune_value <= 'z',
		     'A' <= rune_value &&
		     rune_value <= 'Z',
		     '0' <= rune_value &&
		     rune_value <= '9',
		     rune_value ==
		     '_',
		     rune_value ==
		     '-',
		     rune_value ==
		     '.':
			strings.write_rune(&builder, rune_value)
		case:
			strings.write_rune(&builder, '_')
		}
	}
	return strings.to_string(builder)
}

update_is_engine_name :: proc(name: string) -> bool {
	if !strings.has_prefix(name, "kinemium") {
		return false
	}
	when ODIN_OS == .Windows {
		return update_has_suffix_ci(name, ".exe")
	} else {
		return !strings.contains(name, ".")
	}
}

update_has_suffix_ci :: proc(s, suffix: string) -> bool {
	if len(suffix) > len(s) {
		return false
	}
	offset := len(s) - len(suffix)
	for index in 0 ..< len(suffix) {
		c := s[offset + index]
		expected := suffix[index]
		if 'A' <= c && c <= 'Z' {
			c += 'a' - 'A'
		}
		if 'A' <= expected && expected <= 'Z' {
			expected += 'a' - 'A'
		}
		if c != expected {
			return false
		}
	}
	return true
}

Update_Ensure_Executable :: proc(path: string) -> bool {
	if path == "" {return false}
	when ODIN_OS == .Windows {
		return os.exists(path)
	} else {
		info, info_err := os.stat(path, context.temp_allocator)
		if info_err != nil {return false}
		defer os.file_info_delete(info, context.temp_allocator)
		if info.type != .Regular {return false}
		if permission_err := os.chmod(path, transmute(os.Permissions)u32(0o755));
		   permission_err != nil {
			fmt.eprintf(
				"[UpdateService] cannot make the staged engine executable at %s: %v\n",
				path,
				permission_err,
			)
			return false
		}
		return true
	}
}

update_locate_engine_executable :: proc(dir: string) -> (path: string, ok: bool) {
	entries, err := os.read_directory_by_path(dir, 64, context.allocator)
	if err != nil {
		return "", false
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	for entry in entries {
		if entry.type != os.File_Type.Regular || !update_is_engine_name(entry.name) {
			continue
		}
		return update_join_dir(dir, entry.name), true
	}

	return "", false
}

update_join_dir :: proc(base_dir, name: string) -> string {
	joined, join_err := filepath.join([]string{base_dir, name}, context.allocator)
	if join_err != nil {
		return ""
	}
	return joined
}


update_asset_digest_valid :: proc(data, expected: string) -> bool {
	if len(expected) != 71 || !strings.has_prefix(expected, "sha256:") {return false}
	ctx: sha2.Context_256
	sha2.init_256(&ctx)
	sha2.update(&ctx, transmute([]u8)data)
	digest: [32]u8
	sha2.final(&ctx, digest[:])
	hex := "0123456789abcdef"
	for b, i in digest {
		if expected[7 + i * 2] != hex[b >> 4] || expected[8 + i * 2] != hex[b & 15] {return false}
	}
	return true
}

update_apply_set_downloaded :: proc(service: ^UpdateService, downloaded: i64) {
	if service == nil {return}
	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	service.apply.downloaded = downloaded
	service.apply.percent = update_apply_percent_of(downloaded, service.apply.total)
}

update_read_asset_progress :: proc(
	response: ^http_client.Response,
	service: ^UpdateService,
) -> (
	string,
	bool,
) {
	length_string, has_length := http.headers_get_unsafe(response.headers, "content-length")
	transfer, has_transfer := http.headers_get_unsafe(response.headers, "transfer-encoding")
	if !has_length || has_transfer && strings.contains(transfer, "chunked") {
		body, allocated, body_error := http_client.response_body(
			response,
			allocator = context.allocator,
		)
		if body_error != nil {return "", false}
		defer http_client.body_destroy(body, allocated, context.allocator)
		if plaintext, ok := body.(http_client.Body_Plain); ok {
			data := strings.clone(string(plaintext))
			update_apply_set_downloaded(service, i64(len(data)))
			return data, true
		}
		return "", false
	}
	length, parsed := strconv.parse_int(length_string, 10)
	if !parsed || length <= 0 || length > 4 * 1024 * 1024 * 1024 {return "", false}
	buffer: bytes.Buffer
	bytes.buffer_init_allocator(&buffer, 0, 0, context.allocator)
	defer bytes.buffer_destroy(&buffer)
	downloaded: i64
	last_progress: i64
	buffered := response._body.buf[response._body.start:response._body.end]
	if len(buffered) > 0 {
		if i64(len(buffered)) > i64(length) {return "", false}
		bytes.buffer_write(&buffer, buffered)
		downloaded = i64(len(buffered))
		response._body.start = response._body.end
	}
	scratch: [64 * 1024]byte
	for downloaded < i64(length) {
		remaining := int(min(i64(len(scratch)), i64(length) - downloaded))
		n, read_error := io.read(response._body.r, scratch[:remaining])
		if n <= 0 {return "", false}
		bytes.buffer_write(&buffer, scratch[:n])
		downloaded += i64(n)
		if downloaded - last_progress >= 256 * 1024 || downloaded == i64(length) {
			update_apply_set_downloaded(service, downloaded)
			last_progress = downloaded
		}
		if read_error != nil && downloaded < i64(length) {return "", false}
	}
	update_apply_set_downloaded(service, downloaded)
	return strings.clone(bytes.buffer_to_string(&buffer)), true
}

update_download_url_allowed :: proc(url: string) -> bool {
	if !strings.has_prefix(url, "https://") {return false}
	rest := url[len("https://"):]
	host_end := len(rest)
	for byte_value, index in transmute([]u8)rest {
		if byte_value == '/' || byte_value == ':' || byte_value == '?' || byte_value == '#' {
			host_end = index
			break
		}
	}
	host := rest[:host_end]
	return(
		host == "github.com" ||
		host == "objects.githubusercontent.com" ||
		host == "release-assets.githubusercontent.com" \
	)
}

update_download_asset :: proc(
	url: string,
	service: ^UpdateService = nil,
) -> (
	body: string,
	ok: bool,
) {
	when ODIN_OS == .Linux || ODIN_OS == .Darwin {
		if downloaded, downloaded_ok := update_curl_download_release(url, service); downloaded_ok {
			return downloaded, true
		}
		fmt.eprintln("[UpdateService] system HTTPS downloader unavailable; trying internal HTTP")
	}
	current_url := strings.clone(url, context.allocator)
	defer delete(current_url)

	for hop in 0 ..< UPDATE_MAX_REDIRECTS {
		if !update_download_url_allowed(current_url) {return "", false}
		req: http_client.Request
		http_client.request_init(&req, .Get)
		defer http_client.request_destroy(&req)

		response, request_error := http_client.request(&req, current_url)
		if request_error != nil {
			return "", false
		}
		defer http_client.response_destroy(&response)

		if http.status_is_redirect(response.status) {
			location, has_location := http.headers_get_unsafe(response.headers, "location")
			if !has_location {
				return "", false
			}
			delete(current_url)
			current_url = strings.clone(location, context.allocator)
			continue
		}

		if !http.status_is_success(response.status) {
			return "", false
		}

		return update_read_asset_progress(&response, service)
	}
	return "", false
}

update_service_stage_to_dir :: proc(service: ^UpdateService, report: UpdateReport) -> bool {
	if service == nil || len(report.asset_url) == 0 {
		return false
	}

	data, ok := update_download_asset(report.asset_url, service)
	if !ok {
		return false
	}
	defer delete(data)
	if report.asset_size <= 0 ||
	   i64(len(data)) != report.asset_size ||
	   !update_asset_digest_valid(data, report.asset_digest) {return false}
	update_apply_set_status(service, .Extracting)

	temp_dir, temp_err := os.make_directory_temp("", "kinemium-update-*", context.allocator)
	if temp_err != nil {
		return false
	}
	defer {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
	}

	zip_path, join_err := filepath.join([]string{temp_dir, "bundle.zip"}, context.allocator)
	if join_err != nil {
		return false
	}
	defer delete(zip_path)

	if err := os.write_entire_file(zip_path, data); err != nil {
		return false
	}

	handle, opened := kineffi.Zip_Open(zip_path)
	if !opened {
		return false
	}
	defer _ = kineffi.Zip_Close(handle)

	updates_dir, pending_root, roots_ok := update_update_roots()
	if !roots_ok {
		return false
	}
	defer delete(updates_dir)
	defer delete(pending_root)

	tag_safe := update_sanitize_tag(report.latest_tag)
	defer delete(tag_safe)

	tag_dir: string
	tag_dir, join_err = filepath.join([]string{pending_root, tag_safe}, context.allocator)
	if join_err != nil {
		return false
	}
	defer delete(tag_dir)

	_ = os.remove_all(tag_dir)
	if fsutil.Make_Directory_All(tag_dir) != nil {
		return false
	}
	cleanup_on_failure := true
	defer if cleanup_on_failure {
		_ = os.remove_all(tag_dir)
	}

	if !kineffi.Zip_Extract_All(handle, tag_dir, false) {
		return false
	}
	pending_executable, found_executable := update_locate_engine_executable(tag_dir)
	if !found_executable {
		fmt.eprintln("[UpdateService] staged bundle contains no engine executable:", tag_dir)
		return false
	}
	defer delete(pending_executable)
	if !Update_Ensure_Executable(pending_executable) {
		fmt.eprintln(
			"[UpdateService] staged engine could not be made runnable:",
			pending_executable,
		)
		return false
	}

	version_path: string
	version_path, join_err = filepath.join(
		[]string{tag_dir, UPDATE_PENDING_VERSION_NAME},
		context.allocator,
	)
	if join_err != nil {
		return false
	}
	defer delete(version_path)

	if err := os.write_entire_file_from_string(version_path, report.latest_tag); err != nil {
		return false
	}

	cleanup_on_failure = false
	return true
}


Update_Pending_Read :: proc(expected_tag: string = "") -> (version, tag_dir: string, ok: bool) {
	updates_dir, pending_root, roots_ok := update_update_roots()
	if !roots_ok {
		return "", "", false
	}
	defer delete(updates_dir)
	defer delete(pending_root)

	entries, err := os.read_directory_by_path(pending_root, 64, context.allocator)
	if err != nil {
		return "", "", false
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	for entry in entries {
		if entry.type != os.File_Type.Directory {
			continue
		}

		version_path, join_err := filepath.join(
			[]string{pending_root, entry.name, UPDATE_PENDING_VERSION_NAME},
			context.allocator,
		)
		if join_err != nil {
			continue
		}

		data, read_err := os.read_entire_file(version_path, context.allocator)
		delete(version_path)
		if read_err != nil {

			_ = os.remove_all(entry.fullpath)
			continue
		}

		version = strings.clone(strings.trim_space(string(data)))
		delete(data)
		if expected_tag != "" && version != expected_tag {
			delete(version)
			version = ""
			continue
		}
		return version, strings.clone(entry.fullpath, context.allocator), true
	}
	return "", "", false
}

update_forwarded_args :: proc(args: []string) -> []string {
	result := make([dynamic]string, 0, len(args))
	for argument in args[1:] {
		if argument == "--update" || argument == "--no-update" {
			continue
		}
		append(&result, argument)
	}
	return result[:]
}


Update_Service_Spawn_Helper :: proc(pending_dir: string) -> bool {
	pending_executable, found := update_locate_engine_executable(pending_dir)
	if !found {
		fmt.eprintln("[UpdateService] could not locate the staged engine executable")
		return false
	}
	defer delete(pending_executable)
	if !Update_Ensure_Executable(pending_executable) {
		fmt.eprintln("[UpdateService] staged engine is not runnable:", pending_executable)
		return false
	}

	target_executable, path_error := os.get_executable_path(context.temp_allocator)
	if path_error != nil {
		fmt.eprintln("[UpdateService] could not resolve the current executable path")
		return false
	}

	forwarded := update_forwarded_args(os.args)
	defer delete(forwarded)

	command := make([dynamic]string, 0, 4 + len(forwarded))
	append(&command, pending_executable)
	append(&command, "--apply-update")
	append(&command, pending_dir)
	append(&command, target_executable)
	append(&command, "--")
	for argument in forwarded {
		append(&command, argument)
	}

	process, start_error := os.process_start(
		os.Process_Desc {
			command = command[:],
			stdin = os.stdin,
			stdout = os.stdout,
			stderr = os.stderr,
		},
	)
	delete(command)
	if start_error != nil {
		fmt.eprintln("[UpdateService] failed to start the update installer:", start_error)
		return false
	}
	_ = process
	fmt.println("[UpdateService] update installer launched")
	return true
}


Update_Service_Shutdown :: proc() {
}

Update_Swap_Bundle :: proc(pending_dir, target_exe: string) -> bool {
	if len(pending_dir) == 0 || len(target_exe) == 0 {
		return false
	}

	exe_dir := filepath.dir(target_exe)
	target_base := filepath.base(target_exe)

	entries, err := os.read_directory_by_path(pending_dir, 256, context.allocator)
	if err != nil {
		return false
	}
	defer os.file_info_slice_delete(entries, context.allocator)

	all_ok := true
	for entry in entries {
		if entry.type == os.File_Type.Directory || entry.name == UPDATE_PENDING_VERSION_NAME {
			continue
		}

		src, join_err := filepath.join([]string{pending_dir, entry.name}, context.allocator)
		if join_err != nil {
			all_ok = false
			continue
		}

		dest_name := entry.name
		if update_is_engine_name(entry.name) && entry.name != target_base {
			dest_name = target_base
		}

		dest: string
		dest, join_err = filepath.join([]string{exe_dir, dest_name}, context.allocator)
		if join_err != nil {
			delete(src)
			all_ok = false
			continue
		}

		if !update_replace_file(src, dest) {
			fmt.eprintln("[UpdateService] failed replacing", dest)
			all_ok = false
		}
		delete(src)
		delete(dest)
	}
	return all_ok
}

update_replace_file :: proc(src, dest: string) -> bool {
	when ODIN_OS == .Windows {


		aside_path := strings.concatenate({dest, UPDATE_STALE_SUFFIX})
		defer delete(aside_path)

		moved_aside := false
		for attempt in 0 ..< 60 {
			_ = os.remove(aside_path)
			if !os.exists(dest) {
				moved_aside = true
				break
			}
			if os.rename(dest, aside_path) == nil {
				moved_aside = true
				break
			}
			time.sleep(250 * time.Millisecond)
		}
		if !moved_aside {
			return false
		}
		if os.rename(src, dest) != nil {
			return false
		}
		_ = os.remove(aside_path)
		return true
	} else {
		return os.rename(src, dest) == nil
	}
}


Update_Apply_Pending :: proc(pending_dir, target_exe: string, forwarded_args: []string) -> bool {
	if !Update_Swap_Bundle(pending_dir, target_exe) {
		return false
	}

	command := make([dynamic]string, 0, 1 + len(forwarded_args))
	append(&command, target_exe)
	for argument in forwarded_args {
		append(&command, argument)
	}

	process, start_error := os.process_start(
		os.Process_Desc {
			command = command[:],
			stdin = os.stdin,
			stdout = os.stdout,
			stderr = os.stderr,
		},
	)
	delete(command)
	if start_error != nil {
		fmt.eprintln("[UpdateService] failed to relaunch after update:", start_error)
		return false
	}
	_ = process
	update_pending_clear(pending_dir)
	return true
}


update_pending_clear :: proc(pending_dir: string) {
	if len(pending_dir) == 0 {
		return
	}
	marker, join_err := filepath.join(
		[]string{pending_dir, UPDATE_PENDING_VERSION_NAME},
		context.allocator,
	)
	if join_err != nil {
		return
	}
	defer delete(marker)
	_ = os.remove(marker)
}


Update_Service_Run_Now :: proc(service: ^UpdateService) {
	if service == nil || !update_service_enabled() {
		fmt.eprintln("[UpdateService] updates are disabled for this build")
		return
	}

	report, ok := update_fetch_report()
	defer update_report_destroy(&report)
	if !ok {
		fmt.eprintln("[UpdateService] update check failed:", report.error)
		return
	}
	if !report.available {
		fmt.println("[UpdateService] already up to date at", report.current_display)
		return
	}

	if !update_service_stage_to_dir(service, report) {
		fmt.eprintln("[UpdateService] failed to stage update", report.latest_version)
		return
	}

	version, pending_dir, ready := Update_Pending_Read()
	defer delete(version)
	defer delete(pending_dir)
	if !ready {
		return
	}

	fmt.println("[UpdateService] installing", version, "...")
	if Update_Service_Spawn_Helper(pending_dir) {
		os.exit(0)
	}
	fmt.eprintln("[UpdateService] failed to launch the update installer")
}


Update_Service_Startup_Check :: proc(service: ^UpdateService, apply_now: bool) {
	if service == nil || !update_service_enabled() {return}
	if apply_now {Update_Service_Run_Now(service)}
}

Update_Handle_Command_Line :: proc() -> bool {
	apply_index := -1
	for argument, index in os.args {
		if argument == "--apply-update" {
			apply_index = index
		}
	}
	if apply_index < 0 {
		return false
	}
	if apply_index + 3 > len(os.args) {
		fmt.eprintln(
			"--apply-update requires: --apply-update <pending dir> <application executable> [-- args]",
		)
		os.exit(1)
	}

	pending_dir := os.args[apply_index + 1]
	application_exe := os.args[apply_index + 2]
	forwarded: []string
	if apply_index + 3 < len(os.args) && os.args[apply_index + 3] == "--" {
		forwarded = os.args[apply_index + 4:]
	}

	if !Update_Apply_Pending(pending_dir, application_exe, forwarded) {
		fmt.eprintln("Kinemium update application failed")
		os.exit(1)
	}
	os.exit(0)
}


Update_Service_Boot :: proc(registry: ^Registry, enabled, apply_now, no_update: bool) {
	if registry == nil || !enabled || !update_service_enabled() || no_update {
		return
	}
	object := Ensure_Service(registry, "UpdateService")
	if object == nil {
		return
	}
	Update_Service_Startup_Check(cast(^UpdateService)object, apply_now)
}


update_fetch_report :: proc() -> (UpdateReport, bool) {
	report := UpdateReport{}

	report.current_major = globals.RUNTIME_SEMANTIC_MAJOR
	report.current_minor = globals.RUNTIME_SEMANTIC_MINOR
	report.current_patch = globals.RUNTIME_SEMANTIC_PATCH
	report.current_display = strings.clone(globals.RUNTIME_VERSION_DISPLAY)
	report.current_prerelease = strings.clone(globals.RUNTIME_SEMANTIC_PRERELEASE)
	report.current_git = strings.clone(globals.RUNTIME_GIT_COMMIT)

	version, pending_dir, staged := Update_Pending_Read()
	if staged {
		report.staged_ready = true
		report.staged_version = version
	} else {
		if len(version) > 0 {
			delete(version)
		}
	}
	if len(pending_dir) > 0 {
		delete(pending_dir)
	}

	if len(globals.RUNTIME_UPDATE_URL) == 0 {
		report.status = .Check_Failed
		report.error = strings.clone("update source URL is not configured")
		return report, false
	}

	body, status, http_ok := update_http_get(globals.RUNTIME_UPDATE_URL)
	defer if body != "" {delete(body)}
	if !http_ok {
		report.status = .Check_Failed
		report.error = strings.clone("could not reach the update server")
		return report, false
	}
	if status != 200 {
		report.status = .Check_Failed
		report.error = fmt.aprintf("update server returned HTTP %d", status)
		return report, false
	}

	release, decoded := update_decode_release(body)
	if !decoded {
		report.status = .Check_Failed
		report.error = strings.clone("could not parse the update manifest")
		return report, false
	}
	defer update_release_destroy(&release)

	report.latest_tag = strings.clone(release.tag_name)
	report.latest_version = update_strip_v(release.tag_name)
	report.latest_url = strings.clone(release.html_url)
	report.latest_published = strings.clone(release.published_at)
	report.latest_notes = strings.clone(release.body)
	if len(release.target_commitish) == 40 {
		report.latest_commit = strings.clone(release.target_commitish)
	}
	if report.staged_ready && report.staged_version != report.latest_tag {
		report.staged_ready = false
	}

	if name, url, digest, size, found := update_pick_asset(release); found {
		report.asset_name = name
		report.asset_url = url
		report.asset_size = size
		report.asset_digest = digest
	} else {
		report.status = .Check_Failed
		report.error = fmt.aprintf(
			"no release asset for this platform (expected %s)",
			Update_Asset_Name(update_os_tag(), update_arch_tag()),
		)
		report.available = false
		return report, false
	}

	if Update_Release_Is_Newer(
		report.latest_version,
		globals.RUNTIME_VERSION_DISPLAY,
		release.target_commitish,
		globals.RUNTIME_GIT_COMMIT,
	) {
		report.status = .Update_Available
		report.available = true
	} else {
		report.status = .Up_To_Date
	}
	return report, true
}


update_service_cache_sync :: proc(service: ^UpdateService, force_recheck := false) -> bool {
	if service == nil {
		return false
	}
	sync.mutex_lock(&service.cache_mutex)
	defer sync.mutex_unlock(&service.cache_mutex)
	if !force_recheck &&
	   service.cached_time != 0 &&
	   time.to_unix_seconds(time.now()) - service.cached_time < UPDATE_CHECK_TTL_SECONDS {
		return service.cached_valid
	}

	fresh, ok := update_fetch_report()
	if !ok {
		service.cached_time = time.to_unix_seconds(time.now())
		if service.cached_valid {
			update_report_destroy(&fresh)
			return true
		}
		update_report_destroy(&service.cached)
		service.cached = fresh
		service.cached_valid = false
		return false
	}

	update_report_destroy(&service.cached)
	service.cached = fresh
	service.cached_valid = true
	service.cached_time = time.to_unix_seconds(time.now())
	return true
}

update_apply_status_string :: proc(status: Update_Apply_Status) -> string {
	#partial switch status {
	case .Idle:
		return "idle"
	case .Fetching:
		return "fetching"
	case .Downloading:
		return "downloading"
	case .Extracting:
		return "extracting"
	case .Ready:
		return "ready"
	case .Failed:
		return "failed"
	}
	return "idle"
}

update_apply_percent_of :: proc(downloaded, total: i64) -> f64 {
	if total <= 0 {
		return -1
	}
	return f64(downloaded) / f64(total) * 100.0
}

update_apply_set_status :: proc(service: ^UpdateService, status: Update_Apply_Status) {
	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	service.apply.status = status
}

update_apply_set_total :: proc(service: ^UpdateService, total: i64) {
	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	service.apply.total = total
	service.apply.percent = update_apply_percent_of(service.apply.downloaded, total)
}

update_apply_fail :: proc(service: ^UpdateService, message: string) {
	if service == nil {
		return
	}
	fmt.eprintln("[UpdateService] update apply failed:", message)

	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	service.apply.status = .Failed
	service.apply.running = false
	if len(service.apply.message) > 0 {
		delete(service.apply.message)
	}
	service.apply.message = strings.clone(message, context.allocator)
}

update_apply_finish :: proc(service: ^UpdateService, asset_size: i64, tag: string) {
	if service == nil {
		return
	}
	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	service.apply.running = false
	service.apply.status = .Ready
	service.apply.total = asset_size
	service.apply.downloaded = asset_size
	service.apply.percent = 100.0
	delete(service.apply.staged_tag)
	service.apply.staged_tag = strings.clone(tag)
}


update_service_snapshot_release :: proc(service: ^UpdateService) -> (report: UpdateReport) {
	if service == nil {return}
	sync.mutex_lock(&service.cache_mutex)
	defer sync.mutex_unlock(&service.cache_mutex)
	if !service.cached_valid || !service.cached.available {return}
	cached := service.cached
	report.available = cached.available
	report.latest_tag = strings.clone(cached.latest_tag)
	report.asset_url = strings.clone(cached.asset_url)
	report.asset_digest = strings.clone(cached.asset_digest)
	report.asset_size = cached.asset_size
	return
}

update_service_apply_thread_main :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	service := cast(^UpdateService)t.data
	if service == nil {
		return
	}

	update_apply_set_status(service, .Fetching)

	report := update_service_snapshot_release(service)
	defer update_report_destroy(&report)
	if !report.available || len(report.asset_url) == 0 {
		update_apply_fail(
			service,
			"no cached release is available; restart the editor to check again",
		)
		return
	}

	version, pending_dir, staged := Update_Pending_Read(report.latest_tag)
	defer if len(version) > 0 {delete(version)}
	defer if len(pending_dir) > 0 {delete(pending_dir)}
	if staged {
		update_apply_finish(service, report.asset_size, report.latest_tag)
		return
	}

	update_apply_set_status(service, .Downloading)
	update_apply_set_total(service, report.asset_size)


	staged_ok := false
	for attempt in 0 ..< 2 {
		update_apply_set_status(service, .Downloading)
		update_apply_set_downloaded(service, 0)
		sync.mutex_lock(&service.stage_mutex)
		staged_ok = update_service_stage_to_dir(service, report)
		sync.mutex_unlock(&service.stage_mutex)
		if staged_ok {
			break
		}
		if attempt == 0 {
			fmt.eprintln("[UpdateService] update download/stage failed; retrying once")
			time.sleep(2 * time.Second)
		}
	}

	if !staged_ok {
		update_apply_fail(service, "failed to download and stage the update")
		return
	}

	update_apply_finish(service, report.asset_size, report.latest_tag)
}


update_service_apply_now :: proc(service: ^UpdateService) -> bool {
	if service == nil || !update_service_enabled() {
		return false
	}

	sync.mutex_lock(&service.cache_mutex)
	can_update := service.cached_valid && service.cached.available
	sync.mutex_unlock(&service.cache_mutex)
	if !can_update {return false}

	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)
	if service.apply.running {
		return false
	}
	delete(service.apply.message)
	delete(service.apply.staged_tag)
	service.apply = UpdateApply {
		running = true,
		status  = .Fetching,
		percent = -1,
	}

	apply_thread := thread.create(update_service_apply_thread_main)
	apply_thread.data = service
	thread.start(apply_thread)
	return true
}


update_service_push_progress :: proc(L: ^vm.State, service: ^UpdateService) {
	if service == nil {
		vm.PushNil(L)
		return
	}

	sync.mutex_lock(&service.apply_mutex)
	defer sync.mutex_unlock(&service.apply_mutex)

	vm.NewTable(L, 0, 8)

	vm.PushBoolean(L, service.apply.running)
	vm.SetField(L, -2, "running")

	vm.PushString(L, update_apply_status_string(service.apply.status))
	vm.SetField(L, -2, "status")

	vm.PushNumber(L, f64(service.apply.downloaded))
	vm.SetField(L, -2, "downloaded")

	vm.PushNumber(L, f64(service.apply.total))
	vm.SetField(L, -2, "total")

	if service.apply.total > 0 {
		vm.PushNumber(L, update_apply_percent_of(service.apply.downloaded, service.apply.total))
		vm.SetField(L, -2, "percent")
	}

	if len(service.apply.message) > 0 {
		vm.PushString(L, service.apply.message)
		vm.SetField(L, -2, "message")
	}

	vm.SetReadOnly(L, -1)
}


update_service_finish_restart :: proc(L: ^vm.State, service: ^UpdateService) -> (i32, bool) {
	if service == nil || !update_service_enabled() {
		vm.PushBoolean(L, false)
		return 1, true
	}

	claimed := false
	staged_tag := ""
	sync.mutex_lock(&service.apply_mutex)
	if service.apply.status == .Ready && !service.apply.running {
		claimed = true
		staged_tag = strings.clone(service.apply.staged_tag)
		service.apply.status = .Idle
	}
	sync.mutex_unlock(&service.apply_mutex)

	if !claimed || staged_tag == "" {
		delete(staged_tag)
		vm.PushBoolean(L, false)
		return 1, true
	}

	version, pending_dir, ready := Update_Pending_Read(staged_tag)
	delete(staged_tag)
	if !ready {
		update_apply_fail(service, "staged update is no longer present")
		if len(version) > 0 {
			delete(version)
		}
		if len(pending_dir) > 0 {
			delete(pending_dir)
		}
		vm.PushBoolean(L, false)
		return 1, true
	}

	if !Update_Service_Spawn_Helper(pending_dir) {
		update_apply_fail(service, "failed to launch the update installer")
		if len(version) > 0 {
			delete(version)
		}
		if len(pending_dir) > 0 {
			delete(pending_dir)
		}
		vm.PushBoolean(L, false)
		return 1, true
	}

	if len(version) > 0 {
		delete(version)
	}
	if len(pending_dir) > 0 {
		delete(pending_dir)
	}
	Project_Autosave(service.data_model.registry, L, closing = true)
	os.exit(0)
}

update_push_current_table :: proc(L: ^vm.State, report: UpdateReport) {
	vm.NewTable(L, 0, 6)

	vm.PushString(L, report.current_display)
	vm.SetField(L, -2, "display")

	vm.PushNumber(L, f64(report.current_major))
	vm.SetField(L, -2, "major")
	vm.PushNumber(L, f64(report.current_minor))
	vm.SetField(L, -2, "minor")
	vm.PushNumber(L, f64(report.current_patch))
	vm.SetField(L, -2, "patch")

	if len(report.current_prerelease) > 0 {
		vm.PushString(L, report.current_prerelease)
		vm.SetField(L, -2, "prerelease")
	}
	if len(report.current_git) > 0 {
		vm.PushString(L, report.current_git)
		vm.SetField(L, -2, "git")
	}

	vm.SetReadOnly(L, -1)
}

update_push_latest_table :: proc(L: ^vm.State, report: UpdateReport) {
	if len(report.latest_tag) == 0 {
		vm.PushNil(L)
		return
	}

	vm.NewTable(L, 0, 9)

	if len(report.latest_commit) > 0 {
		vm.PushString(L, report.latest_commit)
		vm.SetField(L, -2, "commit")
	}
	vm.PushString(L, report.latest_version)
	vm.SetField(L, -2, "version")
	vm.PushString(L, report.latest_tag)
	vm.SetField(L, -2, "tag")
	vm.PushString(L, report.latest_url)
	vm.SetField(L, -2, "release_url")
	vm.PushString(L, report.latest_published)
	vm.SetField(L, -2, "published")
	vm.PushString(L, report.latest_notes)
	vm.SetField(L, -2, "notes")
	vm.PushString(L, report.asset_name)
	vm.SetField(L, -2, "asset_name")
	vm.PushString(L, report.asset_url)
	vm.SetField(L, -2, "asset_url")
	vm.PushNumber(L, f64(report.asset_size))
	vm.SetField(L, -2, "asset_size")

	vm.SetReadOnly(L, -1)
}

update_push_staged_table :: proc(L: ^vm.State, report: UpdateReport) {
	vm.NewTable(L, 0, 2)

	vm.PushBoolean(L, report.staged_ready)
	vm.SetField(L, -2, "ready")
	if len(report.staged_version) > 0 {
		vm.PushString(L, report.staged_version)
		vm.SetField(L, -2, "version")
	}

	vm.SetReadOnly(L, -1)
}

update_service_push_available :: proc(
	L: ^vm.State,
	service: ^UpdateService,
	force_recheck := false,
) {
	if service == nil || !update_service_enabled() {
		vm.PushNil(L)
		return
	}

	cached := update_service_cache_sync(service, force_recheck)
	report := service.cached

	if !cached || !service.cached_valid {
		vm.NewTable(L, 0, 3)
		vm.PushBoolean(L, false)
		vm.SetField(L, -2, "available")
		vm.PushString(L, "check_failed")
		vm.SetField(L, -2, "status")
		vm.PushString(L, report.error)
		vm.SetField(L, -2, "error")
		return
	}

	vm.NewTable(L, 0, 6)

	vm.PushBoolean(L, report.available)
	vm.SetField(L, -2, "available")

	vm.PushString(L, update_status_string(report.status))
	vm.SetField(L, -2, "status")

	update_push_current_table(L, report)
	vm.SetField(L, -2, "current")

	update_push_latest_table(L, report)
	vm.SetField(L, -2, "latest")

	update_push_staged_table(L, report)
	vm.SetField(L, -2, "staged")

	if len(report.error) > 0 {
		vm.PushString(L, report.error)
		vm.SetField(L, -2, "error")
	}

	vm.SetReadOnly(L, -1)
}
