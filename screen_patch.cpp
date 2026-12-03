#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <windows.h>
#include <unknwn.h>
#include <cstdint>
#include <cmath>
#include <algorithm>
#include <array>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <cwchar>
#include <iterator>

namespace {

using CreateInput = HRESULT(WINAPI*)(HINSTANCE, DWORD, REFIID, void**, IUnknown*);
using PeekMessageFn = BOOL(WINAPI*)(LPMSG, HWND, UINT, UINT, UINT);
using ForceAspect = void(*)(bool);
using SetAspect = void(*)(float);
using BuildPerspective = void(*)(float*, float, float, float, float);
using BuildOrthographic = void(*)(float*, float, float, float, float, float, float);

constexpr DWORD kSteamTimestamp = 0x5ddba1f4;
constexpr DWORD kSteamImageSize = 0x1241000;
constexpr uintptr_t kPeekMessageImport = 0xbbfaf8;
constexpr uintptr_t kForceAspect = 0x53e0b0;
constexpr uintptr_t kSetAspect = 0x53e0d0;
constexpr uintptr_t kForceFlag = 0xfd6da6;
constexpr uintptr_t kOutputWidth = 0xfd6d94;
constexpr uintptr_t kOutputHeight = 0xfd6d98;
constexpr uintptr_t kActiveWidth = 0xfd6d9c;
constexpr uintptr_t kActiveHeight = 0xfd6da0;
constexpr uintptr_t kRequestedAspect = 0xfdeef0;
constexpr uintptr_t kCameraProjection = 0x45c550;
constexpr uintptr_t kPerspective = 0x39260;
constexpr uintptr_t kOrthographic = 0x39390;
constexpr uintptr_t kScreenOrthographic = 0x39110;
constexpr uintptr_t kPerspectiveCall = 0x45c64a;
constexpr uintptr_t kOrthographicCall = 0x45c5d9;
constexpr uintptr_t kToScreen = 0x45aab0;
constexpr uintptr_t kToWorld = 0x45acf0;
constexpr uintptr_t kWindowRay = 0x45aec0;
constexpr uintptr_t kViewportRay = 0x45b0f0;
constexpr uintptr_t kNativeTangent = 0xb28510;
constexpr float kOriginalAspect = 16.0f / 9.0f;
constexpr float kUiSafeAspect = 16.0f / 10.0f;

HMODULE module = nullptr;
uint8_t* engine = nullptr;
CreateInput createSystemInput = nullptr;
PeekMessageFn systemPeekMessage = nullptr;
INIT_ONCE initOnce = INIT_ONCE_STATIC_INIT;
DWORD gameThread = 0;
wchar_t logPath[MAX_PATH]{};
bool restoreForce = false;
int lastWidth = 0, lastHeight = 0;
bool fullViewportLogged = false;

template<typename T>
T Read(uintptr_t address) {
    return *reinterpret_cast<volatile const T*>(engine + address);
}

void Log(const char* line) {
    FILE* file = _wfopen(logPath, L"a");
    if (file) {
        std::fprintf(file, "%s\n", line);
        std::fclose(file);
    }
}

float ActiveAspect() {
    const int width = Read<int>(kActiveWidth);
    const int height = Read<int>(kActiveHeight);
    if (width < 128 || height < 128 || width > 32768 || height > 32768) {
        return kOriginalAspect;
    }
    return static_cast<float>(width) / static_cast<float>(height);
}

bool SameAspect(float left, float right) {
    return std::abs(left - right) <= 0.0001f;
}

enum class CameraKind { World, Ui, SeasonFourUi };
thread_local CameraKind cameraKind = CameraKind::World;
std::atomic<bool> seasonFourUi{false};

CameraKind ClassifyCamera(const uint8_t* camera) {
    if (!camera) return CameraKind::World;
    const auto* agent = *reinterpret_cast<uint8_t* const*>(camera + 0x50);
    if (!agent) return CameraKind::World;

    // AgentGetName reads the inline/allocated name at this offset.
    const size_t length = *reinterpret_cast<const size_t*>(agent + 0x68);
    if (length == 0 || length > 256) return CameraKind::World;
    const size_t capacity = *reinterpret_cast<const size_t*>(agent + 0x70);
    if (capacity < length) return CameraKind::World;
    const char* name = reinterpret_cast<const char*>(agent + 0x58);
    if (capacity >= 16) name = *reinterpret_cast<const char* const*>(name);
    if (!name) return CameraKind::World;
    const bool ui = _strnicmp(name, "cam_ui_", 7) == 0 || _stricmp(name, "cam_reticle") == 0 ||
                    _stricmp(name, "ui_subtitle_cam") == 0 || _stricmp(name, "cam_menu_main") == 0 ||
                    _stricmp(name, "cam_menu_pause") == 0 || _stricmp(name, "cam_vignettes") == 0;
    if (!ui) return CameraKind::World;
    return seasonFourUi.load(std::memory_order_relaxed) ? CameraKind::SeasonFourUi : CameraKind::Ui;
}

float OrthographicMinimum(float authored, CameraKind kind) {
    if (kind == CameraKind::Ui) return std::min(authored, kUiSafeAspect);
    return authored;
}

void CameraProject(uint8_t* camera, float* matrix, float nearPlane, float farPlane, bool swapDepth) {
    using Project = void(*)(uint8_t*, float*, float, float, bool);
    const auto previous = cameraKind;
    cameraKind = ClassifyCamera(camera);
    reinterpret_cast<Project>(engine + kCameraProjection)(camera, matrix, nearPlane, farPlane, swapDepth);
    cameraKind = previous;
}

float PerspectiveFit(float target, float cameraAspect, CameraKind kind) {
    // An automatic camera already receives the active ratio. An explicit
    // camera ratio describes the authored angle of view.
    const float authored = kind == CameraKind::Ui ? kUiSafeAspect :
        (kind == CameraKind::SeasonFourUi || SameAspect(cameraAspect, target) ? kOriginalAspect : cameraAspect);
    return std::min(1.0f, target / authored);
}

void CameraPerspective(float* matrix, float fov, float cameraAspect, float nearPlane, float farPlane) {
    auto build = reinterpret_cast<BuildPerspective>(engine + kPerspective);
    const float target = ActiveAspect();
    if (SameAspect(target, kOriginalAspect) || !std::isfinite(cameraAspect) || cameraAspect <= 0) {
        build(matrix, fov, cameraAspect, nearPlane, farPlane);
        return;
    }

    const float scale = PerspectiveFit(target, cameraAspect, cameraKind);
    build(matrix, fov, target, nearPlane, farPlane);
    matrix[0] *= scale;
    matrix[5] *= scale;
}

void CameraOrthographic(float* matrix, float left, float right, float top, float bottom,
                        float nearPlane, float farPlane) {
    auto build = reinterpret_cast<BuildOrthographic>(engine + kOrthographic);
    build(matrix, left, right, top, bottom, nearPlane, farPlane);

    const float target = ActiveAspect();
    if (SameAspect(target, kOriginalAspect)) {
        return;
    }
    const float height = std::abs(top - bottom);
    const float width = std::abs(right - left);
    if (!(width > 0 && height > 0) || !std::isfinite(width) || !std::isfinite(height)) {
        return;
    }

    // Fit the complete authored rectangle and keep its center. Adjust the
    // translation along with the scale so off-center UI cameras stay aligned.
    const float original = width / height;
    const float minimum = OrthographicMinimum(original, cameraKind);
    const float xScale = original / std::max(target, minimum);
    const float yScale = std::min(1.0f, target / minimum);
    matrix[0] *= xScale;
    matrix[12] *= xScale;
    matrix[5] *= yScale;
    matrix[13] *= yScale;
}

float CameraScreenFit(const uint8_t* camera) {
    const float target = ActiveAspect();
    if (!camera || SameAspect(target, kOriginalAspect)) return 1.0f;
    const auto kind = ClassifyCamera(camera);
    if (camera[0x1dc]) {
        const auto* bounds = reinterpret_cast<const float*>(camera + 0x1e0);
        const float width = std::abs(bounds[1] - bounds[0]);
        const float height = std::abs(bounds[2] - bounds[3]);
        if (!(width > 0 && height > 0) || !std::isfinite(width) || !std::isfinite(height)) {
            return 1.0f;
        }
        const float authored = width / height;
        return std::min(1.0f, target / OrthographicMinimum(authored, kind));
    }
    const float aspect = *reinterpret_cast<const float*>(camera + 0x1c4);
    return PerspectiveFit(target, std::isfinite(aspect) && aspect > 0 ? aspect : target, kind);
}

float MapScreenPoint(float point, float scale) {
    return scale == 1.0f ? point : 0.5f + (point - 0.5f) * scale;
}

using ToScreen = float*(*)(uint8_t*, float*, const float*);

float* WorldToScreen(uint8_t* camera, float* screen, const float* world) {
    auto* output = reinterpret_cast<ToScreen>(engine + kToScreen)(camera, screen, world);
    const float scale = CameraScreenFit(camera);
    output[0] = MapScreenPoint(output[0], scale);
    output[1] = MapScreenPoint(output[1], scale);
    return output;
}

float* ScreenToWorld(uint8_t* camera, float* world, float x, float y, float depth) {
    using ToWorld = float*(*)(uint8_t*, float*, float, float, float);
    const float scale = 1.0f / CameraScreenFit(camera);
    return reinterpret_cast<ToWorld>(engine + kToWorld)(camera, world,
        MapScreenPoint(x, scale), MapScreenPoint(y, scale), depth);
}

thread_local float screenRayFit = 1.0f;

template<uintptr_t Ray>
float* ScreenRay(uint8_t* camera, float* direction, int x, int y) {
    using RayBuilder = float*(*)(uint8_t*, float*, int, int);
    const float previous = screenRayFit;
    screenRayFit = CameraScreenFit(camera);
    auto* result = reinterpret_cast<RayBuilder>(engine + Ray)(camera, direction, x, y);
    screenRayFit = previous;
    return result;
}

float ScreenRayTangent(float halfAngle) {
    using Tangent = float(*)(float);
    return reinterpret_cast<Tangent>(engine + kNativeTangent)(halfAngle) / screenRayFit;
}

// Screen-facing text uses its own projection after choosing a world anchor.
// Adjust that projection once so the label and its glyphs stay on the same
// scale as the button, selection artwork and hit target.
thread_local float textScreenFit = 1.0f;

float* ScreenTextAnchor(uint8_t* camera, float* screen, const float* world) {
    textScreenFit = CameraScreenFit(camera);
    return reinterpret_cast<ToScreen>(engine + kToScreen)(camera, screen, world);
}

void ScreenTextProjection(float* matrix, float left, float right, float top, float bottom,
                          float nearPlane, float farPlane) {
    reinterpret_cast<BuildOrthographic>(engine + kScreenOrthographic)(
        matrix, left, right, top, bottom, nearPlane, farPlane);
    matrix[0] *= textScreenFit;
    matrix[5] *= textScreenFit;
    matrix[12] *= textScreenFit;
    matrix[13] *= textScreenFit;
    textScreenFit = 1.0f;
}

uint8_t* AllocateProjectionRelays() {
    SYSTEM_INFO info{};
    GetSystemInfo(&info);
    const uintptr_t granularity = info.dwAllocationGranularity;
    const uintptr_t first = (reinterpret_cast<uintptr_t>(engine) + kSteamImageSize + granularity - 1)
                            & ~(granularity - 1);
    constexpr uintptr_t maxDistance = 0x20000000;
    for (uintptr_t offset = 0; offset < maxDistance; offset += granularity) {
        auto* page = static_cast<uint8_t*>(VirtualAlloc(reinterpret_cast<void*>(first + offset),
            info.dwPageSize, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE));
        if (page) {
            return page;
        }
    }
    return nullptr;
}

void WriteRelay(uint8_t* relay, uintptr_t destination) {
    constexpr uint8_t jump[] = {0xff, 0x25, 0, 0, 0, 0}; // jmp [rip + 0]
    std::memcpy(relay, jump, sizeof(jump));
    std::memcpy(relay + sizeof(jump), &destination, sizeof(destination));
}

bool InstallCameraProjectionHooks() {
    enum Relay : unsigned {
        Perspective, Orthographic, Camera, Project, Unproject, TextAnchor, TextProjection,
        WindowRay, ViewportRay, RayTangent, Count
    };
    struct CallSite {
        uintptr_t rva;
        uintptr_t original;
        Relay relay;
    };
    constexpr CallSite sites[] = {
        {kPerspectiveCall, kPerspective, Perspective}, {kOrthographicCall, kOrthographic, Orthographic},
        {0x456465, kCameraProjection, Camera}, {0x4569b8, kCameraProjection, Camera},
        {0x456a89, kCameraProjection, Camera}, {0x456c54, kCameraProjection, Camera},
        {0x45737f, kCameraProjection, Camera},
        {0x1a5538, kToScreen, Project}, {0x2204da, kToScreen, Project},
        {0x76da26, kToScreen, Project}, {0x76f0c3, kToScreen, Project},
        {0x771c86, kToScreen, Project}, {0x77715f, kToScreen, Project},
        {0x778180, kToScreen, Project}, {0x79e0e6, kToScreen, Project},
        {0x21e084, kToWorld, Unproject}, {0x21e450, kToWorld, Unproject},
        {0x21fe32, kToWorld, Unproject}, {0x76dc8f, kToWorld, Unproject},
        {0x76ef60, kToWorld, Unproject}, {0x7782ce, kToWorld, Unproject},
        {0x4ba7e9, kToScreen, TextAnchor}, {0x4c1fb9, kToScreen, TextAnchor},
        {0x4baa0a, kScreenOrthographic, TextProjection}, {0x4c21cb, kScreenOrthographic, TextProjection},
        {0x78042a, kWindowRay, WindowRay}, {0x7a7a8b, kWindowRay, WindowRay},
        {0x21dc39, kViewportRay, ViewportRay}, {0x21fa5b, kViewportRay, ViewportRay},
        {0x77ff7d, kViewportRay, ViewportRay}, {0x7801bb, kViewportRay, ViewportRay},
        {0x45b009, kNativeTangent, RayTangent}, {0x45b1e1, kNativeTangent, RayTangent},
    };
    for (const auto& site : sites) {
        const auto* call = engine + site.rva;
        const auto expected = static_cast<int32_t>(static_cast<intptr_t>(site.original) -
                                                   static_cast<intptr_t>(site.rva + 5));
        int32_t actual = 0;
        std::memcpy(&actual, call + 1, sizeof(actual));
        if (*call != 0xe8 || actual != expected) return false;
    }

    auto* relays = AllocateProjectionRelays();
    if (!relays) return false;
    constexpr unsigned relaySize = 16;
    constexpr unsigned relayBytes = Count * relaySize;
    const uintptr_t destinations[] = {
        reinterpret_cast<uintptr_t>(&CameraPerspective),
        reinterpret_cast<uintptr_t>(&CameraOrthographic),
        reinterpret_cast<uintptr_t>(&CameraProject),
        reinterpret_cast<uintptr_t>(&WorldToScreen),
        reinterpret_cast<uintptr_t>(&ScreenToWorld),
        reinterpret_cast<uintptr_t>(&ScreenTextAnchor),
        reinterpret_cast<uintptr_t>(&ScreenTextProjection),
        reinterpret_cast<uintptr_t>(&ScreenRay<kWindowRay>),
        reinterpret_cast<uintptr_t>(&ScreenRay<kViewportRay>),
        reinterpret_cast<uintptr_t>(&ScreenRayTangent),
    };
    static_assert(std::size(destinations) == Count);
    for (unsigned i = 0; i < Count; ++i) {
        WriteRelay(relays + i * relaySize, destinations[i]);
    }
    DWORD prior = 0;
    if (!VirtualProtect(relays, relayBytes, PAGE_EXECUTE_READ, &prior)) {
        VirtualFree(relays, 0, MEM_RELEASE);
        return false;
    }
    FlushInstructionCache(GetCurrentProcess(), relays, relayBytes);

    // Set every affected page writable before altering the first call site.
    // Adjacent sites can share a page, so restore protection in reverse order.
    std::array<DWORD, std::size(sites)> protection{};
    size_t opened = 0;
    for (; opened < std::size(sites); ++opened) {
        if (!VirtualProtect(engine + sites[opened].rva, 5, PAGE_EXECUTE_READWRITE, &protection[opened])) {
            break;
        }
    }
    const bool installed = opened == std::size(sites);
    if (installed) {
        for (const auto& site : sites) {
            auto* call = engine + site.rva;
            const auto offset = static_cast<int32_t>(reinterpret_cast<intptr_t>(relays + site.relay * relaySize) -
                                                     reinterpret_cast<intptr_t>(call + 5));
            std::memcpy(call + 1, &offset, sizeof(offset));
            FlushInstructionCache(GetCurrentProcess(), call, 5);
        }
    }
    while (opened) {
        --opened;
        VirtualProtect(engine + sites[opened].rva, 5, protection[opened], &prior);
    }
    if (!installed) VirtualFree(relays, 0, MEM_RELEASE);
    return installed;
}

void UpdateViewport() {
    if (GetCurrentThreadId() != gameThread) {
        return;
    }

    const int width = Read<int>(kOutputWidth);
    const int height = Read<int>(kOutputHeight);
    if (width < 128 || height < 128 || width > 32768 || height > 32768) {
        return;
    }

    const bool nativeFrame = int64_t{width} * 9 == int64_t{height} * 16;
    const float aspect = static_cast<float>(width) / static_cast<float>(height);
    auto forceAspect = reinterpret_cast<ForceAspect>(engine + kForceAspect);
    auto setAspect = reinterpret_cast<SetAspect>(engine + kSetAspect);

    if (!nativeFrame) {
        if (Read<uint8_t>(kForceFlag)) {
            forceAspect(false);
            restoreForce = true;
        }
        if (Read<float>(kRequestedAspect) != aspect) {
            setAspect(aspect);
        }
    } else if (restoreForce) {
        setAspect(kOriginalAspect);
        forceAspect(true);
        restoreForce = false;
    }

    if (width != lastWidth || height != lastHeight) {
        lastWidth = width;
        lastHeight = height;
        fullViewportLogged = false;
        char line[144]{};
        std::snprintf(line, sizeof(line), "Render target %dx%d (aspect %.6f)", width, height, aspect);
        Log(line);
    }
    if (!nativeFrame && !fullViewportLogged &&
        Read<int>(kActiveWidth) == (width & ~1) && Read<int>(kActiveHeight) == (height & ~1)) {
        fullViewportLogged = true;
        Log("Engine viewport fills the render target (with native even-pixel alignment)");
    }
}

// The engine owns this Lua state. Run on its UI thread between frames
// and restore the existing stack after every call.
void UpdateUiLayout() {
    if (GetCurrentThreadId() != gameThread) {
        return;
    }
    static ULONGLONG nextProbe = 0;
    auto now = GetTickCount64();
    if (now < nextProbe) return;
    nextProbe = now + 200;
    auto* state = Read<void*>(0xfcec38);
    if (!state || !Read<int>(kActiveWidth)) return;
    using GetTop = int(*)(void*);
    using SetTop = void(*)(void*, int);
    using LoadBuffer = int(*)(void*, const char*, size_t, const char*, const char*);
    using Call = int(*)(void*, int, int, int, int, void*);
    using ToString = const char*(*)(void*, int, size_t*);
    auto top = reinterpret_cast<GetTop>(engine + 0x8a3c70);
    auto set = reinterpret_cast<SetTop>(engine + 0x8a3c90);
    auto load = reinterpret_cast<LoadBuffer>(engine + 0x8a9a90);
    auto call = reinterpret_cast<Call>(engine + 0x8a52c0);
    auto str = reinterpret_cast<ToString>(engine + 0x8a4270);
    static constexpr char source[] =
#include "adaptive_ui.inc"
    ;
    static constexpr char tick[] = "if TWDAdaptiveLayoutUpdate then return TWDAdaptiveLayoutUpdate() end";
    static void* installedState = nullptr;
    const bool installed = installedState == state;
    const int baseTop = top(state);
    int result = load(state, installed ? tick : source,
                      installed ? sizeof(tick)-1 : sizeof(source)-1, "@TWDAdaptiveUI", "t");
    if (!result) result = call(state, 0, 2, 0, 0, nullptr);
    static char last[8192]{};
    const auto* report = str(state, result ? -1 : -2, nullptr);
    if (!result) {
        const auto* season = str(state, -1, nullptr);
        seasonFourUi.store(season && season[0] == '4', std::memory_order_relaxed);
        installedState = report ? state : nullptr;
    }
    if (report && *report && std::strncmp(last, report, sizeof(last)-1) != 0) {
        std::snprintf(last, sizeof(last), "%s", report);
        Log(last);
    }
    set(state, baseTop);
}

std::atomic<bool> projectionsReady{false};

BOOL WINAPI PeekGameMessage(LPMSG msg, HWND window, UINT min, UINT max, UINT remove) {
    if (projectionsReady) {
        UpdateViewport();
        UpdateUiLayout();
    }
    return systemPeekMessage(msg, window, min, max, remove);
}

bool IsSupportedBuild() {
    const auto* dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(engine);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE || dos->e_lfanew < 0 || dos->e_lfanew > 4096) {
        return false;
    }
    const auto* nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(engine + dos->e_lfanew);
    constexpr uint8_t forceBytes[] = {
        0x3a,0x0d,0xf0,0x8c,0xa9,0x00,0x74,0x0d,0x88,0x0d,0xe8,
        0x8c,0xa9,0x00,0xc6,0x05,0xbe,0x8c,0xa9,0x00,0x01,0xc3
    };
    constexpr uint8_t setBytes[] = {
        0x0f,0x2e,0x05,0x39,0x57,0x9f,0x00,0xf3,0x0f,0x11,0x05,0x11,0x0e,0xaa,0x00,
        0x74,0x07,0xc6,0x05,0x9b,0x8c,0xa9,0x00,0x01,0xc3
    };
    return nt->Signature == IMAGE_NT_SIGNATURE &&
           nt->OptionalHeader.Magic == IMAGE_NT_OPTIONAL_HDR64_MAGIC &&
           nt->FileHeader.TimeDateStamp == kSteamTimestamp &&
           nt->OptionalHeader.SizeOfImage == kSteamImageSize &&
           std::memcmp(engine + kForceAspect, forceBytes, sizeof(forceBytes)) == 0 &&
           std::memcmp(engine + kSetAspect, setBytes, sizeof(setBytes)) == 0;
}

