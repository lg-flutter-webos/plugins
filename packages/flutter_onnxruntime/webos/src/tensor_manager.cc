// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc. (webOS port)
// Original Copyright (c) MASIC AI. Licensed under the MIT license.
// webOS port: GObject/FlValue replaced with flutter::EncodableValue.

#include "tensor_manager.h"
#include "session_manager.h"
#include <cstdint>  // uint16_t, uint32_t etc. for float16 decode
#include <cstring>  // std::memcpy
#include <iostream> // std::cerr

TensorManager::TensorManager()
    : next_tensor_id_(1), memory_info_(Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault)) {}

TensorManager::~TensorManager() {
  std::lock_guard<std::mutex> lock(mutex_);
  tensors_.clear();
  tensor_types_.clear();
  tensor_shapes_.clear();
  tensor_data_buffers_.clear();
}

std::string TensorManager::generateTensorId() { return "tensor_" + std::to_string(next_tensor_id_++); }

// Validates that data.size() matches the product of shape dimensions.
// Throws std::invalid_argument on mismatch so callers get a clean error
// instead of silent out-of-bounds tensor access.
static void validateShapeDataSize(size_t data_size, const std::vector<int64_t>& shape) {
  int64_t expected = 1;
  for (int64_t d : shape) {
    if (d < 0) throw std::invalid_argument("Shape contains negative dimension");
    expected *= d;
  }
  if (static_cast<int64_t>(data_size) != expected) {
    throw std::invalid_argument(
        "Shape/data size mismatch: data has " + std::to_string(data_size) +
        " elements but shape requires " + std::to_string(expected));
  }
}

std::string TensorManager::createFloat32Tensor(const std::vector<float> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);
  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();
    std::vector<uint8_t> buffer(data.size() * sizeof(float));
    std::memcpy(buffer.data(), data.data(), data.size() * sizeof(float));
    float *tensor_data = reinterpret_cast<float *>(buffer.data());
    auto tensor = Ort::Value::CreateTensor<float>(memory_info_, tensor_data, data.size(), shape.data(), shape.size());
    tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_data_buffers_[tensor_id] = std::move(buffer);
    tensor_types_[tensor_id] = "float32";
    tensor_shapes_[tensor_id] = shape;
    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

std::string TensorManager::createInt32Tensor(const std::vector<int32_t> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);
  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();
    std::vector<uint8_t> buffer(data.size() * sizeof(int32_t));
    std::memcpy(buffer.data(), data.data(), data.size() * sizeof(int32_t));
    int32_t *tensor_data = reinterpret_cast<int32_t *>(buffer.data());
    auto tensor = Ort::Value::CreateTensor<int32_t>(memory_info_, tensor_data, data.size(), shape.data(), shape.size());
    tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_data_buffers_[tensor_id] = std::move(buffer);
    tensor_types_[tensor_id] = "int32";
    tensor_shapes_[tensor_id] = shape;
    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

std::string TensorManager::createInt64Tensor(const std::vector<int64_t> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);
  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();
    std::vector<uint8_t> buffer(data.size() * sizeof(int64_t));
    std::memcpy(buffer.data(), data.data(), data.size() * sizeof(int64_t));
    int64_t *tensor_data = reinterpret_cast<int64_t *>(buffer.data());
    auto tensor = Ort::Value::CreateTensor<int64_t>(memory_info_, tensor_data, data.size(), shape.data(), shape.size());
    tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_data_buffers_[tensor_id] = std::move(buffer);
    tensor_types_[tensor_id] = "int64";
    tensor_shapes_[tensor_id] = shape;
    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

std::string TensorManager::createUint8Tensor(const std::vector<uint8_t> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);
  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();
    std::vector<uint8_t> buffer(data.size() * sizeof(uint8_t));
    std::memcpy(buffer.data(), data.data(), data.size() * sizeof(uint8_t));
    auto tensor =
        Ort::Value::CreateTensor<uint8_t>(memory_info_, buffer.data(), data.size(), shape.data(), shape.size());
    tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_data_buffers_[tensor_id] = std::move(buffer);
    tensor_types_[tensor_id] = "uint8";
    tensor_shapes_[tensor_id] = shape;
    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

