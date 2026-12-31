#import "JHCJDrawView.h"
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>
#import <stdio.h>
#import <mach-o/dyld.h>
#import <mach/vm_region.h>
#import <malloc/malloc.h>
#import <objc/runtime.h>
#import <mach/mach.h>
#include <cstring>
#import <sys/socket.h>
#import <Foundation/Foundation.h>
#import <mach/mach_traps.h>
#include <cmath>
#include "Tools.h"
#include <cstdint>
#include <string>
#include <iterator>
#include <iostream>
#include <algorithm>
#include <vector>
#include "json.hpp"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <AVFoundation/AVFoundation.h>
#include <fstream>
//#include "Bypass.h"
#include "obfuscate.h"
#include "Logger.h"
#include "Bypasses.h"
#include <cstddef>
#include <type_traits>
#include "MathStructs.hpp"
#include <pthread.h>
#include <unistd.h>
#import "libtitanox.h"

using namespace std;

#define kWidth  [UIScreen mainScreen].bounds.size.width
#define kHeight [UIScreen mainScreen].bounds.size.height

// ==========================================
// ========== GLOBAL VARIABLES ==============
// ==========================================
bool MenDeal = false;
bool IsBone = true;
bool Is3Dbox = false;
bool isLineEsp = true;
bool isTextEsp = true;
bool isHpBarEsp = true;
bool Cheatbotlp = true;

int g_screenWidth = 0;
int g_screenHeight = 0;

uintptr_t Font = 0;
uintptr_t localPlayer = 0;
uintptr_t localPlayerController = 0;





namespace {
    inline bool IsValidPtr(uintptr_t addr) {
        return addr > 0x100000000ULL && addr < 0x2000000000ULL;
    }
    inline uintptr_t GetShadowTrackerSlide() {
        static uintptr_t cachedSlide = 0;
        if (cachedSlide != 0) return cachedSlide;
        uint32_t count = _dyld_image_count();
        for (uint32_t i = 0; i < count; ++i) {
            const char* name = _dyld_get_image_name(i);
            if (name && strstr(name, "ShadowTrackerExtra") != nullptr) {
                cachedSlide = static_cast<uintptr_t>(_dyld_get_image_vmaddr_slide(i));
                return cachedSlide;
            }
        }
        cachedSlide = static_cast<uintptr_t>(_dyld_get_image_vmaddr_slide(0));
        return cachedSlide;
    }
    inline uintptr_t GetShadowTrackerAddr(uintptr_t offset) {
        return GetShadowTrackerSlide() + offset;
    }
}


namespace off {
    constexpr uintptr_t FUN            = 0x1019A422C;
    constexpr uintptr_t DATA           = 0x10A029E80;
    constexpr uintptr_t ACTORARRAY_FUN = 0x105C96B1C;
    constexpr uintptr_t GEngine = 0x10A028C80;
    constexpr uintptr_t GAMEVIEWPORT = 0x810;
    constexpr uintptr_t WORLD = 0x78;

    constexpr uintptr_t UWORLD_NETDRIVER       = 0x38;
    constexpr uintptr_t NETDRIVER_SERVERCONN   = 0x78;
    constexpr uintptr_t SERVERCONN_PLAYERCTRL  = 0x30;

    constexpr uintptr_t PC_ROOTCOMPONENT = 0x208;
    constexpr uintptr_t CHAR_PLAYERKEY   = 0x990;
    constexpr uintptr_t CTRL_PLAYERKEY   = 0x920;
    constexpr uintptr_t CHAR_TEAMID      = 0x9a8;
    constexpr uintptr_t BDEAD            = 0xe8c;
    constexpr uintptr_t BHIDDEN          = 0xe8;
    constexpr uintptr_t BENSURE          = 0xa69;
    
    constexpr uintptr_t HEALTH          = 0xe70;
    constexpr uintptr_t HEALTHMAX       = 0xe74;
    constexpr uintptr_t NEARDEATHBREATH = 0x1cb0;
    
    constexpr uintptr_t SCENE_WORLDLOCATION = 0x220;
    constexpr uintptr_t MESH                = 0x510;
    constexpr uintptr_t PlayerCameraManager = 0x548;

    constexpr uintptr_t SCENE_RELATIVELOCATION = 0x1e4;

    constexpr uintptr_t CANVAS_SIZEX = 0x40;
    constexpr uintptr_t CANVAS_SIZEY = 0x44;
    constexpr uintptr_t SMALLFONT = 0x70;

    
    constexpr uintptr_t DebugCanvas = 0x500;
    constexpr uintptr_t MyHUD = 0x540;
    
    constexpr uintptr_t K2_DrawText_FN = 0x10601EB1C;
    constexpr uintptr_t K2_DrawLine_FN = 0x10601E894;
}

static uintptr_t image_slide_by_name(const char* name) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char* nm = _dyld_get_image_name(i);
        if (nm && strstr(nm, name))
            return (uintptr_t)_dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

template <typename T>
static inline T safe_read(uintptr_t addr) {
    if (!addr) return T{};
    return *reinterpret_cast<T*>(addr);
}



namespace Memory
{
    template <typename T>
    static inline T safe_read(uintptr_t addr)
    {
        static_assert(std::is_trivially_copyable_v<T>);

        if (!addr)
            return T{};

        T value{};
        std::memcpy(&value, reinterpret_cast<const void*>(addr), sizeof(T));
        return value;
    }

    template <typename T>
    static inline bool safe_write(uintptr_t addr, const T& value)
    {
        static_assert(std::is_trivially_copyable_v<T>);

        if (!addr)
            return false;

        std::memcpy(reinterpret_cast<void*>(addr), &value, sizeof(T));
        return true;
    }

    template <typename T>
    static inline T read_offset(uintptr_t base, uintptr_t offset)
    {
        if (!base || offset > UINTPTR_MAX - base)
            return T{};

        return safe_read<T>(base + offset);
    }

    template <typename T>
    static inline bool write_offset(
        uintptr_t base,
        uintptr_t offset,
        const T& value)
    {
        if (!base || offset > UINTPTR_MAX - base)
            return false;

        return safe_write<T>(base + offset, value);
    }

    static inline bool read_bytes(
        uintptr_t addr, void* buffer, size_t size)
    {
        if (!addr || !buffer || !size)
            return false;

        std::memcpy(buffer, reinterpret_cast<const void*>(addr), size);
        return true;
    }

