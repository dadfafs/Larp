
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

extern struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState;

// ---------- СОСТОЯНИЕ МЕНЮ ----------

static bool show_wh = false;
static bool show_aim = false;
static bool show_silent = false;
static bool show_fov = true;

static float fov_radius = 50.0f;
static float aim_radius = 100.0f;

static bool isMenuOpen = true;
static bool g_imguiInitialized = false;
static bool g_metalBackendInitialized = false;

static ImGuiContext *g_imguiContext = nullptr;

// ---------- MTK VIEW ----------

@interface ImGuiMetalView : MTKView
@end

@implementation ImGuiMetalView

- (void)updateIOWithTouches:(NSSet<UITouch *> *)touches
                      down:(BOOL)down {
    if (!g_imguiInitialized || !g_imguiContext) return;

    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint point = [touch locationInView:self];

    ImGui::SetCurrentContext(g_imguiContext);

    ImGuiIO& io = ImGui::GetIO();

    io.AddMousePosEvent((float)point.x, (float)point.y);
    io.AddMouseButtonEvent(0, down);
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    [self updateIOWithTouches:touches down:YES];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesMoved:touches withEvent:event];
    [self updateIOWithTouches:touches down:YES];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    [super touchesEnded:touches withEvent:event];
    [self updateIOWithTouches:touches down:NO];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    [super touchesCancelled:touches withEvent:event];
    [self updateIOWithTouches:touches down:NO];
}

@end

// ---------- MENU ----------

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) ImGuiMetalView *metalView;

@end

