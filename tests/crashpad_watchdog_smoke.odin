


package main

import "base:intrinsics"
import "core:bytes"
import "core:compress/deflate"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"

import crash "../src/engine/crash"

CRASH_CHILD_FLAG :: "--crash-child"
NO_SCRUB_FLAG :: "--no-scrub"
CANARY_ENV :: "KINEMIUM_SMOKE_CANARY"
SMOKE_GPU :: "Smoke Test GPU 9000"
UPLOAD_TIMEOUT :: 30 * time.Second

failures := 0

check :: proc(ok: bool, message: string, args: ..any) {
	if !ok {
		failures += 1
		fmt.eprint("FAIL: ")
		fmt.eprintfln(message, ..args)
	}
}

check_dsn_conversion :: proc() {
	Case :: struct {
		dsn, want: string,
		ok:        bool,
	}
	cases := [?]Case {
		{
			"https://abc123@o42.ingest.sentry.io/4507",
			"https://o42.ingest.sentry.io/api/4507/minidump/?sentry_key=abc123",
			true,
		},
		{
			"https://abc:secret@sentry.example.com:9000/prefix/path/7/",
			"https://sentry.example.com:9000/prefix/path/api/7/minidump/?sentry_key=abc",
			true,
		},
		{
			"  http://k@127.0.0.1:1234/1  ",
			"http://127.0.0.1:1234/api/1/minidump/?sentry_key=k",
			true,
		},
		{"", "", false},
		{"https://o42.ingest.sentry.io/4507", "", false},
		{"https://abc@o42.ingest.sentry.io/", "", false},
		{"https://abc@o42.ingest.sentry.io/not-a-number", "", false},
		{"ftp://abc@host/1", "", false},
	}
	for test in cases {
		got, ok := crash.sentry_minidump_url(test.dsn, context.temp_allocator)
		check(
			ok == test.ok && got == test.want,
			"sentry_minidump_url(%q) = %q, %v; want %q, %v",
			test.dsn,
			got,
			ok,
			test.want,
			test.ok,
		)
	}
}


run_crash_child :: proc() -> int {
	scrub := !(len(os.args) > 2 && os.args[2] == NO_SCRUB_FLAG)
	canary_before, _ := os.lookup_env(CANARY_ENV, context.allocator)
	if scrub {crash.scrub_process_strings()}

	canary_after, found := os.lookup_env(CANARY_ENV, context.allocator)
	if !found || canary_after != canary_before || canary_after == "" {
		fmt.eprintln("crash child: environment unreadable after scrub")
		return 5
	}
	if len(os.args) < 3 || !strings.has_prefix(os.args[len(os.args) - 1], "--smoke-arg-") {
		fmt.eprintln("crash child: arguments unreadable after scrub")
		return 6
	}
	if !crash.install(
		crash.Install_Options {
			release = "kinemium@crashpad-smoke",
			environment = "test",
			tags = {{"build_target", "smoke"}},
		},
	) {
		fmt.eprintln("crash child: crash.install failed")
		return 3
	}
	crash.set_gpu(SMOKE_GPU, "SmokeVendor", "Vulkan")
	intrinsics.volatile_store((^int)(uintptr(0)), 1)
	return 4
}

Upload :: struct {
	mutex:        sync.Mutex,
	done:         bool,
	request_line: string,
	headers:      string,
	body:         []byte,
}

dechunk :: proc(data: []byte) -> (out: [dynamic]byte, ok: bool) {
	rest := data
	for {
		line_end := bytes.index(rest, {'\r', '\n'})
		if line_end < 0 {return out, false}
		size_text := rest[:line_end]
		if semi := bytes.index_byte(size_text, ';'); semi >= 0 {size_text = size_text[:semi]}
		size := 0
		for c in size_text {
			switch c {
			case '0' ..= '9':
				size = size * 16 + int(c - '0')
			case 'a' ..= 'f':
				size = size * 16 + int(c - 'a' + 10)
			case 'A' ..= 'F':
				size = size * 16 + int(c - 'A' + 10)
			case:
				return out, false
			}
		}
		rest = rest[line_end + 2:]
		if size == 0 {return out, true}
		if len(rest) < size + 2 {return out, false}
		append(&out, ..rest[:size])
		rest = rest[size + 2:]
	}
}

header_value :: proc(headers, name: string) -> string {
	remaining := headers
	for line in strings.split_lines_iterator(&remaining) {
		colon := strings.index_byte(line, ':')
		if colon > 0 && strings.equal_fold(strings.trim_space(line[:colon]), name) {
			return strings.trim_space(line[colon + 1:])
		}
	}
	return ""
}

