#include "kine_crashpad.h"

#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <deque>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include "base/files/file_path.h"
#include "client/crash_report_database.h"
#include "client/crashpad_client.h"
#include "client/crashpad_info.h"
#include "client/settings.h"
#include "client/simple_string_dictionary.h"
#include "handler/handler_main.h"

#if defined(_WIN32)
#include <fcntl.h>
#include <io.h>
#include <windows.h>

#include "base/strings/utf_string_conversions.h"
#else
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>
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

constexpr size_t kLogLimit = 2 * 1024 * 1024;
constexpr size_t kLogKeep = 512 * 1024;

#if defined(_WIN32)
using NativeHandle = HANDLE;
const NativeHandle kNoHandle = nullptr;

bool WriteAll(NativeHandle handle, const char* data, size_t size) {
  while (size > 0) {
    DWORD written = 0;
    if (!WriteFile(handle, data, static_cast<DWORD>(size), &written, nullptr) ||
        written == 0) {
      return false;
    }
    data += written;
    size -= written;
  }
  return true;
}

size_t ReadSome(NativeHandle handle, char* data, size_t size) {
  DWORD read = 0;
  if (!ReadFile(handle, data, static_cast<DWORD>(size), &read, nullptr)) {
    return 0;
  }
  return read;
}

NativeHandle OpenLog(const char* path) {
  HANDLE file = CreateFileW(base::UTF8ToWide(path).c_str(), GENERIC_WRITE,
                            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                            nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  return file == INVALID_HANDLE_VALUE ? kNoHandle : file;
}

void CloseHandleValue(NativeHandle handle) {
  CloseHandle(handle);
}
#else
using NativeHandle = int;
const NativeHandle kNoHandle = -1;

bool WriteAll(NativeHandle handle, const char* data, size_t size) {
  while (size > 0) {
    const ssize_t written = write(handle, data, size);
    if (written <= 0) {
      return false;
    }
    data += written;
    size -= static_cast<size_t>(written);
  }
  return true;
}

size_t ReadSome(NativeHandle handle, char* data, size_t size) {
  const ssize_t read_size = read(handle, data, size);
  return read_size > 0 ? static_cast<size_t>(read_size) : 0;
}

NativeHandle OpenLog(const char* path) {
  return open(path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
}

void CloseHandleValue(NativeHandle handle) {
  close(handle);
}
#endif

bool EqualFold(char a, char b) {
  return std::tolower(static_cast<unsigned char>(a)) ==
         std::tolower(static_cast<unsigned char>(b));
}

size_t FindFold(const std::string& text, const std::string& needle, size_t from) {
  if (needle.empty() || text.size() < needle.size()) {
    return std::string::npos;
  }
  for (size_t i = from; i + needle.size() <= text.size(); ++i) {
    size_t j = 0;
    while (j < needle.size() && EqualFold(text[i + j], needle[j])) {
      ++j;
    }
    if (j == needle.size()) {
      return i;
    }
  }
  return std::string::npos;
}

void ReplaceFold(std::string& text, const std::string& needle, const std::string& replacement) {
  size_t at = FindFold(text, needle, 0);
  while (at != std::string::npos) {
    text.replace(at, needle.size(), replacement);
    at = FindFold(text, needle, at + replacement.size());
  }
}

class LogTee {
 public:
  LogTee(NativeHandle read_end, NativeHandle original, std::string path, std::string home)
      : read_end_(read_end), original_(original), path_(std::move(path)) {
    while (home.size() > 1 && (home.back() == '/' || home.back() == '\\')) {
      home.pop_back();
    }
    if (home.size() > 1) {
      homes_.push_back(home);
      std::string flipped = home;
      for (char& c : flipped) {
        if (c == '\\') {
          c = '/';
        } else if (c == '/') {
          c = '\\';
        }
      }
      if (flipped != home) {
        homes_.push_back(flipped);
      }
    }
    file_ = OpenLog(path_.c_str());
  }

  bool ok() const { return file_ != kNoHandle; }

  void Run() {
    char buffer[4096];
    for (;;) {
      const size_t size = ReadSome(read_end_, buffer, sizeof(buffer));
      if (size == 0) {
        break;
      }
      if (original_ != kNoHandle && !WriteAll(original_, buffer, size)) {
        original_ = kNoHandle;
      }
      pending_.append(buffer, size);
      size_t newline = pending_.find('\n');
      while (newline != std::string::npos) {
        Line(pending_.substr(0, newline + 1));
        pending_.erase(0, newline + 1);
        newline = pending_.find('\n');
      }
      if (pending_.size() > 64 * 1024) {
        pending_.push_back('\n');
        Line(pending_);
        pending_.clear();
      }
    }
  }

 private:
  void Line(std::string line) {
    if (FindFold(line, "[kine", 0) == std::string::npos) {
      return;
    }
    for (const std::string& home : homes_) {
      ReplaceFold(line, home, "~");
    }
    recent_.push_back(line);
    recent_bytes_ += line.size();
    while (recent_bytes_ > kLogKeep && !recent_.empty()) {
      recent_bytes_ -= recent_.front().size();
      recent_.pop_front();
    }
    if (written_ + line.size() > kLogLimit) {
      Rewrite();
      return;
    }
    if (WriteAll(file_, line.data(), line.size())) {
      written_ += line.size();
    }
  }

  void Rewrite() {
    CloseHandleValue(file_);
    file_ = OpenLog(path_.c_str());
    written_ = 0;
    if (file_ == kNoHandle) {
      return;
    }
    static const char kHeader[] = "[Kine] log trimmed to the most recent lines\n";
    WriteAll(file_, kHeader, sizeof(kHeader) - 1);
    written_ += sizeof(kHeader) - 1;
    for (const std::string& kept : recent_) {
      if (WriteAll(file_, kept.data(), kept.size())) {
        written_ += kept.size();
      }
    }
  }

  NativeHandle read_end_;
  NativeHandle original_;
  NativeHandle file_ = kNoHandle;
  std::string path_;
  std::vector<std::string> homes_;
  std::string pending_;
  std::deque<std::string> recent_;
  size_t recent_bytes_ = 0;
  size_t written_ = 0;
};

bool g_log_started = false;

}

extern "C" bool kine_crashpad_start(const char* handler_path,
                                    const char* database_dir,
                                    const char* upload_url,
                                    const char* const* annotation_keys,
                                    const char* const* annotation_values,
                                    int annotation_count,
                                    const char* const* attachment_paths,
                                    int attachment_count,
                                    const char* screenshot_path) {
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

  std::vector<base::FilePath> attachments;
  for (int i = 0; i < attachment_count; ++i) {
    if (attachment_paths && attachment_paths[i] && *attachment_paths[i]) {
      attachments.push_back(ToFilePath(attachment_paths[i]));
    }
  }
  const base::FilePath screenshot =
      screenshot_path && *screenshot_path ? ToFilePath(screenshot_path) : base::FilePath();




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
                                            attachments,
                                            screenshot,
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

extern "C" bool kine_crashpad_capture_log(const char* log_path, const char* home) {
  std::lock_guard<std::mutex> lock(g_mutex);
  if (g_log_started) {
    return true;
  }
  if (!log_path || !*log_path) {
    return false;
  }
  std::fflush(stderr);
#if defined(_WIN32)
  SECURITY_ATTRIBUTES attributes{sizeof(attributes), nullptr, FALSE};
  HANDLE read_end = nullptr;
  HANDLE write_end = nullptr;
  if (!CreatePipe(&read_end, &write_end, &attributes, 64 * 1024)) {
    return false;
  }
  // Keep a private duplicate of the console handle: _dup2 below closes the
  // handle that backs fd 2, which is the same one GetStdHandle returns, so
  // echoing to it would fail and the console would lose all stderr output.
  HANDLE original = nullptr;
  const HANDLE current = GetStdHandle(STD_ERROR_HANDLE);
  if (current != nullptr && current != INVALID_HANDLE_VALUE &&
      !DuplicateHandle(GetCurrentProcess(), current, GetCurrentProcess(), &original, 0, FALSE,
                       DUPLICATE_SAME_ACCESS)) {
    original = nullptr;
  }
  auto* tee = new LogTee(read_end, original, log_path, home ? home : "");
  if (!tee->ok()) {
    delete tee;
    CloseHandle(read_end);
    CloseHandle(write_end);
    if (original) {
      CloseHandle(original);
    }
    return false;
  }
  if (_fileno(stderr) < 0) {
    FILE* reopened = nullptr;
    freopen_s(&reopened, "NUL", "w", stderr);
  }
  const int descriptor = _open_osfhandle(reinterpret_cast<intptr_t>(write_end), _O_BINARY | _O_WRONLY);
  if (descriptor < 0 || _fileno(stderr) < 0 || _dup2(descriptor, _fileno(stderr)) != 0) {
    if (descriptor >= 0) {
      _close(descriptor);
    } else {
      CloseHandle(write_end);
    }
    delete tee;
    CloseHandle(read_end);
    if (original) {
      CloseHandle(original);
    }
    return false;
  }
  SetStdHandle(STD_ERROR_HANDLE, reinterpret_cast<HANDLE>(_get_osfhandle(_fileno(stderr))));
  _close(descriptor);
#else
  signal(SIGPIPE, SIG_IGN);
  int pipe_ends[2];
  if (pipe(pipe_ends) != 0) {
    return false;
  }
  fcntl(pipe_ends[0], F_SETFD, FD_CLOEXEC);
  const int original = fcntl(STDERR_FILENO, F_DUPFD_CLOEXEC, 3);
  auto* tee = new LogTee(pipe_ends[0], original, log_path, home ? home : "");
  if (!tee->ok() || dup2(pipe_ends[1], STDERR_FILENO) < 0) {
    delete tee;
    close(pipe_ends[0]);
    close(pipe_ends[1]);
    if (original >= 0) {
      close(original);
    }
    return false;
  }
  close(pipe_ends[1]);
#endif
  std::setvbuf(stderr, nullptr, _IONBF, 0);
  std::thread([tee] { tee->Run(); }).detach();
  g_log_started = true;
  return true;
}

extern "C" bool kine_crashpad_is_started(void) {
  std::lock_guard<std::mutex> lock(g_mutex);
  return g_client != nullptr;
}

extern "C" int kine_crashpad_handler_main(int argc, char** argv) {
  return crashpad::HandlerMain(argc, argv, nullptr);
}
