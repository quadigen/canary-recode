
set windows-shell := ["powershell.exe", "-NoProfile", "-Command"]

git_commit := `git rev-parse --short HEAD`
git_branch := `git rev-parse --abbrev-ref HEAD`

version := "1.19.5-dev"

exe     := if os() == "windows" { ".exe" } else { "" }
dll_ext := if os() == "windows" { "dll" } else { "so" }
python  := if os() == "windows" { "python" } else { "python3" }
resolve := if os() == "windows" { "Resolve-Path" } else { "realpath" }

                                                 
debug_linker := if os() == "windows" { '-extra-linker-flags:"/LTCG /IGNORE:4099"' } else { "" }

gns_linker := if os() == "linux" { '-extra-linker-flags:"-L${PWD}/vendor/build/lib -L${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,${PWD}/vendor/build/lib -Wl,-rpath,${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN/../vendor/build/lib -Wl,-rpath,\$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN -Wl,--export-dynamic-symbol=Kinemium_* -Wl,--gc-sections -lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3 -lfreetype -s"' } else if os() == "macos" { '-extra-linker-flags:"-L${PWD}/vendor/build/lib -L${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,@loader_path/../vendor/build/lib -Wl,-rpath,@loader_path/../vendor/build/_deps/sdl3-build -Wl,-rpath,@loader_path -Wl,-no_fixup_chains"' } else if os() == "freebsd" { '-extra-linker-flags:"-L${PWD}/vendor/build/lib -L${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,${PWD}/vendor/build/lib -Wl,-rpath,${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN/../vendor/build/lib -Wl,-rpath,\$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN -Wl,--export-dynamic -Wl,--gc-sections -s"' } else { "" }

# Unstripped linker flags for the debug recipe (gns_linker strips on Linux/FreeBSD).
gns_linker_debug := if os() == "linux" { '-extra-linker-flags:"-L${PWD}/vendor/build/lib -L${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,${PWD}/vendor/build/lib -Wl,-rpath,${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN/../vendor/build/lib -Wl,-rpath,\$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN -Wl,--export-dynamic-symbol=Kinemium_* -lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3 -lfreetype"' } else if os() == "freebsd" { '-extra-linker-flags:"-L${PWD}/vendor/build/lib -L${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,${PWD}/vendor/build/lib -Wl,-rpath,${PWD}/vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN/../vendor/build/lib -Wl,-rpath,\$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,\$ORIGIN -Wl,--export-dynamic"' } else { gns_linker }

# Optimization flags for optimized builds (editor/client/server/templates/exports).
odin_opt := "-o:aggressive -no-bounds-check -source-code-locations:none"

default:
    @just --list

generate-monaco-language:
    {{python}} tools/vscode-kinemium/generate_monaco_kinemium.py

native-libs:
    cmake --build vendor/build --target KinemiumOdinLibraries --parallel 6

build: generate-monaco-language native-libs
    odin build src {{odin_opt}} -out:build/kinemium{{exe}} {{gns_linker}}

debug: generate-monaco-language native-libs
    odin build src -debug -out:build/kinemium-debug{{exe}} {{debug_linker}} -define:TRACY_ENABLE=true {{gns_linker_debug}}

[windows]
_kill:
    @Get-Process kinemium -ErrorAction SilentlyContinue | Stop-Process -Force

[unix]
_kill:
    @pkill -x kinemium || true

release: _kill generate-monaco-language native-libs
    odin build src {{odin_opt}} -out:build/kinemium{{exe}} -define:BUILD_TARGET=editor -define:RUNTIME_VERSION_DISPLAY={{version}} -define:RUNTIME_GIT_ENABLED=true -define:RUNTIME_GIT_COMMIT={{git_commit}} -define:RUNTIME_GIT_BRANCH={{git_branch}} {{gns_linker}}

[windows]
wasm:
    & ./tools/build_wasm.ps1

[unix]
wasm-setup:
    bash ./tools/setup_wasm.sh

[unix]
wasm:
    bash ./tools/build_wasm.sh editor

wasm-serve:
    @{{python}} -c "from pathlib import Path; assert Path('build/web/kinemium_engine.wasm').is_file(), 'Run just wasm successfully first'"
    {{python}} -m http.server 8000 --bind 127.0.0.1 --directory build/web

                                                                          
                                                               
[windows]
wasm-client address="" port="":
    & ./tools/build_wasm_client.ps1 -Address "{{address}}" -Port "{{port}}"

[unix]
wasm-client address="" port="":
    bash ./tools/build_wasm.sh client "{{address}}" "{{port}}"

wasm-client-serve:
    @{{python}} -c "from pathlib import Path; assert Path('build/web-client/kinemium_engine.wasm').is_file(), 'Run just wasm-client successfully first'"
    {{python}} -m http.server 8001 --bind 127.0.0.1 --directory build/web-client

[windows]
android:
    & ./tools/build_android.ps1

[unix]
android:
    pwsh -NoProfile -File ./tools/build_android.ps1

run: build
    ./build/kinemium{{exe}}

                                                                                                  
build-local-editor editor_dir="../kinemium-editor/internal":
    odin build src {{odin_opt}} -out:build/kinemium{{exe}} {{gns_linker}}

                                                          
run-local-editor editor_dir="../kinemium-editor/internal": (build-local-editor editor_dir)
    {{python}} tools/run_local_editor.py "{{absolute_path(editor_dir)}}" "./build/kinemium{{exe}}"

                                                                      
run-editor-source editor_dir="../kinemium-editor/internal":
    {{python}} tools/run_local_editor.py "{{absolute_path(editor_dir)}}" "./build/kinemium{{exe}}"

run-debug: debug
    ./build/kinemium-debug{{exe}}

run-sandbox script="src/sandboxed/internals/gui/mainframe.luau": debug
    ./build/kinemium-debug{{exe}} --script "{{script}}"

