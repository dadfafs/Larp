#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import "imgui.h"
#import "imgui_impl_metal.h"
#include <math.h>

// Внешнее состояние из Tweak.xm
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
@end

@implementation Menu

static bool show_wh = false;
static bool show_aim = false;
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
            float time = ImGui::GetTime();
            for (int i = 0; i < 3; i++) {
                float offset = time * 1.5f + i * 1.0f;
                ImVec2 prevPoint = ImVec2(p.x, p.y + size.y * 0.8f + sin(offset) * 15);
                for (float x = 0; x <= size.x; x += 5.0f) {
                    float y = p.y + size.y * 0.8f + sin(x * 0.03f + offset) * 15 + (i * 10);
                    ImVec2 currentPoint = ImVec2(p.x + x, y);
                    drawList->AddLine(prevPoint, currentPoint, IM_COL32(150, 50, 255, 80), 2.0f);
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
                ImGui::SetNextItemWidth(110);
                ImGui::SliderFloat("Radius", &fov_radius, 10.0f, 100.0f, "%.0f px");
                ImGui::Checkbox("Show FOV", &show_fov);
            }

            // Читаем состояние из g_EngineState (под локом не обязательно, но для консистентности)
            BOOL initialized = g_EngineState.initialized;
            BOOL setupCompleted = g_EngineState.setupCompleted;
            int failed = g_EngineState.failed;
            char errorBuf[512] = {0};
            strncpy(errorBuf, g_EngineState.error, sizeof(errorBuf) - 1);

            // Окно с ошибкой (если failed > 0)
            if (failed > 0) {
                ImGui::Separator();
                ImGui::TextColored(ImVec4(1.0f, 0.3f, 0.3f, 1.0f), "Hook errors: %d", failed);
                ImGui::TextWrapped("%s", errorBuf[0] ? errorBuf : "Hook failed; details unavailable.");
                if (!setupCompleted) {
                    ImGui::TextDisabled("Hook setup still running...");
                }
            }

            ImGui::Unindent(10.0f);

            // ИНДИКАТОР В МЕНЮ (зелёный/красный)
            {
                ImVec2 pos = ImVec2(p.x + size.x - 20, p.y + 20);
                ImU32 color = initialized ? IM_COL32(0, 255, 0, 255) : IM_COL32(255, 0, 0, 255);
                drawList->AddCircleFilled(pos, 6.0f, color);
            }

            ImGui::End();
        }

        if (show_aim && show_fov) {
            ImDrawList* bgDrawList = ImGui::GetBackgroundDrawList();
            ImVec2 center = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            bgDrawList->AddCircle(center, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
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
