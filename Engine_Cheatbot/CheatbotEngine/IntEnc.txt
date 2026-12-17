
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
#include "Bypass.h"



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
    inline bool IsValidPtr(uintptr_t addr) {
        return addr > 0x100000000ULL && addr < 0x2000000000ULL;
    }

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

TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr))
        return nullptr;

    using FnType = TNameEntryArray *(*)();
    auto fn = reinterpret_cast<FnType>(fnAddr);
    return fn();
}

namespace off {
    constexpr uintptr_t FUN            = 0x1019A422C;
    constexpr uintptr_t DATA           = 0x10A029E80;
    constexpr uintptr_t ACTORARRAY_FUN = 0x105C96B1C;

    constexpr uintptr_t UWORLD_PERSISTENTLEVEL = 0x30;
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

    constexpr uintptr_t SCENE_RELATIVELOCATION = 0x1e4;
    constexpr uintptr_t SCENE_WORLDLOCATION    = 0x220;

    constexpr uintptr_t CANVAS_SIZEX = 0x40;
    constexpr uintptr_t CANVAS_SIZEY = 0x44;

    constexpr uintptr_t MESH            = 0x510;
    constexpr uintptr_t BONE_ARRAY_DATA  = 0x0CE0;
    constexpr uintptr_t BONE_ARRAY_COUNT = 0x0CE8;
    constexpr uintptr_t DebugCanvas = 0x500;
    constexpr uintptr_t MyHUD = 0x540;
    constexpr uintptr_t PlayerCameraManager = 0x548;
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

UWorld* GetFullWorld() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return nullptr;
    using Fn = UWorld*(*)(uintptr_t);
    return reinterpret_cast<Fn>(slide + off::FUN)(slide + off::DATA);
}

template <typename T>
static inline T safe_read(uintptr_t addr) {
    if (!addr) return T{};
    return *reinterpret_cast<T*>(addr);
}

std::vector<AActor*> GetActors() {
    auto World = GetFullWorld();
    if (!World) return {};

    auto PersistentLevel = safe_read<ULevel*>((uintptr_t)World + 0x30);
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



/*
void DrawLine(UCanvas* Canvas, FVector2D posFrom, FVector2D posTo, float Thickness, FLinearColor Color) {
    Canvas->K2_DrawLine({posFrom.X, posFrom.Y}, {posTo.X, posTo.Y}, Thickness, Color);
}

void DrawFilledRectangle(UCanvas* Canvas, float X, float Y, float W, float H, FLinearColor Color) {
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


*/



/*struct Matrix {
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
}*/

/*
std::string getObjectName(uintptr_t addr) {
    if (!IsValidPtr(addr)) return "";

    int32_t idx = safe_read<int32_t>(addr + 0x18); // NamePrivate.ComparisonIndex

    static std::map<int32_t, std::string> cache;
    auto it = cache.find(idx);
    if (it != cache.end()) return it->second;
    uintptr_t GNames = ((uintptr_t ( *)())(GetShadowTrackerSlide() + 0x10491486C))();
    if (!IsValidPtr(GNames)) return "";

    uintptr_t chunk = safe_read<uintptr_t>((uintptr_t)GNames + (idx / 0x4000) * sizeof(uintptr_t));
    if (!IsValidPtr(chunk)) return "";

    uintptr_t entry = safe_read<uintptr_t>(chunk + (idx % 0x4000) * sizeof(uintptr_t));
    if (!IsValidPtr(entry)) return "";

    char AnsiName[1024] = {0};
    memcpy(AnsiName, (void*)(entry + 0xC), sizeof(AnsiName) - 1); // 0xC confirmed

    std::string result(AnsiName);
    cache[idx] = result;
    return result;
}

bool isObjectA(uintptr_t addr, const char* name) {
    uintptr_t uclass = safe_read<uintptr_t>(addr + 0x10); // ClassPrivate confirmed
    if (!IsValidPtr(uclass)) return false;

    if (getObjectName(uclass) == name) return true;

    uintptr_t super = safe_read<uintptr_t>(uclass + 0x30); // SuperStruct confirmed
    while (IsValidPtr(super)) {
        if (getObjectName(super) == name) return true;
        super = safe_read<uintptr_t>(super + 0x30);
    }
    return false;
}

bool isObjectPlayer(uintptr_t addr) {
    return isObjectA(addr, "STExtraPlayerCharacter");
}

template<typename T>
T* FindObjectByName(const char* objectName) {
    auto CheatBotObj = (FUObjectArray*)(CHEATBOTOWNER());
    if (!CheatBotObj) return nullptr;

    auto gobjects = CheatBotObj->ObjObjects;
    for (int i = 0; i < gobjects.Num(); i++) {
        auto obj = gobjects.GetByIndex(i);
        if (!obj) continue;

        std::string name = getObjectName((uintptr_t)obj);
        if (name.find(objectName) != std::string::npos) {
            return (T*)obj;
        }
    }
    return nullptr;
}

*/

// ==========================================
// ===== Pure offset-based name system =======
// ==========================================

struct FNameSimple {
    int32_t ComparisonIndex;
    int32_t Number;
};

inline uintptr_t GetGnamePtr() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr)) return 0;
    using FnType = uintptr_t(*)();
    auto fn = reinterpret_cast<FnType>(fnAddr);
    return fn();
}

