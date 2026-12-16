// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// tesseract_ocr_webos native plugin — webOS TV implementation.
// stamp=R14-phase3
//
// ─────────────────────────────────────────────────────────────────────────────
// All OCR runs via fork()+execve("/usr/bin/tesseract")+waitpid(). No TessBaseAPI.
// ─────────────────────────────────────────────────────────────────────────────
// Handler map:
//   extractText            → RunTesseractTxt(imagePath)
//   extractTextFromBytes   → TempFile + fwrite + RunTesseractTxt
//   extractWithConfidence  → RunTesseractTsv(imagePath)  [TSV, per-word conf]
//   batchExtract           → RunTesseractTxt per image
//   extractTextWithRegion  → Leptonica crop → TempFile → RunTesseractTxt
//
// Leptonica (liblept.so.5) is linked for region-crop only:
//   pixRead / pixClipRectangle / pixWrite(IFF_PNG) / pixDestroy / boxCreate / boxDestroy
//
// Log tag prefix: [TESS]  Checkpoints: [STEP1..9] [SUBP] [TSV] [CROP] [PROBE] [EXIT]

#include "include/tesseract_ocr_webos/tesseract_ocr_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <fcntl.h>
#include <glib.h>
#include <memory>
#include <mutex>
#include <sstream>
#include <stdexcept>
#include <string>
#include <sys/syscall.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#include <vector>

// Leptonica — region-crop only (pixRead / pixClipRectangle / pixWrite(IFF_PNG)).
// TessBaseAPI is NOT included or called.
#include "tess_include/leptonica/allheaders.h"

#include "log.h"

namespace {

// ── Logging helpers ───────────────────────────────────────────────────────────
static constexpr char TAG[] = "[TESS]";

static inline unsigned long tlog_tid() {
  return static_cast<unsigned long>(syscall(SYS_gettid));
}

__attribute__((format(printf, 1, 2)))
static std::string tlog_fmt(const char* fmt, ...) {
  char buf[1024];
  va_list ap;
  va_start(ap, fmt);
  vsnprintf(buf, sizeof(buf), fmt, ap);
  va_end(ap);
  return std::string(buf);
}

// ── Channel / method names ────────────────────────────────────────────────────
static constexpr char kChannelName[]          = "tesseract_ocr";
static constexpr char kExtractText[]          = "extractText";
static constexpr char kExtractBytes[]         = "extractTextFromBytes";
static constexpr char kExtractRegion[]        = "extractTextWithRegion";
static constexpr char kExtractConfidence[]    = "extractWithConfidence";
static constexpr char kBatchExtract[]         = "batchExtract";
static constexpr char kGetVersion[]           = "getVersion";
static constexpr char kGetPlatformVer[]       = "getPlatformVersion";
static constexpr char kForkTest[]             = "forkTest";
static constexpr char kGetVersionSubprocess[] = "getVersionSubprocess";

static constexpr char kDefaultTessData[] = "/usr/share/tessdata";
static constexpr char kTesseractBin[]    = "/usr/bin/tesseract";

// Version cache — populated on first getVersion call.
static std::string g_version_cache;
static std::mutex  g_version_mutex;

// ── EncodableMap helpers ──────────────────────────────────────────────────────
template <typename T>
bool GetValue(const flutter::EncodableMap* m, const char* key, T& out) {
  if (!m) return false;
  auto it = m->find(flutter::EncodableValue(key));
  if (it == m->end() || it->second.IsNull()) return false;
  if (auto* v = std::get_if<T>(&it->second)) { out = *v; return true; }
  return false;
}

template <typename T>
T RequireArg(const flutter::EncodableMap* m, const char* key) {
  T val{};
  if (!GetValue(m, key, val))
    throw std::invalid_argument(std::string("missing arg: ") + key);
  return val;
}

static std::string ValidatePath(const std::string& path, const char* name) {
  if (path.empty())
    throw std::invalid_argument(std::string(name) + " is empty");
  if (path.find('\0') != std::string::npos)
    throw std::invalid_argument(std::string(name) + " contains null byte");
  if (path.find("..") != std::string::npos)
    throw std::invalid_argument(std::string(name) + " contains path traversal");
  return path;
}

static std::string ExtractDatapath(const flutter::EncodableMap* args) {
  std::string dp;
  if (GetValue(args, "tessDataPath", dp) && !dp.empty()) return dp;
  if (GetValue(args, "tessData",     dp) && !dp.empty()) return dp;
  return kDefaultTessData;
}

static std::string ExtractLanguage(const flutter::EncodableMap* args) {
  std::string lang = "eng";
  GetValue(args, "language", lang);
  if (lang.empty()) lang = "eng";
  if (lang.size() > 64
      || lang.find('/') != std::string::npos
      || lang.find('.') != std::string::npos)
    throw std::invalid_argument("invalid language code");
  return lang;
}

static int ExtractPsm(const flutter::EncodableMap* args) {
  int psm = 3;  // PSM_AUTO
  GetValue(args, "pageSegMode", psm);
  if (psm < 0 || psm > 13) psm = 3;
  return psm;
}

// ── TempFile RAII ─────────────────────────────────────────────────────────────
// Owns a uniquely-named file in /tmp; unlinks on destruction.
class TempFile {
 public:
  explicit TempFile(const char* suffix) {
    static std::atomic<int> seq{0};
    path_ = std::string("/tmp/tess_ocr_")
          + std::to_string(static_cast<long>(getpid()))
          + "_"
          + std::to_string(seq.fetch_add(1, std::memory_order_relaxed))
          + suffix;
  }
  ~TempFile() { if (!path_.empty()) unlink(path_.c_str()); }
  TempFile(const TempFile&)            = delete;
  TempFile& operator=(const TempFile&) = delete;
  const std::string& path() const { return path_; }
 private:
  std::string path_;
};

// ── Core subprocess executor ──────────────────────────────────────────────────
// fork()+execve(argv[0])+pipe+waitpid. Captures stdout as a string.
// Throws std::runtime_error on fork/exec failure or non-zero exit.
// stderr is suppressed; exit=127 means the binary was absent or exec blocked.
static std::string RunSubprocess(const char* const argv[],
                                 const char* log_tag) {
  int pipefd[2];
  if (pipe(pipefd) < 0) {
    int e = errno;
    throw std::runtime_error(
        std::string(log_tag) + " pipe() failed: " + strerror(e)
        + " (errno=" + std::to_string(e) + ")");
  }

  pid_t pid = fork();

  if (pid < 0) {
    int e = errno;
    close(pipefd[0]); close(pipefd[1]);
    LogError(TAG) << tlog_fmt(
      "[SUBP][FORK_FAIL] %s fork() errno=%d (%s) tid=%lu",
      log_tag, e, strerror(e), tlog_tid());
    throw std::runtime_error(
        std::string(log_tag) + " fork() failed: " + strerror(e)
        + " (errno=" + std::to_string(e) + ")");
  }

  if (pid == 0) {
    close(pipefd[0]);
    dup2(pipefd[1], STDOUT_FILENO);
    close(pipefd[1]);
    int devnull = open("/dev/null", O_WRONLY);
    if (devnull >= 0) { dup2(devnull, STDERR_FILENO); close(devnull); }
    execve(argv[0], const_cast<char* const*>(argv), nullptr);
    const char* msg = strerror(errno);
    write(STDOUT_FILENO, msg, strlen(msg));
    _exit(127);
  }

  close(pipefd[1]);
  std::string output;
  {
    char buf[4096];
    ssize_t n;
    while ((n = read(pipefd[0], buf, sizeof(buf))) > 0)
      output.append(buf, static_cast<size_t>(n));
  }
  close(pipefd[0]);

  LogInfo(TAG) << tlog_fmt(
    "[SUBP][STDOUT_READ] pid=%d bytes=%zu preview=\"%.120s\" tid=%lu",
    pid, output.size(), output.c_str(), tlog_tid());

  int status = 0;
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}

