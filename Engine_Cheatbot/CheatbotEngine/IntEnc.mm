// IntEnc.mm — ImGui Metal overlay + ESP (DrawESP from imgui.txt) + UCanvas fallback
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

// for imgui.txt ESP
float glWidth  = 0;
float glHeight = 0;
float density = 1.0f;

// ==========================================
// ========== CLASS DECLARATION =============
// ==========================================
@interface metalbiew : UIViewController <MTKViewDelegate>
@property (nonatomic, strong) MTKView *mtkView;
@property (nonatomic, strong) id <MTLDevice> device;
@property (nonatomic, strong) id <MTLCommandQueue> commandQueue;
@property (nonatomic, strong) UIWindow *overlayWindow;
+ (instancetype)sharedInstance;
@end

static metalbiew *g_menu = nil;

// ==========================================
// ========== HELPERS =======================
// ==========================================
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

uintptr_t CHEATBOTOWNER() { return GetShadowTrackerAddr(0x109E108E8ULL); }

TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr)) return nullptr;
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
        if (Actor) actors.push_back(reinterpret_cast<AActor*>(Actor));
    }
    return actors;
}

// ---- name system ----
struct FNameSimple { int32_t ComparisonIndex; int32_t Number; };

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

template<typename T>
T* FindObjectByName(const char* objectName) {
    auto CheatBotObj = (FUObjectArray*)(CHEATBOTOWNER());
    if (!CheatBotObj) return nullptr;
    auto gobjects = CheatBotObj->ObjObjects;
    for (int i = 0; i < gobjects.Num(); i++) {
        auto obj = gobjects.GetByIndex(i);
        if (!obj) continue;
        std::string name = GetFName((uintptr_t)obj);
        if (name.find(objectName) != std::string::npos) return (T*)obj;
    }
    return nullptr;
}

void *LoadFont() {
    while (!Font) {
        static UEngine* GEngine = nullptr;
        if (!GEngine) {
            GEngine = UObject::FindObject<UEngine>("UAEGameEngine Transient.UAEGameEngine_1");
            if (!GEngine) { sleep(1); continue; }
        }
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
    void **VTable = *(void ***)(object);
    if (!VTable) return false;
    return ((bool (*)(uintptr_t, uintptr_t, FVector, bool))(VTable[246]))(object, Actor, Pos, check);
}

ImColor outlinecolor = IM_COL32(10, 10, 10, 255);

void DrawBoxEnemy(ImDrawList *draw, ImVec2 X, ImVec2 Y, float thicc, float rounding, int color)
{
    draw->AddLine({X.x, X.y}, {Y.x, Y.y}, color, thicc);
}

void DrawLine(ImDrawList *draw, FVector2D origin, FVector2D dest, ImColor color, float thickness = 3.0f)
{
    draw->AddLine({origin.X, origin.Y}, {dest.X, dest.Y}, color, thickness);
}

void DrawText(ImDrawList *draw, const std::string &text, const FVector2D &position, ImU32 color, float fontSize)
{
    draw->AddText(NULL, fontSize, {position.X, position.Y}, color, text.c_str());
}

void DrawTextWithBorder(ImDrawList *draw, const std::string &text, const FVector2D &position, ImU32 textColor, ImU32 borderColor, float fontSize)
{
    float borderSize = 1.0f;

    for (int x = -1; x <= 1; ++x)
    {
        for (int y = -1; y <= 1; ++y)
        {
            if (x == 0 && y == 0)
                continue;

            DrawText(draw, text, {position.X + x * borderSize, position.Y + y * borderSize}, borderColor, fontSize);
        }
    }
    DrawText(draw, text, position, textColor, fontSize);
}
 void DrawFilledRectangle(ImDrawList *drawList, float X, float Y, float W, float H, ImU32 Color)
{
    drawList->AddRectFilled(ImVec2(X, Y), ImVec2(X - W, Y - H), Color);
}

ImU32 Black = IM_COL32(0, 0, 0, 255);
ImU32 Green = IM_COL32(0, 255, 0, 255);
ImU32 Yellow = IM_COL32(255, 255, 0, 255);
ImU32 Red = IM_COL32(255, 0, 0, 255);
ImU32 Red2 = IM_COL32(255, 0, 0, 255);


void GetLocalPlayer()
{
auto GWorld = GetFullWorld();
    if (GWorld) {
        auto NetDriver = safe_read<UNetDriver*>((uintptr_t)GWorld + off::UWORLD_NETDRIVER);
        if (NetDriver) {
            auto ServerConnection = safe_read<UNetConnection*>((uintptr_t)NetDriver + off::NETDRIVER_SERVERCONN);
            if (ServerConnection) {
                localPlayerController = safe_read<ASTExtraPlayerController*>((uintptr_t)ServerConnection + off::SERVERCONN_PLAYERCTRL);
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
                        if (pKey == cKey) { localPlayer = P; break; }
                    }
                }
            }
        }
    }
}


