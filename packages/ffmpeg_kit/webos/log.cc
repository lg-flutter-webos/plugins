// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0

#include <fcntl.h>
#include <unistd.h>
#include <string>

#include <PmLogLib.h>
#include "log.h"

static void defaultLogCb(uint32_t level, const char* tag, const char* msg) {
  (void)level;
  static int fd = 0;
  if (fd == 0)
    fd = ::open("/tmp/ffmpeg_kit_webos.log", O_WRONLY | O_CREAT | O_TRUNC, 0644);
  std::string line = std::string(tag) + " " + msg + "\n";
  ::write(fd, line.c_str(), line.size());
}

Log::LogCb Log::logCb_ = defaultLogCb;

void Log::init() {
  static PmLogContext ctx = nullptr;
  if (ctx) return;
  ctx = PmLogGetContextInline("ffmpeg_kit_webos");
  addLogListener([](uint32_t level, const char* tag, const char* msg) {
    if (level <= Log::kDebug)       PmLogDebug(ctx, tag, 0, "%s", msg);
    else if (level == Log::kInfo)   PmLogInfo(ctx, tag, 0, "%s", msg);
    else if (level == Log::kWarn)   PmLogWarning(ctx, tag, 0, "%s", msg);
    else                            PmLogError(ctx, tag, 0, "%s", msg);
  });
}

void Log::addLogListener(LogCb listener) { logCb_ = listener; }

Log::Log(uint32_t level, const std::string& tag)
    : level_(level), tag_(tag) {}

Log::~Log() {
  init();
  logCb_(level_, tag_.c_str(), out_.str().c_str());
}
