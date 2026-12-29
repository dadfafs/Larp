// ============================================================
// Menu.mm
// ============================================================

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

// ============================================================
// ENGINE STATE
// ============================================================

extern struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState;

// ============================================================
// MENU STATE
// ============================================================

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

// ============================================================
// COLORS
// ============================================================

static ImVec4 ColorPurple() {
    return ImVec4(0.62f, 0.34f, 1.0f, 1.0f);
}

static ImVec4 ColorText() {
    return ImVec4(0.94f, 0.93f, 0.98f, 1.0f);
}

static ImVec4 ColorMuted() {
    return ImVec4(0.48f, 0.48f, 0.57f, 1.0f);
}

// ============================================================
// STYLE
// ============================================================

static void ApplyMenuStyle() {
    ImGuiStyle& s = ImGui::GetStyle();

    s.WindowRounding = 18.0f;
    s.ChildRounding = 12.0f;
    s.FrameRounding = 9.0f;
    s.PopupRounding = 10.0f;
    s.ScrollbarRounding = 8.0f;
    s.GrabRounding = 9.0f;

    s.WindowBorderSize = 1.0f;
    s.FrameBorderSize = 0.0f;

    s.WindowPadding = ImVec2(18.0f, 17.0f);
    s.FramePadding = ImVec2(11.0f, 9.0f);
    s.ItemSpacing = ImVec2(10.0f, 12.0f);
    s.ItemInnerSpacing = ImVec2(8.0f, 7.0f);

    s.Colors[ImGuiCol_WindowBg] =
        ImVec4(0.045f, 0.047f, 0.065f, 0.98f);

    s.Colors[ImGuiCol_ChildBg] =
        ImVec4(0.075f, 0.078f, 0.105f, 1.0f);

    s.Colors[ImGuiCol_Border] =
        ImVec4(0.17f, 0.15f, 0.23f, 1.0f);

    s.Colors[ImGuiCol_Text] = ColorText();
    s.Colors[ImGuiCol_TextDisabled] = ColorMuted();

    s.Colors[ImGuiCol_FrameBg] =
        ImVec4(0.105f, 0.105f, 0.145f, 1.0f);

    s.Colors[ImGuiCol_FrameBgHovered] =
        ImVec4(0.16f, 0.13f, 0.22f, 1.0f);

    s.Colors[ImGuiCol_FrameBgActive] =
        ImVec4(0.21f, 0.16f, 0.30f, 1.0f);

    s.Colors[ImGuiCol_CheckMark] = ColorPurple();
    s.Colors[ImGuiCol_SliderGrab] = ColorPurple();

    s.Colors[ImGuiCol_SliderGrabActive] =
        ImVec4(0.78f, 0.57f, 1.0f, 1.0f);

    s.Colors[ImGuiCol_Button] =
        ImVec4(0.11f, 0.10f, 0.16f, 1.0f);

    s.Colors[ImGuiCol_ButtonHovered] =
        ImVec4(0.20f, 0.15f, 0.29f, 1.0f);

    s.Colors[ImGuiCol_ButtonActive] =
        ImVec4(0.30f, 0.20f, 0.43f, 1.0f);

    s.Colors[ImGuiCol_Header] =
        ImVec4(0.15f, 0.12f, 0.21f, 1.0f);

    s.Colors[ImGuiCol_HeaderHovered] =
        ImVec4(0.23f, 0.17f, 0.32f, 1.0f);

    s.Colors[ImGuiCol_HeaderActive] =
        ImVec4(0.30f, 0.20f, 0.43f, 1.0f);

    s.Colors[ImGuiCol_Separator] =
        ImVec4(0.18f, 0.16f, 0.23f, 1.0f);
}

// ============================================================
// UI HELPERS
// ============================================================

