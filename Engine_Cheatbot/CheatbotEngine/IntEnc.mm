// IntEnc.mm — Final fixed: ESP WorldToScreen SDK base + DisplaySize points + normal font
// Volume Up/Down menu + Pure ImGui + No Canvas + No Touch Issues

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
#import "SDK.hpp"
#include "Tools.h"
#include <vector>
#include <string>
#include <map>
#include <cmath>

using namespace std;
using namespace SDK;

#define kWidth  [UIScreen mainScreen].bounds.size.width
#define kHeight [UIScreen mainScreen].bounds.size.height

// ================= GLOBALS =================
bool MenDeal = false;
bool IsBone = true;
bool Is3Dbox = false;
bool isLineEsp = true;
bool isTextEsp = true;
bool isHpBarEsp = true;

ASTExtraPlayerCharacter *localPlayer = nullptr;
ASTExtraPlayerController *localPlayerController = nullptr;

float glWidth  = 0;
float glHeight = 0;
float density = 0;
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

uintptr_t CHEATBOTOWNER() {
    return GetShadowTrackerAddr(0x109E108E8ULL);
}

TNameEntryArray *GetGNames() {
    uintptr_t fnAddr = GetShadowTrackerAddr(0x10491486CULL);
    if (!IsValidPtr(fnAddr)) return nullptr;
    using FnType = TNameEntryArray*(*)();
    return reinterpret_cast<FnType>(fnAddr)();
}

namespace off {
    constexpr uintptr_t FUN            = 0x1019A422C;
    constexpr uintptr_t DATA           = 0x10A029E80;
    constexpr uintptr_t ACTORARRAY_FUN = 0x105C96B1C;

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

