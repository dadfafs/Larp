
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

static ImVec4 wallhackColor =
    ImVec4(0.20f, 0.85f, 1.00f, 1.00f);

static ImVec4 skeletonColor =
    ImVec4(0.70f, 0.35f, 1.00f, 1.00f);

static ImVec4 menuAccent =
    ImVec4(0.62f, 0.34f, 1.00f, 1.00f);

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

    ImGuiStyle& s = ImGui::GetStyle();

    s.AntiAliasedLines = true;
    s.AntiAliasedFill = true;

    // Shared colors.
    ImVec4 accent = menuAccent;

    s.Colors[ImGuiCol_Border] = Darken(accent, 0.85f);
    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = accent;
    s.Colors[ImGuiCol_SliderGrabActive] = Lighten(accent, 0.15f);

    s.Colors[ImGuiCol_Button] = Darken(accent, 0.55f);
    s.Colors[ImGuiCol_ButtonHovered] = Darken(accent, 0.30f);
    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] = Darken(accent, 0.45f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_HeaderActive] = accent;

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.11f, 0.11f, 0.15f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.17f, 0.16f, 0.23f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.21f, 0.19f, 0.29f, 1.0f);

    s.Colors[ImGuiCol_Text] =
        ImVec4(0.94f, 0.94f, 0.98f, 1.0f);

    s.Colors[ImGuiCol_TextDisabled] =
        ImVec4(0.48f, 0.48f, 0.55f, 1.0f);

    s.Colors[ImGuiCol_Separator] =
        ImVec4(0.25f, 0.25f, 0.32f, 0.8f);

    // NOVA: rounded modern design.
    if (design == 0) {

        s.WindowRounding = 20.0f;
        s.ChildRounding = 15.0f;
        s.FrameRounding = 10.0f;
        s.PopupRounding = 12.0f;
        s.GrabRounding = 10.0f;
        s.ScrollbarRounding = 10.0f;

        s.WindowBorderSize = 1.0f;
        s.FrameBorderSize = 0.0f;

        s.WindowPadding = ImVec2(20, 18);
        s.FramePadding = ImVec2(13, 10);
        s.ItemSpacing = ImVec2(12, 13);
        s.ItemInnerSpacing = ImVec2(9, 8);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.055f, 0.055f, 0.085f, 0.98f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.075f, 0.075f, 0.11f, 0.95f);
    }

    // CARBON: sharp, compact and industrial.
    else if (design == 1) {

        s.WindowRounding = 5.0f;
        s.ChildRounding = 4.0f;
        s.FrameRounding = 3.0f;
        s.PopupRounding = 4.0f;
        s.GrabRounding = 3.0f;
        s.ScrollbarRounding = 3.0f;

        s.WindowBorderSize = 2.0f;
        s.FrameBorderSize = 1.0f;

        s.WindowPadding = ImVec2(17, 16);
        s.FramePadding = ImVec2(12, 9);
        s.ItemSpacing = ImVec2(10, 10);
        s.ItemInnerSpacing = ImVec2(8, 7);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.035f, 0.04f, 0.05f, 0.99f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.065f, 0.07f, 0.085f, 0.98f);
    }

    // VIOLET: softer, elegant and atmospheric.
    else {

        s.WindowRounding = 25.0f;
        s.ChildRounding = 19.0f;
        s.FrameRounding = 14.0f;
        s.PopupRounding = 17.0f;
        s.GrabRounding = 12.0f;
        s.ScrollbarRounding = 12.0f;

        s.WindowBorderSize = 1.0f;
        s.FrameBorderSize = 0.0f;

        s.WindowPadding = ImVec2(21, 19);
        s.FramePadding = ImVec2(14, 11);
        s.ItemSpacing = ImVec2(13, 15);
        s.ItemInnerSpacing = ImVec2(10, 9);

        s.Colors[ImGuiCol_WindowBg] =
            ImVec4(0.075f, 0.045f, 0.12f, 0.98f);

        s.Colors[ImGuiCol_ChildBg] =
            ImVec4(0.11f, 0.065f, 0.16f, 0.96f);
    }

    // Accent is always independent of design.
    s.Colors[ImGuiCol_Border] = accent;
    s.Colors[ImGuiCol_CheckMark] = accent;
    s.Colors[ImGuiCol_SliderGrab] = accent;
    s.Colors[ImGuiCol_SliderGrabActive] =
        Lighten(accent, 0.18f);

    s.Colors[ImGuiCol_Button] = Darken(accent, 0.55f);
    s.Colors[ImGuiCol_ButtonHovered] = Darken(accent, 0.30f);
    s.Colors[ImGuiCol_ButtonActive] = accent;

    s.Colors[ImGuiCol_Header] = Darken(accent, 0.45f);
    s.Colors[ImGuiCol_HeaderHovered] = Darken(accent, 0.25f);
    s.Colors[ImGuiCol_HeaderActive] = accent;
}

