package main

import "core:bytes"
import "core:encoding/json"
import "core:fmt"
import "core:net"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:thread"

import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"
import sandbox "../src/sandboxed"
import "core:os"

DATASTORE_HTTP_SMOKE_PATH :: "./kinemium_datastore_http_smoke"

Server_State :: struct {
	listener:   net.TCP_Socket,
	mutex:      sync.Mutex,
	records:    map[string]string,
	versions:   map[string]string,
	kv:         map[string]string,
	last_api_key: string,
}

test_server: Server_State

expect :: proc(ok: bool, message: string) {
	if !ok {panic(message)}
}

json_field_string :: proc(body, field: string) -> string {
	parsed, err := json.parse_string(body, parse_integers = false, allocator = context.temp_allocator)
	if err != nil {return ""}
	defer json.destroy_value(parsed, context.temp_allocator)
	#partial switch root in parsed {
	case json.Object:
		if node, ok := root[field]; ok {
			#partial switch value in node {
			case json.String:
				return strings.clone(string(value))
			case json.Integer:
				return strings.clone(fmt.tprintf("%d", i64(value)))
			case json.Float:
				return strings.clone(fmt.tprintf("%v", f64(value)))
			}
		}
	}
	return ""
}

send_response :: proc(client: net.TCP_Socket, status, body: string) {
	response := fmt.aprintf(
		"HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s",
		status,
		len(body),
		body,
	)
	defer delete(response)
	_, _ = net.send_tcp(client, transmute([]byte)response)
}

header_value :: proc(request_text, name: string) -> string {
	lower_name := strings.to_lower(name, context.temp_allocator)
	for line in strings.split_lines(request_text, context.temp_allocator) {
		lower_line := strings.to_lower(line, context.temp_allocator)
		if strings.has_prefix(lower_line, lower_name) && lower_line[len(lower_name)] == ':' {
			return strings.clone(strings.trim_space(line[len(lower_name) + 1:]))
		}
	}
	return ""
}

route_request :: proc(method, path, body: string) -> (string, string) {
	if strings.has_prefix(path, "/fetch/") {
		key := json_field_string(body, "key")
		defer delete(key)
		if stored, ok := test_server.kv[key]; ok {
			return "200 OK", strings.concatenate({"{\"record\":", stored, "}"})
		}
		return "404 Not Found", "{\"error\":\"missing\"}"
	}
	if strings.has_prefix(path, "/store/") {
		key := path[len("/store/"):]
		if old, ok := test_server.kv[key]; ok {delete(old)}
		test_server.kv[strings.clone(key)] = strings.clone(body)
		return "200 OK", "{}"
	}

	segments := strings.split(path, "/", context.temp_allocator)
	if len(segments) < 4 || segments[1] != "v1" {
		return "404 Not Found", "{}"
	}

	if len(segments) == 5 && segments[4] == "sorted" && method == "GET" {
		base := strings.concatenate({"/v1/", segments[2], "/", segments[3], "/"}, context.temp_allocator)
		builder := strings.builder_make()
		strings.write_string(&builder, "[")
		first := true
		for stored_path, stored_body in test_server.records {
			if !strings.has_prefix(stored_path, base) {continue}
			if strings.contains(stored_path, "/versions/") {continue}
			if !first {strings.write_string(&builder, ",")}
			first = false
			strings.write_string(&builder, stored_body)
		}
		strings.write_string(&builder, "]")
		return "200 OK", strings.to_string(builder)
	}

	if len(segments) == 5 {
		if method == "PUT" {
			if old, ok := test_server.records[path]; ok {delete(old)}
			test_server.records[strings.clone(path)] = strings.clone(body)
			version := json_field_string(body, "version")
			defer delete(version)
			if version != "" {
				version_path := strings.concatenate({path, "/versions/", version}, context.temp_allocator)
				if old_version, ok := test_server.versions[version_path]; ok {delete(old_version)}
				test_server.versions[strings.clone(version_path)] = strings.clone(body)
			}
			return "200 OK", "{}"
		}
		if method == "GET" {
			if stored, ok := test_server.records[path]; ok {
				return "200 OK", stored
			}
			return "404 Not Found", "{}"
		}
		if method == "DELETE" {
			if old, ok := test_server.records[path]; ok {
				delete(old)
				delete_key(&test_server.records, path)
			}
			return "200 OK", "{}"
		}
	}

	if len(segments) == 6 && segments[5] == "versions" && method == "GET" {
		prefix := strings.concatenate({path, "/"}, context.temp_allocator)
		builder := strings.builder_make()
		strings.write_string(&builder, "[")
		first := true
		for stored_path, stored_body in test_server.versions {
			if !strings.has_prefix(stored_path, prefix) {continue}
			if !first {strings.write_string(&builder, ",")}
			first = false
			strings.write_string(&builder, stored_body)
		}
		strings.write_string(&builder, "]")
		return "200 OK", strings.to_string(builder)
	}

	if len(segments) == 7 && segments[5] == "versions" {
		if method == "GET" {
			if stored, ok := test_server.versions[path]; ok {
				return "200 OK", stored
			}
			return "404 Not Found", "{}"
		}
		if method == "DELETE" {
			if old, ok := test_server.versions[path]; ok {
				delete(old)
				delete_key(&test_server.versions, path)
			}
			return "200 OK", "{}"
		}
	}

	if len(segments) == 3 && method == "DELETE" {
		prefix := strings.concatenate({path, "/"}, context.temp_allocator)
		for stored_path, stored_body in test_server.records {
			if strings.has_prefix(stored_path, prefix) {
				delete(stored_body)
				delete_key(&test_server.records, stored_path)
			}
		}
		for stored_path, stored_body in test_server.versions {
			if strings.has_prefix(stored_path, prefix) {
				delete(stored_body)
				delete_key(&test_server.versions, stored_path)
			}
		}
		return "200 OK", "{}"
	}

	return "404 Not Found", "{}"
}

