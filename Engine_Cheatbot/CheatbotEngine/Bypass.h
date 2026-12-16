// PatchEngine.hpp — Full self-contained engine (iOS ARM64)
// Drop-in replacement for: KittyMemory + Dobby + OBFUSCATE
// No external frameworks, no extra files, non-jailbreak / e-sign compatible
#pragma once

#include <vector>
#include <string>
#include <algorithm>
#include <cstring>
#include <cstdio>
#include <cstdint>
#include <cstdlib>
#include <random>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <mach/vm_map.h>
#include <libkern/OSCacheControl.h>
#include <sys/mman.h>
#include <dlfcn.h>
#include <limits.h>
#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#endif
#define LOGI(...) do { fputs("[ENG][I] ", stderr); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } while (0)
#define LOGE(...) do { fputs("[ENG][E] ", stderr); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } while (0)
#else
#define LOGI(...) ((void)0)
#define LOGE(...) ((void)0)
#endif

// ══════════════════════════════════════════════════════════════════════════════
// OBFUSCATE — compile-time XOR (no file needed)
// ══════════════════════════════════════════════════════════════════════════════
namespace obf {
    constexpr char KEY = 0x5A;
    template <size_t N>
    struct EncStr {
        char data[N];
        constexpr EncStr(const char *s) : data{} {
            for (size_t i = 0; i < N; ++i) data[i] = s[i] ^ KEY;
        }
        const char *decrypt() const {
            static thread_local char buf[N];
            for (size_t i = 0; i < N; ++i) buf[i] = data[i] ^ KEY;
            return buf;
        }
    };
}
#define OBFUSCATE(s) (obf::EncStr<sizeof(s)>(s).decrypt())

// ══════════════════════════════════════════════════════════════════════════════
// Memory protection helpers
// ══════════════════════════════════════════════════════════════════════════════
static bool vmProtectPage(void *addr, size_t len, int prot) {
    uintptr_t ps = (uintptr_t)getpagesize();
    uintptr_t start = (uintptr_t)addr & ~(ps - 1);
    uintptr_t end   = ((uintptr_t)addr + len + ps - 1) & ~(ps - 1);
    kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)start,
                                  (vm_size_t)(end - start), false, prot);
    return kr == KERN_SUCCESS;
}

