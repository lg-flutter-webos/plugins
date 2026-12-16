// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: BSD-3-Clause

#include "log.h"

#include <fcntl.h>
#include <unistd.h>
#include <string>

#include <PmLogLib.h>

// Fallback before PmLog context initialises; writes to /tmp/.
static void defaultLogCb(uint32_t /*level*/, const char* tag, const char* msg) {
  static int fd = 0;
  if (fd == 0) {
    fd = ::open("/tmp/network_info_plus_webos.log",
                O_WRONLY | O_CREAT | O_TRUNC, 0644);
  }
  std::string line = tag;
  line += " ";
  line += msg;
  line += "\n";
  ::write(fd, line.c_str(), line.size());
}

Log::LogCb Log::logCb_ = defaultLogCb;

void Log::init() {
  static PmLogContext context = nullptr;
  if (context) return;

  context = PmLogGetContextInline("network_info_plus_webos");

  Log::addLogListener([](uint32_t level, const char* tag, const char* msg) {
    if (level == Log::kVerbose || level == Log::kDebug) {
      PmLogDebug(context, tag, 0, "%s", msg);
    } else if (level == Log::kInfo) {
      PmLogInfo(context, tag, 0, "%s", msg);
    } else if (level == Log::kWarn) {
      PmLogWarning(context, tag, 0, "%s", msg);
    } else if (level == Log::kError) {
      PmLogError(context, tag, 0, "%s", msg);
    } else {
      PmLogCritical(context, tag, 0, "%s", msg);
    }
  });
}

void Log::addLogListener(LogCb cb) {
  logCb_ = cb;
}

Log::Log(uint32_t level, const std::string& tag)
    : level_(level), tag_(tag) {}

Log::~Log() {
  init();
  logCb_(level_, tag_.c_str(), out_.str().c_str());
}