inline std::string vm_str(uintptr_t address, int max_len) {
    if (!IsValidPtr(address)) return "";
    std::vector<char> chars(max_len);
    memcpy(chars.data(), (void*)address, max_len);
    std::string str;
    for (size_t i = 0; i < chars.size(); i++) {
        if (chars[i] == '\0') break;
        str.push_back(chars[i]);
    }
    return str;
}

inline std::string GetNameByID(uint32_t index) {
    static std::map<uint32_t, std::string> cache;
    auto it = cache.find(index);
    if (it != cache.end()) return it->second;

    uint32_t ChunkIndex = index / 16384;
    uint32_t WithinChunkIndex = index % 16384;

    uintptr_t UName = GetGnamePtr();
    if (!IsValidPtr(UName)) return "";

    uintptr_t chunkArray = safe_read<uintptr_t>(UName + ChunkIndex * sizeof(uintptr_t));
    if (!IsValidPtr(chunkArray)) return "";

    uintptr_t entry = safe_read<uintptr_t>(chunkArray + WithinChunkIndex * sizeof(uintptr_t));
    if (!IsValidPtr(entry)) return "";

    std::string name = vm_str(entry + 0xC, 0xFF);
    cache[index] = name;
    return name;
}

// object ka apna instance naam
inline std::string GetFName(uintptr_t addr) {
    if (!IsValidPtr(addr)) return "";
    uint32_t id = safe_read<uint32_t>(addr + 0x18); // NamePrivate
    if (id >= 2000000) return "";
    return GetNameByID(id);
}

// class hierarchy walk — parent tak check karta hai
inline bool isObjectA(uintptr_t addr, const char* className) {
    if (!IsValidPtr(addr)) return false;
    uintptr_t uclass = safe_read<uintptr_t>(addr + 0x10); // ClassPrivate

    while (IsValidPtr(uclass)) {
        std::string name = GetFName(uclass);
        if (name.find(className) != std::string::npos) return true;
        uclass = safe_read<uintptr_t>(uclass + 0x30); // SuperStruct
    }
    return false;
}

inline bool isObjectPlayer(uintptr_t addr) {
    return isObjectA(addr, "STExtraPlayerCharacter");
}


template<typename T>
T* FindObjectByName(const char* objectName) {
    auto CheatBotObj = (FUObjectArray*)(CHEATBOTOWNER());
    if (!CheatBotObj) return nullptr;

    auto gobjects = CheatBotObj->ObjObjects;
    for (int i = 0; i < gobjects.Num(); i++) {
        auto obj = gobjects.GetByIndex(i);
        if (!obj) continue;

        std::string name = GetFName((uintptr_t)obj);
        if (name.find(objectName) != std::string::npos) {
            return (T*)obj;
        }
    }
    return nullptr;
}

void *LoadFont() {
    while (!Font) {
        static UEngine* GEngine = nullptr;
        if (!GEngine) {
             GEngine = UObject::FindObject<UEngine>("UAEGameEngine Transient.UAEGameEngine_1");
            if (!GEngine) {
                sleep(1);
                continue;
            }
        }

        // Engine ke fonts use kar (No glitch, No flicker)
        Font = GEngine->SmallFont; 
        
        if (!Font) sleep(1);
    }
    return 0;
}

