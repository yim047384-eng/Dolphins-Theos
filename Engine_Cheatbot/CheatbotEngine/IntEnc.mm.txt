// IntEnc.mm — Final fixed: ESP (same) + menu touch + login pass-through + font/icons
#import "JHCJDrawView.h"
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#include "imgui.h"
#include "imgui_impl_metal.h"
#include "MathStructs.hpp"
#include "Tools.h"
#include <vector>
#include <string>
#include <map>
#include <cmath>


using namespace std;

#define kWidth  [UIScreen mainScreen].bounds.size.width
#define kHeight [UIScreen mainScreen].bounds.size.height

// ================= GLOBALS =================
bool MenDeal = false;
bool IsBone = true;
bool Is3Dbox = false;
bool isLineEsp = true;
bool isTextEsp = true;
bool isHpBarEsp = true;

//ASTExtraPlayerCharacter *localPlayer = nullptr;
//ASTExtraPlayerController *localPlayerController = nullptr;
uintptr_t localPlayer = 0;
uintptr_t localPlayerController = 0;

float glWidth  = 0;
float glHeight = 0;
float density  = 0;

ImColor outlinecolor = IM_COL32(10, 10, 10, 255);

// ================= VOLUME BUTTON =================
static float lastVolume = 0.5f;
static BOOL volumeObserverAdded = NO;


// ================= HELPERS =================
namespace {
    inline bool IsValidPtr(uintptr_t addr) {
        return addr > 0x100000000ULL && addr < 0x2000000000ULL;
    }

    inline uintptr_t GetShadowTrackerSlide() {
        static uintptr_t cached = 0;
        if (cached) return cached;
        uint32_t count = _dyld_image_count();
        for (uint32_t i = 0; i < count; i++) {
            const char* name = _dyld_get_image_name(i);
            if (name && strstr(name, "ShadowTrackerExtra")) {
                cached = (uintptr_t)_dyld_get_image_vmaddr_slide(i);
                return cached;
            }
        }
        cached = (uintptr_t)_dyld_get_image_vmaddr_slide(0);
        return cached;
    }

    inline uintptr_t GetShadowTrackerAddr(uintptr_t offset) {
        return GetShadowTrackerSlide() + offset;
    }
}
/*
uintptr_t CHEATBOTOWNER() {
    return GetShadowTrackerAddr(0x109E108E8ULL);
}

TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr)) return nullptr;
    using FnType = TNameEntryArray*(*)();
    return reinterpret_cast<FnType>(fnAddr)();
}*/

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
}
// ================= BONE INDICES (tumhare bone list se) =================
enum BoneIdx {
    B_Root = 0,
    B_pelvis = 1,
    B_spine_01 = 2,
    B_spine_02 = 3,
    B_spine_03 = 4,
    B_neck_01 = 5,
    B_Head = 6,
    B_clavicle_l = 11,
    B_upperarm_l = 12,
    B_lowerarm_l = 13,
    B_hand_l = 14,
    B_clavicle_r = 32,
    B_upperarm_r = 33,
    B_lowerarm_r = 34,
    B_hand_r = 35,
    B_thigh_l = 53,
    B_calf_l = 54,
    B_foot_l = 55,
    B_ball_l = 56,
    B_thigh_r = 57,
    B_calf_r = 58,
    B_foot_r = 59,
    B_ball_r = 60,
};

