#pragma once

#include <vector>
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
#include <mach/mach_vm.h>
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
        std::istringstream iss(hex);
        std::string tok;
        while (iss >> tok) {
            if (tok.size() == 2 &&
                std::isxdigit((unsigned char)tok[0]) &&
                std::isxdigit((unsigned char)tok[1])) {
                out.push_back((uint8_t)std::strtoul(tok.c_str(), nullptr, 16));
            }
        }
        return out;
    }

    static bool safeRead(uintptr_t addr, void *dst, size_t len) {
#if defined(__APPLE__)
        mach_vm_size_t outSize = 0;
        kern_return_t kr = mach_vm_read_overwrite(
            mach_task_self(),
            (mach_vm_address_t)addr,
            (mach_vm_size_t)len,
            (mach_vm_address_t)dst,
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
        // 1) Try direct write if already writable (e.g. __DATA / heap)
        vm_address_t pageStart = (vm_address_t)(addr & ~((uintptr_t)getpagesize() - 1));
        vm_size_t pageSize = (vm_size_t)getpagesize();
        vm_size_t span = (vm_size_t)((((addr + len) + pageSize - 1) & ~(pageSize - 1)) - pageStart);

        kern_return_t kr = vm_protect(mach_task_self(), pageStart, span, false,
                                      VM_PROT_READ | VM_PROT_WRITE);
        if (kr == KERN_SUCCESS) {
            std::memcpy((void *)addr, src, len);
            sys_icache_invalidate((void *)addr, len);
            return true;
        }

        // 2) Non-jailbreak __TEXT remap attempt (often blocked by PPL/codesign on modern iOS)
        mach_vm_address_t target = (mach_vm_address_t)pageStart;
        vm_prot_t curProt = 0, maxProt = 0;
        kr = mach_vm_remap(
            mach_task_self(),
            &target,
            (mach_vm_size_t)span,
            0,
            VM_FLAGS_OVERWRITE,
            mach_task_self(),
            (mach_vm_address_t)pageStart,
            true,
            &curProt,
            &maxProt,
            VM_INHERIT_NONE
        );
        if (kr != KERN_SUCCESS) {
            LOGE("Non-jailbreak patch blocked at 0x%llx (kr=%d)", (unsigned long long)addr, kr);
            return false;
        }

        kr = mach_vm_protect(mach_task_self(), target, (mach_vm_size_t)span, false,
                             VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        if (kr != KERN_SUCCESS) return false;

        uintptr_t dstOffset = addr - (uintptr_t)pageStart;
        std::memcpy((void *)((uintptr_t)target + dstOffset), src, len);

        mach_vm_protect(mach_task_self(), target, (mach_vm_size_t)span, false,
                        VM_PROT_READ | VM_PROT_EXECUTE);
        sys_icache_invalidate((void *)addr, len);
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
                intptr_t slide = _dyld_get_image_vmaddr_slide(i);
                const mach_header *hdr = _dyld_get_image_header(i);
                if (!hdr) return 0;

                // If IDA/Ghidra offset includes 64-bit __TEXT base (0x100000000), normalize it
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

std::vector<MemoryPatch> memoryPatches;
std::vector<uint64_t>    offsetVector;
static std::vector<std::string> patchKeys;

uintptr_t string2Offset(const char *c) {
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
static const char *targetLibName = "";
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

static std::string makePatchKey(const char *lib, uint64_t offset) {
    char buf[PATH_MAX + 32];
    std::snprintf(buf, sizeof(buf), "%s@0x%llx", lib ? lib : "", (unsigned long long)offset);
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
#define PATCH_DyLIB(lib, offset, hex) patchOffset(OBFUSCATE(lib),    string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)
