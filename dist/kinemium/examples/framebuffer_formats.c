#include "kinemium.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { WIDTH = 32, HEIGHT = 32, STRIDE_PADDING = 8 };

typedef struct TestCase {
    const char *name;
    Kinemium_FramebufferFormat format;
    Kinemium_FramebufferAlphaMode alpha_mode;
    uint8_t pixel[16];
    uint32_t bytes_per_pixel;
    uint8_t expected[4];
    uint8_t tolerance;
} TestCase;

static int run_case(Kinemium_Context *context, const TestCase *test) {
    const uint32_t source_stride = WIDTH * test->bytes_per_pixel + STRIDE_PADDING;
    const size_t source_bytes = (size_t)source_stride * HEIGHT;
    uint8_t *source = (uint8_t *)calloc(1, source_bytes);
    if (!source) return 1;

    for (int y = 0; y < HEIGHT; ++y) {
        for (int x = 0; x < WIDTH; ++x) {
            memcpy(source + (size_t)y * source_stride +
                       (size_t)x * test->bytes_per_pixel,
                   test->pixel, test->bytes_per_pixel);
        }
    }

    if (!Kinemium_SetFramebufferEx(context, source, WIDTH, HEIGHT, source_stride,
                                   test->format, test->alpha_mode, false, 255)) {
        char error[256] = {0};
        (void)Kinemium_CopyLastError(context, error, sizeof(error));
        fprintf(stderr, "FAIL %s: SetFramebufferEx: %s\n", test->name, error);
        free(source);
        return 1;
    }
    free(source);

    if (!Kinemium_RenderFrame(context, 1.0f / 60.0f)) {
        fprintf(stderr, "FAIL %s: RenderFrame failed\n", test->name);
        return 1;
    }

    uint64_t required = 0;
    uint32_t output_stride = 0;
    if (!Kinemium_CopyHeadlessPixels(context, NULL, 0, &required, &output_stride) ||
        required < (uint64_t)output_stride * HEIGHT ||
        output_stride < WIDTH * 4u) {
        fprintf(stderr, "FAIL %s: cannot query output framebuffer\n", test->name);
        return 1;
    }

    uint8_t *output = (uint8_t *)malloc((size_t)required);
    if (!output) return 1;
    if (!Kinemium_CopyHeadlessPixels(context, output, required, &required, &output_stride)) {
        fprintf(stderr, "FAIL %s: cannot copy output framebuffer\n", test->name);
        free(output);
        return 1;
    }

    const uint8_t *actual = output + (size_t)(HEIGHT / 2) * output_stride +
                            (size_t)(WIDTH / 2) * 4u;
    int failed = 0;
    for (int channel = 0; channel < 4; ++channel) {
        int difference = (int)actual[channel] - (int)test->expected[channel];
        if (difference < 0) difference = -difference;
        if (difference > test->tolerance) failed = 1;
    }

    if (failed) {
        fprintf(stderr,
                "FAIL %s: expected RGBA(%u,%u,%u,%u), got (%u,%u,%u,%u)\n",
                test->name,
                test->expected[0], test->expected[1],
                test->expected[2], test->expected[3],
                actual[0], actual[1], actual[2], actual[3]);
    } else {
        printf("PASS %s\n", test->name);
    }
    free(output);
    return failed;
}

static uint8_t expand5(unsigned value) {
    return (uint8_t)((value * 255u + 15u) / 31u);
}

static uint8_t expand6(unsigned value) {
    return (uint8_t)((value * 255u + 31u) / 63u);
}

static uint8_t expand10(unsigned value) {
    return (uint8_t)((value * 255u + 511u) / 1023u);
}