  LogInfo(TAG) << tlog_fmt(
    "[SUBP][WAITPID_DONE] pid=%d WIFEXITED=%d WEXITSTATUS=%d"
    " WIFSIGNALED=%d WTERMSIG=%d tid=%lu",
    pid,
    WIFEXITED(status)   ? 1 : 0,
    WIFEXITED(status)   ? WEXITSTATUS(status) : -1,
    WIFSIGNALED(status) ? 1 : 0,
    WIFSIGNALED(status) ? WTERMSIG(status) : -1,
    tlog_tid());

  if (WIFSIGNALED(status))
    throw std::runtime_error(
        std::string(log_tag) + " killed by signal "
        + std::to_string(WTERMSIG(status)));

  if (WIFEXITED(status) && WEXITSTATUS(status) != 0)
    throw std::runtime_error(
        std::string(log_tag) + " exit=" + std::to_string(WEXITSTATUS(status))
        + ": " + output);

  return output;
}

// ── RunForkProbe ──────────────────────────────────────────────────────────────
// Runs tesseract --version via subprocess and returns a ForkProbeResult.
// Delegates the fork/pipe/exec/waitpid work to RunSubprocess.
struct ForkProbeResult {
  bool        ok;
  std::string detail;
  int         err_no;
};

static ForkProbeResult RunForkProbe() {
  const char* argv[] = { kTesseractBin, "--version", nullptr };

  LogInfo(TAG) << tlog_fmt(
    "[PROBE][FORK_ATTEMPT] about to fork() bin=%s tid=%lu",
    kTesseractBin, tlog_tid());

  std::string captured;
  try {
    captured = RunSubprocess(argv, "[PROBE]");
  } catch (const std::runtime_error& e) {
    const std::string msg(e.what());
    int err_no = 0;
    auto pos = msg.rfind("(errno=");
    if (pos != std::string::npos) {
      try { err_no = std::stoi(msg.substr(pos + 7)); } catch (...) {}
    }
    LogError(TAG) << tlog_fmt(
      "[PROBE][FORK_TEST_RESULT] ok=false detail=%s tid=%lu",
      msg.c_str(), tlog_tid());
    return { false, msg, err_no };
  }

  std::string version = captured;
  auto nl = version.find('\n');
  if (nl != std::string::npos) version = version.substr(0, nl);
  while (!version.empty() && (version.back() == '\r' || version.back() == ' '))
    version.pop_back();

  LogInfo(TAG) << tlog_fmt(
    "[PROBE][FORK_TEST_RESULT] ok=true version=\"%s\" tid=%lu",
    version.c_str(), tlog_tid());

  return { true, version, 0 };
}