static uintptr_t image_slide_by_name(const char* name) {
    uint32_t n = _dyld_image_count();
    for (uint32_t i = 0; i < n; i++) {
        const char* nm = _dyld_get_image_name(i);
        if (nm && strstr(nm, name))
            return (uintptr_t)_dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}


/*UWorld* GetFullWorld() {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return nullptr;
    using Fn = UWorld*(*)(uintptr_t);
    return reinterpret_cast<Fn>(slide + off::FUN)(slide + off::DATA);
}
*/

template <typename T>
static inline T safe_read(uintptr_t addr) {
    if (!addr) return T{};
    return *reinterpret_cast<T*>(addr);
}

static FMinimalViewInfo GetPOV() {
    if (!localPlayerController || !IsValidPtr(localPlayerController)) return {};

    uintptr_t camMgr = safe_read<uintptr_t>(localPlayerController + off::PlayerCameraManager); // 0x548
    if (!IsValidPtr(camMgr)) return {};

    uintptr_t camCache = camMgr + 0x520;   // CameraCache (FCameraCacheEntry)
    // POV = camCache + 0x10 — struct read
    return safe_read<FMinimalViewInfo>(camCache + 0x10);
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

bool WorldToScreen(uintptr_t PlayerController, FVector WorldPos, FVector2D& ScreenPos) {
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide || !IsValidPtr(PlayerController)) return false;

    auto fnProject = (bool(*)(uintptr_t, FVector*, float*, int))(slide + 0x105BE1F84ULL);
    float out[2] = {0, 0};
    if (!fnProject(PlayerController, &WorldPos, out, 0)) return false;
    if (out[0] == 0 && out[1] == 0) return false;

    int vpW = 0, vpH = 0;
    ((void(*)(uintptr_t, int*, int*))(slide + 0x105E464F4ULL))(PlayerController, &vpW, &vpH);
    if (vpW <= 1 || vpH <= 1) return false;

    float scaleX = glWidth  / (float)vpW;
    float scaleY = glHeight / (float)vpH;
    ScreenPos.X = out[0] * scaleX;
    ScreenPos.Y = out[1] * scaleY;
    return true;
}
// ================= WORLD TO SCREEN =================
/*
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
*/
// ================= View Matrix WorldToScreen (Android exact) =================
/*struct D3DMatrix {
    float _11, _12, _13, _14;
    float _21, _22, _23, _24;
    float _31, _32, _33, _34;
    float _41, _42, _43, _44;
};

static D3DMatrix GetMatrix() {
    static UCanvas* Canvas = nullptr;
    if (!Canvas) Canvas = UObject::FindObject<UCanvas>("Canvas Transient.DebugCanvasObject");
    if (!Canvas) return D3DMatrix{};
    return safe_read<D3DMatrix>((uintptr_t)Canvas + 0x270);
}


bool WorldToScreenPlayer(FVector pos, FVector &screen, int *distance) {
    D3DMatrix viewMatrix = GetMatrix();
    screen = {};
    *distance = 0;

    float screenW = (viewMatrix._14 * pos.X) + (viewMatrix._24 * pos.Y) + (viewMatrix._34 * pos.Z + viewMatrix._44);
    if (screenW < 0.0001f) return false;

    *distance = (screenW / 100);
    float screenY = (viewMatrix._12 * pos.X) + (viewMatrix._22 * pos.Y) + (viewMatrix._32 * (pos.Z + 85) + viewMatrix._42);
    float screenX = (viewMatrix._11 * pos.X) + (viewMatrix._21 * pos.Y) + (viewMatrix._31 * pos.Z + viewMatrix._41);
    screen.Y = (glHeight / 2.f) - (glHeight / 2.f) * screenY / screenW;
    screen.X = (glWidth / 2.f) + (glWidth / 2.f) * screenX / screenW;
    float y1 = (glHeight / 2.f) - (viewMatrix._12 * pos.X + viewMatrix._22 * pos.Y + viewMatrix._32 * (pos.Z - 95) + viewMatrix._42) * (glHeight / 2.f) / screenW;
    screen.Z = y1 - screen.Y;

    return !(screen.X == 0 && screen.Y == 0 && screen.Z == 0);
}

bool WorldToScreenBone(FVector Position, FVector2D *Screen) {
    D3DMatrix ViewMatrix = GetMatrix();

    float ScreenW = (ViewMatrix._14 * Position.X) + (ViewMatrix._24 * Position.Y) + (ViewMatrix._34 * Position.Z + ViewMatrix._44);
    if (ScreenW < 0.0001f) return false;

    ScreenW = 1 / ScreenW;
    float SightX = (glWidth / 2);
    float SightY = (glHeight / 2);

    Screen->X = SightX + (ViewMatrix._11 * Position.X + ViewMatrix._21 * Position.Y + ViewMatrix._31 * Position.Z + ViewMatrix._41) * ScreenW * SightX;
    Screen->Y = SightY - (ViewMatrix._12 * Position.X + ViewMatrix._22 * Position.Y + ViewMatrix._32 * Position.Z + ViewMatrix._42) * ScreenW * SightY;

    return true;
}

*/

FVector GetBonePos(uintptr_t addr, int Idx) {
    if (!IsValidPtr(addr)) return {};
    uintptr_t Mesh = safe_read<uintptr_t>(addr + 0x510);
    if (!IsValidPtr(Mesh)) return {};
    uintptr_t slide = image_slide_by_name("ShadowTrackerExtra");
    if (!slide) return {};

    auto fnGetBoneName = (uint64_t(*)(uintptr_t, int))(slide + 0x105B0B400ULL);
    auto fnGetBonePos  = (FVector(*)(uintptr_t, uint64_t, FVector))(slide + 0x102CB3FF4ULL);

    uint64_t bone = fnGetBoneName(Mesh, Idx);
    if (!bone) return {};
    return fnGetBonePos(addr, bone, {});
}

bool LineOfSightTo(uintptr_t object, uintptr_t Actor, FVector Pos, bool check) {
    if (!IsValidPtr(object)) return false;
    void **VTable = *(void ***)(object);
    if (!VTable || !IsValidPtr((uintptr_t)VTable[246])) return false;
    return ((bool(*)(uintptr_t, uintptr_t, FVector, bool))(VTable[246]))(object, Actor, Pos, check);
}

// ================= LOCAL PLAYER =================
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

// ================= TEXT HELPERS =================
namespace ImGui {
    inline ImVec2 CalcTextSize2(const char* text, int, float fontSize) {
        ImFont* font = ImGui::GetFont();
        if (!font || !text) return ImVec2(0, 0);
        return font->CalcTextSizeA(fontSize, FLT_MAX, 0.0f, text);
    }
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
            if (x == 0 && y == 0) continue;
            DrawText(draw, text, {position.X + x * borderSize, position.Y + y * borderSize}, borderColor, fontSize);
        }
    }
    DrawText(draw, text, position, textColor, fontSize);
}

void DrawFilledRectangle(ImDrawList *drawList, float X, float Y, float W, float H, ImU32 Color)
{
    drawList->AddRectFilled(ImVec2(X, Y), ImVec2(X - W, Y - H), Color);
}

