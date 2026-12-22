#include "kine_html.h"

#if defined(_WIN32)
static void kine_html_close_fd(int32_t fd) { (void)fd; }
#else
#include <unistd.h>
static void kine_html_close_fd(int32_t fd) {
    if (fd >= 0) close(fd);
}
#endif

bool Kine_Html_Available(void) { return false; }
bool Kine_Html_Register_Embedded_File(const char *path, const void *data, uint64_t size) {
    (void)path; (void)data; (void)size;
    return false;
}
bool Kine_Html_Initialize(const char *asset_root) { (void)asset_root; return false; }
void Kine_Html_Shutdown(void) {}
uint64_t Kine_Html_Create_View(uint32_t width, uint32_t height) { (void)width; (void)height; return 0; }
void Kine_Html_Destroy_View(uint64_t handle) { (void)handle; }
bool Kine_Html_Resize_View(uint64_t handle, uint32_t width, uint32_t height) {
    (void)handle; (void)width; (void)height;
    return false;
}
bool Kine_Html_Load_HTML(uint64_t handle, const char *html, const char *base_url) {
    (void)handle; (void)html; (void)base_url;
    return false;
}
bool Kine_Html_Load_URL(uint64_t handle, const char *url) { (void)handle; (void)url; return false; }
bool Kine_Html_Set_Text(uint64_t handle, const char *text) { (void)handle; (void)text; return false; }
uint64_t Kine_Html_Get_Text(uint64_t handle, char *destination, uint64_t capacity) {
    (void)handle;
    if (destination && capacity) destination[0] = '\0';
    return 0;
}
bool Kine_Html_Get_State(uint64_t handle, const char *key, char *destination, uint64_t capacity) {
    (void)handle; (void)key;
    if (destination && capacity) destination[0] = '\0';
    return false;
}
bool Kine_Html_Evaluate(uint64_t handle, const char *script, char *destination, uint64_t capacity) {
    (void)handle; (void)script;
    if (destination && capacity) destination[0] = '\0';
    return false;
}
bool Kine_Html_Render_View(uint64_t handle) { (void)handle; return false; }
const uint8_t *Kine_Html_Get_Pixels(uint64_t handle, int32_t *width, int32_t *height, uint32_t *row_bytes) {
    (void)handle; (void)width; (void)height; (void)row_bytes;
    return 0;
}
bool Kine_Html_Is_GPU(uint64_t handle) { (void)handle; return false; }
bool Kine_Html_Get_Raster_Size(uint64_t handle, uint32_t *width, uint32_t *height) {
    (void)handle; (void)width; (void)height;
    return false;
}
bool Kine_Html_Attach_Shared_Image(
    uint64_t handle, uint32_t width, uint32_t height, int32_t memory_fd, uint64_t allocation_size,
    int32_t semaphore_fd, const uint8_t *device_uuid, const uint8_t *driver_uuid) {
    (void)handle; (void)width; (void)height; (void)allocation_size; (void)device_uuid; (void)driver_uuid;
    kine_html_close_fd(memory_fd);
    kine_html_close_fd(semaphore_fd);
    return false;
}
void Kine_Html_Detach_Shared_Images(uint64_t handle) { (void)handle; }
bool Kine_Html_Get_Shared_Frame(uint64_t handle, int32_t *slot, bool *needs_wait) {
    (void)handle; (void)slot; (void)needs_wait;
    return false;
}
void Kine_Html_Focus(uint64_t handle, bool focused) { (void)handle; (void)focused; }
void Kine_Html_Mouse(uint64_t handle, int32_t event_type, int32_t x, int32_t y, int32_t button) {
    (void)handle; (void)event_type; (void)x; (void)y; (void)button;
}
void Kine_Html_Scroll(uint64_t handle, float delta_x, float delta_y) { (void)handle; (void)delta_x; (void)delta_y; }
void Kine_Html_Key(uint64_t handle, int32_t event_type, int32_t scancode, uint32_t modifiers) {
    (void)handle; (void)event_type; (void)scancode; (void)modifiers;
}
void Kine_Html_Text(uint64_t handle, const char *utf8_text) { (void)handle; (void)utf8_text; }