// ─── DrawESP — iOS version ────────────────────────────────────────────────
void DrawESP(ImDrawList *draw) {
    
   draw->AddText(NULL, ((float)density / 17.0f), {(float)glWidth / 150 + glWidth / 1.3f, 680}, IM_COL32(255, 255, 0, 255), "Join Telegram :- @Noob_Modz");

    if (!localPlayer || !localPlayerController) return;

    int totalEnemies = 0, totalBots = 0;

    auto Actors = GetActors();
    for (auto &Actor : Actors) {
        if (!Actor) continue;
        if (!isObjectPlayer((uintptr_t)Actor)) continue;

        auto Player = (ASTExtraPlayerCharacter *)Actor;
        if (Player == localPlayer) continue;

        uint32_t lKey  = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_PLAYERKEY);
        uint32_t lTeam = safe_read<uint32_t>((uintptr_t)localPlayer + off::CHAR_TEAMID);
        uint32_t pKey  = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_PLAYERKEY);
        uint32_t pTeam = safe_read<uint32_t>((uintptr_t)Player + off::CHAR_TEAMID);
        bool dead   = safe_read<bool>((uintptr_t)Player + off::BDEAD);
        bool hidden = safe_read<bool>((uintptr_t)Player + off::BHIDDEN);
        bool isBot  = safe_read<bool>((uintptr_t)Player + off::BENSURE);

        if (pKey == lKey || pTeam == lTeam || dead || hidden) continue;

        auto hisRoot = safe_read<uintptr_t>((uintptr_t)Player + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(hisRoot)) continue;
        FVector hisLoc = safe_read<FVector>(hisRoot + off::SCENE_WORLDLOCATION);
        auto myRoot = safe_read<uintptr_t>((uintptr_t)localPlayer + off::PC_ROOTCOMPONENT);
        if (!IsValidPtr(myRoot)) continue;
        FVector myLoc = safe_read<FVector>(myRoot + off::SCENE_WORLDLOCATION);

        float dx = hisLoc.X - myLoc.X, dy = hisLoc.Y - myLoc.Y, dz = hisLoc.Z - myLoc.Z;
        float Distance = sqrtf(dx*dx + dy*dy + dz*dz) / 100.f;
        if (Distance > 500.f) continue;

        FVector HeadBone = GetBonePos((uintptr_t)Player, 6);
        uintptr_t CameraManager = safe_read<uintptr_t>((uintptr_t)localPlayerController + off::PlayerCameraManager);
        if (!IsValidPtr(CameraManager)) continue;
        bool IsVisible = LineOfSightTo((uintptr_t)localPlayerController, CameraManager, HeadBone, true);

        ImU32 Color;
        if (isBot && IsVisible)         Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && IsVisible)   Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && !IsVisible)  Color = IM_COL32(255, 0, 0, 255);
        else                            Color = IM_COL32(255, 255, 255, 255);

        if (isBot) totalBots++; else totalEnemies++;

        FVector2D PlayerScreen;
        if (!WorldToScreen((uintptr_t)localPlayerController, hisLoc, PlayerScreen)) continue;

        FVector2D TopScreen, BotScreen;
        WorldToScreen((uintptr_t)localPlayerController, {hisLoc.X, hisLoc.Y, hisLoc.Z + 85.f}, TopScreen);
        WorldToScreen((uintptr_t)localPlayerController, {hisLoc.X, hisLoc.Y, hisLoc.Z - 95.f}, BotScreen);
        float BoxHeight = BotScreen.Y - TopScreen.Y;

        FVector HeadPos = GetBonePos((uintptr_t)Player, 6);
        FVector RootPos = GetBonePos((uintptr_t)Player, 0);
        FVector2D HeadPosition, RootPosition;
        if (!WorldToScreen((uintptr_t)localPlayerController, HeadPos, HeadPosition) ||
            !WorldToScreen((uintptr_t)localPlayerController, RootPos, RootPosition))
            continue;

        if (isLineEsp) {
            draw->AddLine(ImVec2(glWidth / 2, 0), ImVec2(HeadPosition.X, HeadPosition.Y), Color, 2.0f);
        }
    }
}

