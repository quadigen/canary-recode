#pragma once

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

bool Kine_Html_Available(void);
bool Kine_Html_Register_Embedded_File(const char *path, const void *data, uint64_t size);
bool Kine_Html_Initialize(const char *asset_root);
void Kine_Html_Shutdown(void);

uint64_t Kine_Html_Create_View(uint32_t width, uint32_t height);
void Kine_Html_Destroy_View(uint64_t handle);
bool Kine_Html_Resize_View(uint64_t handle, uint32_t width, uint32_t height);
bool Kine_Html_Load_HTML(uint64_t handle, const char *html, const char *base_url);
bool Kine_Html_Load_URL(uint64_t handle, const char *url);
bool Kine_Html_Set_Text(uint64_t handle, const char *text);
uint64_t Kine_Html_Get_Text(uint64_t handle, char *destination, uint64_t capacity);
bool Kine_Html_Get_State(uint64_t handle, const char *key, char *destination, uint64_t capacity);
bool Kine_Html_Evaluate(uint64_t handle, const char *script, char *destination, uint64_t capacity);

bool Kine_Html_Render_View(uint64_t handle);
const uint8_t *Kine_Html_Get_Pixels(
    uint64_t handle, int32_t *width, int32_t *height, uint32_t *row_bytes);

bool Kine_Html_Is_GPU(uint64_t handle);
bool Kine_Html_Get_Raster_Size(uint64_t handle, uint32_t *width, uint32_t *height);
bool Kine_Html_Attach_Shared_Image(
    uint64_t handle, uint32_t width, uint32_t height, int32_t memory_fd, uint64_t allocation_size,
    int32_t semaphore_fd, const uint8_t *device_uuid, const uint8_t *driver_uuid);
void Kine_Html_Detach_Shared_Images(uint64_t handle);
bool Kine_Html_Get_Shared_Frame(uint64_t handle, int32_t *slot, bool *needs_wait);

void Kine_Html_Focus(uint64_t handle, bool focused);
void Kine_Html_Mouse(
    uint64_t handle, int32_t event_type, int32_t x, int32_t y, int32_t button);
void Kine_Html_Scroll(uint64_t handle, float delta_x, float delta_y);
void Kine_Html_Key(
    uint64_t handle, int32_t event_type, int32_t scancode, uint32_t modifiers);
void Kine_Html_Text(uint64_t handle, const char *utf8_text);

#ifdef __cplusplus
}
#endif