    static inline bool write_bytes(
        uintptr_t addr, const void* buffer, size_t size)
    {
        if (!addr || !buffer || !size)
            return false;

        std::memcpy(reinterpret_cast<void*>(addr), buffer, size);
        return true;
    }
}



uintptr_t GetFullWorld() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return 0;
    uintptr_t GEngine = safe_read<uintptr_t>(slide + off::GEngine);
    if (!IsValidPtr(GEngine)) return 0;

    uintptr_t GameViewport = safe_read<uintptr_t>(GEngine + off::GAMEVIEWPORT);
    if (!IsValidPtr(GameViewport)) return 0;

    uintptr_t World = safe_read<uintptr_t>(GameViewport + off::WORLD);
    if (!IsValidPtr(World)) return 0;

    return World;
}

std::vector<uintptr_t> GetActors() {
    std::vector<uintptr_t> actors;
    uintptr_t World = GetFullWorld();
    if (!World) return actors;
    uintptr_t PersistentLevel = safe_read<uintptr_t>(World + 0x30);
    if (!PersistentLevel) return actors;

    struct GovnoArray { uintptr_t base; int32_t count; int32_t max; };
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return actors;

    using ActorArrayFn = GovnoArray*(*)(uintptr_t);
    auto actorArrayFn = reinterpret_cast<ActorArrayFn>(slide + off::ACTORARRAY_FUN);
    GovnoArray* arr = actorArrayFn(PersistentLevel);
    if (!arr || arr->count <= 0) return actors;

    actors.reserve(arr->count);
    for (int i = 0; i < arr->count; i++) {
        uintptr_t Actor = safe_read<uintptr_t>(arr->base + i * sizeof(uintptr_t));
        if (Actor) actors.push_back(Actor);
    }
    return actors;
}
// ================= NAME SYSTEM =================
inline uintptr_t GetGnamePtr() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr)) return 0;
    using FnType = uintptr_t(*)();
    return reinterpret_cast<FnType>(fnAddr)();
}

inline std::string vm_str(uintptr_t address, int max_len) {
    if (!IsValidPtr(address)) return "";
    char buf[256] = {0};
    memcpy(buf, (void*)address, std::min(max_len, 255));
    return std::string(buf);
}

inline std::string GetNameByID(uint32_t index) {
    static std::map<uint32_t, std::string> cache;
    auto it = cache.find(index);
    if (it != cache.end()) return it->second;

    uint32_t ChunkIndex = index / 16384;
    uint32_t WithinChunkIndex = index % 16384;
    uintptr_t UName = GetGnamePtr();
    if (!IsValidPtr(UName)) return "";

    uintptr_t chunkArray = safe_read<uintptr_t>(UName + ChunkIndex * 8);
    if (!IsValidPtr(chunkArray)) return "";

    uintptr_t entry = safe_read<uintptr_t>(chunkArray + WithinChunkIndex * 8);
    if (!IsValidPtr(entry)) return "";

    std::string name = vm_str(entry + 0xC, 0xFF);
    cache[index] = name;
    return name;
}

inline std::string GetFName(uintptr_t addr) {
    if (!IsValidPtr(addr)) return "";
    uint32_t id = safe_read<uint32_t>(addr + 0x18);
    if (id >= 2000000) return "";
    return GetNameByID(id);
}

inline bool isObjectA(uintptr_t addr, const char* className) {
    if (!IsValidPtr(addr)) return false;
    uintptr_t uclass = safe_read<uintptr_t>(addr + 0x10);
    while (IsValidPtr(uclass)) {
        std::string name = GetFName(uclass);
        if (name.find(className) != std::string::npos) return true;
        uclass = safe_read<uintptr_t>(uclass + 0x30);
    }
    return false;
}

inline bool isObjectPlayer(uintptr_t addr) {
    return isObjectA(addr, "STExtraPlayerCharacter");
}



void (*K2_DrawLineUI)(void* Canvas, FVector2D ScreenPositionA, FVector2D ScreenPositionB, float Thickness, FLinearColor RenderColor);
void (*K2_DrawTextUI)(void* Canvas, void* RenderFont, const FString & Text, FVector2D ScreenPosition, FLinearColor RenderColor, float Kerning, FLinearColor ShadowColor, FVector2D ShadowOffset, bool bCentreX, bool bCentreY, bool bOutlined, FLinearColor OutlineColor);
typedef unsigned char BYTE;
typedef uint32_t UINT32;

void* LoadFont()
{
    static uintptr_t GEngine = 0;

    while (!Font)
    {
        uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
        if (!slide) { sleep(1); continue; }

        if (!GEngine)
            GEngine = safe_read<uintptr_t>(slide + off::GEngine);

        if (!GEngine) { sleep(1); continue; }

        uintptr_t FontPtr = safe_read<uintptr_t>(GEngine + off::SMALLFONT);
        if (!FontPtr) { sleep(1); continue; }

        Font = FontPtr;
    }

    return (void*)Font;
}

void DrawText(void* Canvas, const std::string& text, const FVector2D& position, FLinearColor color, float fontSize) {
    if (!Canvas || !Font) return;

    Memory::safe_write<int>(Font + 0x134, static_cast<int>(fontSize));

    K2_DrawTextUI(Canvas, (void*)Font, FString(text.c_str()), {position.X, position.Y}, color, 1.f, {}, {}, false, false, true, FLinearColor(0,0,0,0));

    Memory::safe_write<int>(Font + 0x134, 13);
}

void DrawTextWithBorder(void* Canvas, const std::string& text, const FVector2D& position, FLinearColor textColor, FLinearColor borderColor, float fontSize) {
    float borderSize = 1.0f;
    for (int x = -1; x <= 1; ++x) {
        for (int y = -1; y <= 1; ++y) {
            if (x == 0 && y == 0) continue;
            DrawText(Canvas, text, {position.X + x * borderSize, position.Y + y * borderSize}, borderColor, fontSize);
        }
    }
    DrawText(Canvas, text, position, textColor, fontSize);
}

void DrawFilledRectangle(void* Canvas, float X, float Y, float W, float H, FLinearColor Color) {
    for (float i = 0; i <= H; i += 1.f) {
        K2_DrawLineUI(Canvas, {X - W, Y - i}, {X, Y - i}, 1.f, Color);
    }
}

void DrawLine(void* Canvas, FVector2D posFrom, FVector2D posTo, float Thickness, FLinearColor Color) {
    K2_DrawLineUI(Canvas, {posFrom.X, posFrom.Y}, {posTo.X, posTo.Y}, Thickness, Color);
}

