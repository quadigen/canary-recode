#ifndef KINE_CRASHPAD_H
#define KINE_CRASHPAD_H







#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif








bool kine_crashpad_start(const char* handler_path,
                         const char* database_dir,
                         const char* upload_url,
                         const char* const* annotation_keys,
                         const char* const* annotation_values,
                         int annotation_count,
                         const char* const* attachment_paths,
                         int attachment_count,
                         const char* screenshot_path);
bool kine_crashpad_capture_log(const char* log_path, const char* home);





void kine_crashpad_set_annotation(const char* key, const char* value);


bool kine_crashpad_is_started(void);



int kine_crashpad_handler_main(int argc, char** argv);

#ifdef __cplusplus
}
#endif

#endif