void (*K2_DrawLineUI)(void* Canvas, FVector2D ScreenPositionA, FVector2D ScreenPositionB, float Thickness, FLinearColor RenderColor);
void (*K2_DrawTextUI)(void* Canvas, void* RenderFont, const FString & Text, FVector2D ScreenPosition, FLinearColor RenderColor, float Kerning, FLinearColor ShadowColor, FVector2D ShadowOffset, bool bCentreX, bool bCentreY, bool bOutlined, FLinearColor OutlineColor);
typedef unsigned char BYTE;
typedef uint32_t UINT32;


void DrawLine(void* Canvas, FVector2D posFrom, FVector2D posTo, float Thickness, FLinearColor Color) {
    K2_DrawLineUI(Canvas,{posFrom.X, posFrom.Y}, {posTo.X, posTo.Y}, Thickness, Color);
}
void DrawTextSafe(void* Canvas, FString Text, FVector2D Pos, FLinearColor Color, int size = 12) {
    if (!Font || !Canvas) return;
    Font->LegacyFontSize = size;
    K2_DrawTextUI(Canvas,Font, Text, Pos, Color, 1.0f, FLinearColor(0,0,0,0), FVector2D(0,0), true, true, true, FLinearColor(0,0,0,1));
}

void DrawFilledRectangle(void* Canvas, float X, float Y, float W, float H, FLinearColor Color) {
    float startY = Y - H;
    float endY   = Y;

    for (float i = startY; i < endY; i += 1.f) {
        K2_DrawLineUI(Canvas,FVector2D{ X - W, i }, FVector2D{ X, i }, 1.f, Color);
    }
}

bool WorldToScreen(uintptr_t PlayerController, FVector WorldPos, FVector2D& ScreenPos) {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return false;

    auto fnProject = (bool(*)(uintptr_t, FVector*, float*, int))
        (slide + 0x105BE1F84ULL);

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

    auto fnGetBoneName = (uint64_t(*)(uintptr_t, int))
        (slide + 0x105B0B400ULL);
    auto fnGetBonePos = (FVector(*)(uintptr_t, uint64_t, FVector))
        (slide + 0x102CB3FF4ULL);

    uint64_t bone = fnGetBoneName(Mesh, Idx);
    if (!bone) return {};

    return fnGetBonePos(addr, bone, Offset);
}

bool LineOfSightTo(uintptr_t object, uintptr_t Actor, FVector Pos, bool check) {
    void **VTable = *(void ***)(object);
    if (!VTable) return false;
    return ((bool (*)(uintptr_t, uintptr_t, FVector, bool))(VTable[246]))(object, Actor, Pos, check);
}
void DrawPlayerESP(void *Canvas) {
    if (!Canvas || !localPlayer || !localPlayerController) return;

    int totalEnemies = 0, totalBots = 0;

    uint32_t lKey  = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_PLAYERKEY);
    uint32_t lTeam = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_TEAMID);

    auto myRoot = safe_read<uintptr_t>((uintptr_t)localPlayer + off::PC_ROOTCOMPONENT);
    if (!IsValidPtr(myRoot)) return;
    FVector myLoc = safe_read<FVector>(myRoot + off::SCENE_WORLDLOCATION);

    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !IsValidPtr((uintptr_t)Actor)) continue;
        if (!isObjectPlayer((uintptr_t)Actor)) continue;
         if (Actor == localPlayer) continue;
         auto Player = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);
     //   if (!Actor->IsA(ASTExtraPlayerCharacter::StaticClass())) continue;

    //    auto Player = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);

        uint32_t pKey  = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_PLAYERKEY);
        uint32_t pTeam = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_TEAMID);
        bool dead   = safe_read<bool>((uintptr_t)Player + off::BDEAD);
        bool hidden = safe_read<bool>((uintptr_t)Player + off::BHIDDEN);
        bool isBot  = safe_read<bool>((uintptr_t)Player + off::BENSURE);

        if (pKey == lKey || pTeam == lTeam || dead || hidden) continue;

        auto hisRoot = safe_read<uintptr_t>((uintptr_t)Player + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(hisRoot)) continue;

        FVector hisLoc = safe_read<FVector>(hisRoot + off::SCENE_WORLDLOCATION);
        float dx = hisLoc.X - myLoc.X, dy = hisLoc.Y - myLoc.Y, dz = hisLoc.Z - myLoc.Z;
        float Distance = sqrtf(dx*dx + dy*dy + dz*dz) / 100.f;
        if (Distance > 500.f) continue;

        if (isBot) totalBots++; else totalEnemies++;

          
        // ESP ke andar:
        //FVector HeadBone = Player->GetBonePos("Head", {}); // SDK wala hi rahega
        // DrawPlayerESP
        FVector HeadBone  = GetBonePos((uintptr_t)Player, 6);
        uintptr_t CameraManager = safe_read<uintptr_t>((uintptr_t)localPlayerController + off::PlayerCameraManager);
        if (!IsValidPtr(CameraManager)) continue; // Agar camera manager nahi hai toh skip karo
        bool IsVisible = LineOfSightTo((uintptr_t)localPlayerController, CameraManager, HeadBone, true);

        FLinearColor Color;
        if (isBot && IsVisible)        Color = FLinearColor(0,1,0,1);
        else if (!isBot && IsVisible)  Color = FLinearColor(0,1,0,1);
        else if (!isBot && !IsVisible) Color = FLinearColor(1,0,0,1);
        else                           Color = FLinearColor(1,1,1,1);

        FVector PlayerPos = hisLoc;
      
        FVector2D PlayerScreen;
        if (!WorldToScreen((uintptr_t)localPlayerController, PlayerPos, PlayerScreen)) continue;

