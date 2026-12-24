#include "kinemium_plugin.h"

#include <stdlib.h>

static Kinemium_Context *plugin;
static uint32_t cube, sphere, quad, texture;
static uint8_t *pixels;
static uint64_t capacity;

static void render(Kinemium_Context *context, void *user_data, double delta_seconds) {
    (void)delta_seconds;
    Kinemium_SceneDrawItem items[4];
    items[0] = Kinemium_SceneItem(cube, -3.0, 2.0, 0.0);
    items[0].color[1] = items[0].color[2] = 0.0f;
    items[0].scale[0] = items[0].scale[1] = 2.0;
    items[1] = Kinemium_SceneItem(quad, 3.0, -2.0, 0.0);
    items[1].material = KINEMIUM_SCENE_NEON;
    items[1].color[0] = items[1].color[1] = 0.0f;
    items[1].glow = 0.1f;
    items[2] = Kinemium_SceneItem(sphere, 0.0, 0.0, 0.0);
    items[2].texture = texture;
    items[2].scale[0] = items[2].scale[1] = items[2].scale[2] = 2.0;
    items[3] = Kinemium_SceneItem(cube, 3.0, 2.0, 0.0);
    items[3].color[3] = 0.5f;
    const bool drawn = Kinemium_SceneDraw(context, items, 4);
    items[0].mesh = 999999;
    const bool rejected = !Kinemium_SceneDraw(context, items, 1);
    (void)Kinemium_SetGlobalNumber(context, "SceneDrawn", drawn && rejected ? 1 : 0);
    ++*(int *)user_data;
    (void)Kinemium_SetGlobalNumber(context, "SceneRenders", *(int *)user_data);
}

static bool start(Kinemium_Context *context) {
    static int renders;
    static const Kinemium_SceneVertex corners[4] = {
        {{-1, -1, 0}, {0, 0, 1}, {0, 0}}, {{1, -1, 0}, {0, 0, 1}, {1, 0}},
        {{1, 1, 0}, {0, 0, 1}, {1, 1}}, {{-1, 1, 0}, {0, 0, 1}, {0, 1}},
    };
    static const uint32_t triangles[6] = {0, 1, 2, 0, 2, 3};
    static const uint32_t broken[3] = {0, 1, 4};
    static const uint8_t green[16] = {0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255};
    Kinemium_SceneMeshDesc desc = {sizeof(desc), 4, 6, true, corners, NULL, triangles};
    Kinemium_SceneMeshDesc bad = {sizeof(bad), 4, 3, false, corners, NULL, broken};
    uint32_t unused = 0;
    plugin = context;
    Kinemium_SceneDrawItem item = Kinemium_SceneItem(1, 0, 0, 0);
    return Kinemium_SceneCreateShape(context, KINEMIUM_SCENE_CUBE, &cube) &&
        Kinemium_SceneCreateShape(context, KINEMIUM_SCENE_SPHERE, &sphere) &&
        Kinemium_SceneCreateMesh(context, &desc, &quad) &&
        !Kinemium_SceneCreateMesh(context, &bad, &unused) &&
        Kinemium_SceneCreateTexture(context, 2, 2, green, &texture) &&
        Kinemium_SceneUpdateTexture(context, texture, 2, 2, green) &&
        !Kinemium_SceneUpdateTexture(context, texture, 4, 4, green) &&
        !Kinemium_SceneDraw(context, &item, 1) &&
        Kinemium_SceneSetRenderCallback(context, render, &renders);
}

static void update(double delta_seconds) {
    (void)delta_seconds;
    uint32_t width = 0, height = 0;
    uint64_t frame = 0;
    uint64_t bytes = Kinemium_SceneReadPixels(plugin, pixels, capacity, &width, &height, &frame);
    if (bytes > capacity) {
        free(pixels);
        pixels = malloc((size_t)bytes);
        capacity = pixels ? bytes : 0;
        return;
    }
    (void)Kinemium_SetGlobalNumber(plugin, "SceneFrame", (double)frame);
    (void)Kinemium_SetGlobalNumber(plugin, "SceneBytes", (double)bytes);
}

static void stop(void) {
    free(pixels);
    pixels = NULL;
    capacity = 0;
}

KINEMIUM_PLUGIN_EXPORT const Kinemium_PluginDesc *KINEMIUM_PLUGIN_CALL Kinemium_PluginEntry(void) {
    static const Kinemium_PluginDesc descriptor = {
        sizeof(Kinemium_PluginDesc), KINEMIUM_PLUGIN_ABI_MAJOR, KINEMIUM_PLUGIN_ABI_MINOR,
        "scene-fixture", start, update, stop,
    };
    return &descriptor;
}