// ── RunTesseractTxt ───────────────────────────────────────────────────────────
// fork+exec: tesseract <imagePath> stdout -l <lang> --oem 1 --psm <psm>
//                      --tessdata-dir <datapath>
// Returns plain-text OCR result. Confidence is not available in txt format.
// Throws std::runtime_error on failure.
static std::string RunTesseractTxt(
    const std::string& imagePath,
    const std::string& lang,
    const std::string& datapath,
    int psm) {

  std::string psm_str = std::to_string(psm);

  const char* argv[] = {
    kTesseractBin,
    imagePath.c_str(),
    "stdout",
    "-l",  lang.c_str(),
    "--oem", "1",
    "--psm", psm_str.c_str(),
    "--tessdata-dir", datapath.c_str(),
    nullptr
  };

  LogInfo(TAG) << tlog_fmt(
    "[SUBP][EXTRACT_START] fork path=%s lang=%s psm=%d datapath=%s tid=%lu",
    imagePath.c_str(), lang.c_str(), psm, datapath.c_str(), tlog_tid());

  std::string raw = RunSubprocess(argv, "[TXT]");

  // Strip trailing whitespace / form-feeds tesseract appends.
  while (!raw.empty()
         && (raw.back() == '\n' || raw.back() == '\r'
             || raw.back() == ' ' || raw.back() == '\f'))
    raw.pop_back();

  LogInfo(TAG) << tlog_fmt(
    "[SUBP][EXTRACT_RESULT] chars=%zu tid=%lu",
    raw.size(), tlog_tid());

  return raw;
}

// ── RunTesseractTsv ───────────────────────────────────────────────────────────
// fork+exec with the 'tsv' config flag; parses per-word confidence from stdout.
// TSV columns: level(0) page(1) block(2) par(3) line(4) word(5) left top
//              width height conf(10) text(11). Only level==5 rows are returned.
struct WordConf {
  std::string word;
  int conf;
};

static std::vector<WordConf> RunTesseractTsv(
    const std::string& imagePath,
    const std::string& lang,
    const std::string& datapath,
    int psm,
    int& mean_conf_out) {

  std::string psm_str = std::to_string(psm);

  const char* argv[] = {
    kTesseractBin,
    imagePath.c_str(),
    "stdout",
    "-l",  lang.c_str(),
    "--oem", "1",
    "--psm", psm_str.c_str(),
    "--tessdata-dir", datapath.c_str(),
    "tsv",
    nullptr
  };

  LogInfo(TAG) << tlog_fmt(
    "[TSV][START] fork path=%s lang=%s psm=%d tid=%lu",
    imagePath.c_str(), lang.c_str(), psm, tlog_tid());

  std::string raw = RunSubprocess(argv, "[TSV]");

  std::vector<WordConf> words;
  std::istringstream ss(raw);
  std::string line;
  bool header_skipped = false;
  long conf_sum = 0;
  int  conf_count = 0;

  while (std::getline(ss, line)) {
    if (!header_skipped) { header_skipped = true; continue; }
    if (line.empty()) continue;

    std::vector<std::string> cols;
    {
      std::istringstream ls(line);
      std::string col;
      while (std::getline(ls, col, '\t'))
        cols.push_back(std::move(col));
    }
    if (cols.size() < 12) continue;

    int level = -1;
    try { level = std::stoi(cols[0]); } catch (...) { continue; }
    if (level != 5) continue;

    int conf = -1;
    try { conf = std::stoi(cols[10]); } catch (...) { continue; }
    if (conf < 0) continue;

    const std::string& text = cols[11];
    if (text.empty()) continue;

    words.push_back({text, conf});
    conf_sum  += conf;
    conf_count++;
  }

  mean_conf_out = conf_count > 0
                ? static_cast<int>(conf_sum / conf_count)
                : -1;

  LogInfo(TAG) << tlog_fmt(
    "[TSV][RESULT] words=%zu mean_conf=%d tid=%lu",
    words.size(), mean_conf_out, tlog_tid());

  return words;
}

// ── GetVersionString ──────────────────────────────────────────────────────────
// Returns the Tesseract version (e.g. "5.4.1") via subprocess; cached.
static std::string GetVersionString() {
  std::lock_guard<std::mutex> lk(g_version_mutex);
  if (!g_version_cache.empty()) return g_version_cache;
  ForkProbeResult r = RunForkProbe();
  if (r.ok) {
    // Strip the leading "tesseract " prefix — return just the version number.
    std::string v = r.detail;
    const std::string prefix = "tesseract ";
    if (v.size() > prefix.size() && v.substr(0, prefix.size()) == prefix)
      v = v.substr(prefix.size());
    g_version_cache = v;
  }
  return g_version_cache.empty() ? std::string("unknown") : g_version_cache;
}

