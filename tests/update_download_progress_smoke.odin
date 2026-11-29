package main

import "core:bufio"
import "core:bytes"
import "core:fmt"
import "core:io"
import "core:strings"

import http "../src/engine/util/odin-http"
import http_client "../src/engine/util/odin-http/client"
import services "../src/engine/services"

run_case :: proc(actual_bytes: string, declared: int, should_pass: bool) {
    buffer: bytes.Buffer
    bytes.buffer_init_string(&buffer, actual_bytes)
    defer bytes.buffer_destroy(&buffer)

    response: http_client.Response
    http.headers_init(&response.headers, context.allocator)
    defer {
        delete(response.headers._kv)
        bufio.scanner_destroy(&response._body)
    }
    content_length := fmt.tprintf("%d", declared)
    key := http.headers_set(&response.headers, "Content-Length", content_length)
    defer delete(key)
    source := bytes.buffer_to_stream(&buffer)
    bufio.scanner_init(&response._body, io.to_reader(source))
    service := services.UpdateService{}
    result, ok := services.update_read_asset_progress(&response, &service)
    defer delete(result)

    assert(ok == should_pass)
    if should_pass {
        assert(result == actual_bytes)
        assert(service.apply.downloaded == i64(len(actual_bytes)))
    }
}

main :: proc() {
    data := strings.repeat("Kinemium-Release-", 30000)
    defer delete(data)
    run_case(data, len(data), true)
    run_case(data, len(data) + 5, false)
    fmt.println("UPDATE_DOWNLOAD_PROGRESS_SMOKE_PASSED")
}
