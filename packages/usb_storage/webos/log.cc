// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "log.h"

#include <fcntl.h>
#include <stdarg.h>
#include <unistd.h>

#include <chrono>
#include <string>

#include <PmLogLib.h>

// Temporary fallback logger used before PmLog initialization.
// Writes early startup logs to a fixed file in /tmp so they are not lost.
static void defaultLogCb(uint32_t logLevel, const char* tag, const char* msg) {
  (void)logLevel;
  static int fd = 0;
  if (fd == 0) {
    fd = ::open("/tmp/flutter_usb_storage_webos.log",
                O_WRONLY | O_CREAT | O_TRUNC, 0644);
  }
  std::string str = tag;
  str += " ";
  str += msg;
  str += "\n";
  ::write(fd, str.c_str(), str.length());
}

Log::LogCb Log::logCb_ = defaultLogCb;

// Initialize PmLog context and replace the fallback file-based logger.
// Safe to call multiple times — initialization is guarded by a static local.
void Log::init() {
  static PmLogContext context = nullptr;
  if (context) {
    return;
  }
  context = PmLogGetContextInline("flutter_usb_storage_webos");
  Log::addLogListener(
      [](uint32_t logLevel, const char* tag, const char* msg) {
        if (logLevel == Log::VERBOSE || logLevel == Log::DEBUG) {
          PmLogDebug(context, tag, 0, "%s", msg);
        } else if (logLevel == Log::INFO) {
          PmLogInfo(context, tag, 0, "%s", msg);
        } else if (logLevel == Log::WARN) {
          PmLogWarning(context, tag, 0, "%s", msg);
        } else if (logLevel == Log::ERROR) {
          PmLogError(context, tag, 0, "%s", msg);
        } else {
          PmLogCritical(context, tag, 0, "%s", msg);
        }
      });
}

void Log::addLogListener(LogCb listener) {
  logCb_ = listener;
}

Log::Log(uint32_t logLevel, const std::string& tag)
    : level_(logLevel), tag_(tag) {}

Log::~Log() {
  init();
  logCb_(level_, tag_.c_str(), out_.str().c_str());
}
