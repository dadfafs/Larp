
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>

#import "Menu.h"
#import "imgui.h"
#import "imgui_impl_metal.h"

#include <math.h>
#include <string.h>

// ---------- ENGINE STATE ----------

extern struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState;

// ---------- MENU STATE ----------

static bool show_wh = false;
static bool show_aim = false;
static bool show_silent = false;
static bool show_fov = true;

static float fov_radius = 50.0f;
static float aim_radius = 100.0f;

static bool isMenuOpen = false;

static int selectedTab = 0;

static Menu *sharedMenu = nil;

static ImGuiContext *g_imguiContext = nullptr;
static bool g_imguiInitialized = false;
static bool g_metalInitialized = false;

// ---------- COLORS ----------

static ImVec4 ColorPurple() {
    return ImVec4(0.62f, 0.30f, 1.0f, 1.0f);
}

static ImVec4 ColorText() {
    return ImVec4(0.91f, 0.90f, 0.96f, 1.0f);
}

static ImVec4 ColorMuted() {
    return ImVec4(0.48f, 0.47f, 0.56f, 1.0f);
}

// ---------- STYLE ----------

static void ApplyMenuStyle() {
    ImGuiStyle& style = ImGui::GetStyle();

    style.WindowRounding = 16.0f;
    style.ChildRounding = 12.0f;
    style.FrameRounding = 7.0f;
    style.PopupRounding = 8.0f;
    style.ScrollbarRounding = 8.0f;
    style.GrabRounding = 7.0f;

    style.WindowBorderSize = 1.0f;
    style.FrameBorderSize = 0.0f;

    style.WindowPadding = ImVec2(16.0f, 15.0f);
    style.FramePadding = ImVec2(10.0f, 8.0f);
    style.ItemSpacing = ImVec2(9.0f, 10.0f);

    style.Colors[ImGuiCol_WindowBg] =
        ImVec4(0.055f, 0.055f, 0.075f, 0.97f);

    style.Colors[ImGuiCol_ChildBg] =
        ImVec4(0.075f, 0.075f, 0.10f, 1.0f);

    style.Colors[ImGuiCol_Border] =
        ImVec4(0.32f, 0.19f, 0.48f, 0.65f);

    style.Colors[ImGuiCol_Text] = ColorText();

    style.Colors[ImGuiCol_TextDisabled] = ColorMuted();

    style.Colors[ImGuiCol_CheckMark] = ColorPurple();

    style.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.12f, 0.11f, 0.16f, 1.0f);

    style.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.20f, 0.15f, 0.28f, 1.0f);

    style.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.25f, 0.17f, 0.36f, 1.0f);

    style.Colors[ImGuiCol_SliderGrab] = ColorPurple();

    style.Colors[ImGuiCol_SliderGrabActive] =
        ImVec4(0.78f, 0.54f, 1.0f, 1.0f);

    style.Colors[ImGuiCol_Button] =
        ImVec4(0.16f, 0.12f, 0.23f, 1.0f);

    style.Colors[ImGuiCol_ButtonHovered] =
        ImVec4(0.30f, 0.18f, 0.45f, 1.0f);

    style.Colors[ImGuiCol_ButtonActive] =
        ImVec4(0.40f, 0.22f, 0.60f, 1.0f);

    style.Colors[ImGuiCol_Header] =
        ImVec4(0.24f, 0.15f, 0.36f, 1.0f);

    style.Colors[ImGuiCol_HeaderHovered] =
        ImVec4(0.34f, 0.20f, 0.49f, 1.0f);

    style.Colors[ImGuiCol_HeaderActive] =
        ImVec4(0.40f, 0.24f, 0.58f, 1.0f);
}

// ---------- HELPERS ----------

static void DrawSectionTitle(const char *title) {
    ImGui::Spacing();

    ImGui::TextColored(
        ColorPurple(),
        "%s",
        title
    );

    ImGui::Separator();
    ImGui::Spacing();
}

static void DrawToggle(
    const char *label,
    bool *value,
    const char *description
) {
    ImGui::PushID(label);

    ImGui::BeginGroup();

    ImGui::Checkbox(label, value);

    if (description && description[0]) {
        ImGui::SameLine();

        ImGui::TextDisabled(
            "%s",
            description
        );
    }

    ImGui::EndGroup();

    ImGui::PopID();
}

