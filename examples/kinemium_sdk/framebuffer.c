#include "kinemium.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

enum { WIDTH = 640, HEIGHT = 360 };

static void put_bgra(uint8_t *pixels, int x, int y,
                     uint8_t b, uint8_t g, uint8_t r, uint8_t a) {
    if (x < 0 || y < 0 || x >= WIDTH || y >= HEIGHT) return;
    uint8_t *p = pixels + ((size_t)y * WIDTH + (size_t)x) * 4u;
    /* Kinemium expects premultiplied alpha. The demo uses opaque pixels. */
    p[0] = (uint8_t)((unsigned)b * a / 255u);
    p[1] = (uint8_t)((unsigned)g * a / 255u);
    p[2] = (uint8_t)((unsigned)r * a / 255u);
    p[3] = a;
}

static void rect(uint8_t *pixels, int x, int y, int width, int height,
                 uint8_t r, uint8_t g, uint8_t b) {
    for (int py = y; py < y + height; ++py) {
        for (int px = x; px < x + width; ++px) {
            put_bgra(pixels, px, py, b, g, r, 255);
        }
    }
}

static void round_rect(uint8_t *pixels, int x, int y, int width, int height,
                       int radius, uint8_t r, uint8_t g, uint8_t b) {
    for (int py = 0; py < height; ++py) {
        for (int px = 0; px < width; ++px) {
            int cx = px < radius ? radius : (px >= width - radius ? width - radius - 1 : px);
            int cy = py < radius ? radius : (py >= height - radius ? height - radius - 1 : py);
            int dx = px - cx;
            int dy = py - cy;
            if (px >= radius && px < width - radius) dy = 0;
            if (py >= radius && py < height - radius) dx = 0;
            if (dx * dx + dy * dy <= radius * radius) {
                put_bgra(pixels, x + px, y + py, b, g, r, 255);
            }
        }
    }
}

static void line(uint8_t *pixels, int x0, int y0, int x1, int y1,
                 uint8_t r, uint8_t g, uint8_t b, int thickness) {
    int dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    int dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int error = dx + dy;
    for (;;) {
        for (int oy = -thickness / 2; oy <= thickness / 2; ++oy)
            for (int ox = -thickness / 2; ox <= thickness / 2; ++ox)
                put_bgra(pixels, x0 + ox, y0 + oy, b, g, r, 255);
        if (x0 == x1 && y0 == y1) break;
        int twice = 2 * error;
        if (twice >= dy) { error += dy; x0 += sx; }
        if (twice <= dx) { error += dx; y0 += sy; }
    }
}

static void circle(uint8_t *pixels, int cx, int cy, int radius,
                   uint8_t r, uint8_t g, uint8_t b) {
    for (int y = -radius; y <= radius; ++y) {
        for (int x = -radius; x <= radius; ++x) {
            if (x * x + y * y <= radius * radius)
                put_bgra(pixels, cx + x, cy + y, b, g, r, 255);
        }
    }
}

/* This is deliberately just an application-owned pixel buffer:
   no Instance, ScreenGui, GuiObject, or native GUI class is created. */
static uint8_t *render_my_framebuffer(void) {
    const size_t bytes = (size_t)WIDTH * HEIGHT * 4u;
    uint8_t *pixels = (uint8_t *)calloc(1, bytes);
    if (!pixels) return NULL;

    rect(pixels, 0, 0, WIDTH, HEIGHT, 13, 18, 29);

    /* Top status strip. */
    rect(pixels, 0, 0, WIDTH, 3, 66, 190, 146);
    round_rect(pixels, 34, 26, 572, 308, 18, 28, 36, 53);
    round_rect(pixels, 54, 48, 532, 54, 12, 36, 47, 66);
    circle(pixels, 78, 75, 9, 87, 207, 157);
    circle(pixels, 78, 75, 4, 27, 49, 44);
    rect(pixels, 101, 65, 140, 4, 224, 233, 246);
    rect(pixels, 101, 77, 96, 3, 142, 158, 181);
    round_rect(pixels, 493, 63, 72, 24, 10, 35, 95, 76);
    rect(pixels, 514, 73, 32, 4, 141, 238, 184);

    /* Two content panels, entirely drawn into the caller's framebuffer. */
    round_rect(pixels, 54, 120, 324, 190, 12, 20, 27, 41);
    round_rect(pixels, 392, 120, 194, 190, 12, 20, 27, 41);

    /* Chart guides and a custom line plot. */
    for (int y = 160; y <= 268; y += 27)
        rect(pixels, 76, y, 280, 1, 43, 53, 69);
    const int chart[][2] = {
        {78, 246}, {103, 231}, {127, 238}, {151, 198},
        {177, 208}, {201, 174}, {225, 191}, {251, 166},
        {278, 180}, {303, 147}, {333, 158}
    };
    for (size_t i = 1; i < sizeof(chart) / sizeof(chart[0]); ++i)
        line(pixels, chart[i - 1][0], chart[i - 1][1],
             chart[i][0], chart[i][1], 92, 205, 158, 3);
    for (size_t i = 0; i < sizeof(chart) / sizeof(chart[0]); ++i)
        circle(pixels, chart[i][0], chart[i][1], 3, 203, 246, 220);

    /* Mini bars on the right. */
    for (int i = 0; i < 5; ++i) {
        int x = 414 + i * 31;
        int h = 32 + (i * 19 + (i % 2) * 23) % 77;
        round_rect(pixels, x, 270 - h, 18, h, 7, 53, 69, 87);
        round_rect(pixels, x, 270 - h, 18, h * 2 / 3, 7, 85, 191, 151);
    }

    /* A full-width progress indicator. */
    rect(pixels, 414, 157, 150, 5, 47, 58, 74);
    round_rect(pixels, 414, 157, 108, 5, 3, 89, 195, 149);
    rect(pixels, 414, 176, 112, 3, 89, 103, 123);
    rect(pixels, 414, 187, 82, 3, 64, 78, 97);

    /* Bottom legend and activity indicators. */
    circle(pixels, 78, 289, 4, 92, 205, 158);
    rect(pixels, 90, 287, 73, 3, 149, 165, 184);
    circle(pixels, 191, 289, 4, 98, 153, 238);
    rect(pixels, 203, 287, 81, 3, 149, 165, 184);
    circle(pixels, 310, 289, 4, 235, 184, 96);
    rect(pixels, 322, 287, 32, 3, 149, 165, 184);
    return pixels;
}

