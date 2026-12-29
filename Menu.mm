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

static bool show_wh = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = false;
static int selectedTab = 0;
static int selectedDesign = 0;
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.0f, 1.0f);
static Menu *sharedMenu = nil;
static ImGuiContext *g_imguiContext = nullptr;
static bool g_imguiInitialized = false;
static bool g_metalInitialized = false;

static void ApplyDesign(int design) {
    ImGuiStyle& s = ImGui::GetStyle();
    if (design == 0) {
        s.WindowRounding = 18.0f; s.FrameRounding = 9.0f;
        s.ItemSpacing = ImVec2(10, 12); s.WindowPadding = ImVec2(18, 17);
        s.WindowBorderSize = 1.0f;
    } else if (design == 1) {
        s.WindowRounding = 4.0f; s.FrameRounding = 3.0f;
        s.ItemSpacing = ImVec2(8, 8); s.WindowPadding = ImVec2(12, 12);
        s.WindowBorderSize = 2.0f;
    } else {
        s.WindowRounding = 12.0f; s.FrameRounding = 6.0f;
        s.ItemSpacing = ImVec2(12, 10); s.WindowPadding = ImVec2(16, 14);
        s.WindowBorderSize = 1.0f;
    }
    s.Colors[ImGuiCol_Border] = menuAccent;
    s.Colors[ImGuiCol_CheckMark] = menuAccent;
    s.Colors[ImGuiCol_SliderGrab] = menuAccent;
    s.Colors[ImGuiCol_ButtonHovered] = ImVec4(menuAccent.x*1.2f, menuAccent.y*1.2f, menuAccent.z*1.2f, 1.0f);
}

static void DrawTabButton(const char* label, int idx) {
    bool active = (selectedTab == idx);
    if (active) ImGui::PushStyleColor(ImGuiCol_Button, menuAccent);
    if (ImGui::Button(label, ImVec2(0, 32))) selectedTab = idx;
    if (active) ImGui::PopStyleColor();
    ImGui::SameLine();
}

@interface ImGuiMetalView : MTKView
@end
@implementation ImGuiMetalView
- (void)touchesBegan:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
    if (!g_imguiInitialized || !g_imguiContext) return;
    ImGui::SetCurrentContext(g_imguiContext);
    UITouch *touch = t.anyObject;
    CGPoint p = [touch locationInView:self];
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2(p.x, p.y); io.MouseDown[0] = true;
}
- (void)touchesMoved:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
    if (!g_imguiInitialized || !g_imguiContext) return;
    ImGui::SetCurrentContext(g_imguiContext);
    UITouch *touch = t.anyObject;
    CGPoint p = [touch locationInView:self];
    ImGui::GetIO().MousePos = ImVec2(p.x, p.y);
}
- (void)touchesEnded:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e {
    if (!g_imguiInitialized || !g_imguiContext) return;
    ImGui::SetCurrentContext(g_imguiContext);
    ImGui::GetIO().MouseDown[0] = false;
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
        UIWindow *window = nil;
        if (@available(iOS 13.0, *)) {
            for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                if (![scene isKindOfClass:[UIWindowScene class]]) continue;
                for (UIWindow *w in ((UIWindowScene*)scene).windows) {
                    if (w.isKeyWindow) { window = w; break; }
                }
                if (window) break;
            }
        }
        if (!window) window = UIApplication.sharedApplication.keyWindow;
        if (!window) window = UIApplication.sharedApplication.windows.firstObject;
        if (!window) return;

        if (!sharedMenu) sharedMenu = [[Menu alloc] init];
        if (!sharedMenu.view) return;

        if (sharedMenu.view.superview != window) {
            [sharedMenu.view removeFromSuperview];
            sharedMenu.view.frame = window.bounds;
            sharedMenu.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [window addSubview:sharedMenu.view];
        }
        isMenuOpen = !isMenuOpen;
        sharedMenu.view.hidden = !isMenuOpen;
        sharedMenu.metalView.paused = !isMenuOpen;
        if (isMenuOpen) [window bringSubviewToFront:sharedMenu.view];
    });
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _device = MTLCreateSystemDefaultDevice();
    if (!_device) return self;
    _commandQueue = [_device newCommandQueue];
    if (!_commandQueue) return self;
    if (!g_imguiContext) {
        IMGUI_CHECKVERSION();
        g_imguiContext = ImGui::CreateContext();
        if (!g_imguiContext) return self;
        ImGui::SetCurrentContext(g_imguiContext);
        ImGui::StyleColorsDark();
        ApplyDesign(0);
        g_imguiInitialized = true;
    }
    ImGui::SetCurrentContext(g_imguiContext);
    if (!g_metalInitialized) {
        g_metalInitialized = ImGui_ImplMetal_Init(_device);
    }
    return self;
}

