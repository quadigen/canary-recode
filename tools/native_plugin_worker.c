#define _GNU_SOURCE
#define _POSIX_C_SOURCE 200809L
#define _DARWIN_C_SOURCE
#include "kinemium_worker_plugin.h"

#include <errno.h>
#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__linux__)
#  include <dlfcn.h>
#  include <fcntl.h>
#  include <linux/audit.h>
#  include <linux/filter.h>
#  include <linux/landlock.h>
#  include <linux/seccomp.h>
#  include <signal.h>
#  include <stddef.h>
#  include <sys/prctl.h>
#  include <sys/resource.h>
#  include <sys/stat.h>
#  include <sys/syscall.h>
#  include <unistd.h>
#elif defined(__APPLE__)
#  include <dlfcn.h>
#  include <fcntl.h>
#  include <mach/mach.h>
#  include <mach/task_info.h>
#  include <sandbox.h>
#  include <sys/resource.h>
#  include <sys/stat.h>
#  include <unistd.h>
#elif defined(_WIN32)
#  define WIN32_LEAN_AND_MEAN
#  include <windows.h>
#  include <wchar.h>
#  include <io.h>
#else
#  error "The native plugin worker supports desktop Linux, macOS, and Windows only"
#endif

#define INPUT_FD 3
#define OUTPUT_FD 4
#define RESPONSE_READY 0x80u
#define RESPONSE_UPDATE 0x81u
#define RESPONSE_STOPPED 0x82u
#define RESPONSE_ERROR 0xffu
#define WORKER_MEMORY_LIMIT (768u * 1024u * 1024u)
#define WORKER_MAX_CPU_SECONDS 600u

#if defined(_WIN32)
static HANDLE worker_input = INVALID_HANDLE_VALUE;
static HANDLE worker_output = INVALID_HANDLE_VALUE;
static HANDLE worker_job = NULL;

static int read_all(int unused_fd, void *buffer, size_t length) {
    (void)unused_fd;
    uint8_t *p = (uint8_t *)buffer;
    size_t remaining = length;
    while (remaining) {
        DWORD requested = remaining > (size_t)MAXDWORD ? MAXDWORD : (DWORD)remaining;
        DWORD received = 0;
        if (!ReadFile(worker_input, p, requested, &received, NULL)) {
            DWORD error = GetLastError();
            if (error == ERROR_BROKEN_PIPE || error == ERROR_HANDLE_EOF) {
                return remaining == length ? 0 : -1;
            }
            return -1;
        }
        if (received == 0) return remaining == length ? 0 : -1;
        p += received;
        remaining -= received;
    }
    return 1;
}

