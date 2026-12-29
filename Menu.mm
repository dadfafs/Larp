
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

static float fov_radius = 25.0f;

static ImVec4 wallhackColor = ImVec4(0.20f, 0.85f, 1.00f, 1.00f);
static ImVec4 skeletonColor = ImVec4(0.70f, 0.35f, 1.00f, 1.00f);
static ImVec4 fovColor = ImVec4(0.35f, 0.75f, 1.00f, 1.00f);
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.00f, 1.00f);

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

static ImVec4 Darken(ImVec4 c, float amount) {
    return ImVec4(c.x * amount, c.y * amount, c.z * amount, c.w);
}

static ImVec4 Lighten(ImVec4 c, float amount) {
    return ImVec4(
        fminf(1.0f, c.x + amount),
        fminf(1.0f, c.y + amount),
        fminf(1.0f, c.z + amount),
        c.w
    );
}

static ImU32 ColorU32(ImVec4 c, float alpha = 1.0f) {
    return ImGui::ColorConvertFloat4ToU32(
        ImVec4(c.x, c.y, c.z, c.w * alpha)
    );
}

// =====================================================
// DESIGN SYSTEM
// =====================================================

static void ApplyDesign(int design) {
    ImGuiStyle& s = ImGui::GetStyle();
    ImVec4 accent = menuAccent;

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.Colors[ImGuiCol_Text] = ImVec4(0.94f, 0.95f, 1.0f, 1.0f);
    s.Colors[ImGuiCol_TextDisabled] = ImVec4(0.48f, 0.50f, 0.60f, 1.0f);

    s.Colors[ImGuiCol_Border] = accent;
    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = accent;
    s.Colors[ImGuiCol_SliderGrabActive] = Lighten(accent, 0.18f);

    s.Colors[ImGuiCol_Button] = Darken(accent, 0.48f);
    s.Colors[ImGuiCol_ButtonHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] = Darken(accent, 0.45f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_FrameBg] = ImVec4(0.09f, 0.10f, 0.15f, 1.0f);
    s.Colors[ImGuiCol_FrameBgHovered] = ImVec4(0.14f, 0.15f, 0.23f, 1.0f);
    s.Colors[ImGuiCol_FrameBgActive] = ImVec4(0.18f, 0.19f, 0.29f, 1.0f);

    if (design == 0) {
        s.WindowRounding = 20.0f;
        s.ChildRounding = 15.0f;
        s.FrameRounding = 10.0f;
        s.PopupRounding = 13.0f;
        s.GrabRounding = 10.0f;
        s.ScrollbarRounding = 10.0f;

        s.WindowPadding = ImVec2(18, 17);
        s.FramePadding = ImVec2(12, 9);
        s.ItemSpacing = ImVec2(11, 12);
        s.ItemInnerSpacing = ImVec2(8, 7);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.035f, 0.040f, 0.070f, 0.98f);
        s.Colors[ImGuiCol_ChildBg] = ImVec4(0.055f, 0.065f, 0.105f, 0.96f);
    }
    else if (design == 1) {
        s.WindowRounding = 7.0f;
        s.ChildRounding = 5.0f;
        s.FrameRounding = 4.0f;
        s.PopupRounding = 5.0f;
        s.GrabRounding = 4.0f;
        s.ScrollbarRounding = 4.0f;

        s.WindowPadding = ImVec2(16, 15);
        s.FramePadding = ImVec2(11, 8);
        s.ItemSpacing = ImVec2(10, 10);
        s.ItemInnerSpacing = ImVec2(7, 6);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.025f, 0.030f, 0.040f, 0.99f);
        s.Colors[ImGuiCol_ChildBg] = ImVec4(0.050f, 0.060f, 0.075f, 0.98f);
    }
    else {
        s.WindowRounding = 25.0f;
        s.ChildRounding = 19.0f;
        s.FrameRounding = 14.0f;
        s.PopupRounding = 17.0f;
        s.GrabRounding = 12.0f;
        s.ScrollbarRounding = 12.0f;

        s.WindowPadding = ImVec2(20, 19);
        s.FramePadding = ImVec2(13, 10);
        s.ItemSpacing = ImVec2(12, 14);
        s.ItemInnerSpacing = ImVec2(9, 8);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.060f, 0.035f, 0.105f, 0.98f);
        s.Colors[ImGuiCol_ChildBg] = ImVec4(0.095f, 0.055f, 0.145f, 0.96f);
    }

    s.Colors[ImGuiCol_Border] = accent;
    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = accent;
    s.Colors[ImGuiCol_SliderGrabActive] = Lighten(accent, 0.18f);
    s.Colors[ImGuiCol_Button] = Darken(accent, 0.48f);
    s.Colors[ImGuiCol_ButtonHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_ButtonActive] = accent;
    s.Colors[ImGuiCol_Header] = Darken(accent, 0.45f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_HeaderActive] = accent;
}