tests_services := '''
    jolt_bindings_smoke
    jolt_threading_smoke
    part_teardown_smoke
    part_body_churn_smoke
    part_nil_body_smoke
    physics_sleep_tuning_smoke
    frame_rate_smoke
    physics_collider_smoke
    physics_large_mesh_smoke
    capsule_part_smoke
    workspace_physics_smoke
    instanced_model_smoke
    scatter_model_smoke
    replication_scatter_model_smoke
    world2d_smoke
    post_process2d_smoke
    world2d_lighting_smoke
    world2d_editor_smoke
    instances2d_smoke
    part_gravity_smoke
    part_surface_smoke
    aerodynamics_service_smoke
    aseprite_service_smoke
    editable_sound_smoke
    audio_graph_smoke
    physics2d_suite_smoke
    humanoid_api_smoke
    player_team_smoke
    shared_table_smoke
    instance_streaming_smoke
    plugin_commands_smoke
    icon_service_smoke
    localization_smoke
    localization_table_smoke
    playtest_tree_smoke
    editor_docking_smoke
    vr_service_smoke
    hinge_constraint_smoke
    spring_constraint_smoke
    rope_constraint_smoke
    attachment_joint_smoke
    attachment_joint_weld_smoke
    joints_and_body_movers_smoke
    editor_physics_smoke
    joint_animation_smoke
    joint_animation_save_smoke
    imported_constraints_smoke
    imported_constraint_assembly_smoke
    local_collision_group_smoke
    gpu_compute_smoke
    roblox_parity_smoke
    luau_typecheck_smoke
    reported_regressions
    update_version_smoke
    security_sandbox_vm
    task_scheduler_sleep_perf_smoke
    parallel_luau_smoke
    actor_vm_smoke
    actor_parallel_smoke
    script_stop_smoke
    script_close_smoke
    destroyed_event_smoke
    character_controller_smoke
    camera_startercharacter_follow_smoke
    seat_backpack_smoke
    seat_contact_smoke
    character_tuning_smoke
    character_cancollide_smoke
    cloth_collision_smoke
    cloth_pins_smoke
    cloth_rigid_collision_smoke
    softbody_smoke
    softbody_collision_smoke
    terrain_character_ground_smoke
    terrain_surface_jump_smoke
    character_push_smoke
    mouse_smoke
    click_detector_smoke
    click_detector_replication_smoke
    proximity_prompt_smoke
    highlight_smoke
    outline_adornment_smoke
    handles_smoke
    lighting_smoke
    particle_emitter_smoke
    material_catalog_smoke
    water_buoyancy_camera_smoke
    terrain_service_smoke
    terrain_stream_smoke
    replication_terrain_stream_smoke
    terrain_sdf_smoke
    terrain_heightmap_smoke
    terrain_collision_smoke
    pathfinding_service_smoke
    pathfinding_service2d_smoke
    pathfinding_terrain_smoke
    playtest_output_smoke
    playtest_log_forward_smoke
    webview_service_smoke
    webview_oauth_detection_smoke
    odin_http_status_smoke
    kinemium_session_metadata_smoke
    template_platform_smoke
    platform_export_smoke
    singleplayer_export_smoke
    exporter_async_smoke
    export_native_extension_bundle_smoke
    filesystem_copy_smoke
    datastore_smoke
    datastore_async_smoke
    datastore_table_keys_smoke
    script_wrong_value_smoke
    tween_memory_smoke
    project_two_editors_smoke
    project_sync_new_script_smoke
    project_sync_overlap_smoke
    messaging_service_smoke
    memory_store_smoke
    plugin_api_smoke
    plugin_marketplace_smoke
    marketplace_plugin_smoke
    marketplace_download_smoke
    local_plugin_smoke
    native_sdk_export_smoke
    native_sdk_persistence_smoke
'''

tests_gui := '''
    particle_emitter2d_smoke
    textbox_type_undo_smoke
    path2d_smoke
    gif_image_smoke
    gui_component_smoke
    textbox_set_selection_smoke
    text_box_multi_cursor_smoke
    code_editor_indent_smoke
    native_sdk_gui_render_smoke
    player_gui_smoke
    gl_backend_smoke
    vulkan_compositor_failure_smoke
    viewport_frame_smoke
    viewport_selection_actions_smoke
    gui_hit_smoke
    gui_hit_test_smoke
    gui_rotation_smoke
    gui_layout_smoke
    cmdr_autocomplete_render_smoke
    console_overlay_smoke
    gui_modifier_cache_smoke
    screen_gui_clip_smoke
    vr_gui_smoke
    surface_gui_input_smoke
'''

tests_serializer := '''
    serializer_smoke
    serializer_depth_smoke
    kine_format_scale_smoke
    kine_compact_smoke
    kine_references_smoke
    saved_properties_smoke
    asset_portability_smoke
    part_operation_smoke
    kine_map_smoke
    kine_import_save_smoke
    kine_terrain_smoke
    embedded_assets_smoke
    kine_export_smoke
    export_assets_smoke
'''

