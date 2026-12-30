package main

import engine_runtime "../src/engine/runtime"
import target "../src/engine/target"
import vm "../src/engine/vm"
import sandbox "../src/sandboxed"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strings"
import "core:sync"
import "core:thread"
import "core:time"

// DataStore calls must yield the script that made them and leave the rest of
// the game running, keep calls on one key in order, and lose nothing on close.

STORE_PATH :: "./kinemium_datastore_async_smoke"
SERVER_DELAY :: 150 * time.Millisecond

records: map[string]string
records_mutex: sync.Mutex
listener: net.TCP_Socket

serve :: proc(client: net.TCP_Socket) {
	defer net.close(client)
	request: strings.Builder
	defer strings.builder_destroy(&request)
	buffer: [4096]u8
	body_start, body_length := -1, 0
	for body_start < 0 || len(request.buf) < body_start + body_length {
		count, err := net.recv_tcp(client, buffer[:])
		if err != nil || count <= 0 {break}
		strings.write_bytes(&request, buffer[:count])
		if body_start < 0 {
			text := strings.to_string(request)
			if split := strings.index(text, "\r\n\r\n"); split >= 0 {
				body_start = split + 4
				for line in strings.split_lines(strings.to_lower(text[:split])) {
					if strings.has_prefix(line, "content-length:") {
						for c in strings.trim_space(line[len("content-length:"):]) {
							body_length = body_length * 10 + int(c - '0')
						}
					}
				}
			}
		}
	}
	text := strings.to_string(request)
	words := strings.split(text[:max(strings.index(text, "\r\n"), 0)], " ")
	if len(words) < 2 {return}
	time.sleep(SERVER_DELAY)
	status, body := "200 OK", "{}"
	sync.mutex_lock(&records_mutex)
	if strings.contains(words[1], "broken") {
		status, body = "500 Internal Server Error", "it broke"
	} else if words[0] == "GET" {
		if stored, ok := records[words[1]]; ok {body = stored} else {status = "404 Not Found"}
	} else if words[0] == "PUT" && !strings.contains(words[1], "/versions/") {
		records[strings.clone(words[1])] = strings.clone(text[body_start:])
	}
	sync.mutex_unlock(&records_mutex)
	response := fmt.aprintf(
		"HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s",
		status,
		len(body),
		body,
	)
	_, _ = net.send_tcp(client, transmute([]byte)response)
}

server :: proc() {
	for {
		client, _, err := net.accept_tcp(listener)
		if err != nil {return}
		thread.create_and_start_with_poly_data(client, serve, self_cleanup = true)
	}
}

Session :: struct {
	v:   vm.VM,
	env: engine_runtime.Environment,
}

open_session :: proc() -> ^Session {
	session := new(Session)
	session.v = vm.New()
	sandbox.init_runtime(&session.v, &session.env, nil)
	return session
}

run :: proc(session: ^Session, source: string) {
	ok, err := vm.Run(&session.v, source, "datastore_async")
	if !ok {
		fmt.eprintln(err)
		panic("datastore async script failed")
	}
}

// Runs frames until `done` is set, and returns the slowest one.
frames :: proc(session: ^Session, label: string) -> f64 {
	slowest: f64
	started := time.tick_now()
	count := 0
	for {
		frame := time.tick_now()
		engine_runtime.Environment_Update_Step(&session.env, &session.v, 1.0 / 60.0)
		slowest = max(slowest, time.duration_milliseconds(time.tick_since(frame)))
		count += 1
		finished, _ := vm.Run(&session.v, "assert(_G.done ~= nil)", "done")
		if finished {break}
		if time.tick_since(started) > 20 * time.Second {
			fmt.eprintln(label, "never finished")
			panic("datastore calls did not finish")
		}
		time.sleep(4 * time.Millisecond)
	}
	fmt.printf(
		"%s: %d frames, slowest %.1f ms, took %.0f ms\n",
		label,
		count,
		slowest,
		time.duration_milliseconds(time.tick_since(started)),
	)
	run(session, `local done = _G.done; _G.done = nil; assert(done == true, done)`)
	return slowest
}

