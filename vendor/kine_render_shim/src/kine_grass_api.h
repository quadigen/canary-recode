#pragma once
#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

struct KineFilamentContext;

void Kine_Filament_SetTerrainGrassOptions(
	struct KineFilamentContext *ctx, bool enabled, float density, float height,
	float visibleDistance, float windStrength, uint32_t materialLayerMask);

void Kine_Filament_SetGrassInteractors(struct KineFilamentContext *ctx, const float *spheres, uint32_t count);

#ifdef __cplusplus
}
#endif