// =====================================================
// COLOR SQUARE + SPECTRUM PICKER
// =====================================================

static void ColorSquare(const char *id, ImVec4 *color) {
    if (!color) return;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip,
        ImVec2(42.0f, 35.0f)
    )) {
        ImGui::OpenPopup("COLOR_PICKER");
    }

    if (ImGui::BeginPopup("COLOR_PICKER")) {
        ImGui::TextColored(menuAccent, "%s", id);
        ImGui::Separator();

        ImGui::ColorPicker4(
            "##spectrum",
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
// ANIMATIONS
// =====================================================

static void DrawWave(
    ImDrawList *draw,
    ImVec2 origin,
    float width,
    float height,
    float time,
    ImVec4 color
) {
    if (!draw || width <= 0.0f) return;

    const int segments = 100;

    for (int wave = 0; wave < 3; wave++) {
        ImVec2 previous;

        float phase = time * (0.75f + wave * 0.22f);
        float amplitude = height * (0.17f + wave * 0.045f);
        float baseline = origin.y + height * (0.38f + wave * 0.22f);

        ImVec4 waveColor = color;
        waveColor.w = 0.35f - wave * 0.07f;

        for (int i = 0; i <= segments; i++) {
            float x = width * ((float)i / (float)segments);

            float y =
                sinf((x / width) * 8.0f + phase + wave) * amplitude +
                sinf((x / width) * 4.0f - phase * 0.7f) * amplitude * 0.35f;

            ImVec2 current(origin.x + x, baseline + y);

            if (i > 0) {
                draw->AddLine(
                    previous,
                    current,
                    ColorU32(waveColor),
                    wave == 0 ? 2.0f : 1.2f
                );
            }

            previous = current;
        }
    }
}

static void DrawNetwork(
    ImDrawList *draw,
    ImVec2 origin,
    float width,
    float height,
    float time,
    ImVec4 color
) {
    if (!draw || width <= 0.0f || height <= 0.0f) return;

    const int count = 17;
    ImVec2 points[count];

    for (int i = 0; i < count; i++) {
        float seed = (float)i * 1.73f;

        float x = origin.x +
            fmodf(i * 67.0f + sinf(time * 0.45f + seed) * 22.0f,
                  fmaxf(width, 1.0f));

        float y = origin.y +
            fmodf(i * 31.0f + cosf(time * 0.60f + seed) * 19.0f,
                  fmaxf(height, 1.0f));

        points[i] = ImVec2(x, y);
    }

    const float maxDistance = 78.0f;

    for (int i = 0; i < count; i++) {
        for (int j = i + 1; j < count; j++) {
            float dx = points[i].x - points[j].x;
            float dy = points[i].y - points[j].y;
            float distance = sqrtf(dx * dx + dy * dy);

            if (distance < maxDistance) {
                ImVec4 lineColor = color;
                lineColor.w = (1.0f - distance / maxDistance) * 0.38f;

                draw->AddLine(
                    points[i],
                    points[j],
                    ColorU32(lineColor),
                    1.0f
                );
            }
        }
    }

    for (int i = 0; i < count; i++) {
        float pulse = 0.5f + 0.5f * sinf(time * 2.0f + i);

        ImVec4 nodeColor = Lighten(color, pulse * 0.25f);
        nodeColor.w = 0.55f + pulse * 0.35f;

        draw->AddCircleFilled(
            points[i],
            1.8f + pulse * 1.3f,
            ColorU32(nodeColor)
        );
    }
}

static void DrawCore(
    ImDrawList *draw,
    ImVec2 center,
    float time,
    ImVec4 color
) {
    if (!draw) return;

    float pulse = 0.5f + 0.5f * sinf(time * 2.2f);

    for (int i = 0; i < 3; i++) {
        float radius = 13.0f + i * 8.0f + pulse * 3.0f;

        draw->AddCircle(
            center,
            radius,
            ColorU32(color, 0.22f - i * 0.045f),
            64,
            1.3f
        );
    }

    draw->AddCircleFilled(
        center,
        5.0f + pulse * 2.0f,
        ColorU32(Lighten(color, 0.20f), 0.9f)
    );

    draw->AddCircle(
        center,
        25.0f + pulse * 4.0f,
        ColorU32(color, 0.45f),
        64,
        1.0f
    );
}

static void DrawHeaderGraphics(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float time
) {
    if (!draw || width <= 0.0f) return;

    ImVec2 networkOrigin(pos.x + width * 0.48f, pos.y + 2.0f);

    DrawNetwork(
        draw,
        networkOrigin,
        width * 0.48f,
        48.0f,
        time,
        menuAccent
    );

    DrawCore(
        draw,
        ImVec2(pos.x + width - 30.0f, pos.y + 25.0f),
        time,
        menuAccent
    );

    DrawWave(
        draw,
        ImVec2(pos.x + width * 0.05f, pos.y + 5.0f),
        width * 0.55f,
        45.0f,
        time,
        menuAccent
    );
}

// =====================================================
// UI HELPERS
// =====================================================

static void TabButton(const char *label, int index, float width) {
    bool active = selectedTab == index;

    if (active) {
        ImGui::PushStyleColor(ImGuiCol_Button, menuAccent);
        ImGui::PushStyleColor(ImGuiCol_Text, ImVec4(1, 1, 1, 1));
    }

    if (ImGui::Button(label, ImVec2(width, 46.0f))) {
        selectedTab = index;
    }

    if (active) {
        ImGui::PopStyleColor(2);
    }
}

static void SectionTitle(const char *title, const char *subtitle) {
    ImGui::TextColored(menuAccent, "%s", title);

    if (subtitle) {
        ImGui::TextDisabled("%s", subtitle);
    }

    ImGui::Spacing();
}

static void FeatureCard(
    const char *title,
    const char *description,
    bool *enabled,
    ImVec4 *color
) {
    ImGui::PushStyleVar(ImGuiStyleVar_ChildRounding, 13.0f);
    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.075f, 0.085f, 0.13f, 0.96f)
    );

    float cardHeight = color ? 116.0f : 82.0f;

    ImGui::BeginChild(
        title,
        ImVec2(0, cardHeight),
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
    ImGui::PopStyleVar();

    ImGui::Spacing();
}

// =====================================================
// TOUCH INPUT
// =====================================================

@interface NOVAMTKView : MTKView
@end

@implementation NOVAMTKView

- (void)updateTouch:(NSSet<UITouch *> *)touches {
    if (!g_ctx || touches.count == 0) return;

    ImGui::SetCurrentContext(g_ctx);

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    ImGuiIO& io = ImGui::GetIO();

    io.MousePos = ImVec2(
        (float)point.x,
        (float)point.y
    );
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];

    [self updateTouch:touches];

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = true;
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];

    [self updateTouch:touches];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];

    [self updateTouch:touches];

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = false;
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = false;
    }
}

