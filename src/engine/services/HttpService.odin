#+build !js
// wire:service
package services

import "core:bytes"
import "core:fmt"
import "core:io"
import "core:math"
import "core:mem"
import "core:net"
import "core:slice"
import "core:strconv"
import "core:strings"
import "core:thread"
import "core:time"
import "vendor:sdl3"

import assetstore "../assetstore"
import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import tracy "../util/odin-tracy"
import vm "../vm"
import json "core:encoding/json"

import http "../util/odin-http"
import http_client "../util/odin-http/client"

HttpService_Class := classes.Class_Info {
	name   = "HttpService",
	parent = &Service_Class,
}

guid_counter: u64 = 1

services_async_allocator_state: mem.Mutex_Allocator
services_async_allocator_ready := false

services_async_allocator :: proc() -> mem.Allocator {
	if !services_async_allocator_ready {
		mem.mutex_allocator_init(&services_async_allocator_state, context.allocator)
		services_async_allocator_ready = true
	}
	return mem.mutex_allocator(&services_async_allocator_state)
}

Http_Async_Job :: struct {
	allocator:               mem.Allocator,
	worker:                  ^thread.Thread,
	request:                 http_client.Request,
	url:                     string,
	callback_ref:            i32,
	caller_thread_ref:       i32,
	main_thread:             ^vm.State,
	response_body:           string,
	start_error:             string,
	start_failed:            bool,
	response_status:         int,
	response_status_message: string,
	response_header_keys:    [dynamic]string,
	response_header_values:  [dynamic]string,
	success:                 bool,
	image:                   bool,
	response_table:          bool,
	owned_header_keys:       [dynamic]string,
	owned_header_values:     [dynamic]string,
}

HttpService :: struct {
	using service:         Service,
	http_enabled:          bool,
	script_http_enabled:   bool,
	allow_private_network: bool,
	web_streams:           [dynamic]^WebStreamClient,
	async_jobs:            [dynamic]^Http_Async_Job,
}

http_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(HttpService)

	service.service = Service_Init(&HttpService_Class, "HttpService", data_model)

	service.http_enabled = true

	return &service.object
}

HTTP_SCRIPT_MAX_BODY :: 16 * 1024 * 1024
HTTP_ASYNC_MAX_WORKERS :: 8

http_service_header_allowed :: proc(key, value: string) -> bool {
	if key == "" ||
	   strings.contains(key, "\r") ||
	   strings.contains(key, "\n") ||
	   strings.contains(value, "\r") ||
	   strings.contains(value, "\n") {return false}
	return !strings.equal_fold(key, "host") && !strings.equal_fold(key, "content-length")
}

http_service_trusted :: proc(L: ^vm.State) -> bool {
	return vm.ThreadHasSecurityCapability(L, datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS)
}

http_service_script_allowed :: proc(service: ^HttpService, L: ^vm.State) -> bool {
	return(
		service.http_enabled &&
		(service.script_http_enabled ||
				http_service_trusted(L) ||
				vm.ThreadHasSecurityCapability(L, i64(enums.SecurityCapability.Network))) \
	)
}

http_service_set :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	en: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	if key != "HttpEnabled" && key != "AllowPrivateNetwork" {return false}
	if !http_service_trusted(L) {
		_ = vm.RaiseError(L, "HTTP configuration requires trusted editor permissions")
		return true
	}
	if !vm.IsBoolean(L, value_index) {
		_ = vm.RaiseError(L, "HTTP configuration expects a boolean")
		return true
	}
	service := cast(^HttpService)object
	if key ==
	   "HttpEnabled" {service.script_http_enabled = vm.ArgBoolean(L, value_index)} else {service.allow_private_network = vm.ArgBoolean(L, value_index)}
	return true
}

http_service_body_string :: proc(body: http_client.Body_Type) -> string {
	switch value in body {
	case http_client.Body_Plain:
		return string(value)

	case http_client.Body_Url_Encoded:
		builder := strings.builder_make(context.temp_allocator)

		first := true

		for key, item in value {
			if !first {
				strings.write_byte(&builder, '&')
			}

			first = false

			encoded_key := net.percent_encode(key, context.temp_allocator)

			encoded_value := net.percent_encode(item, context.temp_allocator)

			strings.write_string(&builder, encoded_key)
			strings.write_byte(&builder, '=')
			strings.write_string(&builder, encoded_value)
		}

		return strings.to_string(builder)

	case http_client.Body_Error:
		return ""
	}

	return ""
}

http_async_job_destroy :: proc(job: ^Http_Async_Job) {
	if job == nil {return}
	allocator := job.allocator
	http_client.request_destroy(&job.request)
	if job.url != "" {delete(job.url, allocator)}
	if job.response_body != "" {delete(job.response_body, allocator)}
	if job.start_error != "" {delete(job.start_error, allocator)}
	if job.response_status_message != "" {delete(job.response_status_message, allocator)}
	for key in job.response_header_keys {delete(key, allocator)}
	for value in job.response_header_values {delete(value, allocator)}
	delete(job.response_header_keys)
	delete(job.response_header_values)
	for key in job.owned_header_keys {delete(key, allocator)}
	for value in job.owned_header_values {delete(value, allocator)}
	delete(job.owned_header_keys)
	delete(job.owned_header_values)
	free(job, allocator)
}

