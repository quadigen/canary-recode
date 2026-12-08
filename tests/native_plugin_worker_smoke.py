#!/usr/bin/env python3
from __future__ import annotations

import json
import os
import pathlib
import struct
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
MAX_FRAME = 1024 * 1024


def read_exact(stream, size: int) -> bytes:
    data = bytearray()
    while len(data) < size:
        chunk = stream.read(size - len(data))
        if not chunk:
            raise RuntimeError("worker closed protocol stream")
        data.extend(chunk)
    return bytes(data)


def read_frame(stream) -> bytes:
    size = struct.unpack("<I", read_exact(stream, 4))[0]
    if not 1 <= size <= MAX_FRAME:
        raise RuntimeError(f"invalid frame size {size}")
    return read_exact(stream, size)


def write_frame(stream, payload: bytes) -> None:
    if not 1 <= len(payload) <= MAX_FRAME:
        raise ValueError("frame outside bounds")
    stream.write(struct.pack("<I", len(payload)) + payload)
    stream.flush()


def configure_worker_build(temp: pathlib.Path) -> tuple[pathlib.Path, pathlib.Path]:
    project = temp / "worker-build"
    project.mkdir()
    out = project / "build" / "out"
    cmake_lists = f"""
cmake_minimum_required(VERSION 3.25)
project(KinemiumWorkerSmoke LANGUAGES C)
set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${{CMAKE_BINARY_DIR}}/out")
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY "${{CMAKE_BINARY_DIR}}/out")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${{CMAKE_BINARY_DIR}}/out")
foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
  string(TOUPPER "${{config}}" config_upper)
  set(CMAKE_RUNTIME_OUTPUT_DIRECTORY_${{config_upper}} "${{CMAKE_BINARY_DIR}}/out")
  set(CMAKE_LIBRARY_OUTPUT_DIRECTORY_${{config_upper}} "${{CMAKE_BINARY_DIR}}/out")
  set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY_${{config_upper}} "${{CMAKE_BINARY_DIR}}/out")
endforeach()
add_executable(kinemium-native-plugin-worker "{(ROOT / 'tools/native_plugin_worker.c').as_posix()}")
target_include_directories(kinemium-native-plugin-worker PRIVATE "{(ROOT / 'include').as_posix()}")
add_library(worker-fixture SHARED "{(ROOT / 'tests/fixtures/native_worker_fixture.c').as_posix()}")
target_include_directories(worker-fixture PRIVATE "{(ROOT / 'include').as_posix()}")
set_target_properties(worker-fixture PROPERTIES PREFIX "" OUTPUT_NAME "worker-fixture")
if(WIN32)
  target_compile_definitions(kinemium-native-plugin-worker PRIVATE _WIN32_WINNT=0x0A00)
  target_link_options(kinemium-native-plugin-worker PRIVATE /DYNAMICBASE /HIGHENTROPYVA)
  target_link_libraries(kinemium-native-plugin-worker PRIVATE advapi32)
  target_link_libraries(worker-fixture PRIVATE advapi32)
elseif(APPLE)
  target_link_libraries(kinemium-native-plugin-worker PRIVATE sandbox)
elseif(UNIX)
  target_link_libraries(kinemium-native-plugin-worker PRIVATE dl)
endif()
"""
    (project / "CMakeLists.txt").write_text(cmake_lists, encoding="utf-8")
    build = project / "build"
    subprocess.run(
        ["cmake", "-S", str(project), "-B", str(build), "-DCMAKE_BUILD_TYPE=Release"],
        check=True,
    )
    subprocess.run(
        ["cmake", "--build", str(build), "--config", "Release", "--parallel"],
        check=True,
    )

    worker_name = "kinemium-native-plugin-worker.exe" if os.name == "nt" else "kinemium-native-plugin-worker"
    plugin_suffix = ".dll" if os.name == "nt" else ".dylib" if sys.platform == "darwin" else ".so"
    worker = out / worker_name
    plugin = out / f"worker-fixture{plugin_suffix}"
    if not worker.is_file() or not plugin.is_file():
        raise RuntimeError(f"CMake did not produce worker and plugin: {worker}, {plugin}")
    return worker, plugin


