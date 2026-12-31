//
//  Logger.h
//
//  Created by MJ (Ruit) on 1/1/19.
//  iOS version: messages go to os_log (Console.app and the Xcode console)
//  instead of Android logcat. The macros and the LogType values are unchanged.
//

#ifndef Logger_h
#define Logger_h

#include <cstdarg>
#include <cstdio>
#include <os/log.h>

#include "obfuscate.h"

// Same values as the Android log priorities, so code that uses these names keeps working.
enum LogType {
    oDEBUG = 3,
    oERROR = 6,
    oINFO  = 4,
    oWARN  = 5
};

#define TAG OBFUSCATE("@cheatbot_owner")

// Formats the message and writes it to the unified logging system.
__attribute__((format(printf, 3, 4)))
static inline void NIKALogPrint(int type, const char *tag, const char *fmt, ...) {
    char message[1024];

    va_list args;
    va_start(args, fmt);
    vsnprintf(message, sizeof(message), fmt, args);
    va_end(args);

    switch (type) {
        case oDEBUG:
            os_log_debug(OS_LOG_DEFAULT, "[%{public}s] %{public}s", tag, message);
            break;
        case oINFO:
            os_log_info(OS_LOG_DEFAULT, "[%{public}s] %{public}s", tag, message);
            break;
        case oERROR:
            os_log_error(OS_LOG_DEFAULT, "[%{public}s] %{public}s", tag, message);
            break;
        default:
            os_log(OS_LOG_DEFAULT, "[%{public}s] %{public}s", tag, message);
            break;
    }
}

#define LOGD(...) ((void)NIKALogPrint(oDEBUG, TAG, __VA_ARGS__))
#define LOGE(...) ((void)NIKALogPrint(oERROR, TAG, __VA_ARGS__))
#define LOGI(...) ((void)NIKALogPrint(oINFO,  TAG, __VA_ARGS__))
#define LOGW(...) ((void)NIKALogPrint(oWARN,  TAG, __VA_ARGS__))

#endif /* Logger_h */