/*ImU32 Black = IM_COL32(0, 0, 0, 255);
ImU32 Green = IM_COL32(0, 255, 0, 255);
ImU32 Yellow = IM_COL32(255, 255, 0, 255);
ImU32 Red = IM_COL32(255, 0, 0, 255);
ImU32 Red2 = IM_COL32(255, 0, 0, 255);*/

/*
// ================= ESP — SAME (working) =================
void DrawESP(ImDrawList* draw) {
    if (glWidth <= 0 || glHeight <= 0) return;

    draw->AddText(NULL, 20.0f, ImVec2((float)glWidth / 150 + glWidth / 1.3f, 680),
                  IM_COL32(255, 255, 0, 255), "Join Telegram :- @Noob_Modz");

    if (!localPlayer || !localPlayerController) return;
    if (!IsValidPtr((uintptr_t)localPlayerController)) return;

    int vpW = 0, vpH = 0;
    localPlayerController->GetViewportSize(&vpW, &vpH);
    if (vpW <= 1 || vpH <= 1) return;

    float scaleX = glWidth  / (float)vpW;
    float scaleY = glHeight / (float)vpH;

    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !isObjectPlayer((uintptr_t)Actor)) continue;

        auto Player = (ASTExtraPlayerCharacter*)Actor;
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
        float dx = hisLoc.X - myLoc.X;
        float dy = hisLoc.Y - myLoc.Y;
        float dz = hisLoc.Z - myLoc.Z;
        float Distance = sqrtf(dx*dx + dy*dy + dz*dz) / 100.f;
        if (Distance > 500.f) continue;

        FVector HeadBone = GetBonePos((uintptr_t)Player, 6);
        uintptr_t CameraManager = safe_read<uintptr_t>((uintptr_t)localPlayerController + off::PlayerCameraManager);
        bool IsVisible = false;
        if (IsValidPtr(CameraManager)) {
            IsVisible = LineOfSightTo((uintptr_t)localPlayerController, CameraManager, HeadBone, true);
        }

        ImU32 Color;
        if (isBot && IsVisible)          Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && IsVisible)    Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && !IsVisible)   Color = IM_COL32(255, 0, 0, 255);
        else                             Color = IM_COL32(255, 255, 255, 255);

        FVector2D HeadPosition, RootPosition;
        FVector HeadPos = GetBonePos((uintptr_t)Player, 6);
        FVector RootPos = GetBonePos((uintptr_t)Player, 0);

        if (!WorldToScreen((uintptr_t)localPlayerController, HeadPos, HeadPosition)) continue;
        if (!WorldToScreen((uintptr_t)localPlayerController, RootPos, RootPosition)) continue;

        float hx = HeadPosition.X * scaleX;
        float hy = HeadPosition.Y * scaleY;
        float rx = RootPosition.X * scaleX;
        float ry = RootPosition.Y * scaleY;

        if (hx < 0 || hx > glWidth || hy < 0 || hy > glHeight) continue;

        if (isLineEsp) {
            draw->AddLine(ImVec2((float)glWidth / 2, 0), ImVec2(hx, hy), Color, 2.0f);
        }

        // ─── Skeleton (no lag) ───
        if (isLineEsp) {
            struct Seg { int a, b; };
            static const Seg segs[] = {
                {B_Head, B_neck_01},
                {B_neck_01, B_spine_03},
                {B_spine_03, B_spine_02},
                {B_spine_02, B_spine_01},
                {B_spine_01, B_pelvis},

                {B_neck_01, B_clavicle_l},
                {B_clavicle_l, B_upperarm_l},
                {B_upperarm_l, B_lowerarm_l},
                {B_lowerarm_l, B_hand_l},

                {B_neck_01, B_clavicle_r},
                {B_clavicle_r, B_upperarm_r},
                {B_upperarm_r, B_lowerarm_r},
                {B_lowerarm_r, B_hand_r},

                {B_pelvis, B_thigh_l},
                {B_thigh_l, B_calf_l},
                {B_calf_l, B_foot_l},
                {B_foot_l, B_ball_l},

                {B_pelvis, B_thigh_r},
                {B_thigh_r, B_calf_r},
                {B_calf_r, B_foot_r},
                {B_foot_r, B_ball_r},
            };

            for (const auto& s : segs) {
                FVector pA = GetBonePos((uintptr_t)Player, s.a);
                FVector pB = GetBonePos((uintptr_t)Player, s.b);

                FVector2D sa, sb;
                if (!WorldToScreen((uintptr_t)localPlayerController, pA, sa)) continue;
                if (!WorldToScreen((uintptr_t)localPlayerController, pB, sb)) continue;

                float ax = sa.X * scaleX, ay = sa.Y * scaleY;
                float bx = sb.X * scaleX, by = sb.Y * scaleY;

                if (ax < 0 || ax > glWidth || ay < 0 || ay > glHeight) continue;
                if (bx < 0 || bx > glWidth || by < 0 || by > glHeight) continue;

                draw->AddLine(ImVec2(ax, ay), ImVec2(bx, by), Color, 1.8f);
            }

            // head circle (optional)
            FVector headW = GetBonePos((uintptr_t)Player, B_Head);
            FVector2D headS;
            if (WorldToScreen((uintptr_t)localPlayerController, headW, headS)) {
                float hx2 = headS.X * scaleX, hy2 = headS.Y * scaleY;
                if (hx2 >= 0 && hx2 <= glWidth && hy2 >= 0 && hy2 <= glHeight) {
                    draw->AddCircle(ImVec2(hx2, hy2), 6.0f, Color, 12, 1.8f);
                }
            }
        }

        if (isTextEsp) {
            std::string nameText;
            std::string distanceText;
            nameText += isBot ? "Bot" : "Player";
            distanceText += (!nameText.empty() ? "  " : "") +
                            std::to_string(static_cast<int>(Distance)) + "m";
            auto nameTextSize = ImGui::CalcTextSize2(nameText.c_str(), 0, 25.0f);
            auto distanceTextSize = ImGui::CalcTextSize2(distanceText.c_str(), 0, 25.0f);
            DrawTextWithBorder(draw, nameText,
                               {rx - (nameTextSize.x / 2), ry},
                               IM_COL32(0, 90, 182, 255), outlinecolor, 25.0f);
            DrawTextWithBorder(draw, distanceText,
                               {rx - (distanceTextSize.x / 2), ry + 30},
                               IM_COL32(225, 225, 225, 255), outlinecolor, 25.0f);
        }
    }
}*/

