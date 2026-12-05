#ifndef KINEMIUM_WORKER_PLUGIN_H
#define KINEMIUM_WORKER_PLUGIN_H
#include <stdbool.h>
#include <stdint.h>

#if defined(_WIN32)
#  define KINEMIUM_WORKER_CALL __cdecl
#  define KINEMIUM_WORKER_EXPORT __declspec(dllexport)
#else
#  define KINEMIUM_WORKER_CALL
#  define KINEMIUM_WORKER_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define KINEMIUM_WORKER_ABI_MAJOR 1u
#define KINEMIUM_WORKER_ABI_MINOR 6u
#define KINEMIUM_WORKER_MAX_MESSAGE (1024u * 1024u)
#define KINEMIUM_WORKER_MAX_HTTP_BODY (256u * 1024u)
#define KINEMIUM_WORKER_MAX_SERVICE_BODY (1024u * 1024u)

typedef struct Kinemium_WorkerRaycastResult {
    bool hit;
    double position[3];
    double normal[3];
    int32_t material;
} Kinemium_WorkerRaycastResult;

typedef struct Kinemium_WorkerServiceApi {
    uint32_t size;
    bool (KINEMIUM_WORKER_CALL *http_request)(
        const char *method,
        const char *url,
        const uint8_t *request_body,
        uint32_t request_body_size,
        uint32_t *status_code,
        uint8_t *response_body,
        uint32_t response_body_capacity,
        uint32_t *response_body_size);
    bool (KINEMIUM_WORKER_CALL *log_write)(const char *level, const char *message);
    bool (KINEMIUM_WORKER_CALL *filesystem_read)(
        const char *name, uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *filesystem_write)(
        const char *name, const uint8_t *data, uint32_t size);
    bool (KINEMIUM_WORKER_CALL *filesystem_delete)(const char *name);
    bool (KINEMIUM_WORKER_CALL *datastore_get)(
        const char *store, const char *key, uint8_t *output,
        uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *datastore_set)(
        const char *store, const char *key, const char *json_value);
    bool (KINEMIUM_WORKER_CALL *asset_read)(
        const char *uri, uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *input_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *workspace_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *gui_selection_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *physics_raycast)(
        const double origin[3], const double direction[3],
        Kinemium_WorkerRaycastResult *result);
    bool (KINEMIUM_WORKER_CALL *camera_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *lighting_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *collection_has_tag)(
        const char *tag, uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *terrain_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *audio_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    bool (KINEMIUM_WORKER_CALL *instance_snapshot)(
        uint8_t *output, uint32_t capacity, uint32_t *size);
    /* ABI 1.5: read a JSON scalar for a setting declared in extension.json. */
    bool (KINEMIUM_WORKER_CALL *settings_get)(
        const char *key, uint8_t *output, uint32_t capacity, uint32_t *size);
    /* ABI 1.6: write a JSON scalar to a setting declared in extension.json. */
    bool (KINEMIUM_WORKER_CALL *settings_set)(
        const char *key, const char *json_value);
} Kinemium_WorkerServiceApi;

typedef void (KINEMIUM_WORKER_CALL *Kinemium_WorkerSetServiceApiFn)(
    const Kinemium_WorkerServiceApi *api);

typedef struct Kinemium_WorkerPluginDesc {
    uint32_t size;
    uint32_t abi_major;
    uint32_t abi_minor;
    const char *name;
    bool (KINEMIUM_WORKER_CALL *start)(void);
    bool (KINEMIUM_WORKER_CALL *update)(
        double delta_seconds,
        const uint8_t *input,
        uint32_t input_size,
        uint8_t *output,
        uint32_t output_capacity,
        uint32_t *output_size);
    void (KINEMIUM_WORKER_CALL *stop)(void);
    /* Optional in ABI 1.1. The worker installs this after start and before
       the first update. Service calls are synchronous and update-only. */
    Kinemium_WorkerSetServiceApiFn set_service_api;
} Kinemium_WorkerPluginDesc;

typedef const Kinemium_WorkerPluginDesc *
    (KINEMIUM_WORKER_CALL *Kinemium_WorkerPluginEntryFn)(void);

KINEMIUM_WORKER_EXPORT const Kinemium_WorkerPluginDesc *
KINEMIUM_WORKER_CALL Kinemium_WorkerPluginEntry(void);

#ifdef __cplusplus
}
#endif
#endif