static int write_ppm(Kinemium_Context *context, const char *path) {
    uint64_t required = 0;
    uint32_t row_bytes = 0;
    if (!Kinemium_CopyHeadlessPixels(context, NULL, 0, &required, &row_bytes) ||
        required < (uint64_t)row_bytes * HEIGHT || row_bytes < WIDTH * 4u ||
        required > (uint64_t)SIZE_MAX) {
        fprintf(stderr, "Could not query the Kinemium output framebuffer\n");
        return 1;
    }

    uint8_t *pixels = (uint8_t *)malloc((size_t)required);
    if (!pixels) return 1;
    int result = 1;
    if (!Kinemium_CopyHeadlessPixels(context, pixels, required, &required, &row_bytes)) {
        fprintf(stderr, "Could not read the Kinemium output framebuffer\n");
        goto cleanup;
    }

    FILE *file = fopen(path, "wb");
    if (!file) {
        perror(path);
        goto cleanup;
    }
    if (fprintf(file, "P6\n%d %d\n255\n", WIDTH, HEIGHT) < 0) {
        fclose(file);
        goto cleanup;
    }
    for (int y = 0; y < HEIGHT; ++y) {
        for (int x = 0; x < WIDTH; ++x) {
            const uint8_t *p = pixels + (size_t)y * row_bytes + (size_t)x * 4u;
            const uint8_t rgb[3] = {p[0], p[1], p[2]};
            if (fwrite(rgb, sizeof(rgb), 1, file) != 1) {
                fclose(file);
                goto cleanup;
            }
        }
    }
    if (fclose(file) != 0) {
        perror(path);
        goto cleanup;
    }
    printf("Saved rendered framebuffer: %s (%dx%d)\n", path, WIDTH, HEIGHT);
    result = 0;

cleanup:
    free(pixels);
    return result;
}

static int fail(Kinemium_Context *context, const char *step) {
    char error[512] = {0};
    if (context) (void)Kinemium_CopyLastError(context, error, sizeof(error));
    fprintf(stderr, "%s failed: %s\n", step, error[0] ? error : "no SDK error detail");
    return 1;
}

int main(int argc, char **argv) {
    const char *output = argc > 1 ? argv[1] : "kinemium-framebuffer.ppm";
    Kinemium_Context *context = Kinemium_CreateHeadlessRenderer(
        WIDTH, HEIGHT, KINEMIUM_MODE_SINGLEPLAYER);
    if (!context) {
        fprintf(stderr, "Could not create the Kinemium headless renderer\n");
        return 1;
    }

    int result = 0;
    uint8_t *pixels = render_my_framebuffer();
    if (!pixels) {
        result = 1;
        goto cleanup;
    }

    if (!Kinemium_SetFramebuffer(context, pixels, WIDTH, HEIGHT, WIDTH * 4u,
                                 KINEMIUM_FRAMEBUFFER_BGRA8, false, 255)) {
        result = fail(context, "Kinemium_SetFramebuffer");
        goto cleanup;
    }

    if (!Kinemium_Tick(context, 1.0f / 60.0f) ||
        !Kinemium_RenderFrame(context, 1.0f / 60.0f)) {
        result = fail(context, "Kinemium_RenderFrame");
        goto cleanup;
    }

    result = write_ppm(context, output);

cleanup:
    free(pixels);
    Kinemium_Destroy(context);
    return result;
}
