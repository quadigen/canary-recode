#ifndef KINEMIUM_GAME_H
#define KINEMIUM_GAME_H

#include "kinemium.h"

#if defined(_WIN32)
#define KINEMIUM_GAME_CALL __cdecl
#define KINEMIUM_GAME_EXPORT __declspec(dllexport)
#else
#define KINEMIUM_GAME_CALL
#define KINEMIUM_GAME_EXPORT __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define KINEMIUM_GAME_ABI_MAJOR 2u
#define KINEMIUM_GAME_ABI_MINOR 1u

typedef enum Kinemium_GameRole {
    KINEMIUM_GAME_SINGLEPLAYER = 0,
    KINEMIUM_GAME_CLIENT = 1,
    KINEMIUM_GAME_SERVER = 2
} Kinemium_GameRole;

typedef struct Kinemium_GameApi {
    uint32_t size;
    uint32_t abi_major;
    uint32_t abi_minor;
    uint32_t role;
    Kinemium_Context *context;
    void *user_data;
    void (KINEMIUM_GAME_CALL *log)(void *user_data, const char *message);
    Kinemium_Handle (KINEMIUM_GAME_CALL *get_service)(void *user_data, const char *name);
    Kinemium_Handle (KINEMIUM_GAME_CALL *create)(void *user_data, const char *class_name);
    Kinemium_Handle (KINEMIUM_GAME_CALL *find_child)(void *user_data, Kinemium_Handle instance, const char *name);
    bool (KINEMIUM_GAME_CALL *get)(void *user_data, Kinemium_Handle instance, const char *property,
        Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
    bool (KINEMIUM_GAME_CALL *set)(void *user_data, Kinemium_Handle instance, const char *property,
        const Kinemium_Value *value);
    bool (KINEMIUM_GAME_CALL *call)(void *user_data, Kinemium_Handle instance, const char *method,
        const Kinemium_Value *arguments, uint32_t argument_count, Kinemium_Value *output,
        char *text_buffer, uint64_t text_capacity);
    uint64_t (KINEMIUM_GAME_CALL *copy_last_error)(void *user_data, char *buffer, uint64_t capacity);
    void (KINEMIUM_GAME_CALL *request_exit)(void *user_data);
} Kinemium_GameApi;

typedef struct Kinemium_GameDesc {
    uint32_t size;
    uint32_t abi_major;
    uint32_t abi_minor;
    uint32_t reserved;
    bool (KINEMIUM_GAME_CALL *start)(const Kinemium_GameApi *api);
    void (KINEMIUM_GAME_CALL *update)(double delta_seconds);
    void (KINEMIUM_GAME_CALL *stop)(void);
} Kinemium_GameDesc;

/* Entry must return a static descriptor valid until unload. start is invoked once;
 * stop is invoked after a successful start or a failed start attempt. The context
 * is owned by Kinemium and remains valid throughout the game callbacks. Instance
 * handles are generation-checked and must be released or discarded after destruction.
 * Returned strings are copied into the caller-provided buffer. call exposes one result. */
KINEMIUM_GAME_EXPORT const Kinemium_GameDesc *KINEMIUM_GAME_CALL Kinemium_GameEntry(void);

#ifdef __cplusplus
}
#endif
#endif
