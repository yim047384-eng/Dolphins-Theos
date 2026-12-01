#import "JHCJDrawView.h"
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>
#import <stdio.h>
#import <mach-o/dyld.h>
#import <mach/vm_region.h>
#import <malloc/malloc.h>
#import <objc/runtime.h>
#import <mach/mach.h>
#include "string.h"
#include "imgui.h"
#include "imgui_impl_metal.h"
#import <sys/socket.h>
//#undef PF_MAX
#import <Foundation/Foundation.h>
#import <mach/mach_traps.h>
#include <math.h>
#import "SDK.hpp"
#import <array>
#include "Tools.h"
#include <cstdint>
#include <string>
#include <iterator>
#include <iostream>
#include <algorithm>
#include <vector>
#include <array>
#include "json.hpp"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <AVFoundation/AVFoundation.h>
#include <fstream>

using namespace std;
using namespace SDK;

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

UFont *Font = 0;
ASTExtraPlayerCharacter *localPlayer = 0;
ASTExtraPlayerController *localPlayerController = 0;

// ==========================================
// ========== CLASS DECLARATION =============
// ==========================================

@interface metalbiew : UIViewController <MTKViewDelegate>
@property (nonatomic, strong) IBOutlet MTKView *mtkView;
@property (nonatomic, strong) id <MTLDevice> device;
@property (nonatomic, strong) id <MTLCommandQueue> commandQueue;
@end

// ==========================================
// ========== HELPERS =======================
// ==========================================
namespace {
    // Data / Object / Array pointers ke liye (8-byte aligned)
    inline bool IsValidPtr(uintptr_t addr) {
       return addr > 0x100000000ULL && addr < 0x2000000000ULL;
}

    // Function / Code address ke liye (arm64 mein 4-byte aligned)
    
    // ShadowTrackerExtra ka index aur ASLR slide automatically nikalta hai
    inline uintptr_t GetShadowTrackerSlide() {
        static uintptr_t cachedSlide = 0;
        if (cachedSlide != 0)
            return cachedSlide;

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


uintptr_t CHEATBOTOWNER() {
    return GetShadowTrackerAddr(0x109E108E8ULL);
}

/*
TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr))
        return nullptr;

    using FnType = TNameEntryArray *(*)();
    auto fn = reinterpret_cast<FnType>(fnAddr);
    return fn();
}
*/

nosdk::TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr))
        return nullptr;

    using FnType = nosdk::TNameEntryArray *(*)();
    auto fn = reinterpret_cast<FnType>(fnAddr);
    nosdk::TNameEntryArray* arr = fn();

    // validate before storing — crash se pehle pakdo
    if (!arr) return nullptr;
    if (arr->Num() <= 0) return nullptr;

    return arr;
}

#include <unordered_set>

namespace nosdk {

class FNameEntry {
public:
    static constexpr int32_t NAME_WIDE_MASK   = 0x1;
    static constexpr int32_t NAME_INDEX_SHIFT = 1;

    int32_t Index;
#if defined(__LP64__)
    char pad[0x8];
#else
    char pad[0x4];
#endif
    union {
        char    AnsiName[1024];
        wchar_t WideName[1024];
    };

    inline int32_t GetIndex() const { return Index >> NAME_INDEX_SHIFT; }
    inline bool IsWide() const { return Index & NAME_WIDE_MASK; }
    inline const char* GetAnsiName() const { return AnsiName; }
    inline const wchar_t* GetWideName() const { return WideName; }
};

template <typename ElementType, int32_t MaxTotalElements, int32_t ElementsPerChunk>
class TStaticIndirectArrayThreadSafeRead {
public:
    inline int32_t Num() const {
        // hard cap — corrupt NumElements se bachao
        if (NumElements <= 0 || NumElements > MaxTotalElements) return 0;
        return NumElements;
    }

    inline bool IsValidIndex(int32_t index) const {
        return index > 0 && index < Num();
    }

    // safe getter — null-safe, out-of-range safe, chunk-null safe
    inline ElementType* GetByIndex(int32_t index) const {
        if (!IsValidIndex(index)) return nullptr;
        int32_t chunkIdx = index / ElementsPerChunk;
        int32_t within   = index % ElementsPerChunk;
        if (chunkIdx < 0 || chunkIdx >= ChunkTableSize) return nullptr;
        ElementType** chunk = Chunks[chunkIdx];
        if (!chunk) return nullptr;
        ElementType* entry = chunk[within];
        return entry; // may be null — caller checks
    }