// ── Plugin class ──────────────────────────────────────────────────────────────
class TesseractOcrWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  TesseractOcrWebosPlugin() {
    LogInfo(TAG) << tlog_fmt(
      "[STEP2] Plugin ctor func=%s this=%p tid=%lu",
      __FUNCTION__, (void*)this, tlog_tid());
  }

  ~TesseractOcrWebosPlugin() override {
    LogInfo(TAG) << tlog_fmt(
      "[EXIT][CHK1] Plugin dtor enter func=%s this=%p tid=%lu",
      __FUNCTION__, (void*)this, tlog_tid());

    destroying_.store(true, std::memory_order_release);

    {
      std::unique_lock<std::mutex> lk(shutdown_mutex_);
      bool drained = shutdown_cv_.wait_for(lk, std::chrono::seconds(5),
          [this]{ return active_threads_.load(std::memory_order_acquire) == 0; });
      LogInfo(TAG) << tlog_fmt(
        "[EXIT][CHK2] thread drain done=%s active=%d func=%s this=%p tid=%lu",
        drained ? "yes" : "timeout(forced)",
        active_threads_.load(std::memory_order_acquire),
        __FUNCTION__, (void*)this, tlog_tid());
    }

    LogInfo(TAG) << tlog_fmt(
      "[EXIT][CHK3] before g_main_context_unref ctx=%p func=%s this=%p tid=%lu",
      (void*)g_main_context_, __FUNCTION__, (void*)this, tlog_tid());

    if (g_main_context_) {
      g_main_context_unref(g_main_context_);
      g_main_context_ = nullptr;
    }

    LogInfo(TAG) << tlog_fmt(
      "[EXIT][CHK4] Plugin dtor done func=%s this=%p tid=%lu",
      __FUNCTION__, (void*)this, tlog_tid());
  }

 private:
  GMainContext*           g_main_context_ = nullptr;
  std::atomic<bool>       destroying_{false};
  std::atomic<int>        active_threads_{0};
  std::mutex              shutdown_mutex_;
  std::condition_variable shutdown_cv_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  struct ThreadGuard {
    TesseractOcrWebosPlugin* p;
    explicit ThreadGuard(TesseractOcrWebosPlugin* pp) : p(pp) {
      p->active_threads_.fetch_add(1, std::memory_order_relaxed);
    }
    ~ThreadGuard() {
      if (p->active_threads_.fetch_sub(1, std::memory_order_acq_rel) == 1) {
        std::lock_guard<std::mutex> lk(p->shutdown_mutex_);
        p->shutdown_cv_.notify_all();
      }
    }
  };

  template <typename F>
  void PostToMainThread(F fn) {
    if (destroying_.load(std::memory_order_acquire)) {
      LogInfo(TAG) << tlog_fmt(
        "[ASYNC][POST_SKIP] destroying=true func=%s this=%p tid=%lu",
        __FUNCTION__, (void*)this, tlog_tid());
      return;
    }
    LogInfo(TAG) << tlog_fmt(
      "[ASYNC][POST_QUEUE] func=%s this=%p tid=%lu",
      __FUNCTION__, (void*)this, tlog_tid());

    struct Ctx { F f; };
    auto* ctx = new Ctx{std::move(fn)};
    GSource* src = g_idle_source_new();
    g_source_set_callback(src, [](gpointer data) -> gboolean {
      auto* c = static_cast<Ctx*>(data);
      LogInfo(TAG) << tlog_fmt(
        "[ASYNC][POST_EXEC] ctx=%p tid=%lu", (void*)c, tlog_tid());
      c->f();
      LogInfo(TAG) << tlog_fmt(
        "[ASYNC][OCR_CALLBACK_DONE] ctx=%p tid=%lu", (void*)c, tlog_tid());
      delete c;
      return G_SOURCE_REMOVE;
    }, ctx, nullptr);
    g_source_attach(src, g_main_context_);
    g_source_unref(src);
  }

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleForkTest(
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleGetVersionSubprocess(
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleExtractText(
      const flutter::EncodableMap* args,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleExtractBytes(
      const flutter::EncodableMap* args,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleExtractRegion(
      const flutter::EncodableMap* args,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleExtractConfidence(
      const flutter::EncodableMap* args,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleBatchExtract(
      const flutter::EncodableMap* args,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
};

// ── Registration ─────────────────────────────────────────────────────────────
void TesseractOcrWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {

  LogInfo(TAG) << tlog_fmt(
    "[STEP1] RegisterWithRegistrar entered"
    " func=%s tid=%lu built=%s %s stamp=R14-phase3",
    __FUNCTION__, tlog_tid(), __DATE__, __TIME__);

  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<TesseractOcrWebosPlugin>();

  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });

  plugin->g_main_context_ = g_main_context_ref_thread_default();

  LogInfo(TAG) << tlog_fmt(
    "[STEP1] g_main_context=%p func=%s this=%p tid=%lu",
    (void*)plugin->g_main_context_,
    __FUNCTION__, (void*)plugin.get(), tlog_tid());

  plugin->channel_ = std::move(channel);

  registrar->AddPlugin(std::move(plugin));

  LogInfo(TAG) << tlog_fmt(
    "[STEP1] RegisterWithRegistrar done channel=%s func=%s tid=%lu",
    kChannelName, __FUNCTION__, tlog_tid());
}

// ── Dispatch ──────────────────────────────────────────────────────────────────
void TesseractOcrWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  const std::string& method = call.method_name();
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] Method received method=%s func=%s this=%p tid=%lu",
    method.c_str(), __FUNCTION__, (void*)this, tlog_tid());

  try {
    if (method == kGetVersion) {
      std::string ver = GetVersionString();
      LogInfo(TAG) << tlog_fmt(
        "[STEP3] getVersion=%s func=%s tid=%lu",
        ver.c_str(), __FUNCTION__, tlog_tid());
      result->Success(flutter::EncodableValue(ver));
      return;
    }

    if (method == kGetPlatformVer) {
      struct utsname u{};
      uname(&u);
      std::string ver = std::string("webOS Linux ") + u.release
                      + " Tesseract " + GetVersionString();
      LogInfo(TAG) << tlog_fmt(
        "[STEP3] getPlatformVersion=%s func=%s tid=%lu",
        ver.c_str(), __FUNCTION__, tlog_tid());
      result->Success(flutter::EncodableValue(ver));
      return;
    }

    auto shared_result =
        std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(
            std::move(result));

    if (method == kForkTest)             { HandleForkTest(shared_result);             return; }
    if (method == kGetVersionSubprocess) { HandleGetVersionSubprocess(shared_result); return; }
    if (method == kExtractText)          { HandleExtractText(args,       shared_result); return; }
    if (method == kExtractBytes)         { HandleExtractBytes(args,      shared_result); return; }
    if (method == kExtractRegion)        { HandleExtractRegion(args,     shared_result); return; }
    if (method == kExtractConfidence)    { HandleExtractConfidence(args, shared_result); return; }
    if (method == kBatchExtract)         { HandleBatchExtract(args,      shared_result); return; }

    LogWarn(TAG) << tlog_fmt(
      "[ERROR] Not implemented: %s func=%s this=%p tid=%lu",
      method.c_str(), __FUNCTION__, (void*)this, tlog_tid());
    result->NotImplemented();

  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
  } catch (const std::exception& e) {
    result->Error("INTERNAL_ERROR", e.what());
  }
}

// ── forkTest ─────────────────────────────────────────────────────────────────
void TesseractOcrWebosPlugin::HandleForkTest(
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  LogInfo(TAG) << tlog_fmt(
    "[PROBE][FORK_TEST_START] forkTest received"
    " func=%s this=%p tid=%lu bin=%s",
    __FUNCTION__, (void*)this, tlog_tid(), kTesseractBin);

  std::thread([this, result]() mutable {
    ThreadGuard guard{this};
    LogInfo(TAG) << tlog_fmt(
      "[PROBE][FORK_TEST_THREAD] worker started func=%s this=%p tid=%lu",
      __FUNCTION__, (void*)this, tlog_tid());

    ForkProbeResult probe = RunForkProbe();

    flutter::EncodableMap res;
    res[flutter::EncodableValue("ok")]     = flutter::EncodableValue(probe.ok);
    res[flutter::EncodableValue("detail")] = flutter::EncodableValue(probe.detail);
    res[flutter::EncodableValue("errno")]  = flutter::EncodableValue(probe.err_no);

    LogInfo(TAG) << tlog_fmt(
      "[PROBE][FORK_TEST_DISPATCH] ok=%s detail=\"%s\" errno=%d"
      " func=%s this=%p tid=%lu",
      probe.ok ? "true" : "false", probe.detail.c_str(), probe.err_no,
      __FUNCTION__, (void*)this, tlog_tid());

    PostToMainThread([result, res]() {
      result->Success(flutter::EncodableValue(res));
    });
  }).detach();
}

// ── getVersionSubprocess ──────────────────────────────────────────────────────
void TesseractOcrWebosPlugin::HandleGetVersionSubprocess(
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  LogInfo(TAG) << tlog_fmt(
    "[PROBE][VERSION_SUB_START] getVersionSubprocess received"
    " func=%s this=%p tid=%lu",
    __FUNCTION__, (void*)this, tlog_tid());

  std::thread([this, result]() mutable {
    ThreadGuard guard{this};
    ForkProbeResult probe = RunForkProbe();

    if (probe.ok) {
      LogInfo(TAG) << tlog_fmt(
        "[PROBE][VERSION_SUB_RESULT] ok version=\"%s\" func=%s tid=%lu",
        probe.detail.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, ver = probe.detail]() {
        result->Success(flutter::EncodableValue(ver));
      });
    } else {
      LogError(TAG) << tlog_fmt(
        "[PROBE][VERSION_SUB_RESULT] FAILED detail=\"%s\" errno=%d"
        " func=%s tid=%lu",
        probe.detail.c_str(), probe.err_no, __FUNCTION__, tlog_tid());
      PostToMainThread([result, detail = probe.detail]() {
        result->Error("SUBPROCESS_FAILED", detail);
      });
    }
  }).detach();
}

