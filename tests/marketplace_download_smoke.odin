package main

// Marketplace packages download without an account, while private packages stay
// private and the account's token only goes to the server it belongs to.

import "core:crypto/hash"
import "core:encoding/hex"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"

import kineffi "../src/engine/bindings"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"

Request :: struct {
	method, path, authorization, body: string,
}

Server :: struct {
	listener: net.TCP_Socket,
	mutex:    sync.Mutex,
	requests: [dynamic]Request,
	archive:  string,
	digest:   string,
}

server: Server
other_server: Server

expect :: proc(ok: bool, message: string) {
	if !ok {panic(message)}
}

read_request :: proc(socket: net.TCP_Socket) -> (request: Request, ok: bool) {
	received: [dynamic]u8
	defer delete(received)
	scratch: [4096]u8
	header_end := -1
	for header_end < 0 {
		count, err := net.recv_tcp(socket, scratch[:])
		if err != nil || count == 0 {return {}, false}
		append(&received, ..scratch[:count])
		header_end = strings.index(string(received[:]), "\r\n\r\n")
	}

	length := 0
	lines := strings.split(string(received[:header_end]), "\r\n", context.temp_allocator)
	for line in lines[1:] {
		colon := strings.index_byte(line, ':')
		if colon < 0 {continue}
		value := strings.trim_space(line[colon + 1:])
		if strings.equal_fold(line[:colon], "content-length") {
			length, _ = strconv.parse_int(value, 10)
		} else if strings.equal_fold(line[:colon], "authorization") {
			request.authorization = strings.clone(value)
		}
	}
	for len(received) < header_end + 4 + length {
		count, err := net.recv_tcp(socket, scratch[:])
		if err != nil || count == 0 {return {}, false}
		append(&received, ..scratch[:count])
	}

	parts := strings.split(lines[0], " ", context.temp_allocator)
	if len(parts) < 2 {return {}, false}
	request.method = strings.clone(parts[0])
	request.path = strings.clone(parts[1])
	request.body = strings.clone(string(received[header_end + 4:]))
	return request, true
}

// Follows the access rules of the marketplace server: a request without a token
// is a guest, a token it does not know is refused, and a guest gets "not found"
// for a private package.
respond :: proc(state: ^Server, socket: net.TCP_Socket, request: Request) {
	status := "200 OK"
	content_type := "application/json"
	body := ""

	signed_in := request.authorization == "Bearer good-token"
	private := strings.contains(request.path, "/private/")
	version_path := strings.contains(request.path, "/versions/1.0.0")

	switch {
	case request.authorization != "" && !signed_in:
		status = "401 Unauthorized"
		body = `{"errcode":"KINEMIUM_UNAUTHORIZED","error":"Invalid or revoked API token."}`
	case private && !signed_in:
		status = "404 Not Found"
		body = `{"errcode":"KINEMIUM_NOT_FOUND","error":"Package not found."}`
	case version_path && strings.has_suffix(request.path, "/download"):
		content_type = "application/zip"
		body = state.archive
	case version_path:
		digest := state.digest
		if strings.contains(request.path, "/corrupt/") {
			digest = "0000000000000000000000000000000000000000000000000000000000000000"
		}
		// The manifest holds an unrelated hash that must not be used.
		body = fmt.tprintf(
			`{{"package":{{"tags":["ui"]}},"version":{{"version":"1.0.0","manifest":{{"sha256":"%s"}},"digest":"%s"}}}}`,
			"1111111111111111111111111111111111111111111111111111111111111111",
			digest,
		)
	case request.path == "/_kinemium/v1/packages/resolve":
		body = `{"packages":[{"namespace":"smoke","name":"kv","version":"1.0.0","dependencies":[]}]}`
	case:
		status = "404 Not Found"
		body = `{"errcode":"KINEMIUM_NOT_FOUND","error":"Unknown route."}`
	}

	header := fmt.tprintf(
		"HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n",
		status,
		content_type,
		len(body),
	)
	net.send_tcp(socket, transmute([]u8)header)
	net.send_tcp(socket, transmute([]u8)body)
}

serve :: proc(data: rawptr) {
	state := cast(^Server)data
	for {
		client, _, err := net.accept_tcp(state.listener)
		if err != nil {return}
		if request, ok := read_request(client); ok {
			sync.mutex_lock(&state.mutex)
			append(&state.requests, request)
			sync.mutex_unlock(&state.mutex)
			respond(state, client, request)
		}
		net.close(client)
	}
}

start_server :: proc(state: ^Server, first_port: int) -> string {
	for port in first_port ..< first_port + 100 {
		listener, err := net.listen_tcp({address = net.IP4_Loopback, port = port})
		if err != nil {continue}
		state.listener = listener
		_ = thread.create_and_start_with_data(state, serve)
		return fmt.aprintf("http://127.0.0.1:%d", port)
	}
	panic("could not open a local listener")
}

take_requests :: proc(state: ^Server) -> []Request {
	sync.mutex_lock(&state.mutex)
	defer sync.mutex_unlock(&state.mutex)
	taken := make([]Request, len(state.requests))
	copy(taken, state.requests[:])
	clear(&state.requests)
	return taken
}

count_authorization :: proc(requests: []Request, value: string) -> int {
	count := 0
	for request in requests {
		if request.authorization == value {count += 1}
	}
	return count
}

environment: engine_runtime.Environment
script_vm: vm.VM

run :: proc(source: string) {
	ok, err := vm.RunInternal(&script_vm, source, "marketplace_download_smoke")
	expect(ok, err)
}