static int write_all(int unused_fd, const void *buffer, size_t length) {
    (void)unused_fd;
    const uint8_t *p = (const uint8_t *)buffer;
    while (length) {
        DWORD requested = length > (size_t)MAXDWORD ? MAXDWORD : (DWORD)length;
        DWORD written = 0;
        if (!WriteFile(worker_output, p, requested, &written, NULL) || written == 0) {
            return 0;
        }
        p += written;
        length -= written;
    }
    return 1;
}
#else
static int read_all(int fd, void *buffer, size_t length) {
    uint8_t *p = (uint8_t *)buffer;
    size_t remaining = length;
    while (remaining) {
        ssize_t n = read(fd, p, remaining);
        if (n == 0) return remaining == length ? 0 : -1;
        if (n < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        p += (size_t)n;
        remaining -= (size_t)n;
    }
    return 1;
}

static int write_all(int fd, const void *buffer, size_t length) {
    const uint8_t *p = (const uint8_t *)buffer;
    while (length) {
        ssize_t n = write(fd, p, length);
        if (n < 0) {
            if (errno == EINTR) continue;
            return 0;
        }
        if (n == 0) return 0;
        p += (size_t)n;
        length -= (size_t)n;
    }
    return 1;
}
#endif

static uint32_t decode_u32(const uint8_t b[4]) {
    return (uint32_t)b[0] | ((uint32_t)b[1] << 8) |
           ((uint32_t)b[2] << 16) | ((uint32_t)b[3] << 24);
}

static void encode_u32(uint8_t b[4], uint32_t v) {
    b[0] = (uint8_t)v;
    b[1] = (uint8_t)(v >> 8);
    b[2] = (uint8_t)(v >> 16);
    b[3] = (uint8_t)(v >> 24);
}

static int send_frame(uint8_t type, const uint8_t *data, uint32_t size) {
    uint8_t header[4];
    if (size > KINEMIUM_WORKER_MAX_MESSAGE - 1u) return 0;
    encode_u32(header, size + 1u);
#if defined(_WIN32)
    return write_all(0, header, sizeof(header)) &&
           write_all(0, &type, 1) &&
           (size == 0 || write_all(0, data, size));
#else
    return write_all(OUTPUT_FD, header, sizeof(header)) &&
           write_all(OUTPUT_FD, &type, 1) &&
           (size == 0 || write_all(OUTPUT_FD, data, size));
#endif
}

static void send_error(const char *message) {
    size_t length = strlen(message);
    if (length > 1023u) length = 1023u;
    (void)send_frame(RESPONSE_ERROR, (const uint8_t *)message, (uint32_t)length);
}

#define REQUEST_HTTP 0x90u
#define RESPONSE_HTTP 0x91u

static size_t worker_bounded_length(const char *value, size_t maximum) {
    size_t length = 0;
    while (length < maximum && value[length] != '\0') ++length;
    return length;
}

static int worker_read_input(void *buffer, size_t size) {
#if defined(_WIN32)
    return read_all(0, buffer, size);
#else
    return read_all(INPUT_FD, buffer, size);
#endif
}

                                                                          
                                                                                
static bool KINEMIUM_WORKER_CALL worker_http_request(
    const char *method,
    const char *url,
    const uint8_t *request_body,
    uint32_t request_body_size,
    uint32_t *status_code,
    uint8_t *response_body,
    uint32_t response_body_capacity,
    uint32_t *response_body_size) {
    if (!method || !url || !status_code || !response_body_size ||
        (!request_body && request_body_size) ||
        (!response_body && response_body_capacity)) return false;

    size_t method_size = worker_bounded_length(method, 17u);
    size_t url_size = worker_bounded_length(url, 8193u);
    if (method_size == 0 || method_size > 16u || url_size == 0 ||
        url_size > 8192u || request_body_size > KINEMIUM_WORKER_MAX_HTTP_BODY) return false;

    uint64_t payload_size = 12u + method_size + url_size + request_body_size;
    if (payload_size > KINEMIUM_WORKER_MAX_MESSAGE - 1u) return false;
    uint8_t *payload = (uint8_t *)malloc((size_t)payload_size);
    if (!payload) return false;

    encode_u32(payload, (uint32_t)method_size);
    encode_u32(payload + 4u, (uint32_t)url_size);
    encode_u32(payload + 8u, request_body_size);
    memcpy(payload + 12u, method, method_size);
    memcpy(payload + 12u + method_size, url, url_size);
    if (request_body_size) {
        memcpy(payload + 12u + method_size + url_size,
               request_body, request_body_size);
    }

    int sent = send_frame(REQUEST_HTTP, payload, (uint32_t)payload_size);
    free(payload);
    if (!sent) return false;

    uint8_t header[4];
    if (worker_read_input(header, sizeof(header)) != 1) return false;
    uint32_t frame_size = decode_u32(header);
    if (frame_size < 9u || frame_size > KINEMIUM_WORKER_MAX_MESSAGE) return false;

    uint8_t *frame = (uint8_t *)malloc(frame_size);
    if (!frame) return false;
    int received = worker_read_input(frame, frame_size);
    if (received != 1 || frame[0] != RESPONSE_HTTP) {
        free(frame);
        return false;
    }

    uint32_t body_size = decode_u32(frame + 5u);
    if (body_size != frame_size - 9u || body_size > response_body_capacity) {
        free(frame);
        return false;
    }
    *status_code = decode_u32(frame + 1u);
    *response_body_size = body_size;
    if (body_size) memcpy(response_body, frame + 9u, body_size);
    free(frame);
    return true;
}

#define REQUEST_SERVICE 0x92u
#define RESPONSE_SERVICE 0x93u

static bool worker_service_request(
    uint8_t operation,
    const void *field_a, uint32_t field_a_size,
    const void *field_b, uint32_t field_b_size,
    const void *field_c, uint32_t field_c_size,
    uint8_t *response, uint32_t response_capacity,
    uint32_t *response_size) {
    if ((field_a_size && !field_a) || (field_b_size && !field_b) ||
        (field_c_size && !field_c) || !response_size ||
        (response_capacity && !response)) return false;
    uint64_t payload_size = 13u + (uint64_t)field_a_size +
                            field_b_size + field_c_size;
    if (payload_size > KINEMIUM_WORKER_MAX_MESSAGE - 1u) return false;
    uint8_t *payload = (uint8_t *)malloc((size_t)payload_size);
    if (!payload) return false;
    payload[0] = operation;
    encode_u32(payload + 1u, field_a_size);
    encode_u32(payload + 5u, field_b_size);
    encode_u32(payload + 9u, field_c_size);
    size_t offset = 13u;
    if (field_a_size) { memcpy(payload + offset, field_a, field_a_size); offset += field_a_size; }
    if (field_b_size) { memcpy(payload + offset, field_b, field_b_size); offset += field_b_size; }
    if (field_c_size) { memcpy(payload + offset, field_c, field_c_size); }
    int sent = send_frame(REQUEST_SERVICE, payload, (uint32_t)payload_size);
    free(payload);
    if (!sent) return false;

    uint8_t header[4];
    if (worker_read_input(header, sizeof(header)) != 1) return false;
    uint32_t frame_size = decode_u32(header);
    if (frame_size < 9u || frame_size > KINEMIUM_WORKER_MAX_MESSAGE) return false;
    uint8_t *frame = (uint8_t *)malloc(frame_size);
    if (!frame) return false;
    int received = worker_read_input(frame, frame_size);
    if (received != 1 || frame[0] != RESPONSE_SERVICE) {
        free(frame);
        return false;
    }
    uint32_t status = decode_u32(frame + 1u);
    uint32_t body_size = decode_u32(frame + 5u);
    if (body_size != frame_size - 9u || body_size > response_capacity) {
        free(frame);
        return false;
    }
    *response_size = body_size;
    if (body_size) memcpy(response, frame + 9u, body_size);
    free(frame);
    return status == 0;
}

static bool KINEMIUM_WORKER_CALL worker_log_write(const char *level, const char *message) {
    if (!level || !message) return false;
    size_t level_size = worker_bounded_length(level, 17u);
    size_t message_size = worker_bounded_length(message, 4097u);
    if (!level_size || level_size > 16u || message_size > 4096u) return false;
    uint32_t response_size = 0;
    return worker_service_request(1u, level, (uint32_t)level_size,
        message, (uint32_t)message_size, NULL, 0, NULL, 0, &response_size);
}

static bool KINEMIUM_WORKER_CALL worker_filesystem_read(
    const char *name, uint8_t *output, uint32_t capacity, uint32_t *size) {
    if (!name) return false;
    size_t name_size = worker_bounded_length(name, 129u);
    if (!name_size || name_size > 128u) return false;
    return worker_service_request(2u, name, (uint32_t)name_size,
        NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_filesystem_write(
    const char *name, const uint8_t *data, uint32_t size) {
    if (!name || (!data && size) || size > KINEMIUM_WORKER_MAX_SERVICE_BODY) return false;
    size_t name_size = worker_bounded_length(name, 129u);
    if (!name_size || name_size > 128u) return false;
    uint32_t response_size = 0;
    return worker_service_request(3u, name, (uint32_t)name_size,
        data, size, NULL, 0, NULL, 0, &response_size);
}

static bool KINEMIUM_WORKER_CALL worker_filesystem_delete(const char *name) {
    if (!name) return false;
    size_t name_size = worker_bounded_length(name, 129u);
    if (!name_size || name_size > 128u) return false;
    uint32_t response_size = 0;
    return worker_service_request(4u, name, (uint32_t)name_size,
        NULL, 0, NULL, 0, NULL, 0, &response_size);
}

static bool KINEMIUM_WORKER_CALL worker_datastore_get(
    const char *store, const char *key, uint8_t *output,
    uint32_t capacity, uint32_t *size) {
    if (!store || !key) return false;
    size_t store_size = worker_bounded_length(store, 65u);
    size_t key_size = worker_bounded_length(key, 257u);
    if (!store_size || store_size > 64u || !key_size || key_size > 256u) return false;
    return worker_service_request(5u, store, (uint32_t)store_size,
        key, (uint32_t)key_size, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_datastore_set(
    const char *store, const char *key, const char *json_value) {
    if (!store || !key || !json_value) return false;
    size_t store_size = worker_bounded_length(store, 65u);
    size_t key_size = worker_bounded_length(key, 257u);
    size_t value_size = worker_bounded_length(json_value, KINEMIUM_WORKER_MAX_SERVICE_BODY + 1u);
    if (!store_size || store_size > 64u || !key_size || key_size > 256u ||
        value_size > KINEMIUM_WORKER_MAX_SERVICE_BODY) return false;
    uint32_t response_size = 0;
    return worker_service_request(6u, store, (uint32_t)store_size,
        key, (uint32_t)key_size, json_value, (uint32_t)value_size,
        NULL, 0, &response_size);
}

static bool KINEMIUM_WORKER_CALL worker_asset_read(
    const char *uri, uint8_t *output, uint32_t capacity, uint32_t *size) {
    if (!uri) return false;
    size_t uri_size = worker_bounded_length(uri, 8193u);
    if (!uri_size || uri_size > 8192u) return false;
    return worker_service_request(7u, uri, (uint32_t)uri_size,
        NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_input_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(8u, NULL, 0, NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_workspace_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(9u, NULL, 0, NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_gui_selection_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(10u, NULL, 0, NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_physics_raycast(
    const double origin[3], const double direction[3],
    Kinemium_WorkerRaycastResult *result) {
    if (!origin || !direction || !result) return false;
    uint8_t response[53];
    uint32_t response_size = 0;
    if (!worker_service_request(11u, origin, 24u, direction, 24u,
        NULL, 0, response, sizeof(response), &response_size) || response_size != sizeof(response)) {
        return false;
    }
    result->hit = response[0] != 0;
    memcpy(result->position, response + 1u, 24u);
    memcpy(result->normal, response + 25u, 24u);
    result->material = (int32_t)decode_u32(response + 49u);
    return true;
}

static bool KINEMIUM_WORKER_CALL worker_camera_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(12u, NULL, 0, NULL, 0, NULL, 0,
        output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_lighting_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(13u, NULL, 0, NULL, 0, NULL, 0,
        output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_collection_has_tag(
    const char *tag, uint8_t *output, uint32_t capacity, uint32_t *size) {
    if (!tag) return false;
    size_t tag_size = worker_bounded_length(tag, 101u);
    if (!tag_size || tag_size > 100u) return false;
    return worker_service_request(14u, tag, (uint32_t)tag_size,
        NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_terrain_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(15u, NULL, 0, NULL, 0, NULL, 0,
        output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_audio_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(16u, NULL, 0, NULL, 0, NULL, 0,
        output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_instance_snapshot(
    uint8_t *output, uint32_t capacity, uint32_t *size) {
    return worker_service_request(17u, NULL, 0, NULL, 0, NULL, 0,
        output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_settings_get(
    const char *key, uint8_t *output, uint32_t capacity, uint32_t *size) {
    if (!key) return false;
    size_t key_size = worker_bounded_length(key, 65u);
    if (!key_size || key_size > 64u) return false;
    return worker_service_request(18u, key, (uint32_t)key_size,
        NULL, 0, NULL, 0, output, capacity, size);
}

static bool KINEMIUM_WORKER_CALL worker_settings_set(
    const char *key, const char *json_value) {
    if (!key || !json_value) return false;
    size_t key_size = worker_bounded_length(key, 65u);
    size_t value_size = worker_bounded_length(json_value, 8193u);
    if (!key_size || key_size > 64u || !value_size || value_size > 8192u) return false;
    uint32_t response_size = 0;
    return worker_service_request(19u, key, (uint32_t)key_size,
        json_value, (uint32_t)value_size, NULL, 0, NULL, 0, &response_size);
}

static const Kinemium_WorkerServiceApi worker_service_api = {
    sizeof(Kinemium_WorkerServiceApi),
    worker_http_request,
    worker_log_write,
    worker_filesystem_read,
    worker_filesystem_write,
    worker_filesystem_delete,
    worker_datastore_get,
    worker_datastore_set,
    worker_asset_read,
    worker_input_snapshot,
    worker_workspace_snapshot,
    worker_gui_selection_snapshot,
    worker_physics_raycast,
    worker_camera_snapshot,
    worker_lighting_snapshot,
    worker_collection_has_tag,
    worker_terrain_snapshot,
    worker_audio_snapshot,
    worker_instance_snapshot,
    worker_settings_get,
    worker_settings_set
};

static int run_plugin(Kinemium_WorkerPluginEntryFn entry) {
    const Kinemium_WorkerPluginDesc *desc = entry();
    if (!desc || desc->size < (uint32_t)offsetof(Kinemium_WorkerPluginDesc, set_service_api) ||
        desc->abi_major != KINEMIUM_WORKER_ABI_MAJOR ||
        desc->abi_minor > KINEMIUM_WORKER_ABI_MINOR ||
        !desc->name || !desc->start || !desc->update) {
        send_error("invalid or unsupported worker ABI descriptor");
        return 70;
    }

    const char *name_end = (const char *)memchr(desc->name, '\0', 129u);
    if (!name_end || name_end == desc->name) {
        send_error("invalid worker plugin name");
        return 70;
    }
    if (!desc->start()) {
        send_error("worker start callback failed");
        return 70;
    }
    if (desc->abi_minor >= 1u &&
        desc->size >= (uint32_t)offsetof(Kinemium_WorkerPluginDesc, set_service_api) +
                      (uint32_t)sizeof(desc->set_service_api) &&
        desc->set_service_api) {
                                                                         
                                                                            
        desc->set_service_api(&worker_service_api);
    }

    int result = 0;
    uint8_t *frame = NULL;
    uint8_t *output = NULL;
    if (!send_frame(RESPONSE_READY, (const uint8_t *)desc->name,
                    (uint32_t)(name_end - desc->name))) {
        result = 74;
        goto cleanup;
    }

    frame = (uint8_t *)malloc(KINEMIUM_WORKER_MAX_MESSAGE);
    output = (uint8_t *)malloc(KINEMIUM_WORKER_MAX_MESSAGE);
    if (!frame || !output) {
        result = 71;
        goto cleanup;
    }

    for (;;) {
        uint8_t header[4];
#if defined(_WIN32)
        int hr = read_all(0, header, sizeof(header));
#else
        int hr = read_all(INPUT_FD, header, sizeof(header));
#endif
        if (hr == 0) break;
        if (hr < 0) {
            result = 74;
            break;
        }

        uint32_t size = decode_u32(header);
        if (size == 0 || size > KINEMIUM_WORKER_MAX_MESSAGE) {
            send_error("invalid worker frame length");
            result = 65;
            break;
        }
#if defined(_WIN32)
        if (read_all(0, frame, size) != 1) {
#else
        if (read_all(INPUT_FD, frame, size) != 1) {
#endif
            result = 74;
            break;
        }

        if (frame[0] == 0x02u) {
            if (size != 1u) {
                send_error("invalid shutdown frame");
                result = 65;
            } else {
                (void)send_frame(RESPONSE_STOPPED, NULL, 0);
            }
            break;
        }
        if (frame[0] != 0x01u || size < 1u + sizeof(double)) {
            send_error("unknown worker message or truncated update");
            result = 65;
            break;
        }

        double delta = 0.0;
        memcpy(&delta, frame + 1u, sizeof(delta));
        if (!(delta >= 0.0 && delta <= 10.0)) {
            send_error("update delta outside accepted range");
            result = 65;
            break;
        }

        uint32_t output_size = 0;
        if (!desc->update(delta, frame + 1u + sizeof(double),
                          size - 1u - (uint32_t)sizeof(double),
                          output, KINEMIUM_WORKER_MAX_MESSAGE - 1u,
                          &output_size)) {
            send_error("worker update callback failed");
            result = 70;
            break;
        }
        if (output_size > KINEMIUM_WORKER_MAX_MESSAGE - 1u) {
            send_error("worker response exceeds limit");
            result = 65;
            break;
        }
        if (!send_frame(RESPONSE_UPDATE, output, output_size)) {
            result = 74;
            break;
        }
    }

cleanup:
    free(frame);
    free(output);
                                                                          
                                                                         
    if (desc->stop) desc->stop();
    return result;
}

#if defined(__linux__)
#define DENY_NR(nr) \
    BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, (uint32_t)(nr), 0, 1), \
    BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (EPERM & SECCOMP_RET_DATA))

#define ADD_INSN(instruction) do { \
    if (n >= sizeof(f) / sizeof(f[0])) return 0; \
    f[n++] = (struct sock_filter) instruction; \
} while (0)

#define ADD_DENY(nr) do { \
    if (n + 2u > sizeof(f) / sizeof(f[0])) return 0; \
    struct sock_filter x[] = { DENY_NR(nr) }; \
    memcpy(&f[n], x, sizeof(x)); \
    n += sizeof(x) / sizeof(x[0]); \
} while (0)

static int install_filter(int strict) {
    struct sock_filter f[256];
    size_t n = 0;

    ADD_INSN(BPF_STMT(BPF_LD | BPF_W | BPF_ABS,
        (uint32_t)offsetof(struct seccomp_data, arch)));
#if defined(__x86_64__)
    ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_X86_64, 1, 0));
#elif defined(__aarch64__)
    ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_AARCH64, 1, 0));
#else
    return 0;
#endif
    ADD_INSN(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS));
    ADD_INSN(BPF_STMT(BPF_LD | BPF_W | BPF_ABS,
        (uint32_t)offsetof(struct seccomp_data, nr)));

#if defined(__x86_64__)
#  ifndef __X32_SYSCALL_BIT
#    define __X32_SYSCALL_BIT 0x40000000u
#  endif
                                                                           
                                                                               
    ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, __X32_SYSCALL_BIT, 0, 1));
    ADD_INSN(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS));
#endif

#ifdef __NR_ptrace
    ADD_DENY(__NR_ptrace);
#endif
#ifdef __NR_process_vm_readv
    ADD_DENY(__NR_process_vm_readv);
#endif
#ifdef __NR_process_vm_writev
    ADD_DENY(__NR_process_vm_writev);
#endif
#ifdef __NR_pidfd_getfd
    ADD_DENY(__NR_pidfd_getfd);
#endif
#ifdef __NR_pidfd_open
    ADD_DENY(__NR_pidfd_open);
#endif
#ifdef __NR_pidfd_send_signal
    ADD_DENY(__NR_pidfd_send_signal);
#endif
#ifdef __NR_io_uring_setup
    ADD_DENY(__NR_io_uring_setup);
#endif
#ifdef __NR_io_uring_enter
    ADD_DENY(__NR_io_uring_enter);
#endif
#ifdef __NR_io_uring_register
    ADD_DENY(__NR_io_uring_register);
#endif
#ifdef __NR_bpf
    ADD_DENY(__NR_bpf);
#endif
#ifdef __NR_perf_event_open
    ADD_DENY(__NR_perf_event_open);
#endif
#ifdef __NR_userfaultfd
    ADD_DENY(__NR_userfaultfd);
#endif
#ifdef __NR_memfd_secret
    ADD_DENY(__NR_memfd_secret);
#endif
#ifdef __NR_keyctl
    ADD_DENY(__NR_keyctl);
#endif
#ifdef __NR_add_key
    ADD_DENY(__NR_add_key);
#endif
#ifdef __NR_request_key
    ADD_DENY(__NR_request_key);
#endif
#ifdef __NR_open_by_handle_at
    ADD_DENY(__NR_open_by_handle_at);
#endif
#ifdef __NR_name_to_handle_at
    ADD_DENY(__NR_name_to_handle_at);
#endif
#ifdef __NR_socket
    ADD_DENY(__NR_socket);
#endif
#ifdef __NR_socketpair
    ADD_DENY(__NR_socketpair);
#endif
#ifdef __NR_connect
    ADD_DENY(__NR_connect);
#endif
#ifdef __NR_bind
    ADD_DENY(__NR_bind);
#endif
#ifdef __NR_listen
    ADD_DENY(__NR_listen);
#endif
#ifdef __NR_accept
    ADD_DENY(__NR_accept);
#endif
#ifdef __NR_accept4
    ADD_DENY(__NR_accept4);
#endif
#ifdef __NR_sendto
    ADD_DENY(__NR_sendto);
#endif
#ifdef __NR_sendmsg
    ADD_DENY(__NR_sendmsg);
#endif
#ifdef __NR_sendmmsg
    ADD_DENY(__NR_sendmmsg);
#endif
#ifdef __NR_recvfrom
    ADD_DENY(__NR_recvfrom);
#endif
#ifdef __NR_recvmsg
    ADD_DENY(__NR_recvmsg);
#endif
#ifdef __NR_recvmmsg
    ADD_DENY(__NR_recvmmsg);
#endif
#ifdef __NR_execve
    ADD_DENY(__NR_execve);
#endif
#ifdef __NR_execveat
    ADD_DENY(__NR_execveat);
#endif
#ifdef __NR_fork
    ADD_DENY(__NR_fork);
#endif
#ifdef __NR_vfork
    ADD_DENY(__NR_vfork);
#endif
#ifdef __NR_clone
    ADD_DENY(__NR_clone);
#endif
#ifdef __NR_clone3
    ADD_DENY(__NR_clone3);
#endif
#ifdef __NR_kill
    ADD_DENY(__NR_kill);
#endif
#ifdef __NR_tkill
    ADD_DENY(__NR_tkill);
#endif
#ifdef __NR_tgkill
    ADD_DENY(__NR_tgkill);
#endif
#ifdef __NR_unshare
    ADD_DENY(__NR_unshare);
#endif
#ifdef __NR_setns
    ADD_DENY(__NR_setns);
#endif
#ifdef __NR_mount
    ADD_DENY(__NR_mount);
#endif
#ifdef __NR_umount2
    ADD_DENY(__NR_umount2);
#endif
#ifdef __NR_reboot
    ADD_DENY(__NR_reboot);
#endif
#ifdef __NR_init_module
    ADD_DENY(__NR_init_module);
#endif
#ifdef __NR_finit_module
    ADD_DENY(__NR_finit_module);
#endif
#ifdef __NR_delete_module
    ADD_DENY(__NR_delete_module);
#endif
#ifdef __NR_kexec_load
    ADD_DENY(__NR_kexec_load);
#endif
#ifdef __NR_kexec_file_load
    ADD_DENY(__NR_kexec_file_load);
#endif
#ifdef __NR_setuid
    ADD_DENY(__NR_setuid);
#endif
#ifdef __NR_setgid
    ADD_DENY(__NR_setgid);
#endif
#ifdef __NR_setresuid
    ADD_DENY(__NR_setresuid);
#endif
#ifdef __NR_setresgid
    ADD_DENY(__NR_setresgid);
#endif
#ifdef __NR_setgroups
    ADD_DENY(__NR_setgroups);
#endif
#ifdef __NR_capset
    ADD_DENY(__NR_capset);
#endif
#ifdef __NR_personality
    ADD_DENY(__NR_personality);
#endif

    if (strict) {
#ifdef __NR_open
        ADD_DENY(__NR_open);
#endif
#ifdef __NR_openat
        ADD_DENY(__NR_openat);
#endif
#ifdef __NR_openat2
        ADD_DENY(__NR_openat2);
#endif
#ifdef __NR_creat
        ADD_DENY(__NR_creat);
#endif
#ifdef __NR_unlink
        ADD_DENY(__NR_unlink);
#endif
#ifdef __NR_unlinkat
        ADD_DENY(__NR_unlinkat);
#endif
#ifdef __NR_rename
        ADD_DENY(__NR_rename);
#endif
#ifdef __NR_renameat
        ADD_DENY(__NR_renameat);
#endif
#ifdef __NR_renameat2
        ADD_DENY(__NR_renameat2);
#endif
#ifdef __NR_mkdir
        ADD_DENY(__NR_mkdir);
#endif
#ifdef __NR_mkdirat
        ADD_DENY(__NR_mkdirat);
#endif
#ifdef __NR_rmdir
        ADD_DENY(__NR_rmdir);
#endif
#ifdef __NR_link
        ADD_DENY(__NR_link);
#endif
#ifdef __NR_linkat
        ADD_DENY(__NR_linkat);
#endif
#ifdef __NR_symlink
        ADD_DENY(__NR_symlink);
#endif
#ifdef __NR_symlinkat
        ADD_DENY(__NR_symlinkat);
#endif
#ifdef __NR_chmod
        ADD_DENY(__NR_chmod);
#endif
#ifdef __NR_fchmod
        ADD_DENY(__NR_fchmod);
#endif
#ifdef __NR_fchmodat
        ADD_DENY(__NR_fchmodat);
#endif
#ifdef __NR_prctl
        ADD_DENY(__NR_prctl);
#endif
#ifdef __NR_seccomp
        ADD_DENY(__NR_seccomp);
#endif
    }

    if (strict) {
#ifdef __NR_read
        ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, __NR_read, 0, 3));
        ADD_INSN(BPF_STMT(BPF_LD | BPF_W | BPF_ABS,
            (uint32_t)offsetof(struct seccomp_data, args)));
        ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, INPUT_FD, 1, 0));
        ADD_INSN(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM));
#endif
#ifdef __NR_write
        ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, __NR_write, 0, 3));
        ADD_INSN(BPF_STMT(BPF_LD | BPF_W | BPF_ABS,
            (uint32_t)offsetof(struct seccomp_data, args)));
        ADD_INSN(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, OUTPUT_FD, 1, 0));
        ADD_INSN(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM));
