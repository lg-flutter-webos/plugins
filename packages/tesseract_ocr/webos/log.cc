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
    fd = ::open("/tmp/tesseract_ocr_webos.log", O_WRONLY | O_CREAT | O_TRUNC, 0644);
  std::string line = std::string(tag) + " " + msg + "\n";
  ::write(fd, line.c_str(), line.size());
}

Log::LogCb Log::logCb_ = defaultLogCb;

void Log::init() {
  static PmLogContext ctx = nullptr;
  if (ctx) return;
  PmLogGetContext("tesseract_ocr", &ctx);
  addLogListener([](uint32_t level, const char* tag, const char* msg) {
    // Embed tag in message body so it's visible in the log line.
    // PmLog MSGID must be uppercase A-Z/0-9/underscore, max 31 chars.
    std::string full = std::string(tag) + " " + msg;
    if (level <= Log::kDebug)      PmLogDebug(ctx, "TESS_DBG", 0, "%s", full.c_str());
    else if (level == Log::kInfo)  PmLogInfo(ctx, "TESS_INFO", 0, "%s", full.c_str());
    else if (level == Log::kWarn)  PmLogWarning(ctx, "TESS_WARN", 0, "%s", full.c_str());
    else                           PmLogError(ctx, "TESS_ERR", 0, "%s", full.c_str());
  });
}

void Log::addLogListener(LogCb listener) { logCb_ = listener; }

Log::Log(uint32_t level, const std::string& tag)
    : level_(level), tag_(tag) {}

Log::~Log() {
  init();
  logCb_(level_, tag_.c_str(), out_.str().c_str());
}
