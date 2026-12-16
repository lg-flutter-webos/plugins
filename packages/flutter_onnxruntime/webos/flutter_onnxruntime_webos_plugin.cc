// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webOS platform plugin for flutter_onnxruntime.
//
// Registration is minimal: create MethodChannel, set handler, add plugin.
// ORT initialises lazily on the first MethodChannel call (EnsureOrtReady).
//
// ORT_API_MANUAL_INIT prevents the onnxruntime_cxx_api.h global static
// initialiser from running at dlopen() time, which would crash before
// RegisterWithRegistrar() executes if the TV ORT ABI differs.
//
// The ORT link stub (libonnxruntime_1_20.so.1) is bundled in the app lib/ dir
// so BIND_NOW can resolve it from $ORIGIN instead of needing /usr/lib in
// LD_LIBRARY_PATH (which the webOS embedder does not set).
//
// Logging via PmLog — enable: PmLogCtl set flutter_onnxruntime_webos debug

#include "include/flutter_onnxruntime_webos/flutter_onnxruntime_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>
#include <flutter_webos.h>

#include <sys/utsname.h>
#include <atomic>
#include <cstdio>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

#include "log.h"
#include "src/session_manager.h"
#include "src/tensor_manager.h"

// ── Log tags ──────────────────────────────────────────────────────────────────

#ifdef TAG
#undef TAG
#endif
#define TAG          "OrtPlugin"
#define TAG_INIT     "OrtInit"
#define TAG_SESSION  "OrtSession"
#define TAG_INFER    "OrtInfer"
#define TAG_TENSOR   "OrtTensor"
#define TAG_PROVIDER "OrtProvider"

// Log build version at load time — confirms which binary is running on TV.
__attribute__((constructor))
static void OrtPluginSoLoaded() {
  LogInfo(TAG) << "Plugin loaded";
}

// ── Channel / method name constants ──────────────────────────────────────────

static constexpr char kChannelName[]        = "flutter_onnxruntime";
static constexpr char kGetPlatformVersion[] = "getPlatformVersion";
static constexpr char kCreateSession[]      = "createSession";
static constexpr char kGetProviders[]       = "getAvailableProviders";
static constexpr char kRunInference[]       = "runInference";
static constexpr char kCloseSession[]       = "closeSession";
static constexpr char kGetMetadata[]        = "getMetadata";
static constexpr char kGetInputInfo[]       = "getInputInfo";
static constexpr char kGetOutputInfo[]      = "getOutputInfo";
static constexpr char kCreateOrtValue[]     = "createOrtValue";
static constexpr char kConvertOrtValue[]    = "convertOrtValue";
static constexpr char kGetOrtValueData[]    = "getOrtValueData";
static constexpr char kReleaseOrtValue[]    = "releaseOrtValue";

// ── Provider name mapping ─────────────────────────────────────────────────────

static const std::unordered_map<std::string, std::string> kProviderNameMap = {
    {"CPUExecutionProvider",      "CPU"},
    {"CUDAExecutionProvider",     "CUDA"},
    {"TensorrtExecutionProvider", "TENSOR_RT"},
    {"CoreMLExecutionProvider",   "CORE_ML"},
    {"NnapiExecutionProvider",    "NNAPI"},
    {"QnnExecutionProvider",      "QNN"},
    {"ArmNNExecutionProvider",    "ARM_NN"},
    {"ACLExecutionProvider",      "ACL"},
    {"XnnpackExecutionProvider",  "XNNPACK"},
    {"OpenVINOExecutionProvider", "OPEN_VINO"},
    {"DnnlExecutionProvider",     "DNNL"},
};

static std::string MapProviderName(const std::string& name) {
  auto it = kProviderNameMap.find(name);
  return (it != kProviderNameMap.end()) ? it->second : name;
}

// ── EncodableMap lookup helpers ───────────────────────────────────────────────

static const std::string* GetString(const flutter::EncodableMap& m,
                                    const std::string& key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return nullptr;
  return std::get_if<std::string>(&it->second);
}

static const flutter::EncodableMap* GetMap(const flutter::EncodableMap& m,
                                           const std::string& key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return nullptr;
  return std::get_if<flutter::EncodableMap>(&it->second);
}

static const flutter::EncodableList* GetList(const flutter::EncodableMap& m,
                                             const std::string& key) {
  auto it = m.find(flutter::EncodableValue(key));
  if (it == m.end()) return nullptr;
  return std::get_if<flutter::EncodableList>(&it->second);
}

// ── Plugin class ──────────────────────────────────────────────────────────────

class FlutterOnnxruntimeWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  FlutterOnnxruntimeWebosPlugin() = default;
  ~FlutterOnnxruntimeWebosPlugin() override = default;

  FlutterOnnxruntimeWebosPlugin(const FlutterOnnxruntimeWebosPlugin&) = delete;
  FlutterOnnxruntimeWebosPlugin& operator=(
      const FlutterOnnxruntimeWebosPlugin&) = delete;

 private:
  // Lazy ORT init — called on first real MethodChannel call.
  // Returns false (and fills |error_message|) if init fails.
  bool EnsureOrtReady(std::string& error_message);

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void OnGetPlatformVersion(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnGetAvailableProviders(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnCreateSession(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnCloseSession(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnGetMetadata(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnGetInputInfo(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnGetOutputInfo(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnRunInference(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnCreateOrtValue(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnConvertOrtValue(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnGetOrtValueData(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OnReleaseOrtValue(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  flutter::EncodableMap TensorInfoToMap(const TensorInfo& info);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;

  // Lazily constructed on first API call — NOT in the constructor.
  std::unique_ptr<SessionManager> session_manager_;
  std::unique_ptr<TensorManager>  tensor_manager_;

  // std::once_flag is not used — investigation identified pthread_once,
  // introduced via std::call_once, as the verified source of the GLIBC_2.34
  // dependency absent from webOS TV libc.  atomic + mutex uses GLIBC_2.4.
  std::atomic<bool> ort_init_done_{false};
  std::mutex        ort_init_mutex_;
  std::string       ort_init_error_;
};

// ── Registration ──────────────────────────────────────────────────────────────

void FlutterOnnxruntimeWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {

  LogInfo(TAG) << "Plugin registered  channel=" << kChannelName;

  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), kChannelName,
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<FlutterOnnxruntimeWebosPlugin>();

  channel->SetMethodCallHandler(
      [p = plugin.get()](const auto& call, auto result) {
        p->HandleMethodCall(call, std::move(result));
      });

  plugin->channel_ = std::move(channel);
  registrar->AddPlugin(std::move(plugin));

  LogInfo(TAG) << "Method channel ready";
}

// ── Lazy ORT initialisation ───────────────────────────────────────────────────

bool FlutterOnnxruntimeWebosPlugin::EnsureOrtReady(std::string& error_message) {
  // Fast path: already initialised (success or failure).
  if (ort_init_done_.load(std::memory_order_acquire)) {
    if (!ort_init_error_.empty()) {
      error_message = ort_init_error_;
      return false;
    }
    return true;
  }

  // Slow path: first call — hold mutex, re-check, then init.
  std::lock_guard<std::mutex> lock(ort_init_mutex_);
  if (ort_init_done_.load(std::memory_order_relaxed)) {
    if (!ort_init_error_.empty()) {
      error_message = ort_init_error_;
      return false;
    }
    return true;
  }

  LogInfo(TAG_INIT) << "ORT lazy init — start";
  try {
    // ORT_API_MANUAL_INIT: api_ is zero until here.  Init after plugin registers
    // so any ORT error surfaces as a channel error, not a silent dlopen crash.
    Ort::InitApi();
    session_manager_ = std::make_unique<SessionManager>();
    tensor_manager_  = std::make_unique<TensorManager>();
    LogInfo(TAG_INIT) << "ORT lazy init — SUCCESS";
  } catch (const Ort::Exception& e) {
    ort_init_error_ = std::string("ORT init failed: ") + e.what();
    LogError(TAG_INIT) << ort_init_error_;
  } catch (const std::exception& e) {
    ort_init_error_ = std::string("ORT init failed: ") + e.what();
    LogError(TAG_INIT) << ort_init_error_;
  } catch (...) {
    ort_init_error_ = "ORT init failed: unknown exception";
    LogError(TAG_INIT) << ort_init_error_;
  }

  ort_init_done_.store(true, std::memory_order_release);

  if (!ort_init_error_.empty()) {
    error_message = ort_init_error_;
    return false;
  }
  return true;
}

// ── Dispatch ──────────────────────────────────────────────────────────────────

void FlutterOnnxruntimeWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  LogDebug(TAG) << "HandleMethodCall: " << method;

  // getPlatformVersion works without ORT — answer immediately.
  if (method == kGetPlatformVersion) {
    OnGetPlatformVersion(std::move(result));
    return;
  }

  // Every other method needs ORT to be up.
  std::string init_error;
  if (!EnsureOrtReady(init_error)) {
    LogError(TAG) << "HandleMethodCall: ORT not ready for method='"
                  << method << "' error=" << init_error;
    result->Error("ORT_INIT_ERROR", init_error);
    return;
  }

  if (method == kGetProviders) {
    OnGetAvailableProviders(std::move(result));
    return;
  }

  const auto* args_ptr =
      std::get_if<flutter::EncodableMap>(call.arguments());
  if (!args_ptr) {
    LogError(TAG) << "HandleMethodCall: method='" << method
                  << "' received non-map arguments — rejecting";
    result->Error("INVALID_ARG", "Expected map arguments");
    return;
  }
  const auto& args = *args_ptr;

  if      (method == kCreateSession)   OnCreateSession(args, std::move(result));
  else if (method == kCloseSession)    OnCloseSession(args, std::move(result));
  else if (method == kGetMetadata)     OnGetMetadata(args, std::move(result));
  else if (method == kGetInputInfo)    OnGetInputInfo(args, std::move(result));
  else if (method == kGetOutputInfo)   OnGetOutputInfo(args, std::move(result));
  else if (method == kRunInference)    OnRunInference(args, std::move(result));
  else if (method == kCreateOrtValue)  OnCreateOrtValue(args, std::move(result));
  else if (method == kConvertOrtValue) OnConvertOrtValue(args, std::move(result));
  else if (method == kGetOrtValueData) OnGetOrtValueData(args, std::move(result));
  else if (method == kReleaseOrtValue) OnReleaseOrtValue(args, std::move(result));
  else {
    LogWarn(TAG) << "HandleMethodCall: method='" << method << "' not implemented";
    result->NotImplemented();
  }
}

// ── Method implementations ────────────────────────────────────────────────────

void FlutterOnnxruntimeWebosPlugin::OnGetPlatformVersion(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  struct utsname u = {};
  uname(&u);
  std::string version = std::string("Linux ") + u.version;
  LogInfo(TAG) << "getPlatformVersion: " << version;
  result->Success(flutter::EncodableValue(version));
}

void FlutterOnnxruntimeWebosPlugin::OnGetAvailableProviders(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  LogInfo(TAG_PROVIDER) << "getAvailableProviders — start";
  try {
    std::vector<std::string> raw = Ort::GetAvailableProviders();
    LogInfo(TAG_PROVIDER) << "ORT reported " << raw.size() << " provider(s)";

    flutter::EncodableList providers;
    for (const auto& p : raw) {
      std::string mapped = MapProviderName(p);
      LogDebug(TAG_PROVIDER) << "  provider: " << p << " -> " << mapped;
      providers.push_back(flutter::EncodableValue(mapped));
    }
    LogInfo(TAG_PROVIDER) << "getAvailableProviders — OK count=" << raw.size();
    result->Success(flutter::EncodableValue(providers));
  } catch (const std::exception& e) {
    LogError(TAG_PROVIDER) << "getAvailableProviders — FAILED: " << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnCreateSession(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* model_path = GetString(args, "modelPath");
  if (!model_path || model_path->empty()) {
    LogError(TAG_SESSION) << "createSession — INVALID_ARG: modelPath missing or empty";
    result->Error("INVALID_ARG", "modelPath is required");
    return;
  }
  LogInfo(TAG_SESSION) << "createSession — start  modelPath=" << *model_path;

  try {
    Ort::SessionOptions opts;
    const auto* session_options = GetMap(args, "sessionOptions");
    if (session_options) {
      auto it = session_options->find(
          flutter::EncodableValue("intraOpNumThreads"));
      if (it != session_options->end()) {
        if (auto* v = std::get_if<int32_t>(&it->second)) {
          opts.SetIntraOpNumThreads(*v);
          LogDebug(TAG_SESSION) << "  intraOpNumThreads=" << *v;
        }
      }
      it = session_options->find(flutter::EncodableValue("interOpNumThreads"));
      if (it != session_options->end()) {
        if (auto* v = std::get_if<int32_t>(&it->second)) {
          opts.SetInterOpNumThreads(*v);
          LogDebug(TAG_SESSION) << "  interOpNumThreads=" << *v;
        }
      }
      it = session_options->find(flutter::EncodableValue("useArena"));
      if (it != session_options->end()) {
        if (auto* v = std::get_if<bool>(&it->second)) {
          if (!*v) {
            opts.DisableCpuMemArena();
            LogDebug(TAG_SESSION) << "  CpuMemArena disabled";
          }
        }
      }
      it = session_options->find(flutter::EncodableValue("sessionConfigs"));
      if (it != session_options->end()) {
        if (auto* cfg = std::get_if<flutter::EncodableMap>(&it->second)) {
          for (const auto& [k, v] : *cfg) {
            const auto* ks = std::get_if<std::string>(&k);
            const auto* vs = std::get_if<std::string>(&v);
            if (ks && vs) {
              opts.AddConfigEntry(ks->c_str(), vs->c_str());
              LogDebug(TAG_SESSION) << "  sessionConfig: " << *ks << "=" << *vs;
            }
          }
        }
      }
      it = session_options->find(flutter::EncodableValue("providers"));
      if (it != session_options->end()) {
        if (auto* list = std::get_if<flutter::EncodableList>(&it->second)) {
          if (!list->empty()) {
            LogWarn(TAG_SESSION) << "  'providers' option is not supported on"
                                 << " webOS — EP selection ignored";
          }
        }
      }
      it = session_options->find(flutter::EncodableValue("deviceId"));
      if (it != session_options->end()) {
        if (auto* v = std::get_if<int32_t>(&it->second)) {
          if (*v != 0) {
            LogWarn(TAG_SESSION) << "  'deviceId'=" << *v
                                 << " is not supported on webOS — ignored";
          }
        }
      }
    }

    // Detect ONNX protobuf vs ORT flatbuffer by magic bytes.
    // webOS TV ORT is built without the ONNX parser — .onnx causes abort().
    {
      FILE* f = fopen(model_path->c_str(), "rb");
      if (f) {
        uint8_t magic[8] = {};
        const size_t n = fread(magic, 1, 8, f);
        fclose(f);
        // ORT flatbuffer: bytes 4-7 == "ORTM"
        const bool is_ort = (n >= 8 &&
                             magic[4] == 0x4F && magic[5] == 0x52 &&
                             magic[6] == 0x54 && magic[7] == 0x4D);
        // ONNX protobuf: first byte == 0x08 (field 1, varint)
        const bool is_onnx = (n >= 1 && magic[0] == 0x08);
        if (!is_ort && is_onnx) {
          LogError(TAG_SESSION) << "createSession — ONNX protobuf not supported"
                                << "  use .ort flatbuffer (ORT 1.15.x)"
                                << "  modelPath=" << *model_path;
          result->Error("MODEL_FORMAT_ERROR",
              "ONNX protobuf format not supported. "
              "Convert with: python3 -m onnxruntime.tools.convert_onnx_models_to_ort <model.onnx>");
          return;
        }
      }
    }

    LogInfo(TAG_SESSION) << "createSession — calling ORT session constructor"
                         << "  modelPath=" << *model_path;
    std::string session_id =
        session_manager_->createSession(model_path->c_str(), opts);

    auto input_names  = session_manager_->getInputNames(session_id);
    auto output_names = session_manager_->getOutputNames(session_id);

    LogInfo(TAG_SESSION) << "createSession — OK"
                         << "  sessionId=" << session_id
                         << "  inputs=" << input_names.size()
                         << "  outputs=" << output_names.size();

    for (const auto& n : input_names)
      LogDebug(TAG_SESSION) << "  input: " << n;
    for (const auto& n : output_names)
      LogDebug(TAG_SESSION) << "  output: " << n;

    flutter::EncodableList in_list, out_list;
    for (const auto& n : input_names)
      in_list.push_back(flutter::EncodableValue(n));
    for (const auto& n : output_names)
      out_list.push_back(flutter::EncodableValue(n));

    flutter::EncodableMap response;
    response[flutter::EncodableValue("sessionId")]   = flutter::EncodableValue(session_id);
    response[flutter::EncodableValue("inputNames")]  = flutter::EncodableValue(in_list);
    response[flutter::EncodableValue("outputNames")] = flutter::EncodableValue(out_list);
    result->Success(flutter::EncodableValue(response));

  } catch (const Ort::Exception& e) {
    LogError(TAG_SESSION) << "createSession — OrtException"
                          << "  code=" << e.GetOrtErrorCode()
                          << "  model=" << *model_path
                          << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  } catch (const std::exception& e) {
    LogError(TAG_SESSION) << "createSession — std::exception"
                          << "  model=" << *model_path
                          << "  what=" << e.what();
    result->Error("SESSION_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnCloseSession(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* session_id = GetString(args, "sessionId");
  if (!session_id) {
    LogError(TAG_SESSION) << "closeSession — INVALID_ARG: sessionId missing";
    result->Error("INVALID_ARG", "sessionId required");
    return;
  }
  LogInfo(TAG_SESSION) << "closeSession  sessionId=" << *session_id;
  session_manager_->closeSession(*session_id);
  LogInfo(TAG_SESSION) << "closeSession — OK  sessionId=" << *session_id;
  result->Success(flutter::EncodableValue());
}

void FlutterOnnxruntimeWebosPlugin::OnGetMetadata(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* session_id = GetString(args, "sessionId");
  if (!session_id) {
    LogError(TAG_SESSION) << "getMetadata — INVALID_ARG: sessionId missing";
    result->Error("INVALID_ARG", "sessionId required");
    return;
  }
  LogInfo(TAG_SESSION) << "getMetadata  sessionId=" << *session_id;
  try {
    ModelMetadata meta = session_manager_->getModelMetadata(*session_id);
    LogInfo(TAG_SESSION) << "getMetadata — OK"
                         << "  producer=" << meta.producer_name
                         << "  graph=" << meta.graph_name
                         << "  version=" << meta.version;

    flutter::EncodableMap response;
    response[flutter::EncodableValue("producerName")]  = flutter::EncodableValue(meta.producer_name);
    response[flutter::EncodableValue("graphName")]     = flutter::EncodableValue(meta.graph_name);
    response[flutter::EncodableValue("domain")]        = flutter::EncodableValue(meta.domain);
    response[flutter::EncodableValue("description")]   = flutter::EncodableValue(meta.description);
    response[flutter::EncodableValue("version")]       = flutter::EncodableValue(static_cast<int64_t>(meta.version));
    flutter::EncodableMap custom;
    for (const auto& [k, v] : meta.custom_metadata)
      custom[flutter::EncodableValue(k)] = flutter::EncodableValue(v);
    response[flutter::EncodableValue("customMetadataMap")] = flutter::EncodableValue(custom);
    result->Success(flutter::EncodableValue(response));
  } catch (const std::exception& e) {
    LogError(TAG_SESSION) << "getMetadata — FAILED"
                          << "  sessionId=" << *session_id
                          << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

flutter::EncodableMap FlutterOnnxruntimeWebosPlugin::TensorInfoToMap(
    const TensorInfo& info) {
  flutter::EncodableMap m;
  m[flutter::EncodableValue("name")] = flutter::EncodableValue(info.name);
  m[flutter::EncodableValue("type")] = flutter::EncodableValue(info.type);
  flutter::EncodableList shape_list;
  for (auto dim : info.shape)
    shape_list.push_back(flutter::EncodableValue(static_cast<int64_t>(dim)));
  m[flutter::EncodableValue("shape")] = flutter::EncodableValue(shape_list);
  return m;
}

void FlutterOnnxruntimeWebosPlugin::OnGetInputInfo(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* session_id = GetString(args, "sessionId");
  if (!session_id) {
    LogError(TAG_SESSION) << "getInputInfo — INVALID_ARG: sessionId missing";
    result->Error("INVALID_ARG", "sessionId required");
    return;
  }
  LogDebug(TAG_SESSION) << "getInputInfo  sessionId=" << *session_id;
  try {
    auto info_list = session_manager_->getInputInfo(*session_id);
    LogInfo(TAG_SESSION) << "getInputInfo — OK  count=" << info_list.size();
    flutter::EncodableList list;
    for (const auto& info : info_list) {
      LogDebug(TAG_SESSION) << "  input: name=" << info.name
                            << "  type=" << info.type;
      list.push_back(flutter::EncodableValue(TensorInfoToMap(info)));
    }
    result->Success(flutter::EncodableValue(list));
  } catch (const std::exception& e) {
    LogError(TAG_SESSION) << "getInputInfo — FAILED"
                          << "  sessionId=" << *session_id
                          << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnGetOutputInfo(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* session_id = GetString(args, "sessionId");
  if (!session_id) {
    LogError(TAG_SESSION) << "getOutputInfo — INVALID_ARG: sessionId missing";
    result->Error("INVALID_ARG", "sessionId required");
    return;
  }
  LogDebug(TAG_SESSION) << "getOutputInfo  sessionId=" << *session_id;
  try {
    auto info_list = session_manager_->getOutputInfo(*session_id);
    LogInfo(TAG_SESSION) << "getOutputInfo — OK  count=" << info_list.size();
    flutter::EncodableList list;
    for (const auto& info : info_list) {
      LogDebug(TAG_SESSION) << "  output: name=" << info.name
                            << "  type=" << info.type;
      list.push_back(flutter::EncodableValue(TensorInfoToMap(info)));
    }
    result->Success(flutter::EncodableValue(list));
  } catch (const std::exception& e) {
    LogError(TAG_SESSION) << "getOutputInfo — FAILED"
                          << "  sessionId=" << *session_id
                          << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnRunInference(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* session_id = GetString(args, "sessionId");
  if (!session_id) {
    LogError(TAG_INFER) << "runInference — INVALID_ARG: sessionId missing";
    result->Error("INVALID_ARG", "sessionId required");
    return;
  }
  const auto* inputs_ptr = GetMap(args, "inputs");
  if (!inputs_ptr) {
    LogError(TAG_INFER) << "runInference — INVALID_ARG: inputs map missing"
                        << "  sessionId=" << *session_id;
    result->Error("INVALID_ARG", "inputs required");
    return;
  }
  LogInfo(TAG_INFER) << "runInference — start"
                     << "  sessionId=" << *session_id
                     << "  inputCount=" << inputs_ptr->size();

  try {
    std::vector<ClonedTensor> cloned_inputs;
    std::vector<std::string>  input_names;

    for (const auto& [k, v] : *inputs_ptr) {
      const auto* name    = std::get_if<std::string>(&k);
      const auto* val_map = std::get_if<flutter::EncodableMap>(&v);
      if (!name || !val_map) continue;
      auto id_it = val_map->find(flutter::EncodableValue("valueId"));
      if (id_it == val_map->end()) continue;
      const auto* value_id = std::get_if<std::string>(&id_it->second);
      if (!value_id) continue;

      Ort::Value* tensor = tensor_manager_->getTensor(*value_id);
      if (!tensor) {
        LogError(TAG_INFER) << "runInference — tensor not found"
                            << "  valueId=" << *value_id
                            << "  inputName=" << *name;
        result->Error("INVALID_ARG", "Tensor not found: " + *value_id);
        return;
      }
      LogDebug(TAG_INFER) << "  input: name=" << *name
                          << "  valueId=" << *value_id;
      cloned_inputs.push_back(tensor_manager_->cloneTensor(*value_id));
      input_names.push_back(*name);
    }

    LogDebug(TAG_INFER) << "runInference — tensors prepared, count="
                        << input_names.size();

    std::vector<Ort::Value> input_tensors;
    input_tensors.reserve(cloned_inputs.size());
    for (auto& ci : cloned_inputs)
      input_tensors.push_back(std::move(ci.value));

    Ort::RunOptions run_opts;
    const auto* ro_map = GetMap(args, "runOptions");
    if (ro_map) {
      auto it = ro_map->find(flutter::EncodableValue("logSeverityLevel"));
      if (it != ro_map->end())
        if (auto* v = std::get_if<int32_t>(&it->second))
          run_opts.SetRunLogSeverityLevel(*v);
      it = ro_map->find(flutter::EncodableValue("logVerbosityLevel"));
      if (it != ro_map->end())
        if (auto* v = std::get_if<int32_t>(&it->second))
          run_opts.SetRunLogVerbosityLevel(*v);
      it = ro_map->find(flutter::EncodableValue("terminate"));
      if (it != ro_map->end())
        if (auto* v = std::get_if<bool>(&it->second))
          if (*v) run_opts.SetTerminate();
    }

    LogDebug(TAG_INFER) << "runInference — calling ORT session->Run";
    auto output_names = session_manager_->getOutputNames(*session_id);
    std::vector<Ort::Value> output_tensors = session_manager_->runInference(
        *session_id, input_tensors, input_names, &run_opts);

    LogInfo(TAG_INFER) << "runInference — ORT Run() returned"
                       << "  outputCount=" << output_tensors.size();

    flutter::EncodableMap response;
    std::vector<std::string> stored_ids;
    try {
      for (size_t i = 0;
           i < output_names.size() && i < output_tensors.size(); ++i) {
        std::string value_id = tensor_manager_->generateTensorId();
        tensor_manager_->storeTensor(value_id, std::move(output_tensors[i]));
        stored_ids.push_back(value_id);
        std::string          dtype = tensor_manager_->getTensorType(value_id);
        std::vector<int64_t> shape = tensor_manager_->getTensorShape(value_id);

        LogDebug(TAG_INFER) << "  output[" << i << "]"
                            << "  name=" << output_names[i]
                            << "  valueId=" << value_id
                            << "  type=" << dtype
                            << "  dims=" << shape.size();

        flutter::EncodableList shape_list;
        for (auto d : shape) shape_list.push_back(flutter::EncodableValue(d));
        flutter::EncodableList entry;
        entry.push_back(flutter::EncodableValue(value_id));
        entry.push_back(flutter::EncodableValue(dtype));
        entry.push_back(flutter::EncodableValue(shape_list));
        response[flutter::EncodableValue(output_names[i])] =
            flutter::EncodableValue(entry);
      }
    } catch (...) {
      LogError(TAG_INFER) << "runInference — failed while storing output tensors"
                          << "  stored=" << stored_ids.size()
                          << " — rolling back";
      for (const auto& id : stored_ids) tensor_manager_->releaseTensor(id);
      throw;
    }

    LogInfo(TAG_INFER) << "runInference — OK"
                       << "  sessionId=" << *session_id
                       << "  outputs=" << response.size();
    result->Success(flutter::EncodableValue(response));

  } catch (const Ort::Exception& e) {
    LogError(TAG_INFER) << "runInference — OrtException"
                        << "  code=" << e.GetOrtErrorCode()
                        << "  sessionId=" << *session_id
                        << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  } catch (const std::exception& e) {
    LogError(TAG_INFER) << "runInference — std::exception"
                        << "  sessionId=" << *session_id
                        << "  what=" << e.what();
    result->Error("INFERENCE_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnCreateOrtValue(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* source_type = GetString(args, "sourceType");
  if (!source_type) {
    LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: sourceType missing";
    result->Error("INVALID_ARG", "sourceType required");
    return;
  }
  const auto* shape_list = GetList(args, "shape");
  if (!shape_list) {
    LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: shape missing"
                         << "  sourceType=" << *source_type;
    result->Error("INVALID_ARG", "shape required");
    return;
  }

  std::vector<int64_t> shape;
  for (const auto& d : *shape_list) {
    if (auto* v = std::get_if<int32_t>(&d))      shape.push_back(*v);
    else if (auto* v = std::get_if<int64_t>(&d)) shape.push_back(*v);
  }

  LogInfo(TAG_TENSOR) << "createOrtValue — start"
                      << "  sourceType=" << *source_type
                      << "  rank=" << shape.size();

  try {
    std::string value_id;
    auto data_it = args.find(flutter::EncodableValue("data"));
    if (data_it == args.end()) {
      LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: data missing"
                           << "  sourceType=" << *source_type;
      result->Error("INVALID_ARG", "data is required");
      return;
    }
    const auto& data_val = data_it->second;

    if (*source_type == "float32") {
      const auto* list = std::get_if<std::vector<float>>(&data_val);
      if (!list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected Float32List";
        result->Error("INVALID_ARG", "Expected Float32List");
        return;
      }
      LogDebug(TAG_TENSOR) << "  float32 elements=" << list->size();
      value_id = tensor_manager_->createFloat32Tensor(*list, shape);
    } else if (*source_type == "int32") {
      const auto* list = std::get_if<std::vector<int32_t>>(&data_val);
      if (!list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected Int32List";
        result->Error("INVALID_ARG", "Expected Int32List");
        return;
      }
      LogDebug(TAG_TENSOR) << "  int32 elements=" << list->size();
      value_id = tensor_manager_->createInt32Tensor(*list, shape);
    } else if (*source_type == "int64") {
      const auto* list = std::get_if<std::vector<int64_t>>(&data_val);
      if (!list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected Int64List";
        result->Error("INVALID_ARG", "Expected Int64List");
        return;
      }
      LogDebug(TAG_TENSOR) << "  int64 elements=" << list->size();
      value_id = tensor_manager_->createInt64Tensor(*list, shape);
    } else if (*source_type == "uint8") {
      const auto* list = std::get_if<std::vector<uint8_t>>(&data_val);
      if (!list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected Uint8List";
        result->Error("INVALID_ARG", "Expected Uint8List");
        return;
      }
      LogDebug(TAG_TENSOR) << "  uint8 elements=" << list->size();
      value_id = tensor_manager_->createUint8Tensor(*list, shape);
    } else if (*source_type == "bool") {
      const auto* enc_list = std::get_if<flutter::EncodableList>(&data_val);
      if (!enc_list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected List<bool>";
        result->Error("INVALID_ARG", "Expected List<bool>");
        return;
      }
      std::vector<bool> bools;
      for (const auto& b : *enc_list)
        if (auto* v = std::get_if<bool>(&b)) bools.push_back(*v);
      LogDebug(TAG_TENSOR) << "  bool elements=" << bools.size();
      value_id = tensor_manager_->createBoolTensor(bools, shape);
    } else if (*source_type == "string") {
      const auto* enc_list = std::get_if<flutter::EncodableList>(&data_val);
      if (!enc_list) {
        LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: expected List<String>";
        result->Error("INVALID_ARG", "Expected List<String>");
        return;
      }
      std::vector<std::string> strings;
      for (const auto& s : *enc_list)
        if (auto* v = std::get_if<std::string>(&s)) strings.push_back(*v);
      LogDebug(TAG_TENSOR) << "  string elements=" << strings.size();
      value_id = tensor_manager_->createStringTensor(strings, shape);
    } else {
      LogError(TAG_TENSOR) << "createOrtValue — INVALID_ARG: unsupported sourceType="
                           << *source_type;
      result->Error("INVALID_ARG", "Unsupported sourceType: " + *source_type);
      return;
    }

    LogInfo(TAG_TENSOR) << "createOrtValue — OK"
                        << "  valueId=" << value_id
                        << "  type=" << *source_type;

    flutter::EncodableList shape_enc;
    for (auto d : shape) shape_enc.push_back(flutter::EncodableValue(d));
    flutter::EncodableMap response;
    response[flutter::EncodableValue("valueId")]  = flutter::EncodableValue(value_id);
    response[flutter::EncodableValue("dataType")] = flutter::EncodableValue(*source_type);
    response[flutter::EncodableValue("shape")]    = flutter::EncodableValue(shape_enc);
    result->Success(flutter::EncodableValue(response));

  } catch (const std::exception& e) {
    LogError(TAG_TENSOR) << "createOrtValue — FAILED"
                         << "  sourceType=" << *source_type
                         << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnConvertOrtValue(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* value_id    = GetString(args, "valueId");
  const auto* target_type = GetString(args, "targetType");
  if (!value_id || !target_type) {
    LogError(TAG_TENSOR) << "convertOrtValue — INVALID_ARG: valueId or targetType missing";
    result->Error("INVALID_ARG", "valueId and targetType required");
    return;
  }
  LogInfo(TAG_TENSOR) << "convertOrtValue"
                      << "  valueId=" << *value_id
                      << "  targetType=" << *target_type;
  try {
    std::string new_id = tensor_manager_->convertTensor(*value_id, *target_type);
    LogInfo(TAG_TENSOR) << "convertOrtValue — OK  newValueId=" << new_id;

    flutter::EncodableList shape_enc;
    for (auto d : tensor_manager_->getTensorShape(new_id))
      shape_enc.push_back(flutter::EncodableValue(d));
    flutter::EncodableMap response;
    response[flutter::EncodableValue("valueId")]  = flutter::EncodableValue(new_id);
    response[flutter::EncodableValue("dataType")] = flutter::EncodableValue(*target_type);
    response[flutter::EncodableValue("shape")]    = flutter::EncodableValue(shape_enc);
    result->Success(flutter::EncodableValue(response));
  } catch (const std::exception& e) {
    LogError(TAG_TENSOR) << "convertOrtValue — FAILED"
                         << "  valueId=" << *value_id
                         << "  targetType=" << *target_type
                         << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnGetOrtValueData(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* value_id = GetString(args, "valueId");
  if (!value_id) {
    LogError(TAG_TENSOR) << "getOrtValueData — INVALID_ARG: valueId missing";
    result->Error("INVALID_ARG", "valueId required");
    return;
  }
  LogDebug(TAG_TENSOR) << "getOrtValueData  valueId=" << *value_id;
  try {
    result->Success(tensor_manager_->getTensorData(*value_id));
    LogDebug(TAG_TENSOR) << "getOrtValueData — OK  valueId=" << *value_id;
  } catch (const std::exception& e) {
    LogError(TAG_TENSOR) << "getOrtValueData — FAILED"
                         << "  valueId=" << *value_id
                         << "  what=" << e.what();
    result->Error("ORT_ERROR", e.what());
  }
}

void FlutterOnnxruntimeWebosPlugin::OnReleaseOrtValue(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* value_id = GetString(args, "valueId");
  if (!value_id) {
    LogError(TAG_TENSOR) << "releaseOrtValue — INVALID_ARG: valueId missing";
    result->Error("INVALID_ARG", "valueId required");
    return;
  }
  LogDebug(TAG_TENSOR) << "releaseOrtValue  valueId=" << *value_id;
  tensor_manager_->releaseTensor(*value_id);
  LogDebug(TAG_TENSOR) << "releaseOrtValue — OK  valueId=" << *value_id;
  result->Success(flutter::EncodableValue());
}

// ── C export ──────────────────────────────────────────────────────────────────

void FlutterOnnxruntimeWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  FlutterOnnxruntimeWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