    // operator[] kept for API parity — but use GetByIndex for safety
    inline ElementType const* const& operator[](int32_t index) const {
        static ElementType* nullEntry = nullptr;
        ElementType* e = GetByIndex(index);
        if (!e) {
            nullEntry = nullptr;
            return nullEntry;
        }
        return *(ElementType**)&e;
    }

private:
    enum {
        ChunkTableSize = (MaxTotalElements + ElementsPerChunk - 1) / ElementsPerChunk
    };

    ElementType** Chunks[ChunkTableSize];
    int32_t NumElements;
    int32_t NumChunks;
};

using TNameEntryArray =
    TStaticIndirectArrayThreadSafeRead<FNameEntry, 2 * 1024 * 1024, 16384>;

struct FName {
    union {
        struct {
            int32_t ComparisonIndex;
            int32_t Number;
        };
    };

    inline FName() : ComparisonIndex(0), Number(0) {}
    inline FName(int32_t i) : ComparisonIndex(i), Number(0) {}

    // string constructor — fully guarded, crash-free
    FName(const char* nameToFind) : ComparisonIndex(0), Number(0) {
        if (!nameToFind) return;
        if (!GNames) return;

        static std::unordered_set<int> cache;
        for (auto i : cache) {
            FNameEntry* e = GNames->GetByIndex(i);
            if (e && !e->IsWide() && !std::strcmp(e->GetAnsiName(), nameToFind)) {
                ComparisonIndex = i;
                return;
            }
        }

        int32_t count = GNames->Num();
        for (int32_t i = 1; i < count; ++i) {
            FNameEntry* e = GNames->GetByIndex(i);
            if (!e) continue;
            if (e->IsWide()) continue;
            if (!std::strcmp(e->GetAnsiName(), nameToFind)) {
                cache.insert(i);
                ComparisonIndex = i;
                return;
            }
        }
    }

    static TNameEntryArray* GNames;
    static inline TNameEntryArray* GetNamesPtr() { return GNames; }

    inline const char* GetName() const {
        if (!GNames) return "<no-gnames>";
        FNameEntry* e = GNames->GetByIndex(ComparisonIndex);
        if (!e) return "<null>";
        if (e->IsWide()) return "<wide>";
        return e->GetAnsiName();
    }

    inline bool operator==(const FName& other) const {
        return ComparisonIndex == other.ComparisonIndex;
    }
};

// static member definition — header-only ke liye inline
inline TNameEntryArray* FName::GNames = nullptr;
} // namespace nosdk
// ==============================================================================
// 1. RAW STRUCTS (Memory Layout)
// ==============================================================================
nosdk::TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr))
        return nullptr;

    using FnType = nosdk::TNameEntryArray *(*)();
    auto fn = reinterpret_cast<FnType>(fnAddr);
    nosdk::TNameEntryArray* arr = fn();

    // validate before storing — crash se pehle pakdo
    if (!arr) return nullptr;
    if (arr->Num() <= 0) return nullptr;

    return arr;
}

namespace off {
    // ============ WORLD ============
    constexpr uintptr_t FUN            = 0x1019A422C;
    constexpr uintptr_t DATA           = 0x10A029E80;
    constexpr uintptr_t ACTORARRAY_FUN = 0x105C96B1C;

    // ============ WORLD CHAIN ============
    constexpr uintptr_t UWORLD_PERSISTENTLEVEL = 0x30;
    constexpr uintptr_t UWORLD_NETDRIVER       = 0x38;
    constexpr uintptr_t NETDRIVER_SERVERCONN   = 0x78;
    constexpr uintptr_t SERVERCONN_PLAYERCTRL  = 0x30;

    // ============ CHARACTER ============
    constexpr uintptr_t PC_ROOTCOMPONENT = 0x208;
    constexpr uintptr_t CHAR_PLAYERKEY   = 0x990;
    constexpr uintptr_t CTRL_PLAYERKEY   = 0x920;
    constexpr uintptr_t CHAR_TEAMID      = 0x9a8;
    constexpr uintptr_t BDEAD            = 0xe8c;
    constexpr uintptr_t BHIDDEN          = 0xe8;
    constexpr uintptr_t BENSURE          = 0xa69;