static void DrawHeader() {
    ImGuiIO& io = ImGui::GetIO();

    ImGui::TextColored(ColorPurple(), "NOVA");
    ImGui::SameLine();
    ImGui::TextDisabled("/ CONTROL");

    // Пульсирующий индикатор состояния движка — реально отражает
    // g_EngineState.initialized, а не декоративная точка.
    ImGui::SameLine();

    float avail = ImGui::GetWindowContentRegionMax().x;
    ImGui::SetCursorPosX(avail - 14.0f);

    const bool up = g_EngineState.initialized;
    const float pulse = (sinf((float)ImGui::GetTime() * 4.0f) + 1.0f) * 0.5f;

    ImVec4 dotColor = up
        ? ImVec4(0.30f + 0.10f * pulse, 0.85f + 0.10f * pulse, 0.55f, 1.0f)
        : ImVec4(0.55f, 0.20f + 0.05f * pulse, 0.20f, 1.0f);

    ImDrawList *dl = ImGui::GetWindowDrawList();
    ImVec2 cursor = ImGui::GetCursorScreenPos();
    ImVec2 center = ImVec2(cursor.x + 5.0f, cursor.y + 7.0f);

    dl->AddCircleFilled(
        center,
        up ? (3.0f + pulse * 1.2f) : 3.0f,
        ImGui::ColorConvertFloat4ToU32(dotColor)
    );

    ImGui::Dummy(ImVec2(10.0f, 14.0f));

    (void)io;

    ImGui::Spacing();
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

    ImGui::TextUnformatted(label);

    if (description && description[0]) {
        ImGui::TextDisabled("%s", description);
    }

    ImGui::EndGroup();

    ImGui::SameLine();

    float right = ImGui::GetWindowContentRegionMax().x;
    ImGui::SetCursorPosX(right - 32.0f);

    ImGui::Checkbox("##toggle", value);

    ImGui::Spacing();
    ImGui::Separator();

    ImGui::PopID();
}

static void DrawTabs() {
    const char *tabs[] = {
        "VISUALS",
        "AIM",
        "SYSTEM"
    };

    static ImVec2 tabMin[3];
    static ImVec2 tabMax[3];

    // Плавно скользящая подсветка под активным табом.
    static float indicatorX = -1.0f;
    static float indicatorW = 0.0f;

    const float spacing = ImGui::GetStyle().ItemSpacing.x;
    const float width =
        (ImGui::GetContentRegionAvail().x - spacing * 2.0f) / 3.0f;

    for (int i = 0; i < 3; i++) {
        if (i > 0) {
            ImGui::SameLine();
        }

        const bool active = (selectedTab == i);

        if (active) {
            ImGui::PushStyleColor(
                ImGuiCol_Button,
                ColorPurple()
            );

            ImGui::PushStyleColor(
                ImGuiCol_ButtonHovered,
                ImVec4(0.70f, 0.43f, 1.0f, 1.0f)
            );

            ImGui::PushStyleColor(
                ImGuiCol_ButtonActive,
                ImVec4(0.52f, 0.27f, 0.85f, 1.0f)
            );
        }

        const bool clicked = ImGui::Button(
            tabs[i],
            ImVec2(width, 37.0f)
        );

        tabMin[i] = ImGui::GetItemRectMin();
        tabMax[i] = ImGui::GetItemRectMax();

        if (active) {
            ImGui::PopStyleColor(3);
        }

        if (clicked) {
            selectedTab = i;
        }
    }

    const float targetX = tabMin[selectedTab].x;
    const float targetW = tabMax[selectedTab].x - tabMin[selectedTab].x;

    if (indicatorX < 0.0f) {
        indicatorX = targetX;
        indicatorW = targetW;
    } else {
        indicatorX += (targetX - indicatorX) * 0.35f;
        indicatorW += (targetW - indicatorW) * 0.35f;
    }

    ImDrawList *dl = ImGui::GetWindowDrawList();
    float barY = tabMax[0].y + 4.0f;

    dl->AddRectFilled(
        ImVec2(indicatorX, barY),
        ImVec2(indicatorX + indicatorW, barY + 2.5f),
        ImGui::ColorConvertFloat4ToU32(ColorPurple()),
        1.5f
    );

    ImGui::Spacing();
    ImGui::Spacing();
}

// ============================================================
// VISUALS TAB
// ============================================================

static void DrawVisualsTab() {
    DrawToggle(
        "Wallhack",
        &show_wh,
        "Visual option"
    );
}

// ============================================================
// AIM TAB
// ============================================================

static void DrawAimTab() {
    DrawToggle(
        "Aimbot",
        &show_aim,
        nullptr
    );

    if (!show_aim) {
        ImGui::TextDisabled(
            "Enable Aimbot to view aim settings."
        );
        return;
    }

    ImGui::Spacing();

    ImGui::TextDisabled("AIM CONFIGURATION");

    ImGui::SetNextItemWidth(-1.0f);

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

    ImGui::TextDisabled("FIELD OF VIEW");

    ImGui::SetNextItemWidth(-1.0f);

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
}

