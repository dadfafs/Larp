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
#include <atomic>

// =====================================================
// NOVA / PEARL STATE
// =====================================================

static bool show_wh = false;
static bool show_skeleton = false;
static bool show_aimbot = false;
static bool show_silent = false;
static bool show_fov = true;

static float aim_radius = 35.0f;
static float fov_radius = 25.0f;

static ImVec4 wallhackColor = ImVec4(0.20f, 0.85f, 1.00f, 1.00f);
static ImVec4 skeletonColor = ImVec4(0.70f, 0.35f, 1.00f, 1.00f);
static ImVec4 fovColor = ImVec4(0.35f, 0.75f, 1.00f, 1.00f);

static bool isMenuOpen = false;
static int selectedTab = 0;

// 0 = Purple, 1 = Red, 2 = Blue
enum {
    kThemePurple = 0,
    kThemeRed = 1,
    kThemeBlue = 2
};

static int selectedTheme = kThemePurple;

static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.00f, 1.00f);

static bool diagnosticsExecuted = false;
static bool diagnosticsExpanded = true;

static Menu *sharedMenu = nil;

static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

static CGPoint g_previousTouchPoint = CGPointZero;
static bool g_touchTracking = false;

static std::atomic<float> g_pendingWheel(0.0f);

// =====================================================
// COLORS
// =====================================================

static ImVec4 Darken(ImVec4 c, float amount) {
    return ImVec4(
        c.x * amount,
        c.y * amount,
        c.z * amount,
        c.w
    );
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

static ImVec4 ThemeAccent(int theme) {
    switch (theme) {
        case kThemeRed:
            return ImVec4(1.00f, 0.22f, 0.36f, 1.00f);

        case kThemeBlue:
            return ImVec4(0.12f, 0.72f, 1.00f, 1.00f);

        default:
            return ImVec4(0.66f, 0.34f, 1.00f, 1.00f);
    }
}

// =====================================================
// THEME
// =====================================================

static void ApplyAccent(ImVec4 accent) {
    menuAccent = accent;

    ImGuiStyle& s = ImGui::GetStyle();

    s.Colors[ImGuiCol_Border] =
        ImVec4(accent.x, accent.y, accent.z, 0.42f);

    s.Colors[ImGuiCol_CheckMark] = accent;

    s.Colors[ImGuiCol_SliderGrab] =
        Darken(accent, 0.85f);

    s.Colors[ImGuiCol_SliderGrabActive] =
        Lighten(accent, 0.22f);

    s.Colors[ImGuiCol_Button] =
        ImVec4(
            accent.x * 0.25f,
            accent.y * 0.25f,
            accent.z * 0.25f,
            0.95f
        );

    s.Colors[ImGuiCol_ButtonHovered] =
        ImVec4(
            accent.x * 0.42f,
            accent.y * 0.42f,
            accent.z * 0.42f,
            1.0f
        );

    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] =
        Darken(accent, 0.30f);

    s.Colors[ImGuiCol_HeaderHovered] =
        Darken(accent, 0.48f);

    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_Separator] =
        ImVec4(accent.x, accent.y, accent.z, 0.28f);

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.055f, 0.065f, 0.105f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.085f, 0.095f, 0.15f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.11f, 0.12f, 0.19f, 1.0f);
}