void DrawTextSafe(void* Canvas, FString Text, FVector2D Pos, FLinearColor Color, int size = 12) {
    if (!Font || !Canvas) return;

    Memory::safe_write<int>(Font + 0x134, static_cast<int>(size));

    K2_DrawTextUI(Canvas, (void*)Font, Text, Pos, Color, 1.0f, FLinearColor(0,0,0,0), FVector2D(0,0), true, true, true, FLinearColor(0,0,0,1));
}
    
/*
void DrawFilledRectangle(void* Canvas, float X, float Y, float W, float H, FLinearColor Color) {
    float startY = Y - H;
    float endY   = Y;
    for (float i = startY; i < endY; i += 1.f) {
        K2_DrawLineUI(Canvas,FVector2D{ X - W, i }, FVector2D{ X, i }, 1.f, Color);
    }
}*/

bool WorldToScreen(uintptr_t PlayerController, FVector WorldPos, FVector2D& ScreenPos) {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return false;
    auto fnProject = (bool(*)(uintptr_t, FVector*, float*, int))(slide + 0x105BE1F84ULL);
    float out[2] = {0, 0};
    bool result = fnProject(PlayerController, &WorldPos, out, 0);
    ScreenPos.X = out[0];
    ScreenPos.Y = out[1];
    return result;
}

FVector GetBonePos(uintptr_t addr, int Idx, FVector Offset = {}) {
    if (!IsValidPtr(addr)) return {};
    uintptr_t Mesh = safe_read<uintptr_t>(addr + 0x510);
    if (!IsValidPtr(Mesh)) return {};
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return {};
    auto fnGetBoneName = (uint64_t(*)(uintptr_t, int))(slide + 0x105B0B400ULL);
    auto fnGetBonePos = (FVector(*)(uintptr_t, uint64_t, FVector))(slide + 0x102CB3FF4ULL);
    uint64_t bone = fnGetBoneName(Mesh, Idx);
    if (!bone) return {};
    return fnGetBonePos(addr, bone, Offset);
}

bool LineOfSightTo(uintptr_t object, uintptr_t Actor, FVector Pos, bool check) {
    if (!IsValidPtr(object)) return false;
    void **VTable = *(void ***)(object);
    if (!VTable) return false;
    if (!IsValidPtr((uintptr_t)VTable[246])) return false;
    return ((bool (*)(uintptr_t, uintptr_t, FVector, bool))(VTable[246]))(object, Actor, Pos, check);
}


namespace Aimbot {
    bool Enable = false;
    bool VisCheck = true;
    bool IgnoreKnock = true;
    bool IgnoreBot = false;
    bool AimPrediction = false;
    float RecoilControl = 0.0f;
    float RecoilSet = 1.0f;
    float Range = 150.0f;
    float Radius = 300.0f;
    float FireSpeed = 0.0f;

    // BulletTrack — FOV (canvas me BulletTrack::Fov yahan)
    float Fov = 200.0f;
    bool IgnoreBotBT = false;
    bool IgnoreKnockBT = true;
    bool VisCheckBT = false;
    float Smooth = 5.0f;
}

/*// ─── ToRotator (tumhara exact) ───
static FRotator ToRotator(FVector local, FVector target)
{
    FVector rotation = local - target;
    float hyp = sqrtf(rotation.X * rotation.X + rotation.Y * rotation.Y);
    FRotator newViewAngle = {0};
    newViewAngle.Pitch = -atanf(rotation.Z / hyp) * (180.f / 3.14159265358979323846f);
    newViewAngle.Yaw   =  atanf(rotation.Y / rotation.X) * (180.f / 3.14159265358979323846f);
    newViewAngle.Roll  = 0.f;
    if (rotation.X >= 0.f)
        newViewAngle.Yaw += 180.0f;
    return newViewAngle;
}*/

// ─── FOV check ───
static bool isInsideFOVs(int x, int y)
{
    if (Aimbot::Radius <= 0.0f)
        return true;

    int circle_x = g_screenWidth / 2;
    int circle_y = g_screenHeight / 2;
    int rad = (int)(Aimbot::Fov * 0.5f);
    return (x - circle_x) * (x - circle_x) + (y - circle_y) * (y - circle_y) <= rad * rad;
}


// ─── Target select (canvas — offset base) ───
static uintptr_t GetTargetForAimBot()
{
    uintptr_t result = 0;
    float max = std::numeric_limits<float>::infinity();

    auto Actors = GetActors();
    if (!localPlayer || !localPlayerController) return 0;

    for (auto& Actor : Actors) {
        if (!Actor) continue;
        if (!isObjectPlayer(Actor)) continue;           // Actor->IsA(ASTExtraPlayerCharacter)
        if (!IsValidPtr(Actor)) continue;               // isObjectInvalid

        uintptr_t Player = Actor;

        // distance — FVector::Distance (sqrtf manual)
        auto hisRoot = safe_read<uintptr_t>(Player + off::PC_ROOTCOMPONENT);
        auto myRoot  = safe_read<uintptr_t>(localPlayer + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(hisRoot) || !IsValidPtr(myRoot)) continue;

        FVector hisLoc = safe_read<FVector>(hisRoot + off::SCENE_WORLDLOCATION);
        FVector myLoc  = safe_read<FVector>(myRoot  + off::SCENE_WORLDLOCATION);

        float ddx = hisLoc.X - myLoc.X, ddy = hisLoc.Y - myLoc.Y, ddz = hisLoc.Z - myLoc.Z;
        float dist = sqrtf(ddx*ddx + ddy*ddy + ddz*ddz) / 100.0f;
        if (dist > 300.0f) continue;

        uint32_t pKey  = safe_read<uint32_t>(Player + off::CHAR_PLAYERKEY);
        uint32_t lKey  = safe_read<uint32_t>(localPlayerController + off::CTRL_PLAYERKEY);
        uint32_t pTeam = safe_read<uint32_t>(Player + off::CHAR_TEAMID);
        uint32_t lTeam = safe_read<uint32_t>(localPlayer + off::CHAR_TEAMID);
        bool dead   = safe_read<bool>(Player + off::BDEAD);
        bool isBot  = safe_read<bool>(Player + off::BENSURE);

        if (pKey == lKey) continue;
        if (pTeam == lTeam) continue;
        if (dead) continue;
        if (Aimbot::IgnoreBot && isBot) continue;

        if (Aimbot::IgnoreKnock) {
            float hp = safe_read<float>(Player + off::HEALTH);
            if (hp == 0.0f) continue;
        }

        FVector Head = GetBonePos(Player, 6);
        FVector Root = GetBonePos(Player, 0);

        if (Aimbot::VisCheck) {
            uintptr_t camMgr = safe_read<uintptr_t>(localPlayerController + off::PlayerCameraManager);
            if (!IsValidPtr(camMgr)) continue;
            if (!LineOfSightTo(localPlayerController, camMgr, Head, true)) continue;
        }

        FVector2D RootSc{}, HeadSc{};
        if (WorldToScreen(localPlayerController, Root, RootSc) &&
            WorldToScreen(localPlayerController, Head, HeadSc))
        {
            float height = fabsf(HeadSc.Y - RootSc.Y);
            float width  = height * 0.20f;

            FVector middlePoint = { HeadSc.X + (width / 2), HeadSc.Y + (height / 2), 0 };
            if ((middlePoint.X >= 0 && middlePoint.X <= g_screenWidth) &&
                (middlePoint.Y >= 0 && middlePoint.Y <= g_screenHeight))
            {
                FVector2D v2Middle = FVector2D((float)(g_screenWidth / 2), (float)(g_screenHeight / 2));
                FVector2D v2Loc    = FVector2D(middlePoint.X, middlePoint.Y);

                if (isInsideFOVs((int)middlePoint.X, (int)middlePoint.Y))
                {
                    float dx2 = v2Middle.X - v2Loc.X;
                    float dy2 = v2Middle.Y - v2Loc.Y;
                    float screenDist = sqrtf(dx2*dx2 + dy2*dy2);

                    if (screenDist < max) {
                        max = screenDist;
                        result = Player;
                    }
                }
            }
        }
    }
    return result;
}