// Downloads through the call the editor uses and checks the callback's answer.
download :: proc(name: string, want_success: bool, want_message: string) {
	run(
		fmt.tprintf(
			`DownloadResult = nil
game:GetService("Packages"):DownloadPackageAsync(Namespace, "%s", "1.0.0", function(success, message)
	DownloadResult = {{ success = success, message = message }}
end)`,
			name,
		),
	)
	for _ in 0 ..< 500 {
		engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
		time.sleep(10 * time.Millisecond)
		run(`DownloadDone = DownloadResult ~= nil`)
		done, _ := vm.RunInternal(&script_vm, `assert(DownloadDone)`, "marketplace_download_done")
		if done {break}
	}
	run(
		fmt.tprintf(
			`assert(DownloadResult, "%s: the download never finished")
assert(DownloadResult.success == %v and string.find(DownloadResult.message, "%s", 1, true),
	"%s: " .. tostring(DownloadResult.success) .. " " .. tostring(DownloadResult.message))`,
			name,
			want_success,
			want_message,
			name,
		),
	)
}

make_archive :: proc(directory: string) -> string {
	path, _ := os.join_path({directory, "package.zip"}, context.allocator)
	handle, created := kineffi.Zip_Create(path)
	expect(created, "could not create the package archive")
	contents := "hello"
	expect(kineffi.Zip_Add_Data(handle, "readme.txt", transmute([]u8)contents), "could not fill the archive")
	expect(kineffi.Zip_Close(handle), "could not finish the archive")
	bytes, err := os.read_entire_file(path, context.allocator)
	expect(err == nil, "could not read the archive back")
	return string(bytes)
}

main :: proc() {
	target.set_mode(.Editor)
	services.Matrix_Session_Persistence = false

	data_dir, temp_err := os.make_directory_temp("", "kinemium-marketplace-*", context.allocator)
	expect(temp_err == nil, "could not create a data directory")
	_ = os.set_env("XDG_DATA_HOME", data_dir)

	server.archive = make_archive(data_dir)
	digest := hash.hash_string(.SHA256, server.archive)
	server.digest = string(hex.encode(digest))
	other_server.archive = server.archive
	other_server.digest = server.digest
	base := start_server(&server, 22300)
	other_base := start_server(&other_server, 22400)

	script_vm = vm.New()
	engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)

	run(
		fmt.tprintf(
			`Base, OtherBase, Namespace = "%s", "%s", "smoke-%d"
game:GetService("MatrixService"):SetSession(nil)
game:GetService("Packages").MarketplaceServer = Base`,
			base,
			other_base,
			time.to_unix_nanoseconds(time.now()),
		),
	)

	// Signed out.
	download("kv", true, "installed")
	run(
		`local found = false
for _, entry in ipairs(game:GetService("Packages"):ListDownloadedPackages()) do
	found = found or (entry.namespace == Namespace and entry.name == "kv")
end
assert(found, "the downloaded package is not installed")
local ok, message = game:GetService("Packages"):DownloadPackage(Namespace, "kv", "1.0.0")
assert(ok, "the synchronous download failed: " .. tostring(message))`,
	)
	download("private", false, "Package not found.")
	download("corrupt", false, "sha256 verification")
	run(
		`local Packages = game:GetService("Packages")
local ok, version = Packages:GetPackageVersion(nil, Namespace, "kv", "1.0.0")
assert(ok and version.version.version == "1.0.0", "version lookup failed: " .. tostring(version))
local resolvedOk, resolved = Packages:ResolvePackages(nil, {{ namespace = "smoke", name = "kv", constraint = "^1.0.0" }})
assert(resolvedOk and #resolved.packages == 1, "dependency lookup failed: " .. tostring(resolved))
local acquired, message = Packages:AcquirePackage(Namespace, "kv")
assert(not acquired and message == "Not logged in.", "acquiring must still need an account")`,
	)
	requests := take_requests(&server)
	expect(
		count_authorization(requests, "") == len(requests),
		"a signed-out request carried an Authorization header",
	)
	resolve_sent := false
	for request in requests {
		if request.path == "/_kinemium/v1/packages/resolve" {
			resolve_sent = strings.contains(request.body, `"constraint":"^1.0.0"`)
		}
	}
	expect(resolve_sent, "the dependency lookup did not send its requirements")

	// Signed in: the token is used, so the owner's private package downloads.
	run(`game:GetService("KinemiumService"):UseApiToken(Base .. "/", "good-token")`)
	download("private", true, "installed")
	expect(
		count_authorization(take_requests(&server), "Bearer good-token") > 0,
		"the signed-in download did not send the token",
	)

	// A sign-in the server no longer accepts does not block public packages.
	run(`game:GetService("KinemiumService"):UseApiToken(Base, "expired-token")`)
	download("kv", true, "installed")
	download("private", false, "Invalid or revoked API token.")
	_ = take_requests(&server)

	// An account on one server is never shown to another marketplace server.
	run(
		`game:GetService("KinemiumService"):UseApiToken(Base, "good-token")
game:GetService("Packages").MarketplaceServer = OtherBase`,
	)
	download("kv", true, "installed")
	expect(len(take_requests(&server)) == 0, "the download went to the account's server")
	other_requests := take_requests(&other_server)
	expect(
		len(other_requests) > 0 && count_authorization(other_requests, "") == len(other_requests),
		"the token was sent to another server",
	)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	_ = os.remove_all(data_dir)
	fmt.println("MARKETPLACE_DOWNLOAD_SMOKE_PASSED")
	os.exit(0)
}
