
#import "Menu.h"

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>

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

static float fov_radius = 50.0f;

static ImVec4 wallhackColor = ImVec4(0.20f, 0.85f, 1.00f, 1.00f);
static ImVec4 skeletonColor = ImVec4(0.70f, 0.35f, 1.00f, 1.00f);
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.00f, 1.00f);

static bool isMenuOpen = false;
static int selectedTab = 0;
static int selectedDesign = 0;

static Menu *sharedMenu = nil;

static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

// =====================================================
// COLOR HELPERS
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

// =====================================================
// DESIGN SYSTEM
// =====================================================

static void ApplyDesign(int design) {

    if (!g_ctx) return;

    ImGui::SetCurrentContext(g_ctx);

    ImGuiStyle& s = ImGui::GetStyle();

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.94f, 0.94f, 0.96f, 1.0f);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.48f, 0.49f, 0.54f, 1.0f);

    s.Colors[ImGuiCol_Border] =
        ImVec4(0.20f, 0.21f, 0.25f, 1.0f);

    s.Colors[ImGuiCol_Separator] =
        ImVec4(0.20f, 0.21f, 0.25f, 0.8f);

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.10f, 0.11f, 0.14f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.15f, 0.16f, 0.20f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.19f, 0.20f, 0.25f, 1.0f);

    s.Colors[ImGuiCol_ScrollbarBg] =
        ImVec4(0.045f, 0.05f, 0.065f, 0.5f);

    s.Colors[ImGuiCol_ScrollbarGrab] =
        ImVec4(0.25f, 0.26f, 0.31f, 1.0f);

    s.Colors[ImGuiCol_ScrollbarGrabHovered] =
        ImVec4(0.35f, 0.36f, 0.42f, 1.0f);

    s.Colors[ImGuiCol_ScrollbarGrabActive] =
        menuAccent;

    s.Colors[ImGuiCol_CheckMark] = menuAccent;
    s.Colors[ImGuiCol_SliderGrab] = menuAccent;
    s.Colors[ImGuiCol_SliderGrabActive] =
        Lighten(menuAccent, 0.18f);

    s.Colors[ImGuiCol_Button] =
        Darken(menuAccent, 0.38f);

    s.Colors[ImGuiCol_ButtonHovered] =
        Darken(menuAccent, 0.18f);

    s.Colors[ImGuiCol_ButtonActive] = menuAccent;

    s.Colors[ImGuiCol_Header] =
        Darken(menuAccent, 0.35f);

    s.Colors[ImGuiCol_HeaderHovered] =
        Darken(menuAccent, 0.15f);

    s.Colors[ImGuiCol_HeaderActive] = menuAccent;

    s.Colors[ImGuiCol_PopupBg] =
        ImVec4(0.075f, 0.08f, 0.105f, 0.99f);

    s.Colors[ImGuiCol_ModalWindowDimBg] =
        ImVec4(0.0f, 0.0f, 0.0f, 0.55f);

    // NOVA
    if (design == 0) {

        s.WindowRounding = 17.0f;
        s.ChildRounding = 11.0f;
        s.FrameRounding = 7.0f;
        s.PopupRounding = 10.0f;
        s.GrabRounding = 7.0f;
        s.ScrollbarRounding = 8.0f;

        s.WindowBorderSize = 1.0f;
        s.FrameBorderSize = 0.0f;

        s.WindowPadding = ImVec2(17, 16);
        s.FramePadding = ImVec2(11, 9);
        s.ItemSpacing = ImVec2(10, 11);
        s.ItemInnerSpacing = ImVec2(8, 7);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.055f, 0.06f, 0.08f, 0.985f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.085f, 0.09f, 0.12f, 1.0f);
    }

    // CARBON
    else if (design == 1) {

        s.WindowRounding = 5.0f;
        s.ChildRounding = 4.0f;
        s.FrameRounding = 3.0f;
        s.PopupRounding = 4.0f;
        s.GrabRounding = 3.0f;
        s.ScrollbarRounding = 3.0f;

        s.WindowBorderSize = 1.0f;
        s.FrameBorderSize = 1.0f;

        s.WindowPadding = ImVec2(15, 14);
        s.FramePadding = ImVec2(10, 8);
        s.ItemSpacing = ImVec2(9, 9);
        s.ItemInnerSpacing = ImVec2(7, 6);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.035f, 0.04f, 0.05f, 0.995f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.065f, 0.075f, 0.09f, 1.0f);
    }

    // VIOLET
    else {

        s.WindowRounding = 21.0f;
        s.ChildRounding = 15.0f;
        s.FrameRounding = 11.0f;
        s.PopupRounding = 14.0f;
        s.GrabRounding = 10.0f;
        s.ScrollbarRounding = 10.0f;

        s.WindowBorderSize = 1.0f;
        s.FrameBorderSize = 0.0f;

        s.WindowPadding = ImVec2(18, 17);
        s.FramePadding = ImVec2(12, 10);
        s.ItemSpacing = ImVec2(11, 12);
        s.ItemInnerSpacing = ImVec2(9, 8);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.075f, 0.045f, 0.115f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.105f, 0.065f, 0.15f, 1.0f);
    }

    // Accent always remains independent.
    s.Colors[ImGuiCol_Border] =
        Darken(menuAccent, 0.70f);

    s.Colors[ImGuiCol_CheckMark] = menuAccent;
    s.Colors[ImGuiCol_SliderGrab] = menuAccent;
    s.Colors[ImGuiCol_SliderGrabActive] =
        Lighten(menuAccent, 0.18f);

    s.Colors[ImGuiCol_Button] =
        Darken(menuAccent, 0.38f);

    s.Colors[ImGuiCol_ButtonHovered] =
        Darken(menuAccent, 0.18f);

    s.Colors[ImGuiCol_ButtonActive] = menuAccent;

    s.Colors[ImGuiCol_Header] =
        Darken(menuAccent, 0.35f);

    s.Colors[ImGuiCol_HeaderHovered] =
        Darken(menuAccent, 0.15f);

    s.Colors[ImGuiCol_HeaderActive] = menuAccent;
}