#endif
    }
    ADD_INSN(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));
#undef ADD_DENY
#undef ADD_INSN

    struct sock_fprog program = {(unsigned short)n, f};
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) return 0;
    return prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &program) == 0;
}

static int landlock_add_path(int ruleset_fd, const char *path, uint64_t access) {
    int path_fd = open(path, O_PATH | O_CLOEXEC | O_NOFOLLOW);
    if (path_fd < 0) return errno == ENOENT || errno == ENOTDIR;
    struct stat st;
    if (fstat(path_fd, &st) != 0) {
        close(path_fd);
        return 0;
    }
    struct landlock_path_beneath_attr rule = {
        .allowed_access = access,
        .parent_fd = path_fd,
    };
    int result = (int)syscall(__NR_landlock_add_rule, ruleset_fd,
                              LANDLOCK_RULE_PATH_BENEATH, &rule, 0);
    close(path_fd);
    return result == 0;
}

static int install_landlock(const char *plugin_path) {
#if defined(__NR_landlock_create_ruleset) && defined(__NR_landlock_add_rule) && defined(__NR_landlock_restrict_self)
    int abi = (int)syscall(__NR_landlock_create_ruleset, NULL, 0,
                           LANDLOCK_CREATE_RULESET_VERSION);
    if (abi < 1) return 0;

    uint64_t handled = LANDLOCK_ACCESS_FS_EXECUTE |
                       LANDLOCK_ACCESS_FS_READ_FILE |
                       LANDLOCK_ACCESS_FS_READ_DIR |
                       LANDLOCK_ACCESS_FS_WRITE_FILE |
                       LANDLOCK_ACCESS_FS_REMOVE_DIR |
                       LANDLOCK_ACCESS_FS_REMOVE_FILE |
                       LANDLOCK_ACCESS_FS_MAKE_CHAR |
                       LANDLOCK_ACCESS_FS_MAKE_DIR |
                       LANDLOCK_ACCESS_FS_MAKE_REG |
                       LANDLOCK_ACCESS_FS_MAKE_SOCK |
                       LANDLOCK_ACCESS_FS_MAKE_FIFO |
                       LANDLOCK_ACCESS_FS_MAKE_BLOCK |
                       LANDLOCK_ACCESS_FS_MAKE_SYM;
#ifdef LANDLOCK_ACCESS_FS_REFER
    if (abi >= 2) handled |= LANDLOCK_ACCESS_FS_REFER;
#endif
#ifdef LANDLOCK_ACCESS_FS_TRUNCATE
    if (abi >= 3) handled |= LANDLOCK_ACCESS_FS_TRUNCATE;
#endif

    struct landlock_ruleset_attr ruleset = {.handled_access_fs = handled};
    int ruleset_fd = (int)syscall(__NR_landlock_create_ruleset,
                                  &ruleset, sizeof(ruleset), 0);
    if (ruleset_fd < 0) return 0;

    const uint64_t read_execute = LANDLOCK_ACCESS_FS_READ_FILE |
                                  LANDLOCK_ACCESS_FS_READ_DIR |
                                  LANDLOCK_ACCESS_FS_EXECUTE;
    char *plugin_dir = strdup(plugin_path);
    if (!plugin_dir) {
        close(ruleset_fd);
        return 0;
    }
    char *slash = strrchr(plugin_dir, '/');
    if (!slash) {
        free(plugin_dir);
        close(ruleset_fd);
        return 0;
    }
    if (slash == plugin_dir) slash[1] = 0;
    else *slash = 0;

    char *resolved_dir = realpath(plugin_dir, NULL);
    struct stat plugin_stat;
    int ok = resolved_dir != NULL &&
             strcmp(resolved_dir, plugin_dir) == 0 &&
             lstat(plugin_path, &plugin_stat) == 0 &&
             S_ISREG(plugin_stat.st_mode) &&
             landlock_add_path(ruleset_fd, plugin_dir, read_execute);
    free(resolved_dir);
    free(plugin_dir);

    const char *system_dirs[] = {
        "/usr/lib", "/lib", "/usr/lib64", "/lib64", "/usr/local/lib"
    };
    for (size_t i = 0; ok && i < sizeof(system_dirs) / sizeof(system_dirs[0]); ++i) {
        char *resolved_system_dir = realpath(system_dirs[i], NULL);
        if (resolved_system_dir) {
            ok = landlock_add_path(ruleset_fd, resolved_system_dir, read_execute);
            free(resolved_system_dir);
        }
    }

    if (ok) {
        char *resolved_cache = realpath("/etc/ld.so.cache", NULL);
        if (resolved_cache) {
            ok = landlock_add_path(ruleset_fd, resolved_cache,
                                   LANDLOCK_ACCESS_FS_READ_FILE);
            free(resolved_cache);
        }
    }

    if (ok && prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) ok = 0;
    if (ok && syscall(__NR_landlock_restrict_self, ruleset_fd, 0) != 0) ok = 0;
    close(ruleset_fd);
    return ok;
#else
    (void)plugin_path;
    return 0;
#endif
}