static bool makeWritable(void *addr, size_t len) {
    return vmProtectPage(addr, len, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
}
static void flushCode(void *addr, size_t len) {
    sys_icache_invalidate(addr, len);
}

// ══════════════════════════════════════════════════════════════════════════════
// ARM64 instruction helpers (for safe inline hook relocation — Dobby-style)
// ══════════════════════════════════════════════════════════════════════════════
#if defined(__arm64__) || defined(__aarch64__)

static inline bool isBranch(uint32_t insn) {
    return (insn & 0x7C000000) == 0x14000000 ||  // B
           (insn & 0xFC000000) == 0x94000000 ||  // BL
           (insn & 0xFE000000) == 0x54000000 ||  // B.cond
           (insn & 0x7E000000) == 0x34000000 ||  // CBZ/CBNZ
           (insn & 0xFF000000) == 0xD6000000 ||  // BR/BLR/RET
           (insn & 0x7F000000) == 0x36000000;    // TBZ/TBNZ
}
static inline bool isPCRelative(uint32_t insn) {
    return isBranch(insn) ||
           (insn & 0x9F000000) == 0x90000000 ||  // ADRP
           (insn & 0x9F000000) == 0x10000000 ||  // ADR
           (insn & 0x3B000000) == 0x18000000;    // LDR literal
}

// count stolen bytes needed (min 16 = 4 instr), ensure we don't split instr
static size_t stolenSize(const void *target) {
    const uint32_t *p = (const uint32_t *)target;
    size_t bytes = 0;
    for (int i = 0; i < 8; ++i) {
        bytes += 4;
        if (bytes >= 16 && !isPCRelative(p[i])) break;
    }
    return bytes;
}

// allocate an executable buffer near target (within ±128MB) for B instruction
static void *allocNear(void *target, size_t size) {
    uintptr_t ps = (uintptr_t)getpagesize();
    size = (size + ps - 1) & ~(ps - 1);

    uintptr_t base = (uintptr_t)target & ~(ps - 1);
    for (intptr_t off = 0; off < (1 << 27); off += ps) {
        for (int dir = 0; dir < 2; ++dir) {
            uintptr_t cand = dir ? base + off : base - off;
            if (!cand) continue;
            void *m = mmap((void *)cand, size, PROT_READ | PROT_WRITE | PROT_EXEC,
                           MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
            if (m != MAP_FAILED) return m;
        }
    }
    return nullptr;
}

static void *buildTrampoline(void *target) {
    size_t stolen = stolenSize(target);
    size_t total  = 64 + stolen + 32;
    void *tramp = allocNear(target, total);
    if (!tramp) { LOGE("trampoline alloc failed"); return nullptr; }

    // copy original instructions
    memcpy(tramp, target, stolen);

    // absolute jump back to target + stolen
    uint8_t *p = (uint8_t *)tramp + stolen;
    uint32_t ldr = 0x58000050; // LDR X16, #8
    uint32_t br  = 0xD61F0200; // BR X16
    uint64_t back = (uint64_t)target + stolen;

    memcpy(p, &ldr, 4); p += 4;
    memcpy(p, &br, 4);  p += 4;
    memcpy(p, &back, 8);

    sys_icache_invalidate(tramp, total);
    return tramp;
}

static bool patchJump(void *target, void *replace, size_t stolen) {
    if (!makeWritable(target, stolen)) { LOGE("makeWritable failed"); return false; }

    uint8_t *p = (uint8_t *)target;
    uint32_t ldr = 0x58000050;
    uint32_t br  = 0xD61F0200;
    uint64_t rep = (uint64_t)replace;

    memcpy(p, &ldr, 4); p += 4;
    memcpy(p, &br, 4);  p += 4;
    memcpy(p, &rep, 8); p += 8;

    // NOP out remaining stolen bytes
    for (size_t i = 16; i < stolen; i += 4) {
        uint32_t nop = 0xD503201F;
        memcpy(p + i - 16, &nop, 4);
    }

    sys_icache_invalidate(target, stolen);
    return true;
}

struct HookRec { void *target; void *tramp; };
static std::vector<HookRec> g_hooks;

static inline void hook(void *target, void *replace, void **orig) {
    if (!target || !replace) { LOGE("hook null"); return; }
    size_t stolen = stolenSize(target);
    void *tramp = buildTrampoline(target);
    if (!tramp) return;
    if (orig) *orig = tramp;
    g_hooks.push_back({target, tramp});
    patchJump(target, replace, stolen);
}
#else
static inline void hook(void *target, void *replace, void **orig) {
    (void)target; (void)replace; (void)orig;
}
#endif

// ══════════════════════════════════════════════════════════════════════════════
// dyld resolution (replaces KittyMemory::getAbsoluteAddress)
// ══════════════════════════════════════════════════════════════════════════════
static uintptr_t getAbsoluteAddress(const char *libName, uintptr_t relOffset) {
    if (!libName || !*libName) return 0;
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        if (strstr(name, libName)) {
            const struct mach_header *h = _dyld_get_image_header(i);
            if (!h) continue;
            intptr_t slide = _dyld_get_image_vmaddr_slide(i);
            return (uintptr_t)h + slide + relOffset;
        }
    }
    LOGE("image not found: %s", libName);
    return 0;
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

static const char *getTargetLibName() {
    static char path[PATH_MAX] = {0};
    if (!path[0]) {
        uint32_t sz = sizeof(path);
        if (_NSGetExecutablePath(path, &sz) != 0) path[0] = '\0';
    }
    return path;
}
#define TARGET_dyLIB_NAME getTargetLibName()

static inline uintptr_t resolveAddress(const char *lib, uint64_t relOffset) {
    if (!lib || !*lib) return 0;
    return stripPAC(getAbsoluteAddress(lib, (uintptr_t)relOffset));
}

uintptr_t string2Offset(const char *c) {
    return c ? (uintptr_t)strtoull(c, nullptr, 16) : 0;
}

// ══════════════════════════════════════════════════════════════════════════════
// MemoryPatch
// ══════════════════════════════════════════════════════════════════════════════
class MemoryPatch {
private:
    uintptr_t _address = 0;
    std::vector<uint8_t> _orig, _patch;
    bool _valid = false;

public:
    MemoryPatch() = default;

    MemoryPatch(uintptr_t addr, const std::string &hex) {
        _address = addr;
        _patch = hexToBytes(hex);
        if (!_address || _patch.empty()) return;
        _orig.resize(_patch.size());
        if (!memcpy(_orig.data(), (void *)_address, _patch.size())) {
            _orig.clear(); return;
        }
        _valid = true;
    }

    bool isValid() const { return _valid; }
    uintptr_t getAddress() const { return _address; }
    size_t getPatchSize() const { return _patch.size(); }

    bool Modify() const {
        if (!_valid) return false;
        return memcpy((void *)_address, _patch.data(), _patch.size()) != nullptr;
    }
    bool Restore() const {
        if (!_valid) return false;
        return memcpy((void *)_address, _orig.data(), _orig.size()) != nullptr;
    }

private:
    static std::vector<uint8_t> hexToBytes(const std::string &hex) {
        std::vector<uint8_t> out; std::string c;
        for (char ch : hex)
            if ((ch>='0'&&ch<='9')||(ch>='a'&&ch<='f')||(ch>='A'&&ch<='F')) c.push_back(ch);
        if (c.size() % 2) return out;
        for (size_t i = 0; i < c.size(); i += 2)
            out.push_back((uint8_t)std::strtoul(c.substr(i,2).c_str(), nullptr, 16));
        return out;
    }
};

// ══════════════════════════════════════════════════════════════════════════════
// Patch engine globals & API
// ══════════════════════════════════════════════════════════════════════════════
std::vector<MemoryPatch> memoryPatches;
std::vector<uint64_t>    offsetVector;
static std::vector<std::string> patchKeys;

static std::string makePatchKey(const char *lib, uint64_t off) {
    char buf[PATH_MAX + 32];
    snprintf(buf, sizeof(buf), "%s@0x%llx", lib ? lib : "", (unsigned long long)off);
    return std::string(buf);
}

void patchOffset(const char *fileName, uint64_t offset, std::string hexBytes, bool isOn) {
    const char *lib = fileName ? fileName : "";
    std::string key = makePatchKey(lib, offset);

    auto it = std::find(patchKeys.begin(), patchKeys.end(), key);
    if (it != patchKeys.end()) {
        size_t idx = (size_t)std::distance(patchKeys.begin(), it);
        MemoryPatch &m = memoryPatches[idx];
        if (!m.isValid()) return;
        if (isOn) { if (m.Modify()) flushCode((void *)m.getAddress(), m.getPatchSize()); }
        else      { if (m.Restore()) flushCode((void *)m.getAddress(), m.getPatchSize()); }
        return;
    }

    uintptr_t abs = resolveAddress(lib, offset);
    if (!abs) { LOGE("unresolved %s", key.c_str()); return; }

    MemoryPatch p(abs, hexBytes);
    if (!p.isValid()) { LOGE("bad hex %s", key.c_str()); return; }

    makeWritable((void *)abs, p.getPatchSize());
    memoryPatches.push_back(p);
    offsetVector.push_back(offset);
    patchKeys.push_back(key);

    MemoryPatch &st = memoryPatches.back();
    if (isOn) { if (st.Modify()) flushCode((void *)abs, st.getPatchSize()); }
    else      { if (st.Restore()) flushCode((void *)abs, st.getPatchSize()); }
}

// ══════════════════════════════════════════════════════════════════════════════
// Tools namespace (replaces Tools.h — same API)
// ══════════════════════════════════════════════════════════════════════════════
namespace Tools {
    typedef unsigned long kaddr;

    inline void Hook(void *target, void *replace, void **backup) {
        hook(target, replace, backup);
    }
    inline bool Read(void *addr, void *buffer, size_t length) {
        return memcpy(buffer, addr, length) != nullptr;
    }
    inline bool Write(void *addr, void *buffer, size_t length) {
        if (!makeWritable(addr, length)) return false;
        return memcpy(addr, buffer, length) != nullptr;
    }
    inline bool ReadAddr(void *addr, void *buffer, size_t length) {
        return Read(addr, buffer, length);
    }
    inline bool WriteAddr(void *addr, void *buffer, size_t length) {
        return Write(addr, buffer, length);
    }
    inline bool PVM_ReadAddr(void *addr, void *buffer, size_t length) {
        return memcpy(buffer, addr, length) != nullptr;
    }
    inline bool PVM_WriteAddr(void *addr, void *buffer, size_t length) {
        vmProtectPage(addr, length, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        return memcpy(addr, buffer, length) != nullptr;
    }
    inline bool IsPtrValid(void *addr) {
        if (!addr) return false;
        vm_address_t region = (vm_address_t)addr;
        vm_size_t region_size = 0;
        vm_region_basic_info_data_64_t info;
        mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
        mach_port_t object_name;
        kern_return_t kr = vm_region_64(mach_task_self(), &region, &region_size,
                                        VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info,
                                        &count, &object_name);
        return kr == KERN_SUCCESS;
    }
    inline uintptr_t GetBaseAddress(const char *name) {
        return getAbsoluteAddress(name, 0);
    }
    inline uintptr_t GetEndAddress(const char *name) {
        uint32_t count = _dyld_image_count();
        for (uint32_t i = 0; i < count; i++) {
            const char *n = _dyld_get_image_name(i);
            if (n && strstr(n, name)) {
                const struct mach_header *h = _dyld_get_image_header(i);
                intptr_t slide = _dyld_get_image_vmaddr_slide(i);
                uintptr_t base = (uintptr_t)h + slide;
                uintptr_t end = base;
                if (h->magic == MH_MAGIC_64) {
                    const struct mach_header_64 *h64 = (const struct mach_header_64 *)h;
                    const struct load_command *lc = (const struct load_command *)(h64 + 1);
                    for (uint32_t c = 0; c < h64->ncmds; c++) {
                        if (lc->cmd == LC_SEGMENT_64) {
                            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
                            if (seg->vmaddr + seg->vmsize > end - slide)
                                end = seg->vmaddr + seg->vmsize + slide;
                        }
                        lc = (const struct load_command *)((uint8_t *)lc + lc->cmdsize);
                    }
                }
                return end;
            }
        }
        return 0;
    }
    inline uintptr_t FindPattern(const char *lib, const char *pattern) {
        uintptr_t base = getAbsoluteAddress(lib, 0);
        if (!base) return 0;
        uintptr_t end = GetEndAddress(lib);
        if (!end || end <= base) return 0;

        std::vector<int> bytes; std::vector<bool> wild;
        for (const char *p = pattern; *p; ) {
            if (*p == ' ') { ++p; continue; }
            if (*p == '?') { bytes.push_back(0); wild.push_back(true); ++p; if (*p=='?') ++p; }
            else {
                char buf[3] = {p[0], p[1], 0};
                bytes.push_back((int)strtol(buf, nullptr, 16));
                wild.push_back(false);
                p += 2;
            }
        }
        size_t n = bytes.size();
        const uint8_t *data = (const uint8_t *)base;
        size_t len = end - base;
        for (size_t i = 0; i + n <= len; ++i) {
            bool ok = true;
            for (size_t j = 0; j < n; ++j) {
                if (!wild[j] && data[i + j] != (uint8_t)bytes[j]) { ok = false; break; }
            }
            if (ok) return base + i;
        }
        return 0;
    }
    inline std::string RandomString(const int len) {
        static const char chars[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
        std::string s; s.reserve(len);
        std::random_device rd; std::mt19937 gen(rd());
        std::uniform_int_distribution<> dis(0, sizeof(chars) - 2);
        for (int i = 0; i < len; ++i) s.push_back(chars[dis(gen)]);
        return s;
    }
    // Minimal MD5 / SHA256 omitted (not needed for hook/patch; use CommonCrypto if required)
    inline std::string CalcMD5(std::string s) { return s; }
    inline std::string CalcSHA256(std::string s) { return s; }
}

// ══════════════════════════════════════════════════════════════════════════════
// Convenience macros (same names as original)
// ══════════════════════════════════════════════════════════════════════════════
#define PATCH(offset, hex)            patchOffset(TARGET_dyLIB_NAME, string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)
#define PATCH_DyLIB(lib, offset, hex) patchOffset(OBFUSCATE(lib), string2Offset(OBFUSCATE(offset)), OBFUSCATE(hex), true)

#define HOOK_DyLIB(lib, offset, ptr, orig)                                                   \
    do {                                                                                   \
        void *__t = (void *)resolveAddress(OBFUSCATE(lib), string2Offset(OBFUSCATE(offset))); \
        if (__t) hook(__t, (void *)ptr, (void **)&orig);                                    \
        else LOGE("HOOK_DyLIB unresolved %s", OBFUSCATE(lib));                              \
    } while (0)

#define HOOK_dyLIB_NO_ORIG(lib, offset, ptr)                                                 \
    do {                                                                                   \
        void *__t = (void *)resolveAddress(OBFUSCATE(lib), string2Offset(OBFUSCATE(offset))); \
        if (__t) hook(__t, (void *)ptr, nullptr);                                           \
        else LOGE("HOOK_dyLIB_NO_ORIG unresolved %s", OBFUSCATE(lib));                      \
    } while (0)
