#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import "imgui.h"
#import "imgui_impl_metal.h"
#include <math.h>

static bool isMenuOpen = false;
static Menu *sharedMenu = nil;
static ImGuiContext *g_ctx = nullptr;
static bool g_imgui = false;
static bool g_metal = false;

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
            sharedMenu.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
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

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
}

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

    ImGui::Begin("Menu", nullptr, ImGuiWindowFlags_NoCollapse);
    ImGui::Text("Hello");
    ImGui::End();

    ImGui::Render();
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    if (!enc) { [cb commit]; return; }
    ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), cb, enc);
    [enc endEncoding];
    [cb presentDrawable:dr];
    [cb commit];
}
@end

void setupMenu(void) {
    [Menu showMenu:nil];
}
