#include <stdint.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <mach-o/dyld.h>

#if defined(__has_include)
#if __has_include(<ptrauth.h>)
#include <ptrauth.h>
#define HAS_PTRAUTH 1
#endif
#endif

static uintptr_t StripPacAddr(uintptr_t addr) {
    if (!addr) return 0;
#if defined(__arm64e__) && defined(HAS_PTRAUTH)
    return (uintptr_t)ptrauth_strip((void*)addr, ptrauth_key_asia);
#elif defined(__arm64e__)
    return addr & 0x0000000FFFFFFFFFULL;
#else
    return addr;
#endif
}

static bool GetImageSlideAndHeader(const char* targetName, uintptr_t* outSlide, uintptr_t* outHeader) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char* name = _dyld_get_image_name(i);
        if (name && strstr(name, targetName) != nullptr) {
            if (outSlide)  *outSlide  = (uintptr_t)_dyld_get_image_vmaddr_slide(i);
            if (outHeader) *outHeader = (uintptr_t)_dyld_get_image_header(i);
            return true;
        }
    }
    return false;
}

static void AppendVTableLog(const char* fmt, ...) {
    const char* home = getenv("HOME");
    char path[512];
    if (home && home[0] != '\0') {
        snprintf(path, sizeof(path), "%s/Documents/offsets_log.txt", home);
    } else {
        snprintf(path, sizeof(path), "/tmp/offsets_log.txt");
    }

    FILE* fp = fopen(path, "a");
    if (!fp) return;

    va_list args;
    va_start(args, fmt);
    vfprintf(fp, fmt, args);
    fprintf(fp, "\n");
    va_end(args);

    fflush(fp);
    fclose(fp);
}


// Safe pointer helpers (replace with your own Mach VM/read checks if needed)
static inline bool IsValidPtrop(uintptr_t addr) {
    return addr >= 0x100000000ULL && addr <= 0x2000000000ULL;
}

template <typename T>
static inline bool SafeRead(uintptr_t addr, T& out) {
    if (!IsValidPtrop(addr)) return false;
    memcpy(&out, reinterpret_cast<const void*>(addr), sizeof(T));
    return true;
}


// Sandbox-safe path: <HOME>/Documents/offsets_log.txt
static const char* GetLogFilePath() {
    static char path[512] = {0};
    if (path[0] != '\0') return path;

    const char* home = getenv("HOME");
    if (!home || home[0] == '\0') {
        snprintf(path, sizeof(path), "/tmp/offsets_log.txt");
        return path;
    }

    snprintf(path, sizeof(path), "%s/Documents/offsets_log.txt", home);
    return path;
}

void WriteLogToTxt(const char* format, ...) {
    FILE* fp = fopen(GetLogFilePath(), "a");
    if (!fp) return;

    va_list args;
    va_start(args, format);
    vfprintf(fp, format, args);
    fprintf(fp, "\n");
    va_end(args);

    fflush(fp);
    fclose(fp);
}

void LogFuncAddrByOffset(uintptr_t ClassAddr, int32_t index, const char *FuncName)
{
    if (!ClassAddr) return;

    uintptr_t ClassVTableAddr = 0;
    if (!SafeRead(ClassAddr, ClassVTableAddr) || !IsValidPtrop(ClassVTableAddr)) return;

    uintptr_t RawFuncAddr = 0;
    if (!SafeRead(ClassVTableAddr + static_cast<uintptr_t>(index), RawFuncAddr) || !RawFuncAddr) return;

    uintptr_t FuncAddr = StripPacAddr(RawFuncAddr);

    uintptr_t slide = 0, header = 0;
    GetImageSlideAndHeader("ShadowTrackerExtra", &slide, &header);
    if (!header) return;

    uintptr_t Offset = FuncAddr - header;
    if (Offset != 0)
    {
        WriteLogToTxt("Func Name : %s | Index : 0x%x | Offset : 0x%llx",
                      FuncName,
                      index,
                      (unsigned long long)Offset);
    }
}