// ── extractText — subprocess ──────────────────────────────────────────────────
// Fork+exec tesseract on the given image path; return plain text.
void TesseractOcrWebosPlugin::HandleExtractText(
    const flutter::EncodableMap* args,
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string imagePath, lang, datapath;
  int psm;
  try {
    imagePath = ValidatePath(RequireArg<std::string>(args, "imagePath"), "imagePath");
    datapath  = ExtractDatapath(args);
    lang      = ExtractLanguage(args);
    psm       = ExtractPsm(args);
  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
    return;
  }

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] extractText dispatching (subprocess)"
    " func=%s this=%p tid=%lu path=%s lang=%s psm=%d",
    __FUNCTION__, (void*)this, tlog_tid(),
    imagePath.c_str(), lang.c_str(), psm);

  std::thread([this, imagePath, lang, datapath, psm, result]() mutable {
    ThreadGuard guard{this};
    try {
      std::string text = RunTesseractTxt(imagePath, lang, datapath, psm);

      LogInfo(TAG) << tlog_fmt(
        "[STEP9] extractText done chars=%zu func=%s this=%p tid=%lu",
        text.size(), __FUNCTION__, (void*)this, tlog_tid());

      flutter::EncodableMap res;
      res[flutter::EncodableValue("text")]       = flutter::EncodableValue(text);
      res[flutter::EncodableValue("confidence")] = flutter::EncodableValue(-1);
      PostToMainThread([result, res]() {
        result->Success(flutter::EncodableValue(res));
      });
    } catch (const std::exception& e) {
      std::string msg(e.what());
      LogError(TAG) << tlog_fmt(
        "[SUBP][EXTRACT_FAIL] %s func=%s this=%p tid=%lu",
        msg.c_str(), __FUNCTION__, (void*)this, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("SUBPROCESS_FAILED", msg);
      });
    }
  }).detach();
}