def run_protocol_smoke(worker: pathlib.Path, plugin: pathlib.Path) -> None:
    proof = (
        pathlib.Path(tempfile.gettempdir()) / "kinemium-worker-sandbox-proof.tmp"
        if os.name == "nt"
        else pathlib.Path("/tmp/kinemium-worker-sandbox-proof")
    )
    proof.unlink(missing_ok=True)

    process = subprocess.Popen(
        [str(worker), "--plugin", str(plugin)],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        bufsize=0,
    )
    assert process.stdin is not None and process.stdout is not None
    try:
        ready = read_frame(process.stdout)
        if ready != b"\x80WorkerSmoke":
            raise RuntimeError(f"bad ready frame: {ready!r}")

        write_frame(process.stdin, b"\x01" + struct.pack("<d", 1 / 60) + b"ping")
        expected_operations = [1, 3, 2, 4, 6, 5, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 18, 19, 19, 7]
        observed_operations: list[int] = []
        settings_enabled = True
        while True:
            response = read_frame(process.stdout)
            if response[0] == 0x81:
                if response != b"\x81pong:ping":
                    raise RuntimeError(f"bad update frame after service calls: {response!r}")
                break
            if len(response) < 14 or response[0] != 0x92:
                raise RuntimeError(f"expected a service broker request, got {response!r}")
            operation = response[1]
            a_size, b_size, c_size = struct.unpack_from("<III", response, 2)
            a_start = 14
            b_start = a_start + a_size
            c_start = b_start + b_size
            if c_start + c_size != len(response):
                raise RuntimeError("service broker request had invalid lengths")
            field_a = response[a_start:b_start]
            field_b = response[b_start:c_start]
            field_c = response[c_start:]
            observed_operations.append(operation)
            if operation == 1:
                if field_a != b"info" or not field_b:
                    raise RuntimeError("logging capability sent unexpected fields")
                status, response_body = 0, b""
            elif operation == 3:
                if field_a != b"service-smoke.txt" or field_b != b"persisted":
                    raise RuntimeError("filesystem write capability sent unexpected fields")
                status, response_body = 0, b""
            elif operation == 2:
                if field_a != b"service-smoke.txt":
                    raise RuntimeError("filesystem read capability sent unexpected file name")
                status, response_body = 0, b"persisted"
            elif operation == 4:
                if field_a != b"service-smoke.txt":
                    raise RuntimeError("filesystem delete capability sent unexpected file name")
                status, response_body = 0, b""
            elif operation == 6:
                if field_a != b"service-smoke" or field_b != b"round-trip" or field_c != b'{"value":42}':
                    raise RuntimeError("datastore set capability sent unexpected fields")
                status, response_body = 0, b""
            elif operation == 5:
                if field_a != b"service-smoke" or field_b != b"round-trip":
                    raise RuntimeError("datastore get capability sent unexpected fields")
                status, response_body = 0, b'{"value":42}'
            elif operation in (8, 9):
                if field_a or field_b or field_c:
                    raise RuntimeError(f"snapshot operation {operation} unexpectedly had arguments")
                status, response_body = 0, b'{"snapshot":true}'
            elif operation == 10:
                status, response_body = 0, b"null"
            elif operation == 11:
                if len(field_a) != 24 or len(field_b) != 24:
                    raise RuntimeError("physics raycast did not send two Vector3 values")
                status, response_body = 0, bytes(53)
            elif operation in (12, 13):
                if field_a or field_b or field_c:
                    raise RuntimeError(f"snapshot operation {operation} unexpectedly had arguments")
                status, response_body = 0, b'{"snapshot":true}'
            elif operation == 14:
                if field_a != b"service-smoke-tag" or field_b or field_c:
                    raise RuntimeError("collection tag capability sent unexpected fields")
                status, response_body = 0, b"false"
            elif operation in (15, 16, 17):
                if field_a or field_b or field_c:
                    raise RuntimeError(f"snapshot operation {operation} unexpectedly had arguments")
                status, response_body = 0, b'{"snapshot":true}'
            elif operation == 18:
                if field_a != b"smoke_enabled" or field_b or field_c:
                    raise RuntimeError("settings_get sent an undeclared or malformed setting key")
                status, response_body = 0, b"true" if settings_enabled else b"false"
            elif operation == 19:
                if field_a == b"smoke_enabled" and field_b == b"false" and not field_c:
                    settings_enabled = False
                    status, response_body = 0, b""
                elif field_a == b"smoke_enabled" and field_b == b"42" and not field_c:
                    status, response_body = 2, b"setting value must be a JSON boolean"
                elif field_a == b"not_declared" and field_b == b"false" and not field_c:
                    status, response_body = 1, b"extension does not declare this setting"
                else:
                    raise RuntimeError("settings_set sent an undeclared or malformed setting value")
            elif operation == 7:
                                                                                  
                status, response_body = 1, b"missing capability"
            else:
                raise RuntimeError(f"unexpected service operation {operation}")
            write_frame(
                process.stdin,
                b"\x93" + struct.pack("<II", status, len(response_body)) + response_body,
            )
        if observed_operations != expected_operations:
            raise RuntimeError(f"service operation order mismatch: {observed_operations!r}")

                                                                             
                                                                               
        write_frame(process.stdin, b"\x01" + struct.pack("<d", 1 / 60) + b"http")
        request = read_frame(process.stdout)
        if len(request) < 13 or request[0] != 0x90:
            raise RuntimeError(f"expected HTTP broker request, got {request!r}")
        method_size, url_size, body_size = struct.unpack_from("<III", request, 1)
        method_start = 13
        url_start = method_start + method_size
        body_start = url_start + url_size
        if body_start + body_size != len(request):
            raise RuntimeError("HTTP broker request had invalid lengths")
        method = request[method_start:url_start]
        url = request[url_start:body_start]
        if method != b"GET" or url != b"https://worker-smoke.invalid/request" or body_size != 0:
            raise RuntimeError(f"unexpected HTTP broker request: {request!r}")
        brokered_body = b"brokered"
        write_frame(process.stdin, b"\x91" + struct.pack("<II", 200, len(brokered_body)) + brokered_body)
        response = read_frame(process.stdout)
        if response != b"\x81http:200:brokered":
            raise RuntimeError(f"bad brokered HTTP update frame: {response!r}")

        write_frame(process.stdin, b"\x02")
        stopped = read_frame(process.stdout)
        if stopped != b"\x82":
            raise RuntimeError(f"bad shutdown frame: {stopped!r}")
        process.stdin.close()
        code = process.wait(timeout=5)
        if code:
            error = process.stderr.read().decode(errors="replace") if process.stderr else ""
            raise RuntimeError(f"worker exit {code}: {error}")
        if proof.exists():
            raise RuntimeError("worker plugin was able to write outside its sandbox")
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
        proof.unlink(missing_ok=True)


