package main

import engine_runtime "../src/engine/runtime"
import kineffi "../src/engine/bindings"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"
import "core:c/libc"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

PORT :: 39471

HARNESS_HEAD :: `<!DOCTYPE html>
<html><body><script>
(() => {
"use strict";
const memory = new WebAssembly.Memory({ initial: 64 });
const encoder = new TextEncoder();
const decoder = new TextDecoder();
const heap8 = () => new Uint8Array(memory.buffer);
const cstr = (ptr) => {
  if (!ptr) return "";
  const bytes = heap8();
  let end = ptr;
  while (end < bytes.length && bytes[end]) end++;
  return decoder.decode(bytes.subarray(ptr, end));
};
`

HARNESS_TAIL :: `
const query = new URLSearchParams(location.search);
const report = (text) => { console.log("KINE_BROWSER_RESULT " + text); document.title = "KINE_BROWSER_RESULT " + text; };
const OUT = 1 << 20, IN = 2 << 20, TEXT = 3 << 20;
const u32 = (v) => [v & 255, (v >>> 8) & 255, (v >>> 16) & 255, (v >>> 24) & 255];
const u64 = (v) => { const out = []; let n = BigInt(v); for (let i = 0; i < 8; i++) { out.push(Number(n & 255n)); n >>= 8n; } return out; };
const str = (s) => { const b = encoder.encode(s); return [...u32(b.length), ...b]; };
const krp = (kind, body) => new Uint8Array([75, 82, 80, Number(query.get("version")), kind, ...body]);
const send = (id, bytes, unreliable) => { heap8().set(bytes, OUT); return net.host_net_send(id, OUT, bytes.length, 0, unreliable ? 1 : 0); };
const take = (id) => {
  const size = net.host_net_message_size(id);
  if (!size) return null;
  const got = net.host_net_receive(id, IN, 1 << 20);
  return got > 0 ? heap8().slice(IN, IN + got) : null;
};
const id = net.host_net_connect(0);
let phase = "connect", answered = false, dcMessages = 0, probes = 0, started = performance.now();
const timer = setInterval(() => {
  if (performance.now() - started > 20000) { clearInterval(timer); report("fail timeout in " + phase); return; }
  const state = net.host_net_state(id);
  if (state === 2) { clearInterval(timer); report("fail socket closed in " + phase); return; }
  if (state !== 1) return;
  if (phase === "connect") {
    const caps = Number(query.get("caps")) >>> 0;
    send(id, krp(1, [...u32(Number(query.get("version"))), ...u32(caps), ...u64(query.get("hash")), ...str(""), ...str("BrowserClient")]), false);
    phase = "welcome";
  }
  for (let message = take(id); message; message = take(id)) {
    if (message.length < 5 || message[0] !== 75) continue;
    const kind = message[4];
    if (phase === "welcome" && kind === 3) {
      if (message[5] !== 0) { clearInterval(timer); report("fail rejected " + message[5]); return; }
      heap8().set(encoder.encode((query.get("ice") || "") + "\0"), TEXT);
      if (!net.host_net_rtc_begin(id, TEXT)) { clearInterval(timer); report("fail rtc_begin"); return; }
      const c = sockets.get(id);
      c.dc.addEventListener("message", () => { dcMessages++; });
      phase = "offer";
    } else if (kind === Number(query.get("signal")) && message[5] === 1 && !answered) {
      const length = message[6] | message[7] << 8 | message[8] << 16 | message[9] << 24;
      heap8().set(message.subarray(10, 10 + length), TEXT);
      heap8()[TEXT + length] = 0;
      answered = net.host_net_rtc_answer(id, TEXT) === 1;
      phase = "open";
    } else if (kind === 250) {
      probes++;
    }
  }
  if (phase === "offer") {
    const size = net.host_net_rtc_offer(id, 0, 0);
    if (size > 0) {
      const written = net.host_net_rtc_offer(id, TEXT, size);
      if (written === size) {
        const sdp = decoder.decode(heap8().slice(TEXT, TEXT + size));
        send(id, krp(Number(query.get("signal")), [0, ...str(sdp)]), false);
        phase = "answer";
      }
    }
  }
  if (phase === "open" && net.host_net_rtc_open(id)) {
    phase = "probe";
  }
  if (phase === "probe" && probes > 0) {
    if (dcMessages === 0) { clearInterval(timer); report("fail probe arrived over the WebSocket"); return; }
    for (let i = 0; i < 5; i++) send(id, krp(4, u32(0)), true);
    phase = "done";
    setTimeout(() => { clearInterval(timer); report("ok dc=" + dcMessages); }, 500);
  }
}, 10);
})();
</script></body></html>
`