// ── extractTextFromBytes — subprocess ─────────────────────────────────────────
// Write bytes to a temp file, run subprocess OCR, unlink on exit.
void TesseractOcrWebosPlugin::HandleExtractBytes(
    const flutter::EncodableMap* args,
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::vector<uint8_t> imageBytes;
  std::string lang, datapath;
  int psm;
  try {
    imageBytes = RequireArg<std::vector<uint8_t>>(args, "imageBytes");
    if (imageBytes.empty()) throw std::invalid_argument("imageBytes is empty");
    datapath = ExtractDatapath(args);
    lang     = ExtractLanguage(args);
    psm      = ExtractPsm(args);
  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
    return;
  }

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] extractTextFromBytes dispatching (subprocess) bytes=%zu"
    " func=%s this=%p tid=%lu",
    imageBytes.size(), __FUNCTION__, (void*)this, tlog_tid());

  std::thread([this, imageBytes, lang, datapath, psm, result]() mutable {
    ThreadGuard guard{this};

    TempFile tmp(".png");

    LogInfo(TAG) << tlog_fmt(
      "[SUBP][BYTES_WRITE] writing %zu bytes to %s func=%s tid=%lu",
      imageBytes.size(), tmp.path().c_str(), __FUNCTION__, tlog_tid());

    FILE* f = fopen(tmp.path().c_str(), "wb");
    if (!f) {
      std::string msg = "fopen temp failed: " + std::string(strerror(errno));
      LogError(TAG) << tlog_fmt("[ERROR] %s func=%s tid=%lu",
                                msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("TEMP_FILE_FAILED", msg);
      });
      return;
    }
    size_t written = fwrite(imageBytes.data(), 1, imageBytes.size(), f);
    fclose(f);
    if (written != imageBytes.size()) {
      std::string msg = "fwrite wrote " + std::to_string(written)
                      + "/" + std::to_string(imageBytes.size()) + " bytes"
                      + " (disk full or I/O error)";
      LogError(TAG) << tlog_fmt("[ERROR] %s func=%s tid=%lu",
                                msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("TEMP_FILE_FAILED", msg);
      });
      return;
    }

    try {
      std::string text = RunTesseractTxt(tmp.path(), lang, datapath, psm);

      LogInfo(TAG) << tlog_fmt(
        "[STEP9] extractTextFromBytes done chars=%zu"
        " func=%s this=%p tid=%lu",
        text.size(), __FUNCTION__, (void*)this, tlog_tid());

      flutter::EncodableMap res;
      res[flutter::EncodableValue("text")]       = flutter::EncodableValue(text);
      res[flutter::EncodableValue("confidence")] = flutter::EncodableValue(-1);
      PostToMainThread([result, res]() {
        result->Success(flutter::EncodableValue(res));
      });
    } catch (const std::exception& e) {
      std::string msg(e.what());
      LogError(TAG) << tlog_fmt(
        "[SUBP][EXTRACT_FAIL] extractTextFromBytes %s func=%s tid=%lu",
        msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("SUBPROCESS_FAILED", msg);
      });
    }
  }).detach();
}