http_async_worker :: proc(data: rawptr) {
	job := cast(^Http_Async_Job)data
	context.allocator = job.allocator
	response, request_err := http_client.request(&job.request, job.url, job.allocator)
	if request_err != nil {
		job.success = false
		return
	}
	defer http_client.response_destroy(&response)

	job.response_status = int(response.status)
	job.success = http.status_is_success(response.status)
	status_line := http.status_string(response.status)
	status_message := status_line
	if len(status_line) > 4 {status_message = status_line[4:]}
	job.response_status_message = strings.clone(status_message, job.allocator)
	if job.response_table {
		job.response_header_keys = make([dynamic]string, 0, job.allocator)
		job.response_header_values = make([dynamic]string, 0, job.allocator)
		for key, value in response.headers._kv {
			append(&job.response_header_keys, strings.clone(key, job.allocator))
			append(&job.response_header_values, strings.clone(value, job.allocator))
		}
	}
	body, body_allocated, body_err := http_client.response_body(
		&response,
		max_length = HTTP_SCRIPT_MAX_BODY,
		allocator = job.allocator,
	)
	if body_err != nil {
		job.success = false
		return
	}
	defer http_client.body_destroy(body, body_allocated, job.allocator)

	text := http_service_body_string(body)
	if text != "" {
		job.response_body = strings.clone(text, job.allocator)
	}
}

http_service_start_pending :: proc(service: ^HttpService) {
	active := 0
	for job in service.async_jobs {
		if job != nil && job.worker != nil {active += 1}
	}
	if active >= HTTP_ASYNC_MAX_WORKERS {return}

	for job in service.async_jobs {
		if active >= HTTP_ASYNC_MAX_WORKERS {break}
		if job == nil || job.worker != nil || job.start_failed {continue}
		job.worker = thread.create_and_start_with_data(
			rawptr(job),
			http_async_worker,
			name = "Kinemium HTTP request",
		)
		if job.worker == nil {
			job.start_failed = true
			job.start_error = strings.clone(
				"Could not start the HTTP worker thread",
				job.allocator,
			)
		} else {
			active += 1
		}
	}
}

http_service_queue_get :: proc(
	service: ^HttpService,
	L: ^vm.State,
	url: string,
	callback_index: int,
	headers_index: int = 0,
	image := false,
) -> i32 {
	if !thread.IS_SUPPORTED {
		return vm.RaiseError(L, "Asynchronous HTTP is unavailable on this platform")
	}
	if vm.TypeOf(L, callback_index) != .Function {
		return vm.RaiseError(L, "Asynchronous HTTP expects a callback function")
	}
	if len(url) == 0 || len(url) > 8192 {
		return vm.RaiseError(L, "HTTP URL is empty or too long")
	}

	allocator := services_async_allocator()
	job := new(Http_Async_Job, allocator)
	job.allocator = allocator
	job.url = strings.clone(url, allocator)
	job.image = image
	http_client.request_init(&job.request, .Get, allocator)
	job.request.public_only = !service.allow_private_network

	if headers_index != 0 && vm.IsTable(L, headers_index) {
		job.owned_header_keys = make([dynamic]string, 0, allocator)
		job.owned_header_values = make([dynamic]string, 0, allocator)
		vm.PushNil(L)
		for vm.Next(L, headers_index) {
			key, key_ok := vm.ToString(L, -2)
			value, value_ok := vm.ToString(L, -1)
			if key_ok && value_ok && http_service_header_allowed(key, value) {
				owned_value := strings.clone(value, allocator)
				owned_key := http.headers_set(&job.request.headers, key, owned_value)
				append(&job.owned_header_keys, owned_key)
				append(&job.owned_header_values, owned_value)
			}
			vm.Pop(L)
		}
	}

	vm.PushValue(L, callback_index)
	job.callback_ref = vm.RetainValue(L)
	vm.Pop(L)
	vm.PushCurrentThread(L)
	job.caller_thread_ref = vm.RetainValue(L)
	vm.Pop(L)
	job.main_thread = L
	append(&service.async_jobs, job)
	http_service_start_pending(service)
	return 0
}

http_service_queue_request :: proc(
	service: ^HttpService,
	L: ^vm.State,
	request_index: int,
	callback_index: int,
) -> i32 {
	if !thread.IS_SUPPORTED {
		return vm.RaiseError(L, "Asynchronous HTTP is unavailable on this platform")
	}
	if vm.TypeOf(L, callback_index) != .Function {
		return vm.RaiseError(L, "RequestAsync callback must be a function")
	}
	if !vm.IsTable(L, request_index) {
		return vm.RaiseError(L, "RequestAsync expects a request table")
	}

	vm.GetField(L, request_index, "Url")
	if !vm.IsString(L, -1) {
		vm.Pop(L)
		return vm.RaiseError(L, "RequestAsync requires Url")
	}
	url := vm.ArgString(L, -1)
	vm.Pop(L)
	if len(url) == 0 || len(url) > 8192 {
		return vm.RaiseError(L, "RequestAsync URL is empty or too long")
	}

	vm.GetField(L, request_index, "Method")
	method_string := vm.ArgOptionalString(L, -1, "GET")
	vm.Pop(L)
	method, method_ok := http.method_parse(method_string)
	if !method_ok {
		return vm.RaiseError(L, fmt.tprintf("Unsupported HTTP method '%s'", method_string))
	}

	vm.GetField(L, request_index, "Body")
	request_body := vm.ArgOptionalString(L, -1, "")
	vm.Pop(L)

	allocator := services_async_allocator()
	job := new(Http_Async_Job, allocator)
	job.allocator = allocator
	job.url = strings.clone(url, allocator)
	job.response_table = true
	http_client.request_init(&job.request, method, allocator)
	local_plugin_loopback := http_service_trusted(L) && http_service_loopback_url(url)
	job.request.public_only = !(service.allow_private_network || local_plugin_loopback)
	if request_body != "" {
		if _, write_err := bytes.buffer_write_string(&job.request.body, request_body);
		   write_err != nil {
			http_async_job_destroy(job)
			return vm.RaiseError(
				L,
				fmt.tprintf("HttpService failed to write request body: %v", write_err),
			)
		}
	}

	vm.GetField(L, request_index, "Headers")
	if vm.IsTable(L, -1) {
		headers_index := vm.StackTop(L)
		job.owned_header_keys = make([dynamic]string, 0, allocator)
		job.owned_header_values = make([dynamic]string, 0, allocator)
		vm.PushNil(L)
		for vm.Next(L, headers_index) {
			key, key_ok := vm.ToString(L, -2)
			value, value_ok := vm.ToString(L, -1)
			if key_ok && value_ok && http_service_header_allowed(key, value) {
				owned_value := strings.clone(value, allocator)
				owned_key := http.headers_set(&job.request.headers, key, owned_value)
				append(&job.owned_header_keys, owned_key)
				append(&job.owned_header_values, owned_value)
			}
			vm.Pop(L)
		}
		vm.Pop(L)
	} else {
		vm.Pop(L)
	}

	vm.PushValue(L, callback_index)
	job.callback_ref = vm.RetainValue(L)
	vm.Pop(L)
	vm.PushCurrentThread(L)
	job.caller_thread_ref = vm.RetainValue(L)
	vm.Pop(L)
	job.main_thread = L
	append(&service.async_jobs, job)
	http_service_start_pending(service)
	return 0
}