find_browser :: proc() -> string {
	for name in ([]string{"chromium", "chromium-browser", "google-chrome-stable", "google-chrome"}) {
		if libc.system(fmt.ctprintf("command -v %s >/dev/null 2>&1", name)) == 0 {return name}
	}
	return ""
}

start_browser :: proc(
	browser, profile, url: string,
	log_file: ^os.File,
	extra_flag: string,
) -> (
	os.Process,
	os.Error,
) {
	return os.process_start(
		{
			command = {
				browser,
				"--headless=new",
				extra_flag,
				"--ignore-certificate-errors",
				"--allow-file-access-from-files",
				"--disable-gpu",
				"--no-first-run",
				"--no-default-browser-check",
				"--enable-logging=stderr",
				"--v=0",
				fmt.tprintf("--user-data-dir=%s", profile),
				url,
			},
			stdout = log_file,
			stderr = log_file,
		},
	)
}

build_harness :: proc(app_js: string) -> (string, bool) {
	start := strings.index(app_js, "const sockets = new Map();")
	if start < 0 {return "", false}
	net_start := strings.index(app_js[start:], "const net = {")
	if net_start < 0 {return "", false}
	end := strings.index(app_js[start + net_start:], "\n  };")
	if end < 0 {return "", false}
	block := app_js[start:start + net_start + end + len("\n  };")]
	return strings.concatenate({HARNESS_HEAD, block, HARNESS_TAIL}), true
}