static const char* GetVehicleName(uint8_t type) {
    switch (type) {
        case 1:  return "Motorcycle";
        case 2:  return "Sidecar Motorcycle";
        case 3:  return "Dacia";
        case 4:  return "Mini Bus";
        case 5:  return "Pickup (Open Top)";
        case 6:  return "Pickup (Closed Top)";
        case 7:  return "Buggy";
        case 8:  return "UAZ";
        case 9:  return "UAZ (Closed Top)";
        case 10: return "UAZ (Open Top)";
        case 11: return "PG-117";
        case 12: return "Jet Ski";
        case 14: return "Mirado (Closed Top)";
        case 15: return "Mirado (Open Top)";
        case 16: return "Rony";
        case 17: return "Scooter";
        case 18: return "Snowmobile";
        case 19: return "Tukshai";
        case 20: return "Snowbike";
        case 23: return "Helicopter UH-60";
        case 33: return "Mirado (Gold)";
        case 35: return "Armed Dacia";
        case 36: return "Armed Pickup";
        case 37: return "Armed Buggy";
        case 38: return "Armed UAZ";
        case 39: return "Armed Helicopter UH-60";
        case 60: return "Motor Glider";
        case 24: return "BRDM";
        case 53: return "Monster Truck";
        case 61: return "Coupe RB";
        case 51: return "Zima UAZ";
        case 65: return "Mountain Bike";
    }
    return "Vehicle";
}

