package main

import engine_runtime "../src/engine/runtime"
import enums "../src/engine/enum"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:strings"

run_user_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("PluginMarketplace user-script test failed")
	}
}

run_internal_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("PluginMarketplace internal-script test failed")
	}
}

expect :: proc(ok: bool, message: string) {
	if !ok {
		panic(message)
	}
}

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)

	// Normal scripts must NOT be able to see or call GetPlugins: the method is
	// gated behind the Internals security capability.
	run_user_script(
		&script_vm,
		`
local marketplace = game:GetService("PluginMarketplace")
assert(marketplace ~= nil)
assert(marketplace.ClassName == "PluginMarketplace")

-- GetPlugins is not a valid member of a user-visible PluginMarketplace.
assert(marketplace.GetPlugins == nil)
local okCall, callErr = pcall(function()
    marketplace:GetPlugins()
end)
assert(not okCall)
assert(callErr ~= nil)

-- The gated member must stay hidden even after an internal script runs.
assert(marketplace.GetPlugins == nil)
`,
		"plugin_marketplace_user",
	)

	// Public capabilities must not grant the privileged Marketplace API.
	public_capabilities := vm.ThreadSecurityAddCapability(
		vm.ThreadSecurityAddCapability(
			vm.THREAD_SECURITY_NONE,
			i64(enums.SecurityCapability.AccessOutsideWrite),
		),
		i64(enums.SecurityCapability.Plugin),
	)
	public_access_ok, public_access_error := vm.RunWithSecurityCapabilities(
		&script_vm,
		`local marketplace = game:GetService("PluginMarketplace")
local okCall = pcall(function()
    marketplace:GetPlugins()
end)
assert(not okCall, "public security capabilities must not grant GetPlugins")`,
		public_capabilities,
		"plugin_marketplace_public_capabilities_denied",
	)
	expect(public_access_ok, "AccessOutsideWrite or Plugin capability exposed GetPlugins")
	delete(public_access_error)

	// Internal execution holds the reserved internal security-admin capability,
	// so GetPlugins is callable. We only index it here; invoking it would fetch
	// the real registry and make this test nondeterministic.
	run_internal_script(
		&script_vm,
		`
local marketplace = game:GetService("PluginMarketplace")
assert(marketplace ~= nil)
assert(marketplace.GetPlugins ~= nil)
`,
		"plugin_marketplace_internal",
	)

	run_user_script(
		&script_vm,
		`
local packages = game:GetService("Packages")
assert(packages.SetPluginEnabled == nil, "ordinary scripts must not access plugin management")
local ok = pcall(function()
    packages:SetPluginEnabled("missing", "plugin", "1.0.0", false)
end)
assert(not ok, "ordinary scripts must not call SetPluginEnabled")
`,
		"packages_plugin_management_user_denied",
	)

	run_internal_script(
		&script_vm,
		`
local packages = game:GetService("Packages")
assert(packages.SetPluginEnabled ~= nil, "internal editor scripts should access plugin management")
local changed = packages:SetPluginEnabled("missing", "plugin", "1.0.0", false)
assert(changed == false, "a missing downloaded plugin must not be changed")
`,
		"packages_plugin_management_internal",
	)

	// The gate is per-thread: GetPlugins is nil again on the user level after
	// the internal run.
	run_user_script(
		&script_vm,
		`
assert(game:GetService("PluginMarketplace").GetPlugins == nil)
`,
		"plugin_marketplace_restored",
	)

	marketplace_descriptor := services.Find_Service(&environment.services, "PluginMarketplace")
	expect(
		marketplace_descriptor != nil && marketplace_descriptor.object != nil,
		"PluginMarketplace descriptor missing",
	)

	http_descriptor := services.Find_Service(&environment.services, "HttpService")
	expect(
		http_descriptor != nil && http_descriptor.object != nil,
		"HttpService descriptor missing",
	)
	http_service := cast(^services.HttpService)http_descriptor.object
	http_service.http_enabled = false
	run_internal_script(
		&script_vm,
		`
local plugins = game:GetService("PluginMarketplace"):GetPlugins()
assert(type(plugins) == "table" and #plugins == 0)
`,
		"plugin_marketplace_offline",
	)
	marketplace := cast(^services.PluginMarketplace)marketplace_descriptor.object
	marketplace.registry_body = strings.clone(`{"plugins":[]}`)
	run_internal_script(
		&script_vm,
		`
local plugins = game:GetService("PluginMarketplace"):GetPlugins()
assert(type(plugins) == "table" and #plugins == 0)
`,
		"plugin_marketplace_cached",
	)
	delete(marketplace.registry_body)
	marketplace.registry_body = strings.clone(`{"plugins":invalid}`)
	run_internal_script(
		&script_vm,
		`
local plugins = game:GetService("PluginMarketplace"):GetPlugins()
assert(type(plugins) == "table" and #plugins == 0)
`,
		"plugin_marketplace_invalid_registry",
	)
	http_service.http_enabled = true

	empty_icon := services.PluginMarketplace_Load_Image(http_service, "my-plugin", "icon", "")
	expect(empty_icon == "", "PluginMarketplace_Load_Image must short-circuit on an empty URL")
	delete(empty_icon)

	vm.Close(&script_vm)
	engine_runtime.Environment_Destroy(&environment)

	fmt.println("PLUGIN_MARKETPLACE_SMOKE_PASSED")
}
