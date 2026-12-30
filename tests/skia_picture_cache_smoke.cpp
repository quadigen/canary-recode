#include "kine_skia.h"
#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <vector>

static constexpr int width = 320;
static constexpr int height = 240;

static void panel(KineSkiaSurface *surface, float x, float y) {
    for (int i = 0; i < 6; ++i) {
        const float top = y + i * 22.5f;
        Kine_Skia_Surface_DrawSquircle(surface, x, top, 140, 20, 6, 4, 40, 90, 200, 180, 0);
        Kine_Skia_Surface_DrawSquircle(surface, x, top, 140, 20, 6, 4, 220, 60, 60, 255, 1.5f);
        Kine_Skia_Surface_DrawRect(surface, x + 8, top + 6, 60, 7, 255, 255, 255, 120, 0);
    }
}

static std::vector<uint8_t> pixels(KineSkiaSurface *surface) {
    std::vector<uint8_t> result(width * height * 4);
    if (!Kine_Skia_Surface_ReadPixels(surface, 0, 0, width, height, result.data(), width * 4)) std::exit(1);
    return result;
}

static int difference(const std::vector<uint8_t> &a, const std::vector<uint8_t> &b) {
    int worst = 0;
    for (size_t i = 0; i < a.size(); ++i) worst = std::max(worst, std::abs(int(a[i]) - int(b[i])));
    return worst;
}

int main() {
    KineSkiaSurface *surface = Kine_Skia_Surface_Create(width, height);
    Kine_Skia_Surface_Scale(surface, 1.6875f, 1.6875f);
    Kine_Skia_Surface_BeginPicture(surface);
    panel(surface, 9, 7);
    KineSkiaPicture *picture = Kine_Skia_Surface_EndPicture(surface);

    const auto draw = [&](float offset, float clip) {
        Kine_Skia_Surface_Clear(surface, 20, 28, 41, 255);
        Kine_Skia_Surface_Save(surface);
        Kine_Skia_Surface_ClipRect(surface, 0, 0, clip, clip);
        Kine_Skia_Surface_Translate(surface, offset, 0);
        Kine_Skia_Surface_DrawPicture(surface, picture);
        Kine_Skia_Surface_Restore(surface);
        return pixels(surface);
    };
    bool ok = true;
    const auto check = [&](const char *name, bool passed, int value) {
        std::printf("%s: %s (%d)\n", name, passed ? "ok" : "FAILED", value);
        ok = ok && passed;
    };

    Kine_Skia_SetPictureRasterCache(0);
    const auto expected = draw(0, 400), moved = draw(5, 400), clipped = draw(0, 50);
    check("content was drawn", difference(expected, moved) > 40, difference(expected, moved));

    Kine_Skia_SetPictureRasterCache(1);
    int worst = 0;
    for (int i = 0; i < 8; ++i) worst = std::max(worst, difference(expected, draw(0, 400)));
    check("still panel is cached", Kine_Skia_GetPictureRasterCount() == 1, Kine_Skia_GetPictureRasterCount());
    check("cached panel looks the same", worst <= 3, worst);
    worst = difference(moved, draw(5, 400));
    check("moved panel is redrawn", worst <= 3 && Kine_Skia_GetPictureRasterCount() == 0, worst);
    for (int i = 0; i < 8; ++i) draw(0, 400);
    worst = difference(clipped, draw(0, 50));
    check("clipped panel is redrawn", worst <= 3, worst);
    for (int i = 0; i < 8; ++i) draw(0, 400);
    Kine_Skia_Picture_Destroy(picture);
    check("destroyed panel is released", Kine_Skia_GetPictureRasterCount() == 0, Kine_Skia_GetPictureRasterCount());
    Kine_Skia_Surface_Destroy(surface);
    return ok ? 0 : 1;
}
