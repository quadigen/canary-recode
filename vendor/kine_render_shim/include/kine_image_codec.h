#pragma once

#include "kine_render_shim_export.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

KINE_API uint8_t *Kine_Image_Decode(const void *data, size_t size, int32_t *width, int32_t *height);
KINE_API uint8_t *Kine_Image_DecodeFile(const char *path, int32_t *width, int32_t *height);
KINE_API bool Kine_Image_Info(const void *data, size_t size, int32_t *width, int32_t *height);
KINE_API void Kine_Image_Free(uint8_t *pixels);
KINE_API float *Kine_Image_DecodeExrHeights(const void *data, size_t size, int32_t *width, int32_t *height);
KINE_API void Kine_Image_FreeHeights(float *heights);

#ifdef __cplusplus
}
#endif