void DrawESP(void* Canvas) {
    if (!Canvas || !localPlayer || !localPlayerController) return;

LogFuncAddrByOffset(reinterpret_cast<uintptr_t>(localPlayerController), 0x7b0, "LineOfSightTo");
    int totalEnemies = 0, totalBots = 0;

    auto Actors = GetActors();

    // ─── Player loop ───
    for (auto& Actor : Actors) {
        if (!Actor) continue;
        if (!isObjectPlayer((uintptr_t)Actor)) continue;
        uintptr_t Player = (uintptr_t)Actor;
        if (Player == (uintptr_t)localPlayer) continue;

        uint32_t lKey  = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_PLAYERKEY);
        uint32_t lTeam = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_TEAMID);
        uint32_t pKey  = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_PLAYERKEY);
        uint32_t pTeam = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_TEAMID);
        bool dead   = safe_read<bool>((uintptr_t)Player + off::BDEAD);
        bool hidden = safe_read<bool>((uintptr_t)Player + off::BHIDDEN);
        bool isBot  = safe_read<bool>((uintptr_t)Player + off::BENSURE);

        if (pKey == lKey || pTeam == lTeam || dead || hidden) continue;

        FVector HeadBone = GetBonePos((uintptr_t)Player, 6);
        uintptr_t CameraManager = safe_read<uintptr_t>((uintptr_t)localPlayerController + off::PlayerCameraManager);
        bool IsVisible = false;
        if (IsValidPtr(CameraManager)) {
            IsVisible = LineOfSightTo((uintptr_t)localPlayerController, CameraManager, HeadBone, true);
        }

      /*  FLinearColor Color;
        if (isBot && IsVisible)          Color = FLinearColor(0,1,0,1);
        else if (!isBot && IsVisible)    Color = FLinearColor(0,1,0,1);
        else if (!isBot && !IsVisible)   Color = FLinearColor(1,0,0,1);
        else               Color = FLinearColor(1,1,1,1);*/

        FLinearColor Color;
        if (IsVisible)
        Color = isBot ? FLinearColor(0, 1, 0, 1) : FLinearColor(0, 1, 1, 1); // Visible: Bot = Green, Player = Cyan
          else
        Color = isBot ? FLinearColor(1, 1, 0, 1) : FLinearColor(1, 0, 0, 1); // Hidden:  Bot = Yellow, Player = Red

        auto hisRoot = safe_read<uintptr_t>((uintptr_t)Player + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(hisRoot)) continue;
        FVector hisLoc = safe_read<FVector>(hisRoot + off::SCENE_WORLDLOCATION);

        auto myRoot = safe_read<uintptr_t>((uintptr_t)localPlayer + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(myRoot)) continue;
        FVector myLoc = safe_read<FVector>(myRoot + off::SCENE_WORLDLOCATION);

        float dx = hisLoc.X - myLoc.X;
        float dy = hisLoc.Y - myLoc.Y;
        float dz = hisLoc.Z - myLoc.Z;
        float Distance = sqrtf(dx*dx + dy*dy + dz*dz) / 100.f;
        if (Distance > 500.f) continue;

        FVector HeadPos = HeadBone;
        FVector RootPos = GetBonePos((uintptr_t)Player, 0);

        FVector2D HeadPosition{}, RootPosition{};
        if (!WorldToScreen((uintptr_t)localPlayerController, HeadPos, HeadPosition)) continue;
        if (!WorldToScreen((uintptr_t)localPlayerController, RootPos, RootPosition)) continue;

        // Line
        if (isLineEsp) {
            DrawLine(Canvas, {(float)g_screenWidth / 2, 0}, {HeadPosition.X, HeadPosition.Y}, 2.0f, Color);
        }

        // Box
        if (isTextEsp) {
            float baseHeight = fabsf(RootPosition.Y - HeadPosition.Y);
            if (baseHeight < 1.0f) baseHeight = 1.0f;

            float height = (baseHeight + baseHeight * 0.1f) * 1.15f;
            float width  = baseHeight * 0.55f * 1.15f;

            float x = HeadPosition.X - (width / 2.f);
            float y = HeadPosition.Y - (height - baseHeight) * 0.5f;

            FLinearColor MainColor(1,1,1,1);
            float line = 1.4f;
            float corner = width * 0.25f;

            DrawLine(Canvas, {x, y}, {x + corner, y}, line, MainColor);
            DrawLine(Canvas, {x, y}, {x, y + corner}, line, MainColor);
            DrawLine(Canvas, {x + width - corner, y}, {x + width, y}, line, MainColor);
            DrawLine(Canvas, {x + width, y}, {x + width, y + corner}, line, MainColor);
            DrawLine(Canvas, {x, y + height - corner}, {x, y + height}, line, MainColor);
            DrawLine(Canvas, {x, y + height}, {x + corner, y + height}, line, MainColor);
            DrawLine(Canvas, {x + width - corner, y + height}, {x + width, y + height}, line, MainColor);
            DrawLine(Canvas, {x + width, y + height - corner}, {x + width, y + height}, line, MainColor);
        }

        // Health Bar
        if (isTextEsp) {
            float MaxHP       = safe_read<float>((uintptr_t)Player + off::HEALTHMAX);
            float health      = safe_read<float>((uintptr_t)Player + off::HEALTH);
            float KnockHealth = safe_read<float>((uintptr_t)Player + off::NEARDEATHBREATH);

            float baseHeight = fabsf(RootPosition.Y - HeadPosition.Y);
            if (baseHeight < 1.0f) baseHeight = 1.0f;

            float boxH = (baseHeight + baseHeight * 0.1f) * 1.15f;
            float top  = HeadPosition.Y - (boxH - baseHeight) * 0.5f;
            float bot  = top + boxH;

            float thick = 2.0f;
            float barX = HeadPosition.X - (boxH / 4.0f) - thick - 4.0f;

            DrawFilledRectangle(Canvas, barX, bot, thick, boxH, FLinearColor(0,0,0,1));

            if (MaxHP > 0.0f) {
                if (health > 70.0f)
                    DrawFilledRectangle(Canvas, barX, bot, thick, boxH * health / MaxHP, FLinearColor(0,1,0,1));
                else if (health > 30.0f && health <= 70.0f)
                    DrawFilledRectangle(Canvas, barX, bot, thick, boxH * health / MaxHP, FLinearColor(1,1,0,1));
                else if (health > 0.0f && health <= 30.0f)
                    DrawFilledRectangle(Canvas, barX, bot, thick, boxH * health / MaxHP, FLinearColor(1,0,0,1));
                else
                    DrawFilledRectangle(Canvas, barX, bot, thick, boxH * KnockHealth / MaxHP, FLinearColor(1,0,0,1));
            }
        }

 if (isTextEsp) {
    auto Target = GetTargetForAimBot();
    if (Target) {
        FVector headPos = GetBonePos((uintptr_t)Target, 6);
        FVector rootPos = GetBonePos((uintptr_t)Target, 0);

        FVector2D targetSC{}, footLPos{};
        if (WorldToScreen((uintptr_t)localPlayerController, headPos, targetSC) &&
            WorldToScreen((uintptr_t)localPlayerController, rootPos, footLPos))
        {
            DrawLine(Canvas,
                     {(float)g_screenWidth / 2, 716.0f},
                     {footLPos.X - 2, footLPos.Y},
                     1.9f, FLinearColor(1,0,0,1));
        }
    }
}

      if (IsBone) {
            float baseHeight = fabsf(RootPosition.Y - HeadPosition.Y);
            if (baseHeight < 1.0f) baseHeight = 1.0f;

            FVector HeadPosop = HeadBone;  HeadPosop.Z -= 5.0f;
            FVector2D HeadBoneProjected;
            FVector HeadPosop2 = HeadBone; HeadPosop2.Z += 7.0f;
            FVector2D HeadBoneProjected2;

            FVector neck_01     = GetBonePos((uintptr_t)Player, 5);
            FVector upper_r     = GetBonePos((uintptr_t)Player, 33);
            FVector lowerarm_r  = GetBonePos((uintptr_t)Player, 34);
            FVector hand_r      = GetBonePos((uintptr_t)Player, 35);
            FVector upper_l     = GetBonePos((uintptr_t)Player, 12);
            FVector lowerarm_l  = GetBonePos((uintptr_t)Player, 13);
            FVector hand_l      = GetBonePos((uintptr_t)Player, 14);
            FVector thigh_l     = GetBonePos((uintptr_t)Player, 53);
            FVector calf_l      = GetBonePos((uintptr_t)Player, 54);
            FVector foot_l      = GetBonePos((uintptr_t)Player, 55);
            FVector thigh_r     = GetBonePos((uintptr_t)Player, 57);
            FVector calf_r      = GetBonePos((uintptr_t)Player, 58);
            FVector foot_r      = GetBonePos((uintptr_t)Player, 59);
            FVector Pelvis      = GetBonePos((uintptr_t)Player, 1);

            FVector2D NeckBonePrijected, upper_rPoSC, lowerarm_rPoSC, hand_rPoSC,
                      upper_lPoSC, lowerarm_lSC, hand_lPoSC, thigh_lPoSC, calf_lPoSC,
                      foot_lPoSC, thigh_rPoSC, calf_rPoSC, foot_rPoSC, PelvisPoSC,
                      RootBoneProjected;

            if (WorldToScreen((uintptr_t)localPlayerController, HeadPosop, HeadBoneProjected) &&
                WorldToScreen((uintptr_t)localPlayerController, HeadPosop2, HeadBoneProjected2) &&
                WorldToScreen((uintptr_t)localPlayerController, upper_r, upper_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, upper_l, upper_lPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, lowerarm_r, lowerarm_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, hand_r, hand_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, lowerarm_l, lowerarm_lSC) &&
                WorldToScreen((uintptr_t)localPlayerController, hand_l, hand_lPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, thigh_l, thigh_lPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, calf_l, calf_lPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, foot_l, foot_lPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, thigh_r, thigh_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, calf_r, calf_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, foot_r, foot_rPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, neck_01, NeckBonePrijected) &&
                WorldToScreen((uintptr_t)localPlayerController, Pelvis, PelvisPoSC) &&
                WorldToScreen((uintptr_t)localPlayerController, RootPos, RootBoneProjected))
            {
                DrawLine(Canvas, {upper_rPoSC.X, upper_rPoSC.Y}, {NeckBonePrijected.X, NeckBonePrijected.Y}, 2.0f, Color);
                DrawLine(Canvas, {upper_lPoSC.X, upper_lPoSC.Y}, {NeckBonePrijected.X, NeckBonePrijected.Y}, 2.0f, Color);
                DrawLine(Canvas, {upper_rPoSC.X, upper_rPoSC.Y}, {lowerarm_rPoSC.X, lowerarm_rPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {lowerarm_rPoSC.X, lowerarm_rPoSC.Y}, {hand_rPoSC.X, hand_rPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {upper_lPoSC.X, upper_lPoSC.Y}, {lowerarm_lSC.X, lowerarm_lSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {lowerarm_lSC.X, lowerarm_lSC.Y}, {hand_lPoSC.X, hand_lPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {thigh_rPoSC.X, thigh_rPoSC.Y}, {thigh_lPoSC.X, thigh_lPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {thigh_lPoSC.X, thigh_lPoSC.Y}, {calf_lPoSC.X, calf_lPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {calf_lPoSC.X, calf_lPoSC.Y}, {foot_lPoSC.X, foot_lPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {thigh_rPoSC.X, thigh_rPoSC.Y}, {calf_rPoSC.X, calf_rPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {calf_rPoSC.X, calf_rPoSC.Y}, {foot_rPoSC.X, foot_rPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {NeckBonePrijected.X, NeckBonePrijected.Y}, {PelvisPoSC.X, PelvisPoSC.Y}, 2.0f, Color);
                DrawLine(Canvas, {NeckBonePrijected.X, NeckBonePrijected.Y}, {HeadBoneProjected.X, HeadBoneProjected.Y}, 2.0f, Color);
            }
        }
        

        // Name + Distance
        if (isTextEsp) {
            FLinearColor MainYellow(1,1,0,1);
            FLinearColor MainBlue(0,0.75f,1,1);
            FLinearColor MainWhite(1,1,1,1);
            FLinearColor strokeBlack(0,0,0,1);

            std::string playerName = isBot ? "Robot" : "Player";
            FLinearColor nameColor = isBot ? MainBlue : MainYellow;

            FVector2D NamePos = { RootPosition.X - 20.f, RootPosition.Y + 15.0f };
            DrawTextWithBorder(Canvas, playerName, NamePos, nameColor, strokeBlack, 15);
        

            std::string distText = std::to_string(static_cast<int>(Distance)) + "m";
            FVector2D DistPos = { RootPosition.X - 20.f, RootPosition.Y + 30.0f };
            DrawTextWithBorder(Canvas, distText, DistPos, MainWhite, strokeBlack, 15);
        }

        if (isBot) totalBots++; else totalEnemies++;
    }

    // ─── Vehicle loop ───
    if (isTextEsp) {
        for (auto& Actor : Actors) {
            if (!Actor) continue;
            if (!isObjectA((uintptr_t)Actor, "STExtraVehicleBase")) continue;

            uintptr_t Vehicle = (uintptr_t)Actor;
            uint8_t shapeType = safe_read<uint8_t>(Vehicle + 0x70d);

            auto vehRoot = safe_read<uintptr_t>(Vehicle + off::PC_ROOTCOMPONENT);
            if (!IsValidPtr(vehRoot)) continue;
            FVector vehLoc = safe_read<FVector>(vehRoot + off::SCENE_WORLDLOCATION);

            auto myRoot = safe_read<uintptr_t>((uintptr_t)localPlayer + off::PC_ROOTCOMPONENT);
            if (!IsValidPtr(myRoot)) continue;
            FVector myLoc = safe_read<FVector>(myRoot + off::SCENE_WORLDLOCATION);

            float vx = vehLoc.X - myLoc.X;
            float vy = vehLoc.Y - myLoc.Y;
            float vz = vehLoc.Z - myLoc.Z;
            float Distance = sqrtf(vx*vx + vy*vy + vz*vz) / 100.f;
            if (Distance > 200.0f) continue;

            FVector2D vehiclePos{};
            if (!WorldToScreen((uintptr_t)localPlayerController, vehLoc, vehiclePos)) continue;

            std::string vehicleName = GetVehicleName(shapeType);
            std::string distanceText = " - " + std::to_string(static_cast<int>(Distance)) + "M";
            std::string displayText = vehicleName + distanceText;

            DrawTextWithBorder(Canvas, displayText,
                    {vehiclePos.X - 35.f, vehiclePos.Y},
                    FLinearColor(0.78f, 0.78f, 0, 1), FLinearColor(0,0,0,1), 15);
        }
    }
}


void DrawMSG(void* Canvas) {
    if (!Canvas || !Font) return;

    g_screenWidth  = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEX);
    g_screenHeight = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEY);

  //  DrawTextSafe(Canvas, FString(" @1hac134"), 
      //           FVector2D(g_screenWidth - 110.f, g_screenHeight - 45.f), 
        //         FLinearColor(1.0f, 0.15f, 0.15f, 0.9f), 16);
   // DrawTextSafe(Canvas, FString("OnyrixCheat IOS BGMI"),
               //  {(float)g_screenWidth / 150 + g_screenWidth / 1.3f, (float)g_screenHeight - 40.0f},
              //   FLinearColor(1,0,0,1), 20);
    
    static const std::string kWatermarkUtf8 = "OnyrixCheat IOS BGMI";
    static FString kWatermark(kWatermarkUtf8.c_str());
    const float x = (g_screenWidth / 150.0f) + (g_screenWidth / 1.3f);
    const float y = static_cast<float>(g_screenHeight) - 40.0f;
    DrawTextSafe(Canvas, kWatermark, { x, y }, FLinearColor(1.0f, 0.0f, 0.0f, 1.0f), 20);

}

// ==========================================
// ========== HOOKING =======================
// ==========================================

void GetLocalPlayer() {
    uintptr_t GWorld = GetFullWorld();
    if (!IsValidPtr(GWorld)) return;

    uintptr_t NetDriver = safe_read<uintptr_t>(GWorld + off::UWORLD_NETDRIVER);
    if (!IsValidPtr(NetDriver)) return;

    uintptr_t ServerConnection = safe_read<uintptr_t>(NetDriver + off::NETDRIVER_SERVERCONN);
    if (!IsValidPtr(ServerConnection)) return;

    localPlayerController = safe_read<uintptr_t>(ServerConnection + off::SERVERCONN_PLAYERCTRL);
    if (!IsValidPtr(localPlayerController)) return;

    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !isObjectPlayer((uintptr_t)Actor)) continue;
        uintptr_t P = (uintptr_t)Actor;
        uint32_t pKey = safe_read<uint32_t>(P + off::CHAR_PLAYERKEY);
        uint32_t cKey = safe_read<uint32_t>(localPlayerController + off::CTRL_PLAYERKEY);

        if (pKey == cKey) {
            localPlayer = P;
            break;
        }
    }
}

void* (*oriCheatbot)(void *ViewportClient, void *Canvas);
void* hookCheatbot(void *ViewportClient, void *Canvas) {
    if (!Canvas) return nullptr;
    g_screenWidth  = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEX);
    g_screenHeight = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEY);

    static bool loadFont = false;
    if (!loadFont) { LoadFont(); loadFont = true; }
    if (!Font) return nullptr;

    
    GetLocalPlayer();
    DrawMSG(Canvas);
    DrawESP(Canvas);
    return oriCheatbot(ViewportClient, Canvas);
}


/*bool (*my_orig)(__int64 a1, __int64 a2);
bool __fastcall my_check(__int64 a1, __int64 a2) {
    *(_DWORD*)sub_361FF8(a1 + 48, &buf) = (int)len;
    return true;
}


static void ApplyAnogsPatches() {
 // HOOK_DyLIB(“anogs.framework/anogs”, “0x361D0C”, my_check, my_orig);
    PATCH_DyLIB("anogs.framework/anogs", "0x10DD14", "C0035FD6");
    PATCH_DyLIB("anogs.framework/anogs", "0x58DAC",  "C0035FD6");
    PATCH_DyLIB("anogs.framework/anogs", "0x607C",   "C0035FD6");
    PATCH_DyLIB("anogs.framework/anogs", "0x3D0F4",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x33BF0",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x34148",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x4A4BC",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0xFA784",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x3DE48",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x7E5D8",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x59138",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0xE7878",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0xA021C",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x9AD0",   "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0xE0E60",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0xFA9CC",  "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x12C888", "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x16A050", "C0 03 5F D6");
    PATCH_DyLIB("anogs.framework/anogs", "0x172394", "C0035FD6");
    PATCH_DyLIB("anogs.framework/anogs", "0x193B50", "C0035FD6");
    PATCH_DyLIB("anogs.framework/anogs", "0x21968C", "C0035FD6");
}*/

/*
uintptr_t GetGameViewport() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return 0;

    uintptr_t GEngine = safe_read<uintptr_t>(slide + off::GEngine);
    if (!IsValidPtr(GEngine)) return 0;

    // GEngine struct ke andar GameViewport field ka offset chahiye
    uintptr_t gameViewport = safe_read<uintptr_t>(GEngine + off::GAMEVIEWPORT);
    return gameViewport;
}

void SetupPostRenderHook() {
    static bool hooked = false;
    if (hooked) return;

    uintptr_t ViewPort = 0;
    while (!ViewPort) {
        ViewPort = GetGameViewport();  // niche banata hun
        if (!ViewPort) { sleep(1); continue; }
    }

    auto vTable = (void**)safe_read<uintptr_t>(ViewPort);  // VTable pehla pointer hota hai object mein
    if (!vTable) return;
    if (vTable[134] != (void*)hookCheatbot) {
        oriCheatbot = decltype(oriCheatbot)(vTable[134]);
        vTable[134] = (void*)hookCheatbot;
       // ApplyAnogsPatches();
        hooked = true;
    }

}
*/

/*static void ApplyAnogsPatches() {
    TitanoxHook *anogsPatcher = [[TitanoxHook alloc] initWithMachOName:@"anogs"];
    if (!anogsPatcher) return;

    struct PatchEntry {
        uint64_t vaddr;
        const char *hex;
    };

    static const PatchEntry patches[] = {
        {0x10DD14, "C0 03 5F D6"},
        {0x58DAC,  "C0 03 5F D6"},
        {0x607C,   "C0 03 5F D6"},
        {0x3D0F4,  "C0 03 5F D6"},
        {0x33BF0,  "C0 03 5F D6"},
        {0x34148,  "C0 03 5F D6"},
        {0x4A4BC,  "C0 03 5F D6"},
        {0xFA784,  "C0 03 5F D6"},
        {0x3DE48,  "C0 03 5F D6"},
        {0x7E5D8,  "C0 03 5F D6"},
        {0x59138,  "C0 03 5F D6"},
        {0xE7878,  "C0 03 5F D6"},
        {0xA021C,  "C0 03 5F D6"},
        {0x9AD0,   "C0 03 5F D6"},
        {0xE0E60,  "C0 03 5F D6"},
        {0xFA9CC,  "C0 03 5F D6"},
        {0x12C888, "C0 03 5F D6"},
        {0x16A050, "C0 03 5F D6"},
        {0x172394, "C0 03 5F D6"},
        {0x193B50, "C0 03 5F D6"},
        {0x21968C, "C0 03 5F D6"},
    };

    for (const auto &entry : patches) {
        NSString *hexStr = [NSString stringWithUTF8String:entry.hex];
        [anogsPatcher activatePatchAtVaddr:entry.vaddr patchBytes:hexStr];
    }
}
*/
/*
static void ApplyAnogsPatches() {
    uint64_t base = [TitanoxHook getBaseAddressOfLibrary:"anogs"];
    if (!base) return;

    static const uint64_t offsets[] = {
        0x10DD14, 0x58DAC,  0x607C,   0x3D0F4,  0x33BF0,  0x34148,  0x4A4BC,
        0xFA784,  0x3DE48,  0x7E5D8,  0x59138,  0xE7878,  0xA021C,  0x9AD0,
        0xE0E60,  0xFA9CC,  0x12C888, 0x16A050, 0x172394, 0x193B50, 0x21968C
    };

    uint8_t retBytes[4] = {0xC0, 0x03, 0x5F, 0xD6};

    for (uint64_t off : offsets) {
        [TitanoxHook patchMemoryAtAddress:(void *)(base + off) withPatch:retBytes size:sizeof(retBytes)];
    }
}
*/

#import <mach/mach.h>
#import <mach-o/dyld.h>

static NSString *GetAnogsLogPath() {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"anogs_patch.log"];
}

