#include "kinemium.h"

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

static unsigned render_calls;

static uint32_t draw_probe(Kinemium_Context *context, Kinemium_Handle instance,
                           void *native_data, Kinemium_GuiCanvas *canvas) {
    (void)context;
    (void)instance;
    (void)native_data;

    float width = 0.0f, height = 0.0f;
    if (!Kinemium_GuiGetSize(canvas, &width, &height) ||
        width != 120.0f || height != 80.0f) {
        return 0;
    }
    ++render_calls;

    Kinemium_GuiDrawRect(canvas, 2, 2, 16, 16, 255, 0, 0, 255, 0);
    Kinemium_GuiDrawRoundRect(canvas, 22, 2, 16, 16, 4, 0, 255, 0, 255, 0);
    Kinemium_GuiDrawCircle(canvas, 50, 10, 7, 0, 0, 255, 255, 0);
    Kinemium_GuiDrawLine(canvas, 60, 2, 74, 16, 2, 255, 255, 0, 255);
    Kinemium_GuiDrawArc(canvas, 78, 2, 16, 16, 0, 180, false,
                        255, 0, 255, 255, 1);

    const float triangle[] = {98, 2, 114, 2, 106, 18};
    Kinemium_GuiDrawPolygon(canvas, triangle, 3, true, 0, 255, 255, 255, 0);
    Kinemium_GuiDrawText(canvas, "Native GUI", 4, 58, 12, 255, 255, 255, 255);

    static const uint8_t image[] = {
        255, 255, 255, 255,  255, 0, 0, 255,
        0, 255, 0, 255,      0, 0, 255, 255
    };
    if (!Kinemium_GuiDrawPixels(canvas, image, sizeof(image), 2, 2, 8,
                                4, 32, 12, 12, 255)) {
        return 0;
    }

    /* Verify save/restore and that transforms affect actual drawing. */
    Kinemium_GuiSave(canvas);
    Kinemium_GuiTranslate(canvas, 10, 0);
    Kinemium_GuiDrawRect(canvas, 2, 64, 8, 8, 0, 255, 255, 255, 0);
    Kinemium_GuiRestore(canvas);

    Kinemium_GuiSave(canvas);
    Kinemium_GuiScale(canvas, 1.5f, 1.5f);
    Kinemium_GuiDrawRect(canvas, 20, 34, 6, 6, 160, 0, 255, 255, 0);
    Kinemium_GuiRestore(canvas);

    Kinemium_GuiSave(canvas);
    Kinemium_GuiRotate(canvas, 90);
    Kinemium_GuiDrawRect(canvas, 40, -2, 8, 8, 255, 128, 0, 255, 0);
    Kinemium_GuiRestore(canvas);

    /* A draw extending beyond the clip must not paint outside it. */
    Kinemium_GuiSave(canvas);
    Kinemium_GuiClipRect(canvas, 40, 62, 10, 10);
    Kinemium_GuiDrawRect(canvas, 35, 60, 20, 14, 128, 0, 255, 255, 0);
    Kinemium_GuiRestore(canvas);

    (void)width;
    (void)height;
    return KINEMIUM_GUI_RENDER_DYNAMIC;
}

static bool pixel_is(const uint8_t *pixels, uint32_t stride, int x, int y,
                     int r, int g, int b) {
    const uint8_t *p = pixels + (size_t)y * stride + (size_t)x * 4;
    const int tolerance = 80;
    int dr = (int)p[0] - r, dg = (int)p[1] - g, db = (int)p[2] - b;
    if (dr < 0) dr = -dr;
    if (dg < 0) dg = -dg;
    if (db < 0) db = -db;
    return p[3] > 200 && dr <= tolerance && dg <= tolerance && db <= tolerance;
}

static size_t count_magenta(const uint8_t *pixels, uint32_t stride,
                            int x0, int y0, int x1, int y1) {
    size_t count = 0;
    for (int y = y0; y < y1; ++y) {
        for (int x = x0; x < x1; ++x) {
            const uint8_t *p = pixels + (size_t)y * stride + (size_t)x * 4;
            if (p[3] > 12 && p[0] * 100 >= p[3] * 65 &&
                p[1] * 100 <= p[3] * 35 && p[2] * 100 >= p[3] * 65) {
                ++count;
            }
        }
    }
    return count;
}

static size_t count_color(const uint8_t *pixels, uint32_t stride,
                          int x0, int y0, int x1, int y1,
                          int r, int g, int b) {
    size_t count = 0;
    for (int y = y0; y < y1; ++y) {
        for (int x = x0; x < x1; ++x) {
            if (pixel_is(pixels, stride, x, y, r, g, b)) {
                ++count;
            }
        }
    }
    return count;
}

