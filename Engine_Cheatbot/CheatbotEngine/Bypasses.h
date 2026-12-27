#pragma once

#include <vector>
#include <string>
#include <algorithm>
#include <cstring>
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <unistd.h>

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
#ifndef LOGI
#define LOGI(...) do { std::fprintf(stderr, "[MOD][I] " __VA_ARGS__); std::fputc('\n', stderr); } while (0)
#endif
#ifndef LOGE
#define LOGE(...) do { std::fprintf(stderr, "[MOD][E] " __VA_ARGS__); std::fputc('\n', stderr); } while (0)
#endif
#else
#include <android/log.h>
#include <sys/mman.h>
#define LOG_TAG "@cheatbot_owner"
#ifndef LOGI
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO,  LOG_TAG, __VA_ARGS__)
#endif
#ifndef LOGE
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)
#endif
#endif

#if defined(HAS_DOBBY)
#include "dobby.h"
#endif

#ifndef OBFUSCATE
#define OBFUSCATE(str) (str)
#endif

namespace ModRuntime {

inline uintptr_t string2Offset(const char* c) {
    if (!c || !*c) return 0;
    return static_cast<uintptr_t>(std::strtoull(c, nullptr, 16));
}

inline uintptr_t stripPAC(uintptr_t addr) {
#if defined(__APPLE__) && __has_feature(ptrauth_calls)
    if (!addr) return 0;
    return reinterpret_cast<uintptr_t>(
        ptrauth_strip(reinterpret_cast<void*>(addr), ptrauth_key_function_pointer));
#elif defined(__APPLE__)
    return addr & 0x0000000FFFFFFFFFULL;
#else
    return addr;
#endif
}

inline uintptr_t getLibraryBase(const char* libName) {
    if (!libName || !*libName) return 0;
#if defined(__APPLE__)
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char* name = _dyld_get_image_name(i);
        if (name && std::strstr(name, libName)) {
            const auto* hdr = reinterpret_cast<const mach_header_64*>(_dyld_get_image_header(i));
            return reinterpret_cast<uintptr_t>(hdr);
        }
    }
    return 0;
#else
    std::FILE* fp = std::fopen("/proc/self/maps", "r");
    if (!fp) return 0;
    char line[512];
    uintptr_t base = 0;
    while (std::fgets(line, sizeof(line), fp)) {
        if (std::strstr(line, libName) && std::strstr(line, "r-xp")) {
            base = static_cast<uintptr_t>(std::strtoull(line, nullptr, 16));
            break;
        }
    }
    std::fclose(fp);
    return base;
#endif
}

inline uintptr_t resolveAddress(const char* lib, uint64_t relOffset) {
    if (!lib || !*lib) return 0;
    uintptr_t base = getLibraryBase(lib);
    if (!base) {
        LOGE("Library not found: %s", lib);
        return 0;
    }
    return stripPAC(base + static_cast<uintptr_t>(relOffset));
}

inline bool isRegionReadable(uintptr_t addr, size_t len) {
    if (!addr || len == 0) return false;
#if defined(__APPLE__)
    vm_address_t regionAddr = static_cast<vm_address_t>(addr);
    vm_size_t regionSize = 0;
    mach_msg_type_number_t infoCount = VM_REGION_BASIC_INFO_COUNT_64;
    vm_region_basic_info_data_64_t info;
    mach_port_t objectName = MACH_PORT_NULL;
    kern_return_t kr = vm_region_64(
        mach_task_self(), &regionAddr, &regionSize, VM_REGION_BASIC_INFO_64,
        reinterpret_cast<vm_region_info_t>(&info), &infoCount, &objectName);
    if (kr != KERN_SUCCESS) return false;
    uintptr_t start = static_cast<uintptr_t>(regionAddr);
    uintptr_t end = start + static_cast<uintptr_t>(regionSize);
    return addr >= start && (addr + len) <= end && (info.protection & VM_PROT_READ);
#else
    (void)addr;
    (void)len;
    return true;
#endif
}

