#+build !js

package services

import "core:bytes"
import "core:fmt"
import "core:io"
import "core:slice"
import "core:math"
import "core:net"
import "core:strings"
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

HttpService :: struct {
	using service:         Service,
	http_enabled:          bool,
	script_http_enabled:   bool,
	allow_private_network: bool,
	web_streams:           [dynamic]^WebStreamClient,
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

		if key_ok && value_ok {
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
		if len(authority) > len(host) && authority[len(host)] == ':' &&
		   strings.equal_fold(authority[:len(host)], host) {
			port := authority[len(host)+1:]
			if port == "" {return false}
			for digit in port {
				if digit < '0' || digit > '9' {return false}
			}
			return true
		}
	}
	return false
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
		if !http_service_trusted(L) ||
		   !http_service_script_allowed(
				   service,
				   L,
			   ) {return vm.RaiseError(L, "WebSocket access requires trusted editor permissions"), true}
		return http_service_create_web_stream(service, L, enum_registry), true

	case "RequestAsync":
		if !http_service_script_allowed(service, L) {
			return vm.RaiseError(L, "HTTP requests are disabled"), true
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
			return vm.RaiseError(L, "HttpService:JSONDecode: invalid JSON or nesting limit exceeded"), true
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