static void ApplyTheme(int theme) {
    if (theme < kThemePurple || theme > kThemeBlue) {
        theme = kThemePurple;
    }

    selectedTheme = theme;

    ImGuiStyle& s = ImGui::GetStyle();

    s.WindowRounding = 19.0f;
    s.ChildRounding = 13.0f;
    s.FrameRounding = 8.0f;
    s.PopupRounding = 12.0f;
    s.GrabRounding = 8.0f;
    s.ScrollbarRounding = 8.0f;

    s.WindowBorderSize = 1.0f;
    s.ChildBorderSize = 1.0f;
    s.FrameBorderSize = 0.0f;

    s.WindowPadding = ImVec2(15.0f, 14.0f);
    s.FramePadding = ImVec2(10.0f, 8.0f);
    s.ItemSpacing = ImVec2(9.0f, 9.0f);
    s.ItemInnerSpacing = ImVec2(7.0f, 6.0f);

    s.ScrollbarSize = 4.0f;
    s.GrabMinSize = 14.0f;

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.94f, 0.95f, 1.00f, 1.00f);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.48f, 0.51f, 0.62f, 1.00f);

    s.Colors[ImGuiCol_WindowBg] =
        ImVec4(0.018f, 0.020f, 0.040f, 0.985f);

    s.Colors[ImGuiCol_ChildBg] =
        ImVec4(0.035f, 0.038f, 0.070f, 0.94f);

    s.Colors[ImGuiCol_PopupBg] =
        ImVec4(0.035f, 0.038f, 0.070f, 0.99f);

    s.Colors[ImGuiCol_Border] =
        ImVec4(0.35f, 0.30f, 0.50f, 0.35f);

    ApplyAccent(ThemeAccent(theme));
}

// =====================================================
// PEARL GRAPHICS
// =====================================================

static void DrawPearlPanel(
    ImDrawList *draw,
    ImVec2 a,
    ImVec2 b,
    float rounding,
    ImVec4 accent,
    float opacity = 1.0f
) {
    if (!draw) return;

    // Outer soft glow
    draw->AddRectFilled(
        ImVec2(a.x - 2.0f, a.y - 2.0f),
        ImVec2(b.x + 2.0f, b.y + 2.0f),
        ColorU32(accent, 0.045f * opacity),
        rounding + 3.0f
    );

    // Deep glossy base
    draw->AddRectFilledMultiColor(
        a,
        b,
        IM_COL32(20, 19, 43, 248),
        IM_COL32(12, 18, 42, 248),
        IM_COL32(8, 10, 25, 252),
        IM_COL32(23, 14, 38, 248)
    );

    // Upper pearlescent reflection
    draw->AddRectFilledMultiColor(
        ImVec2(a.x + 1.0f, a.y + 1.0f),
        ImVec2(b.x - 1.0f, a.y + (b.y - a.y) * 0.48f),
        ColorU32(Lighten(accent, 0.16f), 0.16f * opacity),
        ColorU32(ImVec4(0.20f, 0.65f, 0.95f, 1.0f), 0.07f * opacity),
        ColorU32(accent, 0.035f * opacity),
        ColorU32(accent, 0.12f * opacity)
    );

    // Lower dark reflection
    draw->AddRectFilledMultiColor(
        ImVec2(a.x + 1.0f, a.y + (b.y - a.y) * 0.48f),
        ImVec2(b.x - 1.0f, b.y - 1.0f),
        IM_COL32(10, 12, 29, 30),
        IM_COL32(8, 10, 24, 30),
        ColorU32(accent, 0.075f * opacity),
        ColorU32(accent, 0.025f * opacity)
    );

    // Thin glossy highlight
    draw->AddLine(
        ImVec2(a.x + rounding, a.y + 1.5f),
        ImVec2(b.x - rounding, a.y + 1.5f),
        IM_COL32(255, 255, 255, 32),
        1.0f
    );

    // Pearl edge
    draw->AddRect(
        a,
        b,
        ColorU32(accent, 0.38f * opacity),
        rounding,
        0,
        1.0f
    );

    // Inner highlight
    draw->AddRect(
        ImVec2(a.x + 1.0f, a.y + 1.0f),
        ImVec2(b.x - 1.0f, b.y - 1.0f),
        IM_COL32(255, 255, 255, 13),
        rounding - 1.0f,
        0,
        1.0f
    );
}

