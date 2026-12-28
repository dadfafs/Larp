
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>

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

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) MTKView *metalView;

@end

@implementation Menu

static bool show_wh = false;
static bool show_aim = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = false;

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{
        static Menu *menu = nil;

        if (menu == nil) {
            menu = [[Menu alloc] init];
        }

        if (menu.view.superview == nil) {
            UIViewController *root = UIApplication.sharedApplication.keyWindow.rootViewController;

            if (root == nil) {
                return;
            }

            UIViewController *top = root;
            while (top.presentedViewController != nil) {
                top = top.presentedViewController;
            }

            [top presentViewController:menu animated:NO completion:nil];
        }
    });
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;

    self.device = MTLCreateSystemDefaultDevice();

    if (self.device == nil) {
        return;
    }

    self.commandQueue = [self.device newCommandQueue];

    if (self.commandQueue == nil) {
        return;
    }

    self.metalView = [[MTKView alloc] initWithFrame:self.view.bounds
                                            device:self.device];

    self.metalView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;

    self.metalView.backgroundColor = UIColor.clearColor;
    self.metalView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    self.metalView.opaque = NO;
    self.metalView.delegate = self;
    self.metalView.enableSetNeedsDisplay = NO;
    self.metalView.paused = NO;
    self.metalView.preferredFramesPerSecond = 60;

    [self.view addSubview:self.metalView];

    ImGui::CreateContext();
    ImGui::StyleColorsDark();

    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(self.view.bounds.size.width,
                            self.view.bounds.size.height);

    ImGui_ImplMetal_Init(self.device);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    self.metalView.frame = self.view.bounds;
}

- (void)mtkView:(MTKView *)view
drawableSizeWillChange:(CGSize)size {
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(size.width, size.height);
}

- (void)drawInMTKView:(MTKView *)view {

    @autoreleasepool {

        id<MTLCommandBuffer> commandBuffer =
            [self.commandQueue commandBuffer];

        MTLRenderPassDescriptor *renderPassDescriptor =
            view.currentRenderPassDescriptor;

        if (commandBuffer == nil || renderPassDescriptor == nil) {
            return;
        }

        id<MTLRenderCommandEncoder> renderEncoder =
            [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];

        if (renderEncoder == nil) {
            return;
        }

        ImGui_ImplMetal_NewFrame(renderPassDescriptor);

        ImGuiIO& io = ImGui::GetIO();

        io.DisplaySize = ImVec2(view.bounds.size.width,
                                view.bounds.size.height);

        ImGui::NewFrame();

        ImVec4 purple = ImVec4(0.65f, 0.3f, 1.0f, 1.0f);

        ImGui::SetNextWindowSize(ImVec2(300, 390), ImGuiCond_FirstUseEver);
        ImGui::SetNextWindowPos(
            ImVec2(io.DisplaySize.x / 2 - 150,
                   io.DisplaySize.y / 2 - 195),
            ImGuiCond_FirstUseEver
        );

        ImGui::Begin(
            "Standoff 2 Private",
            &isMenuOpen,
            ImGuiWindowFlags_NoCollapse
        );

        ImDrawList* drawList = ImGui::GetWindowDrawList();
        ImVec2 p = ImGui::GetWindowPos();
        ImVec2 size = ImGui::GetWindowSize();
        float animTime = ImGui::GetTime();

        for (int i = 0; i < 3; i++) {
            float offset = animTime * 1.5f + i * 1.0f;

            ImVec2 prevPoint = ImVec2(
                p.x,
                p.y + size.y * 0.8f + sin(offset) * 15
            );

            for (float x = 0; x <= size.x; x += 5.0f) {
                float y = p.y + size.y * 0.8f
                    + sin(x * 0.03f + offset) * 15
                    + (i * 10);

                ImVec2 currentPoint = ImVec2(p.x + x, y);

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
        ImGui::Indent(10.0f);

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
                    &fov_radius,
                    10.0f,
                    100.0f,
                    "%.0f px"
                );

                ImGui::SliderFloat(
                    "FOV Radius",
                    &fov_radius,
                    10.0f,
                    200.0f,
                    "%.0f px"
                );

                ImGui::Checkbox("Show FOV", &show_fov);
            }
        }

        BOOL initialized = g_EngineState.initialized;
        BOOL setupCompleted = g_EngineState.setupCompleted;
        int failed = g_EngineState.failed;

        char errorBuf[512] = {0};

        strncpy(
            errorBuf,
            g_EngineState.error,
            sizeof(errorBuf) - 1
        );

        if (failed > 0) {
            ImGui::Separator();

            ImGui::TextColored(
                ImVec4(1.0f, 0.3f, 0.3f, 1.0f),
                "Hook errors: %d",
                failed
            );

            ImGui::TextWrapped(
                "%s",
                errorBuf[0]
                    ? errorBuf
                    : "Hook failed; details unavailable."
            );

            if (!setupCompleted) {
                ImGui::TextDisabled(
                    "Hook setup still running..."
                );
            }
        }

        ImGui::Unindent(10.0f);

        {
            ImVec2 pos = ImVec2(
                p.x + size.x - 20,
                p.y + 20
            );

            ImU32 color = initialized
                ? IM_COL32(0, 255, 0, 255)
                : IM_COL32(255, 0, 0, 255);

            drawList->AddCircleFilled(pos, 6.0f, color);
        }

        ImGui::End();

        if (show_aim && show_fov) {
            ImDrawList* bgDrawList = ImGui::GetBackgroundDrawList();

            ImVec2 center = ImVec2(
                io.DisplaySize.x / 2,
                io.DisplaySize.y / 2
            );

            bgDrawList->AddCircle(
                center,
                fov_radius,
                IM_COL32(153, 51, 255, 255),
                64,
                2.0f
            );
        }

        if (show_wh) {
            ImDrawList* bg = ImGui::GetBackgroundDrawList();

            ImVec2 center = ImVec2(
                io.DisplaySize.x / 2,
                io.DisplaySize.y / 2
            );

            bg->AddCircleFilled(
                center,
                5.0f,
                IM_COL32(0, 255, 0, 255)
            );
        }

        if (show_silent) {
            // Игровая логика здесь не реализована.
        }

        ImGui::Render();

        ImDrawData* drawData = ImGui::GetDrawData();

        ImGui_ImplMetal_RenderDrawData(
            drawData,
            commandBuffer,
            renderEncoder
        );

        [renderEncoder endEncoding];

        MTLDrawable drawable = view.currentDrawable;

        if (drawable != nil) {
            [commandBuffer presentDrawable:drawable];
        }

        [commandBuffer commit];
    }
}

- (void)dealloc {
    ImGui_ImplMetal_Shutdown();
    ImGui::DestroyContext();
}

void setupMenu(void) {
    [Menu showMenu:nil];
}

@end