void DrawESP(ImDrawList* draw) {
    if (glWidth <= 0 || glHeight <= 0) return;

    draw->AddText(NULL, 20.0f, ImVec2((float)glWidth / 150 + glWidth / 1.3f, glHeight - 40.0f),
                  IM_COL32(255, 0, 0, 255), "OnyrixCheat IOS int ");

    if (!localPlayer || !localPlayerController) return;

    int totalEnemies = 0, totalBots = 0;
    auto Actors = GetActors();

    // ─── Player loop ───
    for (auto& Actor : Actors) {
        if (!Actor) continue;
        if (!isObjectPlayer((uintptr_t)Actor)) continue;
         uintptr_t Player = (uintptr_t)Actor;
         if (Player == localPlayer) continue;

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

        ImU32 Color;
        if (isBot && IsVisible)          Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && IsVisible)    Color = IM_COL32(0, 255, 0, 255);
        else if (!isBot && !IsVisible)   Color = IM_COL32(255, 0, 0, 255);
        else                             Color = IM_COL32(255, 255, 255, 255);

        // Distance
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

        // Head/Root screen — WorldToScreen (matrix-free)
        FVector HeadPos = HeadBone;
        FVector RootPos = GetBonePos((uintptr_t)Player, 0);

        FVector2D HeadPosition{}, RootPosition{};
        if (!WorldToScreen((uintptr_t)localPlayerController, HeadPos, HeadPosition)) continue;
        if (!WorldToScreen((uintptr_t)localPlayerController, RootPos, RootPosition)) continue;

        // Screen (Android — Screen.X/Y/Z)
        FVector Screen{};
        Screen.X = HeadPosition.X;
        Screen.Y = HeadPosition.Y;
        Screen.Z = fabsf(RootPosition.Y - HeadPosition.Y);
        if (Screen.Z < 1.0f) Screen.Z = 1.0f;

        // Line
        if (isLineEsp) {
            draw->AddLine(ImVec2((float)glWidth / 2, 0), ImVec2(HeadPosition.X, HeadPosition.Y), Color, 2.0f);
        }

        // Box
        if (Is3Dbox) {
            float baseHeight = Screen.Z;
            float height = (baseHeight + baseHeight * 0.1f) * 1.15f;
            float width  = baseHeight * 0.55f * 1.15f;
            float x = Screen.X - (width / 2.f);
            float y = Screen.Y - (height - baseHeight) * 0.5f;

            ImU32 MainColor = IM_COL32(255, 255, 255, 255);
            float line = 1.4f;
            float corner = width * 0.25f;

            draw->AddLine(ImVec2(x, y), ImVec2(x + corner, y), MainColor, line);
            draw->AddLine(ImVec2(x, y), ImVec2(x, y + corner), MainColor, line);
            draw->AddLine(ImVec2(x + width - corner, y), ImVec2(x + width, y), MainColor, line);
            draw->AddLine(ImVec2(x + width, y), ImVec2(x + width, y + corner), MainColor, line);
            draw->AddLine(ImVec2(x, y + height - corner), ImVec2(x, y + height), MainColor, line);
            draw->AddLine(ImVec2(x, y + height), ImVec2(x + corner, y + height), MainColor, line);
            draw->AddLine(ImVec2(x + width - corner, y + height), ImVec2(x + width, y + height), MainColor, line);
            draw->AddLine(ImVec2(x + width, y + height - corner), ImVec2(x + width, y + height), MainColor, line);
        }

        // Health Bar
        if (isHpBarEsp) {
            float MaxHP       = safe_read<float>((uintptr_t)Player + off::HEALTHMAX);
            float health      = safe_read<float>((uintptr_t)Player + off::HEALTH);
            float KnockHealth = safe_read<float>((uintptr_t)Player + off::NEARDEATHBREATH);

            ImU32 Black  = IM_COL32(0, 0, 0, 255);
            ImU32 Green  = IM_COL32(0, 255, 0, 255);
            ImU32 Yellow = IM_COL32(255, 255, 0, 255);
            ImU32 Red    = IM_COL32(255, 0, 0, 255);

            float boxH = (Screen.Z + Screen.Z * 0.1f) * 1.15f;
            float top  = Screen.Y - (boxH - Screen.Z) * 0.5f;
            float bot  = top + boxH;

            float thick = 2.0f;
            float barX = Screen.X - (boxH / 4.0f) - thick - 4.0f;

            DrawFilledRectangle(draw, barX, bot, thick, boxH, Black);

            if (MaxHP > 0.0f) {
                if (health > 70.0f)
                    DrawFilledRectangle(draw, barX, bot, thick, boxH * health / MaxHP, Green);
                else if (health > 30.0f && health <= 70.0f)
                    DrawFilledRectangle(draw, barX, bot, thick, boxH * health / MaxHP, Yellow);
                else if (health > 0.0f && health <= 30.0f)
                    DrawFilledRectangle(draw, barX, bot, thick, boxH * health / MaxHP, Red);
                else
                    DrawFilledRectangle(draw, barX, bot, thick, boxH * KnockHealth / MaxHP, Red);
            }
        }

        // Skeleton
        if (IsBone) {
            float baseHeight = Screen.Z;

            FVector HeadPosop = HeadBone;  HeadPosop.Z -= 5.0f;
            FVector2D HeadBoneProjected;
            FVector HeadPosop2 = HeadBone; HeadPosop2.Z += 7.0f;
            FVector2D HeadBoneProjected2;

            FVector neck_01 = GetBonePos((uintptr_t)Player, 5);
            FVector2D NeckBonePrijected;
            FVector upper_r = GetBonePos((uintptr_t)Player, 33);
            FVector2D upper_rPoSC;
            FVector lowerarm_r = GetBonePos((uintptr_t)Player, 34);
            FVector2D lowerarm_rPoSC;
            FVector hand_r = GetBonePos((uintptr_t)Player, 35);
            FVector2D hand_rPoSC;
            FVector upper_l = GetBonePos((uintptr_t)Player, 12);
            FVector2D upper_lPoSC;
            FVector lowerarm_l = GetBonePos((uintptr_t)Player, 13);
            FVector2D lowerarm_lSC;
            FVector hand_l = GetBonePos((uintptr_t)Player, 14);
            FVector2D hand_lPoSC;
            FVector thigh_l = GetBonePos((uintptr_t)Player, 53);
            FVector2D thigh_lPoSC;
            FVector calf_l = GetBonePos((uintptr_t)Player, 54);
            FVector2D calf_lPoSC;
            FVector foot_l = GetBonePos((uintptr_t)Player, 55);
            FVector2D foot_lPoSC;
            FVector thigh_r = GetBonePos((uintptr_t)Player, 57);
            FVector2D thigh_rPoSC;
            FVector calf_r = GetBonePos((uintptr_t)Player, 58);
            FVector2D calf_rPoSC;
            FVector foot_r = GetBonePos((uintptr_t)Player, 59);
            FVector2D foot_rPoSC;
            FVector Pelvis = GetBonePos((uintptr_t)Player, 1);
            FVector2D PelvisPoSC;
            FVector2D RootBoneProjected;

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
                draw->AddCircle({HeadBoneProjected2.X, HeadBoneProjected2.Y}, baseHeight / 15.0f, Color, 0, 2.0f);
                draw->AddLine({upper_rPoSC.X, upper_rPoSC.Y}, {NeckBonePrijected.X, NeckBonePrijected.Y}, Color, 2.0f);
                draw->AddLine({upper_lPoSC.X, upper_lPoSC.Y}, {NeckBonePrijected.X, NeckBonePrijected.Y}, Color, 2.0f);
                draw->AddLine({upper_rPoSC.X, upper_rPoSC.Y}, {lowerarm_rPoSC.X, lowerarm_rPoSC.Y}, Color, 2.0f);
                draw->AddLine({lowerarm_rPoSC.X, lowerarm_rPoSC.Y}, {hand_rPoSC.X, hand_rPoSC.Y}, Color, 2.0f);
                draw->AddLine({upper_lPoSC.X, upper_lPoSC.Y}, {lowerarm_lSC.X, lowerarm_lSC.Y}, Color, 2.0f);
                draw->AddLine({lowerarm_lSC.X, lowerarm_lSC.Y}, {hand_lPoSC.X, hand_lPoSC.Y}, Color, 2.0f);
                draw->AddLine({thigh_rPoSC.X, thigh_rPoSC.Y}, {thigh_lPoSC.X, thigh_lPoSC.Y}, Color, 2.0f);
                draw->AddLine({thigh_lPoSC.X, thigh_lPoSC.Y}, {calf_lPoSC.X, calf_lPoSC.Y}, Color, 2.0f);
                draw->AddLine({calf_lPoSC.X, calf_lPoSC.Y}, {foot_lPoSC.X, foot_lPoSC.Y}, Color, 2.0f);
                draw->AddLine({thigh_rPoSC.X, thigh_rPoSC.Y}, {calf_rPoSC.X, calf_rPoSC.Y}, Color, 2.0f);
                draw->AddLine({calf_rPoSC.X, calf_rPoSC.Y}, {foot_rPoSC.X, foot_rPoSC.Y}, Color, 2.0f);
                draw->AddLine({NeckBonePrijected.X, NeckBonePrijected.Y}, {PelvisPoSC.X, PelvisPoSC.Y}, Color, 2.0f);
                draw->AddLine({NeckBonePrijected.X, NeckBonePrijected.Y}, {HeadBoneProjected.X, HeadBoneProjected.Y}, Color, 2.0f);
            }
        }

        // Name + Distance
        if (isTextEsp) {
            ImU32 MainYellow   = IM_COL32(255, 255, 0, 255);
            ImU32 MainBlue     = IM_COL32(0, 191, 255, 255);
            ImU32 MainWhite    = IM_COL32(255, 255, 255, 255);
            ImU32 strokeBlack  = IM_COL32(0, 0, 0, 46);

            std::string playerName = isBot ? "Robot" : "Player";
            ImU32 nameColor = isBot ? MainBlue : MainYellow;

            auto nameSize = ImGui::CalcTextSize2(playerName.c_str(), 0, 15.0f);
            FVector2D NamePos = { RootPosition.X - (nameSize.x / 2), RootPosition.Y + 15.0f };
            DrawTextWithBorder(draw, playerName, NamePos, nameColor, strokeBlack, 15.0f);

            std::string distText = std::to_string(static_cast<int>(Distance)) + "M";
            auto distSize = ImGui::CalcTextSize2(distText.c_str(), 0, 15.0f);
            FVector2D DistPos = { RootPosition.X - (distSize.x / 2), RootPosition.Y + 30.0f };
            DrawTextWithBorder(draw, distText, DistPos, MainWhite, strokeBlack, 15.0f);
        }

        if (isBot) totalBots++; else totalEnemies++;
    }

    // ─── Vehicle loop (alag) ───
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

            auto mWidthScale = std::min(0.10f * Distance, 50.f);
            auto mWidth = 70.f - mWidthScale;

            std::string vehicleName = GetVehicleName(shapeType);
            std::string distanceText = " - " + std::to_string(static_cast<int>(Distance)) + "M";
            std::string displayText = vehicleName + distanceText;

            DrawTextWithBorder(draw, displayText,
                               {vehiclePos.X - (mWidth / 2), vehiclePos.Y},
                               IM_COL32(200, 200, 0, 255), outlinecolor, 15.0f);
        }
    }

    // ─── Enemy counter ───
    if (totalEnemies + totalBots > 0) {
        ImGui::SetNextWindowPos(ImVec2(static_cast<float>(glWidth) / 2, 100), ImGuiCond_FirstUseEver, ImVec2(0.5f, 0.5f));
        ImGui::SetNextWindowSize(ImVec2(210.0f, 35.0f));
        ImGui::PushStyleVar(ImGuiStyleVar_WindowRounding, 5.0f);
        ImGui::Begin("x", 0, ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoCollapse | ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoMove);

        ImVec2 windowPos = ImGui::GetWindowPos();
        ImVec2 windowSize = ImGui::GetWindowSize();

        draw->AddRectFilled(windowPos, ImVec2(windowPos.x + windowSize.x, windowPos.y + windowSize.y),
                            IM_COL32(255, 255, 255, 35), 5.0f);
        draw->AddRect(windowPos, ImVec2(windowPos.x + windowSize.x, windowPos.y + windowSize.y),
                      IM_COL32(0, 255, 0, 255), 5.0f, 0, 3.5f);

        ImGui::Text(" Total enemy around you : %d ", totalEnemies + totalBots);
        ImGui::End();
        ImGui::PopStyleVar();
    }
}


