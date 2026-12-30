#include "kine_skia.h"
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <vector>

static constexpr int width = 320;
static constexpr int height = 240;

struct Shape {
    float x, y, width, height, radii[4], exponent, scale;
    bool recorded;
};

static std::vector<uint8_t> render(const Shape &shape, bool clipped) {
    KineSkiaSurface *surface = Kine_Skia_Surface_Create(width, height);
    Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255);
    Kine_Skia_Surface_Save(surface);
    Kine_Skia_Surface_Scale(surface, shape.scale, shape.scale);
    const bool recording = shape.recorded && Kine_Skia_Surface_BeginPicture(surface);
    const float *r = shape.radii;
    if (clipped) {
        Kine_Skia_Surface_ClipSquircleCorners(surface, shape.x, shape.y, shape.width,
            shape.height, r[0], r[1], r[2], r[3], shape.exponent);
        Kine_Skia_Surface_DrawRect(surface, 0, 0, width, height, 255, 255, 255, 255, 0);
    } else {
        Kine_Skia_Surface_DrawSquircleCorners(surface, shape.x, shape.y, shape.width,
            shape.height, r[0], r[1], r[2], r[3], shape.exponent, 255, 255, 255, 255, 0);
    }
    if (recording) {
        KineSkiaPicture *picture = Kine_Skia_Surface_EndPicture(surface);
        Kine_Skia_Surface_DrawPicture(surface, picture);
        Kine_Skia_Picture_Destroy(picture);
    }
    Kine_Skia_Surface_Restore(surface);
    std::vector<uint8_t> pixels(width * height * 4);
    if (!Kine_Skia_Surface_ReadPixels(surface, 0, 0, width, height, pixels.data(), width * 4)) {
        std::fprintf(stderr, "could not read the surface\n");
        std::exit(1);
    }
    Kine_Skia_Surface_Destroy(surface);
    return pixels;
}

static std::vector<uint8_t> outline(const Shape &shape, float stroke, bool path) {
    KineSkiaSurface *surface = Kine_Skia_Surface_Create(width, height);
    Kine_Skia_Surface_Clear(surface, 0, 0, 0, 255);
    Kine_Skia_Surface_SetPixelSnap(surface, 0);
    if (path) Kine_Skia_Surface_Rotate(surface, 0.0145f);
    Kine_Skia_Surface_Scale(surface, shape.scale, shape.scale);
    const float *r = shape.radii;
    Kine_Skia_Surface_DrawSquircleCorners(surface, shape.x, shape.y, shape.width, shape.height,
        r[0], r[1], r[2], r[3], shape.exponent, 255, 128, 64, 200, stroke);
    std::vector<uint8_t> pixels(width * height * 4);
    if (!Kine_Skia_Surface_ReadPixels(surface, 0, 0, width, height, pixels.data(), width * 4)) std::exit(1);
    Kine_Skia_Surface_Destroy(surface);
    return pixels;
}

int main() {
    const Shape shapes[] = {
        {10, 10, 200, 150, {24, 24, 24, 24}, 4, 1, false},
        {10, 10, 100, 100, {50, 50, 50, 50}, 2, 1, false},
        {10, 10, 100, 100, {50, 50, 50, 50}, 8, 1, false},
        {5, 5, 90, 60, {0, 6, 14, 30}, 4, 1.6875f, false},
        {5, 5, 90, 60, {12, 12, 12, 12}, 5, 1.6875f, true},
        {5, 5, 90, 60, {0, 0, 0, 0}, 4, 1.5f, false},
        {5, 5, 40, 20, {4, 4, 4, 4}, 4, 2.8125f, true},
    };
    bool ok = true;
    int index = 0;
    for (const Shape &shape : shapes) {
        const auto expected = render(shape, false);
        const auto actual = render(shape, true);
        int worst = 0, covered = 0;
        long total = 0;
        for (size_t i = 0; i < expected.size(); i += 4) {
            const int difference = std::abs(int(expected[i]) - int(actual[i]));
            worst = std::max(worst, difference);
            total += difference;
            covered += expected[i] > 127;
        }
        std::printf("shape %d: worst=%d total=%ld covered=%d\n", index++, worst, total, covered);
        ok = ok && covered > 0 && worst <= 40 && total <= covered;
    }
    const Shape large[] = {
        {20, 20, 280, 200, {12, 12, 12, 12}, 4, 1, false},
        {10, 10, 160, 110, {4, 9, 0, 20}, 4, 1.6875f, false},
    };
    for (const Shape &shape : large) {
        for (const float stroke : {0.0f, 1.0f, 2.0f}) {
            const auto expected = outline(shape, stroke, true);
            const auto actual = outline(shape, stroke, false);
            int worst = 0;
            long total = 0, covered = 0;
            for (size_t i = 0; i < expected.size(); i += 4) {
                const int difference = std::abs(int(expected[i]) - int(actual[i]));
                worst = std::max(worst, difference);
                total += difference;
                covered += expected[i] > 40;
            }
            std::printf("large %.4f stroke %.0f: worst=%d total=%ld covered=%ld\n",
                shape.scale, stroke, worst, total, covered);
            ok = ok && covered > 0 && worst <= 48 && total <= covered * 10;
        }
    }
    if (!ok) std::fprintf(stderr, "squircle clip does not match the drawn squircle\n");
    return ok ? 0 : 1;
}