FVector2D TopScreen, BotScreen;
WorldToScreen((uintptr_t)localPlayerController,
    {PlayerPos.X, PlayerPos.Y, PlayerPos.Z + 85.f}, TopScreen);
WorldToScreen((uintptr_t)localPlayerController,
    {PlayerPos.X, PlayerPos.Y, PlayerPos.Z - 95.f}, BotScreen);
        float BoxHeight = BotScreen.Y - TopScreen.Y;
        

        FVector HeadPos  = GetBonePos((uintptr_t)Player, 6);
        FVector RootPos  = GetBonePos((uintptr_t)Player, 0);
        
          
        
       /* FVector2D HeadPosition, RootPosition;
        if (!WorldToScreenBone(HeadPos, &HeadPosition) ||
            !WorldToScreenBone(RootPos, &RootPosition)) continue;*/
    FVector2D HeadPosition, RootPosition;
if (!WorldToScreen((uintptr_t)localPlayerController, HeadPos, HeadPosition) ||
    !WorldToScreen((uintptr_t)localPlayerController, RootPos, RootPosition))
    continue;

        if (isLineEsp) {
            DrawLine(Canvas, {(float)g_screenWidth / 2, 0}, {HeadPosition.X, HeadPosition.Y}, 2.0f, Color);
        }
        if (isLineEsp) {
    float MaxHP      = safe_read<float>((uintptr_t)Player + off::HEALTHMAX);
    float health     = safe_read<float>((uintptr_t)Player + off::HEALTH);
    float KnockHealth = safe_read<float>((uintptr_t)Player + off::NEARDEATHBREATH);

    DrawFilledRectangle(Canvas,
        PlayerScreen.X - (BoxHeight / 4) - 4,
        (PlayerScreen.Y - 5) + (BoxHeight + 5),
        3, (BoxHeight + 5), FLinearColor(0,0,0,1));

    if (health > 70.0f)
        DrawFilledRectangle(Canvas,
            PlayerScreen.X - (BoxHeight / 4) - 4,
            (PlayerScreen.Y - 5) + (BoxHeight + 5),
            3, (BoxHeight + 5) * health / MaxHP, FLinearColor(0,1,0,1));
    else if (health > 30.0f && health <= 70.0f)
        DrawFilledRectangle(Canvas,
            PlayerScreen.X - (BoxHeight / 4) - 4,
            (PlayerScreen.Y - 5) + (BoxHeight + 5),
            3, (BoxHeight + 5) * health / MaxHP, FLinearColor(1,1,0,1));
    else if (health > 0.0f && health <= 30.0f)
        DrawFilledRectangle(Canvas,
            PlayerScreen.X - (BoxHeight / 4) - 4,
            (PlayerScreen.Y - 5) + (BoxHeight + 5),
            3, (BoxHeight + 5) * health / MaxHP, FLinearColor(1,0,0,1));
    else if (health <= 0)
        DrawFilledRectangle(Canvas,
            PlayerScreen.X - (BoxHeight / 4) - 4,
            (PlayerScreen.Y - 5) + (BoxHeight + 5),
            3, (BoxHeight + 5) * KnockHealth / MaxHP, FLinearColor(1,0,0,1));
}

       /* if (isLineEsp) {
            float MaxHP      = safe_read<float>((uintptr_t)Player + off::HEALTHMAX);
            float health     = safe_read<float>((uintptr_t)Player + off::HEALTH);
            float KnockHealth = safe_read<float>((uintptr_t)Player + off::NEARDEATHBREATH);

            DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5), FLinearColor(0,0,0,1));

            if (health > 70.0f)
                DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(0,1,0,1));
            else if (health > 30.0f && health <= 70.0f)
                DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(1,1,0,1));
            else if (health > 0.0f && health <= 30.0f)
                DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * health / MaxHP, FLinearColor(1,0,0,1));
            else if (health <= 0)
                DrawFilledRectangle(Canvas, Screen.X - (Screen.Z / 4) - 4, (Screen.Y - 5) + (Screen.Z + 5), 3, (Screen.Z + 5) * KnockHealth / MaxHP, FLinearColor(1,0,0,1));
        }*/
    }
}