static int close_inherited_descriptors(void) {
#ifdef __NR_close_range
    if (syscall(__NR_close_range, 5u, ~0u, 0u) == 0) return 1;
    if (errno != ENOSYS && errno != EINVAL) return 0;
#endif
    struct rlimit limit;
    if (getrlimit(RLIMIT_NOFILE, &limit) != 0) return 0;
    rlim_t maximum = limit.rlim_max;
    if (maximum == RLIM_INFINITY || maximum > 1048576u) return 0;
    for (int fd = 5; (rlim_t)fd < maximum; ++fd) close(fd);
    return 1;
}

static int setup_linux_ipc(void) {
    if (dup2(STDIN_FILENO, INPUT_FD) < 0 ||
        dup2(STDOUT_FILENO, OUTPUT_FD) < 0) return 0;
    close(STDIN_FILENO);
    close(STDOUT_FILENO);
    close(STDERR_FILENO);
    if (!close_inherited_descriptors()) return 0;

    struct rlimit nofile = {5, 5};
    struct rlimit core = {0, 0};
    struct rlimit address_space = {WORKER_MEMORY_LIMIT, WORKER_MEMORY_LIMIT};
    struct rlimit cpu = {WORKER_MAX_CPU_SECONDS, WORKER_MAX_CPU_SECONDS};
    struct rlimit file_size = {0, 0};
    return setrlimit(RLIMIT_NOFILE, &nofile) == 0 &&
           setrlimit(RLIMIT_CORE, &core) == 0 &&
           setrlimit(RLIMIT_AS, &address_space) == 0 &&
           setrlimit(RLIMIT_CPU, &cpu) == 0 &&
           setrlimit(RLIMIT_FSIZE, &file_size) == 0;
}

