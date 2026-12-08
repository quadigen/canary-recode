#include "kine_crashpad.h"

#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "base/files/file_path.h"
#include "client/crash_report_database.h"
#include "client/crashpad_client.h"
#include "client/crashpad_info.h"
#include "client/settings.h"
#include "client/simple_string_dictionary.h"
#include "handler/handler_main.h"

#if defined(_WIN32)
#include "base/strings/utf_string_conversions.h"
#endif

#if defined(__ANDROID__)
#include <dlfcn.h>
#include <stdlib.h>

                                                         
                                                                               
                                                                       
                                                
extern "C" __attribute__((visibility("default"))) int CrashpadHandlerMain(
    int argc,
    char* argv[]) {
  return crashpad::HandlerMain(argc, argv, nullptr);
}
#endif

namespace {

std::mutex g_mutex;
crashpad::CrashpadClient* g_client = nullptr;
std::unique_ptr<crashpad::CrashReportDatabase> g_database;



crashpad::SimpleStringDictionary* RuntimeAnnotations() {
  static crashpad::SimpleStringDictionary* dictionary = [] {
    auto* created = new crashpad::SimpleStringDictionary();
    crashpad::CrashpadInfo::GetCrashpadInfo()->set_simple_annotations(created);
    return created;
  }();
  return dictionary;
}

base::FilePath ToFilePath(const char* utf8) {
#if defined(_WIN32)
  return base::FilePath(base::UTF8ToWide(utf8 ? utf8 : ""));
#else
  return base::FilePath(utf8 ? utf8 : "");
#endif
}

}

extern "C" bool kine_crashpad_start(const char* handler_path,
                                    const char* database_dir,
                                    const char* upload_url,
                                    const char* const* annotation_keys,
                                    const char* const* annotation_values,
                                    int annotation_count) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (g_client) {
    return true;
  }
  if (!handler_path || !*handler_path || !database_dir || !*database_dir) {
    return false;
  }

  const base::FilePath handler = ToFilePath(handler_path);
  const base::FilePath database = ToFilePath(database_dir);




  g_database = crashpad::CrashReportDatabase::Initialize(database);
  if (g_database) {
    if (crashpad::Settings* settings = g_database->GetSettings()) {
      settings->SetUploadsEnabled(true);
    }
  }

  std::map<std::string, std::string> annotations;
  for (int i = 0; i < annotation_count; ++i) {
    if (annotation_keys[i] && annotation_values[i] && *annotation_keys[i]) {
      annotations[annotation_keys[i]] = annotation_values[i];
    }
  }




#if defined(__ANDROID__)
                                                                         
                                                                           
                                                                            
                                             
  Dl_info self{};
  if (!dladdr(reinterpret_cast<void*>(&CrashpadHandlerMain), &self) ||
      !self.dli_fname) {
    return false;
  }
  const std::string library = self.dli_fname;
  const std::string library_dir = library.substr(0, library.rfind('/'));
  const base::FilePath linker(sizeof(void*) == 8 ? "/system/bin/linker64"
                                                 : "/system/bin/linker");
  std::vector<std::string> arguments{
      library_dir + "/libcrashpad_handler_trampoline.so", library,
      "--no-rate-limit"};
                                                                            
                                                                             
                                                          
  const char* previous_path = getenv("LD_LIBRARY_PATH");
  const std::string saved_path = previous_path ? previous_path : "";
  setenv("LD_LIBRARY_PATH", library_dir.c_str(), 1);
                                                                             
                                                     
  const bool wait_for_upload = true;
#else
  const base::FilePath linker = handler;
  std::vector<std::string> arguments{"--watchdog", "--no-rate-limit"};
  const bool wait_for_upload = false;
#endif

  auto client = std::make_unique<crashpad::CrashpadClient>();
  const bool started = client->StartHandler(linker,
                                            database,
                                            database,
                                            upload_url ? upload_url : "",
                                            "",
                                            annotations,
                                            arguments,
                                            true,
                                            false,
                                            {},
                                            base::FilePath(),
                                            wait_for_upload);
#if defined(__ANDROID__)
  if (previous_path) {
    setenv("LD_LIBRARY_PATH", saved_path.c_str(), 1);
  } else {
    unsetenv("LD_LIBRARY_PATH");
  }
#endif
  if (!started) {
    return false;
  }
  g_client = client.release();
  return true;
}

extern "C" void kine_crashpad_set_annotation(const char* key,
                                             const char* value) {
  if (!key || !*key) {
    return;
  }
  std::lock_guard<std::mutex> lock(g_mutex);
  if (!value || !*value) {
    RuntimeAnnotations()->RemoveKey(key);
  } else {
    RuntimeAnnotations()->SetKeyValue(key, value);
  }
}

extern "C" bool kine_crashpad_is_started(void) {
  std::lock_guard<std::mutex> lock(g_mutex);
  return g_client != nullptr;
}

extern "C" int kine_crashpad_handler_main(int argc, char** argv) {
  return crashpad::HandlerMain(argc, argv, nullptr);
}