tests_replication := '''
    instance_handle_replication_smoke
    replicator_loopback_smoke
    part_surface_network_smoke
    replication_constraint_smoke
    joint_replication_smoke
    replicator_multi_peer_smoke
    replication_max_players_smoke
    replication_remote_smoke
    console_server_commands_smoke
    replication_remote_concurrent_smoke
    replication_remote_zstd_smoke
    replication_compact_codec_smoke
    replication_unreliable_remote_smoke
    replication_breadth_smoke
    model_primary_part_replication_smoke
    lighting_replication_smoke
    cloth_replication_smoke
    character_replication_smoke
    physics_model_smoke
    editor_pivot_smoke
    water_character_network_smoke
    character_void_world_drive_smoke
    character_jump_smoke
    character_finished_replicating_smoke
    workspace_finished_replicating_smoke
    ownership_api_smoke
    ownership_events_smoke
    vehicle_ownership_smoke
    ownership_stress_smoke
    replication_ack_suppression_smoke
    replication_authority_smoke
    replication_handshake_smoke
    replication_load_control_smoke
    replication_spawn_priority_smoke
    replication_timebase_smoke
    replication_cadence_smoke
    replication_relevancy_smoke
    replication_asset_smoke
    replication_terrain_smoke
    replication_bad_terrain_smoke
    terrain_character_ground_smoke
    terrain_surface_jump_smoke
    character_death_smoke
    character_cancollide_smoke
    character_push_smoke
    character_push_network_smoke
    character_remote_collision_smoke
    character_owned_rest_smoke
    player_impulse_smoke
    character_speed_check_smoke
    part_velocity_smoke
    linear_velocity_warp_smoke
    replication_session_smoke
    replication_wire_efficiency_smoke
    replication_transport_extras_smoke
    replication_browser_webrtc_smoke
    replication_listen_host_smoke
    replication_remote_rate_limit_smoke
'''

                                                                                 
[windows]
_run-tests label tests:
    #!pwsh
    $ErrorActionPreference = 'Stop'
    $tests = '{{tests}}' -split '\s+' | Where-Object { $_ }
    $failed = @()
    foreach ($t in $tests) {
        $output = (odin run "tests/$t.odin" -file 2>&1 | Out-String)
        $exitCode = $LASTEXITCODE
        if ($exitCode -eq 0) {
            Write-Host "PASS  $t"
        } else {
            Write-Host "FAIL  $t (exit code $exitCode)"
            Write-Host $output
            $failed += $t
        }
    }
    if ($failed.Count -gt 0) {
        throw "{{label}} tests failed: $($failed -join ', ')"
    }

