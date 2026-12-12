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
static bool show_aim = false;
static float fov_radius = 50.0f;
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
        ImGuiIO& io = ImGui::GetIO();
        
        // --- ЗАГРУЗКА ТВОЕГО ШРИФТА SAMSON ---
        NSString *fontPath = [[NSBundle mainBundle] pathForResource:@"Samson" ofType:@"ttf"];
        if (fontPath) {
            io.Fonts->AddFontFromFileTTF([fontPath UTF8String], 18.0f);
        } else {
            io.Fonts->AddFontDefault();
        }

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
        
        style.Colors[ImGuiCol_WindowBg] = ImVec4(0.0f, 0.0f, 0.0f, 0.0f);
        style.Colors[ImGuiCol_Border] = purple;
        style.Colors[ImGuiCol_CheckMark] = purple;
        style.Colors[ImGuiCol_SliderGrab] = purple;
        
        if (isMenuOpen) {
            ImGui::SetNextWindowSize(ImVec2(280, 200), ImGuiCond_FirstUseEver);
            ImGui::Begin("Drop Menu", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoScrollbar);

            // --- АНИМИРОВАННЫЙ ФОН (ВОЛНЫ) ---
            ImDrawList* drawList = ImGui::GetWindowDrawList();
            ImVec2 p = ImGui::GetWindowPos();
            ImVec2 size = ImGui::GetWindowSize();
            float time = ImGui::GetTime();

            drawList->AddRectFilledMultiColor(p, ImVec2(p.x + size.x, p.y + size.y),
                                              IM_COL32(20, 0, 40, 230), IM_COL32(50, 0, 80, 230),
                                              IM_COL32(50, 0, 80, 230), IM_COL32(20, 0, 40, 230));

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

            ImVec2 winPos = ImGui::GetWindowPos();
            float newX = fmaxf(0, fminf(winPos.x, io.DisplaySize.x - size.x));
            float newY = fmaxf(0, fminf(winPos.y, io.DisplaySize.y - size.y));
            if (winPos.x != newX || winPos.y != newY) ImGui::SetWindowPos(ImVec2(newX, newY));

            ImGui::Dummy(ImVec2(0, 5));
            ImGui::Indent(10.0f);
            
            ImGui::TextColored(purple, "Standoff 2 Private");
            ImGui::Separator();
            ImGui::Dummy(ImVec2(0, 5));
            
            ImGui::Checkbox("Wallhack", &show_wh);
            ImGui::Checkbox("Aimbot", &show_aim);
            
            if (show_aim) {
                ImGui::SetNextItemWidth(230);
                ImGui::SliderFloat("Radius", &fov_radius, 10.0f, 100.0f, "%.0f px");
            }
            
            ImGui::Unindent(10.0f);
            ImGui::End();
        }

        if (show_aim) {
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