HttpService_Update :: proc(
	registry: ^Registry,
	L: ^vm.State,
	datatype_registry: ^datatypes.Registry,
) {
	if registry == nil || L == nil {return}
	descriptor := Find_Service(registry, "HttpService")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^HttpService)descriptor.object

	for index := len(service.async_jobs) - 1; index >= 0; index -= 1 {
		job := service.async_jobs[index]
		if job == nil {
			continue
		}
		if job.worker == nil && !job.start_failed {
			continue
		}
		if job.worker != nil {
			if !thread.is_done(job.worker) {continue}
			thread.destroy(job.worker)
		} else {
			job.success = false
			job.response_body = ""
		}
		callback_state := job.main_thread if job.main_thread != nil else L
		vm.PushRegistryReference(callback_state, job.callback_ref)
		argument_count := 2
		if job.image {
			content := datatypes.Content{}
			content_ok := false
			if job.success && job.response_body != "" {
				hash := assetstore.Content_Id(transmute([]u8)job.response_body)
				content_id := fmt.aprintf("memory://http/%s", hash, allocator = job.allocator)
				registered := classes.ImageLabel_Register_Runtime_Image(
					content_id,
					job.response_body,
				)
				if registered != "" {
					content = datatypes.Content_From_URI(registered)
					content_ok = true
				}
				delete(content_id, job.allocator)
				delete(hash)
			}
			vm.PushBoolean(callback_state, content_ok)
			if content_ok {
				datatypes.Push_Content(callback_state, datatype_registry, content)
			} else {
				vm.PushNil(callback_state)
			}
		} else if job.response_table {
			argument_count = 1
			vm.NewTable(callback_state, 0, 5)
			vm.PushBoolean(callback_state, job.success)
			vm.SetField(callback_state, -2, "Success")
			vm.PushNumber(callback_state, f64(job.response_status))
			vm.SetField(callback_state, -2, "StatusCode")
			status_message := job.response_status_message
			if status_message == "" {status_message = "Network Error"}
			vm.PushString(callback_state, status_message)
			vm.SetField(callback_state, -2, "StatusMessage")
			vm.PushBytes(callback_state, transmute([]u8)job.response_body)
			vm.SetField(callback_state, -2, "Body")
			vm.NewTable(callback_state, 0, len(job.response_header_keys))
			for header_index in 0 ..< len(job.response_header_keys) {
				vm.PushString(callback_state, job.response_header_values[header_index])
				vm.SetField(callback_state, -2, job.response_header_keys[header_index])
			}
			vm.SetField(callback_state, -2, "Headers")
		} else {
			vm.PushBoolean(callback_state, job.success)
			vm.PushString(
				callback_state,
				job.start_error if job.start_failed else job.response_body,
			)
		}
		callback_stack_top := vm.StackTop(callback_state)
		if scheduler_descriptor := Find_Service(registry, "TaskScheduler");
		   scheduler_descriptor != nil && scheduler_descriptor.object != nil {
			callback_index := callback_stack_top - argument_count
			_ = queue_function(
				cast(^TaskScheduler)scheduler_descriptor.object,
				callback_state,
				callback_index,
				callback_index + 1,
				0,
				true,
				"HttpService callback",
			)
			vm.SetStackTop(callback_state, callback_stack_top - argument_count - 1)
		} else {
			call_ok, call_error := vm.ProtectedCall(callback_state, argument_count, 0)
			if !call_ok {
				fmt.eprintf("[HttpService] async callback failed: %s\n", call_error)
				delete(call_error)
			}
		}
		vm.ReleaseValue(callback_state, job.callback_ref)
		vm.ReleaseValue(callback_state, job.caller_thread_ref)
		http_async_job_destroy(job)
		ordered_remove(&service.async_jobs, index)
	}
	http_service_start_pending(service)
}