    // ============ HEALTH ============
    constexpr uintptr_t HEALTH          = 0xe70;  // STExtraCharacter::Health (float)
    constexpr uintptr_t HEALTHMAX       = 0xe74;  // STExtraCharacter::HealthMax (float)
    constexpr uintptr_t NEARDEATHBREATH = 0x1cb0; // STExtraBaseCharacter::NearDeathBreath (float)

    // ============ SCENE ============
    constexpr uintptr_t SCENE_RELATIVELOCATION = 0x1e4;
    constexpr uintptr_t SCENE_WORLDLOCATION    = 0x218;

    // ============ CANVAS ============
    constexpr uintptr_t CANVAS_SIZEX = 0x40;
    constexpr uintptr_t CANVAS_SIZEY = 0x44;

 constexpr uintptr_t MESH            = 0x510;
constexpr uintptr_t BONE_ARRAY_DATA  = 0x0CE0;
constexpr uintptr_t BONE_ARRAY_COUNT = 0x0CE8;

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

UWorld* GetFullWorld() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return nullptr;
    using Fn = UWorld*(*)(uintptr_t);
    return reinterpret_cast<Fn>(slide + off::FUN)(slide + off::DATA);
}

// ---- safe read helper ----
template <typename T>
static inline T safe_read(uintptr_t addr) {
    if (!addr) return T{};
    return *reinterpret_cast<T*>(addr);
}

// ---- GetActors, safe_read ke saath ----
std::vector<AActor*> GetActors() {
    auto World = GetFullWorld();
    if (!World) return {};

    auto PersistentLevel = safe_read<ULevel*>((uintptr_t)World + 0x30); // SDK se hi tha, offset bhi de diya
    if (!PersistentLevel) return {};

    struct GovnoArray { uintptr_t base; int32_t count; int32_t max; };

    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return {};

    using ActorArrayFn = GovnoArray*(*)(uintptr_t);
    auto actorArrayFn = reinterpret_cast<ActorArrayFn>(slide + off::ACTORARRAY_FUN);

    GovnoArray* arr = actorArrayFn((uintptr_t)PersistentLevel);
    if (!arr || arr->count <= 0) return {};

    std::vector<AActor*> actors;
    actors.reserve(arr->count);
    for (int i = 0; i < arr->count; i++) {
        uintptr_t Actor = safe_read<uintptr_t>(arr->base + i * sizeof(uintptr_t));
        if (Actor)
            actors.push_back(reinterpret_cast<AActor*>(Actor));
    }
    return actors;
}

void DrawLine(UCanvas* Canvas, FVector2D posFrom, FVector2D posTo, float Thickness, FLinearColor Color) {
    Canvas->K2_DrawLine({posFrom.X, posFrom.Y}, {posTo.X, posTo.Y}, Thickness, Color);
}

void DrawFilledRectangle(UCanvas* Canvas, float X, float Y, float W, float H, FLinearColor Color) {
    // Android: drawList->AddRectFilled(ImVec2(X, Y), ImVec2(X - W, Y - H), Color);
    // Canvas equivalent: X se X-W tak, Y se Y-H tak
    float startY = Y - H;
    float endY   = Y;

    for (float i = startY; i < endY; i += 1.f) {
        Canvas->K2_DrawLine(FVector2D{ X - W, i }, FVector2D{ X, i }, 1.f, Color);
    }
}

void DrawText(UCanvas* Canvas, FString Text, FVector2D Pos, FLinearColor Color, FLinearColor OutlineColor, int FontSize, bool isCenter) {
    if (!Canvas || !Font)
        return;
    Font->LegacyFontSize = FontSize;
    Canvas->K2_DrawText(Font, Text, Pos, Color, 1.f, {}, {}, isCenter, false, true, OutlineColor);
    Font->LegacyFontSize = 13;
}