@implementation Menu

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{

        static Menu *menu = nil;

        if (!menu) {
            menu = [[Menu alloc] init];
        }

        UIWindow *window = nil;

        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (scene.activationState != UISceneActivationStateForegroundActive)
                continue;

            if (![scene isKindOfClass:[UIWindowScene class]])
                continue;

            for (UIWindow *candidate in ((UIWindowScene *)scene).windows) {
                if (candidate.isKeyWindow) {
                    window = candidate;
                    break;
                }
            }

            if (window) break;
        }

        if (!window) return;

        if (menu.presentingViewController) {
            isMenuOpen = true;
            return;
        }

        UIViewController *top = window.rootViewController;

        while (top.presentedViewController) {
            top = top.presentedViewController;
        }

        isMenuOpen = true;

        [top presentViewController:menu
                          animated:NO
                        completion:nil];
    });
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;

    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;

    self.device = MTLCreateSystemDefaultDevice();

    if (!self.device) {
        NSLog(@"[Menu] Metal device unavailable");
        return;
    }

    self.commandQueue = [self.device newCommandQueue];

    if (!self.commandQueue) {
        NSLog(@"[Menu] Metal command queue unavailable");
        return;
    }

    self.metalView = [[ImGuiMetalView alloc]
        initWithFrame:self.view.bounds
               device:self.device];

    self.metalView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;

    self.metalView.backgroundColor = UIColor.clearColor;
    self.metalView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    self.metalView.opaque = NO;
    self.metalView.delegate = self;
    self.metalView.paused = NO;
    self.metalView.enableSetNeedsDisplay = NO;
    self.metalView.preferredFramesPerSecond = 60;
    self.metalView.multipleTouchEnabled = NO;

    [self.view addSubview:self.metalView];

    if (!g_imguiContext) {
        IMGUI_CHECKVERSION();

        g_imguiContext = ImGui::CreateContext();

        if (!g_imguiContext) {
            NSLog(@"[Menu] ImGui context creation failed");
            return;
        }
    }

    ImGui::SetCurrentContext(g_imguiContext);

    if (!g_imguiInitialized) {
        ImGui::StyleColorsDark();

        ImGuiIO& io = ImGui::GetIO();
        io.ConfigFlags |= ImGuiConfigFlags_NavEnableKeyboard;

        g_imguiInitialized = true;
    }

    if (!g_metalBackendInitialized) {
        g_metalBackendInitialized = ImGui_ImplMetal_Init(self.device);

        if (!g_metalBackendInitialized) {
            NSLog(@"[Menu] ImGui Metal initialization failed");
            return;
        }
    }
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
            !g_metalBackendInitialized ||
            !g_imguiContext ||
            !self.commandQueue) {
            return;
        }

        ImGui::SetCurrentContext(g_imguiContext);

        MTLRenderPassDescriptor *pass =
            view.currentRenderPassDescriptor;

        id<CAMetalDrawable> drawable =
            view.currentDrawable;

        if (!pass || !drawable) return;

        id<MTLCommandBuffer> commandBuffer =
            [self.commandQueue commandBuffer];

        if (!commandBuffer) return;

        ImGui_ImplMetal_NewFrame(pass);

        ImGuiIO& io = ImGui::GetIO();

        io.DisplaySize = ImVec2(
            (float)view.bounds.size.width,
            (float)view.bounds.size.height
        );

        io.DisplayFramebufferScale = ImVec2(
            (float)view.contentScaleFactor,
            (float)view.contentScaleFactor
        );

        ImGui::NewFrame();

        ImVec4 purple = ImVec4(
            0.65f, 0.30f, 1.0f, 1.0f
        );

        ImGui::SetNextWindowSize(
            ImVec2(300.0f, 390.0f),
            ImGuiCond_FirstUseEver
        );

        ImGui::SetNextWindowPos(
            ImVec2(
                io.DisplaySize.x * 0.5f - 150.0f,
                io.DisplaySize.y * 0.5f - 195.0f
            ),
            ImGuiCond_FirstUseEver
        );

        if (ImGui::Begin(
            "Standoff 2 Private",
            &isMenuOpen,
            ImGuiWindowFlags_NoCollapse
        )) {

            ImDrawList* drawList = ImGui::GetWindowDrawList();

            ImVec2 p = ImGui::GetWindowPos();
            ImVec2 windowSize = ImGui::GetWindowSize();

            float animTime = (float)ImGui::GetTime();

            for (int i = 0; i < 3; i++) {
                float offset = animTime * 1.5f + (float)i;

                ImVec2 prevPoint(
                    p.x,
                    p.y + windowSize.y * 0.8f +
                    sinf(offset) * 15.0f
                );

                for (float x = 0; x <= windowSize.x; x += 5.0f) {

                    float y =
                        p.y + windowSize.y * 0.8f +
                        sinf(x * 0.03f + offset) * 15.0f +
                        (float)(i * 10);

                    ImVec2 currentPoint(p.x + x, y);

                    drawList->AddLine(
                        prevPoint,
                        currentPoint,
                        IM_COL32(150, 50, 255, 80),
                        2.0f
                    );

                    prevPoint = currentPoint;
                }
            }

            ImGui::Dummy(ImVec2(0, 5));
            ImGui::Indent(10);

            ImGui::TextColored(purple, "Standoff 2 Private");
            ImGui::Separator();

            ImGui::Checkbox("Wallhack", &show_wh);
            ImGui::Checkbox("Aimbot", &show_aim);

            if (show_aim) {

                ImGui::Checkbox("Skeleton (Wallhack)", &show_wh);
                ImGui::Checkbox("Silent Aim", &show_silent);

                if (show_silent) {

                    ImGui::SetNextItemWidth(110);

                    ImGui::SliderFloat(
                        "Radius",
                        &aim_radius,
                        10,
                        100,
                        "%.0f px"
                    );

                    ImGui::SetNextItemWidth(110);

                    ImGui::SliderFloat(
                        "FOV Radius",
                        &fov_radius,
                        10,
                        200,
                        "%.0f px"
                    );

                    ImGui::Checkbox("Show FOV", &show_fov);
                }
            }

            // ---------- ДИАГНОСТИКА ----------

            int failed = g_EngineState.failed;
            int attempted = g_EngineState.attempted;

            BOOL initialized = g_EngineState.initialized;
            BOOL completed = g_EngineState.setupCompleted;

            char errorBuf[512] = {0};

            strncpy(
                errorBuf,
                g_EngineState.error,
                sizeof(errorBuf) - 1
            );

            if (completed && !initialized) {

                ImGui::Separator();

                ImGui::TextColored(
                    ImVec4(1, 0.3f, 0.3f, 1),
                    "Engine not initialized"
                );

                ImGui::Text(
                    "Attempts: %d | Failed: %d",
                    attempted,
                    failed
                );

                ImGui::TextWrapped(
                    "%s",
                    errorBuf[0]
                        ? errorBuf
                        : "Initialization incomplete"
                );

            } else if (failed > 0) {

                ImGui::Separator();

                ImGui::TextColored(
                    ImVec4(1, 0.3f, 0.3f, 1),
                    "Handler errors: %d",
                    failed
                );

                ImGui::TextWrapped(
                    "%s",
                    errorBuf[0]
                        ? errorBuf
                        : "Handler failed; details unavailable."
                );

            } else if (initialized) {

                ImGui::Separator();

                ImGui::TextColored(
                    ImVec4(0.3f, 1.0f, 0.3f, 1),
                    "Engine initialized"
                );
            }

            ImGui::Unindent(10);

            ImVec2 indicatorPos(
                p.x + windowSize.x - 20,
                p.y + 20
            );

            ImU32 indicatorColor =
                initialized
                    ? IM_COL32(0, 255, 0, 255)
                    : IM_COL32(255, 0, 0, 255);

            drawList->AddCircleFilled(
                indicatorPos,
                6,
                indicatorColor
            );
        }

        ImGui::End();

        if (show_aim && show_fov) {

            ImDrawList* bgDrawList =
                ImGui::GetBackgroundDrawList();

            ImVec2 center(
                io.DisplaySize.x * 0.5f,
                io.DisplaySize.y * 0.5f
            );

            bgDrawList->AddCircle(
                center,
                fov_radius,
                IM_COL32(153, 51, 255, 255),
                64,
                2
            );
        }

        if (show_wh) {

            ImDrawList* bg = ImGui::GetBackgroundDrawList();

            ImVec2 center(
                io.DisplaySize.x * 0.5f,
                io.DisplaySize.y * 0.5f
            );

            bg->AddCircleFilled(
                center,
                5,
                IM_COL32(0, 255, 0, 255)
            );
        }

        ImGui::Render();

        id<MTLRenderCommandEncoder> renderEncoder =
            [commandBuffer renderCommandEncoderWithDescriptor:pass];

        if (!renderEncoder) return;

        ImGui_ImplMetal_RenderDrawData(
            ImGui::GetDrawData(),
            commandBuffer,
            renderEncoder
        );

        [renderEncoder endEncoding];

        [commandBuffer presentDrawable:drawable];

        [commandBuffer commit];

        // ---------- ЗАКРЫТИЕ МЕНЮ ----------

        if (!isMenuOpen && self.presentingViewController) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self dismissViewControllerAnimated:NO completion:^{
                    isMenuOpen = true;
                }];
            });
        }
    }
}

@end

// ---------- ОТКРЫТИЕ МЕНЮ ----------

void setupMenu(void) {
    [Menu showMenu:nil];
}
