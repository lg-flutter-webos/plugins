// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "interpreter_manager.h"

#include <string>
#include <vector>

#include "tflite_loader.h"
#include "log.h"

#define TAG "InterpreterManager::"

namespace tflite_webos {

// ---------------------------------------------------------------------------
// InterpreterState::Reset — single cleanup location for all TFLite objects.
// Called by the destructor and move assignment. Safe on partially-built state.
// ---------------------------------------------------------------------------

void InterpreterState::Reset() {
  auto& tf = TFLiteLoader::Get();
  if (!tf.loaded()) return;

  if (interpreter) { tf.InterpreterDelete(interpreter); interpreter = nullptr; }
  if (options)     { tf.InterpreterOptionsDelete(options); options = nullptr; }
  DeleteDelegate(delegate_result);
  if (model)       { tf.ModelDelete(model); model = nullptr; }
}

// ---------------------------------------------------------------------------
// Internal helpers
// ---------------------------------------------------------------------------

InterpreterState* InterpreterManager::Find(int64_t handle,
                                           std::string& error_out) {
  auto it = interpreters_.find(handle);
  if (it == interpreters_.end()) {
    error_out = "Invalid interpreter handle: " + std::to_string(handle);
    return nullptr;
  }
  return &it->second;
}

int64_t InterpreterManager::FinishCreate(InterpreterState& state,
                                         DelegateType      delegate_type,
                                         int32_t           num_threads,
                                         std::string&      error_out) {
  auto& tf = TFLiteLoader::Get();
  if (!tf.loaded()) {
    error_out = "TFLite runtime not available: " + tf.error();
    return -1;
  }
  if (!state.model) {
    error_out = "Model is null";
    return -1;
  }

  state.options = tf.InterpreterOptionsCreate();
  if (!state.options) {
    error_out = "TfLiteInterpreterOptionsCreate failed";
    return -1;
  }

  if (num_threads > 0) {
    tf.InterpreterOptionsSetNumThreads(state.options, num_threads);
  }

  state.delegate_result = CreateDelegate(delegate_type);
  if (state.delegate_result.delegate) {
    tf.InterpreterOptionsAddDelegate(state.options,
                                     state.delegate_result.delegate);
  }

  state.interpreter = tf.InterpreterCreate(state.model, state.options);
  if (!state.interpreter) {
    error_out = "TfLiteInterpreterCreate failed";
    return -1;
  }

  if (tf.InterpreterAllocateTensors(state.interpreter) != kTfLiteOk) {
    error_out = "TfLiteInterpreterAllocateTensors failed";
    return -1;
  }

  int64_t handle = ++next_handle_;
  interpreters_.emplace(handle, std::move(state));
  LogInfo(TAG) << "Created handle=" << handle
               << " delegate=" << interpreters_[handle].delegate_result.name;
  return handle;
}

// ---------------------------------------------------------------------------
// Public lifecycle
// ---------------------------------------------------------------------------

int64_t InterpreterManager::CreateFromFile(const std::string& path,
                                            DelegateType       delegate_type,
                                            int32_t            num_threads,
                                            std::string&       error_out) {
  auto& tf = TFLiteLoader::Get();
  if (!tf.loaded()) {
    error_out = "TFLite runtime not available: " + tf.error();
    return -1;
  }

  InterpreterState state;
  state.model = tf.ModelCreateFromFile(path.c_str());
  if (!state.model) {
    error_out = "TfLiteModelCreateFromFile failed for: " + path;
    LogError(TAG) << error_out;
    return -1;
  }
  return FinishCreate(state, delegate_type, num_threads, error_out);
}

int64_t InterpreterManager::CreateFromBuffer(const uint8_t* data,
                                              size_t         size,
                                              DelegateType   delegate_type,
                                              int32_t        num_threads,
                                              std::string&   error_out) {
  auto& tf = TFLiteLoader::Get();
  if (!tf.loaded()) {
    error_out = "TFLite runtime not available: " + tf.error();
    return -1;
  }
  if (!data || size == 0) {
    error_out = "Model buffer is null or empty";
    LogError(TAG) << error_out;
    return -1;
  }

  InterpreterState state;
  // TfLiteModelCreate does NOT copy the buffer — keep it alive in model_buffer.
  state.model_buffer.assign(data, data + size);
  state.model = tf.ModelCreate(state.model_buffer.data(),
                                state.model_buffer.size());
  if (!state.model) {
    error_out = "TfLiteModelCreate failed";
    LogError(TAG) << error_out;
    return -1;
  }
  return FinishCreate(state, delegate_type, num_threads, error_out);
}

void InterpreterManager::Close(int64_t handle) {
  auto it = interpreters_.find(handle);
  if (it == interpreters_.end()) return;
  interpreters_.erase(it);
  LogInfo(TAG) << "Closed handle=" << handle;
}

// ---------------------------------------------------------------------------
// Tensor management
// ---------------------------------------------------------------------------

bool InterpreterManager::AllocateTensors(int64_t handle,
                                          std::string& error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return false;

  if (TFLiteLoader::Get().InterpreterAllocateTensors(s->interpreter)
      != kTfLiteOk) {
    error_out = "TfLiteInterpreterAllocateTensors failed";
    LogError(TAG) << error_out;
    return false;
  }
  return true;
}

int32_t InterpreterManager::GetInputTensorCount(int64_t      handle,
                                                 std::string& error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return -1;
  return TFLiteLoader::Get().InterpreterGetInputTensorCount(s->interpreter);
}

int32_t InterpreterManager::GetOutputTensorCount(int64_t      handle,
                                                  std::string& error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return -1;
  return TFLiteLoader::Get().InterpreterGetOutputTensorCount(s->interpreter);
}

static TensorInfo BuildTensorInfo(const TfLiteTensor* tensor) {
  auto& tf = TFLiteLoader::Get();
  TensorInfo info;
  const char* name = tf.TensorName(tensor);
  info.name      = name ? name : "";
  info.type      = static_cast<int32_t>(tf.TensorType(tensor));
  info.num_bytes = tf.TensorByteSize(tensor);
  int32_t ndims  = tf.TensorNumDims(tensor);
  info.shape.reserve(ndims);
  for (int32_t i = 0; i < ndims; ++i) {
    info.shape.push_back(tf.TensorDim(tensor, i));
  }
  return info;
}

bool InterpreterManager::GetInputTensorInfo(int64_t      handle,
                                             int32_t      index,
                                             TensorInfo&  info_out,
                                             std::string& error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return false;

  auto& tf = TFLiteLoader::Get();
  int32_t count = tf.InterpreterGetInputTensorCount(s->interpreter);
  if (index < 0 || index >= count) {
    error_out = "Input tensor index out of range: " + std::to_string(index);
    return false;
  }
  const TfLiteTensor* tensor =
      tf.InterpreterGetInputTensor(s->interpreter, index);
  if (!tensor) {
    error_out = "GetInputTensor returned null";
    return false;
  }
  info_out = BuildTensorInfo(tensor);
  return true;
}

bool InterpreterManager::GetOutputTensorInfo(int64_t      handle,
                                              int32_t      index,
                                              TensorInfo&  info_out,
                                              std::string& error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return false;

  auto& tf = TFLiteLoader::Get();
  int32_t count = tf.InterpreterGetOutputTensorCount(s->interpreter);
  if (index < 0 || index >= count) {
    error_out = "Output tensor index out of range: " + std::to_string(index);
    return false;
  }
  const TfLiteTensor* tensor =
      tf.InterpreterGetOutputTensor(s->interpreter, index);
  if (!tensor) {
    error_out = "GetOutputTensor returned null";
    return false;
  }
  info_out = BuildTensorInfo(tensor);
  return true;
}

bool InterpreterManager::ResizeInputTensor(
    int64_t                 handle,
    int32_t                 index,
    const std::vector<int>& new_shape,
    std::string&            error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return false;

  if (new_shape.empty()) {
    error_out = "ResizeInputTensor: shape must not be empty";
    return false;
  }

  auto& tf = TFLiteLoader::Get();
  TfLiteStatus status = tf.InterpreterResizeInputTensor(
      s->interpreter, index,
      new_shape.data(), static_cast<int32_t>(new_shape.size()));
  if (status != kTfLiteOk) {
    error_out = "TfLiteInterpreterResizeInputTensor failed";
    LogError(TAG) << error_out << " handle=" << handle << " index=" << index;
    return false;
  }
  return AllocateTensors(handle, error_out);
}

// ---------------------------------------------------------------------------
// Inference
// ---------------------------------------------------------------------------

bool InterpreterManager::RunForMultipleInputs(
    int64_t                                  handle,
    const std::vector<std::vector<uint8_t>>& inputs,
    std::vector<std::vector<uint8_t>>&       outputs_out,
    std::string&                             error_out) {
  InterpreterState* s = Find(handle, error_out);
  if (!s) return false;

  auto& tf = TFLiteLoader::Get();

  int32_t input_count = tf.InterpreterGetInputTensorCount(s->interpreter);
  if (static_cast<int32_t>(inputs.size()) != input_count) {
    error_out = "Input count mismatch: expected " +
                std::to_string(input_count) +
                ", got " + std::to_string(inputs.size());
    LogError(TAG) << error_out;
    return false;
  }

  for (int32_t i = 0; i < input_count; ++i) {
    TfLiteTensor* tensor = tf.InterpreterGetInputTensor(s->interpreter, i);
    if (!tensor) {
      error_out = "Input tensor " + std::to_string(i) + " is null";
      return false;
    }
    size_t expected = tf.TensorByteSize(tensor);
    const auto& src = inputs[static_cast<size_t>(i)];
    if (src.size() != expected) {
      error_out = "Input tensor " + std::to_string(i) +
                  " size mismatch: expected " + std::to_string(expected) +
                  ", got " + std::to_string(src.size());
      LogError(TAG) << error_out;
      return false;
    }
    if (tf.TensorCopyFromBuffer(tensor, src.data(), src.size()) != kTfLiteOk) {
      error_out = "TfLiteTensorCopyFromBuffer failed for input " +
                  std::to_string(i);
      LogError(TAG) << error_out;
      return false;
    }
  }

  if (tf.InterpreterInvoke(s->interpreter) != kTfLiteOk) {
    error_out = "TfLiteInterpreterInvoke failed";
    LogError(TAG) << error_out;
    return false;
  }

  int32_t output_count = tf.InterpreterGetOutputTensorCount(s->interpreter);
  outputs_out.clear();
  outputs_out.reserve(output_count);

  for (int32_t i = 0; i < output_count; ++i) {
    const TfLiteTensor* tensor =
        tf.InterpreterGetOutputTensor(s->interpreter, i);
    if (!tensor) {
      error_out = "Output tensor " + std::to_string(i) + " is null";
      return false;
    }
    size_t num_bytes = tf.TensorByteSize(tensor);
    std::vector<uint8_t> buf(num_bytes);
    if (tf.TensorCopyToBuffer(tensor, buf.data(), num_bytes) != kTfLiteOk) {
      error_out = "TfLiteTensorCopyToBuffer failed for output " +
                  std::to_string(i);
      LogError(TAG) << error_out;
      return false;
    }
    outputs_out.push_back(std::move(buf));
  }

  LogDebug(TAG) << "Inference completed handle=" << handle;
  return true;
}

}  // namespace tflite_webos
