package main

import "core:fmt"
import "core:os"
import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import target "../src/engine/target"
import vm "../src/engine/vm"

main :: proc() {
    if len(os.args) < 3 {
        panic("usage: sync_plugin_ports_smoke ARGON_PACKAGE_DIR AZUL_PACKAGE_DIR")
    }
    for path, index in os.args[1:3] {
        target.set_mode(.Editor)
        script_vm := vm.New()
        environment: engine_runtime.Environment
        engine_runtime.Environment_Init(&environment, &script_vm, nil, .Editor)
        packages_object := services.Ensure_Service(&environment.services, "Packages")
        assert(packages_object != nil)
        packages := cast(^services.Packages)packages_object
        if !services.Packages_Run_Plugin_Directory(packages, path) {
            panic("Could not load plugin package")
        }
        for i in 0..<45 {
            engine_runtime.Environment_Update_Step(&environment, &script_vm, 1.0 / 60.0)
        }
        plugin_object := services.Ensure_Service(&environment.services, "Plugin")
        assert(plugin_object != nil)
        plugin := cast(^services.Plugin)plugin_object
        fmt.printf("PORT %d: %d toolbars, %d dock widgets\n", index, len(plugin.toolbars), len(plugin.dock_widgets))
        for toolbar in plugin.toolbars {
            fmt.printf("  toolbar: %s buttons=%d\n", toolbar.title, len(toolbar.buttons))
        }
        vm.Close(&script_vm)
        engine_runtime.Environment_Destroy(&environment)
    }
}
