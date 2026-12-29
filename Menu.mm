#import "Menu.h"

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>

#import "imgui.h"
#import "imgui_impl_metal.h"

#include <math.h>
#include <string.h>

// =====================================================
// NOVA STATE
// =====================================================

static bool show_wh = false;
static bool show_skeleton = false;
static bool show_silent = false;
static bool show_fov = true;

static float fov_radius = 45.0f;

static ImVec4 wallhackColor = ImVec4(0.20f, 0.85f, 1.00f, 1);
static ImVec4 skeletonColor = ImVec4(0.70f, 0.35f, 1.00f, 1);
static ImVec4 fovColor = ImVec4(0.35f, 0.75f, 1.00f, 1);
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.00f, 1);

static bool isMenuOpen = false;
static int selectedTab = 0;
static int selectedDesign = 0;

static Menu *sharedMenu = nil;

static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

// =====================================================
// COLORS
// =====================================================

static ImVec4 Darken(ImVec4 c, float a) {
    return ImVec4(c.x * a, c.y * a, c.z * a, c.w);
}

static ImVec4 Lighten(ImVec4 c, float a) {
    return ImVec4(
        fminf(1, c.x + a),
        fminf(1, c.y + a),
        fminf(1, c.z + a),
        c.w
    );
}

static ImU32 ColorU32(ImVec4 c, float alpha = 1) {
    return ImGui::ColorConvertFloat4ToU32(
        ImVec4(c.x, c.y, c.z, c.w * alpha)
    );
}

// =====================================================
// DESIGN
// =====================================================

static void ApplyDesign(int design) {
    ImGuiStyle& s = ImGui::GetStyle();

    ImVec4 accent = menuAccent;

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.95f, 0.96f, 1, 1);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.48f, 0.51f, 0.62f, 1);

    s.Colors[ImGuiCol_Border] = accent;
    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = accent;
    s.Colors[ImGuiCol_SliderGrabActive] = Lighten(accent, 0.2f);

    s.Colors[ImGuiCol_Button] = Darken(accent, 0.42f);
    s.Colors[ImGuiCol_ButtonHovered] = Darken(accent, 0.20f);
    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] = Darken(accent, 0.42f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.20f);
    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.09f, 0.10f, 0.16f, 1);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.15f, 0.16f, 0.24f, 1);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.19f, 0.20f, 0.30f, 1);

    s.Colors[ImGuiCol_ScrollbarBg] =
        ImVec4(0.035f, 0.04f, 0.07f, 1);

    s.Colors[ImGuiCol_ScrollbarGrab] = Darken(accent, 0.65f);
    s.Colors[ImGuiCol_ScrollbarGrabHovered] = accent;
    s.Colors[ImGuiCol_ScrollbarGrabActive] = Lighten(accent, 0.15f);

    if (design == 0) {
        s.WindowRounding = 20;
        s.ChildRounding = 15;
        s.FrameRounding = 10;
        s.PopupRounding = 13;
        s.GrabRounding = 10;
        s.ScrollbarRounding = 10;

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.035f, 0.04f, 0.07f, 0.98f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.055f, 0.065f, 0.105f, 0.98f);
    }
    else if (design == 1) {
        s.WindowRounding = 8;
        s.ChildRounding = 6;
        s.FrameRounding = 5;
        s.PopupRounding = 6;
        s.GrabRounding = 5;
        s.ScrollbarRounding = 5;

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.025f, 0.03f, 0.04f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.05f, 0.06f, 0.075f, 0.98f);
    }
    else {
        s.WindowRounding = 24;
        s.ChildRounding = 18;
        s.FrameRounding = 13;
        s.PopupRounding = 16;
        s.GrabRounding = 12;
        s.ScrollbarRounding = 12;

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.06f, 0.035f, 0.105f, 0.98f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.095f, 0.055f, 0.145f, 0.98f);
    }
}

// =====================================================
// TOUCH INPUT COMPATIBILITY
// =====================================================

static void SetMousePosition(float x, float y) {
    if (!g_ctx) return;

    ImGui::SetCurrentContext(g_ctx);
    ImGuiIO& io = ImGui::GetIO();

#if IMGUI_VERSION_NUM >= 18700
    io.AddMousePosEvent(x, y);
#else
    io.MousePos = ImVec2(x, y);
#endif
}

