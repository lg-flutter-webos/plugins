// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "include/tensorflow_lite_webos/tensorflow_lite_webos_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/plugin_registrar.h>
#include <flutter/standard_method_codec.h>

#include <map>
#include <memory>
#include <string>
#include <vector>

#include "delegate_factory.h"
#include "interpreter_manager.h"
#include "log.h"

#define TAG "TFLitePlugin::"

// ---------------------------------------------------------------------------
// Encoding helpers — keep method call handling readable.
// ---------------------------------------------------------------------------

static int64_t GetLong(const flutter::EncodableMap& map, const char* key,
                       int64_t fallback = 0) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (auto* v = std::get_if<int64_t>(&it->second)) return *v;
  if (auto* v = std::get_if<int32_t>(&it->second))
    return static_cast<int64_t>(*v);
  return fallback;
}

static int32_t GetInt(const flutter::EncodableMap& map, const char* key,
                      int32_t fallback = 0) {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (auto* v = std::get_if<int32_t>(&it->second)) return *v;
  if (auto* v = std::get_if<int64_t>(&it->second))
    return static_cast<int32_t>(*v);
  return fallback;
}

static std::string GetString(const flutter::EncodableMap& map, const char* key,
                              const std::string& fallback = "") {
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (auto* v = std::get_if<std::string>(&it->second)) return *v;
  return fallback;
}

// Converts a Dart List<int> (sent as EncodableList of int32 or int64) to
// std::vector<int>.
static std::vector<int> GetIntList(const flutter::EncodableMap& map,
                                   const char* key) {
  std::vector<int> result;
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return result;
  const auto* list = std::get_if<flutter::EncodableList>(&it->second);
  if (!list) return result;
  result.reserve(list->size());
  for (const auto& item : *list) {
    if (auto* v = std::get_if<int32_t>(&item))
      result.push_back(*v);
    else if (auto* v = std::get_if<int64_t>(&item))
      result.push_back(static_cast<int>(*v));
  }
  return result;
}

// Dart sends a List<Uint8List> as an EncodableList of std::vector<uint8_t>.
static std::vector<std::vector<uint8_t>> GetBytesList(
    const flutter::EncodableMap& map, const char* key) {
  std::vector<std::vector<uint8_t>> result;
  auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return result;
  const auto* list = std::get_if<flutter::EncodableList>(&it->second);
  if (!list) return result;
  result.reserve(list->size());
  for (const auto& item : *list) {
    if (auto* v = std::get_if<std::vector<uint8_t>>(&item)) {
      result.push_back(*v);
    }
  }
  return result;
}

// Encodes TensorInfo as a Flutter EncodableMap to send back to Dart.
static flutter::EncodableValue EncodeTensorInfo(
    const tflite_webos::TensorInfo& info) {
  flutter::EncodableList shape_list;
  shape_list.reserve(info.shape.size());
  for (int32_t dim : info.shape) {
    shape_list.emplace_back(dim);
  }
  return flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("name"),
       flutter::EncodableValue(info.name)},
      {flutter::EncodableValue("type"),
       flutter::EncodableValue(info.type)},
      {flutter::EncodableValue("shape"),
       flutter::EncodableValue(shape_list)},
      {flutter::EncodableValue("numBytes"),
       flutter::EncodableValue(static_cast<int64_t>(info.num_bytes))},
  });
}

// ---------------------------------------------------------------------------
// Plugin class
// ---------------------------------------------------------------------------

class TensorflowLiteWebosPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrar* registrar);

  TensorflowLiteWebosPlugin() = default;
  ~TensorflowLiteWebosPlugin() override = default;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Individual method handlers — each returns true on success.
  void HandleCreate(
      const flutter::EncodableMap& args, bool from_buffer,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleClose(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleRun(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleGetTensorInfo(
      const flutter::EncodableMap& args, bool is_input,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleGetTensorCount(
      const flutter::EncodableMap& args, bool is_input,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleResizeInputTensor(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void HandleAllocateTensors(
      const flutter::EncodableMap& args,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  tflite_webos::InterpreterManager manager_;
};

// static
void TensorflowLiteWebosPlugin::RegisterWithRegistrar(
    flutter::PluginRegistrar* registrar) {
  auto channel =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          registrar->messenger(), "tensorflow_lite_webos",
          &flutter::StandardMethodCodec::GetInstance());

  auto plugin = std::make_unique<TensorflowLiteWebosPlugin>();

  channel->SetMethodCallHandler(
      [plugin_ptr = plugin.get()](const auto& call, auto result) {
        plugin_ptr->HandleMethodCall(call, std::move(result));
      });

  registrar->AddPlugin(std::move(plugin));
}

void TensorflowLiteWebosPlugin::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto& method = call.method_name();
  const auto* args_val = call.arguments();

  // All methods receive an EncodableMap argument.
  const flutter::EncodableMap* args = nullptr;
  if (args_val) {
    args = std::get_if<flutter::EncodableMap>(args_val);
  }
  if (!args) {
    // Provide an empty map so individual handlers don't need null checks.
    static const flutter::EncodableMap kEmpty;
    args = &kEmpty;
  }

  if (method == "createFromFile") {
    HandleCreate(*args, /*from_buffer=*/false, std::move(result));
  } else if (method == "createFromBuffer") {
    HandleCreate(*args, /*from_buffer=*/true, std::move(result));
  } else if (method == "close") {
    HandleClose(*args, std::move(result));
  } else if (method == "run") {
    HandleRun(*args, std::move(result));
  } else if (method == "getInputTensor") {
    HandleGetTensorInfo(*args, /*is_input=*/true, std::move(result));
  } else if (method == "getOutputTensor") {
    HandleGetTensorInfo(*args, /*is_input=*/false, std::move(result));
  } else if (method == "getInputTensorCount") {
    HandleGetTensorCount(*args, /*is_input=*/true, std::move(result));
  } else if (method == "getOutputTensorCount") {
    HandleGetTensorCount(*args, /*is_input=*/false, std::move(result));
  } else if (method == "resizeInputTensor") {
    HandleResizeInputTensor(*args, std::move(result));
  } else if (method == "allocateTensors") {
    HandleAllocateTensors(*args, std::move(result));
  } else {
    result->NotImplemented();
  }
}

// ---------------------------------------------------------------------------
// Handler implementations
// ---------------------------------------------------------------------------

void TensorflowLiteWebosPlugin::HandleCreate(
    const flutter::EncodableMap& args, bool from_buffer,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int32_t delegate_int = GetInt(args, "delegate", 0);
  int32_t num_threads  = GetInt(args, "numThreads", -1);
  auto    dtype        = static_cast<tflite_webos::DelegateType>(delegate_int);

  std::string error;
  int64_t     handle = -1;

  if (from_buffer) {
    auto it = args.find(flutter::EncodableValue("modelData"));
    if (it == args.end()) {
      result->Error("InvalidArgument", "modelData is required for createFromBuffer");
      return;
    }
    const auto* bytes = std::get_if<std::vector<uint8_t>>(&it->second);
    if (!bytes || bytes->empty()) {
      result->Error("InvalidArgument", "modelData must be a non-empty Uint8List");
      return;
    }
    handle = manager_.CreateFromBuffer(bytes->data(), bytes->size(),
                                       dtype, num_threads, error);
  } else {
    std::string path = GetString(args, "modelPath");
    if (path.empty()) {
      result->Error("InvalidArgument", "modelPath is required for createFromFile");
      return;
    }
    handle = manager_.CreateFromFile(path, dtype, num_threads, error);
  }

  if (handle < 0) {
    LogError(TAG) << "Create failed: " << error;
    result->Error("CreateFailed", error);
    return;
  }

  result->Success(flutter::EncodableValue(handle));
}

void TensorflowLiteWebosPlugin::HandleClose(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  if (handle < 0) {
    result->Error("InvalidArgument", "handle is required");
    return;
  }
  manager_.Close(handle);
  result->Success();
}

void TensorflowLiteWebosPlugin::HandleRun(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  if (handle < 0) {
    result->Error("InvalidArgument", "handle is required");
    return;
  }

  auto inputs = GetBytesList(args, "inputs");
  if (inputs.empty()) {
    result->Error("InvalidArgument", "inputs must be a non-empty list of Uint8List");
    return;
  }

  std::string error;
  std::vector<std::vector<uint8_t>> outputs;
  if (!manager_.RunForMultipleInputs(handle, inputs, outputs, error)) {
    LogError(TAG) << "Inference failed: " << error;
    result->Error("InferenceFailed", error);
    return;
  }

  // Encode outputs as a Flutter List<Uint8List>.
  flutter::EncodableList output_list;
  output_list.reserve(outputs.size());
  for (auto& buf : outputs) {
    output_list.emplace_back(std::move(buf));
  }
  result->Success(flutter::EncodableValue(output_list));
}

void TensorflowLiteWebosPlugin::HandleGetTensorInfo(
    const flutter::EncodableMap& args, bool is_input,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  int32_t index  = GetInt(args, "index", -1);
  if (handle < 0 || index < 0) {
    result->Error("InvalidArgument", "handle and index are required");
    return;
  }

  std::string                error;
  tflite_webos::TensorInfo   info;
  bool ok = is_input
      ? manager_.GetInputTensorInfo(handle, index, info, error)
      : manager_.GetOutputTensorInfo(handle, index, info, error);

  if (!ok) {
    result->Error("TensorError", error);
    return;
  }
  result->Success(EncodeTensorInfo(info));
}

void TensorflowLiteWebosPlugin::HandleGetTensorCount(
    const flutter::EncodableMap& args, bool is_input,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  if (handle < 0) {
    result->Error("InvalidArgument", "handle is required");
    return;
  }

  std::string error;
  int32_t count = is_input
      ? manager_.GetInputTensorCount(handle, error)
      : manager_.GetOutputTensorCount(handle, error);

  if (count < 0) {
    result->Error("TensorError", error);
    return;
  }
  result->Success(flutter::EncodableValue(count));
}

void TensorflowLiteWebosPlugin::HandleResizeInputTensor(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  int32_t index  = GetInt(args, "index", -1);
  if (handle < 0 || index < 0) {
    result->Error("InvalidArgument", "handle and index are required");
    return;
  }

  auto new_shape = GetIntList(args, "shape");
  if (new_shape.empty()) {
    result->Error("InvalidArgument", "shape must be a non-empty list");
    return;
  }

  std::string error;
  if (!manager_.ResizeInputTensor(handle, index, new_shape, error)) {
    result->Error("ResizeFailed", error);
    return;
  }
  result->Success();
}

void TensorflowLiteWebosPlugin::HandleAllocateTensors(
    const flutter::EncodableMap& args,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  int64_t handle = GetLong(args, "handle", -1);
  if (handle < 0) {
    result->Error("InvalidArgument", "handle is required");
    return;
  }

  std::string error;
  if (!manager_.AllocateTensors(handle, error)) {
    result->Error("AllocateFailed", error);
    return;
  }
  result->Success();
}

// ---------------------------------------------------------------------------
// C ABI entry point — called by the generated plugin registrant.
// ---------------------------------------------------------------------------

void TensorflowLiteWebosPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  TensorflowLiteWebosPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrar>(registrar));
}