std::string TensorManager::createBoolTensor(const std::vector<bool> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);
  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();
    // std::vector<bool> is bit-packed; unpack into a real byte buffer.
    std::vector<uint8_t> buffer(data.size() * sizeof(bool));
    bool *tensor_data = reinterpret_cast<bool *>(buffer.data());
    for (size_t i = 0; i < data.size(); i++) tensor_data[i] = data[i];
    auto tensor = Ort::Value::CreateTensor<bool>(memory_info_, tensor_data, data.size(), shape.data(), shape.size());
    tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_data_buffers_[tensor_id] = std::move(buffer);
    tensor_types_[tensor_id] = "bool";
    tensor_shapes_[tensor_id] = shape;
    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

std::string TensorManager::createStringTensor(const std::vector<std::string> &data, const std::vector<int64_t> &shape) {
  std::lock_guard<std::mutex> lock(mutex_);

  try {
    validateShapeDataSize(data.size(), shape);
    std::string tensor_id = generateTensorId();

    // Build a vector of c_str() pointers backed by the std::string lifetime.
    // Using std::vector avoids a manual new[]/delete[] and prevents leaks if
    // FillStringTensor throws.
    std::vector<const char*> ptrs(data.size());
    for (size_t i = 0; i < data.size(); i++) ptrs[i] = data[i].c_str();

    OrtAllocator *allocator = nullptr;
    Ort::ThrowOnError(Ort::GetApi().GetAllocatorWithDefaultOptions(&allocator));
    auto tensor = Ort::Value::CreateTensor(allocator, shape.data(), shape.size(), ONNX_TENSOR_ELEMENT_DATA_TYPE_STRING);
    Ort::ThrowOnError(Ort::GetApi().FillStringTensor(tensor, ptrs.data(), data.size()));

    tensors_[tensor_id]      = std::make_unique<Ort::Value>(std::move(tensor));
    tensor_types_[tensor_id] = "string";
    tensor_shapes_[tensor_id] = shape;

    return tensor_id;
  } catch (const Ort::Exception &e) {
    throw;
  }
}