inline bool makeWritable(void* addr, size_t len) {
    if (!addr || len == 0) return false;
#if defined(__APPLE__)
    uintptr_t pageSize = static_cast<uintptr_t>(getpagesize());
    uintptr_t raw = reinterpret_cast<uintptr_t>(addr);
    uintptr_t start = raw & ~(pageSize - 1);
    uintptr_t end = (raw + len + pageSize - 1) & ~(pageSize - 1);
    kern_return_t kr = vm_protect(
        mach_task_self(), static_cast<vm_address_t>(start),
        static_cast<vm_size_t>(end - start), false,
        VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    return kr == KERN_SUCCESS;
#else
    uintptr_t pageSize = static_cast<uintptr_t>(sysconf(_SC_PAGESIZE));
    uintptr_t raw = reinterpret_cast<uintptr_t>(addr);
    uintptr_t start = raw & ~(pageSize - 1);
    size_t size = ((raw + len + pageSize - 1) - start);
    return mprotect(reinterpret_cast<void*>(start), size, PROT_READ | PROT_WRITE | PROT_EXEC) == 0;
#endif
}

inline void flushCode(void* addr, size_t len) {
    if (!addr || len == 0) return;
#if defined(__APPLE__)
    sys_icache_invalidate(addr, len);
#else
    __builtin___clear_cache(reinterpret_cast<char*>(addr), reinterpret_cast<char*>(addr) + len);
#endif
}

struct SimplePatch {
    uintptr_t address = 0;
    std::vector<uint8_t> original;
    std::vector<uint8_t> patchBytes;
    bool active = false;

    bool isValid() const { return address != 0 && !patchBytes.empty(); }

    bool Modify() {
        if (!isValid()) return false;
        if (!isRegionReadable(address, patchBytes.size())) return false;
        if (!makeWritable(reinterpret_cast<void*>(address), patchBytes.size())) return false;
        std::memcpy(reinterpret_cast<void*>(address), patchBytes.data(), patchBytes.size());
        flushCode(reinterpret_cast<void*>(address), patchBytes.size());
        active = true;
        return true;
    }

    bool Restore() {
        if (!isValid() || original.empty()) return false;
        if (!isRegionReadable(address, original.size())) return false;
        if (!makeWritable(reinterpret_cast<void*>(address), original.size())) return false;
        std::memcpy(reinterpret_cast<void*>(address), original.data(), original.size());
        flushCode(reinterpret_cast<void*>(address), original.size());
        active = false;
        return true;
    }
};

struct PatchEntry {
    std::string key;
    SimplePatch patch;
};

inline std::vector<PatchEntry>& patchRegistry() {
    static std::vector<PatchEntry> entries;
    return entries;
}

inline std::string makeKey(const char* lib, uint64_t offset) {
    char buf[256];
    std::snprintf(buf, sizeof(buf), "%s@0x%llx", lib ? lib : "", static_cast<unsigned long long>(offset));
    return std::string(buf);
}

inline std::vector<uint8_t> hexToBytes(const std::string& hex) {
    std::string clean;
    clean.reserve(hex.size());
    for (char ch : hex) {
        if (std::isxdigit(static_cast<unsigned char>(ch))) {
            clean.push_back(ch);
        }
    }
    std::vector<uint8_t> bytes;
    if (clean.size() < 2) return bytes;
    size_t usable = clean.size() - (clean.size() % 2);
    bytes.reserve(usable / 2);
    for (size_t i = 0; i < usable; i += 2) {
        char tmp[3] = { clean[i], clean[i + 1], '\0' };
        bytes.push_back(static_cast<uint8_t>(std::strtoul(tmp, nullptr, 16)));
    }
    return bytes;
}

inline bool patchOffset(const char* fileName, uint64_t offset, const std::string& hexBytes, bool isOn) {
    std::string key = makeKey(fileName, offset);
    auto& entries = patchRegistry();

    for (auto& entry : entries) {
        if (entry.key == key) {
            return isOn ? entry.patch.Modify() : entry.patch.Restore();
        }
    }

    uintptr_t abs = resolveAddress(fileName, offset);
    if (!abs) {
        LOGE("Failed resolve: %s", key.c_str());
        return false;
    }

    auto bytes = hexToBytes(hexBytes);
    if (bytes.empty()) {
        LOGE("Invalid hex: %s", key.c_str());
        return false;
    }

    SimplePatch p;
    p.address = abs;
    p.patchBytes = std::move(bytes);
    p.original.resize(p.patchBytes.size());

    if (!isRegionReadable(abs, p.original.size())) {
        LOGE("Unreadable region: %s", key.c_str());
        return false;
    }
    std::memcpy(p.original.data(), reinterpret_cast<const void*>(abs), p.original.size());

    entries.push_back(PatchEntry{key, std::move(p)});
    if (isOn) {
        return entries.back().patch.Modify();
    }
    return true;
}

template<typename T>
inline bool SafeWrite(uintptr_t addr, T value) {
    if (!isRegionReadable(addr, sizeof(T))) return false;
    if (!makeWritable(reinterpret_cast<void*>(addr), sizeof(T))) return false;
    *reinterpret_cast<T*>(addr) = value;
    flushCode(reinterpret_cast<void*>(addr), sizeof(T));
    return true;
}

inline bool hookWithDobby(const char* lib, uint64_t offset, void* replace, void** orig) {
    if (!replace) return false;
#if defined(HAS_DOBBY)
    uintptr_t addr = resolveAddress(lib, offset);
    if (!addr) {
        LOGE("Dobby hook unresolved: %s@0x%llx", lib ? lib : "", static_cast<unsigned long long>(offset));
        return false;
    }
    int ret = DobbyHook(reinterpret_cast<void*>(addr), replace, orig);
    if (ret != 0) {
        LOGE("DobbyHook failed (%d) at %s@0x%llx", ret, lib ? lib : "", static_cast<unsigned long long>(offset));
        return false;
    }
    return true;
#else
    (void)lib;
    (void)offset;
    (void)orig;
    LOGE("HAS_DOBBY not enabled; hook skipped");
    return false;
#endif
}

inline const char* getMainLib() {
    return "ShadowTrackerExtra";
}

} // namespace ModRuntime

#if !defined(TARGET_LIB)
#if defined(__APPLE__)
#define TARGET_LIB ::ModRuntime::getMainLib()
#else
#define TARGET_LIB "libUE4.so"
#endif
#endif

#define PATCH(offset, hex) \
    ::ModRuntime::patchOffset(TARGET_LIB, ::ModRuntime::string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)

#define PATCH_LIB(lib, offset, hex) \
    ::ModRuntime::patchOffset(OBFUSCATE(lib), ::ModRuntime::string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)

#define PATCH_OFF(offset, hex) PATCH(offset, hex)

#define HOOK(offset, replace, orig) \
    ::ModRuntime::hookWithDobby(TARGET_LIB, ::ModRuntime::string2Offset(OBFUSCATE(offset)), reinterpret_cast<void*>(replace), reinterpret_cast<void**>(&(orig)))

#define HOOK_LIB(lib, offset, replace, orig) \
    ::ModRuntime::hookWithDobby(OBFUSCATE(lib), ::ModRuntime::string2Offset(OBFUSCATE(offset)), reinterpret_cast<void*>(replace), reinterpret_cast<void**>(&(orig)))
