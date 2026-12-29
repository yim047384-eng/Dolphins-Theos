
/*#include <vector>
#include <string>
#include <sstream>
#include <algorithm>
#include <cctype>
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <cstdint>
#include <limits.h>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <mach/vm_map.h>
#include <libkern/OSCacheControl.h>
#include <sys/mman.h>
#include <unistd.h>
#include <dlfcn.h>
#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#endif

#define LOGI(...) do { fputs("[MOD][I] ", stderr); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } while (0)
#define LOGE(...) do { fputs("[MOD][E] ", stderr); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } while (0)
#elif defined(__ANDROID__)
#include <android/log.h>
#define LOG_TAG "ModMenu"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO,  LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)
#endif

#ifndef OBFUSCATE
#define OBFUSCATE(x) (x)
#endif

#ifndef ALLOW_NONJB_BYTE_PATCH
#define ALLOW_NONJB_BYTE_PATCH 1
#endif

// ---- Self-contained MemoryPatch (no external KittyMemory files needed) ----
class MemoryPatch {
public:
    MemoryPatch() = default;

    MemoryPatch(uintptr_t addr, const std::string &hexBytes)
        : address_(addr), valid_(false), applied_(false) {
        patchBytes_ = parseHex(hexBytes);
        if (!address_ || patchBytes_.empty()) return;

        origBytes_.resize(patchBytes_.size());
        if (!safeRead(address_, origBytes_.data(), origBytes_.size())) {
            origBytes_.clear();
            patchBytes_.clear();
            return;
        }
        valid_ = true;
    }

    bool isValid() const { return valid_; }
    uintptr_t getAddress() const { return address_; }
    size_t getPatchSize() const { return patchBytes_.size(); }

    bool Modify() {
        if (!valid_) return false;
        if (!safeWriteNonJailbreak(address_, patchBytes_.data(), patchBytes_.size())) return false;
        applied_ = true;
        return true;
    }

    bool Restore() {
        if (!valid_ || origBytes_.empty()) return false;
        if (!safeWriteNonJailbreak(address_, origBytes_.data(), origBytes_.size())) return false;
        applied_ = false;
        return true;
    }

private:
    uintptr_t address_ = 0;
    std::vector<uint8_t> origBytes_;
    std::vector<uint8_t> patchBytes_;
    bool valid_ = false;
    bool applied_ = false;

    static std::vector<uint8_t> parseHex(const std::string &hex) {
        std::vector<uint8_t> out;
        std::string clean;
        clean.reserve(hex.size());

        for (unsigned char c : hex) {
            if (std::isxdigit(c)) clean.push_back((char)c);
        }
        if (clean.empty() || (clean.size() % 2) != 0) return out;

        for (size_t i = 0; i < clean.size(); i += 2) {
            char byteStr[3] = { clean[i], clean[i + 1], '\0' };
            out.push_back((uint8_t)std::strtoul(byteStr, nullptr, 16));
        }
        return out;
    }

    static bool safeRead(uintptr_t addr, void *dst, size_t len) {
#if defined(__APPLE__)
        vm_size_t outSize = 0;
        kern_return_t kr = vm_read_overwrite(
            mach_task_self(),
            (vm_address_t)addr,
            (vm_size_t)len,
            (vm_address_t)dst,
            &outSize
        );
        return kr == KERN_SUCCESS && outSize == len;
#else
        std::memcpy(dst, (const void *)addr, len);
        return true;
#endif
    }

    static bool safeWriteNonJailbreak(uintptr_t addr, const void *src, size_t len) {
#if defined(__APPLE__)
        vm_size_t pageSize = (vm_size_t)getpagesize();
        vm_address_t pageStart = (vm_address_t)(addr & ~(pageSize - 1));
        vm_size_t span = (vm_size_t)((((addr + len) + pageSize - 1) & ~(pageSize - 1)) - pageStart);

        // 1) Direct writable region (e.g. __DATA / heap)
        kern_return_t kr = vm_protect(mach_task_self(), pageStart, span, false,
                                      VM_PROT_READ | VM_PROT_WRITE);
        if (kr == KERN_SUCCESS) {
            std::memcpy((void *)addr, src, len);
            sys_icache_invalidate((void *)addr, len);
            return true;
        }

        // 2) Remap attempt for iOS SDK (no VM_FLAGS_OVERWRITE; modern PPL may still reject)
        vm_address_t target = 0;
        vm_prot_t curProt = 0, maxProt = 0;
        kr = vm_remap(
            mach_task_self(),
            &target,
            span,
            0,
            VM_FLAGS_ANYWHERE,
            mach_task_self(),
            pageStart,
            true,
            &curProt,
            &maxProt,
            VM_INHERIT_NONE
        );
        if (kr != KERN_SUCCESS) {
            LOGE("Non-jailbreak patch blocked at 0x%llx (kr=%d)", (unsigned long long)addr, kr);
            return false;
        }

        kr = vm_protect(mach_task_self(), target, span, false,
                        VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        if (kr != KERN_SUCCESS) {
            vm_deallocate(mach_task_self(), target, span);
            return false;
        }

        uintptr_t dstOffset = addr - (uintptr_t)pageStart;
        std::memcpy((void *)((uintptr_t)target + dstOffset), src, len);

        vm_protect(mach_task_self(), target, span, false,
                     VM_PROT_READ | VM_PROT_EXECUTE);
        sys_icache_invalidate((void *)((uintptr_t)target + dstOffset), len);

        // Verify original address bytes if writable/remapped; warn if unchanged
        uint8_t check[8] = {0};
        size_t checkLen = len < sizeof(check) ? len : sizeof(check);
        if (safeRead(addr, check, checkLen) && std::memcmp(check, src, checkLen) != 0) {
            LOGE("Patch at 0x%llx remapped to shadow 0x%llx (original __TEXT still untouched)",
                 (unsigned long long)addr, (unsigned long long)(target + dstOffset));
        }
        return true;
#else
        std::memcpy((void *)addr, src, len);
        return true;
#endif
    }
};

// ---- Self-contained KittyMemory Mach-O resolver ----
namespace KittyMemory {
    static inline uintptr_t getAbsoluteAddress(const char *fileName, uintptr_t address) {
#if defined(__APPLE__)
        uint32_t count = _dyld_image_count();
        for (uint32_t i = 0; i < count; i++) {
            const char *imgName = _dyld_get_image_name(i);
            if (!imgName) continue;
            if (!fileName || !*fileName || std::strstr(imgName, fileName) != nullptr) {
                const mach_header *hdr = _dyld_get_image_header(i);
                if (!hdr) return 0;

                uintptr_t base = (uintptr_t)hdr;
                uintptr_t rel = address;
                if (rel >= 0x100000000ULL) {
                    rel -= 0x100000000ULL;
                }
                return base + rel;
            }
        }
        return 0;
#else
        (void)fileName;
        return address;
#endif
    }
}

inline std::vector<MemoryPatch> memoryPatches;
inline std::vector<uint64_t>    offsetVector;
inline std::vector<std::string> patchKeys;

inline uintptr_t string2Offset(const char *c) {
    static_assert(sizeof(uintptr_t) == sizeof(unsigned long)
                  || sizeof(uintptr_t) == sizeof(unsigned long long),
                  "Please add string to handle conversion for this architecture.");

    if (!c) return 0;
    if (sizeof(uintptr_t) == sizeof(unsigned long))
        return std::strtoul(c, nullptr, 16);

    return std::strtoull(c, nullptr, 16);
}

static inline uintptr_t stripPAC(uintptr_t addr) {
#if defined(__APPLE__) && __has_feature(ptrauth_calls)
    if (!addr) return 0;
    return (uintptr_t)ptrauth_strip((void *)addr, ptrauth_key_function_pointer);
#elif defined(__APPLE__)
    return addr & 0x0000000FFFFFFFFFULL;
#else
    return addr;
#endif
}

#if defined(__APPLE__)
static const char *getTargetLibName() {
    static char path[PATH_MAX] = {0};
    if (!path[0]) {
        uint32_t size = sizeof(path);
        if (_NSGetExecutablePath(path, &size) != 0)
            path[0] = '\0';
    }
    return path;
}
#define TARGET_dyLIB_NAME getTargetLibName()
#else
inline const char *targetLibName = "";
#define TARGET_dyLIB_NAME targetLibName
#endif

static inline uintptr_t resolveAddress(const char *lib, uint64_t relOffset) {
    if (!lib || !*lib) {
        LOGE("resolveAddress: empty library name");
        return 0;
    }
    uintptr_t abs = (uintptr_t)KittyMemory::getAbsoluteAddress(lib, (uintptr_t)relOffset);
    return stripPAC(abs);
}

#if defined(__APPLE__)
static bool makeWritable(void *addr, size_t len) {
    uintptr_t pageSize  = (uintptr_t)getpagesize();
    uintptr_t pageStart = (uintptr_t)addr & ~(pageSize - 1);
    uintptr_t pageEnd   = ((uintptr_t)addr + len + pageSize - 1) & ~(pageSize - 1);

    kern_return_t kr = vm_protect(mach_task_self(),
                                  (vm_address_t)pageStart,
                                  (vm_size_t)(pageEnd - pageStart),
                                  false,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    return kr == KERN_SUCCESS;
}

static void flushCode(void *addr, size_t len) {
    sys_icache_invalidate(addr, len);
}
#else
static bool makeWritable(void *, size_t) { return true; }
static void flushCode(void *, size_t)    {}
#endif

#if defined(__APPLE__)
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wmodule-import-in-extern-c"
#include <dobby.h>
#pragma clang diagnostic pop

static inline void hook(void *target, void *replace, void **orig) {
    if (!target) { LOGE("hook: null target"); return; }
    int r = DobbyHook(target, replace, orig);
    if (r != 0) LOGE("DobbyHook failed (%d)", r);
}
#else
#include "And64InlineHook.hpp"
static inline void hook(void *target, void *replace, void **orig) {
    if (!target) { LOGE("hook: null target"); return; }
    A64HookFunction(target, replace, orig);
}
#endif

#define HOOK_DyLIB(lib, offset, ptr, orig)                                                   \
    do {                                                                                   \
        void *__t = (void *)resolveAddress(OBFUSCATE(lib), string2Offset(OBFUSCATE(offset))); \
        if (__t) hook(__t, (void *)ptr, (void **)&orig);                                    \
        else LOGE("HOOK_DyLIB: unresolved %s+%s", OBFUSCATE(lib), OBFUSCATE(offset));         \
    } while (0)

#define HOOK_dyLIB_NO_ORIG(lib, offset, ptr)                                                 \
    do {                                                                                   \
        void *__t = (void *)resolveAddress(OBFUSCATE(lib), string2Offset(OBFUSCATE(offset))); \
        if (__t) hook(__t, (void *)ptr, NULL);                                              \
        else LOGE("HOOK__DyLIB_NO_ORIG: unresolved %s+%s", OBFUSCATE(lib), OBFUSCATE(offset)); \
    } while (0)

static std::string makePatchKey(const char *lib, uint64_t offset) {
    char buf[PATH_MAX + 32];
    std::snprintf(buf, sizeof(buf), "%s@0x%llx", lib ? lib : "", (unsigned long long)offset);
    return std::string(buf);
}

inline void patchOffset(const char *fileName, uint64_t offset, std::string hexBytes, bool isOn) {
#if defined(__APPLE__) && !ALLOW_NONJB_BYTE_PATCH
    (void)fileName; (void)offset; (void)hexBytes; (void)isOn;
    LOGE("Skipping byte patch in non-JB mode: 0x%llx", (unsigned long long)offset);
    return;
#endif

    const char *lib = fileName ? fileName : "";
    std::string key = makePatchKey(lib, offset);

    auto it = std::find(patchKeys.begin(), patchKeys.end(), key);
    if (it != patchKeys.end()) {
        size_t idx = (size_t)std::distance(patchKeys.begin(), it);
        MemoryPatch &stored = memoryPatches[idx];

        if (!stored.isValid()) {
            LOGE("Invalid stored patch for %s", key.c_str());
            return;
        }
        if (isOn) {
            if (!stored.Modify()) LOGE("Modify failed: %s", key.c_str());
            else flushCode((void *)stored.getAddress(), stored.getPatchSize());
        } else {
            if (!stored.Restore()) LOGE("Restore failed: %s", key.c_str());
            else flushCode((void *)stored.getAddress(), stored.getPatchSize());
        }
        return;
    }

    uintptr_t abs = resolveAddress(lib, offset);
    if (!abs) {
        LOGE("Failing offset: %s (unresolved address)", key.c_str());
        return;
    }

    MemoryPatch patch(abs, hexBytes);
    if (!patch.isValid()) {
        LOGE("Failing offset: %s, please re-check the hex", key.c_str());
        return;
    }

    makeWritable((void *)abs, patch.getPatchSize());

    memoryPatches.push_back(patch);
    offsetVector.push_back(offset);
    patchKeys.push_back(key);

    MemoryPatch &stored = memoryPatches.back();
    if (isOn) {
        if (!stored.Modify()) LOGE("Something went wrong while patching: %s", key.c_str());
        else flushCode((void *)abs, stored.getPatchSize());
    } else {
        if (!stored.Restore()) LOGE("Something went wrong while restoring: %s", key.c_str());
        else flushCode((void *)abs, stored.getPatchSize());
    }
}

#define PATCH(offset, hex)          patchOffset(TARGET_dyLIB_NAME, string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)
#define PATCH_DyLIB(lib, offset, hex) patchOffset(OBFUSCATE(lib),    string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), tru
e)*/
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
// Log vtable function address + slide-adjusted address to Documents/offsets_log.txt
void LogFuncAddrByOffset(uintptr_t classAddr, uintptr_t vtableByteOffset, const char* funcName) {
    uintptr_t vtableAddr = 0;
    if (!SafeRead(classAddr, vtableAddr) || !IsValidPtrop(vtableAddr)) {
        WriteLogToTxt("[err] %s: invalid class/vtable (0x%llx)", funcName, (unsigned long long)classAddr);
        return;
    }

    uintptr_t rawFuncAddr = 0;
    if (!SafeRead(vtableAddr + vtableByteOffset, rawFuncAddr) || rawFuncAddr == 0) {
        WriteLogToTxt("[err] %s: null func at vtable+0x%llx", funcName, (unsigned long long)vtableByteOffset);
        return;
    }

    uintptr_t funcAddr = StripPacAddr(rawFuncAddr);
    uintptr_t slide = GetImageSlideAndHeader("ShadowTrackerExtra");
    if (slide == 0) {
        WriteLogToTxt("[err] %s: image slide not found", funcName);
        return;
    }

    uintptr_t slideAdjusted = funcAddr - slide;
    WriteLogToTxt("[func] Name: %s | VTableOff: 0x%llx | Func: 0x%llx | SlideAdj: 0x%llx",
                  funcName,
                  (unsigned long long)vtableByteOffset,
                  (unsigned long long)funcAddr,
                  (unsigned long long)slideAdjusted);
}