static int install_linux_sandbox(const char *plugin_path) {
    if (prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0) != 0 || getppid() == 1) return 0;
    if (prctl(PR_SET_DUMPABLE, 0, 0, 0, 0) != 0) return 0;
    if (!install_landlock(plugin_path)) return 0;
    if (!install_filter(0)) return 0;
    return 1;
}
#endif                

#if defined(__APPLE__)
static char *canonical_plugin_path(const char *plugin_path) {
    struct stat link_stat;
    if (lstat(plugin_path, &link_stat) != 0 ||
        S_ISLNK(link_stat.st_mode) || !S_ISREG(link_stat.st_mode)) return NULL;
    return realpath(plugin_path, NULL);
}

static char *sandbox_escape_path(const char *path) {
    size_t length = strlen(path);
    if (length > (SIZE_MAX - 1u) / 2u) return NULL;
    char *escaped = (char *)malloc(length * 2u + 1u);
    if (!escaped) return NULL;
    size_t out = 0;
    for (size_t i = 0; i < length; ++i) {
        unsigned char c = (unsigned char)path[i];
        if (c < 0x20u || c == 0x7fu) {
            free(escaped);
            return NULL;
        }
        if (c == '\\' || c == '"') escaped[out++] = '\\';
        escaped[out++] = (char)c;
    }
    escaped[out] = '\0';
    return escaped;
}

