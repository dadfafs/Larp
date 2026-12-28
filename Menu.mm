// Menu.mm
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>

#import "Menu.h"
#import "imgui.h"
#import "imgui_impl_metal.h"

#include <math.h>
#include <string.h>

// Внешнее состояние из Tweak.xm
extern struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState;

// Состояние элементов меню
static bool show_wh = false;
static bool show_aim = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = true;
static bool g_imguiInitialized = false;

// ---------- ТАЧ-ВВОД ----------
// MTKView сам по себе не кормит ImGui IO. Этот сабкласс — единственное,
// что делает кнопки/слайдеры кликабельными.
@interface ImGuiMetalView : MTKView
@end

@implementation ImGuiMetalView

- (void)updateIOWithTouches:(NSSet<UITouch *> *)touches down:(BOOL)down {
    UITouch *touch = touches.anyObject;
    if (!touch) return;

    CGPoint p = [touch locationInView:self];
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2((float)p.x, (float)p.y);
    io.MouseDown[0] = down;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIOWithTouches:touches down:YES];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIOWithTouches:touches down:YES];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIOWithTouches:touches down:NO];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self updateIOWithTouches:touches down:NO];
}

@end

@interface Menu () <MTKViewDelegate>
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@property (nonatomic, strong) ImGuiMetalView *metalView;
@end

@implementation Menu

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{
        static Menu *menu = nil;
        if (menu == nil) {
            menu = [[Menu alloc] init];
        }

        UIViewController *root =
            UIApplication.sharedApplication.keyWindow.rootViewController;
        if (root == nil) return;

        UIViewController *top = root;
        while (top.presentedViewController != nil) {
            top = top.presentedViewController;
        }

        if (menu.presentingViewController == nil) {
            [top presentViewController:menu animated:NO completion:nil];
        }
    });
}

- (void)loadView {
    self.view = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Меню — переиспользуемый singleton: сбрасываем p_open на каждое
    // новое открытие, иначе после закрытия крестиком следующий present
    // тут же сам себя задиссмиссит в первом же кадре.
    isMenuOpen = true;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = UIColor.clearColor;
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;

    self.device = MTLCreateSystemDefaultDevice();
    if (self.device == nil) return;

    self.commandQueue = [self.device newCommandQueue];
    if (self.commandQueue == nil) return;

    self.metalView = [[ImGuiMetalView alloc] initWithFrame:self.view.bounds
                                                     device:self.device];
    self.metalView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.metalView.backgroundColor = UIColor.clearColor;
    self.metalView.clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 0.0);
    self.metalView.opaque = NO;
    self.metalView.delegate = self;
    self.metalView.paused = NO;
    self.metalView.enableSetNeedsDisplay = NO;
    self.metalView.preferredFramesPerSecond = 60;
    self.metalView.multipleTouchEnabled = NO;
    [self.view addSubview:self.metalView];

    if (!g_imguiInitialized) {
        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGui::StyleColorsDark();
        ImGui_ImplMetal_Init(self.device);
        g_imguiInitialized = true;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.metalView.frame = self.view.bounds;
}

- (void)mtkView:(MTKView *)view
drawableSizeWillChange:(CGSize)size {
    // DisplaySize — в поинтах, не в пикселях drawableSize, иначе окно
    // будет в scale раз (2x/3x на retina) меньше относительно экрана.
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2((float)view.bounds.size.width,
                            (float)view.bounds.size.height);
    io.DisplayFramebufferScale = ImVec2((float)view.contentScaleFactor,
                                        (float)view.contentScaleFactor);
}