serve_connection :: proc(client: net.TCP_Socket) -> bool {
	buf := make([dynamic]u8, 0, 8192)
	defer delete(buf)
	scratch := make([]u8, 8192)
	defer delete(scratch)
	header_end := -1
	for header_end == -1 {
		n, err := net.recv_tcp(client, scratch)
		if err != nil || n == 0 {
			send_response(client, "400 Bad Request", "")
			return true
		}
		append(&buf, ..scratch[:n])
		header_end = bytes.index(buf[:], transmute([]byte)string("\r\n\r\n"))
	}
	if strings.has_prefix(string(buf[:]), "GET /__shutdown") {return false}

	content_length := 0
	for line in strings.split_lines(string(buf[:header_end]), context.temp_allocator) {
		if strings.has_prefix(line, "Content-Length:") {
			value, _ := strconv.parse_int(strings.trim_space(line[len("Content-Length:"):]), 10)
			content_length = value
		}
	}
	for len(buf) < header_end + 4 + content_length {
		n, err := net.recv_tcp(client, scratch)
		if err != nil || n == 0 {break}
		append(&buf, ..scratch[:n])
	}

	request_text := string(buf[:])
	line_end := strings.index_byte(request_text, '\r')
	parts := strings.split(request_text[:line_end], " ", context.temp_allocator)
	if len(parts) < 2 {
		send_response(client, "400 Bad Request", "")
		return true
	}
	method := parts[0]
	path := parts[1]
	body := request_text[header_end + 4:]

	sync.mutex_lock(&test_server.mutex)
	defer sync.mutex_unlock(&test_server.mutex)
	if api_key := header_value(request_text, "X-Api-Key"); api_key != "" {
		delete(test_server.last_api_key)
		test_server.last_api_key = api_key
	}
	status, response_body := route_request(method, path, body)
	cloned_body := strings.clone(response_body)
	defer delete(cloned_body)
	send_response(client, status, cloned_body)
	return true
}

test_http_server_main :: proc(t: ^thread.Thread) {
	for {
		client, _, err := net.accept_tcp(test_server.listener)
		if err != nil {break}
		keep_running := serve_connection(client)
		net.close(client)
		if !keep_running {break}
	}
}

listen_local :: proc() -> (listener: net.TCP_Socket, port: int, ok: bool) {
	for trial in 21100 ..< 21200 {
		socket, listen_err := net.listen_tcp(net.Endpoint{address = net.IP4_Loopback, port = trial})
		if listen_err == nil {
			return socket, trial, true
		}
	}
	return {}, 0, false
}

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("datastore http smoke failed")
	}
}