serve_one_upload :: proc(listener: net.TCP_Socket, upload: ^Upload) {
	client, _, accept_err := net.accept_tcp(listener)
	if accept_err != nil {return}
	defer net.close(client)

	data: [dynamic]byte
	buf: [64 * 1024]byte
	header_end := -1
	headers := ""
	sent_continue := false
	for {
		n, err := net.recv_tcp(client, buf[:])
		if err != nil || n == 0 {break}
		append(&data, ..buf[:n])
		if header_end < 0 {
			header_end = bytes.index(data[:], {'\r', '\n', '\r', '\n'})
			if header_end < 0 {continue}
			headers = strings.clone(string(data[:header_end]))
			if !sent_continue &&
			   strings.equal_fold(header_value(headers, "Expect"), "100-continue") {
				net.send_tcp(client, transmute([]byte)string("HTTP/1.1 100 Continue\r\n\r\n"))
				sent_continue = true
			}
		}
		body := data[header_end + 4:]
		if length := header_value(headers, "Content-Length"); length != "" {
			want := 0
			for c in length {want = want * 10 + int(c - '0')}
			if len(body) >= want {break}
		} else if bytes.has_suffix(body, {'0', '\r', '\n', '\r', '\n'}) {
			break
		}
	}
	if header_end < 0 {return}

	body := data[header_end + 4:]
	if strings.contains(strings.to_lower(header_value(headers, "Transfer-Encoding")), "chunked") {
		plain, ok := dechunk(body)
		if !ok {return}
		body = plain[:]
	}
	if strings.contains(strings.to_lower(header_value(headers, "Content-Encoding")), "gzip") {
		inflated: [dynamic]byte
		if deflate.decompress_gzip(&inflated, body) != nil {return}
		body = inflated[:]
	}

	reply := "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: 32\r\nConnection: close\r\n\r\n0123456789abcdef0123456789abcdef"
	net.send_tcp(client, transmute([]byte)reply)

	first_line := headers
	if line_end := strings.index(headers, "\r\n"); line_end >= 0 {first_line = headers[:line_end]}
	sync.mutex_lock(&upload.mutex)
	upload.request_line = strings.clone(first_line)
	upload.headers = headers
	upload.body = body
	upload.done = true
	sync.mutex_unlock(&upload.mutex)
}

count_files :: proc(dir, suffix: string) -> int {
	handle, err := os.open(dir)
	if err != nil {return 0}
	defer os.close(handle)
	entries, read_err := os.read_dir(handle, -1, context.temp_allocator)
	if read_err != nil {return 0}
	count := 0
	for entry in entries {
		if strings.has_suffix(entry.name, suffix) {count += 1}
	}
	return count
}