http_service_apply_headers :: proc(
	L: ^vm.State,
	req: ^http_client.Request,
	table_index: int,
	allocated_keys: ^[dynamic]string,
) {
	if !vm.IsTable(L, table_index) {
		return
	}

	vm.PushNil(L)

	for vm.Next(L, table_index) {
		key, key_ok := vm.ToString(L, -2)
		value, value_ok := vm.ToString(L, -1)

		if key_ok && value_ok && http_service_header_allowed(key, value) {
			allocated_key := http.headers_set(&req.headers, key, value)

			append(allocated_keys, allocated_key)
		}

		vm.Pop(L)
	}
}

HttpService_GetAsync :: proc(
	service: ^HttpService,
	url: string,
	allocator := context.allocator,
	max_length := -1,
) -> (
	body: string,
	ok: bool,
) {
	if !service.http_enabled {
		return "", false
	}

	req: http_client.Request
	http_client.request_init(&req, .Get, allocator)
	req.public_only = !service.allow_private_network
	defer http_client.request_destroy(&req)

	response, err := http_client.request(&req, url, allocator)
	if err != nil {
		fmt.eprintf("[HttpService] get error: %v (url: %s)\n", err, url)
		return "", false
	}
	defer http_client.response_destroy(&response)

	response_body, body_allocated, body_err := http_client.response_body(
		&response,
		max_length = max_length,
		allocator = allocator,
	)

	if body_err != nil {
		return "", false
	}

	defer http_client.body_destroy(response_body, body_allocated, allocator)

	if !http.status_is_success(response.status) {
		return "", false
	}

	#partial switch value in response_body {
	case http_client.Body_Plain:
		return strings.clone(string(value), allocator), true
	}

	return "", false
}

// Worker extensions use this host-side entrypoint instead of opening
// sockets themselves. Requests inherit HttpService's private-network policy.
HttpService_Worker_Request :: proc(
	service: ^HttpService,
	method_name, url: string,
	request_body: []u8,
	allocator := context.allocator,
) -> (
	response_body: string,
	status_code: int,
	ok: bool,
) {
	if service == nil ||
	   !service.http_enabled ||
	   len(url) == 0 ||
	   len(url) > 8192 ||
	   len(request_body) > 256 * 1024 {
		return "", 0, false
	}
	method, method_ok := http.method_parse(method_name)
	if !method_ok {return "", 0, false}

	req: http_client.Request
	http_client.request_init(&req, method, allocator)
	req.public_only = !service.allow_private_network
	defer http_client.request_destroy(&req)
	if len(request_body) > 0 {
		if _, write_err := bytes.buffer_write_string(&req.body, string(request_body));
		   write_err != nil {
			return "", 0, false
		}
	}

	response, request_err := http_client.request(&req, url, allocator)
	if request_err != nil {return "", 0, false}
	defer http_client.response_destroy(&response)

	body, body_allocated, body_err := http_client.response_body(
		&response,
		max_length = 1024 * 1024 - 9,
		allocator = allocator,
	)
	if body_err != nil {return "", int(response.status), false}
	defer http_client.body_destroy(body, body_allocated, allocator)

	status_code = int(response.status)
	#partial switch value in body {
	case http_client.Body_Plain:
		response_body = strings.clone(string(value), allocator)
		ok = true
	}
	return
}

HttpService_GetJSON :: proc(
	service: ^HttpService,
	url: string,
	output: ^$T,
	allocator := context.allocator,
) -> bool {
	body, ok := HttpService_GetAsync(service, url, allocator)
	if !ok {
		return false
	}
	defer delete(body, allocator)

	err := json.unmarshal_string(body, output, allocator = allocator)
	return err == nil
}

HttpService_GetImageBytes :: proc(
	service: ^HttpService,
	url: string,
	L: ^vm.State,
	headers_index: int,
	allocator := context.allocator,
) -> (
	content: datatypes.Content,
	ok: bool,
) {
	if !service.http_enabled {
		return datatypes.Content{}, false
	}

	req: http_client.Request
	http_client.request_init(&req, .Get)
	req.public_only = !service.allow_private_network

	allocated_header_keys := make([dynamic]string)

	defer {
		http_client.request_destroy(&req)

		for key in allocated_header_keys {
			delete(key)
		}

		delete(allocated_header_keys)
	}

	if headers_index != 0 {
		http_service_apply_headers(L, &req, headers_index, &allocated_header_keys)
	}

	response, err := http_client.request(&req, url)
	if err != nil {
		fmt.eprintf("[HttpService] image request failed: %v (url: %s)\n", err, url)
		return datatypes.Content{}, false
	}
	defer http_client.response_destroy(&response)

	if !http.status_is_success(response.status) {
		fmt.eprintf(
			"[HttpService] image request returned %s (url: %s)\n",
			http.status_string(response.status),
			url,
		)
		return datatypes.Content{}, false
	}

	data, body_allocated, body_err := http_client.response_body(
		&response,
		max_length = HTTP_SCRIPT_MAX_BODY,
		allocator = allocator,
	)
	if body_err != nil {
		return datatypes.Content{}, false
	}
	defer http_client.body_destroy(data, body_allocated, allocator)

	image_data := http_service_body_string(data)

	if len(image_data) == 0 {
		return datatypes.Content{}, false
	}

	hash := assetstore.Content_Id(transmute([]u8)image_data)
	defer delete(hash)

	content_id := fmt.aprintf("memory://http/%s", hash, allocator = allocator)
	defer delete(content_id, allocator)

	registered := classes.ImageLabel_Register_Runtime_Image(content_id, image_data)

	if registered == "" {
		return datatypes.Content{}, false
	}

	return datatypes.Content_From_URI(registered), true
}