def run_linux_loader_smoke(temp: pathlib.Path, worker: pathlib.Path, plugin: pathlib.Path) -> None:
                                                                               
                                                                             
    extensions = temp / "extensions"
    package = extensions / "quadigen.worker-smoke"
    native_dir = package / "native"
    native_dir.mkdir(parents=True)
    installed_plugin = native_dir / "worker-fixture.so"
    installed_plugin.write_bytes(plugin.read_bytes())
    (package / "extension.json").write_text(json.dumps({
        "schemaVersion": 1,
        "id": "quadigen.worker-smoke",
        "name": "Worker Smoke",
        "version": "1.0.0",
        "type": "native-plugin",
        "execution": "worker",
        "capabilities": ["http", "logging", "filesystem", "datastore", "input", "workspace", "gui", "physics", "camera", "lighting", "collection", "terrain", "audio", "instances", "settings"],
        "settings": [{"key": "smoke_enabled", "label": "Smoke toggle", "type": "boolean", "default": True}],
        "libraries": {"linux": "native/worker-fixture.so"},
    }), encoding="utf-8")

    env = os.environ.copy()
    odin_tmp = pathlib.Path.home() / ".cache/odin-tmp"
    odin_tmp.mkdir(parents=True, exist_ok=True)
    env["TMPDIR"] = str(odin_tmp)
    env["KINEMIUM_DATASTORE_PATH"] = str(temp / "datastore")
    env["XDG_DATA_HOME"] = str(temp / "xdg-data")
    env["KINEMIUM_NATIVE_PLUGIN_WORKER"] = str(worker)
    vendor_lib = ROOT / "vendor/build/lib"
    sdl3_lib = ROOT / "vendor/build/_deps/sdl3-build"
    env["LD_LIBRARY_PATH"] = os.pathsep.join(
        [str(vendor_lib), str(sdl3_lib), env.get("LD_LIBRARY_PATH", "")]
    )
    linker = (
        f"-L{vendor_lib} "
        f"-L{sdl3_lib} "
        f"-Wl,-rpath,{vendor_lib} "
        f"-Wl,-rpath,{sdl3_lib} "
        f"-Wl,-rpath,$ORIGIN/../vendor/build/lib "
        f"-Wl,-rpath,$ORIGIN/../vendor/build/_deps/sdl3-build "
        f"-Wl,-rpath,$ORIGIN "
        f"-Wl,--export-dynamic-symbol=Kinemium_* "
        f"-lstdc++ -lc++ -lc++abi -lfontconfig -lSDL3"
    )
    subprocess.run([
        "odin", "run", "tests/native_plugin_worker_loader_smoke.odin",
        "-file", f"-extra-linker-flags:{linker}", "--", str(extensions)
    ], cwd=ROOT, env=env, check=True)


def main() -> int:
    protocol_only = "--protocol-only" in sys.argv[1:]
    if sys.platform not in ("linux", "darwin", "win32"):
        print(f"SKIP native worker smoke: unsupported host {sys.platform}")
        return 0
    with tempfile.TemporaryDirectory(prefix="kinemium-worker-test-") as directory:
        temp = pathlib.Path(directory)
        worker, plugin = configure_worker_build(temp)
        run_protocol_smoke(worker, plugin)
        if sys.platform.startswith("linux") and not protocol_only:
            run_linux_loader_smoke(temp, worker, plugin)

    print("NATIVE_PLUGIN_WORKER_SMOKE_PASSED")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