static void SetMouseButton(bool pressed) {
    if (!g_ctx) return;

    ImGui::SetCurrentContext(g_ctx);
    ImGuiIO& io = ImGui::GetIO();

#if IMGUI_VERSION_NUM >= 18700
    io.AddMouseButtonEvent(0, pressed);
#else
    io.MouseDown[0] = pressed;
#endif
}

// =====================================================
// COLOR PICKER
// =====================================================

static void ColorSquare(const char *id, ImVec4 *color) {
    if (!color) return;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##square",
        *color,
        ImGuiColorEditFlags_NoTooltip,
        ImVec2(48, 42)
    )) {
        ImGui::OpenPopup("SPECTRUM");
    }

    if (ImGui::BeginPopup("SPECTRUM")) {
        ImGui::TextColored(menuAccent, "%s", id);
        ImGui::Separator();

        ImGui::ColorPicker4(
            "##picker",
            (float *)color,
            ImGuiColorEditFlags_AlphaBar |
            ImGuiColorEditFlags_PickerHueWheel |
            ImGuiColorEditFlags_DisplayRGB
        );

        ImGui::EndPopup();
    }

    ImGui::PopID();
}

// =====================================================
// HEADER GRAPHICS
// =====================================================

static void DrawWave(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0) return;

    for (int wave = 0; wave < 3; wave++) {
        ImVec2 previous;

        for (int i = 0; i <= 65; i++) {
            float x = width * i / 65.0f;

            float y =
                sinf(x / width * 8 + time + wave) *
                height * 0.16f;

            ImVec2 current(
                pos.x + x,
                pos.y + height * 0.5f + y + wave * 7
            );

            if (i > 0) {
                ImVec4 c = menuAccent;
                c.w = 0.25f;

                draw->AddLine(
                    previous,
                    current,
                    ColorU32(c),
                    1.4f
                );
            }

            previous = current;
        }
    }
}

// =====================================================
// UI HELPERS
// =====================================================

static void SectionTitle(
    const char *title,
    const char *subtitle
) {
    ImGui::TextColored(menuAccent, "%s", title);
    ImGui::TextDisabled("%s", subtitle);
    ImGui::Spacing();
}

static void TabButton(
    const char *label,
    int index,
    float width
) {
    bool active = selectedTab == index;

    if (active) {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            menuAccent
        );

        ImGui::PushStyleColor(
            ImGuiCol_Text,
            ImVec4(1, 1, 1, 1)
        );
    }

    if (ImGui::Button(label, ImVec2(width, 50))) {
        selectedTab = index;
    }

    if (active) {
        ImGui::PopStyleColor(2);
    }
}

static void FeatureCard(
    const char *title,
    const char *description,
    bool *enabled,
    ImVec4 *color
) {
    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.075f, 0.085f, 0.13f, 1)
    );

    float height = color ? 125 : 88;

    ImGui::BeginChild(
        title,
        ImVec2(0, height),
        true
    );

    ImGui::Checkbox(title, enabled);

    ImGui::TextDisabled("%s", description);

    if (color) {
        ImGui::Spacing();
        ImGui::TextDisabled("COLOR");
        ImGui::SameLine();
        ColorSquare(title, color);
    }

    ImGui::EndChild();

    ImGui::PopStyleColor();

    ImGui::Spacing();
}

// =====================================================
// TOUCH VIEW
// =====================================================

@interface NOVAMTKView : MTKView
@end

@implementation NOVAMTKView