int main(void) {
    Kinemium_Context *context = Kinemium_CreateHeadlessRenderer(
        WIDTH, HEIGHT, KINEMIUM_MODE_SINGLEPLAYER);
    if (!context) {
        fprintf(stderr, "Could not create headless test renderer\n");
        return 1;
    }

    int failures = 0;
    const uint8_t r = 200, g = 100, b = 40;
    const TestCase byte_cases[] = {
        {"RGBA8 premultiplied", KINEMIUM_FRAMEBUFFER_RGBA8,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED, {r,g,b,255}, 4, {r,g,b,255}, 1},
        {"BGRA8 premultiplied", KINEMIUM_FRAMEBUFFER_BGRA8,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED, {b,g,r,255}, 4, {r,g,b,255}, 1},
        {"ARGB8 premultiplied", KINEMIUM_FRAMEBUFFER_ARGB8,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED, {255,r,g,b}, 4, {r,g,b,255}, 1},
        {"ABGR8 premultiplied", KINEMIUM_FRAMEBUFFER_ABGR8,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED, {255,b,g,r}, 4, {r,g,b,255}, 1},
        {"RGBA8 straight alpha", KINEMIUM_FRAMEBUFFER_RGBA8,
         KINEMIUM_FRAMEBUFFER_ALPHA_UNPREMULTIPLIED, {200,100,40,128}, 4, {100,50,20,128}, 2},
        {"BGRA8 straight alpha", KINEMIUM_FRAMEBUFFER_BGRA8,
         KINEMIUM_FRAMEBUFFER_ALPHA_UNPREMULTIPLIED, {40,100,200,128}, 4, {100,50,20,128}, 2},
        {"ARGB8 straight alpha", KINEMIUM_FRAMEBUFFER_ARGB8,
         KINEMIUM_FRAMEBUFFER_ALPHA_UNPREMULTIPLIED, {128,200,100,40}, 4, {100,50,20,128}, 2},
        {"ABGR8 straight alpha", KINEMIUM_FRAMEBUFFER_ABGR8,
         KINEMIUM_FRAMEBUFFER_ALPHA_UNPREMULTIPLIED, {128,40,100,200}, 4, {100,50,20,128}, 2},
        {"RGB8", KINEMIUM_FRAMEBUFFER_RGB8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {r,g,b,0}, 3, {r,g,b,255}, 1},
        {"BGR8", KINEMIUM_FRAMEBUFFER_BGR8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {b,g,r,0}, 3, {r,g,b,255}, 1},
        {"RGBX8", KINEMIUM_FRAMEBUFFER_RGBX8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {r,g,b,17}, 4, {r,g,b,255}, 1},
        {"BGRX8", KINEMIUM_FRAMEBUFFER_BGRX8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {b,g,r,17}, 4, {r,g,b,255}, 1},
        {"XRGB8", KINEMIUM_FRAMEBUFFER_XRGB8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {17,r,g,b}, 4, {r,g,b,255}, 1},
        {"XBGR8", KINEMIUM_FRAMEBUFFER_XBGR8,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, {17,b,g,r}, 4, {r,g,b,255}, 1}
    };

    for (size_t i = 0; i < sizeof(byte_cases) / sizeof(byte_cases[0]); ++i)
        failures += run_case(context, &byte_cases[i]);

    const uint16_t r16 = 200u * 257u, g16 = 100u * 257u;
    const uint16_t b16 = 40u * 257u, a16 = 65535u;
#define LE16_BYTES(value) (uint8_t)((value) & 0xffu), (uint8_t)((value) >> 8)
    const TestCase sixteen_bit_cases[] = {
        {"RGBA16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_RGBA16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
         {LE16_BYTES(r16), LE16_BYTES(g16), LE16_BYTES(b16), LE16_BYTES(a16)},
         8, {200,100,40,255}, 1},
        {"BGRA16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_BGRA16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
         {LE16_BYTES(b16), LE16_BYTES(g16), LE16_BYTES(r16), LE16_BYTES(a16)},
         8, {200,100,40,255}, 1},
        {"ARGB16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_ARGB16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
         {LE16_BYTES(a16), LE16_BYTES(r16), LE16_BYTES(g16), LE16_BYTES(b16)},
         8, {200,100,40,255}, 1},
        {"ABGR16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_ABGR16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
         {LE16_BYTES(a16), LE16_BYTES(b16), LE16_BYTES(g16), LE16_BYTES(r16)},
         8, {200,100,40,255}, 1},
        {"RGB16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_RGB16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {LE16_BYTES(r16), LE16_BYTES(g16), LE16_BYTES(b16)},
         6, {200,100,40,255}, 1},
        {"BGR16 UNORM little-endian", KINEMIUM_FRAMEBUFFER_BGR16_UNORM_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {LE16_BYTES(b16), LE16_BYTES(g16), LE16_BYTES(r16)},
         6, {200,100,40,255}, 1}
    };
#undef LE16_BYTES
    for (size_t i = 0; i < sizeof(sixteen_bit_cases) / sizeof(sixteen_bit_cases[0]); ++i)
        failures += run_case(context, &sixteen_bit_cases[i]);

    const unsigned red5 = 25, green6 = 50, blue5 = 7;
    const uint8_t packed565_expected[4] = {
        expand5(red5), expand6(green6), expand5(blue5), 255
    };
    const uint16_t rgb565 = (uint16_t)((red5 << 11) | (green6 << 5) | blue5);
    const uint16_t bgr565 = (uint16_t)((blue5 << 11) | (green6 << 5) | red5);
    const TestCase packed_cases[] = {
        {"RGB565 little-endian", KINEMIUM_FRAMEBUFFER_RGB565_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {(uint8_t)rgb565, (uint8_t)(rgb565 >> 8)}, 2,
         {packed565_expected[0], packed565_expected[1], packed565_expected[2], 255}, 1},
        {"BGR565 little-endian", KINEMIUM_FRAMEBUFFER_BGR565_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {(uint8_t)bgr565, (uint8_t)(bgr565 >> 8)}, 2,
         {packed565_expected[0], packed565_expected[1], packed565_expected[2], 255}, 1},
        {"RGB565 big-endian", KINEMIUM_FRAMEBUFFER_RGB565_BE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {(uint8_t)(rgb565 >> 8), (uint8_t)rgb565}, 2,
         {packed565_expected[0], packed565_expected[1], packed565_expected[2], 255}, 1},
        {"BGR565 big-endian", KINEMIUM_FRAMEBUFFER_BGR565_BE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
         {(uint8_t)(bgr565 >> 8), (uint8_t)bgr565}, 2,
         {packed565_expected[0], packed565_expected[1], packed565_expected[2], 255}, 1}
    };
    for (size_t i = 0; i < sizeof(packed_cases) / sizeof(packed_cases[0]); ++i)
        failures += run_case(context, &packed_cases[i]);

    const unsigned red10 = 800, green10 = 400, blue10 = 200;
    const uint32_t rgb10a2 = (red10) | (green10 << 10) | (blue10 << 20) | (3u << 30);
    const uint32_t bgr10a2 = (blue10) | (green10 << 10) | (red10 << 20) | (3u << 30);
    const uint32_t rgb10x2 = (red10) | (green10 << 10) | (blue10 << 20);
    const uint32_t bgr10x2 = (blue10) | (green10 << 10) | (red10 << 20);
    const uint8_t packed10_expected[4] = {
        expand10(red10), expand10(green10), expand10(blue10), 255
    };
#define WORD_BYTES(value) \
    {(uint8_t)(value), (uint8_t)((value) >> 8), \
     (uint8_t)((value) >> 16), (uint8_t)((value) >> 24)}
    const TestCase ten_bit_cases[] = {
        {"RGB10A2 little-endian", KINEMIUM_FRAMEBUFFER_RGB10A2_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, WORD_BYTES(rgb10a2), 4,
         {packed10_expected[0], packed10_expected[1], packed10_expected[2], 255}, 1},
        {"BGR10A2 little-endian", KINEMIUM_FRAMEBUFFER_BGR10A2_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, WORD_BYTES(bgr10a2), 4,
         {packed10_expected[0], packed10_expected[1], packed10_expected[2], 255}, 1},
        {"RGB10X2 little-endian", KINEMIUM_FRAMEBUFFER_RGB10X2_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, WORD_BYTES(rgb10x2), 4,
         {packed10_expected[0], packed10_expected[1], packed10_expected[2], 255}, 1},
        {"BGR10X2 little-endian", KINEMIUM_FRAMEBUFFER_BGR10X2_LE,
         KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE, WORD_BYTES(bgr10x2), 4,
         {packed10_expected[0], packed10_expected[1], packed10_expected[2], 255}, 1}
    };
#undef WORD_BYTES
    for (size_t i = 0; i < sizeof(ten_bit_cases) / sizeof(ten_bit_cases[0]); ++i)
        failures += run_case(context, &ten_bit_cases[i]);

    /* The legacy entry point retains its original premultiplied semantics. */
    uint8_t legacy_bgra[4] = {40, 100, 200, 255};
    if (!Kinemium_SetFramebuffer(context, legacy_bgra, 1, 1, 4,
                                  KINEMIUM_FRAMEBUFFER_BGRA8, false, 255)) {
        fprintf(stderr, "FAIL legacy SetFramebuffer compatibility\n");
        ++failures;
    } else {
        puts("PASS legacy SetFramebuffer compatibility");
    }

    if (Kinemium_SetFramebufferEx(context, legacy_bgra, WIDTH, HEIGHT, 1,
                                  KINEMIUM_FRAMEBUFFER_BGRA8,
                                  KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
                                  false, 255)) {
        fprintf(stderr, "FAIL rejects an undersized row stride\n");
        ++failures;
    } else {
        puts("PASS rejects undersized row stride");
    }
    if (Kinemium_SetFramebufferEx(context, legacy_bgra, 1, 1, 4,
                                  (Kinemium_FramebufferFormat)999,
                                  KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED,
                                  false, 255)) {
        fprintf(stderr, "FAIL rejects unknown pixel formats\n");
        ++failures;
    } else {
        puts("PASS rejects unknown pixel formats");
    }
    if (Kinemium_SetFramebufferEx(context, legacy_bgra, 1, 1, 4,
                                  KINEMIUM_FRAMEBUFFER_BGRA8,
                                  (Kinemium_FramebufferAlphaMode)999,
                                  false, 255)) {
        fprintf(stderr, "FAIL rejects unknown alpha modes\n");
        ++failures;
    } else {
        puts("PASS rejects unknown alpha modes");
    }
    if (!Kinemium_SetFramebufferEx(context, NULL, 0, 0, 0,
                                    KINEMIUM_FRAMEBUFFER_RGBA8,
                                    KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE,
                                    false, 255)) {
        fprintf(stderr, "FAIL clears a framebuffer\n");
        ++failures;
    } else {
        puts("PASS clears a framebuffer");
    }

    Kinemium_Destroy(context);
    if (failures) {
        fprintf(stderr, "%d framebuffer format test(s) failed\n", failures);
        return 1;
    }
    puts("PASS all framebuffer format conversions");
    return 0;
}