flutter::EncodableValue TensorManager::getTensorData(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);

  auto tensor_it = tensors_.find(tensor_id);
  auto type_it = tensor_types_.find(tensor_id);
  auto shape_it = tensor_shapes_.find(tensor_id);

  if (tensor_it == tensors_.end() || type_it == tensor_types_.end() || shape_it == tensor_shapes_.end()) {
    return flutter::EncodableValue();  // null
  }

  flutter::EncodableMap result;

  try {
    const std::string &tensor_type = type_it->second;
    const std::vector<int64_t> &shape = shape_it->second;

    // Shape list
    flutter::EncodableList shape_list;
    for (auto dim : shape) {
      shape_list.push_back(flutter::EncodableValue(static_cast<int64_t>(dim)));
    }
    result[flutter::EncodableValue("shape")]    = flutter::EncodableValue(shape_list);
    result[flutter::EncodableValue("dataType")] = flutter::EncodableValue(tensor_type);

    Ort::Value *tensor = tensor_it->second.get();
    Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
    size_t elem_count = tensor_info.GetElementCount();

    if (tensor_type == "float32") {
      float *p = tensor->GetTensorMutableData<float>();
      std::vector<float> vec(p, p + elem_count);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "float16") {
      // float16 is stored as raw 16-bit words; unpack to float32 for Dart.
      // ORT represents float16 as uint16_t bit patterns; we decode via the
      // standard half-precision IEEE 754 algorithm.
      const uint16_t *p = tensor->GetTensorMutableData<uint16_t>();
      std::vector<float> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) {
        uint16_t h = p[i];
        // Decompose sign | exponent | mantissa
        uint32_t sign     = static_cast<uint32_t>(h >> 15) << 31;
        uint32_t exponent = static_cast<uint32_t>((h >> 10) & 0x1F);
        uint32_t mantissa = static_cast<uint32_t>(h & 0x3FF);
        uint32_t bits;
        if (exponent == 0) {
          if (mantissa == 0) {
            bits = sign;  // ±0
          } else {
            // Denormal: normalise it
            exponent = 1;
            while (!(mantissa & 0x400)) { mantissa <<= 1; exponent--; }
            mantissa &= 0x3FF;
            bits = sign | ((exponent + (127 - 15)) << 23) | (mantissa << 13);
          }
        } else if (exponent == 31) {
          bits = sign | 0x7F800000 | (mantissa << 13);  // Inf or NaN
        } else {
          bits = sign | ((exponent + (127 - 15)) << 23) | (mantissa << 13);
        }
        float f;
        std::memcpy(&f, &bits, sizeof(f));
        vec.push_back(f);
      }
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "float64") {
      // Return as EncodableList of doubles (flutter::EncodableValue wraps double).
      const double *p = tensor->GetTensorMutableData<double>();
      flutter::EncodableList list;
      list.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++)
        list.push_back(flutter::EncodableValue(p[i]));
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(list);
    } else if (tensor_type == "int32") {
      int32_t *p = tensor->GetTensorMutableData<int32_t>();
      std::vector<int32_t> vec(p, p + elem_count);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "int64") {
      int64_t *p = tensor->GetTensorMutableData<int64_t>();
      std::vector<int64_t> vec(p, p + elem_count);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "int8") {
      // Widen to int32 — Dart has no Int8List on the method channel.
      const int8_t *p = tensor->GetTensorMutableData<int8_t>();
      std::vector<int32_t> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) vec.push_back(p[i]);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "int16") {
      // Widen to int32 — Dart has no Int16List on the method channel.
      const int16_t *p = tensor->GetTensorMutableData<int16_t>();
      std::vector<int32_t> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) vec.push_back(p[i]);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "uint8") {
      uint8_t *p = tensor->GetTensorMutableData<uint8_t>();
      std::vector<uint8_t> vec(p, p + elem_count);
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "uint16") {
      // Widen to int32 — Dart has no Uint16List on the method channel.
      const uint16_t *p = tensor->GetTensorMutableData<uint16_t>();
      std::vector<int32_t> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) vec.push_back(static_cast<int32_t>(p[i]));
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "uint32") {
      // Widen to int64 — avoids sign overflow vs int32.
      const uint32_t *p = tensor->GetTensorMutableData<uint32_t>();
      std::vector<int64_t> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) vec.push_back(static_cast<int64_t>(p[i]));
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "uint64") {
      // Widen to int64 (best-effort; values > INT64_MAX will wrap).
      const uint64_t *p = tensor->GetTensorMutableData<uint64_t>();
      std::vector<int64_t> vec;
      vec.reserve(elem_count);
      for (size_t i = 0; i < elem_count; i++) vec.push_back(static_cast<int64_t>(p[i]));
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(vec);
    } else if (tensor_type == "bool") {
      bool *p = tensor->GetTensorMutableData<bool>();
      flutter::EncodableList bool_list;
      for (size_t i = 0; i < elem_count; i++) {
        bool_list.push_back(flutter::EncodableValue(static_cast<bool>(p[i])));
      }
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(bool_list);
    } else if (tensor_type == "string") {
      flutter::EncodableList str_list;
      for (size_t i = 0; i < elem_count; i++) {
        str_list.push_back(flutter::EncodableValue(tensor->GetStringTensorElement(i)));
      }
      result[flutter::EncodableValue("data")] = flutter::EncodableValue(str_list);
    } else {
      throw std::runtime_error("Unsupported tensor type: " + tensor_type);
    }
  } catch (const Ort::Exception &e) {
    throw std::runtime_error(e.what());
  }

  return flutter::EncodableValue(result);
}

