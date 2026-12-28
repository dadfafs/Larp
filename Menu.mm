#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import "imgui.h"
#import "imgui_impl_metal.h"
#include <math.h>

@interface Menu () <MTKViewDelegate>
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@end

@implementation Menu

static bool show_wh = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 50.0f;
static bool isMenuOpen = false;
static Menu *sharedMenu = nil;

+ (void)showMenu:(id)sender {
    if (!sharedMenu) {
        sharedMenu = [[Menu alloc] init];
        UIWindow *window = [UIApplication sharedApplication].windows.firstObject;
        [window addSubview:sharedMenu.view];
    }
    isMenuOpen = !isMenuOpen;
    sharedMenu.view.userInteractionEnabled = isMenuOpen;
    UIWindow *window = [UIApplication sharedApplication].windows.firstObject;
    for (UIView *v in window.subviews) {
        if ([v isKindOfClass:[UIButton class]]) [window bringSubviewToFront:v];
    }
}

void setupMenu() {}

- (instancetype)init {
    self = [super init];
    if (self) {
        _device = MTLCreateSystemDefaultDevice();
        _commandQueue = [_device newCommandQueue];
        IMGUI_CHECKVERSION();
        ImGui::CreateContext();
        ImGuiIO& io = ImGui::GetIO();
        NSString *fontPath = [[NSBundle mainBundle] pathForResource:@"Samson" ofType:@"ttf"];
        if (fontPath) io.Fonts->AddFontFromFileTTF([fontPath UTF8String], 18.0f);
        else io.Fonts->AddFontDefault();
        ImGui::StyleColorsDark();
        ImGui_ImplMetal_Init(_device);
    }
    return self;
}

- (void)loadView {
    self.view = [[MTKView alloc] initWithFrame:[UIScreen mainScreen].bounds];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    MTKView *mtkView = (MTKView *)self.view;
    mtkView.device = self.device;
    mtkView.delegate = self;
    mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    mtkView.backgroundColor = [UIColor clearColor];
    mtkView.userInteractionEnabled = YES;
}

- (void)drawInMTKView:(MTKView *)view {
    ImGuiIO& io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    io.DisplayFramebufferScale = ImVec2(UIScreen.mainScreen.scale, UIScreen.mainScreen.scale);
    io.DeltaTime = 1.0f / 60.0f;

    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    MTLRenderPassDescriptor *renderPassDescriptor = view.currentRenderPassDescriptor;

    if (renderPassDescriptor != nil) {
        id<MTLRenderCommandEncoder> renderEncoder = [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];
        ImGui_ImplMetal_NewFrame(renderPassDescriptor);
        ImGui::NewFrame();

        ImGuiStyle& style = ImGui::GetStyle();
        style.WindowRounding = 10.0f;
        style.FrameRounding = 5.0f;
        style.WindowBorderSize = 2.0f;
        ImVec4 purple = ImVec4(0.6f, 0.2f, 1.0f, 1.0f);
        ImVec4 bgColor = ImVec4(0.05f, 0.0f, 0.1f, 0.95f);
        style.Colors[ImGuiCol_WindowBg] = bgColor;
        style.Colors[ImGuiCol_Border] = purple;
        style.Colors[ImGuiCol_CheckMark] = purple;
        style.Colors[ImGuiCol_SliderGrab] = purple;
        style.Colors[ImGuiCol_FrameBg] = ImVec4(0.1f, 0.1f, 0.1f, 1.0f);

        if (isMenuOpen) {
            ImGui::SetNextWindowSize(ImVec2(280, 200), ImGuiCond_FirstUseEver);
            ImGui::Begin("Drop Menu", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoScrollbar);
            ImDrawList* drawList = ImGui::GetWindowDrawList();
            ImVec2 p = ImGui::GetWindowPos();
            ImVec2 size = ImGui::GetWindowSize();
            ImGui::Dummy(ImVec2(0, 5));
            ImGui::Indent(10.0f);
            ImGui::TextColored(purple, "Standoff 2 Private");
            ImGui::Separator();
            ImGui::Checkbox("Skeleton (Wallhack)", &show_wh);
            ImGui::Checkbox("Silent Aim", &show_silent);
            if (show_silent) {
                ImGui::SetNextItemWidth(110);
                ImGui::SliderFloat("FOV Radius", &fov_radius, 10.0f, 200.0f, "%.0f px");
                ImGui::Checkbox("Show FOV", &show_fov);
            }
            ImGui::Unindent(10.0f);
            ImGui::End();
        }

        // FOV circle
        if (show_silent && show_fov) {
            ImDrawList* bgDrawList = ImGui::GetBackgroundDrawList();
            ImVec2 center = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            bgDrawList->AddCircle(center, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
        }

        // --- SKELETON (ESP) ---
        if (show_wh) {
            ImDrawList* bg = ImGui::GetBackgroundDrawList();
            // TODO: Здесь нужна логика чтения игроков и W2S.
            // Пока заглушка: рисуем крест в центре, чтобы было видно, что чекбокс работает.
            ImVec2 center = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            bg->AddCircleFilled(center, 5.0f, IM_COL32(0, 255, 0, 255));
        }

        // --- SILENT AIM ---
        if (show_silent) {
            // TODO: Здесь нужна логика:
            // 1. Найти ближайшего врага в пределах fov_radius.
            // 2. Если враг есть — подменить направление выстрела (хук на Raycast/Shoot).
            // Пока заглушка: просто ничего не делаем.
        }

        ImGui::Render();
        ImDrawData *drawData = ImGui::GetDrawData();
        ImGui_ImplMetal_RenderDrawData(drawData, commandBuffer, renderEncoder);
        [renderEncoder endEncoding];
        [commandBuffer presentDrawable:view.currentDrawable];
    }
    [commandBuffer commit];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!isMenuOpen) return;
    UITouch *t = touches.anyObject;
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2([t locationInView:self.view].x, [t locationInView:self.view].y);
    io.MouseDown[0] = true;
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!isMenuOpen) return;
    UITouch *t = touches.anyObject;
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2([t locationInView:self.view].x, [t locationInView:self.view].y);
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!isMenuOpen) return;
    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}
- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { }
@end
