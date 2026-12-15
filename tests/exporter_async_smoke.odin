


package main

import datatypes "../src/engine/datatypes"
import engine_runtime "../src/engine/runtime"
import serializer "../src/engine/serializer"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:bytes"
import "core:fmt"
import "core:os"
import "core:time"

ROOT :: "build/exporter-async-smoke"

main :: proc() {
	_ = os.remove_all(ROOT)
	assert(os.make_directory_all(ROOT + "/templates") == nil)
	defer _ = os.remove_all(ROOT)


	template: [dynamic]u8
	append(&template, 0x7f, 'E', 'L', 'F')
	append(&template, ..transmute([]u8)string(services.SINGLEPLAYER_EXPORT_MARKER))
	append(&template, ..transmute([]u8)string(services.PROJECT_ASSET_EXPORT_MARKER))
	append(&template, ..transmute([]u8)string(services.EXPORT_FORMAT_MARKER))
	resize(&template, 1_200_000)
	assert(
		os.write_entire_file(ROOT + "/templates/kinemium-client-linux-x86_64", template[:]) == nil,
	)
	os.set_env("KINEMIUM_LOCAL_TEMPLATES", "1")
	os.set_env("KINEMIUM_TEMPLATE_DIR", ROOT + "/templates")


	game := make([]u8, 48 * 1024 * 1024)
	seed: u32 = 12345
	words := [?]string {
		"Part ",
		"Model ",
		"Workspace ",
		"CFrame ",
		"Vector3 ",
		"Script ",
		"Color3 ",
		"Anchored ",
	}
	for at := 0; at < len(game); {
		seed = seed * 1664525 + 1013904223
		word := words[seed >> 29]
		at += copy(game[at:], word)
		if seed & 0xff < 8 && at + 4 < len(game) {
			game[at] = u8('0' + seed % 10)
			at += 1
		}
	}
	assert(os.write_entire_file(ROOT + "/game.kine", game) == nil)

	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	internals := vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
	)

	started := time.tick_now()
	ok, err := vm.RunWithSecurityCapabilities(
		&script_vm,
		`
local exporter = game:GetService("ExporterService")
exporter:ExportExecutable("Singleplayer", "` +
		ROOT +
		`/out", "", 0, "` +
		ROOT +
		`/game.kine", "linux", "x86_64",
	{ outputName = "AsyncGame", compression = "Best", title = "Async Game", optimized = false })
assert(exporter:IsExporting(), "the export finished before ExportExecutable returned")
`,
		internals,
		"exporter async start",
	)
	returned := time.tick_since(started)
	assert(ok, err)
	fmt.printf("ExportExecutable returned after %.0f ms\n", time.duration_milliseconds(returned))
	assert(returned < 1500 * time.Millisecond, "ExportExecutable blocked the engine")

	for {
		busy_ok, busy_err := vm.RunWithSecurityCapabilities(
			&script_vm,
			`
local exporter = game:GetService("ExporterService")
if exporter:IsExporting() then error("busy") end
assert(exporter:GetExportError() == "", exporter:GetExportError())
`,
			internals,
			"exporter async poll",
		)
		if busy_ok {break}
		assert(contains(busy_err, "busy"), busy_err)
		time.sleep(50 * time.Millisecond)
	}
	fmt.printf(
		"export finished after %.0f ms\n",
		time.duration_milliseconds(time.tick_since(started)),
	)

	exported, read_err := os.read_entire_file_from_path(ROOT + "/out/AsyncGame", context.allocator)
	assert(read_err == nil, "the export was not written")
	payload, payload_ok := services.Payload_Read_Back(exported)
	assert(payload_ok && payload.name == "Async Game")
	assert(len(payload.map_bytes) < len(game) / 4, "Best compression was not applied")
	raw, raw_err := serializer.decompress_kine(payload.map_bytes)
	assert(
		serializer.Error_Is_None(raw_err) && bytes.equal(raw, game),
		"the exported game differs",
	)
	fmt.println("EXPORTER_ASYNC_SMOKE_PASSED")
}

contains :: proc(text, part: string) -> bool {
	for index := 0; index + len(part) <= len(text); index += 1 {
		if text[index:][:len(part)] == part {return true}
	}
	return false
}