// ============================================================
// SYSTEM TAB
// ============================================================

static void DrawSystemTab() {
    ImGui::TextDisabled("INTERFACE");
    ImGui::Text("ImGui + Metal");

    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    ImGui::TextDisabled("STATUS");

    const bool initialized = g_EngineState.initialized;
    const bool completed = g_EngineState.setupCompleted;

    const ImVec4 statusColor =
        initialized
            ? ImVec4(0.30f, 0.90f, 0.55f, 1.0f)
            : ImVec4(1.0f, 0.55f, 0.40f, 1.0f);

    const char *statusText =
        initialized
            ? "INITIALIZED"
            : (completed ? "UI ONLY" : "WAITING");

    ImGui::TextColored(
        statusColor,
        "%s",
        statusText
    );

    ImGui::Spacing();

    ImGui::TextDisabled(
        "Attempts: %d",
        g_EngineState.attempted
    );

    ImGui::TextDisabled(
        "Failed: %d",
        g_EngineState.failed
    );

    if (g_EngineState.failed > 0 ||
        (completed && !initialized && g_EngineState.error[0])) {

        ImGui::Spacing();
        ImGui::Separator();
        ImGui::Spacing();

        ImGui::TextColored(
            ImVec4(1.0f, 0.45f, 0.45f, 1.0f),
            "DIAGNOSTICS"
        );

        ImGui::TextWrapped(
            "%s",
            g_EngineState.error[0]
                ? g_EngineState.error
                : "No additional information"
        );
    }
}

// ============================================================
// METAL VIEW
// ============================================================

@interface ImGuiMetalView : MTKView
@end

@implementation ImGuiMetalView

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) {
        return;
    }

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

    if (!g_imguiInitialized || !g_imguiContext) {
        return;
    }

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

    if (!g_imguiInitialized || !g_imguiContext) {
        return;
    }

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];

    if (!g_imguiInitialized || !g_imguiContext) {
        return;
    }

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}

@end

// ============================================================
// MENU CLASS
// ============================================================

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) ImGuiMetalView *metalView;

@end

@implementation Menu

// ------------------------------------------------------------
// SHOW / HIDE
// ------------------------------------------------------------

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
            window = UIApplication.sharedApplication.windows.firstObject;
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

        // Закрыто — останавливаем рендер-луп MTKView полностью,
        // а не просто прячем картинку. Без этого Metal гонит
        // кадры вхолостую 60 раз в секунду всё время жизни тюка.
        sharedMenu.metalView.paused = !isMenuOpen;

        if (isMenuOpen) {
            [window bringSubviewToFront:sharedMenu.view];
        }
    });
}

// ------------------------------------------------------------
// INIT
// ------------------------------------------------------------

- (instancetype)init {
    self = [super init];

    if (!self) {
        return nil;
    }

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

    return self;
}

// ------------------------------------------------------------
// VIEW
// ------------------------------------------------------------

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

    // Начинаем на паузе — showMenu: сам включит рендер при
    // первом реальном открытии, а не до него.
    self.metalView.paused = YES;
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

// ------------------------------------------------------------
// DRAWABLE SIZE
// ------------------------------------------------------------

- (void)mtkView:(MTKView *)view
drawableSizeWillChange:(CGSize)size {
    if (!g_imguiInitialized || !g_imguiContext) {
        return;
    }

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

// ------------------------------------------------------------
// RENDER
// ------------------------------------------------------------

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

        if (!renderPass || !drawable) {
            return;
        }

        id<MTLCommandBuffer> commandBuffer =
            [self.commandQueue commandBuffer];

        if (!commandBuffer) {
            return;
        }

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

        ImDrawList *background =
            ImGui::GetBackgroundDrawList();

        // ----------------------------------------------------
        // WINDOW SIZE
        // ----------------------------------------------------

        float width =
            fminf(340.0f, io.DisplaySize.x - 24.0f);

        float height =
            fminf(390.0f, io.DisplaySize.y - 30.0f);

        if (width < 250.0f) width = 250.0f;
        if (height < 250.0f) height = 250.0f;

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
            18.0f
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

        ImGui::End();

        ImGui::PopStyleVar(2);

        // ----------------------------------------------------
        // FOV PREVIEW
        // ----------------------------------------------------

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

// ============================================================
// PUBLIC ENTRY POINT
// ============================================================

void setupMenu(void) {
    [Menu showMenu:nil];
}