- (void)updateTouch:(NSSet<UITouch *> *)touches {
    if (!g_ctx || touches.count == 0) return;

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    SetMousePosition(
        (float)point.x,
        (float)point.y
    );
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {

    [super touchesBegan:touches withEvent:event];

    [self updateTouch:touches];

    SetMouseButton(true);
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {

    [super touchesMoved:touches withEvent:event];

    [self updateTouch:touches];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {

    [self updateTouch:touches];

    SetMouseButton(false);

    [super touchesEnded:touches withEvent:event];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {

    SetMouseButton(false);

    [super touchesCancelled:touches withEvent:event];
}

@end

// =====================================================
// MENU CONTROLLER
// =====================================================

@interface Menu () <MTKViewDelegate>

@property(nonatomic, strong) id<MTLDevice> device;
@property(nonatomic, strong) id<MTLCommandQueue> queue;
@property(nonatomic, strong) NOVAMTKView *mtk;

@end

@implementation Menu

// =====================================================
// INIT
// =====================================================

- (instancetype)init {
    self = [super init];

    if (!self) return nil;

    _device = MTLCreateSystemDefaultDevice();

    if (!_device) return self;

    _queue = [_device newCommandQueue];

    if (!_queue) return self;

    if (!g_ctx) {
        IMGUI_CHECKVERSION();

        g_ctx = ImGui::CreateContext();

        if (!g_ctx) return self;

        ImGui::SetCurrentContext(g_ctx);

        ImGui::StyleColorsDark();

        ImGuiIO& io = ImGui::GetIO();

        io.IniFilename = nullptr;
        io.LogFilename = nullptr;

        io.FontGlobalScale = 1.30f;

        io.ConfigWindowsMoveFromTitleBarOnly = true;

        ImGuiStyle& style = ImGui::GetStyle();

        style.ScaleAllSizes(1.25f);

        style.WindowPadding = ImVec2(20, 20);
        style.FramePadding = ImVec2(14, 11);
        style.ItemSpacing = ImVec2(12, 14);

        ApplyDesign(0);

        g_imgui = true;
    }

    ImGui::SetCurrentContext(g_ctx);

    if (!g_metal) {
        g_metal = ImGui_ImplMetal_Init(_device);
    }

    return self;
}

// =====================================================
// LOAD VIEW
// =====================================================

- (void)loadView {
    self.mtk = [[NOVAMTKView alloc]
        initWithFrame:UIScreen.mainScreen.bounds
        device:self.device
    ];

    self.mtk.backgroundColor = UIColor.clearColor;

    self.mtk.clearColor =
        MTLClearColorMake(0, 0, 0, 0);

    self.mtk.opaque = NO;

    self.mtk.contentScaleFactor =
        UIScreen.mainScreen.scale;

    self.mtk.userInteractionEnabled = YES;
    self.mtk.multipleTouchEnabled = NO;

    self.mtk.delegate = self;

    self.mtk.paused = YES;
    self.mtk.enableSetNeedsDisplay = NO;
    self.mtk.preferredFramesPerSecond = 60;

    self.view = self.mtk;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;
}

// =====================================================
// SIZE CHANGE
// =====================================================

- (void)mtkView:(MTKView *)view
 drawableSizeWillChange:(CGSize)size {
    (void)view;
    (void)size;
}

// =====================================================
// RENDER
// =====================================================

- (void)drawInMTKView:(MTKView *)view {

    if (!g_imgui || !g_metal || !g_ctx) return;

    if (!isMenuOpen || view.hidden) return;

    ImGui::SetCurrentContext(g_ctx);

    MTLRenderPassDescriptor *rp =
        view.currentRenderPassDescriptor;

    id<CAMetalDrawable> drawable =
        view.currentDrawable;

    if (!rp || !drawable) return;

    id<MTLCommandBuffer> cb =
        [self.queue commandBuffer];

    if (!cb) return;

    ImGui_ImplMetal_NewFrame(rp);

    ImGuiIO& io = ImGui::GetIO();

    io.DisplaySize = ImVec2(
        view.bounds.size.width,
        view.bounds.size.height
    );

    // БЕЗ ЭТОГО ImGui считает кадр размером DisplaySize В ПИКСЕЛЯХ,
    // а реальный Metal-дроублл на retina в 2-3 раза больше (bounds × 
    // contentScaleFactor) — отсюда и контент в углу экрана, и
    // прозрачная "дыра" на весь остальной экран (там просто ничего
    // не рисуется, виден clearColor = (0,0,0,0)).
    io.DisplayFramebufferScale = ImVec2(
        (float)view.contentScaleFactor,
        (float)view.contentScaleFactor
    );

    io.DeltaTime = 1.0f / 60.0f;

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    // RESPONSIVE SIZE

    float winW = fminf(560, screenW * 0.94f);
    float winH = fminf(820, screenH * 0.90f);

    winW = fmaxf(280, winW);
    winH = fmaxf(400, fminf(winH, screenH - 12));

    ImGui::SetNextWindowSize(
        ImVec2(winW, winH),
        ImGuiCond_Always
    );

    ImGui::SetNextWindowPos(
        ImVec2(
            (screenW - winW) * 0.5f,
            (screenH - winH) * 0.5f
        ),
        ImGuiCond_Always
    );

    bool closePressed = false;

    ImGui::Begin(
        "NOVA",
        nullptr,
        ImGuiWindowFlags_NoResize |
        ImGuiWindowFlags_NoCollapse |
        ImGuiWindowFlags_NoTitleBar |
        ImGuiWindowFlags_NoSavedSettings
    );

    // HEADER

    ImVec2 windowPos = ImGui::GetWindowPos();
    ImVec2 windowSize = ImGui::GetWindowSize();

    DrawWave(
        ImGui::GetWindowDrawList(),
        ImVec2(windowPos.x + 15, windowPos.y + 5),
        windowSize.x * 0.65f,
        45,
        time
    );

    ImGui::TextColored(menuAccent, "NOVA");

    ImGui::SameLine();

    ImGui::TextDisabled("/ NEURAL INTERFACE");

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 42
    );

    closePressed = ImGui::Button(
        "X",
        ImVec2(38, 38)
    );

    ImGui::Separator();
    ImGui::Spacing();

    // NAVIGATION

    float spacing = ImGui::GetStyle().ItemSpacing.x;

    float tabWidth =
        (ImGui::GetContentRegionAvail().x - spacing * 2) / 3;

    TabButton("VISUALS", 0, tabWidth);

    ImGui::SameLine();

    TabButton("AIM", 1, tabWidth);

    ImGui::SameLine();

    TabButton("SETTINGS", 2, tabWidth);

    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    // CONTENT

    ImGui::BeginChild(
        "NOVA_CONTENT",
        ImVec2(0, 0),
        false,
        ImGuiWindowFlags_AlwaysVerticalScrollbar
    );

    // =================================================
    // VISUALS
    // =================================================

    if (selectedTab == 0) {

        SectionTitle(
            "VISUAL SYSTEM",
            "Customize visual appearance"
        );

        FeatureCard(
            "Wallhack (ESP)",
            "Wallhack visual feature",
            &show_wh,
            &wallhackColor
        );

        FeatureCard(
            "Skeleton",
            "Skeleton visibility and color",
            &show_skeleton,
            &skeletonColor
        );

        ImGui::TextColored(menuAccent, "LIVE PREVIEW");

        ImVec2 p = ImGui::GetCursorScreenPos();

        float width = ImGui::GetContentRegionAvail().x;

        ImDrawList *draw = ImGui::GetWindowDrawList();

        ImVec2 a(p.x, p.y + 5);
        ImVec2 b(p.x + width, p.y + 155);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(12, 16, 29, 255),
            14
        );

        if (show_wh) {

            draw->AddRect(
                ImVec2(a.x + 18, a.y + 25),
                ImVec2(a.x + 115, a.y + 95),
                ColorU32(wallhackColor),
                8,
                0,
                2.5f
            );

            draw->AddText(
                ImVec2(a.x + 20, a.y + 108),
                ColorU32(wallhackColor),
                "ESP ACTIVE"
            );

        } else {

            draw->AddText(
                ImVec2(a.x + 20, a.y + 55),
                IM_COL32(120, 130, 150, 255),
                "ESP DISABLED"
            );
        }

        if (show_skeleton) {

            ImVec2 c(a.x + width * 0.70f, a.y + 78);

            draw->AddCircle(
                ImVec2(c.x, c.y - 38),
                10,
                ColorU32(skeletonColor),
                24,
                2.5f
            );

            draw->AddLine(
                ImVec2(c.x, c.y - 28),
                ImVec2(c.x, c.y + 20),
                ColorU32(skeletonColor),
                2.5f
            );

            draw->AddLine(
                ImVec2(c.x, c.y - 12),
                ImVec2(c.x - 25, c.y + 5),
                ColorU32(skeletonColor),
                2.5f
            );

            draw->AddLine(
                ImVec2(c.x, c.y - 12),
                ImVec2(c.x + 25, c.y + 5),
                ColorU32(skeletonColor),
                2.5f
            );

            draw->AddLine(
                ImVec2(c.x, c.y + 20),
                ImVec2(c.x - 20, c.y + 58),
                ColorU32(skeletonColor),
                2.5f
            );

            draw->AddLine(
                ImVec2(c.x, c.y + 20),
                ImVec2(c.x + 20, c.y + 58),
                ColorU32(skeletonColor),
                2.5f
            );
        }

        ImGui::Dummy(ImVec2(width, 165));
    }

    // =================================================
    // AIM
    // =================================================

    else if (selectedTab == 1) {

        SectionTitle(
            "AIM CONTROL",
            "Visual configuration"
        );

        ImGui::PushStyleColor(
            ImGuiCol_ChildBg,
            ImVec4(0.075f, 0.085f, 0.13f, 1)
        );

        ImGui::BeginChild(
            "AIM_CARD",
            ImVec2(0, show_silent ? 310 : 115),
            true
        );

        ImGui::Checkbox("Silent Aim", &show_silent);

        ImGui::TextDisabled(
            "Toggle the feature state"
        );

        if (show_silent) {

            ImGui::Spacing();
            ImGui::Separator();
            ImGui::Spacing();

            ImGui::TextColored(
                menuAccent,
                "FOV CONFIGURATION"
            );

            ImGui::Spacing();

            ImGui::Checkbox(
                "Show FOV",
                &show_fov
            );

            ImGui::Spacing();

            ImGui::Text("FOV Radius");

            ImGui::SameLine();

            ImGui::TextColored(
                menuAccent,
                "%.0f px",
                fov_radius
            );

            ImGui::SetNextItemWidth(-1);

            ImGui::SliderFloat(
                "##FOV_RADIUS",
                &fov_radius,
                5,
                150,
                "%.0f px"
            );

            ImGui::Spacing();

            ImGui::Text("FOV COLOR");

            ImGui::SameLine();

            ColorSquare("FOV spectrum", &fovColor);

        } else {

            ImGui::TextDisabled(
                "Enable Silent Aim to display FOV settings."
            );
        }

        ImGui::EndChild();

        ImGui::PopStyleColor();

        ImGui::Spacing();

        ImGui::TextColored(
            menuAccent,
            "FOV PREVIEW"
        );

        ImVec2 p = ImGui::GetCursorScreenPos();

        float width = ImGui::GetContentRegionAvail().x;

        ImDrawList *draw = ImGui::GetWindowDrawList();

        draw->AddRectFilled(
            p,
            ImVec2(p.x + width, p.y + 180),
            IM_COL32(10, 14, 25, 255),
            14
        );

        ImVec2 center(
            p.x + width * 0.5f,
            p.y + 90
        );

        if (show_silent && show_fov) {

            draw->AddCircle(
                center,
                fov_radius,
                ColorU32(fovColor),
                72,
                2.5f
            );

            draw->AddCircleFilled(
                center,
                3,
                ColorU32(menuAccent)
            );

        } else {

            draw->AddText(
                ImVec2(p.x + 18, p.y + 80),
                IM_COL32(120, 130, 150, 255),
                "FOV PREVIEW DISABLED"
            );
        }

        ImGui::Dummy(ImVec2(width, 190));
    }

    // =================================================
    // SETTINGS
    // =================================================

    else if (selectedTab == 2) {

        SectionTitle(
            "PERSONALIZATION",
            "Build your own NOVA atmosphere"
        );

        ImGui::TextColored(
            menuAccent,
            "INTERFACE DESIGN"
        );

        ImGui::Spacing();

        const char *names[] = {
            "NOVA",
            "CARBON",
            "NEBULA"
        };

        const char *descriptions[] = {
            "Modern futuristic interface",
            "Minimal industrial interface",
            "Atmospheric violet interface"
        };

        for (int i = 0; i < 3; i++) {

            bool active = selectedDesign == i;

            if (active) {
                ImGui::PushStyleColor(
                    ImGuiCol_Button,
                    menuAccent
                );
            }

            if (ImGui::Button(
                names[i],
                ImVec2(-1, 52)
            )) {

                selectedDesign = i;
                ApplyDesign(selectedDesign);
            }

            if (active) {
                ImGui::PopStyleColor();
            }

            ImGui::TextDisabled(
                "%s",
                descriptions[i]
            );

            ImGui::Spacing();
        }

        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(
            menuAccent,
            "ACCENT COLOR"
        );

        ImGui::TextDisabled(
            "Change the interface highlight color"
        );

        ImGui::Spacing();

        {
            ImVec4 before = menuAccent;

            ColorSquare(
                "Accent spectrum",
                &menuAccent
            );

            // ApplyDesign раньше вызывался каждый кадр безусловно —
            // пересчитываем стиль только когда акцент реально
            // поменялся в пикере, а не 60 раз в секунду вхолостую.
            if (before.x != menuAccent.x ||
                before.y != menuAccent.y ||
                before.z != menuAccent.z ||
                before.w != menuAccent.w) {

                ApplyDesign(selectedDesign);
            }
        }

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(
            menuAccent,
            "ANIMATION ENGINE"
        );

        ImGui::Text("WAVE");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.2f),
            "ACTIVE"
        );

        ImGui::Text("NETWORK");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.2f),
            "ACTIVE"
        );

        ImGui::Spacing();

        ImGui::TextDisabled(
            "NOVA UI / METAL EDITION"
        );
    }

    ImGui::EndChild();

    ImGui::End();

    // =================================================
    // FOV OVERLAY PREVIEW
    // =================================================

    if (show_silent && show_fov) {

        ImDrawList *bg = ImGui::GetBackgroundDrawList();

        ImVec2 center(
            screenW * 0.5f,
            screenH * 0.5f
        );

        float pulse =
            0.5f + 0.5f * sinf(time * 2);

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(fovColor, 0.8f + pulse * 0.15f),
            96,
            2
        );

        bg->AddCircle(
            center,
            fov_radius + 4 + pulse * 2,
            ColorU32(fovColor, 0.18f),
            96,
            1
        );
    }

    // =================================================
    // METAL RENDER
    // =================================================

    ImGui::Render();

    id<MTLRenderCommandEncoder> encoder =
        [cb renderCommandEncoderWithDescriptor:rp];

    if (encoder) {

        ImGui_ImplMetal_RenderDrawData(
            ImGui::GetDrawData(),
            cb,
            encoder
        );

        [encoder endEncoding];

        [cb presentDrawable:drawable];
    }

    [cb commit];

    // CLOSE

    if (closePressed) {

        isMenuOpen = false;

        view.hidden = YES;
        view.paused = YES;

        SetMouseButton(false);
    }
}