bool TensorManager::releaseTensor(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);

  auto tensor_it = tensors_.find(tensor_id);
  auto type_it = tensor_types_.find(tensor_id);
  auto shape_it = tensor_shapes_.find(tensor_id);
  auto buffer_it = tensor_data_buffers_.find(tensor_id);

  if (tensor_it == tensors_.end()) {
    return false;
  }

  // Remove tensor, type, shape, and buffer
  tensors_.erase(tensor_it);
  if (type_it != tensor_types_.end()) {
    tensor_types_.erase(type_it);
  }
  if (shape_it != tensor_shapes_.end()) {
    tensor_shapes_.erase(shape_it);
  }
  if (buffer_it != tensor_data_buffers_.end()) {
    tensor_data_buffers_.erase(buffer_it);
  }

  return true;
}

Ort::Value *TensorManager::getTensor(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);

  auto it = tensors_.find(tensor_id);
  if (it == tensors_.end()) {
    return nullptr;
  }

  return it->second.get();
}

void TensorManager::storeTensor(const std::string &tensor_id, Ort::Value &&tensor) {
  std::lock_guard<std::mutex> lock(mutex_);

  tensors_[tensor_id] = std::make_unique<Ort::Value>(std::move(tensor));
  try {
    Ort::TensorTypeAndShapeInfo info = tensors_[tensor_id]->GetTensorTypeAndShapeInfo();
    tensor_shapes_[tensor_id] = info.GetShape();
    tensor_types_[tensor_id]  = SessionManager::getElementTypeString(info.GetElementType());
  } catch (const std::exception &e) {
    // Non-tensor output (e.g. sequence/map): remove the partial entry to avoid
    // a dangling tensor with no type/shape metadata.
    tensors_.erase(tensor_id);
    std::cerr << "storeTensor: failed to read type/shape for '" << tensor_id
              << "': " << e.what() << std::endl;
    throw;
  }
}

std::string TensorManager::getTensorType(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);
  return tensor_types_.at(tensor_id);
}

std::vector<int64_t> TensorManager::getTensorShape(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);
  return tensor_shapes_.at(tensor_id);
}

std::string TensorManager::convertTensor(const std::string &tensor_id, const std::string &target_type) {

  std::lock_guard<std::mutex> lock(mutex_);

  // Check if the tensor exists
  auto tensor_it = tensors_.find(tensor_id);
  auto type_it = tensor_types_.find(tensor_id);
  auto shape_it = tensor_shapes_.find(tensor_id);

  if (tensor_it == tensors_.end() || type_it == tensor_types_.end() || shape_it == tensor_shapes_.end()) {
    throw std::runtime_error("Tensor not found");
  }
  const std::string &source_type = type_it->second;

  // If the target type is the same as the source type, just clone the tensor
  if (source_type == target_type) {

    // Clone the tensor (returns ClonedTensor with managed buffer)
    auto cloned = cloneTensorLocked(tensor_id);
    // Create a new tensor ID
    std::string new_tensor_id = generateTensorId();
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(cloned.value));
    if (!cloned.buffer.empty()) {
      tensor_data_buffers_[new_tensor_id] = std::move(cloned.buffer);
    }

    // Store the type and shape
    Ort::Value *tensor = tensor_it->second.get();
    Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
    std::vector<int64_t> shape = tensor_info.GetShape();
    tensor_types_[new_tensor_id] = source_type;
    tensor_shapes_[new_tensor_id] = shape;

    return new_tensor_id;
  }

  // Convert based on the source type
  if (source_type == "float32") {
    return convertFloat32To(tensor_id, target_type);
  } else if (source_type == "int32") {
    return convertInt32To(tensor_id, target_type);
  } else if (source_type == "int64") {
    return convertInt64To(tensor_id, target_type);
  } else if (source_type == "uint8") {
    return convertUint8To(tensor_id, target_type);
  } else if (source_type == "bool") {
    return convertBoolTo(tensor_id, target_type);
  }

  throw std::runtime_error("Unsupported type conversion: " + source_type + " to " + target_type);
}

