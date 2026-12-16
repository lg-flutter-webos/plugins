#include "zxcommon.h"
#include <stdio.h>
#include <stdarg.h>
#include <algorithm>
#include <atomic>

// Atomic so concurrent calls to setLogEnabled / isLoggingEnabled / platform_log
// from different threads do not constitute a C++11 data race.
static std::atomic<bool> isLogEnabled{false};

void setLoggingEnabled(bool enabled)
{
        isLogEnabled.store(enabled, std::memory_order_relaxed);
}

bool isLoggingEnabled()
{
        return isLogEnabled.load(std::memory_order_relaxed);
}

void platform_log(const char* fmt, ...)
{
        if (isLogEnabled.load(std::memory_order_relaxed))
        {
                va_list args;
                va_start(args, fmt);
#ifdef __ANDROID__
                __android_log_vprint(ANDROID_LOG_VERBOSE, "ndk", fmt, args);
#elif defined(IS_WIN32)
                char* buf = new char[4096];
                std::fill_n(buf, 4096, '\0');
                _vsprintf_p(buf, 4096, fmt, args);
                OutputDebugStringA(buf);
                delete[] buf;
#else
                // NOTE: vfprintf acquires the stdio lock and is NOT async-signal-safe.
                // Do not call platform_log from a signal handler — it can deadlock
                // if a signal interrupts a decode in progress on webOS (watchdog SIGALRM).
                vfprintf(stderr, fmt, args);
#endif
                va_end(args);
        }
}