// =====================================================
// SHOW / HIDE
// =====================================================

+ (void)showMenu:(id)sender {

    (void)sender;

    dispatch_async(
        dispatch_get_main_queue(),
        ^{

            UIWindow *window = nil;

            if (@available(iOS 13.0, *)) {

                for (UIScene *scene in
                     UIApplication.sharedApplication.connectedScenes) {

                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *ws = (UIWindowScene *)scene;

                    for (UIWindow *candidate in ws.windows) {

                        if (candidate.isKeyWindow) {
                            window = candidate;
                            break;
                        }
                    }

                    if (window) break;
                }
            }

            if (!window) {
                window = UIApplication.sharedApplication.keyWindow;
            }

            if (!window) {
                window = UIApplication.sharedApplication.windows.firstObject;
            }

            if (!window) return;

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (!sharedMenu.device ||
                !sharedMenu.queue ||
                !sharedMenu.view ||
                !g_imgui ||
                !g_metal) {

                NSLog(@"[NOVA] Initialization failed");
                return;
            }

            if (sharedMenu.view.superview != window) {

                [sharedMenu.view removeFromSuperview];

                sharedMenu.view.frame = window.bounds;

                sharedMenu.view.autoresizingMask =
                    UIViewAutoresizingFlexibleWidth |
                    UIViewAutoresizingFlexibleHeight;

                [window addSubview:sharedMenu.view];
            }

            isMenuOpen = !isMenuOpen;

            sharedMenu.view.hidden = !isMenuOpen;

            if (isMenuOpen) {

                sharedMenu.view.frame = window.bounds;

                sharedMenu.mtk.paused = NO;

                [window bringSubviewToFront:sharedMenu.view];

                if (g_ctx) {

                    ImGui::SetCurrentContext(g_ctx);

#if IMGUI_VERSION_NUM >= 18700
                    ImGui::GetIO().AddMouseButtonEvent(0, false);
#else
                    ImGui::GetIO().MouseDown[0] = false;
#endif
                }

            } else {

                sharedMenu.mtk.paused = YES;

                SetMouseButton(false);
            }
        }
    );
}

@end

// =====================================================
// EXTERNAL ENTRY
// =====================================================

void setupMenu(void) {
    [Menu showMenu:nil];
}
