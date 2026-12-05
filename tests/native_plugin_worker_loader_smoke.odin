#+build linux
package main

import "core:fmt"
import "core:os"
import time "core:time"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"

expect :: proc(ok: bool, message: string) {
    if !ok {panic(message)}
}

main :: proc() {
    expect(len(os.args) > 1, "usage: native_plugin_worker_loader_smoke <extensions-root>")
    root := os.args[1]

    script_vm := vm.New()
    environment: engine_runtime.Environment
    engine_runtime.Environment_Init(&environment, &script_vm, nil, .Server)
    defer {
        engine_runtime.Environment_Destroy(&environment)
        vm.Close(&script_vm)
    }

    loaded, load_error := services.NativePluginLoader_Load_From_Directory(
        &environment.services,
        root,
    )
    expect(loaded, fmt.aprintf("isolated worker failed to load: %s", load_error))
    if load_error != "" {delete(load_error)}

    loader_object := services.Ensure_Service(&environment.services, "NativePluginLoader")
    expect(loader_object != nil, "NativePluginLoader service is missing")
    loader := cast(^services.NativePluginLoader)loader_object
    expect(len(loader.plugins) == 1, "expected exactly one isolated worker")
    expect(loader.plugins[0].worker_process.pid != 0, "extension was not hosted in a separate process")
    expect(loader.plugins[0].library == nil && loader.plugins[0].desc == nil,
           "worker mode retained an in-process native library or descriptor")
    expect(loader.plugins[0].http_service != nil,
           "the manifest http capability did not connect the worker to HttpService")
    expect(loader.plugins[0].service_registry == &environment.services,
           "the worker service broker did not retain its engine service registry")
    expect(
        loader.plugins[0].execution == "worker" &&
        len(loader.plugins[0].capabilities) == 15 &&
        loader.plugins[0].capabilities[0] == "http" &&
        loader.plugins[0].capabilities[1] == "logging" &&
        loader.plugins[0].capabilities[2] == "filesystem" &&
        loader.plugins[0].capabilities[3] == "datastore" &&
        loader.plugins[0].capabilities[4] == "input" &&
        loader.plugins[0].capabilities[5] == "workspace" &&
        loader.plugins[0].capabilities[6] == "gui" &&
        loader.plugins[0].capabilities[7] == "physics" &&
        loader.plugins[0].capabilities[8] == "camera" &&
        loader.plugins[0].capabilities[9] == "lighting" &&
        loader.plugins[0].capabilities[10] == "collection" &&
        loader.plugins[0].capabilities[11] == "terrain" &&
        loader.plugins[0].capabilities[12] == "audio" &&
        loader.plugins[0].capabilities[13] == "instances" &&
        loader.plugins[0].capabilities[14] == "settings" &&
        len(loader.plugins[0].settings) == 1 &&
        loader.plugins[0].settings[0].key == "smoke_enabled",
        "worker manifest capabilities or declared settings were not retained",
    )

    capability_list_ok, capability_list_error := vm.RunInternal(
        &script_vm,
        `local loaded = game:GetService("NativePluginLoader"):GetLoadedPlugins()
assert(#loaded == 1 and #loaded[1].Capabilities == 15, "loaded plugin capability metadata is missing")
assert(loaded[1].Execution == "worker", "loaded plugin execution mode is missing")
assert(loaded[1].Capabilities[1] == "http" and loaded[1].Capabilities[2] == "logging"
    and loaded[1].Capabilities[3] == "filesystem" and loaded[1].Capabilities[4] == "datastore"
    and loaded[1].Capabilities[8] == "physics" and loaded[1].Capabilities[9] == "camera"
    and loaded[1].Capabilities[10] == "lighting" and loaded[1].Capabilities[11] == "collection"
    and loaded[1].Capabilities[12] == "terrain" and loaded[1].Capabilities[13] == "audio"
    and loaded[1].Capabilities[14] == "instances" and loaded[1].Capabilities[15] == "settings",
    "loaded plugin capabilities were not preserved in manifest order")`,
        "NativePluginLoaderWorkerCapabilities",
    )
    expect(capability_list_ok, capability_list_error)
    if capability_list_error != "" {delete(capability_list_error)}

    services.NativePluginLoader_Update(&environment.services, 1.0 / 60.0)
    for _ in 0..<100 {
        time.sleep(5 * time.Millisecond)
        services.NativePluginLoader_Update(&environment.services, 1.0 / 60.0)
        if !loader.plugins[0].worker_in_flight {break}
    }
    expect(!loader.plugins[0].stopped, "worker exited or violated its sandbox during update")
    services.NativePluginLoader_Unload_All(&environment.services)
    expect(len(loader.plugins) == 0, "worker process was not unloaded")

    fmt.println("NATIVE_PLUGIN_WORKER_LOADER_SMOKE_PASSED")
}