int main(void) {
    Kinemium_Context *ctx = Kinemium_CreateHeadlessRenderer(
        160, 120, KINEMIUM_MODE_SINGLEPLAYER);
    if (!ctx) {
        fputs("FAIL: Kinemium_CreateHeadlessRenderer returned NULL\n", stderr);
        return 1;
    }

    int result = 1;
    uint8_t *pixels = NULL;
    Kinemium_ClassDesc desc = Kinemium_Class("NativeSdkSkiaProbe", "GuiObject", 0);
    desc.on_render = draw_probe;
    if (!Kinemium_RegisterClass(ctx, &desc)) {
        fputs("FAIL: Kinemium_RegisterClass\n", stderr);
        goto cleanup;
    }

    const char *script =
        "screen = Instance.new('ScreenGui')\n"
        "probe = Instance.new('NativeSdkSkiaProbe', screen)\n"
        "probe.Position = UDim2.fromOffset(10, 12)\n"
        "probe.Size = UDim2.fromOffset(120, 80)\n"
        "probe.Visible = true\n"
        "assert(probe:IsA('GuiObject'))\n";
    if (!Kinemium_RunLuau(ctx, script)) {
        char error[512] = {0};
        Kinemium_CopyLastError(ctx, error, sizeof(error));
        fprintf(stderr, "FAIL: Luau setup: %s\n", error);
        goto cleanup;
    }

    Kinemium_Handle probe = 0;
    if (!Kinemium_GetGlobalInstance(ctx, "probe", &probe) || probe == 0 ||
        !Kinemium_GuiInvalidate(ctx, probe)) {
        fputs("FAIL: retrieving/invalidation of native GUI handle\n", stderr);
        goto cleanup;
    }

    if (!Kinemium_RenderFrame(ctx, 1.0f / 60.0f) || render_calls == 0) {
        fputs("FAIL: native on_render callback was not executed\n", stderr);
        goto cleanup;
    }
    if (!Kinemium_RenderFrame(ctx, 1.0f / 60.0f) || render_calls < 2) {
        fputs("FAIL: dynamic native GUI did not redraw on the next frame\n", stderr);
        goto cleanup;
    }

    uint64_t required = 0;
    uint32_t stride = 0;
    if (!Kinemium_CopyHeadlessPixels(ctx, NULL, 0, &required, &stride) ||
        required == 0 || stride < 160 * 4 || required < (uint64_t)stride * 120) {
        fputs("FAIL: headless pixel query returned invalid dimensions\n", stderr);
        goto cleanup;
    }

    pixels = (uint8_t *)malloc((size_t)required);
    if (!pixels || !Kinemium_CopyHeadlessPixels(ctx, pixels, required,
                                                &required, &stride)) {
        fputs("FAIL: copying rendered headless pixels\n", stderr);
        goto cleanup;
    }

    /* Filled primitive centers: red rect, green round-rect, blue circle. */
    if (!pixel_is(pixels, stride, 15, 17, 220, 0, 0) ||
        !pixel_is(pixels, stride, 40, 22, 0, 220, 0) ||
        !pixel_is(pixels, stride, 60, 22, 0, 0, 220)) {
        fputs("FAIL: rect / round-rect / circle pixels are missing\n", stderr);
        goto cleanup;
    }

    if (count_color(pixels, stride, 70, 14, 85, 29, 220, 220, 0) < 5) {
        fputs("FAIL: line did not produce yellow pixels\n", stderr);
        goto cleanup;
    }
    if (count_magenta(pixels, stride, 88, 14, 105, 31) < 5) {
        fputs("FAIL: arc did not produce magenta pixels\n", stderr);
        goto cleanup;
    }
    if (!pixel_is(pixels, stride, 116, 18, 0, 180, 180)) {
        fputs("FAIL: polygon did not produce cyan pixels\n", stderr);
        goto cleanup;
    }
    if (count_color(pixels, stride, 14, 58, 100, 74, 180, 180, 180) < 5) {
        fputs("FAIL: text did not produce visible glyph pixels\n", stderr);
        goto cleanup;
    }

    /* Pixel upload, transform helpers, and clip are checked independently. */
    if (count_color(pixels, stride, 14, 44, 27, 57, 80, 80, 80) < 20) {
        fputs("FAIL: DrawPixels did not paint the image\n", stderr);
        goto cleanup;
    }
    if (!pixel_is(pixels, stride, 25, 80, 0, 180, 180)) {
        fputs("FAIL: Translate/Save/Restore did not move the draw\n", stderr);
        goto cleanup;
    }
    if (!pixel_is(pixels, stride, 43, 66, 120, 0, 180)) {
        fputs("FAIL: Scale did not affect drawing\n", stderr);
        goto cleanup;
    }
    if (count_color(pixels, stride, 10, 48, 22, 63, 180, 70, 0) < 5) {
        fputs("FAIL: Rotate did not affect drawing\n", stderr);
        goto cleanup;
    }
    if (!pixel_is(pixels, stride, 55, 78, 100, 0, 180) ||
        count_color(pixels, stride, 45, 75, 50, 82, 100, 0, 180) != 0) {
        fputs("FAIL: ClipRect did not constrain drawing\n", stderr);
        goto cleanup;
    }

    printf("PASS: public Kinemium SDK Skia drawing; callback=%u, frame=%dx%d, stride=%u\n",
           render_calls, 160, 120, stride);
    puts("PASS: rect, round-rect, circle, line, arc, polygon, text, pixels");
    puts("PASS: save/restore, translate, rotate, scale, clip");
    result = 0;

cleanup:
    free(pixels);
    Kinemium_Destroy(ctx);
    return result;
}