// ── extractWithConfidence — subprocess TSV ────────────────────────────────────
// Returns per-word confidence scores via TSV output (column 10).
void TesseractOcrWebosPlugin::HandleExtractConfidence(
    const flutter::EncodableMap* args,
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string imagePath, lang, datapath;
  int psm;
  try {
    imagePath = ValidatePath(RequireArg<std::string>(args, "imagePath"), "imagePath");
    datapath  = ExtractDatapath(args);
    lang      = ExtractLanguage(args);
    psm       = ExtractPsm(args);
  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
    return;
  }

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] extractWithConfidence dispatching (subprocess TSV)"
    " func=%s this=%p tid=%lu path=%s",
    __FUNCTION__, (void*)this, tlog_tid(), imagePath.c_str());

  std::thread([this, imagePath, lang, datapath, psm, result]() mutable {
    ThreadGuard guard{this};

    try {
      int mean_conf = -1;
      auto words = RunTesseractTsv(imagePath, lang, datapath, psm, mean_conf);

      LogInfo(TAG) << tlog_fmt(
        "[STEP9] extractWithConfidence done words=%zu mean_conf=%d"
        " func=%s this=%p tid=%lu",
        words.size(), mean_conf, __FUNCTION__, (void*)this, tlog_tid());

      flutter::EncodableList wordList;
      for (auto& w : words) {
        flutter::EncodableMap entry;
        entry[flutter::EncodableValue("word")]       = flutter::EncodableValue(w.word);
        entry[flutter::EncodableValue("confidence")] = flutter::EncodableValue(w.conf);
        wordList.push_back(flutter::EncodableValue(entry));
      }
      flutter::EncodableMap res;
      res[flutter::EncodableValue("words")] = flutter::EncodableValue(wordList);
      PostToMainThread([result, res]() {
        result->Success(flutter::EncodableValue(res));
      });
    } catch (const std::exception& e) {
      std::string msg(e.what());
      LogError(TAG) << tlog_fmt(
        "[TSV][FAIL] extractWithConfidence %s func=%s tid=%lu",
        msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("SUBPROCESS_FAILED", msg);
      });
    }
  }).detach();
}

// ── batchExtract — subprocess ─────────────────────────────────────────────────
// Runs OCR sequentially per image; per-image failures go into result entries.
void TesseractOcrWebosPlugin::HandleBatchExtract(
    const flutter::EncodableMap* args,
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::vector<std::string> imagePaths;
  std::string lang, datapath;
  int psm;
  try {
    auto rawPaths = RequireArg<flutter::EncodableList>(args, "imagePaths");
    for (auto& v : rawPaths) {
      auto* s = std::get_if<std::string>(&v);
      if (!s) throw std::invalid_argument("imagePaths must be strings");
      imagePaths.push_back(ValidatePath(*s, "imagePath"));
    }
    if (imagePaths.empty()) throw std::invalid_argument("imagePaths is empty");
    datapath = ExtractDatapath(args);
    lang     = ExtractLanguage(args);
    psm      = ExtractPsm(args);
  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
    return;
  }

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] batchExtract dispatching (subprocess) images=%zu"
    " func=%s this=%p tid=%lu",
    imagePaths.size(), __FUNCTION__, (void*)this, tlog_tid());

  std::thread([this, imagePaths, lang, datapath, psm, result]() mutable {
    ThreadGuard guard{this};

    flutter::EncodableList resultList;
    for (const auto& path : imagePaths) {
      flutter::EncodableMap entry;
      entry[flutter::EncodableValue("imagePath")] = flutter::EncodableValue(path);

      LogInfo(TAG) << tlog_fmt(
        "[SUBP][BATCH_IMG] fork path=%s func=%s tid=%lu",
        path.c_str(), __FUNCTION__, tlog_tid());

      try {
        std::string text = RunTesseractTxt(path, lang, datapath, psm);
        entry[flutter::EncodableValue("text")]       = flutter::EncodableValue(text);
        entry[flutter::EncodableValue("confidence")] = flutter::EncodableValue(-1);
      } catch (const std::exception& e) {
        LogError(TAG) << tlog_fmt(
          "[SUBP][BATCH_FAIL] path=%s err=%s func=%s tid=%lu",
          path.c_str(), e.what(), __FUNCTION__, tlog_tid());
        entry[flutter::EncodableValue("text")]       = flutter::EncodableValue(std::string(""));
        entry[flutter::EncodableValue("confidence")] = flutter::EncodableValue(-1);
        entry[flutter::EncodableValue("error")]      = flutter::EncodableValue(std::string(e.what()));
      }
      resultList.push_back(flutter::EncodableValue(entry));
    }

    LogInfo(TAG) << tlog_fmt(
      "[STEP9] batchExtract done count=%zu func=%s this=%p tid=%lu",
      resultList.size(), __FUNCTION__, (void*)this, tlog_tid());

    flutter::EncodableMap res;
    res[flutter::EncodableValue("results")] = flutter::EncodableValue(resultList);
    PostToMainThread([result, res]() {
      result->Success(flutter::EncodableValue(res));
    });
  }).detach();
}