std::string TensorManager::convertFloat32To(const std::string &tensor_id, const std::string &target_type) {
  // Get the tensor
  Ort::Value *tensor = tensors_[tensor_id].get();
  Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
  size_t elem_count = tensor_info.GetElementCount();
  std::vector<int64_t> shape = tensor_info.GetShape();
  float *data = tensor->GetTensorMutableData<float>();

  // Create a new tensor ID
  std::string new_tensor_id = generateTensorId();

  // Convert to the target type
  if (target_type == "int32") {
    // Convert float32 to int32
    std::vector<uint8_t> buffer(elem_count * sizeof(int32_t));
    int32_t *new_data = reinterpret_cast<int32_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      // Round float to int
      new_data[i] = static_cast<int32_t>(data[i] + (data[i] >= 0 ? 0.5f : -0.5f));
    }
    auto new_tensor = Ort::Value::CreateTensor<int32_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int64") {
    // Convert float32 to int64
    std::vector<uint8_t> buffer(elem_count * sizeof(int64_t));
    int64_t *new_data = reinterpret_cast<int64_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      // Round float to int64
      new_data[i] = static_cast<int64_t>(data[i] + (data[i] >= 0 ? 0.5f : -0.5f));
    }
    auto new_tensor = Ort::Value::CreateTensor<int64_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "uint8") {
    // Convert float32 to uint8
    std::vector<uint8_t> buffer(elem_count * sizeof(uint8_t));
    uint8_t *new_data = buffer.data();
    for (size_t i = 0; i < elem_count; i++) {
      // Clamp between 0 and 255
      float val = data[i] < 0 ? 0 : (data[i] > 255 ? 255 : data[i] + 0.5f);
      new_data[i] = static_cast<uint8_t>(val);
    }
    auto new_tensor = Ort::Value::CreateTensor<uint8_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "bool") {
    // Convert float32 to bool
    std::vector<uint8_t> buffer(elem_count * sizeof(bool));
    bool *new_data = reinterpret_cast<bool *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] != 0.0f;
    }
    auto new_tensor = Ort::Value::CreateTensor<bool>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else {
    throw std::runtime_error("Unsupported type: " + target_type);
  }

  // Store the shape
  tensor_shapes_[new_tensor_id] = shape;
  tensor_types_[new_tensor_id] = target_type;

  return new_tensor_id;
}

std::string TensorManager::convertInt32To(const std::string &tensor_id, const std::string &target_type) {
  // Get the tensor
  Ort::Value *tensor = tensors_[tensor_id].get();
  Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
  size_t elem_count = tensor_info.GetElementCount();
  std::vector<int64_t> shape = tensor_info.GetShape();
  int32_t *data = tensor->GetTensorMutableData<int32_t>();

  // Create a new tensor ID
  std::string new_tensor_id = generateTensorId();

  // Convert to the target type
  if (target_type == "float32") {
    // Convert int32 to float32
    std::vector<uint8_t> buffer(elem_count * sizeof(float));
    float *new_data = reinterpret_cast<float *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = static_cast<float>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<float>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int64") {
    // Convert int32 to int64
    std::vector<uint8_t> buffer(elem_count * sizeof(int64_t));
    int64_t *new_data = reinterpret_cast<int64_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = static_cast<int64_t>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<int64_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "uint8") {
    // Convert int32 to uint8
    std::vector<uint8_t> buffer(elem_count * sizeof(uint8_t));
    uint8_t *new_data = buffer.data();
    for (size_t i = 0; i < elem_count; i++) {
      // Clamp between 0 and 255
      int32_t val = data[i] < 0 ? 0 : (data[i] > 255 ? 255 : data[i]);
      new_data[i] = static_cast<uint8_t>(val);
    }
    auto new_tensor = Ort::Value::CreateTensor<uint8_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "bool") {
    // Convert int32 to bool
    std::vector<uint8_t> buffer(elem_count * sizeof(bool));
    bool *new_data = reinterpret_cast<bool *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] != 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<bool>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else {
    throw std::runtime_error("Unsupported type: " + target_type);
  }

  // Store the shape
  tensor_shapes_[new_tensor_id] = shape;
  tensor_types_[new_tensor_id] = target_type;

  return new_tensor_id;
}