http_service_loopback_url :: proc(url: string) -> bool {
	authority := url
	if strings.has_prefix(authority, "http://") {
		authority = authority[len("http://"):]
	} else if strings.has_prefix(authority, "https://") {
		authority = authority[len("https://"):]
	} else {
		return false
	}
	separators := [3]u8{'/', '?', '#'}
	for separator in separators {
		if position := strings.index_byte(authority, separator); position >= 0 {
			authority = authority[:position]
		}
	}
	hosts := [3]string{"localhost", "127.0.0.1", "[::1]"}
	for host in hosts {
		if strings.equal_fold(authority, host) {
			return true
		}
		if len(authority) > len(host) &&
		   authority[len(host)] == ':' &&
		   strings.equal_fold(authority[:len(host)], host) {
			port := authority[len(host) + 1:]
			if port == "" {return false}
			for digit in port {
				if digit < '0' || digit > '9' {return false}
			}
			return true
		}
	}
	return false
}

http_service_ws_private_url :: proc(url: string) -> bool {
	authority := url
	if strings.has_prefix(authority, "ws://") {
		authority = authority[len("ws://"):]
	} else if strings.has_prefix(authority, "wss://") {
		authority = authority[len("wss://"):]
	} else {
		return false
	}
	for separator in ([3]u8{'/', '?', '#'}) {
		if position := strings.index_byte(authority, separator); position >= 0 {
			authority = authority[:position]
		}
	}
	if at := strings.last_index_byte(authority, '@'); at >= 0 {
		authority = authority[at + 1:]
	}
	if strings.has_prefix(authority, "[") {
		end := strings.index_byte(authority, ']')
		if end <= 0 {return true}
		inner := authority[1:end]
		return(
			inner == "::1" ||
			strings.has_prefix(inner, "fe8") ||
			strings.has_prefix(inner, "fe9") ||
			strings.has_prefix(inner, "fea") ||
			strings.has_prefix(inner, "feb") ||
			strings.has_prefix(inner, "fc") ||
			strings.has_prefix(inner, "fd") \
		)
	}
	host := authority
	if colon := strings.index_byte(host, ':'); colon >= 0 {host = host[:colon]}
	if strings.equal_fold(host, "localhost") {return true}
	parts := strings.split(host, ".", context.temp_allocator)
	defer delete(parts)
	if len(parts) != 4 {return false}
	nums: [4]int
	for part, index in parts {
		value, parsed := strconv.parse_int(part, 10)
		if !parsed || value < 0 || value > 255 {return false}
		nums[index] = value
	}
	a, b := nums[0], nums[1]
	return(
		a == 0 ||
		a == 10 ||
		a == 127 ||
		a >= 224 ||
		(a == 169 && b == 254) ||
		(a == 172 && b >= 16 && b <= 31) ||
		(a == 192 && b == 168) ||
		(a == 100 && b >= 64 && b <= 127) \
	)
}

http_service_send :: proc(
	L: ^vm.State,
	method: http.Method,
	url: string,
	allow_private_network: bool,
	request_body: string = "",
	content_type: string = "",
	headers_index: int = 0,
	return_response_table: bool = false,
	require_success: bool = true,
) -> i32 {
	tracy.ZoneNC("HTTP Request", 0xD19A66)
	req: http_client.Request

	http_client.request_init(&req, method)
	local_plugin_loopback := http_service_trusted(L) && http_service_loopback_url(url)
	req.public_only = !(allow_private_network || local_plugin_loopback)

	allocated_header_keys := make([dynamic]string)

	defer {
		http_client.request_destroy(&req)

		for key in allocated_header_keys {
			delete(key)
		}

		delete(allocated_header_keys)
	}

	if content_type != "" {
		http.headers_set_content_type_string(&req.headers, content_type)
	}

	if headers_index != 0 {
		http_service_apply_headers(L, &req, headers_index, &allocated_header_keys)
	}

	if request_body != "" {
		_, write_error := bytes.buffer_write_string(&req.body, request_body)

		if write_error != nil {
			return vm.RaiseError(
				L,
				fmt.tprintf("HttpService failed to write request body: %v", write_error),
			)
		}
	}

	response, request_error := http_client.request(&req, url)

	if request_error != nil {
		return vm.RaiseError(L, fmt.tprintf("HttpService request failed: %v", request_error))
	}

	defer http_client.response_destroy(&response)

	response_body, body_allocated, body_error := http_client.response_body(
		&response,
		max_length = HTTP_SCRIPT_MAX_BODY,
	)

	if body_error != nil {
		return vm.RaiseError(
			L,
			fmt.tprintf("HttpService failed to read response body: %v", body_error),
		)
	}

	defer http_client.body_destroy(response_body, body_allocated)

	body := http_service_body_string(response_body)

	status_code := int(response.status)
	status_line := http.status_string(response.status)

	status_message := status_line

	if len(status_line) > 4 {
		status_message = status_line[4:]
	}

	success := http.status_is_success(response.status)

	if return_response_table {
		vm.NewTable(L, 0, 5)

		vm.PushBoolean(L, success)
		vm.SetField(L, -2, "Success")

		vm.PushNumber(L, f64(status_code))
		vm.SetField(L, -2, "StatusCode")

		vm.PushString(L, status_message)
		vm.SetField(L, -2, "StatusMessage")

		vm.PushBytes(L, transmute([]u8)body)
		vm.SetField(L, -2, "Body")

		vm.NewTable(L, 0, http.headers_count(response.headers))

		for key, value in response.headers._kv {
			vm.PushString(L, value)
			vm.SetField(L, -2, key)
		}

		vm.SetField(L, -2, "Headers")

		return 1
	}

	if require_success && !success {
		return vm.RaiseError(
			L,
			fmt.tprintf("HttpService request failed with HTTP %s", status_line),
		)
	}

	vm.PushBytes(L, transmute([]u8)body)
	return 1
}

