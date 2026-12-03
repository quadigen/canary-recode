#include "kinemium.h"

#include <math.h>
#include <stdio.h>

#define CHECK(condition, message) do { \
    if (!(condition)) { \
        fprintf(stderr, "FAIL: %s\n", message); \
        failures++; \
    } else { \
        printf("PASS: %s\n", message); \
    } \
} while (0)

static int near(double a, double b) {
    return fabs(a - b) < 1e-4;
}

int main(void) {
    int failures = 0;
    Kinemium_Context *context = Kinemium_CreateHeadlessRenderer(
        64, 64, KINEMIUM_MODE_SINGLEPLAYER);
    if (!context) {
        fprintf(stderr, "Could not create Kinemium context\n");
        return 1;
    }

    bool enabled = true;
    double density = 0.0;
    Kinemium_Vector3 wind = {0};
    int32_t mode = -1, atmosphere = -1, axis = -1;

    CHECK(Kinemium_AerodynamicsGetBoolean(context, "Enabled", &enabled) && !enabled,
          "default Enabled is false");
    CHECK(Kinemium_AerodynamicsGetNumber(context, "Density", &density) && near(density, 1.225),
          "default air density");
    CHECK(Kinemium_AerodynamicsGetVector3(context, "Wind", &wind) &&
          near(wind.x, 0) && near(wind.y, 0) && near(wind.z, 0),
          "default wind vector");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "Atmosphere", &atmosphere) &&
          atmosphere == KINEMIUM_AERODYNAMICS_ATMOSPHERE_STANDARD,
          "default atmosphere enum");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "Mode", &mode) &&
          mode == KINEMIUM_AERODYNAMICS_MODE_AUTO,
          "default aerodynamic mode");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "NormalAxis", &axis) &&
          axis == KINEMIUM_AERODYNAMICS_NORMAL_AXIS_AUTO,
          "default normal axis");

    CHECK(Kinemium_AerodynamicsSetBoolean(context, "Enabled", true),
          "set Enabled");
    enabled = false;
    CHECK(Kinemium_AerodynamicsGetBoolean(context, "Enabled", &enabled) && enabled,
          "read changed Enabled");

    CHECK(Kinemium_AerodynamicsSetNumber(context, "Density", 0.8),
          "set Density");
    CHECK(Kinemium_AerodynamicsSetNumber(context, "MaxSpeed", 750.0),
          "set MaxSpeed");
    CHECK(Kinemium_AerodynamicsSetNumber(context, "GustFrequency", 0.35),
          "set GustFrequency");
    density = 0.0;
    CHECK(Kinemium_AerodynamicsGetNumber(context, "Density", &density) && near(density, 0.8),
          "read changed Density");
    CHECK(Kinemium_AerodynamicsGetNumber(context, "MaxSpeed", &density) && near(density, 750.0),
          "read changed MaxSpeed");

    wind = (Kinemium_Vector3){4.0, 1.5, -2.0};
    CHECK(Kinemium_AerodynamicsSetVector3(context, "Wind", wind),
          "set Wind");
    wind = (Kinemium_Vector3){0};
    CHECK(Kinemium_AerodynamicsGetVector3(context, "Wind", &wind) &&
          near(wind.x, 4.0) && near(wind.y, 1.5) && near(wind.z, -2.0),
          "read changed Wind");

    CHECK(Kinemium_AerodynamicsSetVector3(context, "WindShear",
          (Kinemium_Vector3){0.1, 0.2, 0.3}), "set WindShear");
    CHECK(Kinemium_AerodynamicsSetVector3(context, "Gust",
          (Kinemium_Vector3){1.0, 2.0, 3.0}), "set Gust");
    CHECK(Kinemium_AerodynamicsSetVector3(context, "DirectionalDrag",
          (Kinemium_Vector3){1.0, 2.0, 3.0}), "set DirectionalDrag");
    CHECK(Kinemium_AerodynamicsSetVector3(context, "PressureOffset",
          (Kinemium_Vector3){0.0, 0.25, 0.0}), "set PressureOffset");

    CHECK(Kinemium_AerodynamicsSetEnum(context, "Atmosphere",
          KINEMIUM_AERODYNAMICS_ATMOSPHERE_LEGACY), "set Atmosphere");
    CHECK(Kinemium_AerodynamicsSetEnum(context, "Mode",
          KINEMIUM_AERODYNAMICS_MODE_WING), "set Mode");
    CHECK(Kinemium_AerodynamicsSetEnum(context, "NormalAxis",
          KINEMIUM_AERODYNAMICS_NORMAL_AXIS_Z), "set NormalAxis");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "Atmosphere", &atmosphere) &&
          atmosphere == KINEMIUM_AERODYNAMICS_ATMOSPHERE_LEGACY,
          "read changed Atmosphere");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "Mode", &mode) &&
          mode == KINEMIUM_AERODYNAMICS_MODE_WING,
          "read changed Mode");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "NormalAxis", &axis) &&
          axis == KINEMIUM_AERODYNAMICS_NORMAL_AXIS_Z,
          "read changed NormalAxis");

    CHECK(!Kinemium_AerodynamicsSetNumber(context, "Enabled", 1.0),
          "reject wrong property type");
    CHECK(!Kinemium_AerodynamicsSetEnum(context, "Mode", 999),
          "reject invalid enum value");
    CHECK(!Kinemium_AerodynamicsSetNumber(context, "NotASetting", 1.0),
          "reject unknown property");
    CHECK(!Kinemium_AerodynamicsSetNumber(context, "Density", NAN),
          "reject non-finite numeric value");
    CHECK(Kinemium_AerodynamicsGetNumber(context, "Density", &density) && near(density, 0.8),
          "invalid numeric write preserves previous value");

    CHECK(Kinemium_AerodynamicsResetToDefaults(context),
          "reset all Aerodynamics settings");
    CHECK(Kinemium_AerodynamicsGetBoolean(context, "Enabled", &enabled) && !enabled,
          "reset Enabled");
    CHECK(Kinemium_AerodynamicsGetNumber(context, "Density", &density) && near(density, 1.225),
          "reset Density");
    CHECK(Kinemium_AerodynamicsGetEnum(context, "Mode", &mode) &&
          mode == KINEMIUM_AERODYNAMICS_MODE_AUTO,
          "reset Mode");
    CHECK(Kinemium_AerodynamicsGetVector3(context, "Wind", &wind) &&
          near(wind.x, 0) && near(wind.y, 0) && near(wind.z, 0),
          "reset Wind");

    Kinemium_Destroy(context);
    if (failures != 0) {
        fprintf(stderr, "%d Aerodynamics SDK test(s) failed\n", failures);
        return 1;
    }
    puts("PASS all Aerodynamics SDK tests");
    return 0;
}