std::string TensorManager::convertInt64To(const std::string &tensor_id, const std::string &target_type) {
  // Get the tensor
  Ort::Value *tensor = tensors_[tensor_id].get();
  Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
  size_t elem_count = tensor_info.GetElementCount();
  std::vector<int64_t> shape = tensor_info.GetShape();
  int64_t *data = tensor->GetTensorMutableData<int64_t>();

  // Create a new tensor ID
  std::string new_tensor_id = generateTensorId();

  // Convert to the target type
  if (target_type == "float32") {
    // Convert int64 to float32
    std::vector<uint8_t> buffer(elem_count * sizeof(float));
    float *new_data = reinterpret_cast<float *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      // Note: potential precision loss for large int64 values
      new_data[i] = static_cast<float>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<float>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int32") {
    // Convert int64 to int32
    std::vector<uint8_t> buffer(elem_count * sizeof(int32_t));
    int32_t *new_data = reinterpret_cast<int32_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      // Clamp to int32 range to prevent overflow
      int64_t val = data[i];
      if (val > INT32_MAX)
        val = INT32_MAX;
      if (val < INT32_MIN)
        val = INT32_MIN;
      new_data[i] = static_cast<int32_t>(val);
    }
    auto new_tensor = Ort::Value::CreateTensor<int32_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "uint8") {
    // Convert int64 to uint8
    std::vector<uint8_t> buffer(elem_count * sizeof(uint8_t));
    uint8_t *new_data = buffer.data();
    for (size_t i = 0; i < elem_count; i++) {
      // Clamp between 0 and 255
      int64_t val = data[i] < 0 ? 0 : (data[i] > 255 ? 255 : data[i]);
      new_data[i] = static_cast<uint8_t>(val);
    }
    auto new_tensor = Ort::Value::CreateTensor<uint8_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "bool") {
    // Convert int64 to bool
    std::vector<uint8_t> buffer(elem_count * sizeof(bool));
    bool *new_data = reinterpret_cast<bool *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] != 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<bool>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else {
    throw std::runtime_error("Unsupported type: " + target_type);
  }

  // Store the shape
  tensor_shapes_[new_tensor_id] = shape;
  tensor_types_[new_tensor_id] = target_type;

  return new_tensor_id;
}

std::string TensorManager::convertUint8To(const std::string &tensor_id, const std::string &target_type) {
  // Get the tensor
  Ort::Value *tensor = tensors_[tensor_id].get();
  Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
  size_t elem_count = tensor_info.GetElementCount();
  std::vector<int64_t> shape = tensor_info.GetShape();
  uint8_t *data = tensor->GetTensorMutableData<uint8_t>();

  // Create a new tensor ID
  std::string new_tensor_id = generateTensorId();

  // Convert to the target type
  if (target_type == "float32") {
    // Convert uint8 to float32
    std::vector<uint8_t> buffer(elem_count * sizeof(float));
    float *new_data = reinterpret_cast<float *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = static_cast<float>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<float>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int32") {
    // Convert uint8 to int32
    std::vector<uint8_t> buffer(elem_count * sizeof(int32_t));
    int32_t *new_data = reinterpret_cast<int32_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = static_cast<int32_t>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<int32_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int64") {
    // Convert uint8 to int64
    std::vector<uint8_t> buffer(elem_count * sizeof(int64_t));
    int64_t *new_data = reinterpret_cast<int64_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = static_cast<int64_t>(data[i]);
    }
    auto new_tensor = Ort::Value::CreateTensor<int64_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "bool") {
    // Convert uint8 to bool
    std::vector<uint8_t> buffer(elem_count * sizeof(bool));
    bool *new_data = reinterpret_cast<bool *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] != 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<bool>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else {
    throw std::runtime_error("Unsupported type: " + target_type);
  }

  // Store the shape
  tensor_shapes_[new_tensor_id] = shape;
  tensor_types_[new_tensor_id] = target_type;

  return new_tensor_id;
}