static void DrawPearlHeader(
    ImDrawList *draw,
    ImVec2 pos,
    float width,
    float height,
    float time
) {
    if (!draw || width <= 0.0f) return;

    ImVec2 a(pos.x, pos.y);
    ImVec2 b(pos.x + width, pos.y + height);

    DrawPearlPanel(
        draw,
        a,
        b,
        12.0f,
        menuAccent,
        1.0f
    );

    // Slow moving glossy reflection
    float sweep =
        0.5f + 0.5f * sinf(time * 0.55f);

    float sx = pos.x + width * sweep;

    draw->AddLine(
        ImVec2(sx - 30.0f, pos.y + 5.0f),
        ImVec2(sx + 18.0f, pos.y + height - 5.0f),
        ColorU32(Lighten(menuAccent, 0.30f), 0.28f),
        2.0f
    );

    draw->AddLine(
        ImVec2(sx - 38.0f, pos.y + 7.0f),
        ImVec2(sx + 10.0f, pos.y + height - 7.0f),
        IM_COL32(255, 255, 255, 24),
        1.0f
    );

    // Small pearl highlight on the right
    ImVec2 center(
        pos.x + width - 22.0f,
        pos.y + height * 0.5f
    );

    float pulse =
        0.65f + 0.35f * sinf(time * 1.8f);

    draw->AddCircleFilled(
        center,
        5.0f,
        ColorU32(menuAccent, 0.20f * pulse),
        32
    );

    draw->AddCircle(
        center,
        5.0f,
        ColorU32(Lighten(menuAccent, 0.35f), 0.85f),
        32,
        1.2f
    );

    draw->AddCircleFilled(
        ImVec2(center.x - 1.0f, center.y - 1.0f),
        1.5f,
        IM_COL32(255, 255, 255, 220)
    );
}

// =====================================================
// COLOR PICKER
// =====================================================

static bool ColorSquare(const char *id, ImVec4 *color) {
    if (!color) return false;

    ImVec4 before = *color;

    ImGui::PushID(id);

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip |
        ImGuiColorEditFlags_NoDragDrop,
        ImVec2(31.0f, 29.0f)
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

    return
        before.x != color->x ||
        before.y != color->y ||
        before.z != color->z ||
        before.w != color->w;
}

// =====================================================
// UI HELPERS
// =====================================================

static void TabButton(
    const char *label,
    int index,
    float width
) {
    bool active = selectedTab == index;

    ImGui::PushStyleVar(
        ImGuiStyleVar_FrameRounding,
        9.0f
    );

    if (active) {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            Darken(menuAccent, 0.55f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonHovered,
            Darken(menuAccent, 0.42f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonActive,
            menuAccent
        );
    }
    else {
        ImGui::PushStyleColor(
            ImGuiCol_Button,
            ImVec4(0.055f, 0.065f, 0.105f, 0.95f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonHovered,
            ImVec4(0.10f, 0.11f, 0.17f, 1.0f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonActive,
            Darken(menuAccent, 0.55f)
        );
    }

    ImGui::PushStyleColor(
        ImGuiCol_Text,
        ImVec4(0.96f, 0.97f, 1.0f, 1.0f)
    );

    if (ImGui::Button(label, ImVec2(width, 37.0f))) {
        selectedTab = index;
    }

    ImGui::PopStyleColor(3);
    ImGui::PopStyleVar();
}

static void SectionTitle(
    const char *title,
    const char *subtitle
) {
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
    if (!enabled) return;

    float cardHeight = color ? 78.0f : 65.0f;

    ImGui::PushStyleVar(
        ImGuiStyleVar_ChildRounding,
        12.0f
    );

    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.0f, 0.0f, 0.0f, 0.0f)
    );

    ImGui::BeginChild(
        title,
        ImVec2(0, cardHeight),
        false
    );

    ImVec2 p = ImGui::GetWindowPos();
    ImVec2 sz = ImGui::GetWindowSize();

    DrawPearlPanel(
        ImGui::GetWindowDrawList(),
        p,
        ImVec2(p.x + sz.x, p.y + sz.y),
        11.0f,
        menuAccent,
        0.9f
    );

    ImGui::SetCursorPos(ImVec2(12.0f, 9.0f));

    ImGui::Checkbox(title, enabled);

    if (color) {
        ImGui::SameLine();

        ImGui::SetCursorPosX(
            ImGui::GetWindowWidth() - 45.0f
        );

        ImGui::SetCursorPosY(8.0f);

        ColorSquare(title, color);
    }

    ImGui::SetCursorPosX(13.0f);
    ImGui::SetCursorPosY(45.0f);

    ImGui::TextDisabled("%s", description);

    ImGui::EndChild();

    ImGui::PopStyleColor();
    ImGui::PopStyleVar();

    ImGui::Spacing();
}

static void StatusLine(
    const char *name,
    bool status,
    const char *detail
) {
    ImGui::Bullet();

    ImGui::SameLine();

    ImGui::Text("%s", name);

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 83.0f
    );

    ImGui::TextColored(
        status
            ? ImVec4(0.30f, 0.90f, 0.62f, 1.0f)
            : ImVec4(1.0f, 0.35f, 0.42f, 1.0f),
        "%s",
        status ? "READY" : "NOT READY"
    );

    if (detail && detail[0]) {
        ImGui::Indent(15.0f);
        ImGui::TextDisabled("%s", detail);
        ImGui::Unindent(15.0f);
    }
}