static void AppendAnogsLog(NSString *line) {
    NSString *path = GetAnogsLogPath();
    NSString *entry = [NSString stringWithFormat:@"%@\n", line];
    NSData *data = [entry dataUsingEncoding:NSUTF8StringEncoding];
    if (!data) return;

    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:path]) {
        [fm createFileAtPath:path contents:data attributes:nil];
        return;
    }

    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) return;
    @try {
        [fh seekToEndOfFile];
        [fh writeData:data];
    } @finally {
        [fh closeFile];
    }
}

static uint64_t GetImageBaseByName(const char *needle) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, needle)) {
            return (uint64_t)_dyld_get_image_vmaddr_slide(i) + (uint64_t)_dyld_get_image_header(i)->filetype; // use header directly below
        }
    }
    return 0;
}

static uintptr_t FindAnogsBase() {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "anogs")) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

static BOOL ReadU32Safe(uintptr_t addr, uint32_t *outVal) {
    mach_vm_size_t outSize = 0;
    kern_return_t kr = mach_vm_read_overwrite(
        mach_task_self(),
        (mach_vm_address_t)addr,
        sizeof(uint32_t),
        (mach_vm_address_t)outVal,
        &outSize
    );
    return (kr == KERN_SUCCESS && outSize == sizeof(uint32_t));
}