// =====================================================
// UI HELPERS
// =====================================================

static void TabButton(const char *label, int index, float width) {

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

    if (ImGui::Button(label, ImVec2(width, 43))) {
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

    ImGui::PushStyleVar(
        ImGuiStyleVar_ChildRounding,
        12.0f
    );

    ImGui::PushStyleColor(
        ImGuiCol_ChildBg,
        ImVec4(0.10f, 0.10f, 0.15f, 0.95f)
    );

    ImGui::BeginChild(
        title,
        ImVec2(0, 0),
        true,
        ImGuiWindowFlags_AlwaysAutoResize
    );

    ImGui::Checkbox(title, enabled);

    ImGui::TextDisabled("%s", description);

    if (color) {
        ImGui::Spacing();
        ImGui::ColorEdit4(
            "Outline color",
            (float*)color,
            ImGuiColorEditFlags_NoInputs |
            ImGuiColorEditFlags_AlphaBar
        );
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

        // Larger, readable mobile typography.
        io.FontGlobalScale = 1.15f;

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
        !self.queue) {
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

    float winW = fminf(
        460.0f,
        screenW - 20.0f
    );

    float winH = fminf(
        650.0f,
        screenH - 40.0f
    );

    winW = fmaxf(280.0f, winW);
    winH = fmaxf(400.0f, winH);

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

    // =================================================
    // MAIN WINDOW
    // =================================================

    ImGui::Begin(
        "NOVA",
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
        " / CONTROL CENTER"
    );

    ImGui::SameLine(
        ImGui::GetWindowContentRegionMax().x - 40
    );

    if (ImGui::Button("X", ImVec2(32, 30))) {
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
            "VISUAL SETTINGS",
            "Customize your visual appearance"
        );

        FeatureCard(
            "Wallhack (ESP)",
            "Control the wallhack visual feature",
            &show_wh,
            &wallhackColor
        );

        FeatureCard(
            "Skeleton",
            "Customize skeleton visibility and color",
            &show_skeleton,
            &skeletonColor
        );

        ImGui::Spacing();

        ImGui::TextDisabled(
            "OUTLINE PREVIEW"
        );

        ImDrawList *draw =
            ImGui::GetWindowDrawList();

        ImVec2 p = ImGui::GetCursorScreenPos();

        float previewW =
            ImGui::GetContentRegionAvail().x;

        ImVec2 a = ImVec2(p.x, p.y + 8);
        ImVec2 b = ImVec2(p.x + previewW, p.y + 65);

        draw->AddRectFilled(
            a,
            b,
            IM_COL32(20, 20, 30, 255),
            10.0f
        );

        draw->AddRect(
            ImVec2(a.x + 12, a.y + 10),
            ImVec2(a.x + 85, a.y + 47),
            ImColor(wallhackColor),
            5.0f,
            0,
            2.5f
        );

        draw->AddLine(
            ImVec2(a.x + 145, a.y + 13),
            ImVec2(a.x + 145, a.y + 44),
            ImColor(skeletonColor),
            2.5f
        );

        draw->AddCircle(
            ImVec2(a.x + 145, a.y + 10),
            7.0f,
            ImColor(skeletonColor),
            20,
            2.0f
        );

        ImGui::Dummy(
            ImVec2(previewW, 75)
        );
    }

    // =================================================
    // AIM
    // =================================================

    else if (selectedTab == 1) {

        SectionTitle(
            "AIM SETTINGS",
            "Configure aiming options"
        );

        ImGui::PushStyleColor(
            ImGuiCol_ChildBg,
            ImVec4(0.10f, 0.10f, 0.15f, 0.95f)
        );

        ImGui::BeginChild(
            "AIM_CARD",
            ImVec2(0, 0),
            true,
            ImGuiWindowFlags_AlwaysAutoResize
        );

        ImGui::Checkbox(
            "Silent Aim",
            &show_silent
        );

        ImGui::TextDisabled(
            "Toggle the aiming feature"
        );

        ImGui::Spacing();

        if (show_silent) {

            ImGui::Separator();

            ImGui::TextColored(
                menuAccent,
                "FOV CONFIGURATION"
            );

            ImGui::Spacing();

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

            ImGui::Spacing();

            ImGui::TextDisabled(
                "Current radius: %.0f px",
                fov_radius
            );

        } else {

            ImGui::TextDisabled(
                "Enable Silent Aim to access FOV settings."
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
            "PERSONALIZATION",
            "Make NOVA look the way you want"
        );

        // DESIGN SELECTOR

        ImGui::TextColored(
            menuAccent,
            "INTERFACE DESIGN"
        );

        ImGui::Spacing();

        const char *designNames[] = {
            "NOVA",
            "CARBON",
            "VIOLET"
        };

        const char *designDescriptions[] = {
            "Modern rounded interface",
            "Sharp dark minimalism",
            "Soft violet atmosphere"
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
                ImVec2(
                    ImGui::GetContentRegionAvail().x,
                    43
                )
            )) {

                selectedDesign = i;

                ApplyDesign(selectedDesign);
            }

            if (active) {
                ImGui::PopStyleColor();
            }

            ImGui::TextDisabled(
                "%s",
                designDescriptions[i]
            );

            ImGui::Spacing();
        }

        ImGui::Separator();

        ImGui::Spacing();

        // ACCENT COLOR

        ImGui::TextColored(
            menuAccent,
            "ACCENT COLOR"
        );

        ImGui::TextDisabled(
            "Changes interface highlights independently"
        );

        ImGui::Spacing();

        if (ImGui::ColorEdit4(
            "Menu color",
            (float*)&menuAccent,
            ImGuiColorEditFlags_NoInputs |
            ImGuiColorEditFlags_AlphaBar
        )) {

            ApplyDesign(selectedDesign);
        }

        ImGui::Spacing();

        // PRESET COLORS

        ImGui::TextDisabled(
            "QUICK COLORS"
        );

        ImVec4 presets[] = {
            ImVec4(0.62f, 0.34f, 1.00f, 1.0f),
            ImVec4(0.10f, 0.75f, 1.00f, 1.0f),
            ImVec4(0.10f, 0.90f, 0.55f, 1.0f),
            ImVec4(1.00f, 0.35f, 0.45f, 1.0f),
            ImVec4(1.00f, 0.65f, 0.20f, 1.0f),
            ImVec4(1.00f, 1.00f, 1.00f, 1.0f)
        };

        for (int i = 0; i < 6; i++) {

            ImGui::PushID(i);

            ImGui::PushStyleColor(
                ImGuiCol_Button,
                presets[i]
            );

            ImGui::PushStyleColor(
                ImGuiCol_ButtonHovered,
                Lighten(presets[i], 0.15f)
            );

            if (ImGui::Button(
                " ",
                ImVec2(35, 35)
            )) {

                menuAccent = presets[i];

                ApplyDesign(selectedDesign);
            }

            ImGui::PopStyleColor(2);

            ImGui::PopID();

            if (i != 5) {
                ImGui::SameLine();
            }
        }

        ImGui::Spacing();

        ImGui::Separator();

        ImGui::Spacing();

        ImGui::TextDisabled(
            "NOVA UI  /  METAL EDITION"
        );
    }

    ImGui::EndChild();

    ImGui::End();

    // =================================================
    // FOV DRAWING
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
            IM_COL32(160, 90, 255, 210),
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