/*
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
                localPlayerController = safe_read<ASTExtraPlayerController*>((uintptr_t)ServerConnection + off::SERVERCONN_PLAYERCTRL);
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
                        if (pKey == cKey) { localPlayer = P; break; }
                    }
                }
            }
        }
    }

    // optional: UCanvas ESP yahan chalao (agar chahiye)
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
}*/

// ==========================================
// ========== IMGUI OVERLAY =================
// ==========================================
@implementation metalbiew

+ (instancetype)sharedInstance {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ g_menu = [[metalbiew alloc] initWithNibName:nil bundle:nil]; });
    return g_menu;
}

- (instancetype)initWithNibName:(nullable NSString *)nibNameOrNil bundle:(nullable NSBundle *)nibBundleOrNil {
    self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil];
    _device = MTLCreateSystemDefaultDevice();
    if (!_device) { NSLog(@"[menu] no metal device"); return self; }
    _commandQueue = [_device newCommandQueue];

    IMGUI_CHECKVERSION();
    ImGui::CreateContext();
    ImGuiIO& io = ImGui::GetIO();
    ImGui::StyleColorsDark();
    io.Fonts->AddFontDefault();
    ImGui_ImplMetal_Init(_device);
    return self;
}

- (void)loadView {
    MTKView *v = [[MTKView alloc] initWithFrame:CGRectMake(0, 0, kWidth, kHeight) device:self.device];
    v.delegate = self;
    v.clearColor = MTLClearColorMake(0, 0, 0, 0);
    v.opaque = NO;
    v.backgroundColor = [UIColor clearColor];
    v.clipsToBounds = YES;
    v.userInteractionEnabled = YES;
    v.paused = NO;
    v.enableSetNeedsDisplay = NO;
    v.preferredFramesPerSecond = 60;
    self.view = v;
    self.mtkView = v;
}

- (void)attachOverlay {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *rootWin = nil;
        for (UIWindow *w in UIApplication.sharedApplication.windows) {
            if (w.isKeyWindow) { rootWin = w; break; }
        }
        if (!rootWin) rootWin = UIApplication.sharedApplication.windows.firstObject;
        if (!rootWin) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self attachOverlay];
            });
            return;
        }
        UIWindow *ow = [[UIWindow alloc] initWithFrame:rootWin.bounds];
        ow.windowLevel = UIWindowLevelAlert + 1;
        ow.backgroundColor = [UIColor clearColor];
        ow.rootViewController = self;
        ow.hidden = NO;
        self.overlayWindow = ow;
    });
}