main :: proc() {
	browser := find_browser()
	if browser == "" {
		fmt.println("SKIP browser WebRTC: no Chromium found")
		fmt.println("REPLICATION_BROWSER_WEBRTC_SMOKE_PASSED")
		return
	}
	if !kineffi.Kine_Rtc_Available() {
		// Optional at run time: without it browser clients stay on the WebSocket.
		fmt.println("SKIP browser WebRTC: this build or computer has no libdatachannel")
		fmt.println("REPLICATION_BROWSER_WEBRTC_SMOKE_PASSED")
		return
	}
	directory := os.get_env("KINE_TEST_BIN", context.temp_allocator)
	if directory == "" {directory = "/tmp"}
	certificate := fmt.tprintf("%s/kine_browser_cert.pem", directory)
	key := fmt.tprintf("%s/kine_browser_key.pem", directory)
	if libc.system(
		   fmt.ctprintf(
			   "openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -keyout %s -out %s >/dev/null 2>&1",
			   key,
			   certificate,
		   ),
	   ) !=
	   0 {
		fmt.println("SKIP browser WebRTC: the openssl command is unavailable")
		fmt.println("REPLICATION_BROWSER_WEBRTC_SMOKE_PASSED")
		return
	}
	app_js, read_err := os.read_entire_file("web/app.js", context.allocator)
	assert(read_err == nil, "run this test from the repository root")
	harness, ok := build_harness(string(app_js))
	assert(ok, "could not find the networking block in web/app.js")
	page := fmt.tprintf("%s/kine_browser_harness.html", directory)
	assert(os.write_entire_file(page, transmute([]u8)harness) == nil)

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, nil, target.Mode.Server)
	service := cast(^services.ReplicatorService)services.Ensure_Service(&environment.services, "ReplicatorService")
	setup := strings.concatenate(
		{
			`game:GetService("CharacterService").CharacterAutoLoads = false
assert(game:GetService("ReplicatorService"):StartServer("127.0.0.1", 39471, { tlsCertificate = "`,
			certificate,
			`", tlsPrivateKey = "`,
			key,
			`" }))`,
		},
		context.temp_allocator,
	)
	run_ok, run_err := vm.Run(&script_vm, setup, "browser_server")
	assert(run_ok, run_err)

	url := fmt.tprintf(
		"file://%s?address=wss://127.0.0.1:%d&version=%d&caps=%d&hash=%d&signal=%d",
		page,
		PORT,
		services.Replication_Protocol_Version,
		services.Replication_Capability_Webrtc | services.Replication_Capability_Disconnect_Reason,
		services.replication_schema_hash(service),
		services.Replication_Kind_Webrtc_Signal,
	)
	log_path := fmt.tprintf("%s/kine_browser.log", directory)
	profile := fmt.tprintf("%s/kine_browser_profile", directory)
	log_file, log_err := os.create(log_path)
	assert(log_err == nil)
	child, start_err := start_browser(browser, profile, url, log_file, "--headless=new")
	assert(start_err == nil, "could not start Chromium")
	// Ubuntu 24.04 blocks Chromium's sandbox for builds that have no AppArmor profile,
	// like the one on GitHub's runners. The page is our own local file.
	if state, wait_err := os.process_wait(child, 3 * time.Second); wait_err == nil && state.exited {
		output, _ := os.read_entire_file(log_path, context.temp_allocator)
		assert(strings.contains(string(output), "No usable sandbox"), string(output))
		child, start_err = start_browser(browser, profile, url, log_file, "--no-sandbox")
		assert(start_err == nil, "could not start Chromium without its sandbox")
	}

	started := time.tick_now()
	result := ""
	probe_sent := false
	received_at_probe: u64
	for result == "" {
		services.Replication_Step(service, script_vm.L, 1.0 / 60.0)
		if len(service.peers) == 1 && service.peers[0].peer != nil {
			status, measured := services.transport_peer_status(service.peers[0].peer)
			if measured && status.webrtc && !probe_sent {
				probe := [?]u8{'K', 'R', 'P', u8(services.Replication_Protocol_Version), 250, 1, 2, 3}
				if services.transport_peer_send(service.peers[0].peer, services.Replication_Transport_Channel_Unreliable, probe[:], false) {
					probe_sent = true
					received_at_probe = service.packets_received
				}
			}
		}
		if text, err := os.read_entire_file(log_path, context.temp_allocator); err == nil {
			if at := strings.index(string(text), "KINE_BROWSER_RESULT "); at >= 0 {
				line := string(text[at + len("KINE_BROWSER_RESULT "):])
				if newline := strings.index_any(line, "\"\n"); newline >= 0 {result = strings.clone(line[:newline])}
			}
		}
		if time.tick_since(started) > 40 * time.Second {
			_ = os.process_kill(child)
			output, _ := os.read_entire_file(log_path, context.temp_allocator)
			fmt.eprintln(string(output))
			panic("the browser never reported a result")
		}
		time.sleep(5 * time.Millisecond)
	}
	for _ in 0 ..< 20 {
		services.Replication_Step(service, script_vm.L, 1.0 / 60.0)
		time.sleep(5 * time.Millisecond)
	}
	_ = os.process_kill(child)
	_, _ = os.process_wait(child)
	os.close(log_file)
	fmt.println("browser reported:", result)
	assert(strings.has_prefix(result, "ok"), result)
	assert(probe_sent, "the server never saw the browser's data channel open")
	assert(service.packets_received > received_at_probe, "the server ignored the browser's data channel")
	assert(service.malformed_packets == 0)
	_, _ = vm.Run(&script_vm, `game:GetService("ReplicatorService"):Stop()`, "browser_stop")
	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	os.remove(certificate)
	os.remove(key)
	os.remove(page)
	os.remove(log_path)
	libc.system(fmt.ctprintf("rm -rf %s", profile))
	fmt.println("REPLICATION_BROWSER_WEBRTC_SMOKE_PASSED")
}