// =====================================================
// OVERLAY VISIBILITY
// =====================================================

static bool ShouldRenderOverlay(void) {
    return isMenuOpen || (show_silent && show_fov);
}

static void UpdateOverlayVisibility(Menu *menu) {
    if (!menu || !menu.view) return;

    bool shouldShow = ShouldRenderOverlay();

    menu.view.hidden = !shouldShow;

    if ([menu.view isKindOfClass:[MTKView class]]) {
        MTKView *metalView = (MTKView *)menu.view;
        metalView.paused = !shouldShow;
    }
}

// =====================================================
// TOUCH INPUT
// =====================================================

@interface NOVAMTKView : MTKView
@end

@implementation NOVAMTKView

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    (void)point;
    (void)event;

    // When the menu is closed, touches pass through to the game.
    return isMenuOpen;
}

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

    UITouch *touch = touches.anyObject;

    if (touch) {
        g_previousTouchPoint = [touch locationInView:self];
        g_touchTracking = true;
    }

    g_pendingWheel.store(0.0f);

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = true;
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];

    [self updateTouch:touches];

    if (!g_ctx || !g_touchTracking) return;

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    float deltaY = (float)(
        point.y - g_previousTouchPoint.y
    );

    if (fabsf(deltaY) > 0.5f) {
        float oldValue = g_pendingWheel.load();
        float newValue = 0.0f;

        do {
            // Positive wheel follows a downward finger movement.
            newValue = oldValue + deltaY / 45.0f;

            if (newValue > 4.0f) newValue = 4.0f;
            if (newValue < -4.0f) newValue = -4.0f;

        } while (
            !g_pendingWheel.compare_exchange_weak(
                oldValue,
                newValue
            )
        );
    }

    g_previousTouchPoint = point;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];

    [self updateTouch:touches];

    g_touchTracking = false;

    if (g_ctx) {
        ImGui::SetCurrentContext(g_ctx);
        ImGui::GetIO().MouseDown[0] = false;
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    g_touchTracking = false;
    g_pendingWheel.store(0.0f);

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

        ApplyTheme(kThemePurple);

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
// SIZE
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

    if (view.hidden) return;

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

    io.DisplayFramebufferScale = ImVec2(
        (float)view.contentScaleFactor,
        (float)view.contentScaleFactor
    );

    io.DeltaTime = 1.0f / 60.0f;

    io.MouseWheel = g_pendingWheel.exchange(0.0f);

    ImGui::NewFrame();

    float time = (float)ImGui::GetTime();

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    bool closePressed = false;

    // =================================================
    // MENU WINDOW
    // =================================================

    if (isMenuOpen) {
        float winW = fminf(430.0f, screenW * 0.91f);
        float winH = fminf(620.0f, screenH * 0.82f);

        winW = fmaxf(
            260.0f,
            fminf(winW, screenW - 16.0f)
        );

        winH = fmaxf(
            350.0f,
            fminf(winH, screenH - 28.0f)
        );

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
            "NOVA PEARL",
            nullptr,
            ImGuiWindowFlags_NoResize |
            ImGuiWindowFlags_NoCollapse |
            ImGuiWindowFlags_NoTitleBar |
            ImGuiWindowFlags_NoSavedSettings
        );

        ImDrawList *windowDraw =
            ImGui::GetWindowDrawList();

        ImVec2 windowPos =
            ImGui::GetWindowPos();

        ImVec2 windowSize =
            ImGui::GetWindowSize();

        // Glossy header
        DrawPearlHeader(
            windowDraw,
            ImVec2(windowPos.x + 11.0f, windowPos.y + 4.0f),
            windowSize.x - 22.0f,
            42.0f,
            time
        );

        // Header text
        ImGui::TextColored(
            Lighten(menuAccent, 0.22f),
            "NOVA"
        );

        ImGui::SameLine();

        ImGui::TextDisabled("/ PEARL INTERFACE");

        ImGui::SameLine(
            ImGui::GetWindowContentRegionMax().x - 34.0f
        );

        closePressed = ImGui::Button(
            "X",
            ImVec2(27.0f, 25.0f)
        );

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        // =================================================
        // NAVIGATION
        // =================================================

        float tabSpacing =
            ImGui::GetStyle().ItemSpacing.x;

        float tabWidth =
            (ImGui::GetContentRegionAvail().x -
             tabSpacing * 2.0f) / 3.0f;

        TabButton("VISUALS", 0, tabWidth);

        ImGui::SameLine();

        TabButton("AIM", 1, tabWidth);

        ImGui::SameLine();

        TabButton("SETTINGS", 2, tabWidth);

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        // =================================================
        // SCROLL CONTENT
        // =================================================

        ImGui::BeginChild(
            "PEARL_CONTENT",
            ImVec2(0, 0),
            false,
            ImGuiWindowFlags_NoScrollbar
        );

        // =================================================
        // VISUALS
        // =================================================

        if (selectedTab == 0) {
            SectionTitle(
                "VISUAL SYSTEM",
                "Visual feature configuration"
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
        }

        // =================================================
        // AIM
        // =================================================

        else if (selectedTab == 1) {
            SectionTitle(
                "AIM CONTROL",
                "Aim interface configuration"
            );

            // AIMBOT CARD
            {
                float cardHeight =
                    show_aimbot ? 150.0f : 76.0f;

                ImGui::BeginChild(
                    "AIMBOT_CARD",
                    ImVec2(0, cardHeight),
                    false
                );

                ImVec2 p = ImGui::GetWindowPos();
                ImVec2 sz = ImGui::GetWindowSize();

                DrawPearlPanel(
                    ImGui::GetWindowDrawList(),
                    p,
                    ImVec2(p.x + sz.x, p.y + sz.y),
                    12.0f,
                    menuAccent
                );

                ImGui::SetCursorPos(ImVec2(12, 10));

                ImGui::Checkbox(
                    "Aimbot",
                    &show_aimbot
                );

                ImGui::SetCursorPos(ImVec2(13, 43));

                ImGui::TextDisabled(
                    "Aimbot interface switch"
                );

                if (show_aimbot) {
                    ImGui::SetCursorPosY(72.0f);

                    ImGui::TextColored(
                        menuAccent,
                        "AIM RADIUS"
                    );

                    ImGui::SameLine();

                    ImGui::Text(
                        "%.0f px",
                        aim_radius
                    );

                    ImGui::SetNextItemWidth(-1.0f);

                    ImGui::SliderFloat(
                        "##AIM_RADIUS",
                        &aim_radius,
                        5.0f,
                        150.0f,
                        "%.0f px"
                    );
                }

                ImGui::EndChild();
            }

            ImGui::Spacing();

            // SILENT AIM CARD
            {
                float cardHeight =
                    show_silent ? 218.0f : 76.0f;

                ImGui::BeginChild(
                    "SILENT_CARD",
                    ImVec2(0, cardHeight),
                    false
                );

                ImVec2 p = ImGui::GetWindowPos();
                ImVec2 sz = ImGui::GetWindowSize();

                DrawPearlPanel(
                    ImGui::GetWindowDrawList(),
                    p,
                    ImVec2(p.x + sz.x, p.y + sz.y),
                    12.0f,
                    menuAccent
                );

                ImGui::SetCursorPos(ImVec2(12, 10));

                ImGui::Checkbox(
                    "Silent Aim",
                    &show_silent
                );

                ImGui::SetCursorPos(ImVec2(13, 43));

                ImGui::TextDisabled(
                    "Silent Aim interface switch"
                );

                if (show_silent) {
                    ImGui::SetCursorPosY(76.0f);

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

                    ImGui::Text(
                        "FOV Radius: %.0f px",
                        fov_radius
                    );

                    ImGui::SetNextItemWidth(-1.0f);

                    ImGui::SliderFloat(
                        "##FOV_RADIUS",
                        &fov_radius,
                        5.0f,
                        150.0f,
                        "%.0f px"
                    );

                    ImGui::Spacing();

                    ImGui::Text("FOV COLOR");

                    ImGui::SameLine();

                    ColorSquare(
                        "FOV spectrum",
                        &fovColor
                    );
                }

                ImGui::EndChild();
            }
        }

        // =================================================
        // SETTINGS
        // =================================================

        else if (selectedTab == 2) {
            SectionTitle(
                "PERSONALIZATION",
                "Choose your pearl color"
            );

            ImGui::TextColored(
                menuAccent,
                "INTERFACE THEME"
            );

            ImGui::TextDisabled(
                "Select one of three pearl finishes"
            );

            ImGui::Spacing();

            const char *themeNames[] = {
                "PURPLE",
                "RED",
                "BLUE"
            };

            const int themeCount = 3;

            float spacing = 7.0f;

            float availableWidth =
                ImGui::GetContentRegionAvail().x;

            float themeWidth =
                (availableWidth - spacing * 2.0f) / 3.0f;

            for (int i = 0; i < themeCount; i++) {
                if (i > 0) {
                    ImGui::SameLine(0.0f, spacing);
                }

                ImVec4 accent = ThemeAccent(i);
                bool active = selectedTheme == i;

                ImGui::PushID(i);

                ImGui::PushStyleColor(
                    ImGuiCol_Button,
                    active
                        ? Darken(accent, 0.48f)
                        : ImVec4(0.045f, 0.050f, 0.085f, 1.0f)
                );

                ImGui::PushStyleColor(
                    ImGuiCol_ButtonHovered,
                    Darken(accent, 0.35f)
                );

                ImGui::PushStyleColor(
                    ImGuiCol_ButtonActive,
                    accent
                );

                ImGui::PushStyleColor(
                    ImGuiCol_Border,
                    active
                        ? accent
                        : ImVec4(0.25f, 0.25f, 0.36f, 0.6f)
                );

                ImGui::PushStyleVar(
                    ImGuiStyleVar_FrameBorderSize,
                    active ? 1.2f : 0.6f
                );

                if (ImGui::Button(
                    themeNames[i],
                    ImVec2(themeWidth, 45.0f)
                )) {
                    ApplyTheme(i);
                }

                ImGui::PopStyleVar();
                ImGui::PopStyleColor(4);
                ImGui::PopID();
            }

            ImGui::Spacing();

            // Current theme preview strip
            {
                ImVec2 p = ImGui::GetCursorScreenPos();

                float w = ImGui::GetContentRegionAvail().x;

                ImVec2 a(p.x, p.y);
                ImVec2 b(p.x + w, p.y + 48.0f);

                DrawPearlPanel(
                    ImGui::GetWindowDrawList(),
                    a,
                    b,
                    10.0f,
                    menuAccent
                );

                ImGui::SetCursorScreenPos(
                    ImVec2(p.x + 12.0f, p.y + 15.0f)
                );

                ImGui::TextColored(
                    Lighten(menuAccent, 0.24f),
                    "PEARL FINISH ACTIVE"
                );

                ImGui::Dummy(ImVec2(w, 55.0f));
            }

            ImGui::Separator();
            ImGui::Spacing();

            // =================================================
            // SYSTEM DIAGNOSTICS
            // =================================================

            ImGui::TextColored(
                menuAccent,
                "SYSTEM DIAGNOSTICS"
            );

            ImGui::TextDisabled(
                "Interface and rendering status"
            );

            ImGui::Spacing();

            if (ImGui::Button(
                diagnosticsExpanded
                    ? "HIDE DIAGNOSTICS"
                    : "SHOW DIAGNOSTICS",
                ImVec2(-1.0f, 34.0f)
            )) {
                diagnosticsExpanded = !diagnosticsExpanded;
            }

            if (diagnosticsExpanded) {
                ImGui::Spacing();

                if (ImGui::Button(
                    "RUN UI CHECK",
                    ImVec2(-1.0f, 36.0f)
                )) {
                    diagnosticsExecuted = true;
                }

                ImGui::Spacing();

                ImGui::BeginChild(
                    "DIAGNOSTICS_PANEL",
                    ImVec2(0, 170.0f),
                    true
                );

                bool viewReady = self.view != nil;
                bool deviceReady = self.device != nil;
                bool queueReady = self.queue != nil;

                StatusLine(
                    "ImGui context",
                    g_imgui && g_ctx != nullptr,
                    "UI rendering context"
                );

                StatusLine(
                    "Metal backend",
                    g_metal,
                    "ImGui Metal renderer"
                );

                StatusLine(
                    "Metal device",
                    deviceReady,
                    "GPU device availability"
                );

                StatusLine(
                    "Command queue",
                    queueReady,
                    "Metal command queue"
                );

                StatusLine(
                    "Menu view",
                    viewReady,
                    "Overlay view availability"
                );

                ImGui::EndChild();

                ImGui::Spacing();

                if (diagnosticsExecuted) {
                    ImGui::TextColored(
                        menuAccent,
                        "UI CHECK COMPLETED"
                    );

                    ImGui::TextDisabled(
                        "Renderer check completed."
                    );
                }
                else {
                    ImGui::TextDisabled(
                        "Press RUN UI CHECK to refresh status."
                    );
                }
            }
        }

        ImGui::EndChild();

        ImGui::End();
    }

    // =================================================
    // FOV OVERLAY
    // =================================================

    // This is drawn even while the menu is closed.
    if (show_silent && show_fov) {
        ImDrawList *bg =
            ImGui::GetBackgroundDrawList();

        ImVec2 center(
            screenW * 0.5f,
            screenH * 0.5f
        );

        float pulse =
            0.5f + 0.5f * sinf(time * 2.0f);

        bg->AddCircle(
            center,
            fov_radius,
            ColorU32(
                fovColor,
                0.78f + pulse * 0.18f
            ),
            96,
            2.0f
        );

        bg->AddCircle(
            center,
            fov_radius + 3.0f + pulse * 2.0f,
            ColorU32(fovColor, 0.14f),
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

    // =================================================
    // CLOSE MENU
    // =================================================

    if (closePressed) {
        isMenuOpen = false;
        UpdateOverlayVisibility(self);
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
                for (
                    UIScene *scene in
                    UIApplication.sharedApplication.connectedScenes
                ) {
                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *windowScene =
                        (UIWindowScene *)scene;

                    for (
                        UIWindow *candidate in windowScene.windows
                    ) {
                        if (candidate.isKeyWindow) {
                            window = candidate;
                            break;
                        }
                    }

                    if (window) break;
                }
            }

            if (!window) {
                window =
                    UIApplication.sharedApplication.keyWindow;
            }

            if (!window) {
                window =
                    UIApplication.sharedApplication.windows.firstObject;
            }

            if (!window) return;

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (
                !sharedMenu.device ||
                !sharedMenu.queue ||
                !sharedMenu.view ||
                !g_imgui ||
                !g_metal
            ) {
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

            sharedMenu.mtk.frame = window.bounds;

            if (isMenuOpen) {
                [window bringSubviewToFront:sharedMenu.view];

                if (g_ctx) {
                    ImGui::SetCurrentContext(g_ctx);

                    ImGuiIO& io = ImGui::GetIO();

                    io.MouseDown[0] = false;
                    io.MouseWheel = 0.0f;

                    g_pendingWheel.store(0.0f);
                    g_touchTracking = false;
                }
            }

            UpdateOverlayVisibility(sharedMenu);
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
