#include "kine_filament_shim.h"
#include "kine_vulkan_compositor.h"
#include <filament/Engine.h>
#include <filament/Options.h>
#include <filament/View.h>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <functional>
#include <string>
#include <utility>
#include <vector>

extern "C" int Kine_OdinCompositor_CopySwapchainBackend(uint32_t, KineVulkanSwapchainBackend*) {
    return 0;
}

namespace {
constexpr int WIDTH = 320;
constexpr int HEIGHT = 200;
using Pixels = std::vector<uint8_t>;

void require(bool condition, const std::string& message) {
    if (!condition) {
        std::fprintf(stderr, "VISUAL_EFFECTS_FAIL: %s\n", message.c_str());
        std::exit(1);
    }
}

struct Region {
    int left = 0, top = 0, right = WIDTH, bottom = HEIGHT;
};

struct Harness {
    KineFilamentContext* context = nullptr;
    filament::Engine* engine = nullptr;
    filament::View* view = nullptr;
    KineFilamentMesh* mesh = nullptr;
    std::vector<KineFilamentDrawItem> items;
    uint64_t version = 1;

    Harness() {
        context = Kine_Filament_Create(WIDTH, HEIGHT);
        require(context, "create the headless renderer");
        engine = static_cast<filament::Engine*>(Kine_Filament_GetEngine(context));
        view = static_cast<filament::View*>(Kine_Filament_GetView(context));
        mesh = Kine_Filament_CreateMesh(context, 1);
        require(engine && view && mesh, "engine, view and mesh");
        Kine_Filament_SetCameraPerspective(context, 60.0, double(WIDTH) / HEIGHT, 0.1, 2000.0);
        Kine_Filament_SetAntiAliasing(context, false, false, false, 1);
        Kine_Filament_SetDithering(context, false);
        Kine_Filament_SetShadowOptions(context, false, 0);
        sun(0.35f, 0.85f, 0.25f);
    }
    ~Harness() { Kine_Filament_Destroy(context); }

