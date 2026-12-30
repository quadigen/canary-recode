#ifndef KINEMIUM_LANGUAGE_H
#define KINEMIUM_LANGUAGE_H

#include "kinemium.h"

#ifdef __cplusplus
extern "C" {
#endif

#define KINEMIUM_LANGUAGE_ABI_MAJOR 1u
#define KINEMIUM_LANGUAGE_ABI_MINOR 0u

typedef enum Kinemium_VariantKind {
    KINEMIUM_VARIANT_NIL = 0,
    KINEMIUM_VARIANT_BOOLEAN = 1,
    KINEMIUM_VARIANT_NUMBER = 2,
    KINEMIUM_VARIANT_STRING = 3,
    KINEMIUM_VARIANT_VECTOR3 = 4,
    KINEMIUM_VARIANT_INSTANCE = 5,
    KINEMIUM_VARIANT_OTHER = 6,
    KINEMIUM_VARIANT_COLOR3 = 7,
    KINEMIUM_VARIANT_INTEGER = 8,
    KINEMIUM_VARIANT_VECTOR2 = 9,
    KINEMIUM_VARIANT_UDIM = 10,
    KINEMIUM_VARIANT_UDIM2 = 11,
    KINEMIUM_VARIANT_NUMBER_RANGE = 12,
    KINEMIUM_VARIANT_CFRAME = 15,
    KINEMIUM_VARIANT_RECT = 16,
    KINEMIUM_VARIANT_ENUM_ITEM = 17,
    KINEMIUM_VARIANT_BUFFER = 18,
    KINEMIUM_VARIANT_DATATYPE = 19,
    KINEMIUM_VARIANT_TABLE = 20,
    KINEMIUM_VARIANT_FUNCTION = 21,
    KINEMIUM_VARIANT_SIGNAL = 22
} Kinemium_VariantKind;

typedef struct Kinemium_Variant {
    int32_t kind;
    uint32_t reserved;
    bool boolean;
    double number;
    int64_t integer;
    double components[12];
    Kinemium_Handle instance;
    uint64_t reference;
    const char *text;
    uint64_t text_length;
    const char *type_name;
} Kinemium_Variant;

typedef void (*Kinemium_VariantCallback)(
    Kinemium_Context *context, void *user_data, uint64_t call,
    const Kinemium_Variant *arguments, uint32_t argument_count);
typedef void (*Kinemium_VariantReleaseCallback)(void *user_data);

typedef enum Kinemium_CompletionStatus {
    KINEMIUM_COMPLETION_FINISHED = 0,
    KINEMIUM_COMPLETION_FAILED = 1,
    KINEMIUM_COMPLETION_CANCELLED = 2
} Kinemium_CompletionStatus;

typedef void (*Kinemium_VariantCompletion)(
    Kinemium_Context *context, void *user_data, int32_t status,
    const Kinemium_Variant *results, uint32_t result_count);

typedef enum Kinemium_ScriptKind {
    KINEMIUM_SCRIPT = 0,
    KINEMIUM_LOCAL_SCRIPT = 1,
    KINEMIUM_MODULE_SCRIPT = 2
} Kinemium_ScriptKind;

typedef enum Kinemium_ScriptSide {
    KINEMIUM_SCRIPT_SIDE_ANY = 0,
    KINEMIUM_SCRIPT_SIDE_SERVER = 1,
    KINEMIUM_SCRIPT_SIDE_CLIENT = 2
} Kinemium_ScriptSide;

typedef enum Kinemium_LanguageStage {
    KINEMIUM_STAGE_PRE_SIMULATION = 1,
    KINEMIUM_STAGE_POST_SIMULATION = 2,
    KINEMIUM_STAGE_HEARTBEAT = 3,
    KINEMIUM_STAGE_PRE_RENDER = 4
} Kinemium_LanguageStage;

typedef struct Kinemium_ScriptInfo {
    uint32_t size;
    int32_t kind;
    uint32_t side;
    uint64_t script;
    Kinemium_Handle instance;
    uint64_t revision;
    const char *name;
    const char *source;
    uint64_t source_length;
} Kinemium_ScriptInfo;

typedef struct Kinemium_LanguageDesc {
    uint32_t size;
    uint32_t abi_major;
    uint32_t abi_minor;
    const char *name;
    void *user_data;
    bool (*start)(Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *script);
    void (*stop)(Kinemium_Context *context, void *user_data, uint64_t script);
    void (*load_module)(Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *script, uint64_t call);
    bool (*compile)(Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *script);
    bool (*reload)(Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *script);
    void (*step)(Kinemium_Context *context, void *user_data, uint32_t stage, double delta_seconds);
    bool (*export_script)(Kinemium_Context *context, void *user_data, const Kinemium_ScriptInfo *script);
} Kinemium_LanguageDesc;

typedef enum Kinemium_TokenKind {
    KINEMIUM_TOKEN_PLAIN = 0,
    KINEMIUM_TOKEN_IDENTIFIER = 1,
    KINEMIUM_TOKEN_KEYWORD = 2,
    KINEMIUM_TOKEN_GLOBAL = 3,
    KINEMIUM_TOKEN_TYPE = 4,
    KINEMIUM_TOKEN_STRING = 5,
    KINEMIUM_TOKEN_ESCAPE = 6,
    KINEMIUM_TOKEN_INVALID_STRING = 7,
    KINEMIUM_TOKEN_COMMENT = 8,
    KINEMIUM_TOKEN_NUMBER = 9,
    KINEMIUM_TOKEN_HEX_NUMBER = 10,
    KINEMIUM_TOKEN_OPERATOR = 11,
    KINEMIUM_TOKEN_DELIMITER = 12,
    KINEMIUM_TOKEN_BRACKET = 13,
    KINEMIUM_TOKEN_ANNOTATION = 15
} Kinemium_TokenKind;

typedef struct Kinemium_Token {
    uint32_t start;
    uint32_t kind;
} Kinemium_Token;

typedef bool (*Kinemium_LineTokenizer)(
    void *user_data, const char *line, uint32_t length, uint64_t *state,
    Kinemium_Token *tokens, uint32_t capacity, uint32_t *count);

KINEMIUM_API bool Kinemium_RegisterScriptLanguage(Kinemium_Context *context, const Kinemium_LanguageDesc *description);
KINEMIUM_API bool Kinemium_UnregisterScriptLanguage(Kinemium_Context *context, const char *name);
KINEMIUM_API bool Kinemium_SetScriptTokenizer(Kinemium_Context *context, const char *name, Kinemium_LineTokenizer tokenizer, void *user_data);
KINEMIUM_API bool Kinemium_SetScriptAssistant(Kinemium_Context *context, const char *name, const Kinemium_Variant *function);
KINEMIUM_API uint64_t Kinemium_SetCurrentScript(Kinemium_Context *context, uint64_t script);
KINEMIUM_API bool Kinemium_ScriptIsRunning(Kinemium_Context *context, uint64_t script);
KINEMIUM_API bool Kinemium_ReportScriptError(Kinemium_Context *context, Kinemium_Handle instance, const char *message, uint32_t line, uint32_t column);
KINEMIUM_API bool Kinemium_SetExportedScript(Kinemium_Context *context, const char *data, uint64_t length);
KINEMIUM_API int64_t Kinemium_CopyExtensionFilesPath(Kinemium_Context *context, char *buffer, uint64_t capacity);
KINEMIUM_API Kinemium_Handle Kinemium_ResolveModule(Kinemium_Context *context, Kinemium_Handle instance, const char *path);
KINEMIUM_API int64_t Kinemium_CopyScriptLanguage(Kinemium_Context *context, Kinemium_Handle instance, char *buffer, uint64_t capacity);
KINEMIUM_API int64_t Kinemium_CopyScriptSource(Kinemium_Context *context, Kinemium_Handle instance, char *buffer, uint64_t capacity);
KINEMIUM_API uint64_t Kinemium_CopyAPIJSON(Kinemium_Context *context, char *buffer, uint64_t capacity);
KINEMIUM_API void Kinemium_VariantRelease(Kinemium_Context *context, Kinemium_Variant *value);
KINEMIUM_API bool Kinemium_VariantCopy(Kinemium_Context *context, const Kinemium_Variant *value, Kinemium_Variant *output);
KINEMIUM_API bool Kinemium_VariantGetGlobal(Kinemium_Context *context, const char *name, Kinemium_Variant *output);
KINEMIUM_API bool Kinemium_VariantGet(Kinemium_Context *context, const Kinemium_Variant *target, const Kinemium_Variant *key, Kinemium_Variant *output);
KINEMIUM_API bool Kinemium_VariantSet(Kinemium_Context *context, const Kinemium_Variant *target, const Kinemium_Variant *key, const Kinemium_Variant *value);
KINEMIUM_API bool Kinemium_VariantNewTable(Kinemium_Context *context, Kinemium_Variant *output);
KINEMIUM_API bool Kinemium_VariantLength(Kinemium_Context *context, const Kinemium_Variant *table, uint64_t *output);
KINEMIUM_API bool Kinemium_VariantNext(Kinemium_Context *context, const Kinemium_Variant *table, const Kinemium_Variant *key, Kinemium_Variant *next_key, Kinemium_Variant *value);
KINEMIUM_API bool Kinemium_VariantCall(Kinemium_Context *context, const Kinemium_Variant *function, const Kinemium_Variant *arguments, uint32_t argument_count, Kinemium_Variant *results, uint32_t result_capacity, uint32_t *result_count);
KINEMIUM_API bool Kinemium_VariantCallMethod(Kinemium_Context *context, const Kinemium_Variant *target, const char *method, const Kinemium_Variant *arguments, uint32_t argument_count, Kinemium_Variant *results, uint32_t result_capacity, uint32_t *result_count);
KINEMIUM_API bool Kinemium_VariantCallAsync(Kinemium_Context *context, const Kinemium_Variant *function, const Kinemium_Variant *arguments, uint32_t argument_count, Kinemium_VariantCompletion completion, void *user_data);
KINEMIUM_API bool Kinemium_VariantNewFunction(Kinemium_Context *context, Kinemium_VariantCallback callback, void *user_data, Kinemium_VariantReleaseCallback release, Kinemium_Variant *output);
KINEMIUM_API bool Kinemium_VariantCallReturn(Kinemium_Context *context, uint64_t call, const Kinemium_Variant *values, uint32_t count);
KINEMIUM_API bool Kinemium_VariantCallFail(Kinemium_Context *context, uint64_t call, const char *message);

#ifdef __cplusplus
}
#endif

#endif