void DrawMSG(void* Canvas) {
    if (!Canvas || !Font) return;

    g_screenWidth  = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEX);
    g_screenHeight = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEY);

    DrawTextSafe(Canvas, FString("@1hac134"),
                 FVector2D(g_screenWidth - 110.f, g_screenHeight - 45.f),
                 FLinearColor(1.0f, 0.15f, 0.15f, 0.9f), 16);
}

// ==========================================
// ========== HOOKING =======================
// ==========================================

void* (*oriCheatbot)(void *ViewportClient, void *Canvas);
void* hookCheatbot(void *ViewportClient, void *Canvas) {
    if (!Canvas) return nullptr;
    g_screenWidth  = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEX);
    g_screenHeight = safe_read<int32_t>((uintptr_t)Canvas + off::CANVAS_SIZEY);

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
                        if (!isObjectPlayer((uintptr_t)Actor)) continue;
                        if (Actor == localPlayer) continue;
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

    DrawMSG(Canvas);
    DrawPlayerESP(Canvas);
    return oriCheatbot(ViewportClient, Canvas);
}

/*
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
                    
                    
                    oriCheatbot = decltype(oriCheatbot)(vTable[134]);
                    vTable[134] = (void*)hookCheatbot;
                    hooked = true;
                    break;
                }
            }
        }
    }
    return 0;
}*/

void *botcheatxd() {
    if (!Cheatbotlp) return 0;

    static bool hooked = false;
    if (hooked) return 0;

    auto CheatBotObj = (FUObjectArray *)(CHEATBOTOWNER()); // yeh bhi fresh call hai, g_GObjectArray ki zaroorat nahi
    if (!CheatBotObj) return 0;

    auto gobjects = CheatBotObj->ObjObjects;
    for (int i = 0; i < gobjects.Num(); i++) {
        auto obj = gobjects.GetByIndex(i);
        if (!obj) continue;

        if (isObjectA((uintptr_t)obj, "GameViewportClient")) {
            auto View = (UGameViewportClient *)obj;
            auto vTable = (void**)(View->VTable);
            if (vTable && vTable[134] != (void*)hookCheatbot) {
                oriCheatbot = decltype(oriCheatbot)(vTable[134]);
                vTable[134] = (void*)hookCheatbot;
                hooked = true;
                break;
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
   FName::GNames = GetGNames();
   while (!FName::GNames) { FName::GNames = GetGNames(); sleep(1); }
   UObject::GUObjectArray = (FUObjectArray *) (CHEATBOTOWNER());

    *(uintptr_t *) &K2_DrawLineUI = GetShadowTrackerSlide() + 0x10601E894;
    *(uintptr_t *) &K2_DrawTextUI = GetShadowTrackerSlide() + 0x10601EB1C;
}


@end