// ── extractTextWithRegion — Leptonica crop + subprocess ───────────────────────
// Crop image to region via Leptonica, write to TempFile.
// Subprocess OCR runs on cropped PNG; temp file unlinked on exit.
void TesseractOcrWebosPlugin::HandleExtractRegion(
    const flutter::EncodableMap* args,
    std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {

  std::string imagePath, lang, datapath;
  int psm, rx = 0, ry = 0, rw = 0, rh = 0;
  try {
    imagePath = ValidatePath(RequireArg<std::string>(args, "imagePath"), "imagePath");
    datapath  = ExtractDatapath(args);
    lang      = ExtractLanguage(args);
    psm       = ExtractPsm(args);
    rx = RequireArg<int>(args, "regionX");
    ry = RequireArg<int>(args, "regionY");
    rw = RequireArg<int>(args, "regionWidth");
    rh = RequireArg<int>(args, "regionHeight");
  } catch (const std::invalid_argument& e) {
    result->Error("INVALID_ARGUMENT", e.what());
    return;
  }

  LogInfo(TAG) << tlog_fmt(
    "[STEP3] extractTextWithRegion dispatching (Leptonica crop + subprocess)"
    " func=%s this=%p tid=%lu path=%s region=%d,%d %dx%d",
    __FUNCTION__, (void*)this, tlog_tid(),
    imagePath.c_str(), rx, ry, rw, rh);

  std::thread([this, imagePath, lang, datapath, psm,
               rx, ry, rw, rh, result]() mutable {
    ThreadGuard guard{this};

    // Leptonica crop: pure image I/O, no OCR.
    LogInfo(TAG) << tlog_fmt(
      "[CROP][READ] pixRead path=%s func=%s tid=%lu",
      imagePath.c_str(), __FUNCTION__, tlog_tid());

    PIX* pix = pixRead(imagePath.c_str());
    if (!pix) {
      std::string msg = "pixRead failed: " + imagePath;
      LogError(TAG) << tlog_fmt("[ERROR] %s func=%s tid=%lu",
                                msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("IMAGE_LOAD_FAILED", msg);
      });
      return;
    }

    TempFile tmp(".png");

    PIX* clipped = nullptr;
    BOX* box = boxCreate(rx, ry, rw, rh);
    if (box) {
      clipped = pixClipRectangle(pix, box, nullptr);
      boxDestroy(&box);
    }
    PIX* target = clipped ? clipped : pix;

    LogInfo(TAG) << tlog_fmt(
      "[CROP][WRITE] pixWrite(IFF_PNG) to %s region=%d,%d %dx%d clipped=%s"
      " func=%s tid=%lu",
      tmp.path().c_str(), rx, ry, rw, rh,
      clipped ? "yes" : "no(full)",
      __FUNCTION__, tlog_tid());

    int rc = pixWrite(tmp.path().c_str(), target, IFF_PNG);
    if (clipped) pixDestroy(&clipped);
    pixDestroy(&pix);

    if (rc != 0) {
      std::string msg = "pixWrite(IFF_PNG) failed for region crop";
      LogError(TAG) << tlog_fmt("[ERROR] %s func=%s tid=%lu",
                                msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("TEMP_FILE_FAILED", msg);
      });
      return;
    }

    try {
      std::string text = RunTesseractTxt(tmp.path(), lang, datapath, psm);

      LogInfo(TAG) << tlog_fmt(
        "[STEP9] extractTextWithRegion done chars=%zu"
        " func=%s this=%p tid=%lu",
        text.size(), __FUNCTION__, (void*)this, tlog_tid());

      flutter::EncodableMap res;
      res[flutter::EncodableValue("text")]       = flutter::EncodableValue(text);
      res[flutter::EncodableValue("confidence")] = flutter::EncodableValue(-1);
      PostToMainThread([result, res]() {
        result->Success(flutter::EncodableValue(res));
      });
    } catch (const std::exception& e) {
      std::string msg(e.what());
      LogError(TAG) << tlog_fmt(
        "[SUBP][EXTRACT_FAIL] extractTextWithRegion %s func=%s tid=%lu",
        msg.c_str(), __FUNCTION__, tlog_tid());
      PostToMainThread([result, msg]() {
        result->Error("SUBPROCESS_FAILED", msg);
      });
    }
  }).detach();
}

}  // namespace

// ── C-linkage entry point ─────────────────────────────────────────────────────
void TesseractOcrWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  TesseractOcrWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
