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

enum {
    kDesignNova = 0,
    kDesignCarbon = 1,
    kDesignNebula = 2
};

static int selectedDesign = kDesignNova;
static bool designPickerOpen = false;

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
// Каждый дизайн — не только палитра: отдельные rounding/padding
// (компактнее, чем раньше) + свой мотив в DrawHeaderGraphics ниже.

static void ApplyDesign(int design) {
    ImGuiStyle& s = ImGui::GetStyle();
    ImVec4 accent = menuAccent;

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.Colors[ImGuiCol_Text] = ImVec4(0.94f, 0.95f, 1.0f, 1.0f);
    s.Colors[ImGuiCol_TextDisabled] = ImVec4(0.48f, 0.50f, 0.60f, 1.0f);

    s.Colors[ImGuiCol_FrameBg] = ImVec4(0.09f, 0.10f, 0.15f, 1.0f);
    s.Colors[ImGuiCol_FrameBgHovered] = ImVec4(0.14f, 0.15f, 0.23f, 1.0f);
    s.Colors[ImGuiCol_FrameBgActive] = ImVec4(0.18f, 0.19f, 0.29f, 1.0f);

    if (design == kDesignNova) {
        s.WindowRounding = 18.0f;
        s.ChildRounding = 13.0f;
        s.FrameRounding = 9.0f;
        s.PopupRounding = 12.0f;
        s.GrabRounding = 9.0f;
        s.ScrollbarRounding = 9.0f;

        s.WindowPadding = ImVec2(15, 14);
        s.FramePadding = ImVec2(10, 7);
        s.ItemSpacing = ImVec2(9, 10);
        s.ItemInnerSpacing = ImVec2(7, 6);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.035f, 0.040f, 0.070f, 0.98f);
        s.Colors[ImGuiCol_ChildBg]  = ImVec4(0.055f, 0.065f, 0.105f, 0.96f);
    }
    else if (design == kDesignCarbon) {
        s.WindowRounding = 6.0f;
        s.ChildRounding = 4.0f;
        s.FrameRounding = 3.0f;
        s.PopupRounding = 4.0f;
        s.GrabRounding = 3.0f;
        s.ScrollbarRounding = 3.0f;

        s.WindowPadding = ImVec2(14, 13);
        s.FramePadding = ImVec2(9, 6);
        s.ItemSpacing = ImVec2(8, 9);
        s.ItemInnerSpacing = ImVec2(6, 5);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.020f, 0.022f, 0.026f, 0.99f);
        s.Colors[ImGuiCol_ChildBg]  = ImVec4(0.040f, 0.044f, 0.050f, 0.98f);
    }
    else {
        s.WindowRounding = 22.0f;
        s.ChildRounding = 16.0f;
        s.FrameRounding = 12.0f;
        s.PopupRounding = 15.0f;
        s.GrabRounding = 10.0f;
        s.ScrollbarRounding = 10.0f;

        s.WindowPadding = ImVec2(16, 15);
        s.FramePadding = ImVec2(11, 8);
        s.ItemSpacing = ImVec2(10, 11);
        s.ItemInnerSpacing = ImVec2(8, 7);

        s.Colors[ImGuiCol_WindowBg] = ImVec4(0.050f, 0.030f, 0.090f, 0.98f);
        s.Colors[ImGuiCol_ChildBg]  = ImVec4(0.080f, 0.048f, 0.125f, 0.96f);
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

static bool ColorSquare(const char *id, ImVec4 *color) {
    if (!color) return false;

    bool changed = false;
    ImVec4 before = *color;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip,
        ImVec2(34.0f, 28.0f)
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

    changed =
        before.x != color->x ||
        before.y != color->y ||
        before.z != color->z ||
        before.w != color->w;

    return changed;
}

// =====================================================
// HEADER MOTIFS — по одному на дизайн
// =====================================================

// ---- NOVA: волна + сеть + пульсирующее ядро ----

static void DrawWave(
    ImDrawList *draw,
    ImVec2 origin,
    float width,
    float height,
    float time,
    ImVec4 color
) {
    if (!draw || width <= 0.0f) return;

    const int segments = 90;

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
                    wave == 0 ? 1.8f : 1.1f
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

    const int count = 14;
    ImVec2 points[count];

    for (int i = 0; i < count; i++) {
        float seed = (float)i * 1.73f;

        float x = origin.x +
            fmodf(i * 59.0f + sinf(time * 0.45f + seed) * 20.0f,
                  fmaxf(width, 1.0f));

        float y = origin.y +
            fmodf(i * 27.0f + cosf(time * 0.60f + seed) * 17.0f,
                  fmaxf(height, 1.0f));

        points[i] = ImVec2(x, y);
    }

    const float maxDistance = 68.0f;

    for (int i = 0; i < count; i++) {
        for (int j = i + 1; j < count; j++) {
            float dx = points[i].x - points[j].x;
            float dy = points[i].y - points[j].y;
            float distance = sqrtf(dx * dx + dy * dy);

            if (distance < maxDistance) {
                ImVec4 lineColor = color;
                lineColor.w = (1.0f - distance / maxDistance) * 0.35f;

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
            1.6f + pulse * 1.1f,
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
        float radius = 11.0f + i * 7.0f + pulse * 2.5f;

        draw->AddCircle(
            center,
            radius,
            ColorU32(color, 0.22f - i * 0.045f),
            48,
            1.2f
        );
    }

    draw->AddCircleFilled(
        center,
        4.2f + pulse * 1.6f,
        ColorU32(Lighten(color, 0.20f), 0.9f)
    );
}

static void DrawNovaHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    ImVec2 networkOrigin(pos.x + width * 0.48f, pos.y + 2.0f);

    DrawNetwork(draw, networkOrigin, width * 0.48f, height, time, menuAccent);
    DrawCore(draw, ImVec2(pos.x + width - 26.0f, pos.y + height * 0.5f), time, menuAccent);
    DrawWave(draw, ImVec2(pos.x + width * 0.04f, pos.y), width * 0.52f, height, time, menuAccent);
}

// ---- CARBON: сканлайны + бегущая полоса + засечки ----

static void DrawCarbonHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    const int lines = 5;

    for (int i = 0; i < lines; i++) {
        float y = pos.y + height * ((float)i / (float)(lines - 1));

        ImVec4 lineColor = menuAccent;
        lineColor.w = 0.10f;

        draw->AddLine(
            ImVec2(pos.x, y),
            ImVec2(pos.x + width, y),
            ColorU32(lineColor),
            1.0f
        );
    }

    // Бегущая акцент-полоса слева направо и обратно.
    float t = fmodf(time * 0.35f, 2.0f);
    float sweep = t < 1.0f ? t : 2.0f - t;
    float sweepX = pos.x + width * sweep;

    draw->AddRectFilled(
        ImVec2(sweepX - 1.5f, pos.y),
        ImVec2(sweepX + 1.5f, pos.y + height),
        ColorU32(menuAccent, 0.55f)
    );

    draw->AddRectFilled(
        ImVec2(sweepX - 10.0f, pos.y),
        ImVec2(sweepX + 10.0f, pos.y + height),
        ColorU32(menuAccent, 0.07f)
    );

    // Тики-засечки по нижнему краю (индустриальный акцент).
    const int ticks = 14;

    for (int i = 0; i < ticks; i++) {
        float x = pos.x + width * ((float)i / (float)(ticks - 1));
        bool bright = (i % 3) == 0;

        ImVec4 tickColor = menuAccent;
        tickColor.w = bright ? 0.5f : 0.18f;

        draw->AddLine(
            ImVec2(x, pos.y + height - (bright ? 8.0f : 4.0f)),
            ImVec2(x, pos.y + height),
            ColorU32(tickColor),
            1.3f
        );
    }
}

// ---- NEBULA: мягкие облака + звёзды ----

static void DrawNebulaHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    const int clouds = 4;

    for (int i = 0; i < clouds; i++) {
        float seed = (float)i * 2.1f;

        float cx = pos.x + width * (0.5f + 0.42f * sinf(time * 0.18f + seed));
        float cy = pos.y + height * (0.5f + 0.32f * cosf(time * 0.14f + seed * 1.3f));

        ImVec4 cloudColor = (i % 2 == 0) ? menuAccent : Lighten(menuAccent, 0.15f);

        for (int ring = 3; ring >= 1; ring--) {
            draw->AddCircleFilled(
                ImVec2(cx, cy),
                10.0f + ring * 9.0f,
                ColorU32(cloudColor, 0.05f / ring),
                32
            );
        }
    }

    // Мерцающие звёзды-точки, позиции фиксированы по сиду.
    const int stars = 18;

    for (int i = 0; i < stars; i++) {
        float seed = (float)i * 7.13f;

        float sx = pos.x + fmodf(seed * 41.0f, fmaxf(width, 1.0f));
        float sy = pos.y + fmodf(seed * 23.0f, fmaxf(height, 1.0f));

        float twinkle = 0.4f + 0.6f * (0.5f + 0.5f * sinf(time * 1.6f + seed));

        draw->AddCircleFilled(
            ImVec2(sx, sy),
            0.9f + twinkle * 0.6f,
            ColorU32(ImVec4(1, 1, 1, 1), twinkle * 0.6f)
        );
    }
}