// ================= MENU VIEW (touch pass-through) =================
@interface MenuMTKView : MTKView
@end

@implementation MenuMTKView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (!MenDeal) return nil;
    return [super hitTest:point withEvent:event];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!MenDeal) return;
    UITouch *t = touches.anyObject;
    CGPoint loc = [t locationInView:self];
    ImGuiIO &io = ImGui::GetIO();
    float sx = io.DisplaySize.x / self.bounds.size.width;
    float sy = io.DisplaySize.y / self.bounds.size.height;
    io.MousePos = ImVec2(loc.x * sx, loc.y * sy);
    io.MouseDown[0] = YES;
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!MenDeal) return;
    UITouch *t = touches.anyObject;
    CGPoint loc = [t locationInView:self];
    ImGuiIO &io = ImGui::GetIO();
    float sx = io.DisplaySize.x / self.bounds.size.width;
    float sy = io.DisplaySize.y / self.bounds.size.height;
    io.MousePos = ImVec2(loc.x * sx, loc.y * sy);
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    // hold MouseDown ~50ms → ImGui click register (fast tap bhi)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (MenDeal) ImGui::GetIO().MouseDown[0] = NO;
    });
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (MenDeal) ImGui::GetIO().MouseDown[0] = NO;
    });
}

@end

// ================= MAIN CONTROLLER =================
@interface metalbiew : UIViewController <MTKViewDelegate>
@property (nonatomic, strong) MenuMTKView *mtkView;
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) UIWindow *overlayWindow;
+ (instancetype)sharedInstance;
- (void)startOverlay;
@end