    constexpr uintptr_t SCENE_WORLDLOCATION = 0x220;
    constexpr uintptr_t MESH                = 0x510;
    constexpr uintptr_t PlayerCameraManager = 0x548;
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

bool LineOfSightTo(uintptr_t object, uintptr_t Actor, FVector Pos, bool check) {
    if (!IsValidPtr(object)) return false;
    void **VTable = *(void ***)(object);
    if (!VTable || !IsValidPtr((uintptr_t)VTable[246])) return false;
    return ((bool(*)(uintptr_t, uintptr_t, FVector, bool))(VTable[246]))(object, Actor, Pos, check);
}

// ================= LOCAL PLAYER =================
void GetLocalPlayer() {
    auto GWorld = GetFullWorld();
    if (!GWorld) return;

    auto NetDriver = safe_read<UNetDriver*>((uintptr_t)GWorld + off::UWORLD_NETDRIVER);
    if (!NetDriver) return;

    auto ServerConnection = safe_read<UNetConnection*>((uintptr_t)NetDriver + off::NETDRIVER_SERVERCONN);
    if (!ServerConnection) return;

    localPlayerController = safe_read<ASTExtraPlayerController*>((uintptr_t)ServerConnection + off::SERVERCONN_PLAYERCTRL);
    if (!localPlayerController) return;

    auto Actors = GetActors();
    for (auto& Actor : Actors) {
        if (!Actor || !isObjectPlayer((uintptr_t)Actor)) continue;

        auto P = reinterpret_cast<ASTExtraPlayerCharacter*>(Actor);
        uint32_t pKey = safe_read<uint32_t>((uintptr_t)P + off::CHAR_PLAYERKEY);
        uint32_t cKey = safe_read<uint32_t>((uintptr_t)localPlayerController + off::CTRL_PLAYERKEY);

        if (pKey == cKey) {
            localPlayer = P;
            break;
        }
    }
}
/*
// ================= ESP (manual projection, SDK CameraCache base) =================
void DrawESP(ImDrawList* draw) {
    ImVec2 ds = ImGui::GetIO().DisplaySize;
    float screenW = ds.x;
    float screenH = ds.y;
    if (screenW <= 0 || screenH <= 0) return;

    // Watermark
    draw->AddText(NULL, 14.0f, ImVec2(screenW * 0.72f, 40), IM_COL32(255, 255, 0, 255),
                  "Join Telegram :- @Noob_Modz");

    if (!localPlayer || !localPlayerController) return;

    auto* camMgr = localPlayerController->PlayerCameraManager;
    if (!IsValidPtr((uintptr_t)camMgr)) return;

    FVector  camLoc = camMgr->CameraCache.POV.Location;
    FRotator camRot = camMgr->CameraCache.POV.Rotation;
    float    fov    = camMgr->CameraCache.POV.FOV;

    if (fov < 1.f || fov > 179.f) return;

    float radians = 3.14159265f / 180.f;
    float sp = sinf(camRot.Pitch * radians), cp = cosf(camRot.Pitch * radians);
    float sy = sinf(camRot.Yaw   * radians), cy = cosf(camRot.Yaw   * radians);

    FVector forward{ cp * cy, cp * sy, sp };
    FVector right  { -sy, cy, 0.f };
    FVector up     { -sp * cy, -sp * sy, cp };

    float focal = screenW * 0.5f / tanf(fov * radians * 0.5f);

    auto project = [&](const FVector& world, FVector2D& out) -> bool {
        FVector d{ world.X - camLoc.X, world.Y - camLoc.Y, world.Z - camLoc.Z };
        float depth = d.X * forward.X + d.Y * forward.Y + d.Z * forward.Z;
        if (depth <= 1.f) return false;
        float horiz = d.X * right.X + d.Y * right.Y + d.Z * right.Z;
        float vert  = d.X * up.X    + d.Y * up.Y    + d.Z * up.Z;
        out.X = screenW * 0.5f + horiz * focal / depth;
        out.Y = screenH * 0.5f - vert  * focal / depth;
        return true;
    };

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
        bool IsVisible = LineOfSightTo((uintptr_t)localPlayerController, (uintptr_t)camMgr, HeadBone, true);

        ImU32 Color = IsVisible ? IM_COL32(0, 255, 0, 255) : IM_COL32(255, 0, 0, 255);
        if (isBot) Color = IM_COL32(0, 255, 255, 255);

        FVector HeadPos = GetBonePos((uintptr_t)Player, 6);
        FVector RootPos = GetBonePos((uintptr_t)Player, 0);

        FVector2D HeadPosition, RootPosition;
        if (!project(HeadPos, HeadPosition)) continue;
        if (!project(RootPos, RootPosition)) continue;

        if (HeadPosition.X < 0 || HeadPosition.X > screenW ||
            HeadPosition.Y < 0 || HeadPosition.Y > screenH) continue;

        if (isLineEsp) {
            draw->AddLine(ImVec2(screenW / 2.0f, 0), ImVec2(HeadPosition.X, HeadPosition.Y), Color, 1.8f);
        }
    }
}
*/


ImVec2 ImGui::CalcTextSize2(const char* text, int, float fontSize)
{
    ImFont* font = ImGui::GetFont();
    if (!font || !text) return ImVec2(0, 0);
    return font->CalcTextSizeA(fontSize, FLT_MAX, 0.0f, text);
}

ImColor outlinecolor = IM_COL32(10, 10, 10, 255);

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
// ================= ESP (GetViewportSize base, Android name+distance) =================
void DrawESP(ImDrawList* draw) {
    if (glWidth <= 0 || glHeight <= 0) return;

    // Watermark (baad me fix karenge, abhi 20.0f readable)
    draw->AddText(NULL, 20.0f, ImVec2((float)glWidth / 150 + glWidth / 1.3f, 680),
                  IM_COL32(255, 255, 0, 255), "Join Telegram :- @Noob_Modz");

    if (!localPlayer || !localPlayerController) return;
    if (!IsValidPtr((uintptr_t)localPlayerController)) return;

    // GetViewportSize ek baar per frame (loop ke bahar) → no lag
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

        // colors — Android jaisa (bot visible green, player visible green, player not visible red, bot not visible white)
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

        // Name + Distance — Android same (25.0f font, RootPosition se, 30px gap)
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
}

// ================= METAL VIEW =================
@interface MenuMTKView : MTKView
@end

@implementation MenuMTKView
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
    dispatch_once(&once, ^{
        g_menu = [[metalbiew alloc] init];
    });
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
            io.Fonts->AddFontDefault();   // normal size — points-mindset
            ImGui_ImplMetal_Init(_device);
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
    v.userInteractionEnabled = NO;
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
            if (w.isKeyWindow) {
                root = w;
                break;
            }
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
        ow.userInteractionEnabled = NO;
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

- (void)drawInMTKView:(MTKView *)view {
    if (!self.device || !self.commandQueue) return;

    ImGuiIO& io = ImGui::GetIO();

    // DisplaySize = bounds (POINTS) — same space as ProjectWorldToScreen output
io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
CGFloat scale = view.window.screen.nativeScale ?: 1.0;
io.DisplayFramebufferScale = ImVec2(scale, scale);
io.DeltaTime = 1.0f / 60.0f;

density  = scale * 160.0f;                      // <-- ADD: Android DPI equivalent
glWidth  = view.bounds.size.width;
glHeight = view.bounds.size.height;

    id<MTLCommandBuffer> cmd = [self.commandQueue commandBuffer];
    MTLRenderPassDescriptor *rpd = view.currentRenderPassDescriptor;
    if (!rpd) {
        [cmd commit];
        return;
    }

    id<MTLRenderCommandEncoder> enc = [cmd renderCommandEncoderWithDescriptor:rpd];
    ImGui_ImplMetal_NewFrame(rpd);
    ImGui::NewFrame();

    ImDrawList *bg = ImGui::GetBackgroundDrawList();
    GetLocalPlayer();
    DrawESP(bg);

    if (MenDeal) {
        ImGui::SetNextWindowSize(ImVec2(300, 280), ImGuiCond_FirstUseEver);
        ImGui::Begin("BGMI iOS", &MenDeal, ImGuiWindowFlags_NoCollapse);
        ImGui::TextColored(ImVec4(1.f, 0.25f, 0.25f, 1.f), "Internal Menu");
        ImGui::Separator();
        ImGui::Checkbox("Line ESP", &isLineEsp);
        ImGui::Checkbox("Skeleton", &IsBone);
        ImGui::Checkbox("Name + Dist", &isTextEsp);
        ImGui::Checkbox("Health Bar", &isHpBarEsp);
        ImGui::Checkbox("3D Box", &Is3Dbox);
        ImGui::Separator();
        if (ImGui::Button("Close Menu", ImVec2(-1, 34))) {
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
        FName::GNames = GetGNames();
        while (!FName::GNames) {
            FName::GNames = GetGNames();
            [NSThread sleepForTimeInterval:0.8];
        }
        UObject::GUObjectArray = (FUObjectArray*)CHEATBOTOWNER();

        [[metalbiew sharedInstance] startOverlay];
    });
}

@end
