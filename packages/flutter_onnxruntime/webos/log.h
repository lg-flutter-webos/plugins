// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// webOS PmLog wrapper for flutter_onnxruntime_webos.
// Mirrors the pattern used by network_info_plus_webos and connectivity_plus_webos.
//
// Usage:
//   #define TAG "MyTag"
//   LogInfo(TAG)  << "session created id=" << session_id;
//   LogDebug(TAG) << "tensor shape=" << shape[0] << "x" << shape[1];
//   LogError(TAG) << "ORT failed: " << e.what();
//
// View on TV:
//   PmLogCtl set flutter_onnxruntime_webos debug

#ifndef FLUTTER_ONNXRUNTIME_WEBOS_LOG_H_
#define FLUTTER_ONNXRUNTIME_WEBOS_LOG_H_

#include <cstdint>
#include <sstream>
#include <string>

class Log {
 public:
  static constexpr uint32_t kVerbose = 1;
  static constexpr uint32_t kDebug   = 2;
  static constexpr uint32_t kInfo    = 3;
  static constexpr uint32_t kWarn    = 4;
  static constexpr uint32_t kError   = 5;

  // Aliases kept for call-site compatibility with other plugins.
  static constexpr uint32_t VERBOSE = kVerbose;
  static constexpr uint32_t DEBUG   = kDebug;
  static constexpr uint32_t INFO    = kInfo;
  static constexpr uint32_t WARN    = kWarn;
  static constexpr uint32_t ERROR   = kError;

  template <typename T>
  Log& operator<<(const T& value) {
    out_ << value;
    return *this;
  }

 protected:
  Log(uint32_t level, const std::string& tag);
  virtual ~Log();

 private:
  typedef void (*LogCb)(uint32_t level, const char* tag, const char* msg);

  static void  init();
  static void  addLogListener(LogCb cb);
  static LogCb logCb_;

  uint32_t           level_;
  std::string        tag_;
  std::ostringstream out_;
};

class LogVerbose : public Log {
 public:
  explicit LogVerbose(const std::string& tag) : Log(kVerbose, tag) {}
  ~LogVerbose() override = default;
};

class LogDebug : public Log {
 public:
  explicit LogDebug(const std::string& tag) : Log(kDebug, tag) {}
  ~LogDebug() override = default;
};

class LogInfo : public Log {
 public:
  explicit LogInfo(const std::string& tag) : Log(kInfo, tag) {}
  ~LogInfo() override = default;
};

class LogWarn : public Log {
 public:
  explicit LogWarn(const std::string& tag) : Log(kWarn, tag) {}
  ~LogWarn() override = default;
};

class LogError : public Log {
 public:
  explicit LogError(const std::string& tag) : Log(kError, tag) {}
  ~LogError() override = default;
};

#endif  // FLUTTER_ONNXRUNTIME_WEBOS_LOG_H_
