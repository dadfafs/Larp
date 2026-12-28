#import "Menu.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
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

static bool show_skeleton = false;
static bool show_silent = false;
static bool show_fov = true;
static float fov_radius = 100.0f;
static bool isMenuOpen = false;
static bool imguiInitialized = false;
static Menu *sharedMenu = nil;

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!sharedMenu) {
            sharedMenu = [[Menu alloc] init];
        }
        UIWindow *window = [UIApplication sharedApplication].keyWindow;
        if (!window) window = [UIApplication sharedApplication].windows.firstObject;
        if (!window) return;

        if (!sharedMenu.view.superview) {
            sharedMenu.view.frame = window.bounds;
            sharedMenu.view.autoresizingMask =
                UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [window addSubview:sharedMenu.view];
        }
        isMenuOpen = !isMenuOpen;
        sharedMenu.view.userInteractionEnabled = isMenuOpen;
        sharedMenu.view.hidden = NO;
    });
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _device = MTLCreateSystemDefaultDevice();
        if (!_device) return self;
        _commandQueue = [_device newCommandQueue];
        if (!_commandQueue) return self;

        if (!imguiInitialized) {
            IMGUI_CHECKVERSION();
            ImGui::CreateContext();
            ImGuiIO &io = ImGui::GetIO();
            io.Fonts->AddFontDefault();
            ImGui::StyleColorsDark();
            ImGui_ImplMetal_Init(_device);
            imguiInitialized = true;
        }
    }
    return self;
}

- (void)loadView {
    MTKView *mtkView = [[MTKView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    mtkView.backgroundColor = [UIColor clearColor];
    mtkView.opaque = NO;
    self.view = mtkView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    MTKView *mtkView = (MTKView *)self.view;
    mtkView.device = self.device;
    mtkView.delegate = self;
    mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0);
    mtkView.backgroundColor = [UIColor clearColor];
    mtkView.userInteractionEnabled = isMenuOpen;
    mtkView.paused = NO;
    mtkView.enableSetNeedsDisplay = NO;
    mtkView.preferredFramesPerSecond = 60;
}

- (void)drawInMTKView:(MTKView *)view {
    if (!imguiInitialized || !self.commandQueue) return;

    ImGuiIO &io = ImGui::GetIO();
    io.DisplaySize = ImVec2(view.bounds.size.width, view.bounds.size.height);
    io.DeltaTime = 1.0f / 60.0f;

    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    if (!commandBuffer) return;

    MTLRenderPassDescriptor *renderPassDescriptor = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (!renderPassDescriptor || !drawable) {
        [commandBuffer commit];
        return;
    }

    id<MTLRenderCommandEncoder> renderEncoder =
        [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];
    if (!renderEncoder) {
        [commandBuffer commit];
        return;
    }

    ImGui_ImplMetal_NewFrame(renderPassDescriptor);
    ImGui::NewFrame();

    if (isMenuOpen) {
        ImGui::SetNextWindowSize(ImVec2(300, 0), ImGuiCond_FirstUseEver);
        ImGui::Begin("Silent Menu", nullptr,
                     ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoScrollbar);
        ImGui::Checkbox("Skeleton ESP", &show_skeleton);
        ImGui::Checkbox("Silent Aim", &show_silent);
        if (show_silent) {
            ImGui::SliderFloat("FOV", &fov_radius, 10.0f, 300.0f, "%.0f px");
            ImGui::Checkbox("Show FOV", &show_fov);
        }
        ImGui::End();
    }

    if (show_silent && show_fov) {
        ImDrawList *bg = ImGui::GetBackgroundDrawList();
        ImVec2 center = ImVec2(io.DisplaySize.x * 0.5f, io.DisplaySize.y * 0.5f);
        bg->AddCircle(center, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
    }

    if (show_skeleton) {
        ImDrawList *bg = ImGui::GetBackgroundDrawList();
        ImVec2 center = ImVec2(io.DisplaySize.x * 0.5f, io.DisplaySize.y * 0.5f);
        bg->AddCircleFilled(center, 5.0f, IM_COL32(0, 255, 0, 255));
    }

    ImGui::Render();
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commandBuffer, renderEncoder);
    [renderEncoder endEncoding];
    [commandBuffer presentDrawable:drawable];
    [commandBuffer commit];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!isMenuOpen || !imguiInitialized) return;
    UITouch *touch = touches.anyObject;
    if (!touch) return;
    ImGuiIO &io = ImGui::GetIO();
    CGPoint point = [touch locationInView:self.view];
    io.MousePos = ImVec2(point.x, point.y);
    io.MouseDown[0] = true;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!isMenuOpen || !imguiInitialized) return;
    UITouch *touch = touches.anyObject;
    if (!touch) return;
    ImGuiIO &io = ImGui::GetIO();
    CGPoint point = [touch locationInView:self.view];
    io.MousePos = ImVec2(point.x, point.y);
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!imguiInitialized) return;
    ImGui::GetIO().MouseDown[0] = false;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!imguiInitialized) return;
    ImGui::GetIO().MouseDown[0] = false;
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size { }
@end

void setupMenu(void) {
    [Menu showMenu:nil];
}