static int set_macos_address_space_limit(void) {
                                                                               
                                                                              
                                                                                        
    mach_task_basic_info_data_t info;
    mach_msg_type_number_t count = MACH_TASK_BASIC_INFO_COUNT;
    kern_return_t status = task_info(
        mach_task_self(), MACH_TASK_BASIC_INFO,
        (task_info_t)&info, &count);
    if (status != KERN_SUCCESS || count != MACH_TASK_BASIC_INFO_COUNT) return 0;
    if (info.virtual_size > (mach_vm_size_t)RLIM_INFINITY -
                            (mach_vm_size_t)WORKER_MEMORY_LIMIT) return 0;

    rlim_t limit = (rlim_t)info.virtual_size + (rlim_t)WORKER_MEMORY_LIMIT;
    struct rlimit address_space = {limit, limit};
    return setrlimit(RLIMIT_AS, &address_space) == 0;
}

static int setup_macos_ipc(void) {
    if (dup2(STDIN_FILENO, INPUT_FD) < 0 ||
        dup2(STDOUT_FILENO, OUTPUT_FD) < 0) return 0;
    close(STDIN_FILENO);
    close(STDOUT_FILENO);
    close(STDERR_FILENO);
    struct rlimit inherited_nofile;
    if (getrlimit(RLIMIT_NOFILE, &inherited_nofile) != 0) return 0;
    rlim_t max_fd = inherited_nofile.rlim_cur;
    if (max_fd == RLIM_INFINITY) {
        long open_max = sysconf(_SC_OPEN_MAX);
        if (open_max < 0) return 0;
        max_fd = (rlim_t)open_max;
    }
    if (max_fd > (rlim_t)INT_MAX) max_fd = (rlim_t)INT_MAX;
    for (int fd = 5; (rlim_t)fd < max_fd; ++fd) {
        (void)close(fd);
    }

    struct rlimit nofile = {5, 5};
    struct rlimit core = {0, 0};
    struct rlimit cpu = {WORKER_MAX_CPU_SECONDS, WORKER_MAX_CPU_SECONDS};
    struct rlimit file_size = {0, 0};
    return setrlimit(RLIMIT_NOFILE, &nofile) == 0 &&
           setrlimit(RLIMIT_CORE, &core) == 0 &&
           set_macos_address_space_limit() &&
           setrlimit(RLIMIT_CPU, &cpu) == 0 &&
           setrlimit(RLIMIT_FSIZE, &file_size) == 0;
}

static int install_macos_sandbox(const char *plugin_path) {
    char *plugin_dir = strdup(plugin_path);
    if (!plugin_dir) return 0;
    char *slash = strrchr(plugin_dir, '/');
    if (!slash) {
        free(plugin_dir);
        return 0;
    }
    if (slash == plugin_dir) slash[1] = '\0';
    else *slash = '\0';

    char *escaped_dir = sandbox_escape_path(plugin_dir);
    free(plugin_dir);
    if (!escaped_dir) return 0;

    const char *format =
        "(version 1)\n"
        "(deny default)\n"
        "(allow file-read*"
        " (subpath \"/System\")"
        " (subpath \"/usr/lib\")"
        " (subpath \"/usr/share\")"
        " (subpath \"/Library/Frameworks\")"
        " (subpath \"/usr/local/lib\")"
        " (subpath \"/opt/homebrew/lib\")"
        " (subpath \"/private/var/db/dyld\")"
        " (subpath \"/dev\")"
        " (subpath \"%s\"))\n"
        "(allow file-read-metadata)\n"
        "(allow sysctl-read)\n"
        "(allow process-info* (target self))\n"
        "(allow ipc-posix-shm)\n"
        "(allow mach-lookup (global-name \"com.apple.system.logger\"))\n"
        "(allow signal (target self))\n"
        "(deny file-write*)\n"
        "(deny network*)\n"
        "(deny process-fork)\n"
        "(deny process-exec)\n";

    int needed = snprintf(NULL, 0, format, escaped_dir);
    if (needed < 0) {
        free(escaped_dir);
        return 0;
    }
    char *profile = (char *)malloc((size_t)needed + 1u);
    if (!profile) {
        free(escaped_dir);
        return 0;
    }
    (void)snprintf(profile, (size_t)needed + 1u, format, escaped_dir);
    free(escaped_dir);

    char *sandbox_error = NULL;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    int status = sandbox_init(profile, 0, &sandbox_error);
    if (sandbox_error) sandbox_free_error(sandbox_error);
#pragma clang diagnostic pop
    free(profile);
    return status == 0;
}
#endif                

#if defined(_WIN32)
static int setup_windows_ipc(void) {
    HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
    HANDLE output = GetStdHandle(STD_OUTPUT_HANDLE);
    if (!input || input == INVALID_HANDLE_VALUE ||
        !output || output == INVALID_HANDLE_VALUE) return 0;

    if (!DuplicateHandle(GetCurrentProcess(), input, GetCurrentProcess(),
                         &worker_input, 0, FALSE, DUPLICATE_SAME_ACCESS) ||
        !DuplicateHandle(GetCurrentProcess(), output, GetCurrentProcess(),
                         &worker_output, 0, FALSE, DUPLICATE_SAME_ACCESS)) {
        if (worker_input && worker_input != INVALID_HANDLE_VALUE) CloseHandle(worker_input);
        if (worker_output && worker_output != INVALID_HANDLE_VALUE) CloseHandle(worker_output);
        worker_input = worker_output = INVALID_HANDLE_VALUE;
        return 0;
    }
    (void)SetHandleInformation(worker_input, HANDLE_FLAG_INHERIT, 0);
    (void)SetHandleInformation(worker_output, HANDLE_FLAG_INHERIT, 0);
    (void)SetStdHandle(STD_INPUT_HANDLE, INVALID_HANDLE_VALUE);
    (void)SetStdHandle(STD_OUTPUT_HANDLE, INVALID_HANDLE_VALUE);
    (void)SetStdHandle(STD_ERROR_HANDLE, INVALID_HANDLE_VALUE);
                                                                         
                                                                              
    (void)_close(0);
    (void)_close(1);
    (void)_close(2);
    return 1;
}