- (void)drawInMTKView:(MTKView*)view {
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    CGFloat framebufferScale = view.window.screen.nativeScale ?: 1.0;
    io.DisplayFramebufferScale = ImVec2(framebufferScale, framebufferScale);
    io.DeltaTime = 1 / float(view.preferredFramesPerSecond ?: 60);

    // touch pass-through: menu band ho to game touch le
    view.userInteractionEnabled = MenDeal;

    // size globals for ESP
    glWidth  = view.bounds.size.width;
    glHeight = view.bounds.size.height;
    density  = framebufferScale;

    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    MTLRenderPassDescriptor* rpd = view.currentRenderPassDescriptor;
    if (rpd != nil) {
        id<MTLRenderCommandEncoder> enc = [commandBuffer renderCommandEncoderWithDescriptor:rpd];
        ImGui_ImplMetal_NewFrame(rpd);
        ImGui::NewFrame();

        // ─── ESP: background draw list pe (Android eglSwapBuffers jaisa) ───
        ImDrawList *bg = ImGui::GetBackgroundDrawList();
        GetLocalPlayer();
        DrawESP(bg);   // tumhara imgui.txt wala function

        // ─── Menu ───
        if (MenDeal) {
            ImGui::SetNextWindowSize(ImVec2(320, 320), ImGuiCond_FirstUseEver);
            ImGui::Begin("MOD MENU", &MenDeal, ImGuiWindowFlags_NoCollapse);
            ImGui::TextColored(ImVec4(1.0f, 0.2f, 0.2f, 1.0f), "BGMI iOS Internal");
            ImGui::Separator();
            ImGui::Checkbox("Line ESP", &isLineEsp);
            ImGui::Checkbox("Skeleton", &IsBone);
            ImGui::Checkbox("Name + Dist", &isTextEsp);
            ImGui::Checkbox("Health Bar", &isHpBarEsp);
            ImGui::Checkbox("3D Box", &Is3Dbox);
            ImGui::Separator();
            if (ImGui::Button("CLOSE", ImVec2(ImGui::GetWindowWidth() - 20, 32))) {
                MenDeal = false;
            }
            ImGui::End();
        }

        ImGui::Render();
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commandBuffer, enc);
        [enc endEncoding];
        if (view.currentDrawable)
            [commandBuffer presentDrawable:view.currentDrawable];
    }
    [commandBuffer commit];
}

- (void)mtkView:(MTKView*)view drawableSizeWillChange:(CGSize)size {}

- (void)updateIOWithTouchEvent:(UIEvent *)event {
    UITouch *anyTouch = event.allTouches.anyObject;
    if (!anyTouch) return;
    CGPoint loc = [anyTouch locationInView:self.view];
    ImGuiIO &io = ImGui::GetIO();
    float scaleX = io.DisplaySize.x / self.view.bounds.size.width;
    float scaleY = io.DisplaySize.y / self.view.bounds.size.height;
    io.MousePos = ImVec2(loc.x * scaleX, loc.y * scaleY);
  //  io.MousePos = ImVec2(loc.x, loc.y);
    BOOL hasActive = NO;
    for (UITouch *t in event.allTouches) {
        if (t.phase != UITouchPhaseEnded && t.phase != UITouchPhaseCancelled) { hasActive = YES; break; }
    }
    io.MouseDown[0] = hasActive;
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
       /* if (Cheatbotlp) { botcheatxd(); }*/
        [[metalbiew sharedInstance] attachOverlay];
    });

    FName::GNames = GetGNames();
    while (!FName::GNames) { FName::GNames = GetGNames(); sleep(1); }
    UObject::GUObjectArray = (FUObjectArray *)(CHEATBOTOWNER());

    *(uintptr_t *) &K2_DrawLineUI = GetShadowTrackerSlide() + 0x10601E894;
    *(uintptr_t *) &K2_DrawTextUI = GetShadowTrackerSlide() + 0x10601EB1C;
}

@end
