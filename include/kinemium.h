#ifndef KINEMIUM_H
#define KINEMIUM_H
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#define KINEMIUM_ABI_MAJOR 2u
#define KINEMIUM_ABI_MINOR 14u
#ifdef __cplusplus
extern "C" {
#endif
#if defined(KINEMIUM_STATIC)
#  define KINEMIUM_API
#elif defined(_WIN32)
#  if defined(KINEMIUM_BUILD)
#    define KINEMIUM_API __declspec(dllexport)
#  else
#    define KINEMIUM_API __declspec(dllimport)
#  endif
#else
#  define KINEMIUM_API __attribute__((visibility("default")))
#endif
typedef struct Kinemium_Context Kinemium_Context;
typedef struct Kinemium_GuiCanvas Kinemium_GuiCanvas;
typedef struct Kinemium_NumberSequenceKeypoint Kinemium_NumberSequenceKeypoint;
typedef struct Kinemium_ColorSequenceKeypoint Kinemium_ColorSequenceKeypoint;
KINEMIUM_API uint32_t Kinemium_GetABIVersion(void);
/* Static builds must initialize the Odin runtime before any other SDK call.
   Call shutdown only after every Kinemium context has been destroyed. */
KINEMIUM_API bool Kinemium_StaticInitialize(void);
KINEMIUM_API void Kinemium_StaticShutdown(void);
KINEMIUM_API Kinemium_Context *Kinemium_Create(void);
KINEMIUM_API void Kinemium_Destroy(Kinemium_Context *context);
KINEMIUM_API void Kinemium_Update(Kinemium_Context *context, float delta_seconds);
KINEMIUM_API void Kinemium_Render(Kinemium_Context *context, float delta_seconds);
KINEMIUM_API void *Kinemium_GetService(Kinemium_Context *context, const char *name);
KINEMIUM_API void *Kinemium_GetEnvironment(Kinemium_Context *context);
KINEMIUM_API void *Kinemium_GetVM(Kinemium_Context *context);
KINEMIUM_API void *Kinemium_CreateInstance(Kinemium_Context *context, const char *class_name);
KINEMIUM_API void Kinemium_SetParent(void *instance, void *parent);
KINEMIUM_API void Kinemium_SetName(void *instance, const char *name);
KINEMIUM_API bool Kinemium_IsA(void *instance, const char *class_name);
KINEMIUM_API void *Kinemium_GetParent(void *instance);
KINEMIUM_API void *Kinemium_FindChild(void *instance, const char *name);
KINEMIUM_API uint64_t Kinemium_GetChildCount(void *instance);
KINEMIUM_API void *Kinemium_GetChildAt(void *instance, uint64_t index);
KINEMIUM_API uint64_t Kinemium_GetNameLength(void *instance);
KINEMIUM_API uint64_t Kinemium_CopyName(void *instance, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_RunLuau(Kinemium_Context *context, const char *source);
KINEMIUM_API uint64_t Kinemium_GetLastErrorLength(Kinemium_Context *context);
KINEMIUM_API uint64_t Kinemium_CopyLastError(Kinemium_Context *context, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_SetGlobalNumber(Kinemium_Context *context, const char *name, double value);
KINEMIUM_API bool Kinemium_GetGlobalNumber(Kinemium_Context *context, const char *name, double *output);
KINEMIUM_API bool Kinemium_SetGlobalString(Kinemium_Context *context, const char *name, const char *value);
KINEMIUM_API int64_t Kinemium_CopyGlobalString(Kinemium_Context *context, const char *name, char *buffer, uint64_t capacity);
typedef uint64_t Kinemium_Handle;
KINEMIUM_API Kinemium_Handle Kinemium_HandleService(Kinemium_Context *context, const char *name);
KINEMIUM_API Kinemium_Handle Kinemium_HandleCreateInstance(Kinemium_Context *context, const char *class_name);
KINEMIUM_API bool Kinemium_HandleIsValid(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API bool Kinemium_HandleSetName(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API bool Kinemium_HandleSetParent(Kinemium_Context *context, Kinemium_Handle handle, Kinemium_Handle parent);
KINEMIUM_API Kinemium_Handle Kinemium_HandleGetParent(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API Kinemium_Handle Kinemium_HandleFindChild(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API bool Kinemium_HandleRelease(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API uint64_t Kinemium_HandleGetChildCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API Kinemium_Handle Kinemium_HandleGetChildAt(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index);
KINEMIUM_API bool Kinemium_HandleIsA(Kinemium_Context *context, Kinemium_Handle handle, const char *class_name);
KINEMIUM_API int64_t Kinemium_HandleCopyName(Kinemium_Context *context, Kinemium_Handle handle, char *buffer, uint64_t capacity);
KINEMIUM_API int64_t Kinemium_HandleCopyClassName(Kinemium_Context *context, Kinemium_Handle handle, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleGetBooleanProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *property, bool *output);
KINEMIUM_API bool Kinemium_HandleSetBooleanProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *property, bool value);
KINEMIUM_API bool Kinemium_HandleGetNumberProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *property, double *output);
KINEMIUM_API int64_t Kinemium_HandleCopyStringProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *property, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleSetStringProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *property, const char *value);
KINEMIUM_API uint64_t Kinemium_HandleGetPropertyCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyPropertyName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasProperty(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API bool Kinemium_HandleGetDynamicNumber(Kinemium_Context *context, Kinemium_Handle handle, const char *property, double *output);
KINEMIUM_API int64_t Kinemium_HandleGetDynamicString(Kinemium_Context *context, Kinemium_Handle handle, const char *property, char *buffer, uint64_t capacity);
typedef struct Kinemium_Vector3 {
    double x;
    double y;
    double z;
} Kinemium_Vector3;
typedef struct Kinemium_Vector2 {
    double x;
    double y;
} Kinemium_Vector2;
typedef struct Kinemium_UDim {
    double scale;
    double offset;
} Kinemium_UDim;
typedef struct Kinemium_UDim2 {
    double x_scale;
    double x_offset;
    double y_scale;
    double y_offset;
} Kinemium_UDim2;
typedef struct Kinemium_NumberRange {
    double minimum;
    double maximum;
} Kinemium_NumberRange;
typedef enum Kinemium_PropertyType {
    KINEMIUM_PROPERTY_INVALID = -1,
    KINEMIUM_PROPERTY_NIL = 0,
    KINEMIUM_PROPERTY_BOOLEAN = 1,
    KINEMIUM_PROPERTY_NUMBER = 2,
    KINEMIUM_PROPERTY_STRING = 3,
    KINEMIUM_PROPERTY_VECTOR3 = 4,
    KINEMIUM_PROPERTY_INSTANCE = 5,
    KINEMIUM_PROPERTY_OTHER = 6,
    KINEMIUM_PROPERTY_COLOR3 = 7,
    KINEMIUM_PROPERTY_INTEGER = 8,
    KINEMIUM_PROPERTY_VECTOR2 = 9,
    KINEMIUM_PROPERTY_UDIM = 10,
    KINEMIUM_PROPERTY_UDIM2 = 11,
    KINEMIUM_PROPERTY_NUMBER_RANGE = 12,
    KINEMIUM_PROPERTY_NUMBER_SEQUENCE = 13,
    KINEMIUM_PROPERTY_COLOR_SEQUENCE = 14
} Kinemium_PropertyType;
KINEMIUM_API int32_t Kinemium_HandleGetPropertyType(Kinemium_Context *context, Kinemium_Handle handle, const char *property);
KINEMIUM_API bool Kinemium_HandleGetDynamicBoolean(Kinemium_Context *context, Kinemium_Handle handle, const char *property, bool *output);
KINEMIUM_API bool Kinemium_HandleSetDynamicBoolean(Kinemium_Context *context, Kinemium_Handle handle, const char *property, bool value);
KINEMIUM_API bool Kinemium_HandleSetDynamicNumber(Kinemium_Context *context, Kinemium_Handle handle, const char *property, double value);
KINEMIUM_API bool Kinemium_HandleSetDynamicString(Kinemium_Context *context, Kinemium_Handle handle, const char *property, const char *value);
KINEMIUM_API bool Kinemium_HandleGetDynamicVector3(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_HandleSetDynamicVector3(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Vector3 value);
KINEMIUM_API bool Kinemium_HandleGetVector2(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Vector2 *output);
KINEMIUM_API bool Kinemium_HandleSetVector2(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Vector2 value);
KINEMIUM_API bool Kinemium_HandleGetUDim(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_UDim *output);
KINEMIUM_API bool Kinemium_HandleSetUDim(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_UDim value);
KINEMIUM_API bool Kinemium_HandleGetUDim2(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_UDim2 *output);
KINEMIUM_API bool Kinemium_HandleSetUDim2(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_UDim2 value);
KINEMIUM_API bool Kinemium_HandleGetNumberRange(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_NumberRange *output);
KINEMIUM_API bool Kinemium_HandleSetNumberRange(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_NumberRange value);
/* Sequence copy functions return the required keypoint count. Pass NULL, 0 to query it.
   Set functions accept 2..256 keypoints and require ordered times from 0 through 1. */
KINEMIUM_API int64_t Kinemium_HandleCopyNumberSequence(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_NumberSequenceKeypoint *output, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleSetNumberSequence(Kinemium_Context *context, Kinemium_Handle handle, const char *property, const Kinemium_NumberSequenceKeypoint *keypoints, uint64_t count);
KINEMIUM_API int64_t Kinemium_HandleCopyColorSequence(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_ColorSequenceKeypoint *output, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleSetColorSequence(Kinemium_Context *context, Kinemium_Handle handle, const char *property, const Kinemium_ColorSequenceKeypoint *keypoints, uint64_t count);
KINEMIUM_API bool Kinemium_HandleGetDynamicInstance(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Handle *output);
KINEMIUM_API bool Kinemium_HandleSetDynamicInstance(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Handle value);
KINEMIUM_API bool Kinemium_HandleSetDynamicNil(Kinemium_Context *context, Kinemium_Handle handle, const char *property);
KINEMIUM_API bool Kinemium_SetGlobalBoolean(Kinemium_Context *context, const char *name, bool value);
KINEMIUM_API bool Kinemium_GetGlobalBoolean(Kinemium_Context *context, const char *name, bool *output);
KINEMIUM_API bool Kinemium_SetGlobalVector3(Kinemium_Context *context, const char *name, Kinemium_Vector3 value);
KINEMIUM_API bool Kinemium_GetGlobalVector3(Kinemium_Context *context, const char *name, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_SetGlobalVector2(Kinemium_Context *context, const char *name, Kinemium_Vector2 value);
KINEMIUM_API bool Kinemium_GetGlobalVector2(Kinemium_Context *context, const char *name, Kinemium_Vector2 *output);
KINEMIUM_API bool Kinemium_SetGlobalUDim(Kinemium_Context *context, const char *name, Kinemium_UDim value);
KINEMIUM_API bool Kinemium_GetGlobalUDim(Kinemium_Context *context, const char *name, Kinemium_UDim *output);
KINEMIUM_API bool Kinemium_SetGlobalUDim2(Kinemium_Context *context, const char *name, Kinemium_UDim2 value);
KINEMIUM_API bool Kinemium_GetGlobalUDim2(Kinemium_Context *context, const char *name, Kinemium_UDim2 *output);
KINEMIUM_API bool Kinemium_SetGlobalNumberRange(Kinemium_Context *context, const char *name, Kinemium_NumberRange value);
KINEMIUM_API bool Kinemium_GetGlobalNumberRange(Kinemium_Context *context, const char *name, Kinemium_NumberRange *output);
/* Global sequence copy functions follow the same required-count convention. */
KINEMIUM_API bool Kinemium_SetGlobalNumberSequence(Kinemium_Context *context, const char *name, const Kinemium_NumberSequenceKeypoint *keypoints, uint64_t count);
KINEMIUM_API int64_t Kinemium_CopyGlobalNumberSequence(Kinemium_Context *context, const char *name, Kinemium_NumberSequenceKeypoint *output, uint64_t capacity);
KINEMIUM_API bool Kinemium_SetGlobalColorSequence(Kinemium_Context *context, const char *name, const Kinemium_ColorSequenceKeypoint *keypoints, uint64_t count);
KINEMIUM_API int64_t Kinemium_CopyGlobalColorSequence(Kinemium_Context *context, const char *name, Kinemium_ColorSequenceKeypoint *output, uint64_t capacity);
KINEMIUM_API bool Kinemium_SetGlobalInstance(Kinemium_Context *context, const char *name, Kinemium_Handle handle);
KINEMIUM_API bool Kinemium_GetGlobalInstance(Kinemium_Context *context, const char *name, Kinemium_Handle *output);
typedef enum Kinemium_Mode {
    KINEMIUM_MODE_EDITOR = 0,
    KINEMIUM_MODE_CLIENT = 1,
    KINEMIUM_MODE_SERVER = 2,
    KINEMIUM_MODE_STANDALONE = 3,
    KINEMIUM_MODE_SINGLEPLAYER = 4
} Kinemium_Mode;
typedef struct Kinemium_RaycastHit {
    Kinemium_Handle instance;
    Kinemium_Vector3 position;
    Kinemium_Vector3 normal;
    double distance;
    int32_t material;
} Kinemium_RaycastHit;
typedef struct Kinemium_RaycastHit2D {
    Kinemium_Handle instance;
    Kinemium_Vector2 position;
    Kinemium_Vector2 normal;
    double distance;
} Kinemium_RaycastHit2D;
typedef struct Kinemium_Physics2DTransform {
    Kinemium_Vector2 position;
    Kinemium_Vector2 size;
    double rotation_degrees;
} Kinemium_Physics2DTransform;
KINEMIUM_API Kinemium_Context *Kinemium_CreateWithMode(int32_t mode);
KINEMIUM_API int32_t Kinemium_GetMode(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_SetMode(Kinemium_Context *context, int32_t mode);
KINEMIUM_API bool Kinemium_Tick(Kinemium_Context *context, float delta_seconds);
KINEMIUM_API uint64_t Kinemium_GetClassCount(Kinemium_Context *context);
KINEMIUM_API int64_t Kinemium_CopyClassName(Kinemium_Context *context, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ClassExists(Kinemium_Context *context, const char *name);
KINEMIUM_API bool Kinemium_ClassIsCreatable(Kinemium_Context *context, const char *name);
KINEMIUM_API uint64_t Kinemium_ClassGetPropertyCount(Kinemium_Context *context, const char *name);
KINEMIUM_API int64_t Kinemium_ClassCopyPropertyName(Kinemium_Context *context, const char *name, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API int64_t Kinemium_HandleCopyFullName(Kinemium_Context *context, Kinemium_Handle handle, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleIsDescendantOf(Kinemium_Context *context, Kinemium_Handle handle, Kinemium_Handle ancestor);
KINEMIUM_API Kinemium_Handle Kinemium_HandleClone(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API bool Kinemium_HandleDestroy(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API uint64_t Kinemium_HandleGetDescendantCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API bool Kinemium_PhysicsSetGravity(Kinemium_Context *context, double gravity);
KINEMIUM_API bool Kinemium_PhysicsGetGravity(Kinemium_Context *context, double *output);
KINEMIUM_API bool Kinemium_HandleApplyImpulse(Kinemium_Context *context, Kinemium_Handle handle, Kinemium_Vector3 impulse);
KINEMIUM_API bool Kinemium_HandleApplyAngularImpulse(Kinemium_Context *context, Kinemium_Handle handle, Kinemium_Vector3 impulse);
KINEMIUM_API bool Kinemium_Raycast(Kinemium_Context *context, Kinemium_Vector3 origin, Kinemium_Vector3 direction, Kinemium_RaycastHit *output);
typedef struct Kinemium_NetworkStats {
    bool connected;
    bool scene_ready;
    uint32_t peers;
    uint32_t replicated_entities;
    uint64_t packets_sent;
    uint64_t packets_received;
    uint64_t bytes_sent;
    uint64_t bytes_received;
} Kinemium_NetworkStats;
KINEMIUM_API bool Kinemium_NetworkStartServer(Kinemium_Context *context, const char *host, uint16_t port);
KINEMIUM_API bool Kinemium_NetworkConnect(Kinemium_Context *context, const char *host, uint16_t port);
KINEMIUM_API bool Kinemium_NetworkStop(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_NetworkSendStringEvent(Kinemium_Context *context, const char *name, const char *payload, bool reliable);
KINEMIUM_API bool Kinemium_NetworkSetSendRate(Kinemium_Context *context, uint32_t bytes_per_second);
KINEMIUM_API bool Kinemium_NetworkGetStats(Kinemium_Context *context, Kinemium_NetworkStats *output);
KINEMIUM_API Kinemium_Context *Kinemium_CreateHeadlessRenderer(int32_t width, int32_t height, int32_t mode);
KINEMIUM_API bool Kinemium_RenderFrame(Kinemium_Context *context, float delta_seconds);
typedef enum Kinemium_FramebufferFormat {
    /* Four-byte channel order in memory, not a native-endian packed integer. */
    KINEMIUM_FRAMEBUFFER_RGBA8 = 0,
    KINEMIUM_FRAMEBUFFER_BGRA8 = 1,
    KINEMIUM_FRAMEBUFFER_ARGB8 = 2,
    KINEMIUM_FRAMEBUFFER_ABGR8 = 3,

    /* Opaque 24-bit and 32-bit byte layouts. X is ignored. */
    KINEMIUM_FRAMEBUFFER_RGB8 = 4,
    KINEMIUM_FRAMEBUFFER_BGR8 = 5,
    KINEMIUM_FRAMEBUFFER_RGBX8 = 6,
    KINEMIUM_FRAMEBUFFER_BGRX8 = 7,
    KINEMIUM_FRAMEBUFFER_XRGB8 = 8,
    KINEMIUM_FRAMEBUFFER_XBGR8 = 9,

    /* 16-bit packed words, with byte order stated explicitly. */
    KINEMIUM_FRAMEBUFFER_RGB565_LE = 10,
    KINEMIUM_FRAMEBUFFER_BGR565_LE = 11,
    KINEMIUM_FRAMEBUFFER_RGB565_BE = 12,
    KINEMIUM_FRAMEBUFFER_BGR565_BE = 13,

    /* 32-bit packed words, little-endian; R/G/B use 10 bits, A/X uses 2. */
    KINEMIUM_FRAMEBUFFER_RGB10A2_LE = 14,
    KINEMIUM_FRAMEBUFFER_BGR10A2_LE = 15,
    KINEMIUM_FRAMEBUFFER_RGB10X2_LE = 16,
    KINEMIUM_FRAMEBUFFER_BGR10X2_LE = 17,

    /* 16-bit normalized channels, little-endian per channel. */
    KINEMIUM_FRAMEBUFFER_RGBA16_UNORM_LE = 18,
    KINEMIUM_FRAMEBUFFER_BGRA16_UNORM_LE = 19,
    KINEMIUM_FRAMEBUFFER_ARGB16_UNORM_LE = 20,
    KINEMIUM_FRAMEBUFFER_ABGR16_UNORM_LE = 21,
    KINEMIUM_FRAMEBUFFER_RGB16_UNORM_LE = 22,
    KINEMIUM_FRAMEBUFFER_BGR16_UNORM_LE = 23
} Kinemium_FramebufferFormat;

typedef enum Kinemium_FramebufferAlphaMode {
    /* Ignore any source alpha and treat each pixel as fully opaque. */
    KINEMIUM_FRAMEBUFFER_ALPHA_OPAQUE = 0,
    /* RGB channels are already multiplied by alpha. */
    KINEMIUM_FRAMEBUFFER_ALPHA_PREMULTIPLIED = 1,
    /* RGB channels are straight; Kinemium premultiplies them while copying. */
    KINEMIUM_FRAMEBUFFER_ALPHA_UNPREMULTIPLIED = 2
} Kinemium_FramebufferAlphaMode;

/* Copies caller-owned pixels into the context. Supports RGBA/BGRA/ARGB/ABGR
   and RGB/BGR byte layouts, RGB565, and 10:10:10:2 packed formats.
   SetFramebuffer preserves the original RGBA8/BGRA8 premultiplied behavior.
   Use SetFramebufferEx to select opaque, premultiplied, or straight alpha.
   row_bytes is the source stride; input is limited to 64 MiB per frame.
   Windowed output draws in the post-3D overlay pass; headless output draws
   into its 2D output surface. The frame is scaled to the full render target.
   Pass NULL pixels and zero dimensions/stride to clear the framebuffer. */
KINEMIUM_API bool Kinemium_SetFramebuffer(Kinemium_Context *context, const void *pixels,
    int32_t width, int32_t height, uint32_t row_bytes, Kinemium_FramebufferFormat format,
    bool flip_y, uint8_t alpha);
KINEMIUM_API bool Kinemium_SetFramebufferEx(Kinemium_Context *context, const void *pixels,
    int32_t width, int32_t height, uint32_t row_bytes, Kinemium_FramebufferFormat format,
    Kinemium_FramebufferAlphaMode alpha_mode, bool flip_y, uint8_t alpha);
KINEMIUM_API bool Kinemium_ResizeRenderer(Kinemium_Context *context, int32_t width, int32_t height);
KINEMIUM_API bool Kinemium_GetRendererSize(Kinemium_Context *context, int32_t *width, int32_t *height);
KINEMIUM_API void *Kinemium_GetNativeRenderer(Kinemium_Context *context);
/* Returns the borrowed filament::Scene* for this context's renderer as an opaque pointer.
   The pointer is NULL when the context has no renderer and remains valid only until
   Kinemium_Destroy(context). The SDK does not transfer ownership of the Filament scene. */
KINEMIUM_API void *Kinemium_GetFilamentScene(Kinemium_Context *context);
/* Copies the latest headless GUI frame as premultiplied RGBA8. row_bytes includes any row padding.
   Pass a null buffer to query required_bytes and row_bytes before allocating. */
KINEMIUM_API bool Kinemium_CopyHeadlessPixels(Kinemium_Context *context, void *buffer,
    uint64_t capacity, uint64_t *required_bytes, uint32_t *row_bytes);
typedef enum Kinemium_ValueKind {
    KINEMIUM_VALUE_NIL = 0,
    KINEMIUM_VALUE_BOOLEAN = 1,
    KINEMIUM_VALUE_NUMBER = 2,
    KINEMIUM_VALUE_STRING = 3,
    KINEMIUM_VALUE_VECTOR3 = 4,
    KINEMIUM_VALUE_INSTANCE = 5,
    KINEMIUM_VALUE_OTHER = 6,
    KINEMIUM_VALUE_COLOR3 = 7,
    KINEMIUM_VALUE_INTEGER = 8
} Kinemium_ValueKind;
/* KINEMIUM_VALUE_INTEGER uses integer; KINEMIUM_VALUE_COLOR3 stores RGB in vector. */
typedef struct Kinemium_Value {
    Kinemium_ValueKind kind;
    double number;
    int64_t integer;
    bool boolean;
    Kinemium_Vector3 vector;
    Kinemium_Handle instance;
    const char *text;
    uint64_t text_length;
} Kinemium_Value;
KINEMIUM_API bool Kinemium_HandleGetValue(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
KINEMIUM_API bool Kinemium_HandleSetValue(Kinemium_Context *context, Kinemium_Handle handle, const char *property, const Kinemium_Value *value);
KINEMIUM_API bool Kinemium_Invoke(Kinemium_Context *context, Kinemium_Handle handle,
    const char *method, const Kinemium_Value *args, uint64_t arg_count,
    Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
typedef bool (*Kinemium_NativeCallback)(void *user_data, uint32_t argument_count,
    const Kinemium_Value *arguments, Kinemium_Value *output);
KINEMIUM_API bool Kinemium_RegisterNativeFunction(Kinemium_Context *context, const char *name,
    Kinemium_NativeCallback callback, void *user_data);
KINEMIUM_API bool Kinemium_UnregisterNativeFunction(Kinemium_Context *context, const char *name);
KINEMIUM_API Kinemium_Context *Kinemium_CreateForSDLWindow(void *sdl_window, int32_t width, int32_t height, int32_t mode);
KINEMIUM_API bool Kinemium_ProcessSDLEvent(Kinemium_Context *context, const void *sdl_event);
typedef struct Kinemium_Color3 {
    double r;
    double g;
    double b;
} Kinemium_Color3;
struct Kinemium_NumberSequenceKeypoint {
    double time;
    double value;
    double envelope;
};
struct Kinemium_ColorSequenceKeypoint {
    double time;
    Kinemium_Color3 value;
};
/* Slice descriptors used only as native-class field storage. Their keypoint
   buffers are engine-managed after a native property is assigned. */
typedef struct Kinemium_NumberSequence {
    Kinemium_NumberSequenceKeypoint *keypoints;
    uint64_t count;
    uint64_t capacity;
} Kinemium_NumberSequence;
typedef struct Kinemium_ColorSequence {
    Kinemium_ColorSequenceKeypoint *keypoints;
    uint64_t count;
    uint64_t capacity;
} Kinemium_ColorSequence;
typedef struct Kinemium_CFrame {
    double x;
    double y;
    double z;
    double r00;
    double r01;
    double r02;
    double r10;
    double r11;
    double r12;
    double r20;
    double r21;
    double r22;
} Kinemium_CFrame;
KINEMIUM_API bool Kinemium_HandleGetColor3(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Color3 *output);
KINEMIUM_API bool Kinemium_HandleSetColor3(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_Color3 value);
KINEMIUM_API bool Kinemium_HandleGetCFrame(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_CFrame *output);
KINEMIUM_API bool Kinemium_HandleSetCFrame(Kinemium_Context *context, Kinemium_Handle handle, const char *property, Kinemium_CFrame value);
KINEMIUM_API uint32_t Kinemium_GetABIMajor(void);
KINEMIUM_API uint32_t Kinemium_GetABIMinor(void);
typedef enum Kinemium_PropertyKind {
    KINEMIUM_BOOLEAN = 1,
    KINEMIUM_NUMBER = 2,
    KINEMIUM_STRING = 3,
    KINEMIUM_VECTOR3 = 4,
    KINEMIUM_COLOR3 = 5,
    KINEMIUM_CFRAME = 6,
    KINEMIUM_INTEGER = 7,
    KINEMIUM_VECTOR2 = 8,
    KINEMIUM_UDIM = 9,
    KINEMIUM_UDIM2 = 10,
    KINEMIUM_NUMBER_RANGE = 11,
    KINEMIUM_NUMBER_SEQUENCE = 12,
    KINEMIUM_COLOR_SEQUENCE = 13
} Kinemium_PropertyKind;
#define KINEMIUM_CLASS_CREATABLE 1u
#define KINEMIUM_CLASS_SERVICE 2u
#define KINEMIUM_CLASS_MAX_PROPERTIES 32u
#define KINEMIUM_CLASS_MAX_METHODS 16u
typedef struct Kinemium_ClassPropertyDesc {
    const char *name;
    Kinemium_PropertyKind kind;
    uint64_t offset;
    bool read_only;
} Kinemium_ClassPropertyDesc;
typedef bool (*Kinemium_ClassMethodFn)(Kinemium_Context *context, void *data,
    uint32_t argument_count, const Kinemium_Value *arguments, Kinemium_Value *output);
typedef struct Kinemium_ClassMethodDesc {
    const char *name;
    Kinemium_ClassMethodFn callback;
} Kinemium_ClassMethodDesc;
typedef void (*Kinemium_ClassConstructFn)(Kinemium_Context *context, void *data);
typedef void (*Kinemium_ClassStepFn)(Kinemium_Context *context, void *data, double delta_seconds);
typedef enum Kinemium_GuiInputType {
    KINEMIUM_GUI_INPUT_MOUSE_MOVE = 1,
    KINEMIUM_GUI_INPUT_MOUSE_BUTTON_DOWN = 2,
    KINEMIUM_GUI_INPUT_MOUSE_BUTTON_UP = 3,
    KINEMIUM_GUI_INPUT_MOUSE_WHEEL = 4,
    KINEMIUM_GUI_INPUT_KEY_DOWN = 5,
    KINEMIUM_GUI_INPUT_KEY_UP = 6,
    KINEMIUM_GUI_INPUT_TEXT = 7,
    KINEMIUM_GUI_INPUT_FOCUS_GAINED = 8,
    KINEMIUM_GUI_INPUT_FOCUS_LOST = 9
} Kinemium_GuiInputType;
#define KINEMIUM_GUI_MOD_CTRL      (1u << 0)
#define KINEMIUM_GUI_MOD_SHIFT     (1u << 1)
#define KINEMIUM_GUI_MOD_ALT       (1u << 2)
#define KINEMIUM_GUI_MOD_META      (1u << 3)
#define KINEMIUM_GUI_MOD_CAPSLOCK  (1u << 4)
#define KINEMIUM_GUI_MOD_NUMLOCK   (1u << 5)
typedef struct Kinemium_GuiInputEvent {
    uint32_t size;
    Kinemium_GuiInputType type;
    float x, y;
    float delta_x, delta_y;
    float wheel_x, wheel_y;
    uint32_t button;
    uint32_t scancode;
    uint32_t modifiers;
    const char *text;
} Kinemium_GuiInputEvent;
typedef void (*Kinemium_ClassInputFn)(Kinemium_Context *context, Kinemium_Handle instance,
    void *data, const Kinemium_GuiInputEvent *event);
typedef bool (*Kinemium_ClassGetFn)(Kinemium_Context *context, void *data, const char *name, Kinemium_Value *output);
typedef bool (*Kinemium_ClassSetFn)(Kinemium_Context *context, void *data, const char *name, const Kinemium_Value *input);
typedef struct Kinemium_BatchInstance {
    Kinemium_Handle instance;
    void *data;
} Kinemium_BatchInstance;
typedef void (*Kinemium_ClassBatchStepFn)(Kinemium_Context *context,
    Kinemium_BatchInstance *instances, uint32_t count, double delta_seconds);
typedef uint32_t (*Kinemium_ClassRenderFn)(Kinemium_Context *context, Kinemium_Handle instance,
    void *data, Kinemium_GuiCanvas *canvas);
#define KINEMIUM_GUI_RENDER_DYNAMIC 1u
typedef struct Kinemium_ClassDesc {
    uint32_t size;
    uint32_t flags;
    const char *name;
    const char *base;
    uint64_t data_size;
    uint32_t property_count;
    uint32_t method_count;
    Kinemium_ClassPropertyDesc properties[KINEMIUM_CLASS_MAX_PROPERTIES];
    Kinemium_ClassMethodDesc methods[KINEMIUM_CLASS_MAX_METHODS];
    Kinemium_ClassConstructFn on_construct;
    Kinemium_ClassConstructFn on_destroy;
    Kinemium_ClassStepFn on_step;
    Kinemium_ClassBatchStepFn on_batch_step;
    Kinemium_ClassGetFn on_get;
    Kinemium_ClassSetFn on_set;
    Kinemium_ClassRenderFn on_render;
    Kinemium_ClassInputFn on_input;
} Kinemium_ClassDesc;
typedef Kinemium_ClassDesc Kinemium_ServiceDesc;
KINEMIUM_API bool Kinemium_RegisterClass(Kinemium_Context *context, const Kinemium_ClassDesc *desc);
KINEMIUM_API bool Kinemium_UnregisterClass(Kinemium_Context *context, const char *name);
KINEMIUM_API bool Kinemium_RegisterService(Kinemium_Context *context, const Kinemium_ServiceDesc *desc);
KINEMIUM_API void *Kinemium_HandleGetNativeData(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API bool Kinemium_GuiGetSize(Kinemium_GuiCanvas *canvas, float *width, float *height);
KINEMIUM_API bool Kinemium_GuiInvalidate(Kinemium_Context *context, Kinemium_Handle instance);
KINEMIUM_API void Kinemium_GuiDrawRect(Kinemium_GuiCanvas *canvas, float x, float y, float width, float height,
    uint8_t r, uint8_t g, uint8_t b, uint8_t a, float stroke_width);
KINEMIUM_API void Kinemium_GuiDrawRoundRect(Kinemium_GuiCanvas *canvas, float x, float y, float width, float height,
    float radius, uint8_t r, uint8_t g, uint8_t b, uint8_t a, float stroke_width);
KINEMIUM_API void Kinemium_GuiDrawCircle(Kinemium_GuiCanvas *canvas, float cx, float cy, float radius,
    uint8_t r, uint8_t g, uint8_t b, uint8_t a, float stroke_width);
KINEMIUM_API void Kinemium_GuiDrawLine(Kinemium_GuiCanvas *canvas, float x0, float y0, float x1, float y1,
    float stroke_width, uint8_t r, uint8_t g, uint8_t b, uint8_t a);
KINEMIUM_API void Kinemium_GuiDrawArc(Kinemium_GuiCanvas *canvas, float x, float y, float width, float height,
    float start_angle, float sweep_angle, bool use_center, uint8_t r, uint8_t g, uint8_t b, uint8_t a, float stroke_width);
KINEMIUM_API void Kinemium_GuiDrawPolygon(Kinemium_GuiCanvas *canvas, const float *points, uint32_t point_count,
    bool closed, uint8_t r, uint8_t g, uint8_t b, uint8_t a, float stroke_width);
KINEMIUM_API void Kinemium_GuiDrawText(Kinemium_GuiCanvas *canvas, const char *text, float x, float baseline_y,
    float font_size, uint8_t r, uint8_t g, uint8_t b, uint8_t a);
KINEMIUM_API bool Kinemium_GuiDrawPixels(Kinemium_GuiCanvas *canvas, const void *pixels, uint64_t data_size,
    int32_t pixel_width, int32_t pixel_height, uint32_t row_bytes, float x, float y, float width, float height, uint8_t alpha);
KINEMIUM_API void Kinemium_GuiSave(Kinemium_GuiCanvas *canvas);
KINEMIUM_API void Kinemium_GuiRestore(Kinemium_GuiCanvas *canvas);
KINEMIUM_API void Kinemium_GuiTranslate(Kinemium_GuiCanvas *canvas, float x, float y);
KINEMIUM_API void Kinemium_GuiRotate(Kinemium_GuiCanvas *canvas, float degrees);
KINEMIUM_API void Kinemium_GuiScale(Kinemium_GuiCanvas *canvas, float x, float y);
KINEMIUM_API void Kinemium_GuiClipRect(Kinemium_GuiCanvas *canvas, float x, float y, float width, float height);
typedef uint64_t Kinemium_Connection;
typedef void (*Kinemium_SignalCallback)(Kinemium_Context *context, void *user_data,
    uint32_t argument_count, const Kinemium_Value *arguments);
KINEMIUM_API Kinemium_Connection Kinemium_ConnectSignal(Kinemium_Context *context,
    Kinemium_Handle instance, const char *name, Kinemium_SignalCallback callback,
    void *user_data, bool once);
KINEMIUM_API bool Kinemium_DisconnectSignal(Kinemium_Context *context, Kinemium_Connection connection);
/* Physics convenience subscriptions. 3D BasePart.Touched and 2D Trigger2D.Touched/TouchEnded
   callbacks receive the other Part/Part2D as argument 0, represented as KINEMIUM_VALUE_INSTANCE. */
KINEMIUM_API Kinemium_Connection Kinemium_PhysicsConnectTouched(Kinemium_Context *context,
    Kinemium_Handle part, Kinemium_SignalCallback callback, void *user_data, bool once);
KINEMIUM_API Kinemium_Connection Kinemium_Physics2DConnectTouched(Kinemium_Context *context,
    Kinemium_Handle trigger, Kinemium_SignalCallback callback, void *user_data, bool once);
KINEMIUM_API Kinemium_Connection Kinemium_Physics2DConnectTouchEnded(Kinemium_Context *context,
    Kinemium_Handle trigger, Kinemium_SignalCallback callback, void *user_data, bool once);
KINEMIUM_API bool Kinemium_SignalConnected(Kinemium_Context *context, Kinemium_Connection connection);
KINEMIUM_API bool Kinemium_FireSignal(Kinemium_Context *context, Kinemium_Handle instance,
    const char *name, const Kinemium_Value *arguments, uint32_t argument_count);
typedef bool (*Kinemium_DatatypeConstructFn)(Kinemium_Context *context, void *data,
    uint32_t count, const Kinemium_Value *arguments);
typedef int32_t (*Kinemium_DatatypeEncodeFn)(Kinemium_Context *context, void *data,
    void *buffer, uint64_t capacity, uint64_t *required_size);
typedef bool (*Kinemium_DatatypeDecodeFn)(Kinemium_Context *context, void *data,
    const void *buffer, uint64_t size);
#define KINEMIUM_DATATYPE_PERSISTABLE 1u
#define KINEMIUM_DATATYPE_REPLICATED 2u
typedef bool (*Kinemium_DatatypeBinaryFn)(Kinemium_Context *context, const void *left,
    const void *right, void *output);
typedef bool (*Kinemium_DatatypeEqualFn)(Kinemium_Context *context, const void *left,
    const void *right);
typedef const char *(*Kinemium_DatatypeStringFn)(Kinemium_Context *context, const void *value);
typedef struct Kinemium_DatatypeDesc {
    uint32_t size;
    uint32_t flags;
    const char *name;
    const char *library;
    uint64_t data_size;
    uint32_t wire_version;
    uint32_t property_count;
    uint32_t method_count;
    Kinemium_ClassPropertyDesc properties[KINEMIUM_CLASS_MAX_PROPERTIES];
    Kinemium_ClassMethodDesc methods[KINEMIUM_CLASS_MAX_METHODS];
    Kinemium_DatatypeConstructFn on_construct;
    Kinemium_ClassConstructFn on_destroy;
    Kinemium_DatatypeEncodeFn on_encode;
    Kinemium_DatatypeDecodeFn on_decode;
    Kinemium_DatatypeBinaryFn on_add;
    Kinemium_DatatypeBinaryFn on_subtract;
    Kinemium_DatatypeBinaryFn on_multiply;
    Kinemium_DatatypeBinaryFn on_divide;
    Kinemium_DatatypeBinaryFn on_negate;
    Kinemium_DatatypeEqualFn on_equal;
    Kinemium_DatatypeStringFn on_string;
} Kinemium_DatatypeDesc;
KINEMIUM_API bool Kinemium_RegisterDatatype(Kinemium_Context *context, const Kinemium_DatatypeDesc *desc);
KINEMIUM_API bool Kinemium_UnregisterDatatype(Kinemium_Context *context, const char *name);

#ifdef __cplusplus
#define KINEMIUM_ZERO_INIT {}
#else
#define KINEMIUM_ZERO_INIT {0}
#endif

static inline Kinemium_ClassDesc Kinemium_Class(const char *name, const char *base, uint64_t data_size) {
    Kinemium_ClassDesc desc = KINEMIUM_ZERO_INIT;
    desc.size = sizeof(desc); desc.flags = KINEMIUM_CLASS_CREATABLE;
    desc.name = name; desc.base = base; desc.data_size = data_size;
    return desc;
}
static inline Kinemium_ServiceDesc Kinemium_Service(const char *name, uint64_t data_size) {
    Kinemium_ServiceDesc desc = Kinemium_Class(name, "Service", data_size);
    desc.flags = KINEMIUM_CLASS_SERVICE;
    return desc;
}
static inline bool Kinemium_ClassProperty(Kinemium_ClassDesc *desc, const char *name,
                                            Kinemium_PropertyKind kind, uint64_t offset) {
    if (!desc || !name || desc->property_count >= KINEMIUM_CLASS_MAX_PROPERTIES) return false;
    Kinemium_ClassPropertyDesc *prop = &desc->properties[desc->property_count++];
    prop->name = name; prop->kind = kind; prop->offset = offset;
    return true;
}
static inline bool Kinemium_ClassMethod(Kinemium_ClassDesc *desc, const char *name,
                                          Kinemium_ClassMethodFn callback) {
    if (!desc || !name || !callback || desc->method_count >= KINEMIUM_CLASS_MAX_METHODS) return false;
    Kinemium_ClassMethodDesc *method = &desc->methods[desc->method_count++];
    method->name = name; method->callback = callback;
    return true;
}
static inline Kinemium_DatatypeDesc Kinemium_Datatype(const char *name, uint64_t data_size) {
    Kinemium_DatatypeDesc desc = KINEMIUM_ZERO_INIT;
    desc.size = sizeof(desc); desc.name = name; desc.data_size = data_size;
    return desc;
}
static inline bool Kinemium_DatatypeField(Kinemium_DatatypeDesc *desc, const char *name,
                                          Kinemium_PropertyKind kind, uint64_t offset) {
    if (!desc || !name || desc->property_count >= KINEMIUM_CLASS_MAX_PROPERTIES) return false;
    Kinemium_ClassPropertyDesc *prop = &desc->properties[desc->property_count++];
    prop->name = name; prop->kind = kind; prop->offset = offset;
    return true;
}
static inline bool Kinemium_DatatypeMethod(Kinemium_DatatypeDesc *desc, const char *name,
                                            Kinemium_ClassMethodFn callback) {
    if (!desc || !name || !callback || desc->method_count >= KINEMIUM_CLASS_MAX_METHODS) return false;
    Kinemium_ClassMethodDesc *method = &desc->methods[desc->method_count++];
    method->name = name; method->callback = callback;
    return true;
}

typedef uint64_t Kinemium_Callback;
KINEMIUM_API Kinemium_Callback Kinemium_RetainLuauCallback(Kinemium_Context *context, int32_t vm_index);
KINEMIUM_API Kinemium_Callback Kinemium_RetainGlobalFunction(Kinemium_Context *context, const char *name);
KINEMIUM_API bool Kinemium_ReleaseLuauCallback(Kinemium_Context *context, Kinemium_Callback callback);
KINEMIUM_API bool Kinemium_CallLuauCallback(Kinemium_Context *context, Kinemium_Callback callback,
    const Kinemium_Value *args, uint32_t arg_count, Kinemium_Value *result,
    char *text_buffer, uint64_t text_capacity);
typedef enum Kinemium_LogLevel {
    KINEMIUM_LOG_TRACE = 0,
    KINEMIUM_LOG_DEBUG = 1,
    KINEMIUM_LOG_INFO = 2,
    KINEMIUM_LOG_WARN = 3,
    KINEMIUM_LOG_ERROR = 4
} Kinemium_LogLevel;
KINEMIUM_API uint64_t Kinemium_GetServiceCount(Kinemium_Context *context);
KINEMIUM_API int64_t Kinemium_CopyServiceName(Kinemium_Context *context, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ServiceExists(Kinemium_Context *context, const char *name);
/* Native plugins: get a manifest-declared setting as JSON. required_size excludes NUL;
   pass output=NULL/capacity=0 to query the required buffer size. */
KINEMIUM_API bool Kinemium_GetNativePluginSettingJSON(Kinemium_Context *context,
    const char *extension_id, const char *key, char *output, uint64_t capacity,
    uint64_t *required_size);
/* Set a manifest-declared setting using a JSON scalar (for example, "false" or "42"). */
KINEMIUM_API bool Kinemium_SetNativePluginSettingJSON(Kinemium_Context *context,
    const char *extension_id, const char *key, const char *json_value);
KINEMIUM_API bool Kinemium_Log(Kinemium_Context *context, int32_t level, const char *message);
KINEMIUM_API int64_t Kinemium_CopyEngineVersion(char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_RegisterLibraryFunction(Kinemium_Context *context, const char *library, const char *name,
    Kinemium_NativeCallback callback, void *user_data);
KINEMIUM_API bool Kinemium_UnregisterLibraryFunction(Kinemium_Context *context, const char *library, const char *name);
KINEMIUM_API uint64_t Kinemium_HandleGetMethodCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyMethodName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasMethod(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API uint64_t Kinemium_HandleGetExportCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyExportName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasExport(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API bool Kinemium_LuauCallbackIsValid(Kinemium_Context *context, Kinemium_Callback callback);
KINEMIUM_API bool Kinemium_EvaluateLuau(Kinemium_Context *context, const char *source,
    Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
KINEMIUM_API Kinemium_Connection Kinemium_ConnectLuauSignal(Kinemium_Context *context,
    Kinemium_Handle instance, const char *name, Kinemium_Callback callback, bool once);
KINEMIUM_API bool Kinemium_InvokeExport(Kinemium_Context *context, Kinemium_Handle handle,
    const char *method, const Kinemium_Value *args, uint64_t arg_count,
    Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
KINEMIUM_API uint64_t Kinemium_HandleGetAttributeCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyAttributeName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasAttribute(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API bool Kinemium_HandleGetAttribute(Kinemium_Context *context, Kinemium_Handle handle, const char *name, Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
KINEMIUM_API bool Kinemium_HandleSetAttribute(Kinemium_Context *context, Kinemium_Handle handle, const char *name, const Kinemium_Value *value);
KINEMIUM_API bool Kinemium_HandleRemoveAttribute(Kinemium_Context *context, Kinemium_Handle handle, const char *name);
KINEMIUM_API uint64_t Kinemium_HandleGetTagCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyTagName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasTag(Kinemium_Context *context, Kinemium_Handle handle, const char *tag);
KINEMIUM_API bool Kinemium_HandleAddTag(Kinemium_Context *context, Kinemium_Handle handle, const char *tag);
KINEMIUM_API bool Kinemium_HandleRemoveTag(Kinemium_Context *context, Kinemium_Handle handle, const char *tag);
KINEMIUM_API uint64_t Kinemium_HandleGetMetadataRevision(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_ClassCopyParentName(Kinemium_Context *context, const char *class_name, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ClassIsA(Kinemium_Context *context, const char *class_name, const char *ancestor_name);
KINEMIUM_API uint64_t Kinemium_ClassGetMethodCount(Kinemium_Context *context, const char *class_name);
KINEMIUM_API int64_t Kinemium_ClassCopyMethodName(Kinemium_Context *context, const char *class_name, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ClassHasMethod(Kinemium_Context *context, const char *class_name, const char *method);
KINEMIUM_API uint64_t Kinemium_ClassGetEventCount(Kinemium_Context *context, const char *class_name);
KINEMIUM_API int64_t Kinemium_ClassCopyEventName(Kinemium_Context *context, const char *class_name, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ClassHasEvent(Kinemium_Context *context, const char *class_name, const char *event);
KINEMIUM_API uint64_t Kinemium_HandleGetEventCount(Kinemium_Context *context, Kinemium_Handle handle);
KINEMIUM_API int64_t Kinemium_HandleCopyEventName(Kinemium_Context *context, Kinemium_Handle handle, uint64_t index, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_HandleHasEvent(Kinemium_Context *context, Kinemium_Handle handle, const char *event);
KINEMIUM_API Kinemium_Handle Kinemium_HandleFindDescendant(Kinemium_Context *context, Kinemium_Handle ancestor, const char *name);
KINEMIUM_API Kinemium_Handle Kinemium_HandleFindDescendantOfClass(Kinemium_Context *context, Kinemium_Handle ancestor, const char *class_name);
KINEMIUM_API Kinemium_Handle Kinemium_HandleGetDescendantAt(Kinemium_Context *context, Kinemium_Handle ancestor, uint64_t index);
KINEMIUM_API uint64_t Kinemium_HandleCountTaggedDescendants(Kinemium_Context *context, Kinemium_Handle ancestor, const char *tag);
KINEMIUM_API Kinemium_Handle Kinemium_HandleFindTaggedDescendant(Kinemium_Context *context, Kinemium_Handle ancestor, const char *tag);


KINEMIUM_API Kinemium_Handle Kinemium_ServiceGetHandleAt(Kinemium_Context *context, uint64_t index);
KINEMIUM_API int64_t Kinemium_ServiceCopyClassName(Kinemium_Context *context, const char *name, char *buffer, uint64_t capacity);
KINEMIUM_API int64_t Kinemium_ServiceCopyGlobalName(Kinemium_Context *context, const char *name, char *buffer, uint64_t capacity);
KINEMIUM_API bool Kinemium_ServiceIsInitialized(Kinemium_Context *context, const char *name);
KINEMIUM_API bool Kinemium_ServiceGetProperty(Kinemium_Context *context, const char *name, const char *property,
    Kinemium_Value *output, char *text_buffer, uint64_t text_capacity);
KINEMIUM_API bool Kinemium_ServiceSetProperty(Kinemium_Context *context, const char *name, const char *property,
    const Kinemium_Value *value);

typedef enum Kinemium_AerodynamicsAtmosphere {
    KINEMIUM_AERODYNAMICS_ATMOSPHERE_LEGACY = 0,
    KINEMIUM_AERODYNAMICS_ATMOSPHERE_STANDARD = 1
} Kinemium_AerodynamicsAtmosphere;
typedef enum Kinemium_AerodynamicsMode {
    KINEMIUM_AERODYNAMICS_MODE_AUTO = 0,
    KINEMIUM_AERODYNAMICS_MODE_DRAG_ONLY = 1,
    KINEMIUM_AERODYNAMICS_MODE_WING = 2,
    KINEMIUM_AERODYNAMICS_MODE_DISABLED = 3
} Kinemium_AerodynamicsMode;
typedef enum Kinemium_AerodynamicsNormalAxis {
    KINEMIUM_AERODYNAMICS_NORMAL_AXIS_AUTO = 0,
    KINEMIUM_AERODYNAMICS_NORMAL_AXIS_X = 1,
    KINEMIUM_AERODYNAMICS_NORMAL_AXIS_Y = 2,
    KINEMIUM_AERODYNAMICS_NORMAL_AXIS_Z = 3
} Kinemium_AerodynamicsNormalAxis;
KINEMIUM_API bool Kinemium_AerodynamicsGetBoolean(Kinemium_Context *context, const char *property, bool *output);
KINEMIUM_API bool Kinemium_AerodynamicsSetBoolean(Kinemium_Context *context, const char *property, bool value);
KINEMIUM_API bool Kinemium_AerodynamicsGetNumber(Kinemium_Context *context, const char *property, double *output);
KINEMIUM_API bool Kinemium_AerodynamicsSetNumber(Kinemium_Context *context, const char *property, double value);
KINEMIUM_API bool Kinemium_AerodynamicsGetVector3(Kinemium_Context *context, const char *property, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_AerodynamicsSetVector3(Kinemium_Context *context, const char *property, Kinemium_Vector3 value);
KINEMIUM_API bool Kinemium_AerodynamicsGetEnum(Kinemium_Context *context, const char *property, int32_t *output);
KINEMIUM_API bool Kinemium_AerodynamicsSetEnum(Kinemium_Context *context, const char *property, int32_t value);
KINEMIUM_API bool Kinemium_AerodynamicsResetToDefaults(Kinemium_Context *context);

typedef enum Kinemium_NetworkMode {
    KINEMIUM_NETWORK_STOPPED = 0,
    KINEMIUM_NETWORK_SERVER = 1,
    KINEMIUM_NETWORK_CLIENT = 2
} Kinemium_NetworkMode;
typedef struct Kinemium_NetworkDiagnostics {
    int32_t mode;
    bool handshake_complete;
    bool scene_ready;
    bool replication_finished;
    uint32_t protocol_version;
    uint32_t handshake_status;
    uint64_t handshake_rejections;
    uint64_t malformed_packets;
    uint64_t rejected_packets;
    uint64_t version_mismatches;
    uint64_t schema_mismatches;
    uint64_t auth_failures;
    uint64_t bandwidth_drops;
    uint64_t states_applied;
    uint32_t tick;
} Kinemium_NetworkDiagnostics;
KINEMIUM_API int32_t Kinemium_NetworkGetMode(Kinemium_Context *context);
KINEMIUM_API uint32_t Kinemium_NetworkGetProtocolVersion(void);
KINEMIUM_API bool Kinemium_NetworkGetDiagnostics(Kinemium_Context *context, Kinemium_NetworkDiagnostics *output);
KINEMIUM_API bool Kinemium_NetworkGetSetting(Kinemium_Context *context, const char *name, double *output);
KINEMIUM_API bool Kinemium_NetworkSetSetting(Kinemium_Context *context, const char *name, double value);
KINEMIUM_API uint64_t Kinemium_NetworkGetPeerCount(Kinemium_Context *context);
KINEMIUM_API Kinemium_Handle Kinemium_NetworkGetPeerPlayer(Kinemium_Context *context, uint64_t index);
KINEMIUM_API bool Kinemium_NetworkGetPeerUserId(Kinemium_Context *context, uint64_t index, uint32_t *output);
KINEMIUM_API Kinemium_Connection Kinemium_NetworkConnectEvent(Kinemium_Context *context,
    Kinemium_SignalCallback callback, void *user_data, bool once);
KINEMIUM_API bool Kinemium_NetworkSetClientEventAllowed(Kinemium_Context *context, const char *name, bool allowed);
KINEMIUM_API bool Kinemium_NetworkSendStringEventTo(Kinemium_Context *context, Kinemium_Handle player,
    const char *name, const char *payload, bool reliable);
KINEMIUM_API bool Kinemium_NetworkRegisterInstance(Kinemium_Context *context, Kinemium_Handle instance, uint32_t *entity_id);
KINEMIUM_API uint32_t Kinemium_NetworkGetInstanceId(Kinemium_Context *context, Kinemium_Handle instance);
KINEMIUM_API bool Kinemium_NetworkUnregisterInstance(Kinemium_Context *context, Kinemium_Handle instance);
KINEMIUM_API bool Kinemium_NetworkSetRequireJoinToken(Kinemium_Context *context, bool required);
KINEMIUM_API bool Kinemium_NetworkSetJoinToken(Kinemium_Context *context, const char *token);


KINEMIUM_API uint64_t Kinemium_PlayersGetCount(Kinemium_Context *context);
KINEMIUM_API Kinemium_Handle Kinemium_PlayersGetAt(Kinemium_Context *context, uint64_t index);
KINEMIUM_API Kinemium_Handle Kinemium_PlayersGetLocalPlayer(Kinemium_Context *context);
KINEMIUM_API Kinemium_Handle Kinemium_PlayersFindByUserId(Kinemium_Context *context, uint32_t user_id);
KINEMIUM_API Kinemium_Handle Kinemium_PlayersFindByCharacter(Kinemium_Context *context, Kinemium_Handle character);
KINEMIUM_API bool Kinemium_PlayerGetUserId(Kinemium_Context *context, Kinemium_Handle player, uint32_t *output);
KINEMIUM_API Kinemium_Handle Kinemium_PlayerGetCharacter(Kinemium_Context *context, Kinemium_Handle player);
KINEMIUM_API bool Kinemium_PlayerGetPing(Kinemium_Context *context, Kinemium_Handle player, double *output);
KINEMIUM_API bool Kinemium_PlayerGetWalkSpeed(Kinemium_Context *context, Kinemium_Handle player, double *output);
KINEMIUM_API bool Kinemium_PlayerSetWalkSpeed(Kinemium_Context *context, Kinemium_Handle player, double value);
KINEMIUM_API bool Kinemium_PlayerGetJumpPower(Kinemium_Context *context, Kinemium_Handle player, double *output);
KINEMIUM_API bool Kinemium_PlayerSetJumpPower(Kinemium_Context *context, Kinemium_Handle player, double value);
KINEMIUM_API Kinemium_Handle Kinemium_PlayerLoadCharacter(Kinemium_Context *context, Kinemium_Handle player);


KINEMIUM_API bool Kinemium_PhysicsGetLinearVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_PhysicsSetLinearVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector3 velocity);
KINEMIUM_API bool Kinemium_PhysicsGetAngularVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_PhysicsSetAngularVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector3 velocity);
KINEMIUM_API bool Kinemium_PhysicsGetPartMass(Kinemium_Context *context, Kinemium_Handle part, double *output);
KINEMIUM_API bool Kinemium_PhysicsGetVelocityAtPosition(Kinemium_Context *context, Kinemium_Handle part,
    Kinemium_Vector3 world_position, Kinemium_Vector3 *output);
KINEMIUM_API bool Kinemium_PhysicsApplyImpulseAtPosition(Kinemium_Context *context, Kinemium_Handle part,
    Kinemium_Vector3 impulse, Kinemium_Vector3 world_position);

/*
 * A custom 3D backend owns the Workspace BasePart simulation while registered.
 * step runs on the engine thread once per simulation tick. Use the supplied SDK
 * handle APIs to enumerate/read/write Workspace parts; velocity, impulse, mass,
 * collision-filter and raycast operations are routed through this callback table.
 * Version 2 also receives every Workspace Constraint through step_constraint before
 * step. Constraint properties and attachment references can be read/written with the
 * regular Kinemium_Handle property APIs. Version 1 remains accepted for compatibility.
 * Return true from query/action callbacks only when the backend handled the request.
 */
#define KINEMIUM_PHYSICS_BACKEND_VERSION_1 1u
#define KINEMIUM_PHYSICS_BACKEND_VERSION_2 2u
typedef struct Kinemium_PhysicsBackend {
    uint32_t size;
    uint32_t version; /* KINEMIUM_PHYSICS_BACKEND_VERSION_1 or _VERSION_2 */
    void *user_data;
    void (*step)(Kinemium_Context *context, void *user_data, Kinemium_Handle workspace,
        double delta_seconds, double gravity);
    bool (*get_linear_velocity)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, Kinemium_Vector3 *output);
    bool (*set_linear_velocity)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, const Kinemium_Vector3 *value);
    bool (*get_angular_velocity)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, Kinemium_Vector3 *output);
    bool (*set_angular_velocity)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, const Kinemium_Vector3 *value);
    bool (*get_mass)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, double *output);
    bool (*apply_impulse)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, const Kinemium_Vector3 *impulse);
    bool (*apply_angular_impulse)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, const Kinemium_Vector3 *impulse);
    bool (*apply_impulse_at_position)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, const Kinemium_Vector3 *impulse, const Kinemium_Vector3 *world_position);
    bool (*can_collide_with)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle part, Kinemium_Handle other);
    bool (*raycast)(Kinemium_Context *context, void *user_data,
        const Kinemium_Vector3 *origin, const Kinemium_Vector3 *direction, Kinemium_RaycastHit *output);
    /* Version 2: called once for each Constraint descendant before step. */
    void (*step_constraint)(Kinemium_Context *context, void *user_data,
        Kinemium_Handle constraint, Kinemium_Handle workspace, double delta_seconds);
} Kinemium_PhysicsBackend;
KINEMIUM_API bool Kinemium_PhysicsSetBackend(Kinemium_Context *context, const Kinemium_PhysicsBackend *backend);
KINEMIUM_API bool Kinemium_PhysicsClearBackend(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_PhysicsHasBackend(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_PhysicsFireTouched(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Handle other);

/* 2D physics uses Workspace2D/Box2D and pixel-based positions and velocities.
   Linear velocity is pixels/second; angular velocity and rotation are degrees/second and degrees. */
KINEMIUM_API bool Kinemium_Physics2DGetGravity(Kinemium_Context *context, Kinemium_Vector2 *output);
KINEMIUM_API bool Kinemium_Physics2DSetGravity(Kinemium_Context *context, Kinemium_Vector2 gravity);
KINEMIUM_API bool Kinemium_Physics2DGetLinearVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector2 *output);
KINEMIUM_API bool Kinemium_Physics2DSetLinearVelocity(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector2 velocity);
KINEMIUM_API bool Kinemium_Physics2DGetAngularVelocity(Kinemium_Context *context, Kinemium_Handle part, double *output);
KINEMIUM_API bool Kinemium_Physics2DSetAngularVelocity(Kinemium_Context *context, Kinemium_Handle part, double velocity);
KINEMIUM_API bool Kinemium_Physics2DApplyImpulse(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Vector2 impulse);
KINEMIUM_API bool Kinemium_Physics2DApplyAngularImpulse(Kinemium_Context *context, Kinemium_Handle part, double impulse);
KINEMIUM_API bool Kinemium_Physics2DGetTransform(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Physics2DTransform *output);
KINEMIUM_API bool Kinemium_Physics2DSetTransform(Kinemium_Context *context, Kinemium_Handle part, Kinemium_Physics2DTransform transform);
KINEMIUM_API bool Kinemium_Physics2DRaycast(Kinemium_Context *context, Kinemium_Vector2 origin,
    Kinemium_Vector2 direction, Kinemium_RaycastHit2D *output);
KINEMIUM_API uint64_t Kinemium_Physics2DGetTouchingPartCount(Kinemium_Context *context, Kinemium_Handle trigger);
KINEMIUM_API Kinemium_Handle Kinemium_Physics2DGetTouchingPartAt(Kinemium_Context *context, Kinemium_Handle trigger, uint64_t index);


typedef enum Kinemium_GPUComputeBindingKind {
    KINEMIUM_GPU_BIND_STORAGE_BUFFER = 0,
    KINEMIUM_GPU_BIND_UNIFORM_BUFFER = 1,
    KINEMIUM_GPU_BIND_SAMPLED_TEXTURE = 2,
    KINEMIUM_GPU_BIND_STORAGE_TEXTURE = 3
} Kinemium_GPUComputeBindingKind;
typedef enum Kinemium_GPUComputeTextureFormat {
    KINEMIUM_GPU_TEXTURE_RGBA8 = 0,
    KINEMIUM_GPU_TEXTURE_RGBA8_SRGB = 1,
    KINEMIUM_GPU_TEXTURE_R8 = 2,
    KINEMIUM_GPU_TEXTURE_RG8 = 3,
    KINEMIUM_GPU_TEXTURE_R32F = 4,
    KINEMIUM_GPU_TEXTURE_RG32F = 5,
    KINEMIUM_GPU_TEXTURE_RGBA16F = 6,
    KINEMIUM_GPU_TEXTURE_RGBA32F = 7,
    KINEMIUM_GPU_TEXTURE_R32UI = 8
} Kinemium_GPUComputeTextureFormat;
typedef enum Kinemium_GPUComputeTextureDimension {
    KINEMIUM_GPU_TEXTURE_1D = 0,
    KINEMIUM_GPU_TEXTURE_2D = 1,
    KINEMIUM_GPU_TEXTURE_3D = 2,
    KINEMIUM_GPU_TEXTURE_2D_ARRAY = 3
} Kinemium_GPUComputeTextureDimension;
typedef struct Kinemium_GPUComputeCapabilities {
    char name[256];
    uint32_t max_buffer_size, max_uniform_size;
    uint32_t max_texture_1d, max_texture_2d, max_texture_3d, max_texture_layers;
    uint32_t max_shared_memory, max_workgroup_invocations;
    uint32_t max_workgroup_size[3], max_workgroup_count[3];
    bool float64, int64, int16, extended_storage;
    uint32_t compute_queues;
    bool timeline_semaphores;
} Kinemium_GPUComputeCapabilities;
typedef struct Kinemium_GPUComputeTaskInfo {
    uint32_t queue, dispatch_count;
    bool complete;
} Kinemium_GPUComputeTaskInfo;
typedef struct Kinemium_GPUComputeTextureDesc {
    uint32_t width, height, depth, layers;
    uint32_t format, dimension;
    bool writable, nearest, clamp, mipmaps;
} Kinemium_GPUComputeTextureDesc;
typedef struct Kinemium_GPUComputeTextureInfo {
    Kinemium_GPUComputeTextureDesc desc;
    uint32_t mip_levels;
} Kinemium_GPUComputeTextureInfo;
typedef struct Kinemium_GPUComputeRenderStats {
    uint64_t direct_texture_dispatches, direct_texture_bytes;
    uint64_t pixel_readback_bytes, pixel_upload_bytes;
} Kinemium_GPUComputeRenderStats;

KINEMIUM_API bool Kinemium_GPUComputeOpen(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeClose(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeGetCapabilities(Kinemium_Context *context, Kinemium_GPUComputeCapabilities *output);
KINEMIUM_API bool Kinemium_GPUComputeCreateBuffer(Kinemium_Context *context, uint64_t bytes, uint32_t *buffer_id);
KINEMIUM_API bool Kinemium_GPUComputeDestroyBuffer(Kinemium_Context *context, uint32_t buffer_id);
KINEMIUM_API bool Kinemium_GPUComputeWriteBuffer(Kinemium_Context *context, uint32_t buffer_id, const void *data, uint64_t bytes, uint64_t offset);
KINEMIUM_API bool Kinemium_GPUComputeReadBuffer(Kinemium_Context *context, uint32_t buffer_id, uint64_t offset, uint64_t bytes, void *output, uint64_t capacity);
KINEMIUM_API bool Kinemium_GPUComputeCopyBuffer(Kinemium_Context *context, uint32_t source_id, uint32_t destination_id, uint64_t bytes, uint64_t source_offset, uint64_t destination_offset);
KINEMIUM_API bool Kinemium_GPUComputeFillBuffer(Kinemium_Context *context, uint32_t buffer_id, uint32_t value, uint64_t bytes, uint64_t offset);
KINEMIUM_API bool Kinemium_GPUComputeCreatePipeline(Kinemium_Context *context, const char *glsl_source, uint32_t binding_count, const uint32_t *binding_kinds, uint32_t *pipeline_id);
KINEMIUM_API bool Kinemium_GPUComputeUsePipeline(Kinemium_Context *context, uint32_t pipeline_id);
KINEMIUM_API bool Kinemium_GPUComputeDestroyPipeline(Kinemium_Context *context, uint32_t pipeline_id);
KINEMIUM_API bool Kinemium_GPUComputeBindBuffer(Kinemium_Context *context, uint32_t binding, uint32_t buffer_id);
KINEMIUM_API bool Kinemium_GPUComputeUnbind(Kinemium_Context *context, uint32_t binding);
KINEMIUM_API bool Kinemium_GPUComputeSetPushConstants(Kinemium_Context *context, const void *data, uint64_t bytes);
KINEMIUM_API bool Kinemium_GPUComputeDispatch(Kinemium_Context *context, uint32_t x, uint32_t y, uint32_t z);
KINEMIUM_API bool Kinemium_GPUComputePoll(Kinemium_Context *context, bool *completed);
KINEMIUM_API bool Kinemium_GPUComputeBeginCommands(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeSubmitCommands(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeCancelCommands(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeBarrier(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeBeginTask(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeSubmitTask(Kinemium_Context *context, uint32_t x, uint32_t y, uint32_t z, uint32_t *task_id);
KINEMIUM_API bool Kinemium_GPUComputeSubmitTaskBatch(Kinemium_Context *context, uint32_t *task_id);
KINEMIUM_API bool Kinemium_GPUComputePollTask(Kinemium_Context *context, uint32_t task_id, bool *completed);
KINEMIUM_API bool Kinemium_GPUComputeGetTaskInfo(Kinemium_Context *context, uint32_t task_id, Kinemium_GPUComputeTaskInfo *output);
KINEMIUM_API uint32_t Kinemium_GPUComputePendingTaskCount(Kinemium_Context *context);
KINEMIUM_API bool Kinemium_GPUComputeCreateTexture(Kinemium_Context *context, const Kinemium_GPUComputeTextureDesc *desc, const void *pixels, uint64_t pixel_bytes, uint32_t *texture_id);
KINEMIUM_API bool Kinemium_GPUComputeGetTextureInfo(Kinemium_Context *context, uint32_t texture_id, Kinemium_GPUComputeTextureInfo *output);
KINEMIUM_API bool Kinemium_GPUComputeBindTexture(Kinemium_Context *context, uint32_t binding, uint32_t texture_id);
KINEMIUM_API bool Kinemium_GPUComputeDestroyTexture(Kinemium_Context *context, uint32_t texture_id);
KINEMIUM_API bool Kinemium_GPUComputeDispatchMaterialTexture(Kinemium_Context *context, Kinemium_Handle material_variant, const char *sampler_name, const char *glsl_source, uint32_t width, uint32_t height);
KINEMIUM_API bool Kinemium_GPUComputeGetRenderStats(Kinemium_GPUComputeRenderStats *output);

typedef enum Kinemium_SceneShape {
    KINEMIUM_SCENE_CUBE = 0,
    KINEMIUM_SCENE_SPHERE = 1,
    KINEMIUM_SCENE_CYLINDER = 2,
    KINEMIUM_SCENE_PYRAMID = 3
} Kinemium_SceneShape;
typedef enum Kinemium_SceneMaterial {
    KINEMIUM_SCENE_STANDARD = 0,
    KINEMIUM_SCENE_NEON = 1,
    KINEMIUM_SCENE_GLASS = 2
} Kinemium_SceneMaterial;
#define KINEMIUM_SCENE_CAST_SHADOWS (1u << 0)
#define KINEMIUM_SCENE_RECEIVE_SHADOWS (1u << 1)
typedef struct Kinemium_SceneVertex {
    float position[3];
    float normal[3];
    float uv[2];
} Kinemium_SceneVertex;
typedef struct Kinemium_SceneMeshDesc {
    uint32_t size;
    uint32_t vertex_count;
    uint32_t index_count;
    bool double_sided;
    const Kinemium_SceneVertex *vertices;
    /* Optional: four floats (RGBA) per vertex. */
    const float *colors;
    /* Three per triangle, counter-clockwise seen from the front. */
    const uint32_t *indices;
} Kinemium_SceneMeshDesc;
/* Built-in shapes are 1 stud across, so scale is their size in studs. */
typedef struct Kinemium_SceneDrawItem {
    uint32_t size;
    uint32_t mesh;
    uint32_t texture;
    uint32_t material;
    uint32_t flags;
    float color[4];
    float roughness;
    float metallic;
    float glow;
    double scale[3];
    Kinemium_CFrame cframe;
} Kinemium_SceneDrawItem;
typedef void (*Kinemium_SceneRenderFn)(Kinemium_Context *context, void *user_data, double delta_seconds);

/* Called once for every rendered 3D frame. Each plugin has one callback; pass NULL to remove it. */
KINEMIUM_API bool Kinemium_SceneSetRenderCallback(Kinemium_Context *context, Kinemium_SceneRenderFn callback, void *user_data);
KINEMIUM_API bool Kinemium_SceneCreateShape(Kinemium_Context *context, uint32_t shape, uint32_t *mesh);
KINEMIUM_API bool Kinemium_SceneCreateMesh(Kinemium_Context *context, const Kinemium_SceneMeshDesc *desc, uint32_t *mesh);
KINEMIUM_API bool Kinemium_SceneLoadModel(Kinemium_Context *context, const void *data, uint64_t bytes, const char *format, uint32_t *mesh);
KINEMIUM_API bool Kinemium_SceneDestroyMesh(Kinemium_Context *context, uint32_t mesh);
KINEMIUM_API bool Kinemium_SceneCreateTexture(Kinemium_Context *context, uint32_t width, uint32_t height, const void *rgba, uint32_t *texture);
KINEMIUM_API bool Kinemium_SceneUpdateTexture(Kinemium_Context *context, uint32_t texture, uint32_t width, uint32_t height, const void *rgba);
KINEMIUM_API bool Kinemium_SceneDestroyTexture(Kinemium_Context *context, uint32_t texture);
/* Draws for the current frame only. Valid inside the render callback. */
KINEMIUM_API bool Kinemium_SceneDraw(Kinemium_Context *context, const Kinemium_SceneDrawItem *items, uint32_t count);
/* Copies the newest captured 3D scene as tightly packed RGBA8, top row first, without UI.
   Returns the image size in bytes, or 0 while no image is ready. Nothing is copied when the
   result is larger than capacity. Every call also asks for a new image, which arrives a few
   frames later; frame increases with each new image. width, height and frame may be NULL. */
KINEMIUM_API uint64_t Kinemium_SceneReadPixels(Kinemium_Context *context, void *rgba, uint64_t capacity, uint32_t *width, uint32_t *height, uint64_t *frame);

static inline Kinemium_SceneDrawItem Kinemium_SceneItem(uint32_t mesh, double x, double y, double z) {
    Kinemium_SceneDrawItem item = KINEMIUM_ZERO_INIT;
    item.size = sizeof(item); item.mesh = mesh;
    item.flags = KINEMIUM_SCENE_CAST_SHADOWS | KINEMIUM_SCENE_RECEIVE_SHADOWS;
    item.color[0] = item.color[1] = item.color[2] = item.color[3] = 1.0f;
    item.roughness = 0.8f; item.glow = 1.0f;
    item.scale[0] = item.scale[1] = item.scale[2] = 1.0;
    item.cframe.x = x; item.cframe.y = y; item.cframe.z = z;
    item.cframe.r00 = item.cframe.r11 = item.cframe.r22 = 1.0;
    return item;
}

#ifdef __cplusplus
}
#endif
#endif