PRELUDE :: `
local dss = game:GetService("DataStoreService")
local function test(body)
	_G.done = nil
	task.spawn(function()
		local ok, err = pcall(body)
		_G.done = ok or tostring(err)
	end)
end
local function all(count, body)
	local left, problem = count, nil
	for i = 1, count do
		task.spawn(function()
			local ok, err = pcall(body, i)
			if not ok then problem = err end
			left -= 1
		end)
	end
	while left > 0 do task.wait() end
	if problem then error(problem, 0) end
end
`

main :: proc() {
	_ = os.remove_all(STORE_PATH)
	_ = os.set_env("KINEMIUM_DATASTORE_PATH", STORE_PATH)
	defer os.remove_all(STORE_PATH)
	target.set_mode(.Server)

	listen_err: net.Network_Error
	listener, listen_err = net.listen_tcp({net.IP4_Loopback, 0})
	assert(listen_err == nil)
	endpoint, _ := net.bound_endpoint(listener)
	thread.create_and_start(server)

	session := open_session()

	// Ordering, atomic updates and errors on the local backend.
	run(
		session,
		PRELUDE +
		`
test(function()
	local store = dss:GetDataStore("Async")
	local running = true
	local ticks = 0
	task.spawn(function() while running do ticks += 1; task.wait() end end)

	store:SetAsync("a", { n = 1 }, { 7 })
	local value, info = store:GetAsync("a")
	assert(value.n == 1 and info.Version == "1" and info:GetUserIds()[1] == 7)
	assert(ticks > 1, "other scripts did not run during the calls")
	assert(select("#", store:GetAsync("nothing")) == 2 and store:GetAsync("nothing") == nil)
	local GetAsync = store.GetAsync
	assert(GetAsync(store, "a").n == 1, "called as a function value")

	all(30, function() store:IncrementAsync("count", 2) end)
	assert(store:GetAsync("count") == 60, "increments were lost: " .. store:GetAsync("count"))
	all(30, function()
		local new = store:UpdateAsync("list", function(old)
			old = old or {}
			table.insert(old, #old + 1)
			return old
		end)
		assert(type(new) == "table")
	end)
	assert(#store:GetAsync("list") == 30, "updates were lost")
	assert(store:UpdateAsync("list", function() return nil end) == nil)
	assert(#store:GetAsync("list") == 30, "a nil update must keep the value")

	-- Calls on one key answer in the order they were made.
	local order = {}
	for i = 1, 5 do
		task.spawn(function() store:SetAsync("order", i) end)
		task.spawn(function() order[i] = store:GetAsync("order") end)
	end
	while #order < 5 do task.wait() end
	for i = 1, 5 do assert(order[i] == i, "read " .. tostring(order[i]) .. " after writing " .. i) end

	local ok, err = pcall(function()
		store:UpdateAsync("a", function() error("nope") end)
	end)
	assert(not ok and tostring(err):find("nope"), "transform error: " .. tostring(err))
	ok, err = pcall(store.UpdateAsync, store, "a", function() return function() end end)
	assert(not ok and tostring(err):find("cannot store"), "value error: " .. tostring(err))
	ok, err = pcall(function() store:SetAsync("a", 0/0) end)
	assert(not ok and tostring(err):find("NaN"), tostring(err))
	assert(store:GetAsync("a").n == 1, "a failed call must change nothing")

	-- A call on the same key from inside its own transform can never finish.
	ok, err = pcall(function()
		store:UpdateAsync("a", function() return store:GetAsync("a") end)
	end)
	assert(not ok and tostring(err):find("being updated"), "nested call: " .. tostring(err))
	assert(store:UpdateAsync("a", function(old)
		old.n = store:GetAsync("count")
		return old
	end).n == 60, "another key can be read inside a transform")

	store:SetAsync("a", "v3")
	local pages = store:ListVersionsAsync("a", nil, nil, nil, 10)
	assert(#pages:GetCurrentPage() == 3, "versions " .. #pages:GetCurrentPage())
	assert(store:GetVersionAsync("a", "1").n == 1)
	store:RemoveVersionAsync("a", "1")
	assert(store:GetVersionAsync("a", "1") == nil)
	local removed, removedInfo = store:RemoveAsync("a")
	assert(removed == "v3" and removedInfo.Version == "3" and store:GetAsync("a") == nil)

	local ordered = dss:GetOrderedDataStore("AsyncOrdered")
	all(5, function(i) ordered:SetAsync("k" .. i, i * 10) end)
	local page = ordered:GetSortedAsync(false, 2, 15, 45):GetCurrentPage()
	assert(#page == 2 and page[1].value == 40 and page[2].value == 30)
	dss:RemoveDataStore("AsyncOrdered")
	assert(#ordered:GetSortedAsync(true, 10):GetCurrentPage() == 0)

	-- Cancelling a waiting script stops it, and its write still lands.
	local resumed = false
	local waiting = task.spawn(function() store:SetAsync("cancelled", 5); resumed = true end)
	task.cancel(waiting)
	assert(store:GetAsync("cancelled") == 5)
	task.wait()
	task.wait()
	assert(not resumed, "a cancelled script went on")

	-- Yielding calls inside a coroutine of the script's own.
	local inner
	task.spawn(coroutine.wrap(function() inner = store:GetAsync("count") end))
	while inner == nil do task.wait() end
	assert(inner == 60)
	running = false
end)
`,
	)
	frames(session, "local")

	// A slow web backend must not stop the game.
	run(session, fmt.tprintf("_G.base = \"http://127.0.0.1:%d/v1\"", endpoint.port))
	run(
		session,
		PRELUDE +
		`
dss:SetBackend("http", {
	baseUrl = _G.base,
	timeout = 5,
	headers = { ["X-Test"] = "yes" },
	request = function(req)
		return {
			method = req.op == "get" and "GET" or "PUT",
			url = "/" .. req.datastore .. "/" .. req.key,
			body = req.record,
		}
	end,
})
test(function()
	local store = dss:GetDataStore("Slow")
	all(8, function(i) store:SetAsync("k" .. i, i) end)
	all(8, function(i) assert(store:GetAsync("k" .. i) == i, "slow read " .. i) end)
	all(3, function() store:UpdateAsync("k1", function(old) return old + 1 end) end)
	assert(store:GetAsync("k1") == 4, "slow updates were lost")
	for _ = 1, 2 do
		local ok, err = pcall(function() store:GetAsync("broken") end)
		assert(not ok and tostring(err):find("HTTP 500"), "server error: " .. tostring(err))
	end
end)
`,
	)
	slowest := frames(session, "slow web backend")
	if slowest > f64(SERVER_DELAY) / f64(time.Millisecond) * 0.6 {
		fmt.eprintf("a frame waited %.0f ms for the web backend\n", slowest)
		panic("DataStore calls blocked the game")
	}

	// Writes that are still waiting when the runtime closes are not lost.
	run(
		session,
		PRELUDE +
		`
dss:SetBackend("rocksdb")
local store = dss:GetDataStore("Closing")
for i = 1, 200 do
	task.spawn(function() store:SetAsync("last" .. i, i) end)
end
`,
	)
	vm.Close(&session.v)
	sandbox.shutdown()

	session = open_session()
	run(
		session,
		`
local store = game:GetService("DataStoreService"):GetDataStore("Closing")
for i = 1, 200 do
	assert(store:GetAsync("last" .. i) == i, "a write was lost on close: " .. i)
end
`,
	)
	vm.Close(&session.v)
	sandbox.shutdown()
	fmt.println("DATASTORE_ASYNC_SMOKE_PASSED")
}