void Drawtext(UCanvas* Canvas, FString Text, FVector2D Pos, FLinearColor Color, FLinearColor OutlineColor, int FontSize, bool isCenter) {
    if (!Canvas || !Font)
        return;
    Font->LegacyFontSize = FontSize;
    Canvas->K2_DrawText(Font, Text, Pos, Color, 1.f, {}, {}, isCenter, false, false, OutlineColor);
    Font->LegacyFontSize = 14;
}
void DrawTextSafe(UCanvas* Canvas, FString Text, FVector2D Pos, FLinearColor Color, int size = 12) {
    if (!Font || !Canvas) return;
    Font->LegacyFontSize = size;
    Canvas->K2_DrawText(Font, Text, Pos, Color, 1.0f, FLinearColor(0,0,0,0), FVector2D(0,0), true, true, true, FLinearColor(0,0,0,1));
}
void DrawFilledRect(UCanvas* Canvas, FVector2D initial_pos, float w, float h, FLinearColor Color)
{
    for (float i = 0.f; i < h; i += 1.f)
    Canvas->K2_DrawLine(FVector2D(initial_pos.X, initial_pos.Y + i), FVector2D(initial_pos.X + w, initial_pos.Y + i), 1.f, Color);
}


void *LoadFont() {
    while (!Font) {
        Font = UObject::FindObject<UFont>(std::string("Font RobotoTiny.RobotoTiny"));
        sleep(1);
    }
    return 0;
} //ye offset base karna hai sdk offset base wala

struct Matrix
{
    float m[4][4];
};


Matrix GetMatrix() {
    static UCanvas* Canvas = nullptr;
    if (!Canvas) Canvas = UObject::FindObject<UCanvas>("Canvas Transient.DebugCanvasObject");
    if (!Canvas) return Matrix{};
    return safe_read<Matrix>((uintptr_t)Canvas + 0x270);
}


bool WorldToScreenPlayer(FVector pos, FVector& screen, int* distance) {
    Matrix ViewMatrix = GetMatrix();
    screen = {};
    *distance = 0;

    float screenW = (ViewMatrix.m[0][3] * pos.X) + (ViewMatrix.m[1][3] * pos.Y)
                  + (ViewMatrix.m[2][3] * pos.Z + ViewMatrix.m[3][3]);
    if (screenW < 0.0001f) return false;

    *distance = (int)(screenW / 100);

    float screenY = (ViewMatrix.m[0][1] * pos.X) + (ViewMatrix.m[1][1] * pos.Y)
                  + (ViewMatrix.m[2][1] * (pos.Z + 85) + ViewMatrix.m[3][1]);
    float screenX = (ViewMatrix.m[0][0] * pos.X) + (ViewMatrix.m[1][0] * pos.Y)
                  + (ViewMatrix.m[2][0] * pos.Z + ViewMatrix.m[3][0]);

    float W = (float)g_screenWidth;
    float H = (float)g_screenHeight;

    screen.Y = (H / 2.f) - (H / 2.f) * screenY / screenW;
    screen.X = (W / 2.f) + (W / 2.f) * screenX / screenW;

    float y1 = (H / 2.f) - (ViewMatrix.m[0][1] * pos.X + ViewMatrix.m[1][1] * pos.Y
               + ViewMatrix.m[2][1] * (pos.Z - 95) + ViewMatrix.m[3][1]) * (H / 2.f) / screenW;
    screen.Z = y1 - screen.Y;

    return !(screen.X == 0 && screen.Y == 0 && screen.Z == 0);
}

bool WorldToScreenBone(FVector Position, FVector2D* Screen) {
    Matrix ViewMatrix = GetMatrix();

    float ScreenW = (ViewMatrix.m[0][3] * Position.X) + (ViewMatrix.m[1][3] * Position.Y)
                  + (ViewMatrix.m[2][3] * Position.Z + ViewMatrix.m[3][3]);
    if (ScreenW < 0.0001f) return false;

    ScreenW = 1.f / ScreenW;
    float SightX = ((float)g_screenWidth  / 2.f);
    float SightY = ((float)g_screenHeight / 2.f);

    Screen->X = SightX + (ViewMatrix.m[0][0] * Position.X + ViewMatrix.m[1][0] * Position.Y
               + ViewMatrix.m[2][0] * Position.Z + ViewMatrix.m[3][0]) * ScreenW * SightX;
    Screen->Y = SightY - (ViewMatrix.m[0][1] * Position.X + ViewMatrix.m[1][1] * Position.Y
               + ViewMatrix.m[2][1] * Position.Z + ViewMatrix.m[3][1]) * ScreenW * SightY;

    return true;
}