std::string TensorManager::convertBoolTo(const std::string &tensor_id, const std::string &target_type) {
  // Get the tensor
  Ort::Value *tensor = tensors_[tensor_id].get();
  Ort::TensorTypeAndShapeInfo tensor_info = tensor->GetTensorTypeAndShapeInfo();
  size_t elem_count = tensor_info.GetElementCount();
  std::vector<int64_t> shape = tensor_info.GetShape();
  bool *data = tensor->GetTensorMutableData<bool>();

  // Create a new tensor ID
  std::string new_tensor_id = generateTensorId();

  // Convert to the target type
  if (target_type == "float32") {
    // Convert bool to float32
    std::vector<uint8_t> buffer(elem_count * sizeof(float));
    float *new_data = reinterpret_cast<float *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] ? 1.0f : 0.0f;
    }
    auto new_tensor = Ort::Value::CreateTensor<float>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int32") {
    // Convert bool to int32
    std::vector<uint8_t> buffer(elem_count * sizeof(int32_t));
    int32_t *new_data = reinterpret_cast<int32_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] ? 1 : 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<int32_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "int64") {
    // Convert bool to int64
    std::vector<uint8_t> buffer(elem_count * sizeof(int64_t));
    int64_t *new_data = reinterpret_cast<int64_t *>(buffer.data());
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] ? 1 : 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<int64_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else if (target_type == "uint8") {
    // Convert bool to uint8
    std::vector<uint8_t> buffer(elem_count * sizeof(uint8_t));
    uint8_t *new_data = buffer.data();
    for (size_t i = 0; i < elem_count; i++) {
      new_data[i] = data[i] ? 1 : 0;
    }
    auto new_tensor = Ort::Value::CreateTensor<uint8_t>(memory_info_, new_data, elem_count, shape.data(), shape.size());
    tensors_[new_tensor_id] = std::make_unique<Ort::Value>(std::move(new_tensor));
    tensor_data_buffers_[new_tensor_id] = std::move(buffer);
  } else {
    throw std::runtime_error("Unsupported type: " + target_type);
  }

  // Store the shape
  tensor_shapes_[new_tensor_id] = shape;
  tensor_types_[new_tensor_id] = target_type;

  return new_tensor_id;
}

ClonedTensor TensorManager::cloneTensor(const std::string &tensor_id) {
  std::lock_guard<std::mutex> lock(mutex_);

  return cloneTensorLocked(tensor_id);
}

