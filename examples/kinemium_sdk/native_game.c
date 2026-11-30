#include "kinemium_game.h"
#include <stddef.h>

#define TEXT(s) (s)

static const Kinemium_GameApi *game;
static Kinemium_Handle part;
static double elapsed;

static bool KINEMIUM_GAME_CALL start(const Kinemium_GameApi *api) {
    if (!api || api->abi_major != KINEMIUM_GAME_ABI_MAJOR || api->size < sizeof(*api)) return false;
    game = api;
    elapsed = 0;
    Kinemium_Handle workspace = game->get_service(game->user_data, TEXT("Workspace"));
    part = game->create(game->user_data, TEXT("Part"));
    if (!part || !workspace) return false;

    Kinemium_Value value = {.kind = KINEMIUM_VALUE_STRING, .text = TEXT("NativeGamePart")};
    if (!game->set(game->user_data, part, TEXT("Name"), &value)) return false;
    value = (Kinemium_Value){.kind = KINEMIUM_VALUE_BOOLEAN, .boolean = true};
    if (!game->set(game->user_data, part, TEXT("Anchored"), &value)) return false;
    value = (Kinemium_Value){.kind = KINEMIUM_VALUE_INSTANCE, .instance = workspace};
    if (!game->set(game->user_data, part, TEXT("Parent"), &value)) return false;
    if (game->find_child(game->user_data, workspace, TEXT("NativeGamePart")) != part) return false;
    game->log(game->user_data, TEXT("Native game started"));
    return true;
}

static void KINEMIUM_GAME_CALL update(double delta_seconds) {
    elapsed += delta_seconds;
    Kinemium_Value position = {
        .kind = KINEMIUM_VALUE_VECTOR3,
        .vector = {0, 4.0 + elapsed, 0}
    };
    if (!game->set(game->user_data, part, TEXT("Position"), &position) || elapsed >= 2.0)
        game->request_exit(game->user_data);
}

static void KINEMIUM_GAME_CALL stop(void) {
    if (game && part) {
        (void)game->call(game->user_data, part, TEXT("Destroy"), NULL, 0, NULL, NULL, 0);
        game->log(game->user_data, TEXT("Native game stopped"));
    }
    game = NULL;
    part = 0;
}

KINEMIUM_GAME_EXPORT const Kinemium_GameDesc *KINEMIUM_GAME_CALL Kinemium_GameEntry(void) {
    static const Kinemium_GameDesc desc = {
        sizeof(Kinemium_GameDesc), KINEMIUM_GAME_ABI_MAJOR, KINEMIUM_GAME_ABI_MINOR, 0,
        start, update, stop
    };
    return &desc;
}
