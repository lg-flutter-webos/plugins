// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#ifndef TFLITE_WEBOS_INTERPRETER_MANAGER_H_
#define TFLITE_WEBOS_INTERPRETER_MANAGER_H_

#include <cstdint>
#include <map>
#include <string>
#include <vector>

#include "delegate_factory.h"
#include "tflite_loader.h"  // provides TfLiteModel/Interpreter/Tensor forward decls

namespace tflite_webos {

// Tensor metadata returned to Dart via MethodChannel.
struct TensorInfo {
  std::string        name;
  int32_t            type;       // TfLiteType value
  std::vector<int32_t> shape;
  size_t             num_bytes;
};

// Owns the full lifecycle of one TFLite interpreter session.
// All TFLite objects are released via Reset() — called by the destructor
// and move assignment from a single location.
struct InterpreterState {
  // Buffer copy for models created from memory.
  // TfLiteModelCreate does NOT copy the buffer — we must keep it alive.
  std::vector<uint8_t>      model_buffer;

  TfLiteModel*              model       = nullptr;
  TfLiteInterpreter*        interpreter = nullptr;
  TfLiteInterpreterOptions* options     = nullptr;
  DelegateResult            delegate_result;

  InterpreterState() = default;

  // Non-copyable.
  InterpreterState(const InterpreterState&)            = delete;
  InterpreterState& operator=(const InterpreterState&) = delete;

  // Move constructor: take ownership and zero the source.
  InterpreterState(InterpreterState&& other) noexcept
      : model_buffer(std::move(other.model_buffer)),
        model(other.model),
        interpreter(other.interpreter),
        options(other.options),
        delegate_result(std::move(other.delegate_result)) {
    other.model                    = nullptr;
    other.interpreter              = nullptr;
    other.options                  = nullptr;
    other.delegate_result.delegate = nullptr;
  }

  // Move assignment: release then take ownership.
  InterpreterState& operator=(InterpreterState&& other) noexcept {
    if (this != &other) {
      Reset();
      model_buffer               = std::move(other.model_buffer);
      model                      = other.model;
      interpreter                = other.interpreter;
      options                    = other.options;
      delegate_result            = std::move(other.delegate_result);
      other.model                    = nullptr;
      other.interpreter              = nullptr;
      other.options                  = nullptr;
      other.delegate_result.delegate = nullptr;
    }
    return *this;
  }

  ~InterpreterState() { Reset(); }

  // Releases all TFLite objects in the correct teardown order.
  // Safe to call on a partially-constructed or already-reset state.
  void Reset();
};

// Manages a map of active interpreters keyed by an opaque int64 handle.
// All public methods are synchronous and must be called from the platform thread.
class InterpreterManager {
 public:
  InterpreterManager()  = default;
  ~InterpreterManager() = default;

  // Non-copyable.
  InterpreterManager(const InterpreterManager&)            = delete;
  InterpreterManager& operator=(const InterpreterManager&) = delete;

  // ------------------------------------------------------------------
  // Interpreter lifecycle
  // ------------------------------------------------------------------

  // Creates an interpreter from an absolute file path.
  // Returns a positive handle on success, or -1 on failure (sets error_out).
  int64_t CreateFromFile(const std::string& path,
                         DelegateType       delegate_type,
                         int32_t            num_threads,
                         std::string&       error_out);

  // Creates an interpreter from a raw model buffer (copies data internally).
  int64_t CreateFromBuffer(const uint8_t* data,
                           size_t         size,
                           DelegateType   delegate_type,
                           int32_t        num_threads,
                           std::string&   error_out);

  // Destroys the interpreter associated with |handle|.
  // No-op if the handle is unknown.
  void Close(int64_t handle);

  // ------------------------------------------------------------------
  // Tensor management
  // ------------------------------------------------------------------

  // Reallocates tensors after a shape resize. Must be called before invoking.
  bool AllocateTensors(int64_t handle, std::string& error_out);

  // Returns metadata for an input tensor.
  bool GetInputTensorInfo(int64_t      handle,
                          int32_t      index,
                          TensorInfo&  info_out,
                          std::string& error_out);

  // Returns metadata for an output tensor.
  bool GetOutputTensorInfo(int64_t      handle,
                           int32_t      index,
                           TensorInfo&  info_out,
                           std::string& error_out);

  int32_t GetInputTensorCount(int64_t handle, std::string& error_out);
  int32_t GetOutputTensorCount(int64_t handle, std::string& error_out);

  // Resizes an input tensor. AllocateTensors() must be called after this.
  bool ResizeInputTensor(int64_t                 handle,
                         int32_t                 index,
                         const std::vector<int>& new_shape,
                         std::string&            error_out);

  // ------------------------------------------------------------------
  // Inference
  // ------------------------------------------------------------------

  // Copies |inputs| into input tensors, invokes, and returns output bytes.
  // |inputs| is indexed by tensor index.
  bool RunForMultipleInputs(
      int64_t                               handle,
      const std::vector<std::vector<uint8_t>>& inputs,
      std::vector<std::vector<uint8_t>>&    outputs_out,
      std::string&                          error_out);

 private:
  // Shared creation path used by CreateFromFile and CreateFromBuffer.
  int64_t FinishCreate(InterpreterState& state,
                       DelegateType      delegate_type,
                       int32_t           num_threads,
                       std::string&      error_out);

  InterpreterState* Find(int64_t handle, std::string& error_out);

  std::map<int64_t, InterpreterState> interpreters_;
  int64_t                             next_handle_ = 0;
};

}  // namespace tflite_webos

#endif  // TFLITE_WEBOS_INTERPRETER_MANAGER_H_