@end

// =====================================================
// MENU CONTROLLER
// =====================================================

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) MTKView *mtk;

@end

@implementation Menu

// =====================================================
// INITIALIZATION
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
        io.FontGlobalScale = 1.12f;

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
// VIEW
// =====================================================

- (void)loadView {
    NOVAMTKView *view = [
        [NOVAMTKView alloc]
        initWithFrame:UIScreen.mainScreen.bounds
        device:self.device
    ];

    view.backgroundColor = UIColor.clearColor;
    view.clearColor = MTLClearColorMake(0, 0, 0, 0);
    view.opaque = NO;

    view.contentScaleFactor = UIScreen.mainScreen.scale;
    view.userInteractionEnabled = YES;
    view.multipleTouchEnabled = NO;

    view.delegate = self;

    // Important: rendering must run while the menu is visible.
    view.paused = YES;
    view.enableSetNeedsDisplay = NO;
    view.preferredFramesPerSecond = 60;

    self.mtk = view;
    self.view = view;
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
// MAIN RENDER
// =====================================================

- (void)drawInMTKView:(MTKView *)view {
    if (!g_imgui || !g_metal || !g_ctx || !self.queue) {
        return;
    }

    if (view.hidden || !isMenuOpen) {
        return;
    }

    ImGui::SetCurrentContext(g_ctx);

    MTLRenderPassDescriptor *rp = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;

    if (!rp || !drawable) {
        return;
    }

    id<MTLCommandBuffer> cb = [self.queue commandBuffer];
    if (!cb) {
        return;
    }

    ImGui_ImplMetal_NewFrame(rp);

    ImGuiIO& io = ImGui::GetIO();

    io.DisplaySize = ImVec2(
        view.bounds.size.width,
        view.bounds.size.height
    );

    io.DeltaTime = 1.0f / 60.0f;

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    // Larger responsive menu for iPhone screens.
    float winW = fminf(560.0f, screenW * 0.94f);
    float winH = fminf(820.0f, screenH * 0.88f);

    winW = fmaxf(280.0f, fminf(winW, screenW - 12.0f));
    winH = fmaxf(420.0f, fminf(winH, screenH - 24.0f));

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

    ImGui::Begin(
        "NOVA",
        nullptr,
        ImGuiWindowFlags_NoResize |
        ImGuiWindowFlags_NoCollapse |
        ImGuiWindowFlags_NoTitleBar |
        ImGuiWindowFlags_NoSavedSettings
    );

    // -------------------------------------------------
    // BACKGROUND GRAPHICS
    // -------------------------------------------------

    ImDrawList *windowDraw = ImGui::GetWindowDrawList();
    ImVec2 windowPos = ImGui::GetWindowPos();
    ImVec2 windowSize = ImGui::GetWindowSize();

    DrawHeaderGraphics(
        windowDraw,
        ImVec2(windowPos.x + 15.0f, windowPos.y + 5.0f),
        windowSize.x - 30.0f,
        time
    );

    // -------------------------------------------------
    // HEADER
    // -------------------------------------------------

    ImGui::TextColored(menuAccent, "NOVA");
    ImGui::SameLine();
    ImGui::TextDisabled("/ NEURAL INTERFACE");

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 40.0f
    );

    bool closePressed = ImGui::Button("X", ImVec2(34, 32));

    ImGui::Separator();
    ImGui::Spacing();

    // -------------------------------------------------
    // NAVIGATION
    // -------------------------------------------------

    float tabSpacing = ImGui::GetStyle().ItemSpacing.x;
    float tabWidth = (ImGui::GetContentRegionAvail().x - tabSpacing * 2.0f) / 3.0f;

    TabButton("VISUALS", 0, tabWidth);

    ImGui::SameLine();

    TabButton("AIM", 1, tabWidth);

    ImGui::SameLine();

    TabButton("SETTINGS", 2, tabWidth);

    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    // -------------------------------------------------
    // SCROLLABLE CONTENT
    // -------------------------------------------------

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

        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "LIVE PREVIEW");

        ImVec2 p = ImGui::GetCursorScreenPos();
        float previewW = ImGui::GetContentRegionAvail().x;

        ImDrawList *draw = ImGui::GetWindowDrawList();

        ImVec2 a(p.x, p.y + 5.0f);
        ImVec2 b(p.x + previewW, p.y + 145.0f);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(12, 16, 29, 255),
            12.0f
        );

        // ESP is displayed only when its switch is enabled.
        if (show_wh) {
            draw->AddRect(
                ImVec2(a.x + 12, a.y + 20),
                ImVec2(a.x + 105, a.y + 78),
                ColorU32(wallhackColor),
                7.0f,
                0,
                2.0f
            );

            draw->AddText(
                ImVec2(a.x + 18, a.y + 85),
                ColorU32(wallhackColor),
                "ESP ACTIVE"
            );
        }
        else {
            draw->AddText(
                ImVec2(a.x + 18, a.y + 35),
                IM_COL32(105, 115, 140, 255),
                "ESP DISABLED"
            );
        }

        // Skeleton is displayed only when its switch is enabled.
        if (show_skeleton) {
            ImVec2 center(a.x + previewW * 0.68f, a.y + 75.0f);

            draw->AddCircle(
                ImVec2(center.x, center.y - 39),
                9.0f,
                ColorU32(skeletonColor),
                24,
                2.0f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 30),
                ImVec2(center.x, center.y + 18),
                ColorU32(skeletonColor),
                2.0f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 12),
                ImVec2(center.x - 22, center.y + 4),
                ColorU32(skeletonColor),
                2.0f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 12),
                ImVec2(center.x + 22, center.y + 4),
                ColorU32(skeletonColor),
                2.0f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 18),
                ImVec2(center.x - 17, center.y + 55),
                ColorU32(skeletonColor),
                2.0f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 18),
                ImVec2(center.x + 17, center.y + 55),
                ColorU32(skeletonColor),
                2.0f
            );
        }

        ImGui::Dummy(ImVec2(previewW, 155.0f));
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
            ImVec4(0.075f, 0.085f, 0.13f, 0.96f)
        );

        float aimCardHeight = show_silent ? 285.0f : 125.0f;

        ImGui::BeginChild(
            "AIM_CARD",
            ImVec2(0, aimCardHeight),
            true
        );

        ImGui::Checkbox("Silent Aim", &show_silent);

        ImGui::TextDisabled("Toggle the feature state");

        if (show_silent) {
            ImGui::Spacing();
            ImGui::Separator();
            ImGui::Spacing();

            ImGui::TextColored(menuAccent, "FOV CONFIGURATION");

            ImGui::Spacing();

            ImGui::Checkbox("Show FOV", &show_fov);

            ImGui::Spacing();

            ImGui::Text("FOV Radius");

            ImGui::SameLine(
                ImGui::GetContentRegionAvail().x - 45.0f
            );

            ImGui::TextColored(
                menuAccent,
                "%.0f",
                fov_radius
            );

            ImGui::SetNextItemWidth(-1.0f);

            ImGui::SliderFloat(
                "##FOV_RADIUS",
                &fov_radius,
                5.0f,
                50.0f,
                "%.0f px"
            );

            ImGui::Spacing();

            ImGui::Text("FOV COLOR");
            ImGui::SameLine();

            ColorSquare("FOV spectrum", &fovColor);
        }
        else {
            ImGui::Spacing();

            ImGui::TextDisabled(
                "Enable Silent Aim to display FOV settings."
            );
        }

        ImGui::EndChild();

        ImGui::PopStyleColor();

        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "FOV PREVIEW");

        ImVec2 previewPos = ImGui::GetCursorScreenPos();
        float previewWidth = ImGui::GetContentRegionAvail().x;

        ImDrawList *previewDraw = ImGui::GetWindowDrawList();

        ImVec2 previewCenter(
            previewPos.x + previewWidth * 0.5f,
            previewPos.y + 75.0f
        );

        previewDraw->AddRectFilled(
            ImVec2(previewPos.x, previewPos.y),
            ImVec2(previewPos.x + previewWidth, previewPos.y + 150.0f),
            IM_COL32(10, 14, 25, 255),
            10.0f
        );

        if (show_silent && show_fov) {
            previewDraw->AddCircle(
                previewCenter,
                fov_radius,
                ColorU32(fovColor, 0.95f),
                64,
                2.0f
            );

            previewDraw->AddCircleFilled(
                previewCenter,
                2.5f,
                ColorU32(menuAccent)
            );
        }
        else {
            previewDraw->AddText(
                ImVec2(previewPos.x + 15.0f, previewPos.y + 65.0f),
                IM_COL32(115, 125, 150, 255),
                "FOV PREVIEW DISABLED"
            );
        }

        ImGui::Dummy(ImVec2(previewWidth, 160.0f));
    }

    // =================================================
    // SETTINGS
    // =================================================

    else if (selectedTab == 2) {
        SectionTitle(
            "PERSONALIZATION",
            "Build your own NOVA atmosphere"
        );

        ImGui::TextColored(menuAccent, "INTERFACE DESIGN");

        ImGui::Spacing();

        const char *designNames[] = {
            "NOVA",
            "CARBON",
            "NEBULA"
        };

        const char *designDescriptions[] = {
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
                designNames[i],
                ImVec2(ImGui::GetContentRegionAvail().x, 46.0f)
            )) {
                selectedDesign = i;
                ApplyDesign(selectedDesign);
            }

            if (active) {
                ImGui::PopStyleColor();
            }

            ImGui::TextDisabled("%s", designDescriptions[i]);

            ImGui::Spacing();
        }

        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "ACCENT COLOR");

        ImGui::TextDisabled(
            "Change the interface highlight color"
        );

        ImGui::Spacing();

        ColorSquare("Accent spectrum", &menuAccent);

        // Apply accent updates immediately.
        ApplyDesign(selectedDesign);

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "ANIMATION ENGINE");

        ImGui::TextDisabled("WAVE");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.20f),
            "ACTIVE"
        );

        ImGui::TextDisabled("NETWORK");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.20f),
            "ACTIVE"
        );

        ImGui::Spacing();

        ImGui::TextDisabled("NOVA UI / METAL EDITION");
    }

    ImGui::EndChild();

    ImGui::End();

    // =================================================
    // FOV DISPLAY
    // =================================================

    if (show_silent && show_fov) {
        ImDrawList *bg = ImGui::GetBackgroundDrawList();

        ImVec2 center(
            screenW * 0.5f,
            screenH * 0.5f
        );

        float pulse = 0.5f + 0.5f * sinf(time * 2.0f);

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(fovColor, 0.75f + pulse * 0.20f),
            96,
            2.0f
        );

        bg->AddCircle(
            center,
            fov_radius + 3.0f + pulse * 2.0f,
            ColorU32(fovColor, 0.16f),
            96,
            1.0f
        );

        bg->AddCircleFilled(
            center,
            2.0f,
            ColorU32(fovColor)
        );
    }

    // =================================================
    // METAL RENDER
    // =================================================

    ImGui::Render();

    id<MTLRenderCommandEncoder> encoder =
        [cb renderCommandEncoderWithDescriptor:rp];

    if (!encoder) {
        [cb commit];
        return;
    }

    ImGui_ImplMetal_RenderDrawData(
        ImGui::GetDrawData(),
        cb,
        encoder
    );

    [encoder endEncoding];

    [cb presentDrawable:drawable];
    [cb commit];

    // Close after finishing the current frame.
    if (closePressed) {
        isMenuOpen = false;
        view.hidden = YES;
        view.paused = YES;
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
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *windowScene = (UIWindowScene *)scene;

                    for (UIWindow *candidate in windowScene.windows) {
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
            sharedMenu.mtk.paused = !isMenuOpen;

            if (isMenuOpen) {
                sharedMenu.mtk.frame = window.bounds;

                [window bringSubviewToFront:sharedMenu.view];

                // Reset stale touch state before showing.
                if (g_ctx) {
                    ImGui::SetCurrentContext(g_ctx);
                    ImGui::GetIO().MouseDown[0] = false;
                }
            }
        }
    );
}

@end

// =====================================================
// EXTERNAL ENTRY POINT
// =====================================================

void setupMenu(void) {
    [Menu showMenu:nil];
}