static int windows_sandbox_failure(const char *operation) {
    DWORD error = GetLastError();
    char message[256];
    (void)snprintf(message, sizeof(message),
                   "Windows worker sandbox: %s failed (Win32 error %lu)",
                   operation, (unsigned long)error);
    send_error(message);
    return 0;
}

                                                                           
                                                                                 
                                                                                
#define ENSURE_WINDOWS_MITIGATION(policy, desired, type, condition, operation) \
    do { \
        if (!SetProcessMitigationPolicy((policy), &(desired), sizeof(desired))) { \
            DWORD mitigation_error = GetLastError(); \
            type current = {0}; \
            if (!GetProcessMitigationPolicy(GetCurrentProcess(), (policy), \
                                            &current, sizeof(current))) { \
                return windows_sandbox_failure(operation " (query)"); \
            } \
            if (!(condition)) { \
                SetLastError(mitigation_error); \
                return windows_sandbox_failure(operation " (not already enforced)"); \
            } \
        } \
    } while (0)

static int set_low_integrity(void) {
    HANDLE token = NULL;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_ADJUST_DEFAULT | TOKEN_QUERY, &token)) {
        return windows_sandbox_failure("OpenProcessToken");
    }

    BYTE sid_buffer[SECURITY_MAX_SID_SIZE];
    DWORD sid_size = sizeof(sid_buffer);
    if (!CreateWellKnownSid(WinLowLabelSid, NULL, sid_buffer, &sid_size)) {
        DWORD error = GetLastError();
        CloseHandle(token);
        SetLastError(error);
        return windows_sandbox_failure("CreateWellKnownSid(WinLowLabelSid)");
    }

    TOKEN_MANDATORY_LABEL label;
    ZeroMemory(&label, sizeof(label));
    label.Label.Sid = (PSID)sid_buffer;
    label.Label.Attributes = SE_GROUP_INTEGRITY;
    DWORD label_size = (DWORD)(sizeof(label) + GetLengthSid((PSID)sid_buffer));
    if (!SetTokenInformation(token, TokenIntegrityLevel, &label, label_size)) {
        DWORD error = GetLastError();
        CloseHandle(token);
        SetLastError(error);
        return windows_sandbox_failure("SetTokenInformation(TokenIntegrityLevel)");
    }
    CloseHandle(token);
    return 1;
}

static int install_windows_sandbox(void) {
    if (!SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32 |
                                  LOAD_LIBRARY_SEARCH_USER_DIRS)) {
        return windows_sandbox_failure("SetDefaultDllDirectories");
    }

    PROCESS_MITIGATION_DEP_POLICY dep = {0};
    dep.Enable = 1;
    dep.Permanent = 1;
    ENSURE_WINDOWS_MITIGATION(
        ProcessDEPPolicy, dep, PROCESS_MITIGATION_DEP_POLICY,
        current.Enable && current.Permanent, "ProcessDEPPolicy");

                                                                           
                                                                             
                                                                          
    PROCESS_MITIGATION_ASLR_POLICY current_aslr = {0};
    if (!GetProcessMitigationPolicy(GetCurrentProcess(), ProcessASLRPolicy,
                                    &current_aslr, sizeof(current_aslr))) {
        return windows_sandbox_failure("ProcessASLRPolicy (query)");
    }
    if (!current_aslr.EnableBottomUpRandomization || !current_aslr.EnableHighEntropy) {
        SetLastError(ERROR_INVALID_PARAMETER);
        return windows_sandbox_failure(
            "ProcessASLRPolicy (bottom-up/high-entropy ASLR must be enabled in the worker image)");
    }

    PROCESS_MITIGATION_ASLR_POLICY aslr = {0};
    aslr.EnableForceRelocateImages = 1;
    aslr.DisallowStrippedImages = 1;
                                                                            
                                                                          
                                                                            
                                                                         
    if (!SetProcessMitigationPolicy(ProcessASLRPolicy, &aslr, sizeof(aslr))) {
        DWORD mitigation_error = GetLastError();
        if (mitigation_error != ERROR_ACCESS_DENIED) {
            PROCESS_MITIGATION_ASLR_POLICY current = {0};
            if (!GetProcessMitigationPolicy(GetCurrentProcess(), ProcessASLRPolicy,
                                            &current, sizeof(current))) {
                return windows_sandbox_failure("ProcessASLRPolicy (query)");
            }
            if (!(current.EnableForceRelocateImages && current.DisallowStrippedImages)) {
                SetLastError(mitigation_error);
                return windows_sandbox_failure("ProcessASLRPolicy (not already enforced)");
            }
        }
    }

    PROCESS_MITIGATION_CHILD_PROCESS_POLICY child = {0};
    child.NoChildProcessCreation = 1;
    ENSURE_WINDOWS_MITIGATION(
        ProcessChildProcessPolicy, child, PROCESS_MITIGATION_CHILD_PROCESS_POLICY,
        current.NoChildProcessCreation, "ProcessChildProcessPolicy");

    PROCESS_MITIGATION_IMAGE_LOAD_POLICY image_load = {0};
    image_load.NoRemoteImages = 1;
    image_load.NoLowMandatoryLabelImages = 1;
    image_load.PreferSystem32Images = 1;
    ENSURE_WINDOWS_MITIGATION(
        ProcessImageLoadPolicy, image_load, PROCESS_MITIGATION_IMAGE_LOAD_POLICY,
        current.NoRemoteImages && current.NoLowMandatoryLabelImages &&
        current.PreferSystem32Images, "ProcessImageLoadPolicy");

    PROCESS_MITIGATION_EXTENSION_POINT_DISABLE_POLICY extension_points = {0};
    extension_points.DisableExtensionPoints = 1;
    ENSURE_WINDOWS_MITIGATION(
        ProcessExtensionPointDisablePolicy, extension_points,
        PROCESS_MITIGATION_EXTENSION_POINT_DISABLE_POLICY,
        current.DisableExtensionPoints, "ProcessExtensionPointDisablePolicy");

    PROCESS_MITIGATION_STRICT_HANDLE_CHECK_POLICY handles = {0};
    handles.RaiseExceptionOnInvalidHandleReference = 1;
    handles.HandleExceptionsPermanentlyEnabled = 1;
    ENSURE_WINDOWS_MITIGATION(
        ProcessStrictHandleCheckPolicy, handles,
        PROCESS_MITIGATION_STRICT_HANDLE_CHECK_POLICY,
        current.RaiseExceptionOnInvalidHandleReference &&
        current.HandleExceptionsPermanentlyEnabled, "ProcessStrictHandleCheckPolicy");

    HANDLE job = CreateJobObjectW(NULL, NULL);
    if (!job) return windows_sandbox_failure("CreateJobObjectW");
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits;
    ZeroMemory(&limits, sizeof(limits));
    limits.BasicLimitInformation.LimitFlags =
        JOB_OBJECT_LIMIT_ACTIVE_PROCESS |
        JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE |
        JOB_OBJECT_LIMIT_DIE_ON_UNHANDLED_EXCEPTION |
        JOB_OBJECT_LIMIT_PROCESS_MEMORY;
    limits.BasicLimitInformation.ActiveProcessLimit = 1;
    limits.ProcessMemoryLimit = (SIZE_T)WORKER_MEMORY_LIMIT;
    if (!SetInformationJobObject(job, JobObjectExtendedLimitInformation,
                                 &limits, sizeof(limits))) {
        DWORD error = GetLastError();
        CloseHandle(job);
        SetLastError(error);
        return windows_sandbox_failure("SetInformationJobObject");
    }
    if (!AssignProcessToJobObject(job, GetCurrentProcess())) {
        DWORD error = GetLastError();
        CloseHandle(job);
        SetLastError(error);
        return windows_sandbox_failure("AssignProcessToJobObject");
    }
    worker_job = job;

                                                                             
                                                                                    
                                                                                
    return set_low_integrity();
}

