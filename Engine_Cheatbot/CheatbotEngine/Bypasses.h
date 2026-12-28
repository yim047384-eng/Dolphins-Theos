/*#include <vector>
#include <string>
#include <algorithm>
#include <cstring>
#include <cstdio>
#include <cstdint>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <mach/vm_map.h>
#include <libkern/OSCacheControl.h>
#include <sys/mman.h>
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

std::vector<MemoryPatch> memoryPatches;
std::vector<uint64_t>    offsetVector;
static std::vector<std::string> patchKeys;  

uintptr_t string2Offset(const char *c) {
    static_assert(sizeof(uintptr_t) == sizeof(unsigned long)
                  || sizeof(uintptr_t) == sizeof(unsigned long long),
                  "Please add string to handle conversion for this architecture.");

    if (sizeof(uintptr_t) == sizeof(unsigned long))
        return strtoul(c, nullptr, 16);

    return strtoull(c, nullptr, 16);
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
#include <dobby.h>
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

/*
static std::string makePatchKey(const char *lib, uint64_t offset) {
    char buf[PATH_MAX + 32];
    snprintf(buf, sizeof(buf), "%s@0x%llx", lib ? lib : "", (unsigned long long)offset);
    return std::string(buf);
}

void patchOffset(const char *fileName, uint64_t offset, std::string hexBytes, bool isOn) {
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
#define PATCH_DyLIB(lib, offset, hex) patchOffset(OBFUSCATE(lib),    string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), tr
u)*/