static void ApplyAnogsPatches() {
    [[NSFileManager defaultManager] removeItemAtPath:GetAnogsLogPath() error:nil];

    uintptr_t base = FindAnogsBase();
    AppendAnogsLog([NSString stringWithFormat:@"anogs_base=0x%llx", (uint64_t)base]);
    if (!base) {
        AppendAnogsLog(@"STATUS=FAIL (anogs not loaded)");
        return;
    }

    TitanoxHook *anogsPatcher = [[TitanoxHook alloc] initWithMachOName:@"anogs"];
    AppendAnogsLog([NSString stringWithFormat:@"patcher=%@", anogsPatcher ? @"OK" : @"NIL"]);
    if (!anogsPatcher) return;

    struct PatchEntry {
        uint64_t vaddr;
        const char *hex;
    };

    static const PatchEntry patches[] = {
        {0x10DD14, "C0 03 5F D6"},
        {0x58DAC,  "C0 03 5F D6"},
        {0x607C,   "C0 03 5F D6"},
        {0x3D0F4,  "C0 03 5F D6"},
        {0x33BF0,  "C0 03 5F D6"},
        {0x34148,  "C0 03 5F D6"},
        {0x4A4BC,  "C0 03 5F D6"},
        {0xFA784,  "C0 03 5F D6"},
        {0x3DE48,  "C0 03 5F D6"},
        {0x7E5D8,  "C0 03 5F D6"},
        {0x59138,  "C0 03 5F D6"},
        {0xE7878,  "C0 03 5F D6"},
        {0xA021C,  "C0 03 5F D6"},
        {0x9AD0,   "C0 03 5F D6"},
        {0xE0E60,  "C0 03 5F D6"},
        {0xFA9CC,  "C0 03 5F D6"},
        {0x12C888, "C0 03 5F D6"},
        {0x16A050, "C0 03 5F D6"},
        {0x172394, "C0 03 5F D6"},
        {0x193B50, "C0 03 5F D6"},
        {0x21968C, "C0 03 5F D6"},
    };

    for (const auto &entry : patches) {
        uint32_t beforeVal = 0;
        BOOL beforeOk = ReadU32Safe(base + entry.vaddr, &beforeVal);

        NSString *hexStr = [NSString stringWithUTF8String:entry.hex];
        [anogsPatcher activatePatchAtVaddr:entry.vaddr patchBytes:hexStr];

        uint32_t afterVal = 0;
        BOOL afterOk = ReadU32Safe(base + entry.vaddr, &afterVal);
        BOOL patched = (afterOk && afterVal == 0xD65F03C0); // little-endian bytes C0 03 5F D6

        AppendAnogsLog([NSString stringWithFormat:
            @"off=0x%llx before=%@ after=%@ hit=%@",
            entry.vaddr,
            beforeOk ? [NSString stringWithFormat:@"0x%08X", beforeVal] : @"ERR",
            afterOk  ? [NSString stringWithFormat:@"0x%08X", afterVal]  : @"ERR",
            patched  ? @"YES" : @"NO"
        ]);
    }
}