    void sun(float x, float y, float z) {
        Kine_Filament_SetSkyAtmosphere(context, x, y, z, 0.32f, 0.58f, 0.95f, 0.78f, 0.86f, 1.0f,
                0.10f, 0.12f, 0.14f, 100000.0f);
    }
    void camera(float ex, float ey, float ez, float tx, float ty, float tz) {
        Kine_Filament_SetCameraLookAt(context, ex, ey, ez, tx, ty, tz, 0, 1, 0);
    }
    size_t box(float x, float y, float z, float sx, float sy, float sz, float r, float g, float b) {
        KineFilamentDrawItem item{};
        item.mesh = mesh;
        item.materialKind = KINE_MAT_DEFAULT;
        item.r = r;
        item.g = g;
        item.b = b;
        item.param1 = 0.8f;
        item.param3 = 1.0f;
        item.transmission = 1.0f;
        item.flags = KINE_FILAMENT_DRAW_CULLING | KINE_FILAMENT_DRAW_RECEIVE_SHADOWS |
                KINE_FILAMENT_DRAW_CAST_SHADOWS;
        item.transform[0] = sx;
        item.transform[5] = sy;
        item.transform[10] = sz;
        item.transform[15] = 1.0f;
        item.transform[3] = x;
        item.transform[7] = y;
        item.transform[11] = z;
        items.push_back(item);
        ++version;
        return items.size() - 1;
    }
    void move(size_t index, float x, float y, float z) {
        items[index].transform[3] = x;
        items[index].transform[7] = y;
        items[index].transform[11] = z;
        ++version;
    }
    Pixels frame(float dt = 1.0f / 60.0f) {
        Pixels raw(size_t(WIDTH) * HEIGHT * 4, 0);
        Kine_Filament_Viewport_Begin(context);
        Kine_Filament_DrawMeshListVersioned(context, items.data(), uint32_t(items.size()), 77, version);
        Kine_Filament_Viewport_RenderFrame(context, dt, true);
        engine->flushAndWait();
        Kine_Filament_ReadPixels(context, raw.data());
        return raw;
    }
    Pixels settled(int count = 3, float dt = 1.0f / 60.0f) {
        Pixels result;
        for (int i = 0; i < count; ++i)
            result = frame(dt);
        return result;
    }
};

void capture(const std::string& name, const Pixels& pixels) {
    const char* directory = std::getenv("KINE_EFFECT_CAPTURE");
    if (!directory || !directory[0]) return;
    std::ofstream file(std::string(directory) + "/" + name + ".ppm", std::ios::binary);
    file << "P6\n" << WIDTH << " " << HEIGHT << "\n255\n";
    for (size_t i = 0; i < pixels.size(); i += 4)
        file.write(reinterpret_cast<const char*>(&pixels[i]), 3);
    require(file.good(), "write capture " + name);
}

double channel(const Pixels& pixels, int c, Region region = {}) {
    double sum = 0;
    for (int y = region.top; y < region.bottom; ++y)
        for (int x = region.left; x < region.right; ++x)
            sum += pixels[(size_t(y) * WIDTH + x) * 4 + c];
    return sum / ((region.right - region.left) * (region.bottom - region.top));
}

double luma(const Pixels& pixels, Region region = {}) {
    return 0.2126 * channel(pixels, 0, region) + 0.7152 * channel(pixels, 1, region) +
            0.0722 * channel(pixels, 2, region);
}

double difference(const Pixels& a, const Pixels& b, Region region = {}) {
    double sum = 0;
    for (int y = region.top; y < region.bottom; ++y)
        for (int x = region.left; x < region.right; ++x)
            for (int c = 0; c < 3; ++c) {
                const size_t i = (size_t(y) * WIDTH + x) * 4 + c;
                sum += std::abs(int(a[i]) - int(b[i]));
            }
    return sum / ((region.right - region.left) * (region.bottom - region.top) * 3);
}

int brightPixels(const Pixels& pixels, const Pixels& base, int threshold, Region region = {}) {
    int count = 0;
    for (int y = region.top; y < region.bottom; ++y)
        for (int x = region.left; x < region.right; ++x) {
            const size_t i = (size_t(y) * WIDTH + x) * 4;
            int delta = 0;
            for (int c = 0; c < 3; ++c)
                delta = std::max(delta, int(pixels[i + c]) - int(base[i + c]));
            count += delta > threshold;
        }
    return count;
}

void effect(Harness& h, int id, bool enabled, std::vector<float> values) {
    Kine_Filament_SetAdvancedEffect(h.context, id, enabled, values.data(), int(values.size()));
}

void atmosphereCase() {
    Harness h;
    h.camera(0, 6, 0, 0, 6, 100);
    h.box(0, -1, 300, 900, 2, 900, 0.5f, 0.5f, 0.5f);
    h.box(0, 40, 600, 160, 120, 20, 0.1f, 0.1f, 0.1f);
    const auto set = [&](bool enabled, float density, float haze, float glare) {
        effect(h, 24, enabled, {density, 0, haze, glare, 1.0f, 0.55f, 0.25f, 0.2f, 0.3f, 0.8f});
        h.sun(0.0f, 0.30f, 1.0f);
    };
    h.sun(0.0f, 0.30f, 1.0f);
    const Pixels unset = h.settled();
    set(true, 0.3f, 0, 0);
    const Pixels neutral = h.settled();
    require(difference(unset, neutral) < 0.5, "default Atmosphere values must keep the current look");
    set(true, 0.3f, 4, 0);
    const Pixels hazy = h.settled();
    set(true, 0.3f, 4, 1);
    const Pixels glaring = h.settled();
    set(true, 1.0f, 0, 0);
    const Pixels dense = h.settled();
    set(false, 1.0f, 4, 1);
    const Pixels disabled = h.settled();
    capture("atmosphere-neutral", neutral);
    capture("atmosphere-haze", hazy);
    capture("atmosphere-glare", glaring);
    capture("atmosphere-dense", dense);
    capture("atmosphere-disabled", disabled);
    const Region horizon{0, 75, 60, 95};
    const Region tower{130, 72, 190, 90};
    std::printf("ATMOSPHERE haze=%.2f glare=%.2f dense=%.2f->%.2f disabled=%.2f\n",
            difference(neutral, hazy, horizon), luma(glaring) - luma(hazy), luma(neutral, tower),
            luma(dense, tower), luma(disabled, tower));
    require(difference(neutral, hazy, horizon) > 6, "Haze must tint the horizon");
    require(luma(glaring) > luma(hazy) + 1, "Glare must brighten the sky around the sun");
    require(luma(dense, tower) > luma(neutral, tower) + 5, "Density must thicken distance haze");
    require(luma(disabled, tower) < luma(neutral, tower) - 2, "Enabled = false must remove distance haze");
}

void nightSkyCase() {
    Harness h;
    h.camera(0, 5, 0, 0, 60, 80);
    h.sun(0.0f, -0.55f, -0.8f);
    const Pixels plain = h.settled();
    const auto set = [&](float stars, float moonSize, float phase, float aurora) {
        effect(h, 25, true, {stars, 1, 0, moonSize, phase, 1, aurora, 0, 0.4f});
    };
    set(1, 0, 0.5f, 0);
    const Pixels stars = h.settled();
    set(0, 12, 0.5f, 0);
    const Pixels fullMoon = h.settled();
    set(0, 12, 0.25f, 0);
    const Pixels halfMoon = h.settled();
    set(0, 12, 0.0f, 0);
    const Pixels newMoon = h.settled();
    set(0, 0, 0.5f, 1);
    const Pixels aurora = h.settled();
    set(1, 12, 0.35f, 1);
    capture("nightsky-all", h.settled());
    capture("nightsky-stars", stars);
    capture("nightsky-moon", fullMoon);
    capture("nightsky-halfmoon", halfMoon);
    capture("nightsky-aurora", aurora);
    const int starCount = brightPixels(stars, plain, 20);
    const int full = brightPixels(fullMoon, plain, 40);
    const int half = brightPixels(halfMoon, plain, 40);
    const int dark = brightPixels(newMoon, plain, 40);
    std::printf("NIGHT_SKY stars=%d full=%d half=%d new=%d aurora=%.2f\n", starCount, full, half, dark,
            channel(aurora, 1) - channel(plain, 1));
    require(starCount > 25 && starCount < WIDTH * HEIGHT / 10, "stars must be sparse points");
    require(full > 300, "a full moon must light its disc");
    require(half > full / 4 && half < full * 3 / 4, "a quarter moon must light about half the disc");
    require(dark < full / 20, "a new moon must be dark");
    require(channel(aurora, 1) > channel(plain, 1) + 2, "the aurora must add green light");
    h.sun(0.35f, 0.85f, 0.25f);
    set(1, 12, 0.5f, 1);
    const Pixels dayOn = h.settled();
    effect(h, 25, false, {1, 1, 0, 12, 0.5f, 1, 1, 0, 0.4f});
    const Pixels dayOff = h.settled();
    require(difference(dayOn, dayOff) < 0.5, "the night sky must fade out in daylight");
    h.sun(0.0f, -0.55f, -0.8f);
    set(1, 0, 0.5f, 0);
    h.box(0, 60, 80, 400, 400, 2, 0.1f, 0.1f, 0.1f);
    const Pixels coveredOn = h.settled();
    effect(h, 25, false, {1, 1, 0, 0, 0.5f, 1, 0, 0, 0.4f});
    require(difference(coveredOn, h.settled()) < 0.5, "geometry must hide the stars");
}

KineFilamentWaterParams stillWater(bool planar) {
    KineFilamentWaterParams water{};
    water.octaves = 1;
    water.waveScale = 1;
    water.absorptionR = 0.35f;
    water.absorptionG = 0.09f;
    water.absorptionB = 0.04f;
    water.clearCoat = 1;
    water.clearCoatRoughness = 0.04f;
    water.planarReflection = planar ? 1.0f : 0.0f;
    return water;
}

double largestRowStep(const Pixels& on, const Pixels& off, int top, int bottom) {
    double largest = 0, previous = 0;
    for (int y = top; y < bottom; ++y) {
        const Region row{20, y, WIDTH - 20, y + 1};
        const double value = channel(on, 1, row) - channel(off, 1, row);
        if (y > top) largest = std::max(largest, std::abs(value - previous));
        previous = value;
    }
    return largest;
}

void nightReflectionCase() {
    Harness h;
    h.sun(0.0f, -0.55f, -0.8f);
    h.camera(0, 6, 0, 0, -12, 40);
    const auto water = stillWater(true);
    Kine_Filament_SetWaterParams(h.context, &water);
    h.box(0, -1, 0, 1500, 2, 1500, 0.1f, 0.2f, 0.3f);
    h.items.back().materialKind = KINE_MAT_WATER;
    const auto sky = [&](float aurora) { effect(h, 25, true, {0, 0, 0, 0, 0.5f, 0, aurora, 0, 0.4f}); };
    sky(0);
    const Pixels dark = h.settled(4);
    sky(10);
    const Pixels lit = h.settled(4);
    capture("nightreflect", lit);
    const Region nearWater{20, 70, WIDTH - 20, 120};
    const double reflected = channel(lit, 1, nearWater) - channel(dark, 1, nearWater);
    std::printf("NIGHT_REFLECTION near=%.2f\n", reflected);
    require(reflected > 3, "water close to the camera must reflect sky that is above the screen");
}

void puddleSkyCase() {
    Harness h;
    h.camera(0, 3, 0, 0, 2.2f, 10);
    h.box(0, -1, 0, 600, 2, 600, 0.05f, 0.05f, 0.05f);
    const auto weather = [&](float puddles) { effect(h, 23, true, {0, puddles, 0, 0, 0}); };
    effect(h, 23, false, {0, 0, 0, 0, 0});
    const Pixels dry = h.settled(4);
    weather(1);
    const Pixels wet = h.settled(4);
    capture("puddlesky", wet);
    const double step = largestRowStep(wet, dry, HEIGHT / 2 + 25, HEIGHT - 4);
    std::printf("PUDDLE_SKY wet=%.2f step=%.2f\n", difference(wet, dry), step);
    require(difference(wet, dry) > 1, "puddles must show on the ground");
    require(step < 5, "a puddle must not show where the screen ends");
}

void rainCase() {
    Harness h;
    h.camera(0, 2, 0, 0, 2, 10);
    h.box(0, -1, 0, 120, 2, 120, 0.12f, 0.12f, 0.12f);
    h.box(0, 20, 45, 120, 60, 2, 0.12f, 0.12f, 0.12f);
    const auto rain = [&](float amount) { effect(h, 23, true, {0, 0, amount, 0, 0}); };
    const auto amount = [&](float value, Region region) {
        rain(0);
        const Pixels dry = h.settled(4, 0);
        rain(value);
        return difference(h.settled(4, 0), dry, region);
    };
    h.settled(4);
    const Region air{0, 0, WIDTH, HEIGHT / 2}, all{};
    rain(0);
    const Pixels dry = h.settled(4, 0);
    rain(1);
    const Pixels wet = h.settled(4, 0);
    capture("rain", wet);
    const int streaks = brightPixels(wet, dry, 8, air);
    const double heavy = difference(wet, dry, all), light = amount(0.25f, all);
    rain(1);
    const double repeat = difference(h.settled(4, 0), wet);
    h.camera(0.6f, 2, 0, 0.6f, 2, 10);
    const Pixels aside = h.settled(4, 0);
    rain(0);
    const Pixels asideDry = h.settled(4, 0);
    double parallax = 0, streak = 0;
    for (int y = 0; y < HEIGHT / 2; ++y)
        for (int x = 0; x < WIDTH; ++x) {
            const size_t i = (size_t(y) * WIDTH + x) * 4 + 1;
            const int before = int(wet[i]) - int(dry[i]), after = int(aside[i]) - int(asideDry[i]);
            parallax += std::abs(before - after);
            streak += std::abs(before);
        }
    rain(1);
    h.camera(0, 2, 0, 0, 2, 10);
    h.settled(4, 0);
    const double falling = difference(h.settled(3), wet, air);
    const size_t roof = h.box(0, 8, 0, 110, 1, 82, 0.12f, 0.12f, 0.12f);
    const double covered = amount(1, all);
    h.move(roof, 0, 8, -36);
    const double porch = amount(1, all);
    capture("rain-porch", h.settled(2, 0));
    h.items[roof].materialKind = KINE_MAT_GLASS;
    h.items[roof].transmission = 0.9f;
    h.move(roof, 0, 8, 0);
    const double glass = amount(1, {0, HEIGHT * 3 / 5, WIDTH, HEIGHT});
    h.items.pop_back();
    h.box(0, 2, 0.6f, 6, 6, 0.2f, 0.12f, 0.12f, 0.12f);
    const double wall = amount(1, all);
    h.items.pop_back();
    ++h.version;
    h.camera(0, 5, 0, 0, 0, 5);
    const double ground = amount(1, all);
    capture("rain-ground", h.settled(2, 0));
    std::printf("RAIN streaks=%d heavy=%.2f light=%.2f repeat=%.3f parallax=%.2f falling=%.2f covered=%.3f porch=%.2f "
                "glass=%.3f wall=%.3f ground=%.2f\n", streaks, heavy, light, repeat, parallax / std::max(streak, 1.0),
            falling, covered, porch, glass, wall, ground);
    require(streaks > 300, "rain must be visible");
    require(light > 0 && light < heavy * 0.6, "Rain must control how much falls");
    require(repeat == 0, "rain must stand still while time does");
    require(parallax > streak * 0.5, "rain must move against the background when the camera moves");
    require(falling > 0.2, "rain must fall");
    require(covered < heavy * 0.03, "a roof must keep the rain out");
    require(porch > heavy * 0.15 && porch < heavy * 0.95, "rain must still fall outside the roof");
    require(glass < heavy * 0.03, "a glass roof must keep the rain out");
    require(wall < heavy * 0.1, "a wall must hide the rain behind it");
}

void snowfallCase() {
    Harness h;
    h.camera(0, 2, 0, 0, 2, 10);
    h.box(0, -1, 0, 120, 2, 120, 0.12f, 0.12f, 0.12f);
    h.box(0, 20, 45, 120, 60, 2, 0.12f, 0.12f, 0.12f);
    const auto snow = [&](float amount) { effect(h, 23, true, {0, 0, 0, amount, 0}); };
    const Region air{0, 0, WIDTH, HEIGHT / 2};
    h.settled(4);
    snow(0);
    const Pixels clear = h.settled(4, 0);
    snow(1);
    const Pixels falling = h.settled(4, 0);
    capture("snowfall", falling);
    const int flakes = brightPixels(falling, clear, 8, air);
    h.camera(0.6f, 2, 0, 0.6f, 2, 10);
    const Pixels aside = h.settled(4, 0);
    const double parallax = difference(aside, falling, air), shown = difference(falling, clear, air);
    h.camera(0, 2, 0, 0, 2, 10);
    h.box(0, 8, 0, 110, 1, 82, 0.12f, 0.12f, 0.12f);
    const Pixels sheltered = h.settled(4, 0);
    snow(0);
    const double covered = difference(sheltered, h.settled(4, 0), air);
    std::printf("SNOWFALL flakes=%d shown=%.2f parallax=%.2f covered=%.3f\n", flakes, shown, parallax, covered);
    require(flakes > 200, "falling snow must be visible");
    require(parallax > shown * 0.5, "flakes must move against the background when the camera moves");
    require(covered < shown * 0.05, "a roof must keep the flakes out");
}

void snowPushCase() {
    Harness h;
    h.box(0, -1, 0, 120, 2, 120, 0.3f, 0.12f, 0.1f);
    const size_t buried = h.box(8, 0.3f, 6, 1.5f, 0.6f, 1.5f, 1, 0, 0);
    h.camera(0, 9, -9, 0, 0, 3);
    const auto snow = [&](float amount, float depth) { effect(h, 23, true, {0, 0, 0, amount, depth}); };
    const auto redness = [](const Pixels& image) {
        int count = 0;
        for (size_t i = 0; i < image.size(); i += 4) count += image[i] > image[i + 1] + 60;
        return count;
    };
    snow(0, 1.2f);
    const Pixels bare = h.settled(4, 0);
    snow(0.6f, 2);
    const Pixels fresh = h.settled(4, 0);
    capture("snow-fresh", fresh);
    const int bareRed = redness(bare), snowRed = redness(fresh);
    const auto walk = [&](float clearance) {
        for (int step = 0; step <= 40; ++step) {
            const KineFilamentSnowPusher pusher{{-6 + step * 0.25, 1.5 + clearance, 3}, 7,
                    {{0, 1.5f, 0}, {1, 0, 0}, {0, 0, 1}}, 1.5f + clearance, KINE_SNOW_PUSHER_CYLINDER};
            Kine_Filament_SetSnowPushers(h.context, &pusher, 1);
            h.frame(0);
        }
    };
    walk(5);
    const double jumped = difference(h.settled(3, 0), fresh);
    walk(0);
    const Pixels pushed = h.settled(3, 0);
    capture("snow-pushed", pushed);
    const double trail = difference(pushed, fresh, {60, 70, 200, 130});
    const double untouched = difference(pushed, fresh, {0, 160, WIDTH, HEIGHT});
    h.items.erase(h.items.begin() + long(buried));
    ++h.version;
    h.box(0, 5, 14, 80, 12, 1, 0.02f, 0.02f, 0.02f);
    h.camera(5, 1.6f, -7, 5, 1.6f, 3);
    const Pixels pile = h.settled(3, 0);
    capture("snow-pile", pile);
    const Region above{130, 90, 190, 102};
    const double piled = luma(pile, above);
    snow(0, 0);
    h.settled(2, 0);
    snow(0.6f, 2);
    Kine_Filament_SetSnowPushers(h.context, nullptr, 0);
    const double level = luma(h.settled(3, 0), above);
    h.box(0, 9, 0, 110, 1, 110, 0.1f, 0.1f, 0.1f);
    h.camera(0, 6, -8, 0, 0, 3);
    const Pixels indoor = h.settled(3, 0);
    snow(0, 0);
    const double indoors = difference(indoor, h.settled(3, 0), {0, 60, WIDTH, HEIGHT});
    std::printf("SNOW red=%d->%d jumped=%.3f trail=%.2f untouched=%.3f pile=%.1f level=%.1f indoors=%.3f\n", bareRed,
            snowRed, jumped, trail, untouched, piled, level, indoors);
    require(bareRed > 50 && snowRed == 0, "deep snow must bury a low object");
    require(jumped == 0, "a character above the snow must not push it");
    require(trail > 3, "walking must leave a trail");
    require(untouched < 0.3, "snow away from the character must stay");
    require(piled > level + 15, "pushed snow must pile up ahead of the character");
    require(indoors < 0.5, "a roof must keep the ground free of snow");
}

void snowPartsCase() {
    Harness h;
    h.box(0, -1, 0, 120, 2, 120, 0.3f, 0.12f, 0.1f);
    h.camera(0, 14, 2.9, 0, 0, 3);
    const auto trail = [&](const char* name, std::array<double, 3> from, std::array<double, 3> to,
            const float (&axes)[3][3], int shape) {
        effect(h, 23, true, {0, 0, 0, 0, 1});
        h.settled(2, 0);
        Kine_Filament_SetSnowPushers(h.context, nullptr, 0);
        effect(h, 23, true, {0, 0, 0, 1, 1});
        const Pixels fresh = h.settled(3, 0);
        for (int step = 0; step <= 40; ++step) {
            KineFilamentSnowPusher pusher{};
            for (int i = 0; i < 3; ++i) pusher.position[i] = from[i] + (to[i] - from[i]) * step / 40;
            pusher.id = 9;
            std::copy(&axes[0][0], &axes[0][0] + 9, &pusher.axes[0][0]);
            pusher.ground = float(pusher.position[1]);
            pusher.shape = shape;
            Kine_Filament_SetSnowPushers(h.context, &pusher, 1);
            h.frame(0);
        }
        Kine_Filament_SetSnowPushers(h.context, nullptr, 0);
        const Pixels pushed = h.settled(3, 0);
        capture(name, pushed);
        return std::array<double, 3>{difference(pushed, fresh, {110, 85, 210, 115}),
                difference(pushed, fresh, {110, 60, 210, 80}), difference(pushed, fresh, {0, 0, WIDTH, 25})};
    };
    const float crate[3][3] = {{1.5f, 0, 0}, {0, 1, 0}, {0, 0, 3.5f}};
    const float ball[3][3] = {{1.5f, 0, 0}, {0, 1.5f, 0}, {0, 0, 1.5f}};
    const auto wide = trail("snow-crate", {-7, 1, 3}, {7, 1, 3}, crate, KINE_SNOW_PUSHER_BOX);
    const auto groove = trail("snow-ball", {-7, 1.5, 3}, {7, 1.5, 3}, ball, KINE_SNOW_PUSHER_BALL);
    const auto above = trail("snow-above", {-7, 4, 3}, {7, 4, 3}, crate, KINE_SNOW_PUSHER_BOX);
    const auto drop = trail("snow-drop", {0, 8, 3}, {0, 1, 3}, crate, KINE_SNOW_PUSHER_BOX);
    std::printf("SNOW_PARTS crate=%.2f/%.2f/%.2f ball=%.2f/%.2f above=%.2f drop=%.2f\n", wide[0], wide[1], wide[2],
            groove[0], groove[1], above[0], drop[0]);
    require(wide[0] > 3 && wide[1] > 3, "a crate must clear a trail as wide as itself");
    require(wide[2] < 0.3, "snow away from the crate must stay");
    require(groove[0] > 2 && groove[1] < wide[1] * 0.3, "a ball must leave a narrower groove than the crate");
    require(above[0] < 0.3, "a part above the snow must not push it");
    require(drop[0] > 2, "a part that lands must dent the snow");
}

void snowShapesCase() {
    Harness h;
    KineFilamentMesh* sphere = Kine_Filament_CreateMesh(h.context, 2);
    require(sphere, "create the sphere mesh");
    h.box(0, -1, 0, 120, 2, 120, 0.3f, 0.12f, 0.1f);
    const auto ball = [&](float x, float y, float z, float size) {
        h.items[h.box(x, y, z, size, size, size, 0.8f, 0.1f, 0.05f)].mesh = sphere;
    };
    ball(-2.5f, 2, 8, 4);
    ball(1.2f, 0.75f, 5, 1.5f);
    ball(7, 5, 16, 10);
    h.box(2.8f, 1, 8, 2, 2, 2, 0.8f, 0.1f, 0.05f);
    h.box(-0.2f, 1.5f, 4.5f, 0.4f, 3, 0.4f, 0.8f, 0.1f, 0.05f);
    h.camera(0, 4.5f, -1, 0, 1.2f, 8);
    effect(h, 23, true, {0, 0, 0, 0, 0.8f});
    const Pixels bare = h.settled(4, 0);
    effect(h, 23, true, {0, 0, 0, 1, 0.8f});
    const Pixels wide = h.settled(4, 0);
    h.camera(-2.5f, 3.6f, 2.5f, -2.5f, 2.6f, 8);
    const Pixels near = h.settled(4, 0);
    h.camera(2.7f, 4, 4.4f, 2.8f, 1.6f, 8);
    const Pixels crate = h.settled(4, 0);
    h.camera(-1.2f, 2, 2.4f, -0.2f, 0.8f, 4.7f);
    const Pixels pole = h.settled(4, 0);
    capture("snow-shapes-pole", pole);
    capture("snow-shapes-bare", bare);
    capture("snow-shapes", wide);
    capture("snow-shapes-ball", near);
    capture("snow-shapes-crate", crate);
    const auto pale = [](const Pixels& image, Region region) {
        int count = 0;
        for (int y = region.top; y < region.bottom; ++y)
            for (int x = region.left; x < region.right; ++x) {
                const size_t i = (size_t(y) * WIDTH + x) * 4;
                count += image[i] > 130 && image[i + 1] > 130;
            }
        return count;
    };
    const int cap = pale(near, {145, 42, 175, 60}), tower = pale(near, {130, 26, 190, 35});
    const int shards = pale(near, {115, 100, 205, 145}), top = pale(crate, {120, 80, 200, 105});
    std::printf("SNOW_SHAPES cap=%d tower=%d shards=%d crate=%d\n", cap, tower, shards, top);
    require(cap > 400, "snow must lie on top of a ball");
    require(tower < 100, "snow must not tower over a ball");
    require(shards < 60, "snow must not hang off the sides of a ball");
    require(top > 1500, "snow must cover the top of a crate");
}

void causticsCase() {
    Harness h;
    h.camera(0, 18, -18, 0, 0, 6);
    h.box(0, -1, 0, 80, 2, 80, 0.5f, 0.5f, 0.5f);
    const Pixels plain = h.settled();
    const auto set = [&](float intensity, float level) {
        effect(h, 26, true, {intensity, 4, 1, level, 40});
    };
    set(1, 6);
    const Pixels lit = h.settled();
    const Pixels later = h.settled(30);
    set(1, -5);
    const Pixels above = h.settled();
    capture("caustics-off", plain);
    capture("caustics-on", lit);
    std::printf("CAUSTICS on=%.2f moved=%.2f above=%.2f\n", difference(plain, lit), difference(lit, later),
            difference(plain, above));
    require(brightPixels(lit, plain, 12) > 500, "caustics must brighten patches of the submerged floor");
    require(difference(lit, later) > 0.5, "caustics must move");
    require(difference(plain, above) < 1.0, "surfaces above the water level must not change");
}

void lutCase() {
    Harness h;
    h.camera(0, 6, -20, 0, 2, 0);
    h.box(0, -1, 0, 80, 2, 80, 0.7f, 0.4f, 0.2f);
    const Pixels plain = h.settled();
    constexpr int size = 9;
    std::vector<float> identity, swapped;
    for (int b = 0; b < size; ++b)
        for (int g = 0; g < size; ++g)
            for (int r = 0; r < size; ++r) {
                const float rgb[3] = {r / float(size - 1), g / float(size - 1), b / float(size - 1)};
                identity.insert(identity.end(), {rgb[0], rgb[1], rgb[2]});
                swapped.insert(swapped.end(), {rgb[2], rgb[1], rgb[0]});
            }
    require(Kine_Filament_SetColorLut(h.context, identity.data(), size, 1.0f), "accept an identity table");
    const Pixels same = h.settled();
    require(Kine_Filament_SetColorLut(h.context, swapped.data(), size, 1.0f), "accept a swapped table");
    const Pixels full = h.settled();
    require(Kine_Filament_SetColorLut(h.context, swapped.data(), size, 0.5f), "accept half intensity");
    const Pixels half = h.settled();
    require(!Kine_Filament_SetColorLut(h.context, swapped.data(), 1, 1.0f), "reject a one entry table");
    require(Kine_Filament_SetColorLut(h.context, nullptr, 0, 0.0f), "clear the table");
    const Pixels cleared = h.settled();
    const Region floor{60, 130, 260, 195};
    capture("lut-off", plain);
    capture("lut-swapped", full);
    std::printf("LUT identity=%.2f red=%.1f blue=%.1f swapped_red=%.1f swapped_blue=%.1f half_red=%.1f cleared=%.2f\n",
            difference(plain, same), channel(plain, 0, floor), channel(plain, 2, floor), channel(full, 0, floor), channel(full, 2, floor),
            channel(half, 0, floor), difference(plain, cleared));
    require(difference(plain, same) < 2.0, "an identity table must keep the image");
    require(channel(plain, 0, floor) > channel(plain, 2, floor) + 30, "the test floor must be orange");
    require(std::abs(channel(full, 0, floor) - channel(plain, 2, floor)) < 4 &&
            std::abs(channel(full, 2, floor) - channel(plain, 0, floor)) < 4, "the table must swap red and blue");
    require(std::abs(channel(half, 0, floor) - 0.5 * (channel(plain, 0, floor) + channel(plain, 2, floor))) < 4,
            "Intensity must blend with the ungraded image");
    require(difference(plain, cleared) < 0.5, "clearing the table must restore the image");
}

void motionBlurCase() {
    Harness h;
    h.camera(0, 3, -20, 0, 3, 0);
    h.box(0, 3, 40, 200, 100, 2, 0.05f, 0.05f, 0.05f);
    const size_t mover = h.box(0, 3, 0, 4, 4, 4, 1, 1, 1);
    const size_t still = h.box(-9, 3, 0, 3, 3, 3, 1, 1, 1);
    (void)still;
    const auto run = [&](bool enabled, float speed) {
        effect(h, 22, enabled, {1, 16, 60});
        Pixels result;
        for (int i = 0; i < 8; ++i) {
            h.move(mover, 4.0f + speed * float(i - 7), 3, 0);
            result = h.frame();
        }
        return result;
    };
    const Pixels sharp = run(false, 2.6f);
    const Pixels blurred = run(true, 2.6f);
    const Pixels parked = run(true, 0.0f);
    capture("motionblur-off", sharp);
    capture("motionblur-on", blurred);
    const Region moving{60, 70, 180, 130};
    const Region resting{205, 70, 280, 130};
    std::printf("MOTION_BLUR moving=%.2f resting=%.2f parked=%.2f\n", difference(sharp, blurred, moving),
            difference(sharp, blurred, resting), difference(sharp, parked));
    require(difference(sharp, blurred, moving) > 3, "a moving object must blur with a still camera");
    require(difference(sharp, blurred, resting) < 0.75, "objects at rest must stay sharp");
    require(difference(sharp, parked) < 0.75, "a stopped object must be sharp again");
}

void upscalingCase() {
    Harness h;
    effect(h, 4, true, {0.12f, 1, 0, -1, 1.5f});
    auto options = h.view->getTemporalAntiAliasingOptions();
    require(options.enabled && options.upscaling == 1.5f, "Upscaling must reach the temporal pass");
    require(h.view->getMotionVectorsOptions().enabled, "the temporal pass must use motion vectors");
    h.camera(0, 6, -20, 0, 2, 0);
    h.box(0, -1, 0, 80, 2, 80, 0.7f, 0.4f, 0.2f);
    h.box(0, 2, 0, 4, 4, 4, 0.2f, 0.5f, 0.9f);
    const Pixels upscaled = h.settled(24);
    effect(h, 4, true, {0.12f, 1, 0, -1, 1.0f});
    const Pixels native = h.settled(24);
    capture("upscaling-on", upscaled);
    capture("upscaling-off", native);
    std::printf("UPSCALING difference=%.2f\n", difference(native, upscaled));
    require(difference(native, upscaled) < 6, "the upscaled image must match the native one closely");
    effect(h, 4, true, {0.12f, 1, 0, -1});
    require(h.view->getTemporalAntiAliasingOptions().upscaling == 1.0f, "four values must mean no upscaling");
}

void epipolarCase() {
    Harness h;
    h.box(0, -1, 0, 400, 2, 400, 0.4f, 0.4f, 0.4f);
    for (int i = -4; i <= 4; ++i) h.box(float(i) * 9, 12, 40, 5, 26, 2, 0.3f, 0.25f, 0.2f);
    h.box(0, 3, 14, 3, 6, 3, 0.7f, 0.2f, 0.2f);
    const auto set = [&](float lines) { effect(h, 27, true, {1.5f, 0.02f, 0.6f, 160, 64, lines, 256}); };
    struct Setup { const char* name; float x, y, z; };
    for (const auto& setup : {Setup{"ahead", 0.05f, 0.3f, 1.0f}, Setup{"side", 1.0f, 0.45f, 0.35f},
                 Setup{"behind", 0.2f, 0.5f, -1.0f}, Setup{"overhead", 0.02f, 1.0f, 0.02f}}) {
        h.sun(setup.x, setup.y, setup.z);
        h.camera(0, 6, -20, 0, 8, 30);
        effect(h, 27, false, {1.5f, 0.02f, 0.6f, 160, 64, 512, 256});
        const Pixels plain = h.settled();
        set(0);
        const Pixels reference = h.settled();
        set(512);
        const Pixels sampled = h.settled();
        capture(std::string("epipolar-") + setup.name, sampled);
        capture(std::string("epipolar-reference-") + setup.name, reference);
        std::printf("EPIPOLAR %s added=%.2f error=%.3f\n", setup.name, difference(plain, reference),
                difference(reference, sampled));
        require(difference(plain, reference) > 0.5, "sunlight must scatter in the air");
        require(difference(reference, sampled) < 0.6, "epipolar sampling must match a march of every pixel");
        effect(h, 27, false, {1.5f, 0.02f, 0.6f, 160, 64, 512, 256});
        require(difference(plain, h.settled()) < 0.05, "turning it off must restore the picture");
    }
    h.sun(0.0f, 0.3f, 1.0f);
    effect(h, 27, true, {1.5f, 0.02f, 0.6f, 160, 64, 512, 256});
    const Pixels slats = h.settled();
    h.items.resize(1);
    ++h.version;
    const Pixels open = h.settled();
    std::printf("EPIPOLAR_SHAFTS open=%.1f slats=%.1f\n", luma(open, {60, 150, 260, 190}), luma(slats, {60, 150, 260, 190}));
    require(luma(open, {60, 150, 260, 190}) > luma(slats, {60, 150, 260, 190}) + 4, "blockers must darken the air behind them");
}

void screenLightingCase() {
    Harness h;
    h.box(0, -1, 0, 400, 2, 400, 0.6f, 0.6f, 0.6f);
    for (int i = -4; i <= 4; ++i) h.box(float(i) * 9, 12, 40, 5, 26, 2, 0.3f, 0.25f, 0.2f);
    h.box(-4, 3, 0, 1, 6, 12, 0.9f, 0.1f, 0.1f);
    h.box(4, 3, 0, 1, 6, 12, 0.1f, 0.9f, 0.1f);
    h.box(0, 0.6f, -6, 1.2f, 1.2f, 1.2f, 0.9f, 0.9f, 0.9f);
    struct Setup { const char* name; bool bounce, rays; float x, y, z; };
    for (const auto& setup : {Setup{"bounce", true, false, 0.35f, 0.85f, 0.25f},
                 Setup{"rays", false, true, 0.05f, 0.3f, 1.0f}, Setup{"both", true, true, 0.4f, 0.5f, 0.6f}}) {
        h.sun(setup.x, setup.y, setup.z);
        h.camera(0, 5, -20, 0, 4, 10);
        effect(h, 1, false, {1, 3, 0.05f, 16, 100, 1, 3});
        effect(h, 15, false, {1, 1, 0, 48, 24});
        const Pixels plain = h.settled();
        effect(h, 1, setup.bounce, {4, 3, 0.05f, 16, 100, 1, 3});
        effect(h, 15, setup.rays, {1, 1, 0, 48, 24});
        Kine_Filament_SetHalfResolutionLighting(h.context, false);
        const Pixels reference = h.settled();
        Kine_Filament_SetHalfResolutionLighting(h.context, true);
        const Pixels half = h.settled();
        capture(std::string("lighting-full-") + setup.name, reference);
        capture(std::string("lighting-half-") + setup.name, half);
        std::printf("SCREEN_LIGHTING %s added=%.2f error=%.3f\n", setup.name, difference(plain, reference),
                difference(reference, half));
        require(difference(plain, reference) > 0.3, "the effect must be visible");
        require(difference(reference, half) < std::max(difference(plain, reference) * 0.1, 0.25), "half resolution must keep the picture");
        effect(h, 9, true, {0.0001f, 1});
        const Pixels every = h.settled();
        effect(h, 9, false, {0.0001f, 1});
        require(difference(half, every) < 0.05, "the slim shader must match the full one: " + std::to_string(difference(half, every)));
    }
}

KineFilamentCullingStats cullingStats(Harness& h) {
    KineFilamentCullingStats stats{};
    Kine_Filament_GetCullingStats(h.context, &stats);
    return stats;
}

void occlusionCase() {
    Harness h;
    h.camera(0, 6, -40, 0, 6, 0);
    h.box(0, -1, 0, 400, 2, 400, 0.6f, 0.6f, 0.6f);
    h.box(0, 15, 0, 200, 34, 2, 0.5f, 0.3f, 0.2f);
    for (int i = 0; i < 600; ++i)
        h.box(float(i % 30) * 3 - 45, 2, 20.0f + float(i / 30) * 3, 2, 2, 2, 0.2f, 0.8f, 0.3f);
    h.box(4, 6, -20, 3, 3, 3, 0.9f, 0.9f, 0.1f);
    Kine_Filament_SetCullingOptions(h.context, false, false, 0, 0);
    const Pixels reference = h.settled();
    require(cullingStats(h).occluded == 0, "nothing may be skipped while occlusion culling is off");
    Kine_Filament_SetCullingOptions(h.context, true, false, 0, 0);
    const Pixels culled = h.settled();
    const auto behind = cullingStats(h);
    std::printf("OCCLUSION chunks=%u occluded=%u outside=%u occluders=%u ms=%.3f difference=%.4f\n",
            behind.chunks, behind.occluded, behind.outsideView, behind.occluders, behind.milliseconds,
            difference(reference, culled));
    require(behind.occluded >= 8, "the boxes behind the wall must be skipped");
    require(difference(reference, culled) == 0, "occlusion culling must not change the picture");
    h.camera(0, 90, -40, 0, 0, 40);
    const Pixels aboveCulled = h.settled();
    const auto over = cullingStats(h);
    Kine_Filament_SetCullingOptions(h.context, false, false, 0, 0);
    require(difference(aboveCulled, h.settled()) == 0, "boxes seen over the wall must be drawn");
    require(over.occluded < behind.occluded, "looking over the wall must reveal boxes");
}

void solidMeshCase() {
    const auto occludedBehind = [](size_t faces) {
        Harness h;
        std::vector<float> vertices;
        std::vector<uint32_t> indices;
        for (size_t face = 0; face < faces; ++face) {
            const size_t axis = face / 2;
            const float side = face % 2 ? 1.0f : -1.0f;
            const uint32_t first = uint32_t(vertices.size() / 8);
            for (int corner = 0; corner < 4; ++corner) {
                float position[3]{}, normal[3]{};
                position[axis] = normal[axis] = side;
                position[(axis + 1) % 3] = corner & 1 ? 1.0f : -1.0f;
                position[(axis + 2) % 3] = corner & 2 ? 1.0f : -1.0f;
                vertices.insert(vertices.end(), {position[0], position[1], position[2], normal[0], normal[1],
                        normal[2], float(corner & 1), float(corner >> 1)});
            }
            for (uint32_t index : {0u, 1u, 2u, 2u, 1u, 3u}) indices.push_back(first + index);
        }
        auto* mesh = Kine_Filament_CreateCustomMesh32(h.context, vertices.data(), int(vertices.size() / 8),
                indices.data(), int(indices.size()));
        require(mesh, "create the wall mesh");
        h.camera(0, 6, -40, 0, 6, 0);
        h.items[h.box(0, 15, 0, 100, 17, 1, 0.5f, 0.3f, 0.2f)].mesh = mesh;
        for (int i = 0; i < 100; ++i) h.box(float(i % 10) * 3 - 15, 2, 20.0f + float(i / 10) * 3, 2, 2, 2, 0.2f, 0.8f, 0.3f);
        Kine_Filament_SetCullingOptions(h.context, true, false, 0, 0);
        h.settled();
        return cullingStats(h).occluded;
    };
    const auto closed = occludedBehind(6), open = occludedBehind(5);
    std::printf("SOLID_MESH closed=%u open=%u\n", closed, open);
    require(open == 0, "a box with a missing side must not hide anything");
    require(closed > 0, "a closed box from a mesh file must hide what is behind it");
}

void occludedShadowCase() {
    Harness h;
    h.sun(0.0f, 0.35f, 1.0f);
    Kine_Filament_SetShadowOptions(h.context, true, 0);
    h.camera(0, 6, -40, 0, 4, 0);
    h.box(0, -1, 0, 400, 2, 400, 0.6f, 0.6f, 0.6f);
    h.box(0, 5, 0, 24, 12, 1, 0.5f, 0.3f, 0.2f);
    KineFilamentDrawItem& tower = h.items[h.box(0, 5, 4, 3, 11, 3, 0.2f, 0.2f, 0.9f)];
    tower.materialKind = KINE_MAT_NEON;
    Kine_Filament_SetCullingOptions(h.context, false, false, 0, 0);
    const Pixels reference = h.settled(4);
    Kine_Filament_SetCullingOptions(h.context, true, false, 0, 0);
    const Pixels culled = h.settled(4);
    capture("occluded-shadow", culled);
    std::printf("OCCLUDED_SHADOW occluded=%u difference=%.4f\n", cullingStats(h).occluded,
            difference(reference, culled));
    require(difference(reference, culled) == 0, "a hidden object must keep the shadow it casts into view");
}

void spatialChunksCase() {
    Harness h;
    Kine_Filament_SetCullingOptions(h.context, true, false, 0, 0);
    h.camera(0, 4, -10, 0, 4, 100);
    for (int i = 0; i < 640; ++i) {
        const float side = i % 2 ? 1.0f : -1.0f;
        h.box(float(i / 2 % 20) - 10, float(i / 40), side > 0 ? 60.0f : -90.0f, 0.8f, 0.8f, 0.8f, 0.7f, 0.7f, 0.7f);
    }
    h.settled();
    const auto stats = cullingStats(h);
    std::printf("SPATIAL_CHUNKS chunks=%u outside=%u\n", stats.chunks, stats.outsideView);
    require(stats.outsideView >= stats.chunks * 2 / 5,
            "instances behind the camera must be grouped into chunks that can be skipped");
}

void lodCase() {
    Harness h;
    std::vector<float> vertices;
    std::vector<uint32_t> indices;
    constexpr int rings = 96, segments = 128;
    for (int y = 0; y <= rings; ++y)
        for (int x = 0; x <= segments; ++x) {
            const float v = float(y) / rings, u = float(x) / segments;
            const float theta = v * 3.14159265f, phi = u * 6.28318531f;
            const float n[3] = {std::sin(theta) * std::cos(phi), std::cos(theta), std::sin(theta) * std::sin(phi)};
            const float bump = 0.5f + 0.02f * std::sin(phi * 9) * std::sin(theta * 7);
            for (float value : {n[0] * bump, n[1] * bump, n[2] * bump, n[0], n[1], n[2], u, v})
                vertices.push_back(value);
        }
    for (int y = 0; y < rings; ++y)
        for (int x = 0; x < segments; ++x) {
            const uint32_t a = y * (segments + 1) + x, b = a + segments + 1;
            for (uint32_t index : {a, a + 1, b, a + 1, b + 1, b}) indices.push_back(index);
        }
    auto* sphere = Kine_Filament_CreateCustomMesh32(h.context, vertices.data(), int(vertices.size() / 8),
            indices.data(), int(indices.size()));
    require(sphere, "create the detailed mesh");
    h.items[h.box(0, 0, 0, 10, 10, 10, 0.8f, 0.5f, 0.3f)].mesh = sphere;
    h.camera(0, 0, -14, 0, 0, 0);
    Kine_Filament_SetCullingOptions(h.context, true, true, 0, 0.75f);
    h.settled();
    require(cullingStats(h).reducedChunks == 0, "a close mesh must keep every triangle");
    h.camera(0, 0, -160, 0, 0, 0);
    for (int i = 0; i < 200 && cullingStats(h).reducedChunks == 0; ++i) h.frame();
    const Pixels reduced = h.settled();
    const auto stats = cullingStats(h);
    Kine_Filament_SetCullingOptions(h.context, true, false, 0, 0);
    const Pixels full = h.settled();
    const Region region{140, 80, 180, 120};
    std::printf("LOD triangles=%llu skipped=%llu difference=%.3f\n", (unsigned long long)stats.triangles,
            (unsigned long long)stats.trianglesSkipped, difference(full, reduced, region));
    require(stats.reducedChunks == 1, "a distant mesh must use a lighter version");
    require(stats.trianglesSkipped * 4 > (stats.triangles + stats.trianglesSkipped) * 3,
            "the lighter version must drop most triangles");
    require(luma(full, region) > 20 && difference(full, reduced, region) < 3, "the lighter version must look the same");
    require(cullingStats(h).reducedChunks == 0, "turning it off must restore the full mesh");
}

void smallObjectCase() {
    Harness h;
    h.camera(0, 0, -900, 0, 0, 0);
    h.box(0, 0, 0, 0.4f, 0.4f, 0.4f, 1, 1, 1);
    Kine_Filament_SetCullingOptions(h.context, true, false, 1.0f, 0);
    h.settled();
    require(cullingStats(h).tooSmall == 1, "an object under a pixel must be skipped");
    h.camera(0, 0, -20, 0, 0, 0);
    h.settled();
    require(cullingStats(h).tooSmall == 0, "the same object must return up close");
}

void cookieCase() {
    Harness h;
    Kine_Filament_SetSkyAtmosphere(h.context, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
    h.camera(0, 30, 0.01f, 0, 0, 0);
    h.box(0, -1, 0, 80, 2, 80, 0.8f, 0.8f, 0.8f);
    const int light = Kine_Filament_CreateLightEx(h.context, 1, 0, 20, 0, 0, -1, 0, 1, 1, 1, 4.0e7f, 60, 0.6f, 0.7f, false, true);
    require(light >= 0, "create the spot light");
    const Pixels plain = h.settled();
    const std::array<float, 16> white = [] { std::array<float, 16> v; v.fill(1); return v; }();
    require(Kine_Filament_SetLightCookie(h.context, light, white.data(), 4, 4, false, 0, 0, 1), "accept a white cookie");
    const Region middle{100, 50, 220, 150};
    const double unchanged = difference(plain, h.settled(), middle);
    const float half[2] = {0, 1};
    require(Kine_Filament_SetLightCookie(h.context, light, half, 2, 1, false, 0, 0, 1), "accept a half cookie");
    const Pixels split = h.settled();
    capture("cookie", split);
    const Region left{110, 80, 145, 120}, right{175, 80, 210, 120};
    const double darkSide = std::min(luma(split, left), luma(split, right));
    const double litSide = std::max(luma(split, left), luma(split, right));
    const float ring[8] = {0, 1, 0, 0, 0, 0, 0, 0};
    require(Kine_Filament_SetLightCookie(h.context, light, ring, 1, 8, true, 0, 0, 1), "accept a polar profile");
    const Pixels polar = h.settled();
    capture("ies", polar);
    const double centre = luma(polar, {155, 95, 165, 105}), around = luma(polar, {221, 95, 231, 105});
    std::printf("COOKIE plain=%.1f unchanged=%.3f dark=%.1f lit=%.1f centre=%.1f ring=%.1f\n", luma(plain, middle),
            unchanged, darkSide, litSide, centre, around);
    require(luma(plain, middle) > 40, "the spot light must light the floor");
    require(unchanged < 0.05, "a white cookie must not change the light");
    require(darkSide < 4 && litSide > 40, "a cookie must mask half of the beam");
    require(centre < around * 0.5, "a polar profile must shape the beam by angle");
    require(Kine_Filament_SetLightCookie(h.context, light, nullptr, 0, 0, false, 0, 0, 1), "clear the cookie");
    require(difference(plain, h.settled()) == 0, "clearing must restore the light");
}
}

int main(int argc, char** argv) {
    const std::vector<std::pair<std::string, std::function<void()>>> cases = {
        {"atmosphere", atmosphereCase},
        {"nightsky", nightSkyCase},
        {"nightreflect", nightReflectionCase},
        {"puddlesky", puddleSkyCase},
        {"rain", rainCase},
        {"snowfall", snowfallCase},
        {"snowpush", snowPushCase},
        {"snowparts", snowPartsCase},
        {"snowshapes", snowShapesCase},
        {"caustics", causticsCase},
        {"lut", lutCase},
        {"motionblur", motionBlurCase},
        {"upscaling", upscalingCase},
        {"occlusion", occlusionCase},
        {"solidmesh", solidMeshCase},
        {"occludedshadow", occludedShadowCase},
        {"spatial", spatialChunksCase},
        {"lod", lodCase},
        {"small", smallObjectCase},
        {"cookie", cookieCase},
        {"epipolar", epipolarCase},
        {"screenlighting", screenLightingCase},
    };
    int ran = 0;
    for (const auto& [name, run] : cases) {
        if (argc > 1 && name != argv[1]) continue;
        run();
        std::printf("VISUAL_EFFECT_PASSED %s\n", name.c_str());
        ++ran;
    }
    require(ran > 0, "unknown case name");
    return 0;
}