run_end_to_end :: proc(scrub: bool) {
	listener, listen_err := net.listen_tcp(net.Endpoint{address = net.IP4_Loopback, port = 0})
	if listen_err != nil {
		check(false, "could not open the fake Sentry listener: %v", listen_err)
		return
	}
	endpoint, _ := net.bound_endpoint(listener)

	upload: Upload
	server := thread.create_and_start_with_poly_data2(listener, &upload, serve_one_upload)
	_ = server

	exe, exe_err := os.get_executable_path(context.allocator)
	check(exe_err == nil, "get_executable_path failed: %v", exe_err)
	temp_dir, _ := os.temp_directory(context.allocator)
	database := fmt.aprintf("%s/kinemium-crashpad-smoke-%d", temp_dir, os.get_pid())
	defer os.remove_all(database)

	environment, _ := os.environ(context.allocator)
	env := make([dynamic]string)
	for value in environment {
		if strings.has_prefix(value, crash.SENTRY_DSN_ENV + "=") ||
		   strings.has_prefix(value, crash.DATABASE_ENV + "=") ||
		   strings.has_prefix(value, crash.DISABLE_ENV + "=") {continue}
		append(&env, value)
	}
	append(&env, fmt.aprintf("%s=%s", crash.DATABASE_ENV, database))
	append(
		&env,
		fmt.aprintf("%s=http://smokekey@127.0.0.1:%d/42", crash.SENTRY_DSN_ENV, endpoint.port),
	)

	env_canary := fmt.aprintf("envcanary%dx%d", os.get_pid(), time.tick_now()._nsec)
	arg_canary := fmt.aprintf("--smoke-arg-argcanary%dx%d", os.get_pid(), time.tick_now()._nsec)
	append(&env, fmt.aprintf("%s=%s", CANARY_ENV, env_canary))
	child_command := [?]string{exe, CRASH_CHILD_FLAG, "" if scrub else NO_SCRUB_FLAG, arg_canary}

	child, start_err := os.process_start(
		os.Process_Desc {
			command = child_command[:],
			env = env[:],
			stdout = os.stdout,
			stderr = os.stderr,
		},
	)
	if start_err != nil {
		check(false, "could not start the crashing child: %v", start_err)
		return
	}
	state, wait_err := os.process_wait(child, 20 * time.Second)
	check(wait_err == nil && state.exited, "crashing child did not exit: %v", wait_err)
	check(
		state.exit_code != 0 && state.exit_code != 3,
		"child should have crashed, exit code %d",
		state.exit_code,
	)

	deadline := time.tick_now()
	for time.tick_since(deadline) < UPLOAD_TIMEOUT {
		sync.mutex_lock(&upload.mutex)
		done := upload.done
		sync.mutex_unlock(&upload.mutex)
		if done {break}
		time.sleep(100 * time.Millisecond)
	}

	sync.mutex_lock(&upload.mutex)
	defer sync.mutex_unlock(&upload.mutex)
	if !upload.done {
		pending := count_files(fmt.tprintf("%s/pending", database), ".dmp")
		check(
			false,
			"no upload reached the fake Sentry endpoint within %v (%d pending dumps)",
			UPLOAD_TIMEOUT,
			pending,
		)
		return
	}

	check(
		strings.has_prefix(upload.request_line, "POST /api/42/minidump/?sentry_key=smokekey") &&
		strings.has_suffix(upload.request_line, " HTTP/1.1"),
		"unexpected request line %q",
		upload.request_line,
	)
	check(
		strings.has_prefix(header_value(upload.headers, "Content-Type"), "multipart/form-data"),
		"upload is not multipart: %q",
		header_value(upload.headers, "Content-Type"),
	)
	body := string(upload.body)
	check(strings.contains(body, `name="upload_file_minidump"`), "upload has no minidump part")
	check(strings.contains(body, "MDMP"), "minidump part does not contain a minidump")
	check(
		strings.contains(body, `name="sentry[release]"`) &&
		strings.contains(body, "kinemium@crashpad-smoke"),
		"release annotation missing",
	)
	check(strings.contains(body, `name="sentry[environment]"`), "environment annotation missing")
	check(strings.contains(body, `name="sentry[tags][build_target]"`), "tag annotation missing")


	hardware := crash.system_info(context.temp_allocator)
	check(
		hardware.cpu != "" && hardware.ram_bytes > 0,
		"system_info returned nothing: %v",
		hardware,
	)
	check(
		strings.contains(body, `name="sentry[tags][cpu]"`) && strings.contains(body, hardware.cpu),
		"cpu tag missing",
	)
	check(
		strings.contains(body, `name="sentry[contexts][device][cpu_description]"`),
		"cpu context missing",
	)
	check(
		strings.contains(body, `name="sentry[tags][ram]"`) &&
		strings.contains(body, crash.format_ram(hardware.ram_bytes, context.temp_allocator)),
		"ram tag missing",
	)
	check(
		strings.contains(body, `name="sentry[tags][gpu]"`) && strings.contains(body, SMOKE_GPU),
		"runtime gpu annotation missing",
	)
	check(
		strings.contains(body, `name="sentry[contexts][gpu][vendor_name]"`),
		"gpu context missing",
	)


	leaked_env := strings.contains(body, env_canary)
	leaked_arg := strings.contains(body, arg_canary)
	if scrub {
		check(!leaked_env, "environment variable leaked into the crash report")
		check(!leaked_arg, "command-line argument leaked into the crash report")
	} else {
		check(
			leaked_env && leaked_arg,
			"control run: canaries not found (env=%v arg=%v); the leak check is not effective",
			leaked_env,
			leaked_arg,
		)
	}
}

main :: proc() {
	if crash.is_watchdog_invocation(os.args) {
		os.exit(crash.run_watchdog(os.args))
	}
	if len(os.args) > 1 && os.args[1] == CRASH_CHILD_FLAG {
		os.exit(run_crash_child())
	}

	check_dsn_conversion()
	when crash.SUPPORTED {
		when ODIN_OS == .Linux || ODIN_OS == .Darwin {
			run_end_to_end(scrub = false)
		}
		run_end_to_end(scrub = true)
	} else {
		fmt.println(
			"crashpad_watchdog_smoke: Crashpad unsupported on this target; end-to-end check skipped",
		)
	}

	if failures > 0 {
		fmt.eprintfln("crashpad_watchdog_smoke: %d failure(s)", failures)
		os.exit(1)
	}
	fmt.println("crashpad_watchdog_smoke: OK")
	os.exit(0)
}