uintptr_t GetGameViewport() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return 0;

    uintptr_t GEngine = safe_read<uintptr_t>(slide + off::GEngine);
    if (!IsValidPtr(GEngine)) return 0;

    uintptr_t gameViewport = safe_read<uintptr_t>(GEngine + off::GAMEVIEWPORT);
    return gameViewport;
}


/*
void SetupPostRenderHook() {
    static bool hooked = false;
    if (hooked) return;

    uintptr_t ViewPort = 0;
    while (!ViewPort) {
        ViewPort = GetGameViewport();
        if (!ViewPort) { sleep(1); continue; }
    }

    auto vTable = (void**)safe_read<uintptr_t>(ViewPort);
    if (!vTable) return;

    oriCheatbot = reinterpret_cast<void* (*)(void*, void*)>(safe_read<uintptr_t>((uintptr_t)&vTable[134]));
    (new VMTHook<void*(void*, void*)>(&hookCheatbot, 134))->Swap(reinterpret_cast<void*>(ViewPort));
    hooked = true;
}
*/
void SetupPostRenderHook() {
    static bool hooked = false;
    if (hooked) return;

    uintptr_t ViewPort = 0;
    while (!ViewPort) {
        ViewPort = GetGameViewport();
        if (!ViewPort) { sleep(1); continue; }
    }

    auto vTable = (void**)safe_read<uintptr_t>(ViewPort);
    if (!vTable) return;

    oriCheatbot = reinterpret_cast<void* (*)(void*, void*)>(safe_read<uintptr_t>((uintptr_t)&vTable[134]));
    void *hook = [TitanoxHook vmthookCreateWithNewFunction:(void *)&hookCheatbot index:134];
    if (hook) {
        [TitanoxHook vmthookSwap:hook instance:reinterpret_cast<void *>(ViewPort)];
    }
    hooked = true;
}









@interface metalbiew : UIViewController
+ (instancetype)sharedInstance;
- (void)startOverlay;
@end


@implementation metalbiew

+ (instancetype)sharedInstance {
    static metalbiew *instance = nil;
    static dispatch_once_t onceToken;

    dispatch_once(&onceToken, ^{
        instance = [[metalbiew alloc] init];
    });

    return instance;
}

- (void)startOverlay {
    // Existing implementation yahan rakho.
}

@end

@implementation JHCJDrawView

+ (void)load {
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{

            uintptr_t Base = GetShadowTrackerSlide();
            if (!Base) return;

            *(uintptr_t *)&K2_DrawLineUI = Base + 0x10601E894;
            *(uintptr_t *)&K2_DrawTextUI = Base + 0x10601EB1C;

            if (Cheatbotlp) {
                ApplyAnogsPatches();
                SetupPostRenderHook(); 
                // yeh already GameViewportClient hook karta hai (hookCheatbot via vTable[134])
            }
        });
}

@end