[unix]
_run-tests label tests:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=()
    tests=$(printf '%s' '{{tests}}')
    # Compiling dominates suite time, so tests are built in parallel batches
    # and run one at a time (they share ports and the GPU). A build peaks near
    # 2 GB of RAM and a binary is ~300 MB, so each batch is deleted before the
    # next is built. KINE_TEST_JOBS overrides the batch size.
    export KINE_TEST_BIN="$PWD/.test-bin"
    mkdir -p "$KINE_TEST_BIN" build
    cores=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)
    mem_kb=$(awk '/MemAvailable/ {print $2}' /proc/meminfo 2>/dev/null || true)
    if [[ -z "$mem_kb" ]]; then mem_kb=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 8589934592) / 1024 )); fi
    jobs=$(( mem_kb / 2500000 ))
    (( jobs > cores )) && jobs=$cores
    (( jobs < 1 )) && jobs=1
    jobs=${KINE_TEST_JOBS:-$jobs}
    build_test() {
        odin build "tests/$1.odin" -file -out:"$KINE_TEST_BIN/$1.bin" {{gns_linker}} > "$KINE_TEST_BIN/$1.build.log" 2>&1
    }
    export -f build_test
    run_test() {
        local t="$1"
        if [[ ! -x "$KINE_TEST_BIN/$t.bin" ]]; then
            echo "FAIL  $t (build)"
            cat "$KINE_TEST_BIN/$t.build.log"
            failed+=("$t")
            return
        fi
        # A hung test fails after KINE_TEST_TIMEOUT seconds instead of
        # stalling the suite.
        local limit=() output status=0
        command -v timeout >/dev/null && limit=(timeout --kill-after=30s "${KINE_TEST_TIMEOUT:-600}")
        output=$("${limit[@]}" "$KINE_TEST_BIN/$t.bin" 2>&1) || status=$?
        if [[ $status -eq 0 ]]; then
            echo "PASS  $t"
        else
            if [[ $status -eq 124 || $status -eq 137 ]]; then
                echo "FAIL  $t (timed out after ${KINE_TEST_TIMEOUT:-600}s)"
            else
                echo "FAIL  $t"
            fi
            echo "$output"
            failed+=("$t")
        fi
    }
    batch=()
    flush_batch() {
        (( ${#batch[@]} )) || return 0
        printf '%s\n' "${batch[@]}" | xargs -P "$jobs" -I{} bash -c 'build_test "$1"' _ {}
        for t in "${batch[@]}"; do run_test "$t"; done
        rm -rf "$KINE_TEST_BIN"/*
        batch=()
    }
    for t in $tests; do
        batch+=("$t")
        (( ${#batch[@]} >= jobs )) && flush_batch
    done
    flush_batch
    rm -rf "$KINE_TEST_BIN"
    if [ ${#failed[@]} -gt 0 ]; then
        echo "{{label}} tests failed: ${failed[*]}" >&2
        exit 1
    fi

test:
    #!/usr/bin/env bash
    set +e
    failed=0
    run_suite() {
        local name="$1"
        shift
        echo
        echo "===== $name ====="
        "$@"
        local status=$?
        if [ "$status" -eq 0 ]; then
            echo "PASS: $name"
        else
            echo "FAIL: $name (exit code $status)"
            failed=1
        fi
    }

    run_suite "Python unit tests" {{python}} -m unittest discover -s tests -p 'test_*.py'
    run_suite "Native plugin worker" {{python}} tests/native_plugin_worker_smoke.py
    run_suite "TLS security regression" {{python}} tests/security_tls_smoke.py
    run_suite "Porter content tests" just test-porter-content
    run_suite "Native SDK C ABI compile test" just test-sdk-compile
    run_suite "Native SDK C source checks" just test-sdk-sources
    run_suite "Shader cache C++ unit test" just test-shader-cache
    run_suite "Skia RTL C++ smoke test" just test-skia-rtl
    run_suite "Skia squircle clip C++ smoke test" just test-skia-squircle-clip
    run_suite "Skia picture cache C++ smoke test" just test-skia-picture-cache
    run_suite "Odin root package tests" just test-odin-root-package
    run_suite "All Odin package unit tests" just _run-odin-package-tests
    run_suite "All standalone Odin smoke tests" just _run-all-smoke
    if [ "$(uname -s)" = Linux ]; then run_suite "Script language tests" just test-script-language; fi
    if command -v xvfb-run >/dev/null 2>&1; then
        run_suite "Imported visual rendering tests" xvfb-run -a just test-imported-visuals
        run_suite "Lighting effect rendering tests" xvfb-run -a just test-lighting-effects
        run_suite "Vulkan compositor tests" xvfb-run -a just test-compositor-smoke
    else
        run_suite "Imported visual rendering tests" just test-imported-visuals
        run_suite "Lighting effect rendering tests" just test-lighting-effects
        run_suite "Vulkan compositor tests" just test-compositor-smoke
    fi
    run_suite "Headless post-process test" just test-postprocess-smoke

    if [ "$failed" -ne 0 ]; then
        echo
        echo "One or more test suites failed." >&2
        exit 1
    fi

[windows]
test:
    #!pwsh
    $failed = @()
    function Invoke-TestSuite([string]$Name, [scriptblock]$Command) {
        Write-Host ""
        Write-Host "===== $Name ====="
        & $Command
        $code = $LASTEXITCODE
        if ($null -eq $code) { $code = 0 }
        if ($code -eq 0) {
            Write-Host "PASS: $Name"
        } else {
            Write-Host "FAIL: $Name (exit code $code)"
            $script:failed += $Name
        }
    }
    Invoke-TestSuite "Python unit tests" { & {{python}} -m unittest discover -s tests -p 'test_*.py' }
    Invoke-TestSuite "Native plugin worker" { & {{python}} tests/native_plugin_worker_smoke.py }
    Invoke-TestSuite "TLS security regression" { & {{python}} tests/security_tls_smoke.py }
    Invoke-TestSuite "Porter content tests" { just test-porter-content }
    Invoke-TestSuite "Native SDK C ABI compile test" { just test-sdk-compile }
    Invoke-TestSuite "Native SDK C source checks" { just test-sdk-sources }
    Invoke-TestSuite "Shader cache C++ unit test" { just test-shader-cache }
    Invoke-TestSuite "Skia RTL C++ smoke test" { just test-skia-rtl }
    Invoke-TestSuite "Skia squircle clip C++ smoke test" { just test-skia-squircle-clip }
    Invoke-TestSuite "Skia picture cache C++ smoke test" { just test-skia-picture-cache }
    Invoke-TestSuite "Odin root package tests" { just test-odin-root-package }
    Invoke-TestSuite "All Odin package unit tests" { just _run-odin-package-tests }
    Invoke-TestSuite "All standalone Odin smoke tests" { just _run-all-smoke }
    Invoke-TestSuite "Imported visual rendering tests" { just test-imported-visuals }
    Invoke-TestSuite "Lighting effect rendering tests" { just test-lighting-effects }
    Invoke-TestSuite "Compositor tests" { just test-compositor-smoke }
    Invoke-TestSuite "Post-process tests" { just test-postprocess-smoke }
    if ($failed.Count -gt 0) {
        Write-Error "Test suites failed: $($failed -join ', ')"
        exit 1
    }

test-odin-root-package:
    odin test src {{gns_linker}}

                                                                                 
[windows]
_run-odin-package-tests:
    #!pwsh
    $failed = @()
    $directories = Get-ChildItem -Path src -Recurse -File -Filter '*_test.odin' |
        ForEach-Object { $_.Directory.FullName } |
        Sort-Object -Unique
    $compositor = [System.IO.Path]::GetFullPath('src/engine/renderer/compositor')
    foreach ($directory in $directories) {
        if ([System.IO.Path]::GetFullPath($directory) -eq $compositor) { continue }
        Write-Host "TEST  $directory"
        $output = & odin test $directory {{gns_linker}} 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Write-Host "PASS  $directory"
        } else {
            Write-Host "FAIL  $directory"
            Write-Host $output
            $failed += $directory
        }
    }
    if ($failed.Count -gt 0) {
        throw "Odin package tests failed: $($failed -join ', ')"
    }

[unix]
_run-odin-package-tests:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=()
    while IFS= read -r directory; do
        [[ "$directory" == "src/engine/renderer/compositor" ]] && continue
        echo "TEST  $directory"
        if output=$(odin test "$directory" {{gns_linker}} 2>&1); then
            echo "PASS  $directory"
        else
            echo "FAIL  $directory"
            echo "$output"
            failed+=("$directory")
        fi
    done < <(find src -type f -name '*_test.odin' -exec dirname {} \; | sort -u)
    if [ "${#failed[@]}" -gt 0 ]; then
        echo "Odin package tests failed: ${failed[*]}" >&2
        exit 1
    fi

                                                                                         
[windows]
_run-all-smoke:
    #!pwsh
    $failed = @()
    $skip = @{
        gapfill_geometry_smoke = 'requires an installed GapFill package directory'
        native_plugin_worker_loader_smoke = 'covered by the native-plugin-worker harness'
        security_tls_smoke = 'covered by the TLS harness, which creates certificates'
        native_extension_project_smoke = 'Linux only'
        native_extension_ui_smoke = 'Linux only'
        native_scene_render_smoke = 'Linux only'
        billboard_gui_render_smoke = 'run by the visual-rendering suite'
        cloth_render_smoke = 'run by the visual-rendering suite'
        part_surface_render_smoke = 'run by the visual-rendering suite'
        sky_render_smoke = 'run by the visual-rendering suite'
        special_mesh_render_smoke = 'run by the visual-rendering suite'
        mesh_part_texture_render_smoke = 'run by the visual-rendering suite'
        advanced_lighting_smoke = 'run by the lighting-effects suite'
        volumetric_lighting_smoke = 'run by the lighting-effects suite'
        material_shader_render_smoke = 'run by the lighting-effects suite'
        native_compositor_lifecycle_smoke = 'run by the compositor suite'
        odin_compositor_smoke = 'run by the compositor suite'
        postprocess_chain_headless_smoke = 'run by the headless post-process suite'
    }
    $tests = @(
        Get-ChildItem -Path tests -File -Filter '*_smoke.odin'
        Get-ChildItem -Path tests -File -Filter '*_test.odin'
        Get-ChildItem -Path tests -File -Filter '*_audit.odin'
        Get-ChildItem -Path tests -File -Filter '*_repro.odin'
        'tests/advanced_lighting_serialization.odin'
        'tests/datetime_calendar_unit.odin'
        'tests/editor_animation_native_probe.odin'
        'tests/probe_script_security.odin'
        'tests/standalone_map_fixture.odin'
        'tests/wicked_meadow_render.odin'
        'tests/luau_debugger_editor_compile.odin'
        'tests/reported_regressions.odin'
        'tests/security_sandbox_vm.odin'
        'tests/security_vm_capabilities.odin'
        'tests/security_vm_sources.odin'
        'tests/window_resize_editor_compile.odin'
    ) | ForEach-Object {
        if ($_ -is [System.IO.FileInfo]) { $_.FullName } else { [System.IO.Path]::GetFullPath($_) }
    } | Sort-Object -Unique
    New-Item -ItemType Directory -Force build/test-runners | Out-Null
    & just test-native-plugin-loader-fixture
    if ($LASTEXITCODE -ne 0) {
        $failed += 'native_plugin_loader_fixture_build'
    }
    $editorInternal = [System.IO.Path]::GetFullPath('../kinemium-editor/internal')
    $pluginPorts = [System.IO.Path]::GetFullPath('../kinemium-plugin-ports/builds/packages/community')
    $argon = Get-ChildItem -Path (Join-Path $pluginPorts 'argon') -Directory -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
    $azul = Get-ChildItem -Path (Join-Path $pluginPorts 'azul') -Directory -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
    foreach ($file in $tests) {
        $name = [System.IO.Path]::GetFileNameWithoutExtension($file)
        $arguments = @()
        if ($skip.ContainsKey($name)) {
            Write-Host "SKIP  $name - $($skip[$name])"
            continue
        }
        if ($name -eq 'character_animation_network_smoke') {
            $model = Get-ChildItem -Path build -Recurse -File -Filter 'quad_skin.glb' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($model) { $arguments = @($model.FullName) } else { Write-Host "SKIP  $name - rigged GLB fixture not found"; continue }
        }
        if ($name -in @('luau_engine_api_smoke', 'project_sync_folder_mapping_smoke', 'terminal_editor_smoke', 'editor_animation_native_probe', 'playtest_tree_editor_smoke', 'color_picker_smoke', 'animator_joint_model_smoke')) {
            if (Test-Path $editorInternal) { $arguments = @($editorInternal) } else { Write-Host "SKIP  $name - sibling editor internal modules not found"; continue }
        }
        if ($name -in @('script_language_smoke', 'script_language_replication_smoke')) { Write-Host "SKIP  $name - run by test-script-language"; continue }
        if ($name -eq 'native_plugin_loader_smoke') {
            $plugin = Get-ChildItem -Path build/tests/native-plugin-loader-fixture/out -File -Filter '*native_plugin_loader_fixture*' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($plugin) { $arguments = @($plugin.FullName) } else { Write-Host "SKIP  $name - native plugin fixture build unavailable"; continue }
        }
        if ($name -eq 'sync_plugin_ports_smoke') {
            if ($argon -and $azul) { $arguments = @($argon.FullName, $azul.FullName) } else { Write-Host "SKIP  $name - Argon/Azul plugin fixtures not found"; continue }
        }
        if ($arguments.Count -gt 0) {
            $output = & odin run $file -file "-out:build/test-runners/$name{{exe}}" {{gns_linker}} -- @arguments 2>&1 | Out-String
        } else {
            $output = & odin run $file -file "-out:build/test-runners/$name{{exe}}" {{gns_linker}} 2>&1 | Out-String
        }
        $code = $LASTEXITCODE
        if ($code -eq 0) {
            Write-Host "PASS  $name"
        } else {
            Write-Host "FAIL  $name"
            Write-Host $output
            $failed += $name
        }
        Remove-Item -Force -ErrorAction SilentlyContinue "build/test-runners/$name{{exe}}"
    }
    if ($failed.Count -gt 0) {
        throw "Odin smoke tests failed: $($failed -join ', ')"
    }

[unix]
_run-all-smoke:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=()
    skipped=()
    shopt -s nullglob
    candidates=(tests/*_smoke.odin tests/*_test.odin tests/*_audit.odin tests/*_repro.odin
        tests/advanced_lighting_serialization.odin
        tests/datetime_calendar_unit.odin
        tests/editor_animation_native_probe.odin
        tests/probe_script_security.odin
        tests/standalone_map_fixture.odin
        tests/wicked_meadow_render.odin
        tests/luau_debugger_editor_compile.odin
        tests/reported_regressions.odin
        tests/security_sandbox_vm.odin
        tests/security_vm_capabilities.odin
        tests/security_vm_sources.odin
        tests/window_resize_editor_compile.odin)
    mapfile -t tests < <(printf '%s\n' "${candidates[@]}" | sort -u)
    mkdir -p build/test-runners
    if ! just test-native-plugin-loader-fixture; then
        echo "FAIL  native_plugin_loader_fixture_build"
        failed+=("native_plugin_loader_fixture_build")
    fi
    editor_internal="../kinemium-editor/internal"
    plugin_ports="../kinemium-plugin-ports/builds/packages/community"
    argon="$(find "$plugin_ports/argon" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)"
    azul="$(find "$plugin_ports/azul" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)"
    for test_file in "${tests[@]}"; do
        [[ -f "$test_file" ]] || continue
        name="$(basename "$test_file" .odin)"
        args=()
        case "$name" in
            gapfill_geometry_smoke) reason="requires an installed GapFill package directory" ;;
            native_plugin_worker_loader_smoke) reason="covered by the native-plugin-worker harness" ;;
            security_tls_smoke) reason="covered by the TLS harness, which creates certificates" ;;
            script_language_smoke|script_language_replication_smoke) reason="run by test-script-language" ;;
            billboard_gui_render_smoke|cloth_render_smoke|part_surface_render_smoke|sky_render_smoke|special_mesh_render_smoke|mesh_part_texture_render_smoke) reason="run by the visual-rendering suite" ;;
            advanced_lighting_smoke|volumetric_lighting_smoke|material_shader_render_smoke) reason="run by the lighting-effects suite" ;;
            native_compositor_lifecycle_smoke|odin_compositor_smoke) reason="run by the compositor suite" ;;
            postprocess_chain_headless_smoke) reason="run by the headless post-process suite" ;;
            character_animation_network_smoke)
                model="$(find build -type f -name quad_skin.glb -print -quit 2>/dev/null)"
                if [[ -n "$model" ]]; then args=("$model"); reason=""
                else reason="rigged GLB fixture not found"; fi ;;
            luau_engine_api_smoke|project_sync_folder_mapping_smoke|terminal_editor_smoke|editor_animation_native_probe|playtest_tree_editor_smoke|color_picker_smoke|animator_joint_model_smoke|custom_classes_editor_smoke|native_extension_ui_smoke)
                if [[ -d "$editor_internal" ]]; then args=("$editor_internal"); reason=""
                else reason="sibling editor internal modules not found"; fi ;;
            native_plugin_loader_smoke)
                plugin="$(find build/tests/native-plugin-loader-fixture/out -type f -name '*native_plugin_loader_fixture*' -print -quit 2>/dev/null)"
                if [[ -n "$plugin" ]]; then args=("$plugin"); reason=""
                else echo "FAIL  $name - native plugin fixture build unavailable"; failed+=("$name"); continue; fi ;;
            sync_plugin_ports_smoke)
                if [[ -n "$argon" && -n "$azul" ]]; then args=("$argon" "$azul"); reason=""
                else reason="Argon/Azul plugin fixtures not found"; fi ;;
            *) reason="" ;;
        esac
        if [[ -n "$reason" ]]; then
            echo "SKIP  $name - $reason"
            skipped+=("$name")
            continue
        fi
        echo "TEST  $name"
        if [ "${#args[@]}" -gt 0 ]; then
            if output=$(odin run "$test_file" -file -out:"build/test-runners/$name" {{gns_linker}} -- "${args[@]}" 2>&1); then
                echo "PASS  $name"
            else
                echo "FAIL  $name"
                echo "$output"
                failed+=("$name")
            fi
        elif output=$(odin run "$test_file" -file -out:"build/test-runners/$name" {{gns_linker}} 2>&1); then
            echo "PASS  $name"
        else
            echo "FAIL  $name"
            echo "$output"
            failed+=("$name")
        fi
        rm -f "build/test-runners/$name"
    done
    echo "Odin standalone tests: $((${#tests[@]} - ${#skipped[@]})) selected, ${#skipped[@]} skipped for external fixtures/special runners"
    if [ "${#failed[@]}" -gt 0 ]; then
        echo "Odin smoke tests failed: ${failed[*]}" >&2
        exit 1
    fi

test-python:
    {{python}} -m unittest discover -s tests -p 'test_*.py'

test-cli binary="build/kinemium" templates="":
    {{python}} tests/cli_smoke.py {{binary}} {{templates}}

[unix]
test-multiplayer binary="build/kinemium" *args:
    {{python}} tests/multiplayer_datastore_smoke.py {{binary}} {{args}}

[linux]
test-extension-cli binary="build/kinemium" templates="":
    {{python}} tests/extension_cli_smoke.py {{binary}} {{templates}}

test-web-crash-reporter:
    {{python}} tests/web_crash_reporter_smoke.py

                                                                             
                                        
test-web-export:
    {{python}} tests/web_export_smoke.py

test-web-export-2d:
    {{python}} tests/web_export_2d_smoke.py
    {{python}} tests/web_export_obj_smoke.py

                                                                       
                                                                           
                                                                              
                                                      
test-render-parity:
    {{python}} tests/render_parity.py

                                                                          
                                                                           
test-desktop-export *args:
    {{python}} tests/desktop_export_launch.py {{args}}

                                                                              
                                                                             
                  
test-android-export *args:
    {{python}} tests/android_export_smoke.py {{args}}

                                                                            
test-android-crashpad:
    {{python}} tests/android_crashpad_smoke.py

test-security-tls:
    {{python}} tests/security_tls_smoke.py

[unix]
test-sdk-compile:
    cc -std=c11 -Wall -Wextra -Werror -Iinclude -fsyntax-only tests/sdk/physics_api_compile.c

[windows]
test-sdk-compile:
    cl /nologo /std:c11 /W4 /WX /Iinclude /Zs tests/sdk/physics_api_compile.c

[unix]
test-native-plugin-loader-fixture:
    cmake -S tests/fixtures/native_plugin_loader -B build/tests/native-plugin-loader-fixture -DCMAKE_BUILD_TYPE=Release
    cmake --build build/tests/native-plugin-loader-fixture --target native_plugin_loader_fixture --config Release --parallel 6

[windows]
test-native-plugin-loader-fixture:
    cmake -S tests/fixtures/native_plugin_loader -B build/tests/native-plugin-loader-fixture -DCMAKE_BUILD_TYPE=Release
    cmake --build build/tests/native-plugin-loader-fixture --target native_plugin_loader_fixture --config Release --parallel 6

[linux]
test-script-language:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p build/script-language
    cc -std=c11 -Wall -Wextra -Werror -fPIC -shared -Iinclude templates/native-language/src/tiny.c include/kinemium_plugin_host.c -o build/script-language/tiny.so
    for test in script_language_smoke script_language_replication_smoke; do
        odin build "tests/$test.odin" -file -linker:lld -out:"build/script-language/$test" "-extra-linker-flags:-L$PWD/vendor/build/lib -L$PWD/vendor/build/_deps/sdl3-build -Wl,-rpath,$PWD/vendor/build/lib -Wl,-rpath,$PWD/vendor/build/_deps/sdl3-build -Wl,--export-dynamic-symbol=Kinemium_* -Wl,--gc-sections -lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3 -lfreetype -s"
        KINEMIUM_SENTRY_DSN= "./build/script-language/$test" "$PWD/build/script-language/tiny.so"
    done

csharp-extension:
    python3 extensions/csharp/build.py --platform {{os()}}

[linux]
csharp-bindings definitions:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p build/csharp
    odin build tools/dump_engine_api.odin -file -linker:lld -out:build/csharp/dump_engine_api "-extra-linker-flags:-L$PWD/vendor/build/lib -L$PWD/vendor/build/_deps/sdl3-build -Wl,-rpath,$PWD/vendor/build/lib -Wl,-rpath,$PWD/vendor/build/_deps/sdl3-build -Wl,--export-dynamic-symbol=Kinemium_* -Wl,--gc-sections -lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3 -lfreetype -s"
    KINEMIUM_SENTRY_DSN= ./build/csharp/dump_engine_api build/csharp/api.json
    python3 extensions/csharp/generate_bindings.py --definitions "{{definitions}}" --api build/csharp/api.json --output extensions/csharp/managed/Kinemium.Api/Generated.cs

[linux]
test-csharp:
    #!/usr/bin/env bash
    set -euo pipefail
    mkdir -p build/csharp
    python3 extensions/csharp/build.py --work build/csharp/extension --platform linux --no-zip
    export KINEMIUM_SENTRY_DSN= KINEMIUM_CSHARP_CACHE="$PWD/build/csharp/cache"
    for test in csharp_smoke csharp_native_package_smoke script_language_editor_smoke script_syntax_smoke; do
        odin build "tests/$test.odin" -file -linker:lld -out:"build/csharp/$test" "-extra-linker-flags:-L$PWD/vendor/build/lib -L$PWD/vendor/build/_deps/sdl3-build -Wl,-rpath,$PWD/vendor/build/lib -Wl,-rpath,$PWD/vendor/build/_deps/sdl3-build -Wl,--export-dynamic-symbol=Kinemium_* -Wl,--gc-sections -lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3 -lfreetype -s"
        "./build/csharp/$test" "$PWD/build/csharp/extension/extension"
    done

[unix]
test-sdk-sources:
    #!/usr/bin/env bash
    set -euo pipefail
    mapfile -t c_tests < <(find tests -type f -name '*.c' -print | sort)
    cc -std=c11 -Wall -Wextra -Werror -Iinclude -Ivendor/build/_deps/sdl3-src/include -fsyntax-only "${c_tests[@]}"

[windows]
test-sdk-sources:
    #!pwsh
    $cTests = Get-ChildItem -Path tests -Recurse -File -Filter '*.c' | ForEach-Object { $_.FullName }
    & cl /nologo /std:c11 /W4 /WX /Iinclude /Ivendor/build/_deps/sdl3-src/include /Zs $cTests
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

[unix]
test-shader-cache:
    #!/usr/bin/env bash
    set -euo pipefail
    temp_dir="$(mktemp -d)"
    trap 'rm -rf "$temp_dir"' EXIT
    c++ -std=c++20 -Wall -Wextra -Werror -Wno-misleading-indentation tests/shader_cache_unit.cpp -o "$temp_dir/shader_cache_unit"
    KINE_SHADER_CACHE_DIR="$temp_dir/cache" "$temp_dir/shader_cache_unit"

[windows]
test-shader-cache:
    #!pwsh
    $tempDir = Join-Path $env:TEMP "kinemium-shader-cache-$PID"
    New-Item -ItemType Directory -Force $tempDir | Out-Null
    try {
        $env:KINE_SHADER_CACHE_DIR = Join-Path $tempDir 'cache'
        $exe = Join-Path $tempDir 'shader_cache_unit.exe'
        & cl /nologo /std:c++20 /EHsc /W4 /WX tests/shader_cache_unit.cpp "/Fe:$exe"
        if ($LASTEXITCODE -ne 0) { throw "C++ shader-cache test compilation failed" }
        & $exe
        if ($LASTEXITCODE -ne 0) { throw "C++ shader-cache test failed" }
    } finally {
        Remove-Item Env:KINE_SHADER_CACHE_DIR -ErrorAction SilentlyContinue
        Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
    }

test-skia-rtl:
    cmake --build vendor/build --target kine_skia_rtl_smoke --config Release --parallel 6
    ./vendor/build/bin/kine_skia_rtl_smoke{{exe}}

test-skia-squircle-clip:
    cmake --build vendor/build --target kine_skia_squircle_clip_smoke --config Release --parallel 6
    ./vendor/build/bin/kine_skia_squircle_clip_smoke{{exe}}

test-skia-picture-cache:
    cmake --build vendor/build --target kine_skia_picture_cache_smoke --config Release --parallel 6
    ./vendor/build/bin/kine_skia_picture_cache_smoke{{exe}}

[linux]
test-compositor-smoke:
    @just test-odin-compositor

[windows]
test-compositor-smoke:
    odin test src/engine/renderer/compositor {{gns_linker}}
    @just _run-tests "compositor" "native_compositor_lifecycle_smoke odin_compositor_smoke"

[macos]
test-compositor-smoke:
    odin test src/engine/renderer/compositor {{gns_linker}}
    @just _run-tests "compositor" "native_compositor_lifecycle_smoke odin_compositor_smoke"

[linux]
test-postprocess-smoke:
    @just test-postprocess-chain-headless

[windows]
test-postprocess-smoke:
    @just _run-tests "post-process" "postprocess_chain_headless_smoke"

[macos]
test-postprocess-smoke:
    @just _run-tests "post-process" "postprocess_chain_headless_smoke"

test-services: (_run-tests "service" tests_services)

test-gui: (_run-tests "gui" tests_gui)

                                                                    
test-imported-visuals: (_run-tests "imported visuals" "sky_render_smoke billboard_gui_render_smoke special_mesh_render_smoke mesh_part_texture_render_smoke part_surface_render_smoke cloth_render_smoke")

                                                         
test-lighting-effects: (_run-tests "lighting effects" "volumetric_lighting_smoke advanced_lighting_smoke material_shader_render_smoke")

[linux]
test-postprocess-chain-headless:
    LD_LIBRARY_PATH="${PWD}/vendor/build/lib:${LD_LIBRARY_PATH:-}" odin run tests/postprocess_chain_headless_smoke.odin -file {{gns_linker}}

[linux]
test-odin-compositor:
    mkdir -p build
    if [ -f vendor/build/CMakeCache.txt ] || [ ! -f vendor/build/lib/KinemiumLibs.a ]; then cmake --build vendor/build --target kine_vulkan_compositor KinemiumLibs --parallel 6; fi
    odin check src
    odin test src/engine/renderer/compositor '-extra-linker-flags:-Lvendor/build/lib -Lvendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN/../vendor/build/lib -Wl,-rpath,$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN -lvulkan -lstdc++ -lc++ -lc++abi -lEGL -lGL'
    if [ "${KINE_SKIP_COMPOSITOR_GPU_TESTS:-0}" != "1" ]; then odin run tests/native_compositor_lifecycle_smoke.odin -file '-extra-linker-flags:-Lvendor/build/lib -Lvendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN/../vendor/build/lib -Wl,-rpath,$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN -lvulkan -lstdc++ -lc++ -lc++abi -lEGL -lGL'; fi
    if [ "${KINE_SKIP_COMPOSITOR_GPU_TESTS:-0}" != "1" ]; then odin run tests/odin_compositor_smoke.odin -file '-extra-linker-flags:-Lvendor/build/lib -Lvendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN/../vendor/build/lib -Wl,-rpath,$ORIGIN/../vendor/build/_deps/sdl3-build -Wl,-rpath,$ORIGIN -lvulkan -lstdc++ -lc++ -lc++abi -lEGL -lGL'; fi
    odin build src {{odin_opt}} -out:build/kinemium-odin-release-verify -define:BUILD_TARGET=editor {{gns_linker}}
    rm -f build/kinemium-odin-release-verify

csg-bake: native-libs
    odin build tools/csg_bake -out:build/kine-csg-bake{{exe}} -thread-count:2

test-porter-content:
    {{python}} tests/porter_content_test.py

test-serializer: (_run-tests "serializer" tests_serializer)

test-replication: (_run-tests "replication" tests_replication)

                                                   
bench-surface-gui elements="1000" frames="120":
    odin run tests/surface_gui_bench.odin -file -- {{elements}} {{frames}}

                                                                             
                  
                                                                             

check:
    odin check src

[windows]
wire:
    @python ./tools/wire_engine.py --root-path .
    @odin check src

[unix]
wire:
    @python ./tools/wire_engine.py --root-path .
    @odin check src

wire-check:
    @python ./tools/wire_engine.py --root-path . --check

fmt:
    odinfmt -w src

editor:
    odin build src {{odin_opt}} -define:BUILD_TARGET=editor -out:build/kinemium-editor{{exe}} {{gns_linker}}

client:
    odin build src {{odin_opt}} -define:BUILD_TARGET=client -out:build/kinemium-client{{exe}} {{gns_linker}}

player: client

server:
    odin build src {{odin_opt}} -define:BUILD_TARGET=server -out:build/kinemium-server{{exe}} {{gns_linker}}

[windows]
release-templates:
    New-Item -ItemType Directory -Force rel | Out-Null
    copy build\kinemium-server.exe rel\kinemium-server-windows-x86_64.exe
    copy build\kinemium-client.exe rel\kinemium-client-windows-x86_64.exe

[unix]
release-templates:
    mkdir -p rel
    cp build/kinemium-server rel/kinemium-server-{{os()}}-{{arch()}}
    cp build/kinemium-client rel/kinemium-client-{{os()}}-{{arch()}}

server-bake map address="0.0.0.0" port="1234":
    odin build src {{odin_opt}} -define:BUILD_TARGET=server -define:KINE_MODE=server -define:KINE_ADDRESS={{address}} -define:KINE_PORT={{port}} -define:KINE_EMBED="$({{resolve}} '{{map}}')" -out:build/kinemium-server{{exe}} {{gns_linker}}

client-bake address="" map="" port="1234":
    odin build src {{odin_opt}} -define:BUILD_TARGET=client -define:KINE_MODE=client {{ if address != "" { "-define:KINE_ADDRESS=" + address + " " } else { "" } }}-define:KINE_PORT={{port}} {{ if map != "" { "-define:KINE_EMBED=\"$(" + resolve + " '" + map + "')\" " } else { "" } }}-out:build/kinemium-client{{exe}} {{gns_linker}}

custom startup target="client" noedit="false":
    odin build src {{odin_opt}} -define:BUILD_TARGET={{target}} -define:LUAU_STARTUP="$({{resolve}} '{{startup}}')" -define:NOEDITOR={{noedit}} -out:build/kinemium-custom{{exe}} {{gns_linker}}

run-editor:
    odin run src -define:BUILD_TARGET=editor {{gns_linker}}

playtest map: editor
    ./build/kinemium-editor{{exe}} "{{map}}"

run-client:
    odin run src -define:BUILD_TARGET=client {{gns_linker}}

run-player: run-client

run-server:
    odin run src -define:BUILD_TARGET=server {{gns_linker}}

[windows]
clean:
    if (Test-Path build) { Remove-Item -Recurse -Force build }
    New-Item -ItemType Directory -Force build | Out-Null

[unix]
clean:
    rm -rf build
    mkdir -p build

rebuild: clean build

deps:
    cmake -S . -B vendor/build -G Ninja -DCMAKE_BUILD_TYPE=Release
    cmake --build vendor/build

[windows]
deps-rebuild:
    if (Test-Path vendor/build) { Remove-Item -Recurse -Force vendor/build }
    cmake -S . -B vendor/build -G Ninja -DCMAKE_BUILD_TYPE=Release
    cmake --build vendor/build

[unix]
deps-rebuild:
    rm -rf vendor/build
    cmake -S . -B vendor/build -G Ninja -DCMAKE_BUILD_TYPE=Release
    cmake --build vendor/build

all: deps build

                                                                          
native-plugin-worker:
    cmake --build vendor/build --target kinemium-native-plugin-worker --config Release

test-native-plugin-worker:
    {{python}} tests/native_plugin_worker_smoke.py