// =====================================================
// SQUARE COLOR PICKER
// =====================================================

static void ColorSquare(
    const char *label,
    ImVec4 *color,
    float squareSize = 38.0f
) {

    if (!color) return;

    ImGui::PushID(label);

    ImGui::TextUnformatted(label);
    ImGui::SameLine();

    float available = ImGui::GetContentRegionAvail().x;

    ImGui::SetCursorPosX(
        ImGui::GetCursorPosX() +
        fmaxf(0.0f, available - squareSize)
    );

    ImGui::PushStyleVar(
        ImGuiStyleVar_FrameRounding,
        4.0f
    );

    ImGui::PushStyleVar(
        ImGuiStyleVar_FrameBorderSize,
        1.0f
    );

    ImGui::PushStyleColor(
        ImGuiCol_Border,
        ImVec4(0.75f, 0.75f, 0.80f, 0.35f)
    );

    if (ImGui::ColorButton(
        "##color_square",
        *color,
        ImGuiColorEditFlags_NoTooltip |
        ImGuiColorEditFlags_NoDragDrop,
        ImVec2(squareSize, squareSize)
    )) {
        ImGui::OpenPopup("COLOR_PICKER");
    }

    ImGui::PopStyleColor();
    ImGui::PopStyleVar(2);

    if (ImGui::BeginPopup("COLOR_PICKER")) {

        ImGui::TextColored(
            menuAccent,
            "%s",
            label
        );

        ImGui::Separator();

        ImGui::ColorPicker4(
            "##full_spectrum",
            (float *)color,
            ImGuiColorEditFlags_DisplayRGB |
            ImGuiColorEditFlags_DisplayHSV |
            ImGuiColorEditFlags_DisplayHex |
            ImGuiColorEditFlags_AlphaBar |
            ImGuiColorEditFlags_PickerHueWheel
        );

        ImGui::EndPopup();
    }

    ImGui::PopID();
}

// =====================================================
// DESIGN POPUP
// =====================================================

static void DrawDesignPopup() {

    if (ImGui::Button("DESIGN", ImVec2(82, 34))) {
        ImGui::OpenPopup("NOVA_DESIGN_POPUP");
    }

    if (!ImGui::BeginPopup("NOVA_DESIGN_POPUP")) {
        return;
    }

    ImGui::TextColored(menuAccent, "INTERFACE DESIGN");
    ImGui::TextDisabled("Choose the appearance of NOVA");
    ImGui::Separator();

    const char *names[] = {
        "NOVA",
        "CARBON",
        "VIOLET"
    };

    const char *descriptions[] = {
        "Clean and balanced",
        "Compact and sharp",
        "Soft and rounded"
    };

    for (int i = 0; i < 3; i++) {

        ImGui::PushID(i);

        bool active = selectedDesign == i;

        if (active) {
            ImGui::PushStyleColor(
                ImGuiCol_Header,
                Darken(menuAccent, 0.40f)
            );
        }

        if (ImGui::Selectable(
            names[i],
            active,
            ImGuiSelectableFlags_None,
            ImVec2(190, 34)
        )) {
            selectedDesign = i;
            ApplyDesign(selectedDesign);
        }

        if (active) {
            ImGui::PopStyleColor();
        }

        ImGui::TextDisabled("%s", descriptions[i]);

        ImGui::PopID();
    }

    ImGui::EndPopup();
}