ClonedTensor TensorManager::cloneTensorLocked(const std::string &tensor_id) {
  // Find the tensor
  auto tensor_it = tensors_.find(tensor_id);
  auto type_it = tensor_types_.find(tensor_id);
  auto shape_it = tensor_shapes_.find(tensor_id);

  if (tensor_it == tensors_.end() || type_it == tensor_types_.end() || shape_it == tensor_shapes_.end()) {
    throw std::runtime_error("Tensor not found: " + tensor_id);
  }

  Ort::Value *tensor_ptr = tensor_it->second.get();
  const std::string &tensor_type = type_it->second;
  const std::vector<int64_t> &shape = shape_it->second;

  // Get tensor info
  Ort::TensorTypeAndShapeInfo tensor_info = tensor_ptr->GetTensorTypeAndShapeInfo();
  size_t element_count = tensor_info.GetElementCount();

  // Create a new tensor with the same data as the original, backed by a managed buffer
  if (tensor_type == "float32") {
    float *data = tensor_ptr->GetTensorMutableData<float>();
    std::vector<uint8_t> buffer(element_count * sizeof(float));
    std::memcpy(buffer.data(), data, element_count * sizeof(float));
    float *new_data = reinterpret_cast<float *>(buffer.data());

    ClonedTensor result;
    result.value = Ort::Value::CreateTensor<float>(memory_info_, new_data, element_count, shape.data(), shape.size());
    result.buffer = std::move(buffer);
    return result;
  } else if (tensor_type == "int32") {
    int32_t *data = tensor_ptr->GetTensorMutableData<int32_t>();
    std::vector<uint8_t> buffer(element_count * sizeof(int32_t));
    std::memcpy(buffer.data(), data, element_count * sizeof(int32_t));
    int32_t *new_data = reinterpret_cast<int32_t *>(buffer.data());

    ClonedTensor result;
    result.value = Ort::Value::CreateTensor<int32_t>(memory_info_, new_data, element_count, shape.data(), shape.size());
    result.buffer = std::move(buffer);
    return result;
  } else if (tensor_type == "int64") {
    int64_t *data = tensor_ptr->GetTensorMutableData<int64_t>();
    std::vector<uint8_t> buffer(element_count * sizeof(int64_t));
    std::memcpy(buffer.data(), data, element_count * sizeof(int64_t));
    int64_t *new_data = reinterpret_cast<int64_t *>(buffer.data());

    ClonedTensor result;
    result.value = Ort::Value::CreateTensor<int64_t>(memory_info_, new_data, element_count, shape.data(), shape.size());
    result.buffer = std::move(buffer);
    return result;
  } else if (tensor_type == "uint8") {
    uint8_t *data = tensor_ptr->GetTensorMutableData<uint8_t>();
    std::vector<uint8_t> buffer(element_count * sizeof(uint8_t));
    std::memcpy(buffer.data(), data, element_count * sizeof(uint8_t));

    ClonedTensor result;
    result.value =
        Ort::Value::CreateTensor<uint8_t>(memory_info_, buffer.data(), element_count, shape.data(), shape.size());
    result.buffer = std::move(buffer);
    return result;
  } else if (tensor_type == "bool") {
    bool *data = tensor_ptr->GetTensorMutableData<bool>();
    std::vector<uint8_t> buffer(element_count * sizeof(bool));
    std::memcpy(buffer.data(), data, element_count * sizeof(bool));
    bool *new_data = reinterpret_cast<bool *>(buffer.data());

    ClonedTensor result;
    result.value = Ort::Value::CreateTensor<bool>(memory_info_, new_data, element_count, shape.data(), shape.size());
    result.buffer = std::move(buffer);
    return result;
  } else if (tensor_type == "string") {
    // Extract strings and re-fill a new ORT string tensor via the ORT allocator.
    std::vector<std::string> data_vec;
    data_vec.reserve(element_count);
    for (size_t i = 0; i < element_count; i++) {
      data_vec.push_back(tensor_ptr->GetStringTensorElement(i));
    }

    // Use a vector of pointers backed by data_vec — exception-safe, no manual delete[].
    std::vector<const char*> ptrs(data_vec.size());
    for (size_t i = 0; i < data_vec.size(); i++) ptrs[i] = data_vec[i].c_str();
    OrtAllocator *allocator = nullptr;
    Ort::ThrowOnError(Ort::GetApi().GetAllocatorWithDefaultOptions(&allocator));
    auto new_tensor =
        Ort::Value::CreateTensor(allocator, shape.data(), shape.size(), ONNX_TENSOR_ELEMENT_DATA_TYPE_STRING);
    Ort::ThrowOnError(Ort::GetApi().FillStringTensor(new_tensor, ptrs.data(), data_vec.size()));

    // String tensors use ORT's allocator, no external buffer needed
    ClonedTensor result;
    result.value = std::move(new_tensor);
    return result;
  } else {
    throw std::runtime_error("Unsupported tensor type: " + tensor_type);
  }
}