void DrawPlayerESP(UCanvas* Canvas) {
    if (!Canvas || !localPlayer || !localPlayerController) return;

    int totalEnemies = 0, totalBots = 0;

    uint32_t lKey  = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_PLAYERKEY);
    uint32_t lTeam = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_TEAMID);

    auto myRoot = safe_read<USceneComponent*>((uintptr_t)localPlayer + off::PC_ROOTCOMPONENT);
    if (!myRoot) return;
    FVector myLoc = safe_read<FVector>((uintptr_t)myRoot + off::SCENE_RELATIVELOCATION);

    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !IsValidPtr((uintptr_t)Actor)) continue;
        if (!Actor->IsA(ASTExtraPlayerCharacter::StaticClass())) continue;

        auto Player = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);
        auto hisRoot = safe_read<USceneComponent*>((uintptr_t)Player + off::PC_ROOTCOMPONENT);
        if (!hisRoot) continue;

        uint32_t pKey  = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_PLAYERKEY);
        uint32_t pTeam = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_TEAMID);
        bool dead   = safe_read<bool>((uintptr_t)Player + off::BDEAD);
        bool hidden = safe_read<bool>((uintptr_t)Player + off::BHIDDEN);
        bool isBot  = safe_read<bool>((uintptr_t)Player + off::BENSURE);

        if (pKey == lKey || pTeam == lTeam || dead || hidden) continue;

        FVector hisLoc = hisRoot->K2_GetComponentLocation();//safe_read<FVector>((uintptr_t)hisRoot + off::SCENE_WORLDLOCATION);
        float dx = hisLoc.X - myLoc.X, dy = hisLoc.Y - myLoc.Y, dz = hisLoc.Z - myLoc.Z;
        float Distance = sqrtf(dx*dx + dy*dy + dz*dz) / 100.f;
        if (Distance > 500.f) continue;

        if (isBot) totalBots++; else totalEnemies++;

        FVector HeadBone = Player->GetBonePos("Head", {});
        bool IsVisible = localPlayerController->LineOfSightTo(
         localPlayerController->PlayerCameraManager, HeadBone, true);

        FLinearColor Color;
        if (isBot && IsVisible)        Color = FLinearColor(0,1,0,1);
        else if (!isBot && IsVisible)  Color = FLinearColor(0,1,0,1);
        else if (!isBot && !IsVisible) Color = FLinearColor(1,0,0,1);
        else                           Color = FLinearColor(1,1,1,1);

       auto rootc = safe_read<USceneComponent*>((uintptr_t)Player + off::PC_ROOTCOMPONENT);
       if (!rootc) continue;

        FVector PlayerPos = rootc->K2_GetComponentLocation();//safe_read<FVector>((uintptr_t)rootc + off::SCENE_WORLDLOCATION);  // SDK, confirmed
        FVector Screen;
        int distanceX;
        if (!WorldToScreenPlayer(PlayerPos, Screen, &distanceX)) continue;

        FVector HeadPos = Player->GetBonePos("Head", {});
        FVector RootPos = Player->GetBonePos("Root", {});

// naya — yeh dalo:
//FVector HeadPos = GetBonePos((uintptr_t)Player, 6);
//FVector RootPos = GetBonePos((uintptr_t)Player, 0);

        FVector2D HeadPosition, RootPosition; 
        if (!WorldToScreenBone(HeadPos, &HeadPosition) ||
            !WorldToScreenBone(RootPos, &RootPosition)) continue;

        if (isLineEsp) {
        DrawLine(Canvas, {(float)g_screenWidth / 2, 0}, {HeadPosition.X, HeadPosition.Y}, 2.0f, Color);
}

        if (isLineEsp) {
            
    float MaxHP = safe_read<float>((uintptr_t)Player + off::HEALTHMAX);
    float health = safe_read<float>((uintptr_t)Player + off::HEALTH);
    float KnockHealth = safe_read<float>((uintptr_t)Player + off::NEARDEATHBREATH);

    // Background
    DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5), FLinearColor(0,0,0,1));

    // Health Fill
    if (health > 70.0f) {
        DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(0,1,0,1));
    }
    else if (health > 30.0f && health <= 70.0f) {
        DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(1,1,0,1));
    }
    else if (health > 0.0f && health <= 30.0f) {
        DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(1,0,0,1));
    }
    else if (health <= 0) {
        DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * KnockHealth / MaxHP, FLinearColor(1,0,0,1));
    }
        }
        }
    }