static void DrawStatus() {
    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    bool initialized = g_EngineState.initialized;
    bool completed = g_EngineState.setupCompleted;

    ImVec4 statusColor =
        initialized
            ? ImVec4(0.30f, 0.90f, 0.55f, 1.0f)
            : ImVec4(1.0f, 0.35f, 0.40f, 1.0f);

    const char *statusText =
        initialized
            ? "INITIALIZED"
            : (completed ? "UI ONLY / NOT INITIALIZED" : "WAITING");

    ImGui::TextColored(
        statusColor,
        "%s",
        statusText
    );

    ImGui::SameLine();

    ImGui::TextDisabled(
        "Attempts: %d",
        g_EngineState.attempted
    );

    if (g_EngineState.failed > 0 ||
        (completed && !initialized)) {

        ImGui::Spacing();

        ImGui::TextColored(
            ImVec4(1.0f, 0.40f, 0.43f, 1.0f),
            "Diagnostic information"
        );

        ImGui::TextWrapped(
            "%s",
            g_EngineState.error[0]
                ? g_EngineState.error
                : "No additional information"
        );
    }
}

// ---------- MENU CONTENT ----------

static void DrawHeader() {
    ImGui::TextColored(
        ColorPurple(),
        "NOVA"
    );

    ImGui::SameLine();

    ImGui::TextDisabled(
        "/ GAME CONTROL PANEL"
    );

    ImGui::Spacing();

    ImGui::Text(
        "Private interface"
    );

    ImGui::SameLine();

    ImGui::SetCursorPosX(
        ImGui::GetWindowWidth() - 85.0f
    );

    ImGui::TextColored(
        ImVec4(0.35f, 0.90f, 0.60f, 1.0f),
        "● ONLINE"
    );

    ImGui::Separator();
    ImGui::Spacing();
}

static void DrawTabs() {
    const float width =
        (ImGui::GetContentRegionAvail().x - 16.0f) / 3.0f;

    const char *tabs[] = {
        "VISUALS",
        "AIM",
        "SYSTEM"
    };

    for (int i = 0; i < 3; i++) {
        if (i > 0) {
            ImGui::SameLine();
        }

        if (selectedTab == i) {
            ImGui::PushStyleColor(
                ImGuiCol_Button,
                ColorPurple()
            );
        }

        if (ImGui::Button(
            tabs[i],
            ImVec2(width, 34.0f)
        )) {
            selectedTab = i;
        }

        if (selectedTab == i) {
            ImGui::PopStyleColor();
        }
    }

    ImGui::Spacing();
}

static void DrawVisualsTab() {
    DrawSectionTitle("VISUAL SETTINGS");

    DrawToggle(
        "Wallhack",
        &show_wh,
        "Visual toggle"
    );

    ImGui::Spacing();

    DrawSectionTitle("DISPLAY");

    ImGui::TextDisabled(
        "Overlay preview"
    );

    ImGui::TextWrapped(
        "Visual indicators are interface settings. "
        "They do not install game hooks."
    );
}

static void DrawAimTab() {
    DrawSectionTitle("AIM SETTINGS");

    DrawToggle(
        "Aimbot",
        &show_aim,
        nullptr
    );

    if (show_aim) {
        ImGui::Spacing();

        ImGui::SetNextItemWidth(-1);

        ImGui::SliderFloat(
            "Aim radius",
            &aim_radius,
            10.0f,
            200.0f,
            "%.0f px"
        );

        DrawToggle(
            "Silent Aim",
            &show_silent,
            nullptr
        );

        ImGui::Spacing();

        ImGui::SetNextItemWidth(-1);

        ImGui::SliderFloat(
            "FOV radius",
            &fov_radius,
            10.0f,
            250.0f,
            "%.0f px"
        );

        DrawToggle(
            "Show FOV",
            &show_fov,
            nullptr
        );
    } else {
        ImGui::TextDisabled(
            "Enable Aimbot to view aim settings."
        );
    }
}

