#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import "imgui.h"
#import "imgui_impl_metal.h"

// Структура для координат
struct Vector3 { float x, y, z; };

@interface Menu () <MTKViewDelegate>
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;
@end

@implementation Menu

static bool show_wh = false;
static bool show_aim = false;
static float fov_radius = 150.0f;
static bool isMenuOpen = false;
static Menu *sharedMenu = nil;

+ (void)showMenu:(id)sender {
    if (!sharedMenu) {
        sharedMenu = [[Menu alloc] init];
        sharedMenu.view.hidden = YES;
        UIWindow *window = [UIApplication sharedApplication].windows.firstObject;
        [window addSubview:sharedMenu.view];
    }
    isMenuOpen = !isMenuOpen;
    sharedMenu.view.hidden = !isMenuOpen;
    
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
        ImVec4 black = ImVec4(0.05f, 0.05f, 0.05f, 0.95f);
        
        style.Colors[ImGuiCol_WindowBg] = black;
        style.Colors[ImGuiCol_Border] = purple;
        style.Colors[ImGuiCol_CheckMark] = purple;
        style.Colors[ImGuiCol_SliderGrab] = purple;
        style.Colors[ImGuiCol_FrameBg] = ImVec4(0.1f, 0.1f, 0.1f, 1.0f);
        
        if (isMenuOpen) {
            ImGui::SetNextWindowSize(ImVec2(250, 150), ImGuiCond_FirstUseEver);
            ImGui::Begin("Drop Menu", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoScrollbar);
            
            // Барьер для меню
            ImVec2 winPos = ImGui::GetWindowPos();
            ImVec2 winSize = ImGui::GetWindowSize();
            float newX = fmaxf(0, fminf(winPos.x, io.DisplaySize.x - winSize.x));
            float newY = fmaxf(0, fminf(winPos.y, io.DisplaySize.y - winSize.y));
            if (winPos.x != newX || winPos.y != newY) ImGui::SetWindowPos(ImVec2(newX, newY));

            ImGui::TextColored(purple, "Standoff 2 Private");
            ImGui::Separator();
            
            ImGui::Checkbox("Wallhack", &show_wh);
            ImGui::Checkbox("Aimbot", &show_aim);
            
            if (show_aim) ImGui::SliderFloat("Radius", &fov_radius, 50.0f, 400.0f, "%.0f px");
            
            ImGui::End();
        }

        if (show_wh) {
            ImDrawList* drawList = ImGui::GetBackgroundDrawList();
            
            // --- ЗДЕСЬ БУДЕТ РЕАЛЬНЫЙ WH ---
            // Пока игроков нет, рисуем тестовый красный квадрат по центру.
            ImVec2 center = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            drawList->AddRect(ImVec2(center.x - 50, center.y - 50), ImVec2(center.x + 50, center.y + 50), IM_COL32(255, 0, 0, 255), 0.0f, 0, 3.0f);
            drawList->AddText(ImVec2(center.x - 30, center.y - 70), IM_COL32(255, 0, 0, 255), "WH TEST");

            // ПСЕВДОКОД (как это будет работать в матче):
            // 1. Получаем массив игроков из памяти (пока не знаем адрес).
            // 2. В цикле проходимся по каждому игроку.
            // 3. Читаем его Vector3 pos.
            // 4. Переводим в экранные координаты (WorldToScreen).
            // 5. Рисуем drawList->AddRect(...)
        }

        if (show_aim) {
            ImDrawList* drawList = ImGui::GetBackgroundDrawList();
            ImVec2 center = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            drawList->AddCircle(center, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
        }

        ImGui::Render();
        ImDrawData *drawData = ImGui::GetDrawData();
        ImGui_ImplMetal_RenderDrawData(drawData, commandBuffer, renderEncoder);
        [renderEncoder endEncoding];
        [commandBuffer presentDrawable:view.currentDrawable];
    }
    [commandBuffer commit];
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { }

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2([touch locationInView:self.view].x, [touch locationInView:self.view].y);
    io.MouseDown[0] = true;
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    ImGuiIO& io = ImGui::GetIO();
    io.MousePos = ImVec2([touch locationInView:self.view].x, [touch locationInView:self.view].y);
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    ImGuiIO& io = ImGui::GetIO();
    io.MouseDown[0] = false;
}
@end