void DrawMSG(UCanvas* Canvas) {
    if (!Canvas || !Font) return;
       
    g_screenWidth  = Canvas->SizeX;
    g_screenHeight = Canvas->SizeY;

    // Clean watermark
    DrawTextSafe(Canvas, FString(" @1hac134"), 
                 FVector2D(g_screenWidth - 110.f, g_screenHeight - 45.f), 
                 FLinearColor(1.0f, 0.15f, 0.15f, 0.9f), 16);
}


// ==========================================
// ========== HOOKING =======================
// ==========================================
/*void* (*oriCheatbot)(UGameViewportClient* ViewportClient, UCanvas* Canvas);
// ---- hook, safe_read ke saath ----
void* hookCheatbot(UGameViewportClient* ViewportClient, UCanvas* Canvas) {
    if (!Canvas) return nullptr;
    g_screenWidth  = Canvas->SizeX;
    g_screenHeight = Canvas->SizeY;

    static bool loadFont = false;
    if (!loadFont) { LoadFont(); loadFont = true; }
    if (!Font) return nullptr;

    auto GWorld = GetFullWorld();
    if (GWorld) {
        auto NetDriver = safe_read<UNetDriver*>((uintptr_t)GWorld + off::UWORLD_NETDRIVER);
        if (NetDriver) {
            auto ServerConnection = safe_read<UNetConnection*>((uintptr_t)NetDriver + off::NETDRIVER_SERVERCONN);
            if (ServerConnection) {
                localPlayerController = safe_read<ASTExtraPlayerController*>(
                    (uintptr_t)ServerConnection + off::SERVERCONN_PLAYERCTRL);

    if (localPlayerController) {
    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !IsValidPtr((uintptr_t)Actor)) continue;
        if (!Actor->IsA(ASTExtraPlayerCharacter::StaticClass())) continue;

        auto P = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);
        if (!safe_read<USceneComponent*>((uintptr_t)P + off::PC_ROOTCOMPONENT)) continue;

        // playerkey compare — offset-base
        uint32_t pKey = safe_read<uint32_t>((uintptr_t)P + off::CHAR_PLAYERKEY);
        uint32_t cKey = safe_read<uint32_t>((uintptr_t)localPlayerController + off::CTRL_PLAYERKEY);

        printf("[key] pKey=%u cKey=%u\n", pKey, cKey);   // test print

        if (pKey == cKey) {
            localPlayer = P;
            break;
                   }
                 }
               }
            }
        }
    }

    DrawMSG(Canvas);
    DrawPlayerESP(Canvas);
    return oriCheatbot(ViewportClient, Canvas);
}

*/

void* (*oriCheatbot)(UGameViewportClient* ViewportClient, UCanvas* Canvas);
void* hookCheatbot(UGameViewportClient* ViewportClient, UCanvas* Canvas) {
    if (!Canvas) return nullptr;
    g_screenWidth  = Canvas->SizeX;
    g_screenHeight = Canvas->SizeY;

    static bool loadFont = false;
    if (!loadFont) { LoadFont(); loadFont = true; }
    if (!Font) return nullptr;

    auto GWorld = GetFullWorld();
    if (GWorld) {
        auto NetDriver = safe_read<UNetDriver*>((uintptr_t)GWorld + off::UWORLD_NETDRIVER);
        if (NetDriver) {
            auto ServerConnection = safe_read<UNetConnection*>((uintptr_t)NetDriver + off::NETDRIVER_SERVERCONN);
            if (ServerConnection) {
                localPlayerController = safe_read<ASTExtraPlayerController*>(
                    (uintptr_t)ServerConnection + off::SERVERCONN_PLAYERCTRL);

    if (localPlayerController) {
        auto Actors = GetActors();
        for (auto& Actor : Actors) {
            if (!Actor || !IsValidPtr((uintptr_t)Actor)) continue;
            if (!Actor->IsA(ASTExtraPlayerCharacter::StaticClass())) continue;

            auto P = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);
            if (!safe_read<USceneComponent*>((uintptr_t)P + off::PC_ROOTCOMPONENT)) continue;

            uint32_t pKey = safe_read<uint32_t>((uintptr_t)P + off::CHAR_PLAYERKEY);
            uint32_t cKey = safe_read<uint32_t>((uintptr_t)localPlayerController + off::CTRL_PLAYERKEY);

           if (pKey == cKey) {
            localPlayer = P;
            break;
                   }
                 }
               }
            }
        }
    }

   
