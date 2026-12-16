// SPDX-FileCopyrightText: Copyright 2024 LG Electronics Inc.
// SPDX-License-Identifier: Apache-2.0
//
// OpenCV 4.9 compatibility shim for dartcv/core/logging.cpp.
//
// cv::utils::logging::internal::replaceWriteLogMessage[Ex] was added in
// OpenCV 4.12.  On 4.9 we store the callback so dartcv's own log calls
// route through it; the OpenCV internal hook is silently omitted.
//
// All other functions are verbatim from upstream dartcv4 v2.3.x.

/* Created by Abdelaziz Mahdy. Licensed: Apache 2.0 license. Copyright (c) 2024 Abdelaziz Mahdy. */
#include "dartcv/core/logging.h"
#include <opencv2/core/utils/logger.hpp>

CvStatus* setLogLevel(int logLevel) {
    BEGIN_WRAP
    cv::utils::logging::setLogLevel(static_cast<cv::utils::logging::LogLevel>(logLevel));
    END_WRAP
}

CvStatus* getLogLevel(int* logLevel) {
    BEGIN_WRAP
    *logLevel = static_cast<int>(cv::utils::logging::getLogLevel());
    END_WRAP
}

void writeLogMessage(int logLevel, const char* message) {
    cv::utils::logging::internal::writeLogMessage(
        static_cast<cv::utils::logging::LogLevel>(logLevel), message);
}

void writeLogMessageEx(
    int logLevel, const char* tag, const char* file, int line, const char* func, const char* message
) {
    cv::utils::logging::internal::writeLogMessageEx(
        static_cast<cv::utils::logging::LogLevel>(logLevel), tag, file, line, func, message);
}

void setLogCallbackEx(LogCallbackEx callback) { logCallbackEx = callback; }
LogCallbackEx getLogCallbackEx() { return logCallbackEx; }

void setLogCallback(LogCallback callback) { logCallback = callback; }
LogCallback getLogCallback() { return logCallback; }

void LogCallbackExProxy(
    cv::utils::logging::LogLevel logLevel,
    const char* tag, const char* file, int line, const char* func, const char* message
) {
    if (logCallbackEx == nullptr) return;
    logCallbackEx(
        static_cast<int>(logLevel),
        tag,  strlen(tag),
        file, strlen(file),
        line,
        func, strlen(func),
        message, strlen(message));
}

// OpenCV 4.9 compat: replaceWriteLogMessageEx added in 4.12.
// Store the callback locally; OpenCV's internal hook is unavailable.
CvStatus* replaceWriteLogMessageEx(LogCallbackEx callback) {
    BEGIN_WRAP
    logCallbackEx = callback;
    END_WRAP
}

void logCallbackProxy(cv::utils::logging::LogLevel logLevel, const char* message) {
    if (logCallback != nullptr) {
        logCallback(logLevel, message, strlen(message));
    }
}

// OpenCV 4.9 compat: replaceWriteLogMessage added in 4.12.
CvStatus* replaceWriteLogMessage(LogCallback callback) {
    BEGIN_WRAP
    logCallback = callback;
    END_WRAP
}