http_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^HttpService)object

	switch key {
	case "HttpEnabled":
		vm.PushBoolean(L, http_service_script_allowed(service, L))
		return true
	case "AllowPrivateNetwork":
		vm.PushBoolean(L, service.allow_private_network)
		return true

	case "GetAsync",
	     "GetImageBytesAsync",
	     "GetImageBytes",
	     "PostAsync",
	     "RequestAsync",
	     "CreateWebStreamClient",
	     "GenerateGUID",
	     "JSONDecode",
	     "JSONEncode",
	     "OpenLink",
	     "UrlEncode",
	     "UrlDecode":
		vm.PushUserdataMethod(L, key)
		return true
	}

	return false
}

http_hex_digit :: proc(c: u8) -> (u8, bool) {
	if c >= '0' && c <= '9' {return c - '0', true}
	if c >= 'a' && c <= 'f' {return c - 'a' + 10, true}
	if c >= 'A' && c <= 'F' {return c - 'A' + 10, true}
	return 0, false
}

http_service_push_guid :: proc(L: ^vm.State, bracketed: bool) {
	seed := time.now()
	raw := u128(time.to_unix_nanoseconds(seed))
	raw ~= u128(seed._nsec) << 64
	raw ~= u128(guid_counter)
	guid_counter += 1

	guid: [16]u8
	for index in 0 ..< 16 {
		guid[index] = u8(raw >> (u8(index % 16) * 8))
	}

	guid[6] = guid[6] & 0x0f | 0x40
	guid[8] = guid[8] & 0x3f | 0x80

	out: [36]u8
	hex_digits := "0123456789abcdef"
	hex_nibbles := [16]u8{0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}

	group_sizes := [5]int{4, 2, 2, 2, 6}
	group_index := 0
	position := 0
	byte_index := 0
	for size in group_sizes {
		for _ in 0 ..< size {
			high := hex_nibbles[guid[byte_index] >> 4]
			low := hex_nibbles[guid[byte_index] & 0x0f]
			out[position] = hex_digits[high]
			out[position + 1] = hex_digits[low]
			position += 2
			byte_index += 1
		}
		if group_index < 4 {
			out[position] = '-'
			position += 1
		}
		group_index += 1
	}

	if bracketed {
		vm.PushString(L, fmt.tprintf("{{%s}}", string(out[:])))
	} else {
		vm.PushString(L, string(out[:]))
	}
}

http_push_json_value :: proc(L: ^vm.State, value: json.Value) {
	#partial switch v in value {
	case json.Null:
		vm.PushNil(L)
	case json.Integer:
		vm.PushNumber(L, f64(i64(v)))
	case json.Float:
		vm.PushNumber(L, f64(v))
	case json.Boolean:
		vm.PushBoolean(L, bool(v))
	case json.String:
		vm.PushString(L, string(v))
	case json.Array:
		vm.NewTable(L, 0, 0)
		for item, index in v {
			http_push_json_value(L, item)
			vm.SetArrayValue(L, -2, index + 1)
		}
	case json.Object:
		vm.NewTable(L, 0, 0)
		for key, item in v {
			vm.PushString(L, string(key))
			http_push_json_value(L, item)
			vm.RawSet(L, -3)
		}
	}
}

JSON_MAX_DEPTH :: 64

http_json_depth_valid :: proc(source: string) -> bool {
	tokenizer := json.make_tokenizer(source, spec = .JSON)
	depth := 0
	for {
		token, err := json.get_token(&tokenizer)
		if token.kind == .EOF {return depth == 0 && token.offset >= len(source)}
		if err != nil {return false}
		#partial switch token.kind {
		case .Open_Brace, .Open_Bracket:
			depth += 1
			if depth > JSON_MAX_DEPTH {return false}
		case .Close_Brace, .Close_Bracket:
			depth -= 1
			if depth < 0 {return false}
		case:
		}
	}
}

http_write_json :: proc(writer: io.Writer, value: json.Value) -> json.Marshal_Error {
	#partial switch v in value {
	case json.Array:
		io.write_byte(writer, '[') or_return
		for item, index in v {
			if index > 0 {io.write_byte(writer, ',') or_return}
			http_write_json(writer, item) or_return
		}
		io.write_byte(writer, ']') or_return
	case json.Object:
		keys := make([]string, len(v), context.temp_allocator)
		index := 0
		for key in v {
			keys[index] = key
			index += 1
		}
		slice.sort_by(keys, proc(a, b: string) -> bool {return a < b})
		io.write_byte(writer, '{') or_return
		for key, i in keys {
			if i > 0 {io.write_byte(writer, ',') or_return}
			json.write_quoted_json_string(writer, key) or_return
			io.write_byte(writer, ':') or_return
			http_write_json(writer, v[key]) or_return
		}
		io.write_byte(writer, '}') or_return
	case:
		return json.marshal_to_writer(writer, value)
	}
	return nil
}