static void DrawSystemTab() {
    DrawSectionTitle("SYSTEM STATUS");

    ImGui::Text(
        "Interface: ImGui + Metal"
    );

    ImGui::Text(
        "Renderer: iOS Metal"
    );

    ImGui::Text(
        "Input: Touch"
    );

    ImGui::Spacing();

    DrawStatus();
}

// ---------- METAL VIEW ----------

@interface ImGuiMetalView : MTKView
@end

@implementation ImGuiMetalView

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) return;

    ImGui::SetCurrentContext(g_imguiContext);

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    ImGuiIO& io = ImGui::GetIO();

    io.MousePos = ImVec2(
        (float)point.x,
        (float)point.y
    );

    io.MouseDown[0] = true;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) return;

    ImGui::SetCurrentContext(g_imguiContext);

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    ImGuiIO& io = ImGui::GetIO();

    io.MousePos = ImVec2(
        (float)point.x,
        (float)point.y
    );
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) return;

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) return;

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}

@end

// ---------- MENU CLASS ----------

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) ImGuiMetalView *metalView;

@end

@implementation Menu

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{

        UIWindow *window = nil;

        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in
                 UIApplication.sharedApplication.connectedScenes) {

                if (scene.activationState !=
                    UISceneActivationStateForegroundActive) {
                    continue;
                }

                if (![scene isKindOfClass:[UIWindowScene class]]) {
                    continue;
                }

                for (UIWindow *candidate in
                     ((UIWindowScene *)scene).windows) {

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
            NSArray *windows =
                UIApplication.sharedApplication.windows;

            window = windows.firstObject;
        }

        if (!window) return;

        if (!sharedMenu) {
            sharedMenu = [[Menu alloc] init];

            if (!sharedMenu.view) {
                sharedMenu = nil;
                return;
            }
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
            [window bringSubviewToFront:sharedMenu.view];
        }
    });
}

- (instancetype)init {
    self = [super init];

    if (self) {
        _device = MTLCreateSystemDefaultDevice();

        if (!_device) {
            NSLog(@"[Menu] Metal device unavailable");
            return self;
        }

        _commandQueue = [_device newCommandQueue];

        if (!_commandQueue) {
            NSLog(@"[Menu] Metal command queue unavailable");
            return self;
        }

        if (!g_imguiContext) {
            IMGUI_CHECKVERSION();

            g_imguiContext = ImGui::CreateContext();

            if (!g_imguiContext) {
                NSLog(@"[Menu] ImGui context creation failed");
                return self;
            }

            ImGui::SetCurrentContext(g_imguiContext);

            ImGui::StyleColorsDark();
            ApplyMenuStyle();

            g_imguiInitialized = true;
        }

        ImGui::SetCurrentContext(g_imguiContext);

        if (!g_metalInitialized) {
            g_metalInitialized =
                ImGui_ImplMetal_Init(_device);

            if (!g_metalInitialized) {
                NSLog(@"[Menu] Metal backend initialization failed");
            }
        }
    }

    return self;
}

- (void)loadView {
    CGRect frame = UIScreen.mainScreen.bounds;

    self.metalView =
        [[ImGuiMetalView alloc]
            initWithFrame:frame
                   device:self.device];

    self.metalView.backgroundColor = UIColor.clearColor;
    self.metalView.clearColor =
        MTLClearColorMake(0.0, 0.0, 0.0, 0.0);

    self.metalView.opaque = NO;
    self.metalView.userInteractionEnabled = YES;

    self.metalView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;

    self.metalView.delegate = self;
    self.metalView.paused = NO;
    self.metalView.enableSetNeedsDisplay = NO;
    self.metalView.preferredFramesPerSecond = 60;

    self.view = self.metalView;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    self.metalView.frame = self.view.bounds;
}

- (void)mtkView:(MTKView *)view
drawableSizeWillChange:(CGSize)size {
    if (!g_imguiInitialized || !g_imguiContext) return;

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();

    io.DisplaySize = ImVec2(
        (float)view.bounds.size.width,
        (float)view.bounds.size.height
    );

    io.DisplayFramebufferScale = ImVec2(
        (float)view.contentScaleFactor,
        (float)view.contentScaleFactor
    );
}