/*static bool dumped = false;
if (!dumped && localPlayerController) {
    auto DumpActors = GetActors();
    for (auto& Actor : DumpActors) {
        if (!Actor || !IsValidPtr((uintptr_t)Actor)) continue;
        if (!Actor->IsA(ASTExtraPlayerCharacter::StaticClass())) continue;
        auto P = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);

        uint32_t pKey = safe_read<uint32_t>((uintptr_t)P + off::CHAR_PLAYERKEY);
        uint32_t cKey = safe_read<uint32_t>((uintptr_t)localPlayerController + off::CTRL_PLAYERKEY);
        if (pKey == cKey) continue; // khud skip

        // Mesh SDK se lo
        auto Mesh = P->Mesh;
        if (!Mesh) continue;

        const char* boneNames[] = {
            "Root", "Pelvis",
            "Spine_01", "Spine_02", "Spine_03",
            "Neck_01", "Head",
            "Clavicle_L", "Clavicle_R",
            "UpperArm_L", "UpperArm_R",
            "LowerArm_L", "LowerArm_R",
            "Hand_L", "Hand_R",
            "Thigh_L", "Thigh_R",
            "Calf_L", "Calf_R",
            "Foot_L", "Foot_R"
        };

        NSString* docPath = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/bones.txt"];
        FILE* f = fopen([docPath UTF8String], "w");
        if (!f) f = fopen("/tmp/bones.txt", "w");

        if (f) {
            fprintf(f, "=== BONE INDEX DUMP ===\n\n");
            for (int i = 0; i < 21; i++) {
                FName boneFName(boneNames[i]); // FName construct
                int idx = Mesh->GetBoneIndex(boneFName);
                FVector pos = P->GetBonePos(boneNames[i], {});
                fprintf(f, "[idx=%3d] %-20s X=%8.1f Y=%8.1f Z=%8.1f\n",
                        idx, boneNames[i], pos.X, pos.Y, pos.Z);
            }
            fclose(f);
            dumped = true;
            printf("[dump] SAVED\n");
        } else {
            printf("[dump] fopen failed errno=%d\n", errno);
        }
        break;
    }
}
*/
    
    DrawMSG(Canvas);
    DrawPlayerESP(Canvas);
    return oriCheatbot(ViewportClient, Canvas);
}



void *botcheatxd() {
    if (!Cheatbotlp) return 0;
    
    static bool hooked = false;
    if (hooked) return 0;
    
    auto CheatBotObj = (FUObjectArray *)(CHEATBOTOWNER());
    if (!CheatBotObj) return 0;
    
    auto gobjects = CheatBotObj->ObjObjects;
    for (int i = 0; i < gobjects.Num(); i++) {
        if (auto obj = gobjects.GetByIndex(i)) {
            if (obj->IsA(UGameViewportClient::StaticClass())) {
                auto View = (UGameViewportClient *)obj;
                auto vTable = (void**)(View->VTable);
                if (vTable && vTable[134] != (void*)hookCheatbot) {
                    UScriptHelperClient::MessageBoxExt(L"Kidss", L"Fuck");
                    oriCheatbot = decltype(oriCheatbot)(vTable[134]);
                    vTable[134] = (void*)hookCheatbot;
                    hooked = true;
                    break;
                }
            }
        }
    }
    return 0;
}

// ==========================================
// ========== IMGUI MENU ====================
// ==========================================

@implementation metalbiew
- (MTKView *)mtkView { return (MTKView *)self.view; }
- (void)loadView { self.view = [[MTKView alloc] initWithFrame:CGRectMake(0, 0, kWidth, kHeight)]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.mtkView.device = self.device;
    self.mtkView.delegate = self;
    self.mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    self.mtkView.backgroundColor = [UIColor clearColor];
    self.mtkView.clipsToBounds = YES;
}

- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil {
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    _device = MTLCreateSystemDefaultDevice();
    _commandQueue = [_device newCommandQueue];
    if (!self.device) abort();
    
    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGuiIO& io = ImGui::GetIO();
    ImGui::StyleColorsDark();
    
    NSString *fontPath = @"/System/Library/Fonts/CoreAddition/Verdana.ttf";
    io.Fonts->AddFontFromFileTTF(fontPath.UTF8String, 18.0f);
    ImGui_ImplMetal_Init(_device);
    return self;
}

