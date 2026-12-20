package main

import "core:fmt"
import "core:os"

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("Webview OAuth detection smoke test failed")
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	run_script(
		&script_vm,
		`
local webview = game:GetService("WebviewService")
assert(webview ~= nil)
assert(webview:IsOAuthCallback("https://id.example/callback?code=sample&state=nonce"))
assert(webview:IsOAuthCallback("https://id.example/callback?error=access_denied&state=nonce"))
assert(webview:IsOAuthCallback("https://id.example/callback#code=sample&state=nonce"))
assert(webview:IsOAuthCallback("https://id.example/callback?code=sample&state=nonce&iss=https%3A%2F%2Fissuer.example"))
assert(not webview:IsOAuthCallback("https://id.example/callback?code=sample"))
assert(not webview:IsOAuthCallback("https://id.example/callback?state=nonce"))
assert(not webview:IsOAuthCallback("https://id.example/callback?error=access_denied"))
`,
		"webview_oauth_detection",
	)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)
	fmt.println("WEBVIEW_OAUTH_DETECTION_SMOKE_PASSED")
	os.exit(0)
}