- (void)drawInMTKView:(MTKView *)view {
    @autoreleasepool {

        if (!g_imguiInitialized ||
            !g_metalInitialized ||
            !g_imguiContext ||
            !self.commandQueue) {
            return;
        }

        ImGui::SetCurrentContext(g_imguiContext);

        MTLRenderPassDescriptor *renderPass =
            view.currentRenderPassDescriptor;

        id<CAMetalDrawable> drawable =
            view.currentDrawable;

        if (!renderPass || !drawable) return;

        id<MTLCommandBuffer> commandBuffer =
            [self.commandQueue commandBuffer];

        if (!commandBuffer) return;

        ImGui_ImplMetal_NewFrame(renderPass);

        ImGuiIO& io = ImGui::GetIO();

        io.DisplaySize = ImVec2(
            (float)view.bounds.size.width,
            (float)view.bounds.size.height
        );

        io.DisplayFramebufferScale = ImVec2(
            (float)view.contentScaleFactor,
            (float)view.contentScaleFactor
        );

        io.DeltaTime = 1.0f / 60.0f;

        ImGui::NewFrame();

        // ---------- BACKGROUND ----------

        ImDrawList *background =
            ImGui::GetBackgroundDrawList();

        float time = (float)ImGui::GetTime();

        for (int i = 0; i < 4; i++) {
            float x =
                fmodf(time * (20.0f + i * 8.0f) +
                      i * 95.0f,
                      io.DisplaySize.x + 100.0f);

            background->AddCircleFilled(
                ImVec2(x, 60.0f + i * 90.0f),
                2.0f + i,
                IM_COL32(160, 90, 255, 45)
            );
        }

        // ---------- MAIN WINDOW ----------

        float width =
            fminf(350.0f, io.DisplaySize.x - 24.0f);

        float height =
            fminf(440.0f, io.DisplaySize.y - 30.0f);

        ImGui::SetNextWindowSize(
            ImVec2(width, height),
            ImGuiCond_Always
        );

        ImGui::SetNextWindowPos(
            ImVec2(
                (io.DisplaySize.x - width) * 0.5f,
                (io.DisplaySize.y - height) * 0.5f
            ),
            ImGuiCond_Always
        );

        ImGui::PushStyleVar(
            ImGuiStyleVar_WindowRounding,
            16.0f
        );

        ImGui::PushStyleVar(
            ImGuiStyleVar_WindowBorderSize,
            1.0f
        );

        ImGui::Begin(
            "NOVA CONTROL",
            nullptr,
            ImGuiWindowFlags_NoResize |
            ImGuiWindowFlags_NoCollapse |
            ImGuiWindowFlags_NoScrollbar |
            ImGuiWindowFlags_NoTitleBar
        );

        DrawHeader();
        DrawTabs();

        if (selectedTab == 0) {
            DrawVisualsTab();
        } else if (selectedTab == 1) {
            DrawAimTab();
        } else {
            DrawSystemTab();
        }

        ImGui::Spacing();

        ImGui::TextDisabled(
            "NOVA  |  LOCAL UI BUILD"
        );

        ImGui::End();

        ImGui::PopStyleVar(2);

        // ---------- FOV PREVIEW ----------

        if (show_aim && show_fov) {
            background->AddCircle(
                ImVec2(
                    io.DisplaySize.x * 0.5f,
                    io.DisplaySize.y * 0.5f
                ),
                fov_radius,
                IM_COL32(160, 90, 255, 210),
                64,
                2.0f
            );
        }

        ImGui::Render();

        id<MTLRenderCommandEncoder> encoder =
            [commandBuffer
                renderCommandEncoderWithDescriptor:renderPass];

        if (!encoder) {
            [commandBuffer commit];
            return;
        }

        ImGui_ImplMetal_RenderDrawData(
            ImGui::GetDrawData(),
            commandBuffer,
            encoder
        );

        [encoder endEncoding];

        [commandBuffer presentDrawable:drawable];
        [commandBuffer commit];
    }
}

@end

// ---------- PUBLIC ENTRY POINT ----------

void setupMenu(void) {
    [Menu showMenu:nil];
}
