#import "Menu.h"
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import "imgui.h"
#import "imgui_impl_metal.h"
#include <math.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <substrate.h>
#import <string.h>
#import <stdarg.h>

// ---------- Vector3 ----------
struct Vector3 {
    float x, y, z;
};

// ---------- IL2CPP ----------
extern "C" {
    void *il2cpp_domain_get(void);
    void *il2cpp_domain_assembly_open(void *domain, const char *name);
    void *il2cpp_assembly_get_image(void *assembly);
    void *il2cpp_class_from_name(void *image, const char *ns, const char *name);
    void *il2cpp_class_get_method_from_name(void *klass, const char *name, int argsCount);
    void *il2cpp_class_get_field_from_name(void *klass, const char *name);
    void *il2cpp_field_get_value(void *obj, void *field, void *value);
    void *il2cpp_field_static_get_value(void *field, void *value);
    void *il2cpp_runtime_invoke(void *method, void *obj, void **params, void *exc);
    void *il2cpp_object_new(void *klass);
    const char *il2cpp_string_chars(void *str);
}

// ---------- ЛОГ ----------
static void LOG333(NSString *fmt, ...) {
    va_list args; va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];
    va_end(args);
    NSLog(@"[SILENT] %@", msg);
}

// ---------- КЛАССЫ ----------
static void *g_Image = NULL;
static void *g_PlayerManagerClass = NULL;
static void *g_PlayerControllerClass = NULL;
static void *g_BipedMapClass = NULL;
static void *g_CameraClass = NULL;

static void *GetImage(void) {
    if (g_Image) return g_Image;
    void *domain = il2cpp_domain_get();
    void *asm_ = il2cpp_domain_assembly_open(domain, "Assembly-CSharp");
    if (!asm_) { LOG333(@"Assembly-CSharp not found"); return NULL; }
    g_Image = il2cpp_assembly_get_image(asm_);
    return g_Image;
}

static void InitClasses(void) {
    void *img = GetImage();
    if (!img) return;
    g_PlayerManagerClass = il2cpp_class_from_name(img, "Axlebolt.Standoff.Player", "PlayerManager");
    g_PlayerControllerClass = il2cpp_class_from_name(img, "Axlebolt.Standoff.Player", "PlayerController");
    g_BipedMapClass = il2cpp_class_from_name(img, "", "BipedMap");
    g_CameraClass = il2cpp_class_from_name(img, "UnityEngine", "Camera");
    LOG333(@"Classes: PM=%p PC=%p BM=%p Cam=%p", g_PlayerManagerClass, g_PlayerControllerClass, g_BipedMapClass, g_CameraClass);
}

// ---------- ХУК ВЫСТРЕЛА ----------
static void (*orig_GunShoot)(void *self, void *list, Vector3 v1, Vector3 v2, Vector3 v3, Vector3 v4, float f);

static void hook_GunShoot(void *self, void *list, Vector3 v1, Vector3 v2, Vector3 v3, Vector3 v4, float f) {
    // TODO: подменить v1..v4 на вектор к цели в FOV
    if (orig_GunShoot) orig_GunShoot(self, list, v1, v2, v3, v4, f);
}

// ---------- БАЗА UnityFramework ----------
static uintptr_t find_unity_base(void) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

static void install_hook(void) {
    uintptr_t base = find_unity_base();
    if (!base) { LOG333(@"UnityFramework not found"); return; }
    MSHookFunction((void *)(base + 0x170BEA0), (void *)hook_GunShoot, (void **)&orig_GunShoot);
    LOG333(@"Hook installed at 0x%lx", (unsigned long)(base + 0x170BEA0));
}

// ---------- MENU ----------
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
static Menu *sharedMenu = nil;

+ (void)showMenu:(id)sender {
    if (!sharedMenu) {
        sharedMenu = [[Menu alloc] init];
        UIWindow *window = [UIApplication sharedApplication].windows.firstObject;
        [window addSubview:sharedMenu.view];
    }
    isMenuOpen = !isMenuOpen;
    sharedMenu.view.userInteractionEnabled = isMenuOpen;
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
        io.Fonts->AddFontDefault();
        ImGui::StyleColorsDark();
        ImGui_ImplMetal_Init(_device);
        InitClasses();
        install_hook();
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
    io.DeltaTime = 1.0f / 60.0f;

    id<MTLCommandBuffer> commandBuffer = [self.commandQueue commandBuffer];
    MTLRenderPassDescriptor *renderPassDescriptor = view.currentRenderPassDescriptor;

    if (renderPassDescriptor != nil) {
        id<MTLRenderCommandEncoder> renderEncoder = [commandBuffer renderCommandEncoderWithDescriptor:renderPassDescriptor];
        ImGui_ImplMetal_NewFrame(renderPassDescriptor);
        ImGui::NewFrame();

        if (isMenuOpen) {
            ImGui::Begin("Silent Menu", nullptr, ImGuiWindowFlags_NoTitleBar | ImGuiWindowFlags_NoResize | ImGuiWindowFlags_NoScrollbar);
            ImGui::Checkbox("Skeleton ESP", &show_skeleton);
            ImGui::Checkbox("Silent Aim", &show_silent);
            if (show_silent) {
                ImGui::SliderFloat("FOV", &fov_radius, 10.0f, 300.0f, "%.0f px");
                ImGui::Checkbox("Show FOV", &show_fov);
            }
            ImGui::End();
        }

        if (show_silent && show_fov) {
            ImDrawList* bg = ImGui::GetBackgroundDrawList();
            ImVec2 c = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            bg->AddCircle(c, fov_radius, IM_COL32(153, 51, 255, 255), 64, 2.0f);
        }

        if (show_skeleton) {
            ImDrawList* bg = ImGui::GetBackgroundDrawList();
            ImVec2 c = ImVec2(io.DisplaySize.x / 2, io.DisplaySize.y / 2);
            bg->AddCircleFilled(c, 5.0f, IM_COL32(0, 255, 0, 255));
        }

        ImGui::Render();
        ImGui_ImplMetal_RenderDrawData(ImGui::GetDrawData(), commandBuffer, renderEncoder);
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