static metalbiew *g_menu = nil;

@implementation metalbiew

+ (instancetype)sharedInstance {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ g_menu = [[metalbiew alloc] init]; });
    return g_menu;
}

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _device = MTLCreateSystemDefaultDevice();
        if (_device) {
            _commandQueue = [_device newCommandQueue];
            IMGUI_CHECKVERSION();
            ImGui::CreateContext();
            ImGuiIO& io = ImGui::GetIO();
            io.IniFilename = NULL;
            ImGui::StyleColorsDark();

            // ─── Font: clear TTF (system) ───
            ImFontConfig cfg;
            cfg.OversampleH = 2;
            cfg.OversampleV = 1;
            cfg.PixelSnapH = true;

            const char* fontPaths[] = {
                "/System/Library/Fonts/Core/AvenirNext.ttc",
                "/System/Library/Fonts/Core/SFNS.ttf",
                "/System/Library/Fonts/Helvetica.ttc"
            };
            bool fontLoaded = false;
            for (int i = 0; i < 3; i++) {
                if (io.Fonts->AddFontFromFileTTF(fontPaths[i], 15.0f, &cfg)) {
                    fontLoaded = true;
                    break;
                }
            }
            if (!fontLoaded) io.Fonts->AddFontDefault();
            io.Fonts->Build();

            ImGui_ImplMetal_Init(_device);

            // ─── Style: sexy ───
            ImGuiStyle& s = ImGui::GetStyle();
            s.WindowRounding    = 12.0f;
            s.ChildRounding     = 10.0f;
            s.FrameRounding     = 8.0f;
            s.PopupRounding     = 8.0f;
            s.ScrollbarRounding = 8.0f;
            s.GrabRounding      = 8.0f;
            s.WindowPadding     = ImVec2(14, 14);
            s.FramePadding      = ImVec2(10, 6);
            s.ItemSpacing       = ImVec2(10, 8);

            s.Colors[ImGuiCol_WindowBg]         = ImVec4(0.08f, 0.08f, 0.10f, 0.96f);
            s.Colors[ImGuiCol_ChildBg]          = ImVec4(0.11f, 0.11f, 0.13f, 0.95f);
            s.Colors[ImGuiCol_Border]           = ImVec4(0.25f, 0.25f, 0.30f, 0.60f);
            s.Colors[ImGuiCol_FrameBg]          = ImVec4(0.16f, 0.16f, 0.20f, 1.00f);
            s.Colors[ImGuiCol_FrameBgHovered]   = ImVec4(0.22f, 0.22f, 0.28f, 1.00f);
            s.Colors[ImGuiCol_FrameBgActive]    = ImVec4(0.28f, 0.28f, 0.35f, 1.00f);
            s.Colors[ImGuiCol_Button]           = ImVec4(0.16f, 0.16f, 0.20f, 1.00f);
            s.Colors[ImGuiCol_ButtonHovered]    = ImVec4(0.25f, 0.45f, 0.85f, 1.00f);
            s.Colors[ImGuiCol_ButtonActive]     = ImVec4(0.20f, 0.38f, 0.75f, 1.00f);
            s.Colors[ImGuiCol_CheckMark]        = ImVec4(0.35f, 0.65f, 1.00f, 1.00f);
            s.Colors[ImGuiCol_SliderGrab]       = ImVec4(0.35f, 0.65f, 1.00f, 1.00f);
            s.Colors[ImGuiCol_TitleBg]          = ImVec4(0.10f, 0.10f, 0.12f, 1.00f);
            s.Colors[ImGuiCol_TitleBgActive]    = ImVec4(0.12f, 0.12f, 0.15f, 1.00f);
            s.Colors[ImGuiCol_Text]             = ImVec4(0.95f, 0.95f, 0.97f, 1.00f);
            s.Colors[ImGuiCol_TextDisabled]     = ImVec4(0.45f, 0.45f, 0.50f, 1.00f);
        }
    }
    return self;
}

- (void)loadView {
    MenuMTKView *v = [[MenuMTKView alloc] initWithFrame:CGRectMake(0, 0, kWidth, kHeight) device:self.device];
    v.delegate = self;
    v.clearColor = MTLClearColorMake(0, 0, 0, 0);
    v.opaque = NO;
    v.backgroundColor = [UIColor clearColor];
    v.userInteractionEnabled = YES;
    v.paused = NO;
    v.enableSetNeedsDisplay = NO;
    v.preferredFramesPerSecond = 60;
    v.framebufferOnly = NO;
    v.autoResizeDrawable = YES;
    self.view = v;
    self.mtkView = v;
}

