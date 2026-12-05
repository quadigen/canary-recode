#include "kinemium_worker_plugin.h"

#include <string.h>

static const Kinemium_WorkerServiceApi *worker_services;

static void KINEMIUM_WORKER_CALL set_service_api(const Kinemium_WorkerServiceApi *api) {
    worker_services = api;
}

static bool KINEMIUM_WORKER_CALL start(void) {
    return true;
}

static void KINEMIUM_WORKER_CALL stop(void) {
    worker_services = NULL;
}

#define REQUIRE_SERVICE(condition, label) do { \
    if (!(condition)) { \
        if (worker_services && worker_services->log_write) { \
            (void)worker_services->log_write("error", label); \
        } \
        return false; \
    } \
} while (0)

static bool service_smoke(void) {
    REQUIRE_SERVICE(worker_services != NULL, "worker smoke: service API missing");

    static const uint8_t persisted[] = "persisted";
    uint8_t buffer[128];
    uint32_t size = 0;

    REQUIRE_SERVICE(worker_services->log_write("info", "worker service smoke"), "worker smoke: log");
    REQUIRE_SERVICE(worker_services->filesystem_write(
        "service-smoke.txt", persisted, (uint32_t)(sizeof(persisted) - 1u)),
        "worker smoke: filesystem write");

    REQUIRE_SERVICE(worker_services->filesystem_read(
        "service-smoke.txt", buffer, sizeof(buffer), &size) &&
        size == sizeof(persisted) - 1u &&
        memcmp(buffer, persisted, sizeof(persisted) - 1u) == 0,
        "worker smoke: filesystem read");

    REQUIRE_SERVICE(worker_services->filesystem_delete("service-smoke.txt"),
        "worker smoke: filesystem delete");
    REQUIRE_SERVICE(worker_services->datastore_set("service-smoke", "round-trip", "{\"value\":42}"),
        "worker smoke: datastore set");

    size = 0;
    REQUIRE_SERVICE(worker_services->datastore_get(
        "service-smoke", "round-trip", buffer, sizeof(buffer), &size) &&
        size == sizeof("{\"value\":42}") - 1u &&
        memcmp(buffer, "{\"value\":42}", size) == 0,
        "worker smoke: datastore get");

    size = 0;
    REQUIRE_SERVICE(worker_services->input_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: input snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->workspace_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: workspace snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->gui_selection_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: GUI snapshot");

    {
        const double origin[3] = {0.0, 0.0, 0.0};
        const double direction[3] = {0.0, 0.0, -1.0};
        Kinemium_WorkerRaycastResult hit = {0};
        REQUIRE_SERVICE(worker_services->physics_raycast(origin, direction, &hit),
            "worker smoke: physics raycast");
    }

    size = 0;
    REQUIRE_SERVICE(worker_services->camera_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: camera snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->lighting_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: lighting snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->collection_has_tag("service-smoke-tag", buffer, sizeof(buffer), &size),
        "worker smoke: collection tag");
    size = 0;
    REQUIRE_SERVICE(worker_services->terrain_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: terrain snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->audio_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: audio snapshot");
    size = 0;
    REQUIRE_SERVICE(worker_services->instance_snapshot(buffer, sizeof(buffer), &size),
        "worker smoke: instance snapshot");

    size = 0;
    REQUIRE_SERVICE(worker_services->settings_get("smoke_enabled", buffer, sizeof(buffer), &size) &&
        size == sizeof("true") - 1u && memcmp(buffer, "true", size) == 0,
        "worker smoke: settings get default");

    REQUIRE_SERVICE(worker_services->settings_set("smoke_enabled", "false"),
        "worker smoke: settings set");

    size = 0;
    REQUIRE_SERVICE(worker_services->settings_get("smoke_enabled", buffer, sizeof(buffer), &size) &&
        size == sizeof("false") - 1u && memcmp(buffer, "false", size) == 0,
        "worker smoke: settings get updated");

    /* Invalid values and undeclared keys must be rejected by the broker. */
    REQUIRE_SERVICE(!worker_services->settings_set("smoke_enabled", "42"),
        "worker smoke: invalid setting was accepted");
    REQUIRE_SERVICE(!worker_services->settings_set("not_declared", "false"),
        "worker smoke: undeclared setting was accepted");

    /* The fixture intentionally lacks the assets capability. */
    size = 0;
    REQUIRE_SERVICE(!worker_services->asset_read("asset://worker-smoke", buffer, sizeof(buffer), &size),
        "worker smoke: missing assets capability was accepted");

    return true;
}

#undef REQUIRE_SERVICE

static bool KINEMIUM_WORKER_CALL update(
    double delta_seconds,
    const uint8_t *input,
    uint32_t input_size,
    uint8_t *output,
    uint32_t output_capacity,
    uint32_t *output_size
) {
    (void)delta_seconds;
    if (!output || !output_size || (input_size != 0u && !input)) return false;
    *output_size = 0;

    /* The engine's live update frame carries delta time and no input payload. */
    if (input_size == 0u) return true;

    if (input_size == 4u && memcmp(input, "ping", 4u) == 0) {
        static const uint8_t response[] = "pong:ping";
        if (output_capacity < sizeof(response) - 1u || !service_smoke()) return false;
        memcpy(output, response, sizeof(response) - 1u);
        *output_size = (uint32_t)(sizeof(response) - 1u);
        return true;
    }

    if (input_size == 4u && memcmp(input, "http", 4u) == 0) {
        uint32_t status_code = 0;
        uint32_t response_size = 0;
        uint8_t response_body[64];
        if (!worker_services || !worker_services->http_request ||
            !worker_services->http_request(
                "GET", "https://worker-smoke.invalid/request", NULL, 0,
                &status_code, response_body, sizeof(response_body), &response_size) ||
            status_code != 200 ||
            response_size != sizeof("brokered") - 1u ||
            memcmp(response_body, "brokered", response_size) != 0) return false;

        static const uint8_t response[] = "http:200:brokered";
        if (output_capacity < sizeof(response) - 1u) return false;
        memcpy(output, response, sizeof(response) - 1u);
        *output_size = (uint32_t)(sizeof(response) - 1u);
        return true;
    }

    return false;
}

static const Kinemium_WorkerPluginDesc descriptor = {
    .size = sizeof(Kinemium_WorkerPluginDesc),
    .abi_major = KINEMIUM_WORKER_ABI_MAJOR,
    .abi_minor = KINEMIUM_WORKER_ABI_MINOR,
    .name = "WorkerSmoke",
    .start = start,
    .update = update,
    .stop = stop,
    .set_service_api = set_service_api,
};

KINEMIUM_WORKER_EXPORT const Kinemium_WorkerPluginDesc *
KINEMIUM_WORKER_CALL Kinemium_WorkerPluginEntry(void) {
    return &descriptor;
}