- (void)drawInMTKView:(MTKView*)view {
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    CGFloat framebufferScale = view.window.screen.nativeScale;
    io.DisplayFramebufferScale = ImVec2(framebufferScale, framebufferScale);
    io.DeltaTime = 1 / float(view.preferredFramesPerSecond ?: 60);
    
    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    
    if (MenDeal) [self.view setUserInteractionEnabled:YES];
    else [self.view setUserInteractionEnabled:NO];
    
    MTLRenderPassDescriptor* renderPassDescriptor = view.currentRenderPassDescriptor;
    if (renderPassDescriptor != nil) {
        id <MTLRenderCommandEncoder> renderEncoder = [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];
        ImGui_ImplMetal_NewFrame(renderPassDescriptor);
        ImGui::NewFrame();
        
        if (MenDeal) {
            ImGui::SetNextWindowSize(ImVec2(300, 280), ImGuiCond_FirstUseEver);
            ImGui::Begin("IQ9999 Menu", &MenDeal, ImGuiWindowFlags_NoCollapse);
            ImGui::TextColored(ImVec4(1.0f, 0.2f, 0.2f, 1.0f), "BGMI iOS Internal");
            ImGui::Separator();
            ImGui::Checkbox("Line ESP", &isLineEsp);
            ImGui::Checkbox("Skeleton", &IsBone);
            ImGui::Checkbox("Name + Dist", &isTextEsp);
            ImGui::Checkbox("Health Bar", &isHpBarEsp);
            ImGui::Separator();
            if (ImGui::Button("CLOSE", ImVec2(ImGui::GetWindowWidth() - 20, 32))) {
                MenDeal = false;
            }
            ImGui::End();
        }
        
        ImGui::Render();
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commandBuffer, renderEncoder);
        [renderEncoder endEncoding];
        [commandBuffer presentDrawable:view.currentDrawable];
    }
    [commandBuffer commit];
}

- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {}

- (void)updateIOWithTouchEvent:(UIEvent *)event {
    UITouch *anyTouch = event.allTouches.anyObject;
    CGPoint touchLocation = [anyTouch locationInView:self.view];
    ImGuiIO &io = ImGui::GetIO();
    io.MousePos = ImVec2(touchLocation.x, touchLocation.y);
    
    BOOL hasActiveTouch = NO;
    for (UITouch *touch in event.allTouches) {
        if (touch.phase != UITouchPhaseEnded && touch.phase != UITouchPhaseCancelled) {
            hasActiveTouch = YES;
            break;
        }
    }
    io.MouseDown[0] = hasActiveTouch;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIOWithTouchEvent:event];
    if (event.allTouches.count >= 3) MenDeal = !MenDeal;
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self updateIOWithTouchEvent:event]; }
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self updateIOWithTouchEvent:event]; }
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { [self updateIOWithTouchEvent:event]; }
@end

// ==========================================
// ========== INITIALIZATION ================
// ==========================================

@implementation JHCJDrawView

+ (void)load {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10* NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if(Cheatbotlp) { botcheatxd(); }
    });
    nosdk::FName::GNames = nullptr;
int tries = 0;
while (!nosdk::FName::GNames && tries < 60) {
    nosdk::FName::GNames = GetGNames();
    if (!nosdk::FName::GNames) sleep(1);
    tries++;
}

if (nosdk::FName::GNames) {
    printf("[gnames] num=%d\n", nosdk::FName::GNames->Num());
    const char* n0 = nosdk::FName(0).GetName();
    printf("[gnames] idx0='%s'\n", n0 ? n0 : "?");
    int headCmp = nosdk::FName("Head").ComparisonIndex;
    const char* nh = nosdk::FName(headCmp).GetName();
    printf("[gnames] Head='%s' cmp=%d\n", nh ? nh : "?", headCmp);
} else {
    printf("[gnames] FAILED — GNames null after 60 tries\n");
}
  // FName::GNames = GetGNames();
  // while (!FName::GNames) { FName::GNames = GetGNames(); sleep(1); }
   UObject::GUObjectArray = (FUObjectArray *) (CHEATBOTOWNER());
}


@end