- (void)startOverlay {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.overlayWindow) return;

        UIWindow *root = nil;
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow) { root = w; break; }
        }
        if (!root) root = [UIApplication sharedApplication].windows.firstObject;
        if (!root) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self startOverlay];
            });
            return;
        }

        UIWindow *ow = [[UIWindow alloc] initWithFrame:root.bounds];
        ow.windowLevel = UIWindowLevelAlert + 1;
        ow.backgroundColor = [UIColor clearColor];
        ow.rootViewController = self;
        ow.userInteractionEnabled = YES;    // touch enabled — MenuMTKView.hitTest decide karega
        ow.hidden = NO;
        self.overlayWindow = ow;

        if (!volumeObserverAdded) {
            AVAudioSession *session = [AVAudioSession sharedInstance];
            [session setActive:YES error:nil];
            lastVolume = session.outputVolume;
            [session addObserver:self
                     forKeyPath:@"outputVolume"
                        options:NSKeyValueObservingOptionNew
                        context:nil];
            volumeObserverAdded = YES;
        }
    });
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if ([keyPath isEqualToString:@"outputVolume"]) {
        float newVol = [change[@"new"] floatValue];
        if (fabs(newVol - lastVolume) > 0.001f) {
            MenDeal = !MenDeal;
            lastVolume = newVol;

            static MPVolumeView *volView = nil;
            if (!volView) {
                volView = [[MPVolumeView alloc] initWithFrame:CGRectMake(-1000, -1000, 1, 1)];
                [[UIApplication sharedApplication].keyWindow addSubview:volView];
            }
        }
    }
}

// ================= IMGUI RENDER (full fixed) =================
- (void)drawInMTKView:(MTKView *)view {
    if (!self.device || !self.commandQueue) return;

    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    CGFloat scale = view.window.screen.nativeScale ?: 1.0;
    io.DisplayFramebufferScale = ImVec2(scale, scale);
    io.DeltaTime = 1.0f / 60.0f;

    density  = scale * 160.0f;    // Android DPI equivalent
    glWidth  = view.bounds.size.width;
    glHeight = view.bounds.size.height;

    // ─── touch state: menu khula → ImGui touch; band → game ko touch ───
    BOOL menuOpen = MenDeal;
    view.userInteractionEnabled = menuOpen;
    if (self.overlayWindow) {
        self.overlayWindow.userInteractionEnabled = menuOpen;
    }

    id<MTLCommandBuffer> cmd = [self.commandQueue commandBuffer];
    MTLRenderPassDescriptor *rpd = view.currentRenderPassDescriptor;
    if (!rpd) { [cmd commit]; return; }

    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:rpd];
    ImGui_ImplMetal_NewFrame(rpd);
    ImGui::NewFrame();

    // ─── ESP (same — GetViewportSize + WorldToScreen + name/distance) ───
    ImDrawList *bg = ImGui::GetBackgroundDrawList();
    GetLocalPlayer();
    DrawESP(bg);

    // ─── MENU ───
    if (menuOpen) {
        ImGui::SetNextWindowSize(ImVec2(360, 460), ImGuiCond_FirstUseEver);
        ImGui::SetNextWindowPos(ImVec2(glWidth * 0.5f, glHeight * 0.5f),
                                ImGuiCond_FirstUseEver, ImVec2(0.5f, 0.5f));

        ImGui::Begin("IQ9999 MOD MENU", &MenDeal, ImGuiWindowFlags_NoCollapse);

        ImGui::TextColored(ImVec4(0.35f, 0.65f, 1.0f, 1.0f), "BGMI iOS Internal");
        ImGui::TextDisabled("ESP / Visuals");
        ImGui::Separator();

        static int tab = 0;
        if (ImGui::Button("Visuals", ImVec2(104, 32))) tab = 0;
        ImGui::SameLine();
        if (ImGui::Button("Aimbot", ImVec2(104, 32))) tab = 1;
        ImGui::SameLine();
        if (ImGui::Button("Misc", ImVec2(104, 32))) tab = 2;
        ImGui::Separator();

        if (tab == 0) {
            ImGui::Checkbox("Line ESP", &isLineEsp);
            ImGui::Checkbox("Skeleton", &IsBone);
            ImGui::Checkbox("Name + Dist", &isTextEsp);
            ImGui::Checkbox("Health Bar", &isHpBarEsp);
            ImGui::Checkbox("3D Box", &Is3Dbox);
        } else if (tab == 1) {
            ImGui::TextDisabled("Aimbot coming soon...");
        } else {
            ImGui::TextDisabled("Misc options...");
        }

        ImGui::Separator();
        if (ImGui::Button("CLOSE", ImVec2(-1, 38))) {
            MenDeal = false;
        }
        ImGui::End();
    }

    ImGui::Render();
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), cmd, enc);
    [enc endEncoding];

    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (drawable) [cmd presentDrawable:drawable];
    [cmd commit];
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {}

@end

// ================= INIT =================
@implementation JHCJDrawView

+ (void)load {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        //FName::GNames = GetGNames();
      /*  while (!FName::GNames) {
            FName::GNames = GetGNames();
            [NSThread sleepForTimeInterval:0.8];
        }
        UObject::GUObjectArray = (FUObjectArray*)CHEATBOTOWNER();*/
        
        [[metalbiew sharedInstance] startOverlay];
    });
}

@end
