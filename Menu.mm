#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <QuartzCore/QuartzCore.h>
#import "imgui.h"
#import "imgui_impl_metal.h"
#include <math.h>
#include <string.h>

static bool show_wh = false;
static bool show_skeleton = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = false;
static int selectedTab = 0;
static int selectedDesign = 0;
static ImVec4 menuAccent = ImVec4(0.62f, 0.34f, 1.0f, 1.0f);

static Menu *sharedMenu = nil;
static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

static void ApplyDesign(int d) {
    ImGuiStyle& s = ImGui::GetStyle();
    if (d == 0) {
        s.WindowRounding = 18; s.FrameRounding = 9; s.WindowBorderSize = 1;
        s.ItemSpacing = ImVec2(10, 12); s.WindowPadding = ImVec2(18, 17);
    } else if (d == 1) {
        s.WindowRounding = 4; s.FrameRounding = 3; s.WindowBorderSize = 2;
        s.ItemSpacing = ImVec2(8, 8); s.WindowPadding = ImVec2(12, 12);
    } else {
        s.WindowRounding = 12; s.FrameRounding = 6; s.WindowBorderSize = 1;
        s.ItemSpacing = ImVec2(12, 10); s.WindowPadding = ImVec2(16, 14);
    }
    s.Colors[ImGuiCol_Border] = menuAccent;
    s.Colors[ImGuiCol_CheckMark] = menuAccent;
    s.Colors[ImGuiCol_SliderGrab] = menuAccent;
    s.Colors[ImGuiCol_ButtonHovered] =
        ImVec4(menuAccent.x * 1.2f, menuAccent.y * 1.2f, menuAccent.z * 1.2f, 1.0f);
}

static void TabButton(const char* label, int idx, float width) {
    bool active = (selectedTab == idx);
    if (active) ImGui::PushStyleColor(ImGuiCol_Button, menuAccent);
    if (ImGui::Button(label, ImVec2(width, 34))) selectedTab = idx;
    if (active) ImGui::PopStyleColor();
}

@interface Menu () <MTKViewDelegate>
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) MTKView *mtk;
@end

@implementation Menu

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *w = UIApplication.sharedApplication.keyWindow;
        if (!w) w = UIApplication.sharedApplication.windows.firstObject;
        if (!w) return;

        if (!sharedMenu) sharedMenu = [[Menu alloc] init];
        if (!sharedMenu.view) return;

        if (sharedMenu.view.superview != w) {
            [sharedMenu.view removeFromSuperview];
            sharedMenu.view.frame = w.bounds;
            sharedMenu.view.autoresizingMask =
                UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [w addSubview:sharedMenu.view];
        }
        isMenuOpen = !isMenuOpen;
        sharedMenu.view.hidden = !isMenuOpen;
        sharedMenu.mtk.paused = !isMenuOpen;
        if (isMenuOpen) [w bringSubviewToFront:sharedMenu.view];
    });
}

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
        ApplyDesign(0);
        g_imgui = true;
    }
    ImGui::SetCurrentContext(g_ctx);
    if (!g_metal) g_metal = ImGui_ImplMetal_Init(_device);
    return self;
}

- (void)loadView {
    self.mtk = [[MTKView alloc] initWithFrame:UIScreen.mainScreen.bounds device:self.device];
    self.mtk.backgroundColor = UIColor.clearColor;
    self.mtk.clearColor = MTLClearColorMake(0, 0, 0, 0);
    self.mtk.opaque = NO;
    self.mtk.userInteractionEnabled = YES;
    self.mtk.delegate = self;
    self.mtk.paused = YES;
    self.mtk.enableSetNeedsDisplay = NO;
    self.mtk.preferredFramesPerSecond = 60;
    self.view = self.mtk;
}

- (void)viewDidLoad { [super viewDidLoad]; self.view.backgroundColor = UIColor.clearColor; }
- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { }

- (void)drawInMTKView:(MTKView *)view {
    if (!g_imgui || !g_metal || !g_ctx || !self.queue) return;
    ImGui::SetCurrentContext(g_ctx);

    MTLRenderPassDescriptor *rp = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> dr = view.currentDrawable;
    if (!rp || !dr) return;
    id<MTLCommandBuffer> cb = [self.queue commandBuffer];
    if (!cb) return;

    ImGui_ImplMetal_NewFrame(rp);
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    io.DeltaTime = 1.0f / 60.0f;
    ImGui::NewFrame();

    ImDrawList *bg = ImGui::GetBackgroundDrawList();

    float winW = fminf(340.0f, io.DisplaySize.x - 24.0f);
    float winH = fminf(430.0f, io.DisplaySize.y - 30.0f);
    ImGui::SetNextWindowSize(ImVec2(winW, winH), ImGuiCond_Always);
    ImGui::SetNextWindowPos(
        ImVec2((io.DisplaySize.x - winW) * 0.5f, (io.DisplaySize.y - winH) * 0.5f),
        ImGuiCond_Always);

    ImGui::Begin("NOVA", nullptr,
        ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoCollapse |
        ImGuiWindowFlags_NoScrollbar | ImGuiWindowFlags_NoTitleBar);

    // header
    ImGui::TextColored(menuAccent, "NOVA");
    ImGui::SameLine();
    ImGui::TextDisabled("/ CONTROL");
    ImGui::Separator();
    ImGui::Spacing();

    // tabs
    float tabW = (ImGui::GetContentRegionAvail().x - 12.0f) / 3.0f;
    TabButton("VISUALS", 0, tabW); ImGui::SameLine();
    TabButton("AIM", 1, tabW); ImGui::SameLine();
    TabButton("SETTINGS", 2, tabW);
    ImGui::Spacing();
    ImGui::Separator();
    ImGui::Spacing();

    if (selectedTab == 0) {
        ImGui::Checkbox("Wallhack (ESP)", &show_wh);
        ImGui::Checkbox("Skeleton", &show_skeleton);
    } else if (selectedTab == 1) {
        ImGui::Checkbox("Silent Aim", &show_silent);
        if (show_silent) {
            ImGui::SliderFloat("FOV radius", &fov_radius, 10.0f, 300.0f, "%.0f px");
            ImGui::Checkbox("Show FOV", &show_fov);
        } else {
            ImGui::TextDisabled("Enable Silent Aim to see FOV settings.");
        }
    } else {
        ImGui::TextDisabled("DESIGN");
        const char *designs[] = {"NOVA", "CARBON", "VIOLET"};
        for (int i = 0; i < 3; i++) {
            if (ImGui::Button(designs[i], ImVec2(90, 30))) {
                selectedDesign = i;
                ApplyDesign(i);
            }
            if (i < 2) ImGui::SameLine();
        }
        ImGui::Spacing();
        ImGui::TextDisabled("ACCENT COLOR");
        if (ImGui::ColorEdit4("Menu color", (float*)&menuAccent)) {
            ApplyDesign(selectedDesign);
        }
    }

    ImGui::End();

    if (show_silent && show_fov) {
        bg->AddCircle(
            ImVec2(io.DisplaySize.x * 0.5f, io.DisplaySize.y * 0.5f),
            fov_radius, IM_COL32(160, 90, 255, 210), 64, 2.0f);
    }

    ImGui::Render();
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    if (!enc) { [cb commit]; return; }
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), cb, enc);
    [enc endEncoding];
    [cb presentDrawable:dr];
    [cb commit];
}
@end

void setupMenu(void) { [Menu showMenu:nil]; }