bool AttachViewportUpdate() {
    auto* slot = reinterpret_cast<void* volatile*>(engine + kPeekMessageImport);
    systemPeekMessage = PeekMessageW;
    void* original = reinterpret_cast<void*>(systemPeekMessage);
    if (*slot != original) {
        return false;
    }
    DWORD protect = 0;
    if (!VirtualProtect(const_cast<void**>(slot), sizeof(*slot), PAGE_READWRITE, &protect)) {
        return false;
    }
    const bool hooked = InterlockedCompareExchangePointer(
        slot, reinterpret_cast<void*>(&PeekGameMessage), original) == original;
    DWORD ignored = 0;
    VirtualProtect(const_cast<void**>(slot), sizeof(*slot), protect, &ignored);
    return hooked;
}

BOOL CALLBACK Initialize(PINIT_ONCE, PVOID, PVOID*) {
    wchar_t systemPath[MAX_PATH]{};
    const UINT systemLength = GetSystemDirectoryW(systemPath, MAX_PATH);
    constexpr wchar_t dllName[] = L"\\dinput8.dll";
    if (systemLength && systemLength < MAX_PATH - std::size(dllName)) {
        std::wcscpy(systemPath + systemLength, dllName);
        if (HMODULE system = LoadLibraryW(systemPath); system && system != module) {
            createSystemInput = reinterpret_cast<CreateInput>(GetProcAddress(system, "DirectInput8Create"));
        }
    }
    const DWORD length = GetModuleFileNameW(module, logPath, MAX_PATH);
    if (length == 0 || length == MAX_PATH) {
        return TRUE;
    }
    auto* filename = std::wcsrchr(logPath, L'\\');
    if (!filename || MAX_PATH - (filename + 1 - logPath) < 32) {
        return TRUE;
    }
    std::wcscpy(filename + 1, L"TWD_Definitive_ScreenPatch.log");

    engine = reinterpret_cast<uint8_t*>(GetModuleHandleW(nullptr));
    if (!createSystemInput) {
        Log("System DirectInput export unavailable.");
        return TRUE;
    }
    if (!engine || !IsSupportedBuild()) {
        Log("Unsupported executable. Viewport patch inactive.");
        return TRUE;
    }
    gameThread = GetCurrentThreadId();
    if (!AttachViewportUpdate()) {
        Log("PeekMessageW import unavailable or already hooked. Viewport patch inactive.");
        return TRUE;
    }
    projectionsReady = InstallCameraProjectionHooks();
    if (projectionsReady) {
        Log("TWD Definitive Screen Patch 0.3.18 active (Steam build 5952618)");
    } else {
        Log("Camera projection call sites unavailable. Viewport patch inactive.");
    }
    return TRUE;
}

}  // namespace

extern "C" HRESULT WINAPI DirectInput8Create(HINSTANCE instance, DWORD version,
                                              REFIID iid, void** object, IUnknown* outer) {
    InitOnceExecuteOnce(&initOnce, Initialize, nullptr, nullptr);
    return createSystemInput ? createSystemInput(instance, version, iid, object, outer) : E_FAIL;
}

BOOL WINAPI DllMain(HMODULE instance, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        module = instance;
        DisableThreadLibraryCalls(instance);
    }
    return TRUE;
}