main :: proc() {
	_ = os.remove_all(DATASTORE_HTTP_SMOKE_PATH)
	_ = os.set_env("KINEMIUM_DATASTORE_PATH", DATASTORE_HTTP_SMOKE_PATH)
	target.set_mode(.Server)

	listener, port, server_ok := listen_local()
	expect(server_ok, "failed to open local HTTP listener")
	test_server.listener = listener
	test_server.records = make(map[string]string)
	test_server.versions = make(map[string]string)
	test_server.kv = make(map[string]string)
	server_thread := thread.create(test_http_server_main)
	thread.start(server_thread)
	base_url := fmt.aprintf("http://127.0.0.1:%d", port)
	defer delete(base_url)

	script_vm := vm.New()
	environment: engine_runtime.Environment
	sandbox.init_runtime(&script_vm, &environment, nil)
	defer {
		vm.Close(&script_vm)
		sandbox.shutdown()
		_ = os.remove_all(DATASTORE_HTTP_SMOKE_PATH)
	}

	base_lua := strings.concatenate({"local base = \"", base_url, "\"\n"})
	defer delete(base_lua)

	run_script(
		&script_vm,
		strings.concatenate(
			{
				base_lua,
				`
local dss = game:GetService("DataStoreService")
assert(dss.Backend == "rocksdb" and dss:GetBackend() == "rocksdb")
assert(not pcall(function() dss:SetBackend("bogus") end))
assert(not pcall(function() dss:SetBackend("http") end))

dss:SetBackend("http", { baseUrl = base .. "/v1" })
assert(dss.Backend == "http" and dss:GetBackend() == "http")

local store = dss:GetDataStore("HttpSmoke")
store:SetAsync("k1", { coins = 5 })
local value, info = store:GetAsync("k1")
assert(value.coins == 5, "http default get")
assert(info.Version == "1", info.Version)
local updated = store:UpdateAsync("k1", function(old)
    old.coins = old.coins + 1
    return old
end)
assert(updated.coins == 6)
assert(store:GetAsync("missing") == nil)
local incremented = store:IncrementAsync("counter", 3)
assert(incremented == 3)
assert(store:IncrementAsync("counter", 2) == 5)
local removed = store:RemoveAsync("k1")
assert(removed.coins == 6)
assert(store:GetAsync("k1") == nil)

local ordered = dss:GetOrderedDataStore("HttpOrdered")
ordered:SetAsync("a", 10)
ordered:SetAsync("b", 5)
ordered:SetAsync("c", 20)
local pages = ordered:GetSortedAsync(true, 2)
local first = pages:GetCurrentPage()
assert(#first == 2 and first[1].key == "b" and first[2].key == "a", "http sorted first page")
pages:AdvanceToNextPageAsync()
local second = pages:GetCurrentPage()
assert(#second == 1 and second[1].key == "c", "http sorted second page")

local versioned = dss:GetDataStore("HttpVersions")
versioned:SetAsync("v", "one")
versioned:SetAsync("v", "two")
local version_pages = versioned:ListVersionsAsync("v", nil, nil, nil, 10)
local version_entries = version_pages:GetCurrentPage()
assert(#version_entries >= 2)
local found_one = false
for _, entry in version_entries do
    if entry.value == "one" then
        local old = versioned:GetVersionAsync("v", entry.keyInfo.Version)
        assert(old == "one", "http get version")
        found_one = true
    end
end
assert(found_one)

dss:RemoveDataStore("HttpSmoke")
assert(store:GetAsync("k1") == nil)
dss:RemoveDataStore("HttpOrdered")
dss:RemoveDataStore("HttpVersions")

local http_service = game:GetService("HttpService")
dss:SetBackend("http", {
    baseUrl = base,
    headers = { ["X-Api-Key"] = "secret123" },
    timeout = 5,
    retries = 1,
    write = { method = "POST", path = "/store/{key}" },
    get = {
        method = "POST",
        path = "/fetch/{key}",
        body = function(req)
            return { key = req.key }
        end,
        parse = function(resp, req)
            if resp.status == 404 then return nil end
            if resp.status ~= 200 then return nil, "fetch failed with " .. resp.status end
            local record = resp.json.record
            if type(record.value) == "string" then
                record.value = http_service:JSONDecode(record.value)
            end
            return record
        end,
    },
})
local custom = dss:GetDataStore("CustomSmoke")
custom:SetAsync("k9", { hello = "world" })
local got = custom:GetAsync("k9")
assert(got.hello == "world", "custom schematic round trip")
assert(custom:GetAsync("missing") == nil)

dss:SetBackend("http", {
    baseUrl = base .. "/v1",
    request = function(req)
        return {
            method = req.op == "get" and "GET" or "PUT",
            url = "/" .. req.datastore .. "/" .. req.scope .. "/" .. req.key,
            headers = { ["X-Api-Key"] = "secret123" },
            body = req.record or nil,
        }
    end,
})
local via_request = dss:GetDataStore("ViaRequest")
via_request:SetAsync("rk", { via = "requestfn" })
local via_got = via_request:GetAsync("rk")
assert(via_got.via == "requestfn", "global request function round trip")

dss:SetBackend("rocksdb")
assert(dss.Backend == "rocksdb")
local local_store = dss:GetDataStore("RocksAgain")
local_store:SetAsync("local", { back = true })
assert(local_store:GetAsync("local").back == true)
`,
			},
			context.temp_allocator,
		),
		"datastore_http_smoke",
	)

	sync.mutex_lock(&test_server.mutex)
	api_key := strings.clone(test_server.last_api_key)
	sync.mutex_unlock(&test_server.mutex)
	expect(api_key == "secret123", "custom schematic header should reach the server")
	delete(api_key)

	socket, dial_err := net.dial_tcp(net.Endpoint{address = net.IP4_Loopback, port = port})
	expect(dial_err == nil, "should reach the test server for shutdown")
	_, _ = net.send_tcp(socket, transmute([]byte)string("GET /__shutdown HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n"))
	net.close(socket)
	thread.join(server_thread)
	thread.destroy(server_thread)

	fmt.println("DATASTORE_HTTP_SMOKE_PASSED")
}
