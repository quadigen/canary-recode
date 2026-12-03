#include "kinemium.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

typedef struct MeterState {
    float value;
} MeterState;

static uint32_t meter_render(Kinemium_Context *context, Kinemium_Handle instance,
                             void *native_data, Kinemium_GuiCanvas *canvas) {
    (void)context;
    (void)instance;

    const MeterState *state = (const MeterState *)native_data;
    float width = 0.0f;
    float height = 0.0f;
    if (!state || !Kinemium_GuiGetSize(canvas, &width, &height)) {
        return 0;
    }

    float value = state->value;
    if (value < 0.0f) value = 0.0f;
    if (value > 1.0f) value = 1.0f;

    Kinemium_GuiDrawRoundRect(canvas, 0, 0, width, height, 12,
                              25, 31, 44, 255, 0);
    Kinemium_GuiDrawText(canvas, "NATIVE METER", 16, 23, 12,
                         169, 184, 205, 255);

    char percent[16];
    (void)snprintf(percent, sizeof(percent), "%d%%", (int)(value * 100.0f + 0.5f));
    Kinemium_GuiDrawText(canvas, percent, width - 58, 23, 14,
                         238, 243, 250, 255);

    const float left = 16.0f;
    const float track_y = height * 0.58f;
    const float track_width = width - 32.0f;
    Kinemium_GuiDrawRoundRect(canvas, left, track_y, track_width, 12, 6,
                              48, 57, 74, 255, 0);
    Kinemium_GuiDrawRoundRect(canvas, left, track_y, track_width * value, 12, 6,
                              83, 196, 145, 255, 0);

    /* Small ticks make it clear that this is custom canvas drawing. */
    for (int tick = 1; tick < 10; ++tick) {
        float x = left + track_width * (float)tick / 10.0f;
        Kinemium_GuiDrawLine(canvas, x, track_y + 17.0f,
                             x, track_y + 22.0f, 1.0f,
                             91, 105, 125, 255);
    }

    Kinemium_GuiDrawText(canvas, "Rendered by a native C callback",
                         16, height - 10.0f, 11, 160, 174, 194, 255);
    return 0; /* Cached output; call Kinemium_GuiInvalidate after changing state. */
}

static int fail(Kinemium_Context *context, const char *step) {
    char message[512] = {0};
    if (context) {
        (void)Kinemium_CopyLastError(context, message, sizeof(message));
    }
    fprintf(stderr, "%s failed: %s\n", step, message[0] ? message : "no SDK error detail");
    return 1;
}

static int save_ppm(Kinemium_Context *context, const char *path,
                    int width, int height) {
    uint64_t required = 0;
    uint32_t row_bytes = 0;
    if (!Kinemium_CopyHeadlessPixels(context, NULL, 0, &required, &row_bytes) ||
        required == 0 || row_bytes < (uint32_t)width * 4u ||
        required < (uint64_t)row_bytes * (uint64_t)height ||
        required > (uint64_t)SIZE_MAX) {
        fprintf(stderr, "Could not query the rendered GUI framebuffer\n");
        return 1;
    }

    uint8_t *pixels = (uint8_t *)malloc((size_t)required);
    if (!pixels) {
        fprintf(stderr, "Could not allocate %llu bytes for the framebuffer\n",
                (unsigned long long)required);
        return 1;
    }

    int result = 1;
    if (!Kinemium_CopyHeadlessPixels(context, pixels, required, &required, &row_bytes)) {
        fprintf(stderr, "Could not copy the rendered GUI framebuffer\n");
        goto cleanup;
    }

    FILE *file = fopen(path, "wb");
    if (!file) {
        perror(path);
        goto cleanup;
    }

    if (fprintf(file, "P6\n%d %d\n255\n", width, height) < 0) {
        fclose(file);
        fprintf(stderr, "Could not write the PPM header\n");
        goto cleanup;
    }

    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            const uint8_t *rgba = pixels + (size_t)y * row_bytes + (size_t)x * 4u;
            const uint8_t rgb[3] = {rgba[0], rgba[1], rgba[2]};
            if (fwrite(rgb, sizeof(rgb), 1, file) != 1) {
                fclose(file);
                fprintf(stderr, "Could not write PPM pixels\n");
                goto cleanup;
            }
        }
    }

    if (fclose(file) != 0) {
        perror(path);
        goto cleanup;
    }

    printf("Wrote %s (%dx%d)\n", path, width, height);
    result = 0;