- (void)loadView {
    self.metalView = [[ImGuiMetalView alloc] initWithFrame:UIScreen.mainScreen.bounds device:self.device];
    self.metalView.backgroundColor = UIColor.clearColor;
    self.metalView.clearColor = MTLClearColorMake(0,0,0,0);
    self.metalView.opaque = NO;
    self.metalView.userInteractionEnabled = YES;
    self.metalView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.metalView.delegate = self;
    self.metalView.paused = YES;
    self.metalView.enableSetNeedsDisplay = NO;
    self.metalView.preferredFramesPerSecond = 60;
    self.view = self.metalView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { }

- (void)drawInMTKView:(MTKView *)view {
    @autoreleasepool {
        if (!g_imguiInitialized || !g_metalInitialized || !g_imguiContext || !self.commandQueue) return;
        ImGui::SetCurrentContext(g_imguiContext);
        MTLRenderPassDescriptor *renderPass = view.currentRenderPassDescriptor;
        id<CAMetalDrawable> drawable = view.currentDrawable;
        if (!renderPass || !drawable) return;
        id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
        if (!commandBuffer) return;

        ImGui_ImplMetal_NewFrame(renderPass);
        ImGuiIO& io = ImGui::GetIO();
        io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
        io.DisplayFramebufferScale = ImVec2(view.contentScaleFactor, view.contentScaleFactor);
        io.DeltaTime = 1.0f / 60.0f;
        ImGui::NewFrame();

        ImDrawList *bg = ImGui::GetBackgroundDrawList();

        float width = fminf(340.0f, io.DisplaySize.x - 24.0f);
        float height = fminf(420.0f, io.DisplaySize.y - 30.0f);
        if (width < 250.0f) width = 250.0f;
        if (height < 250.0f) height = 250.0f;
        ImGui::SetNextWindowSize(ImVec2(width, height), ImGuiCond_Always);
        ImGui::SetNextWindowPos(ImVec2((io.DisplaySize.x - width)*0.5f, (io.DisplaySize.y - height)*0.5f), ImGuiCond_Always);
        ImGui::Begin("NOVA", nullptr, ImGuiWindowFlags_NoResize|ImGuiWindowFlags_NoCollapse|ImGuiWindowFlags_NoScrollbar|ImGuiWindowFlags_NoTitleBar);

        ImGui::TextColored(menuAccent, "NOVA");
        ImGui::SameLine();
        ImGui::TextDisabled("/ CONTROL");
        ImGui::Separator();
        ImGui::Spacing();

        DrawTabButton("VISUALS", 0);
        DrawTabButton("AIM", 1);
        DrawTabButton("SETTINGS", 2);
        ImGui::NewLine();
        ImGui::Spacing();

        if (selectedTab == 0) {
            ImGui::Checkbox("Wallhack (ESP)", &show_wh);
            ImGui::Checkbox("Skeleton", &show_wh);
        } else if (selectedTab == 1) {
            ImGui::Checkbox("Silent Aim", &show_silent);
            if (show_silent) {
                ImGui::SliderFloat("FOV", &fov_radius, 10.0f, 300.0f, "%.0f px");
                ImGui::Checkbox("Show FOV", &show_fov);
            }
        } else {
            ImGui::TextDisabled("DESIGN");
            const char *designs[] = {"NOVA", "CARBON", "VIOLET"};
            for (int i = 0; i < 3; i++) {
                if (ImGui::Button(designs[i], ImVec2(80, 28))) {
                    selectedDesign = i;
                    ApplyDesign(i);
                }
                ImGui::SameLine();
            }
            ImGui::NewLine();
            ImGui::TextDisabled("COLOR");
            ImGui::ColorEdit4("Accent", (float*)&menuAccent);
            ApplyDesign(selectedDesign);
        }
        ImGui::End();

        if (show_silent && show_fov) {
            bg->AddCircle(ImVec2(io.DisplaySize.x*0.5f, io.DisplaySize.y*0.5f), fov_radius, IM_COL32(160,90,255,210), 64, 2.0f);
        }

        ImGui::Render();
        id<MTLRenderCommandEncoder> encoder = [commandBuffer renderCommandEncoderWithDescriptor:renderPass];
        if (!encoder) { [commandBuffer commit]; return; }
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commandBuffer, encoder);
        [encoder endEncoding];
        [commandBuffer presentDrawable:drawable];
        [commandBuffer commit];
    }
}
@end

void setupMenu(void) {
    [Menu showMenu:nil];
}