http_lua_to_json :: proc(
	L: ^vm.State,
	index: int,
	depth: int,
) -> (
	value: json.Value,
	err: string,
) {
	if depth > JSON_MAX_DEPTH || (depth == JSON_MAX_DEPTH && vm.IsTable(L, index)) {
		return nil, "tables are nested too deeply (is there a cycle?)"
	}

	#partial switch vm.TypeOf(L, index) {
	case .Boolean:
		return json.Boolean(vm.ArgBoolean(L, index)), ""

	case .Integer:
		return json.Integer(vm.ArgInteger(L, index)), ""

	case .Number:
		number, _ := vm.ToNumber(L, index)

		if number != number || math.is_inf(number) {
			return nil, "cannot encode NaN or infinity as JSON"
		}

		if number == math.floor(number) && abs(number) < 1e15 {
			return json.Integer(i64(number)), ""
		}

		return json.Float(number), ""

	case .String:
		text, _ := vm.ToString(L, index)

		return json.String(strings.clone(text)), ""

	case .Table:
		return http_lua_table_to_json(L, index, depth)
	}

	return nil, fmt.tprintf("cannot encode a %s value as JSON", vm.TypeName(L, index))
}

http_lua_table_to_json :: proc(
	L: ^vm.State,
	index: int,
	depth: int,
) -> (
	value: json.Value,
	err: string,
) {
	stack_top := vm.StackTop(L)
	defer vm.SetStackTop(L, stack_top)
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

			item, item_err := http_lua_to_json(L, vm.StackTop(L), depth + 1)

			vm.Pop(L)

			if item_err != "" {
				json.destroy_value(array)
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
			key = fmt.aprintf("%d", vm.ArgInteger(L, key_index))

		case .Number:
			number, _ := vm.ToNumber(L, key_index)

			if number == math.floor(number) && abs(number) < 1e15 {
				key = fmt.aprintf("%d", i64(number))
			} else {
				key = fmt.aprintf("%v", number)
			}

		case .String:
			raw_key, _ := vm.ToString(L, key_index)


			key = strings.clone(raw_key)

		case:
			json.destroy_value(object)
			return nil, "table keys must be strings or numbers"
		}

		item, item_err := http_lua_to_json(L, value_index, depth + 1)

		if item_err != "" {
			delete(key)
			json.destroy_value(object)
			return nil, item_err
		}

		if previous, exists := object[key]; exists {
			json.destroy_value(previous)
			object[key] = item
			delete(key)
		} else {
			object[key] = item
		}

		vm.Pop(L)
	}

	return object, ""
}