cleanup:
    free(pixels);
    return result;
}

int main(int argc, char **argv) {
    const int width = 640;
    const int height = 360;
    const char *output_path = argc > 1 ? argv[1] : "kinemium-native-gui.ppm";

    printf("Kinemium Native GUI example (ABI %u)\n", Kinemium_GetABIVersion());

    Kinemium_Context *context = Kinemium_CreateHeadlessRenderer(
        width, height, KINEMIUM_MODE_SINGLEPLAYER);
    if (!context) {
        fprintf(stderr, "Kinemium_CreateHeadlessRenderer failed\n");
        return 1;
    }

    int result = 0;
    Kinemium_ClassDesc meter_class = Kinemium_Class(
        "NativeMeter", "GuiObject", sizeof(MeterState));
    meter_class.on_render = meter_render;
    if (!Kinemium_RegisterClass(context, &meter_class)) {
        result = fail(context, "register NativeMeter");
        goto cleanup;
    }

    Kinemium_Handle meter = Kinemium_HandleCreateInstance(context, "NativeMeter");
    if (!meter || !Kinemium_SetGlobalInstance(context, "nativeMeter", meter)) {
        result = fail(context, "create NativeMeter");
        goto cleanup;
    }

    const char *ui_script =
        "local screen = Instance.new('ScreenGui')\n"
        "screen.Name = 'NativeGuiDemo'\n"
        "local root = Instance.new('Frame', screen)\n"
        "root.Size = UDim2.fromScale(1, 1)\n"
        "root.BackgroundColor3 = Color3.fromRGB(14, 18, 27)\n"
        "root.BorderSizePixel = 0\n"
        "local panel = Instance.new('Frame', root)\n"
        "panel.Position = UDim2.fromOffset(90, 76)\n"
        "panel.Size = UDim2.fromOffset(460, 208)\n"
        "panel.BackgroundColor3 = Color3.fromRGB(32, 39, 54)\n"
        "panel.BorderSizePixel = 0\n"
        "local title = Instance.new('TextLabel', panel)\n"
        "title.Position = UDim2.fromOffset(22, 16)\n"
        "title.Size = UDim2.fromOffset(416, 30)\n"
        "title.BackgroundTransparency = 1\n"
        "title.Text = 'Kinemium Native SDK'\n"
        "title.TextSize = 22\n"
        "title.TextColor3 = Color3.fromRGB(242, 246, 252)\n"
        "title.TextXAlignment = Enum.TextXAlignment.Left\n"
        "local subtitle = Instance.new('TextLabel', panel)\n"
        "subtitle.Position = UDim2.fromOffset(22, 47)\n"
        "subtitle.Size = UDim2.fromOffset(416, 22)\n"
        "subtitle.BackgroundTransparency = 1\n"
        "subtitle.Text = 'Luau layout + native C drawing callback'\n"
        "subtitle.TextSize = 13\n"
        "subtitle.TextColor3 = Color3.fromRGB(166, 179, 199)\n"
        "subtitle.TextXAlignment = Enum.TextXAlignment.Left\n"
        "nativeMeter.Position = UDim2.fromOffset(22, 92)\n"
        "nativeMeter.Size = UDim2.fromOffset(416, 96)\n"
        "nativeMeter.BackgroundTransparency = 1\n"
        "nativeMeter.Parent = panel\n";

    if (!Kinemium_RunLuau(context, ui_script)) {
        result = fail(context, "build Luau UI");
        goto cleanup;
    }

    MeterState *state = (MeterState *)Kinemium_HandleGetNativeData(context, meter);
    if (!state) {
        result = fail(context, "get NativeMeter data");
        goto cleanup;
    }
    state->value = 0.73f;
    if (!Kinemium_GuiInvalidate(context, meter)) {
        result = fail(context, "invalidate NativeMeter");
        goto cleanup;
    }

    if (!Kinemium_Tick(context, 1.0f / 60.0f) ||
        !Kinemium_RenderFrame(context, 1.0f / 60.0f)) {
        result = fail(context, "render GUI");
        goto cleanup;
    }

    result = save_ppm(context, output_path, width, height);

cleanup:
    Kinemium_Destroy(context);
    return result;
}