- (void)drawInMTKView:(MTKView *)view {
    @autoreleasepool {
        if (!g_imguiInitialized || self.commandQueue == nil) return;

        MTLRenderPassDescriptor *pass = view.currentRenderPassDescriptor;
        id<CAMetalDrawable> drawable = view.currentDrawable;
        if (pass == nil || drawable == nil) return;

        id<MTLCommandBuffer> commandBuffer =
            [self.commandQueue commandBuffer];
        if (commandBuffer == nil) return;

        id<MTLRenderCommandEncoder> renderEncoder =
            [commandBuffer renderCommandEncoderWithDescriptor:pass];
        if (renderEncoder == nil) return;

        ImGui_ImplMetal_NewFrame(pass);
        ImGuiIO& io = ImGui::GetIO();
        io.DisplaySize = ImVec2((float)view.bounds.size.width,
                                (float)view.bounds.size.height);
        io.DisplayFramebufferScale = ImVec2((float)view.contentScaleFactor,
                                            (float)view.contentScaleFactor);
        ImGui::NewFrame();

        ImVec4 purple = ImVec4(0.65f, 0.30f, 1.0f, 1.0f);

        ImGui::SetNextWindowSize(ImVec2(300.0f, 390.0f),
                                 ImGuiCond_FirstUseEver);
        ImGui::SetNextWindowPos(
            ImVec2(io.DisplaySize.x * 0.5f - 150.0f,
                   io.DisplaySize.y * 0.5f - 195.0f),
            ImGuiCond_FirstUseEver);

        ImGui::Begin("Standoff 2 Private", &isMenuOpen,
                     ImGuiWindowFlags_NoCollapse);

        ImDrawList* drawList = ImGui::GetWindowDrawList();
        ImVec2 p = ImGui::GetWindowPos();
        ImVec2 windowSize = ImGui::GetWindowSize();
        float animTime = (float)ImGui::GetTime();

        for (int i = 0; i < 3; i++) {
            float offset = animTime * 1.5f + (float)i;

            ImVec2 prevPoint(
                p.x,
                p.y + windowSize.y * 0.8f + sinf(offset) * 15.0f
            );

            for (float x = 0.0f; x <= windowSize.x; x += 5.0f) {
                float y = p.y + windowSize.y * 0.8f
                    + sinf(x * 0.03f + offset) * 15.0f
                    + (float)(i * 10);

                ImVec2 currentPoint(p.x + x, y);
                drawList->AddLine(prevPoint, currentPoint,
                                  IM_COL32(150, 50, 255, 80), 2.0f);
                prevPoint = currentPoint;
            }
        }

        ImGui::Dummy(ImVec2(0.0f, 5.0f));
        ImGui::Indent(10.0f);

        ImGui::TextColored(purple, "Standoff 2 Private");
        ImGui::Separator();
        ImGui::Checkbox("Wallhack", &show_wh);
        ImGui::Checkbox("Aimbot", &show_aim);

        if (show_aim) {
            ImGui::Checkbox("Skeleton (Wallhack)", &show_wh);
            ImGui::Checkbox("Silent Aim", &show_silent);

            if (show_silent) {
                ImGui::SetNextItemWidth(110.0f);
                ImGui::SliderFloat("Radius", &fov_radius,
                                   10.0f, 100.0f, "%.0f px");
                ImGui::SliderFloat("FOV Radius", &fov_radius,
                                   10.0f, 200.0f, "%.0f px");
                ImGui::Checkbox("Show FOV", &show_fov);
            }
        }

        BOOL initialized = g_EngineState.initialized;
        BOOL setupCompleted = g_EngineState.setupCompleted;
        int failed = g_EngineState.failed;
        char errorBuf[512] = {0};
        strncpy(errorBuf, g_EngineState.error, sizeof(errorBuf) - 1);

        if (failed > 0) {
            ImGui::Separator();
            ImGui::TextColored(ImVec4(1.0f, 0.3f, 0.3f, 1.0f),
                               "Hook errors: %d", failed);
            ImGui::TextWrapped("%s",
                errorBuf[0] ? errorBuf :
                "Hook failed; details unavailable.");
            if (!setupCompleted) {
                ImGui::TextDisabled("Hook setup still running...");
            }
        }

        ImGui::Unindent(10.0f);

        ImVec2 indicatorPos(p.x + windowSize.x - 20.0f, p.y + 20.0f);
        ImU32 indicatorColor = initialized
            ? IM_COL32(0, 255, 0, 255)
            : IM_COL32(255, 0, 0, 255);
        drawList->AddCircleFilled(indicatorPos, 6.0f, indicatorColor);

        ImGui::End();

        if (show_aim && show_fov) {
            ImDrawList* bgDrawList = ImGui::GetBackgroundDrawList();
            ImVec2 center(io.DisplaySize.x * 0.5f,
                          io.DisplaySize.y * 0.5f);
            bgDrawList->AddCircle(center, fov_radius,
                                  IM_COL32(153, 51, 255, 255),
                                  64, 2.0f);
        }

        if (show_wh) {
            ImDrawList* bg = ImGui::GetBackgroundDrawList();
            ImVec2 center(io.DisplaySize.x * 0.5f,
                          io.DisplaySize.y * 0.5f);
            bg->AddCircleFilled(center, 5.0f,
                                IM_COL32(0, 255, 0, 255));
        }

        if (show_silent) {
            // Игровая логика здесь не реализована.
        }

        ImGui::Render();
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(),
                                       commandBuffer, renderEncoder);

        [renderEncoder endEncoding];
        [commandBuffer presentDrawable:drawable];
        [commandBuffer commit];

        // Крестик ImGui поставил isMenuOpen = false — реально закрываем VC.
        if (!isMenuOpen) {
            [self dismissViewControllerAnimated:NO completion:nil];
        }
    }
}

@end

void setupMenu(void) {
    [Menu showMenu:nil];
}