http_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method_name: string,
) -> (
	i32,
	bool,
) {
	service := cast(^HttpService)object

	switch method_name {
	case "GetAsync":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
		}

		url := vm.ArgString(L, 2)
		if vm.TypeOf(L, 3) == .Function {
			return http_service_queue_get(service, L, url, 3), true
		}
		return http_service_send(L, .Get, url, service.allow_private_network), true
	case "OpenURL":
		if !http_service_trusted(
			L,
		) {return vm.RaiseError(L, "OpenURL requires trusted editor permissions"), true}
		url := vm.ArgString(L, 2)
		if !strings.has_prefix(url, "https://") && !strings.has_prefix(url, "http://") {
			return vm.RaiseError(L, "OpenURL requires an HTTP(S) URL"), true
		}
		cloned := strings.clone_to_cstring(url, context.temp_allocator)
		result := sdl3.OpenURL(cloned)
		if result != true {
			return vm.RaiseError(
					L,
					fmt.tprintf("HttpService:OpenURL failed: %s", sdl3.GetError()),
				),
				true
		}
		return 0, true
	case "GetImageBytesAsync":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
		}
		headers_index := 0
		callback_index := 3
		if vm.TypeOf(L, 4) == .Function {
			callback_index = 4
			if vm.IsTable(L, 3) {
				headers_index = 3
			}
		}
		return http_service_queue_get(
				service,
				L,
				vm.ArgString(L, 2),
				callback_index,
				headers_index,
				image = true,
			),
			true

	case "GetImageBytes":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
		}

		if datatype_registry == nil {
			return vm.RaiseError(L, "HttpService:GetImageBytes is unavailable"), true
		}

		url := vm.ArgString(L, 2)

		headers_index := 0
		if vm.IsTable(L, 3) {
			headers_index = 3
		}

		content, ok := HttpService_GetImageBytes(service, url, L, headers_index)

		if !ok {
			return vm.RaiseError(L, fmt.tprintf("HttpService:GetImageBytes failed for %s", url)),
				true
		}

		datatypes.Push_Content(L, datatype_registry, content)
		return 1, true

	case "PostAsync":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
		}

		url := vm.ArgString(L, 2)
		body := vm.ArgString(L, 3)

		content_type := vm.ArgOptionalString(L, 4, "application/json")

		return http_service_send(L, .Post, url, service.allow_private_network, body, content_type),
			true

	case "CreateWebStreamClient":
		if !http_service_script_allowed(
			service,
			L,
		) {return vm.RaiseError(L, "HTTP requests are disabled"), true}
		return http_service_create_web_stream(service, L, enum_registry), true

	case "RequestAsync":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
		}
		if vm.TypeOf(L, 3) == .Function {
			return http_service_queue_request(service, L, 2, 3), true
		}

		if !vm.IsTable(L, 2) {
			return vm.RaiseError(L, "RequestAsync expects a request table"), true
		}

		vm.GetField(L, 2, "Url")

		if !vm.IsString(L, -1) {
			vm.Pop(L)

			return vm.RaiseError(L, "RequestAsync requires Url"), true
		}

		url := vm.ArgString(L, -1)
		vm.Pop(L)

		vm.GetField(L, 2, "Method")
		method_string := vm.ArgOptionalString(L, -1, "GET")
		vm.Pop(L)

		http_method, method_ok := http.method_parse(method_string)

		if !method_ok {
			return vm.RaiseError(L, fmt.tprintf("Unsupported HTTP method '%s'", method_string)),
				true
		}

		vm.GetField(L, 2, "Body")
		body := vm.ArgOptionalString(L, -1, "")
		vm.Pop(L)

		headers_index := 0

		vm.GetField(L, 2, "Headers")

		if vm.IsTable(L, -1) {
			headers_index = vm.StackTop(L)
		} else {
			vm.Pop(L)
		}

		return http_service_send(
				L,
				http_method,
				url,
				service.allow_private_network,
				body,
				"",
				headers_index,
				true,
				false,
			),
			true
	case "JSONDecode":
		value := vm.ArgString(L, 2)
		if !http_json_depth_valid(value) {
			return vm.RaiseError(
					L,
					"HttpService:JSONDecode: invalid JSON or nesting limit exceeded",
				),
				true
		}
		if !vm.CheckStack(L, JSON_MAX_DEPTH * 2 + 8) {
			return vm.RaiseError(L, "HttpService:JSONDecode: insufficient stack space"), true
		}
		decoded, decode_err := json.parse_string(
			value,
			spec = .JSON,
			parse_integers = false,
			allocator = context.allocator,
		)
		if decode_err != nil {
			return vm.RaiseError(L, "HttpService:JSONDecode: the input is not valid JSON"), true
		}
		defer json.destroy_value(decoded)
		http_push_json_value(L, decoded)
		return 1, true

	case "JSONEncode":
		if vm.IsNoneOrNil(L, 2) {
			vm.PushString(L, "null")

			return 1, true
		}

		if !vm.CheckStack(L, JSON_MAX_DEPTH * 2 + 8) {
			return vm.RaiseError(L, "HttpService:JSONEncode: insufficient stack space"), true
		}
		tree, convert_err := http_lua_to_json(L, 2, 0)

		if convert_err != "" {
			message := fmt.tprintf("HttpService:JSONEncode: %s", convert_err)
			return vm.RaiseError(L, message), true
		}
		encoded := strings.builder_make(context.temp_allocator)
		marshal_err := http_write_json(strings.to_writer(&encoded), tree)

		json.destroy_value(tree)
		if marshal_err != nil {
			return vm.RaiseError(L, fmt.tprintf("HttpService:JSONEncode failed: %v", marshal_err)),
				true
		}

		vm.PushBytes(L, encoded.buf[:])

		return 1, true

	case "GenerateGUID":
		bracketed := true
		if !vm.IsNoneOrNil(L, 2) {bracketed = vm.ArgBoolean(L, 2)}
		http_service_push_guid(L, bracketed)
		return 1, true

	case "UrlDecode":
		value := vm.ArgString(L, 2)
		decoded := make([dynamic]u8, 0, len(value))
		defer delete(decoded)
		for i := 0; i < len(value); i += 1 {
			if value[i] == '%' && i + 2 < len(value) {
				a, a_ok := http_hex_digit(value[i + 1])
				b, b_ok := http_hex_digit(value[i + 2])
				if a_ok && b_ok {
					append(&decoded, a * 16 + b)
					i += 2
					continue
				}
			}
			append(&decoded, value[i])
		}
		vm.PushString(L, string(decoded[:]))
		return 1, true

	case "UrlEncode":
		value := vm.ArgString(L, 2)

		encoded := net.percent_encode(value, context.temp_allocator)

		vm.PushString(L, encoded)

		return 1, true
	}

	return 0, false
}

http_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^HttpService)object
	for job in service.async_jobs {
		if job != nil {
			if job.worker != nil {thread.destroy(job.worker)}
			if job.main_thread != nil {
				vm.ReleaseValue(job.main_thread, job.callback_ref)
				vm.ReleaseValue(job.main_thread, job.caller_thread_ref)
			}
			http_async_job_destroy(job)
		}
	}
	delete(service.async_jobs)
	for client in service.web_streams {
		client.service = nil
		client.state = .Closed
		web_stream_cleanup(client)
	}
	delete(service.web_streams)

	classes.Object_Destroy(object)

	free(service)
}

http_service_parallel_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	switch key {
	case "HttpEnabled", "JSONEncode", "JSONDecode", "UrlEncode", "UrlDecode":
		return http_service_get(L, object, d, e, key)
	}
	return false
}

http_service_parallel_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	switch method {
	case "JSONEncode", "JSONDecode", "UrlEncode", "UrlDecode":
		return http_service_namecall(L, object, d, e, method)
	}
	return 0, false
}

Register_HttpService_Class :: proc(registry: ^classes.Registry) {
	register_web_stream_client(registry)
	classes.Register_Class(
		registry,
		&HttpService_Class,
		http_service_construct,
		http_service_destroy,
		properties = []string {
			"HttpEnabled",
			"AllowPrivateNetwork",
			"GetAsync",
			"GetImageBytes",
			"GetImageBytesAsync",
			"PostAsync",
			"RequestAsync",
			"JSONDecode",
			"JSONEncode",
			"OpenURL",
		},
		creatable = false,
		get = http_service_get,
		set = http_service_set,
		parallel_get = http_service_parallel_get,
		namecall = http_service_namecall,
		parallel_namecall = http_service_parallel_namecall,
		methods = []string {
			"CreateWebStreamClient",
			"GetAsync",
			"GetImageBytesAsync",
			"PostAsync",
			"RequestAsync",
			"JSONEncode",
			"JSONDecode",
			"GenerateGUID",
			"UrlEncode",
			"UrlDecode",
		},
	)
}