static void DrawHeaderGraphics(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    switch (selectedDesign) {
        case kDesignCarbon:
            DrawCarbonHeader(draw, pos, width, height, time);
            break;
        case kDesignNebula:
            DrawNebulaHeader(draw, pos, width, height, time);
            break;
        default:
            DrawNovaHeader(draw, pos, width, height, time);
            break;
    }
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

    if (ImGui::Button(label, ImVec2(width, 38.0f))) {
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
    ImGui::PushStyleVar(ImGuiStyleVar_ChildRounding, 11.0f);
    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.075f, 0.085f, 0.13f, 0.96f)
    );

    float cardHeight = color ? 100.0f : 70.0f;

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
        io.FontGlobalScale = 1.0f;

        ApplyDesign(kDesignNova);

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

    // Без этого контент рендерится в пиксельном масштабе дроублла
    // (который на retina в 2-3 раза больше bounds) — визуально
    // всё сжимается в угол экрана.
    io.DisplayFramebufferScale = ImVec2(
        (float)view.contentScaleFactor,
        (float)view.contentScaleFactor
    );

    io.DeltaTime = 1.0f / 60.0f;

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    // Компактнее, чем раньше — меньше максимум, туже привязка к экрану.
    float winW = fminf(460.0f, screenW * 0.90f);
    float winH = fminf(640.0f, screenH * 0.82f);

    winW = fmaxf(260.0f, fminf(winW, screenW - 16.0f));
    winH = fmaxf(380.0f, fminf(winH, screenH - 28.0f));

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
        ImVec2(windowPos.x + 13.0f, windowPos.y + 4.0f),
        windowSize.x - 26.0f,
        36.0f,
        time
    );

    // -------------------------------------------------
    // HEADER
    // -------------------------------------------------

    ImGui::TextColored(menuAccent, "NOVA");
    ImGui::SameLine();
    ImGui::TextDisabled("/ NEURAL INTERFACE");

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 36.0f
    );

    bool closePressed = ImGui::Button("X", ImVec2(30, 28));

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

        ImVec2 a(p.x, p.y + 4.0f);
        ImVec2 b(p.x + previewW, p.y + 118.0f);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(12, 16, 29, 255),
            10.0f
        );

        if (show_wh) {
            draw->AddRect(
                ImVec2(a.x + 10, a.y + 16),
                ImVec2(a.x + 90, a.y + 64),
                ColorU32(wallhackColor),
                6.0f,
                0,
                2.0f
            );

            draw->AddText(
                ImVec2(a.x + 15, a.y + 70),
                ColorU32(wallhackColor),
                "ESP ACTIVE"
            );
        }
        else {
            draw->AddText(
                ImVec2(a.x + 15, a.y + 30),
                IM_COL32(105, 115, 140, 255),
                "ESP DISABLED"
            );
        }

        if (show_skeleton) {
            ImVec2 center(a.x + previewW * 0.68f, a.y + 60.0f);

            draw->AddCircle(
                ImVec2(center.x, center.y - 32),
                7.5f,
                ColorU32(skeletonColor),
                24,
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 24),
                ImVec2(center.x, center.y + 14),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 10),
                ImVec2(center.x - 18, center.y + 2),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y - 10),
                ImVec2(center.x + 18, center.y + 2),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 14),
                ImVec2(center.x - 14, center.y + 44),
                ColorU32(skeletonColor),
                1.8f
            );

            draw->AddLine(
                ImVec2(center.x, center.y + 14),
                ImVec2(center.x + 14, center.y + 44),
                ColorU32(skeletonColor),
                1.8f
            );
        }

        ImGui::Dummy(ImVec2(previewW, 126.0f));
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

        float aimCardHeight = show_silent ? 232.0f : 100.0f;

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
                ImGui::GetContentRegionAvail().x - 40.0f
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
            previewPos.y + 62.0f
        );

        previewDraw->AddRectFilled(
            ImVec2(previewPos.x, previewPos.y),
            ImVec2(previewPos.x + previewWidth, previewPos.y + 124.0f),
            IM_COL32(10, 14, 25, 255),
            9.0f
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
                2.2f,
                ColorU32(menuAccent)
            );
        }
        else {
            previewDraw->AddText(
                ImVec2(previewPos.x + 13.0f, previewPos.y + 54.0f),
                IM_COL32(115, 125, 150, 255),
                "FOV PREVIEW DISABLED"
            );
        }

        ImGui::Dummy(ImVec2(previewWidth, 132.0f));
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

        ImGui::TextDisabled(
            "Current: %s",
            selectedDesign == kDesignNova ? "NOVA" :
            selectedDesign == kDesignCarbon ? "CARBON" : "NEBULA"
        );

        ImGui::Spacing();

        // Кнопка-раскрыватель — сами 3 дизайна появляются только
        // после нажатия, как просили.
        if (ImGui::Button(
            designPickerOpen ? "HIDE OPTIONS" : "CHANGE DESIGN",
            ImVec2(-1.0f, 36.0f)
        )) {
            designPickerOpen = !designPickerOpen;
        }

        if (designPickerOpen) {
            ImGui::Spacing();

            const char *designNames[] = { "NOVA", "CARBON", "NEBULA" };

            const char *designDescriptions[] = {
                "Neon neural interface — network graph, pulse core, dual wave",
                "Industrial carbon panel — scanlines, sweep bar, rivet ticks",
                "Atmospheric violet nebula — drifting clouds, twinkling stars"
            };

            for (int i = 0; i < 3; i++) {
                bool active = selectedDesign == i;

                if (active) {
                    ImGui::PushStyleColor(ImGuiCol_Button, menuAccent);
                }

                if (ImGui::Button(
                    designNames[i],
                    ImVec2(ImGui::GetContentRegionAvail().x, 40.0f)
                )) {
                    selectedDesign = i;
                    ApplyDesign(selectedDesign);
                    designPickerOpen = false;
                }

                if (active) {
                    ImGui::PopStyleColor();
                }

                ImGui::TextDisabled("%s", designDescriptions[i]);

                ImGui::Spacing();
            }
        }

        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "ACCENT COLOR");

        ImGui::TextDisabled(
            "Change the interface highlight color"
        );

        ImGui::Spacing();

        // ApplyDesign пересчитывается только если акцент реально
        // поменяли в пикере, а не каждый кадр вхолостую.
        if (ColorSquare("Accent spectrum", &menuAccent)) {
            ApplyDesign(selectedDesign);
        }

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(menuAccent, "ANIMATION ENGINE");

        ImGui::TextDisabled("MOTIF");

        ImGui::SameLine();

        ImGui::TextColored(
            Lighten(menuAccent, 0.20f),
            "%s",
            selectedDesign == kDesignNova ? "NETWORK + WAVE" :
            selectedDesign == kDesignCarbon ? "SCANLINE SWEEP" : "NEBULA CLOUDS"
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