// =====================================================
// NAVIGATION
// =====================================================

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
            ImGuiCol_ButtonHovered,
            Lighten(menuAccent, 0.12f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_ButtonActive,
            Darken(menuAccent, 0.10f)
        );

        ImGui::PushStyleColor(
            ImGuiCol_Text,
            ImVec4(1, 1, 1, 1)
        );
    }

    if (ImGui::Button(label, ImVec2(width, 42))) {
        selectedTab = index;
    }

    if (active) {
        ImGui::PopStyleColor(4);
    }
}

// =====================================================
// SECTION HEADER
// =====================================================

static void SectionTitle(
    const char *title,
    const char *subtitle
) {

    ImGui::TextColored(
        menuAccent,
        "%s",
        title
    );

    if (subtitle) {
        ImGui::TextDisabled("%s", subtitle);
    }

    ImGui::Spacing();
}

// =====================================================
// FEATURE PANEL
// =====================================================

static void FeatureCard(
    const char *title,
    const char *description,
    bool *enabled,
    ImVec4 *color
) {

    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.085f, 0.09f, 0.12f, 1.0f)
    );

    ImGui::BeginChild(
        title,
        ImVec2(0, color ? 126.0f : 82.0f),
        true,
        ImGuiWindowFlags_NoScrollbar
    );

    ImGui::Checkbox(title, enabled);

    ImGui::TextDisabled(
        "%s",
        description
    );

    if (color) {
        ImGui::Spacing();
        ColorSquare("Outline color", color, 34.0f);
    }

    ImGui::EndChild();

    ImGui::PopStyleColor();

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
    CGPoint p = [touch locationInView:self];

    ImGuiIO& io = ImGui::GetIO();

    io.MousePos = ImVec2(
        (float)p.x,
        (float)p.y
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

    view.clearColor = MTLClearColorMake(
        0, 0, 0, 0
    );

    view.opaque = NO;

    view.contentScaleFactor =
        UIScreen.mainScreen.scale;

    view.userInteractionEnabled = YES;
    view.multipleTouchEnabled = NO;

    view.delegate = self;

    // Keep the render loop active while the menu is visible.
    view.paused = NO;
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
// DISPLAY SIZE
// =====================================================

- (void)mtkView:(MTKView *)view
 drawableSizeWillChange:(CGSize)size {
}

// =====================================================
// MAIN RENDER
// =====================================================

- (void)drawInMTKView:(MTKView *)view {

    if (!g_imgui ||
        !g_metal ||
        !g_ctx ||
        !self.queue ||
        !isMenuOpen) {
        return;
    }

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

    io.DeltaTime = 1.0f / 60.0f;

    ImGui::NewFrame();

    // =================================================
    // RESPONSIVE WINDOW
    // =================================================

    float screenW = io.DisplaySize.x;
    float screenH = io.DisplaySize.y;

    float winW = fminf(455.0f, screenW - 20.0f);
    float winH = fminf(650.0f, screenH - 35.0f);

    winW = fmaxf(280.0f, winW);
    winH = fmaxf(380.0f, winH);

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
        "NOVA_MAIN",
        nullptr,
        ImGuiWindowFlags_NoResize |
        ImGuiWindowFlags_NoCollapse |
        ImGuiWindowFlags_NoTitleBar
    );

    // =================================================
    // HEADER
    // =================================================

    ImGui::TextColored(
        menuAccent,
        "NOVA"
    );

    ImGui::SameLine();

    ImGui::TextDisabled(
        "/ CONTROL CENTER"
    );

    float headerRight =
        ImGui::GetWindowContentRegionMax().x;

    ImGui::SameLine(
        fmaxf(
            ImGui::GetCursorPosX() + 8.0f,
            headerRight - 128.0f
        )
    );

    DrawDesignPopup();

    ImGui::SameLine();

    if (ImGui::Button("X", ImVec2(32, 34))) {
        isMenuOpen = false;
        view.hidden = YES;
        view.paused = YES;
    }

    ImGui::Separator();
    ImGui::Spacing();

    // =================================================
    // NAVIGATION
    // =================================================

    float tabWidth =
        (ImGui::GetContentRegionAvail().x - 16.0f) / 3.0f;

    TabButton("VISUALS", 0, tabWidth);

    ImGui::SameLine();

    TabButton("AIM", 1, tabWidth);

    ImGui::SameLine();

    TabButton("SETTINGS", 2, tabWidth);

    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    // =================================================
    // SCROLLABLE CONTENT
    // =================================================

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
            "VISUALS",
            "Visual appearance controls"
        );

        FeatureCard(
            "Wallhack (ESP)",
            "Wallhack visual option",
            &show_wh,
            &wallhackColor
        );

        FeatureCard(
            "Skeleton",
            "Skeleton visual option",
            &show_skeleton,
            &skeletonColor
        );

        ImGui::Spacing();

        ImGui::TextDisabled("VISUAL PREVIEW");

        ImDrawList *draw =
            ImGui::GetWindowDrawList();

        ImVec2 p = ImGui::GetCursorScreenPos();

        float previewW =
            ImGui::GetContentRegionAvail().x;

        ImVec2 a = ImVec2(p.x, p.y + 7.0f);
        ImVec2 b = ImVec2(p.x + previewW, p.y + 67.0f);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(19, 21, 27, 255),
            7.0f
        );

        draw->AddRect(
            ImVec2(a.x + 13, a.y + 11),
            ImVec2(a.x + 82, a.y + 48),
            ImColor(wallhackColor),
            2.0f,
            0,
            2.0f
        );

        draw->AddLine(
            ImVec2(a.x + 145, a.y + 15),
            ImVec2(a.x + 145, a.y + 47),
            ImColor(skeletonColor),
            2.0f
        );

        draw->AddCircle(
            ImVec2(a.x + 145, a.y + 11),
            6.0f,
            ImColor(skeletonColor),
            20,
            2.0f
        );

        ImGui::Dummy(ImVec2(previewW, 76.0f));
    }

    // =================================================
    // AIM
    // =================================================

    else if (selectedTab == 1) {

        SectionTitle(
            "AIM",
            "Aiming interface options"
        );

        ImGui::PushStyleColor(
            ImGuiCol_ChildBg,
            ImVec4(0.085f, 0.09f, 0.12f, 1.0f)
        );

        ImGui::BeginChild(
            "AIM_PANEL",
            ImVec2(0, show_silent ? 205.0f : 95.0f),
            true,
            ImGuiWindowFlags_NoScrollbar
        );

        ImGui::Checkbox(
            "Silent Aim",
            &show_silent
        );

        ImGui::TextDisabled(
            "Aiming feature toggle"
        );

        if (show_silent) {

            ImGui::Spacing();
            ImGui::Separator();
            ImGui::Spacing();

            ImGui::TextColored(
                menuAccent,
                "FOV CONFIGURATION"
            );

            ImGui::SliderFloat(
                "FOV Radius",
                &fov_radius,
                10.0f,
                300.0f,
                "%.0f px"
            );

            ImGui::Checkbox(
                "Show FOV",
                &show_fov
            );
        }

        ImGui::EndChild();

        ImGui::PopStyleColor();
    }

    // =================================================
    // SETTINGS
    // =================================================

    else if (selectedTab == 2) {

        SectionTitle(
            "SETTINGS",
            "Interface personalization"
        );

        ImGui::PushStyleColor(
            ImGuiCol_ChildBg,
            ImVec4(0.085f, 0.09f, 0.12f, 1.0f)
        );

        ImGui::BeginChild(
            "ACCENT_PANEL",
            ImVec2(0, 105.0f),
            true,
            ImGuiWindowFlags_NoScrollbar
        );

        ImGui::TextColored(
            menuAccent,
            "ACCENT COLOR"
        );

        ImGui::TextDisabled(
            "Interface highlight color"
        );

        ImGui::Spacing();

        ColorSquare(
            "Menu accent",
            &menuAccent,
            38.0f
        );

        ImGui::EndChild();

        ImGui::PopStyleColor();

        ImGui::Spacing();

        ImGui::TextDisabled(
            "The selected design is changed using the DESIGN button above."
        );

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextDisabled(
            "NOVA / METAL INTERFACE"
        );
    }

    ImGui::EndChild();

    ImGui::End();

    // =================================================
    // FOV VISUALIZATION
    // =================================================

    if (show_silent && show_fov) {

        ImDrawList *bg =
            ImGui::GetBackgroundDrawList();

        bg->AddCircle(
            ImVec2(
                screenW * 0.5f,
                screenH * 0.5f
            ),
            fov_radius,
            ImColor(menuAccent),
            96,
            2.0f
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
}

// =====================================================
// SHOW / HIDE
// =====================================================

+ (void)showMenu:(id)sender {

    dispatch_async(
        dispatch_get_main_queue(),
        ^{

            UIWindow *window =
                UIApplication.sharedApplication.keyWindow;

            if (!window) {
                window =
                    UIApplication.sharedApplication.windows.firstObject;
            }

            if (!window) return;

            if (!sharedMenu) {
                sharedMenu = [[Menu alloc] init];
            }

            if (!sharedMenu.device ||
                !sharedMenu.queue ||
                !sharedMenu.view) {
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
                [window bringSubviewToFront:sharedMenu.view];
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