#undef ENSURE_WINDOWS_MITIGATION

static wchar_t *canonical_windows_plugin_path(const wchar_t *plugin_path) {
    HANDLE file = CreateFileW(plugin_path, FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
        OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    if (file == INVALID_HANDLE_VALUE) return NULL;

    FILE_ATTRIBUTE_TAG_INFO tag;
    if (!GetFileInformationByHandleEx(file, FileAttributeTagInfo,
                                       &tag, sizeof(tag)) ||
        (tag.FileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT))) {
        CloseHandle(file);
        return NULL;
    }

    DWORD needed = GetFinalPathNameByHandleW(file, NULL, 0,
                                             FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
    if (needed == 0 || needed > 32767u) {
        CloseHandle(file);
        return NULL;
    }
    wchar_t *resolved = (wchar_t *)calloc((size_t)needed + 1u, sizeof(wchar_t));
    if (!resolved) {
        CloseHandle(file);
        return NULL;
    }
    DWORD written = GetFinalPathNameByHandleW(file, resolved, needed + 1u,
                                              FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
    CloseHandle(file);
    if (written == 0 || written > needed) {
        free(resolved);
        return NULL;
    }

    size_t length = wcslen(resolved);
    if (length < 4u || _wcsicmp(resolved + length - 4u, L".dll") != 0) {
        free(resolved);
        return NULL;
    }
    return resolved;
}

static HMODULE load_windows_plugin(const wchar_t *plugin_path) {
    return LoadLibraryExW(plugin_path, NULL,
        LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
}
#endif             

#if defined(__linux__) || defined(__APPLE__)
static int valid_posix_plugin_path(const char *path) {
    return path && path[0] == '/' && !strchr(path, '\n') && !strchr(path, '\r');
}
#endif

#if defined(__linux__)
int main(int argc, char **argv) {
    if (argc != 3 || strcmp(argv[1], "--plugin") != 0 ||
        !valid_posix_plugin_path(argv[2])) {
        fputs("usage: kinemium-native-plugin-worker --plugin /absolute/path/plugin.so\n", stderr);
        return 64;
    }
    if (!setup_linux_ipc()) return 70;
    if (!install_linux_sandbox(argv[2])) {
        send_error("Landlock or seccomp worker sandbox is unavailable or could not be installed");
        return 78;
    }

    void *library = dlopen(argv[2], RTLD_NOW | RTLD_LOCAL);
    if (!library) {
        const char *error = dlerror();
        send_error(error ? error : "dlopen failed");
        return 70;
    }
    Kinemium_WorkerPluginEntryFn entry =
        (Kinemium_WorkerPluginEntryFn)dlsym(library, "Kinemium_WorkerPluginEntry");
    if (!entry) {
        send_error("missing Kinemium_WorkerPluginEntry");
        dlclose(library);
        return 70;
    }

    struct rlimit nofile = {5, 5};
    if (setrlimit(RLIMIT_NOFILE, &nofile) != 0 || !install_filter(1)) {
        send_error("could not install strict worker syscall sandbox");
        dlclose(library);
        return 70;
    }
    int result = run_plugin(entry);
    dlclose(library);
    return result;
}
#elif defined(__APPLE__)
int main(int argc, char **argv) {
    if (argc != 3 || strcmp(argv[1], "--plugin") != 0 ||
        !valid_posix_plugin_path(argv[2])) {
        fputs("usage: kinemium-native-plugin-worker --plugin /absolute/path/plugin.dylib\n", stderr);
        return 64;
    }
    if (!setup_macos_ipc()) return 70;

    char *canonical_path = canonical_plugin_path(argv[2]);
    if (!canonical_path) {
        send_error("plugin library must be a regular, non-symlink file");
        return 78;
    }
    if (!install_macos_sandbox(canonical_path)) {
        send_error("macOS Seatbelt worker sandbox could not be installed");
        free(canonical_path);
        return 78;
    }

    void *library = dlopen(canonical_path, RTLD_NOW | RTLD_LOCAL);
    free(canonical_path);
    if (!library) {
        const char *error = dlerror();
        send_error(error ? error : "dlopen failed");
        return 70;
    }
    Kinemium_WorkerPluginEntryFn entry =
        (Kinemium_WorkerPluginEntryFn)dlsym(library, "Kinemium_WorkerPluginEntry");
    if (!entry) {
        send_error("missing Kinemium_WorkerPluginEntry");
        dlclose(library);
        return 70;
    }
    int result = run_plugin(entry);
    dlclose(library);
    return result;
}
#elif defined(_WIN32)
int wmain(int argc, wchar_t **argv) {
    if (argc != 3 || wcscmp(argv[1], L"--plugin") != 0) {
        fputs("usage: kinemium-native-plugin-worker.exe --plugin <absolute-path.dll>\n", stderr);
        return 64;
    }
    if (!setup_windows_ipc()) return 70;

    wchar_t *canonical_path = canonical_windows_plugin_path(argv[2]);
    if (!canonical_path) {
        send_error("plugin library must be a regular, non-reparse .dll file");
        return 78;
    }
    if (!install_windows_sandbox()) {
                                                                               
        free(canonical_path);
        return 78;
    }

    HMODULE library = load_windows_plugin(canonical_path);
    free(canonical_path);
    if (!library) {
        send_error("LoadLibraryExW failed for the plugin DLL");
        return 70;
    }
    FARPROC symbol = GetProcAddress(library, "Kinemium_WorkerPluginEntry");
    if (!symbol) {
        send_error("missing Kinemium_WorkerPluginEntry");
        FreeLibrary(library);
        return 70;
    }
    Kinemium_WorkerPluginEntryFn entry = NULL;
    _Static_assert(sizeof(entry) == sizeof(symbol), "Windows function pointers must have equal size");
    memcpy(&entry, &symbol, sizeof(entry));
    int result = run_plugin(entry);
    FreeLibrary(library);
    if (worker_input != INVALID_HANDLE_VALUE) CloseHandle(worker_input);
    if (worker_output != INVALID_HANDLE_VALUE) CloseHandle(worker_output);
    if (worker_job) CloseHandle(worker_job);
    return result;
}
#endif
