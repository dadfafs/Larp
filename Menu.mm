#import "Menu.h"

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <mach-o/dyld.h>
#import <substrate.h>
#import <dlfcn.h>

#include <stdint.h>
#include <string.h>
#include <stdarg.h>
#include <math.h>

#import "imgui.h"
#import "imgui_impl_metal.h"

// ---------- Vector3 ----------

struct Vector3 {
    float x;
    float y;
    float z;
};

// ---------- LOG ----------

static void LOG333(NSString *fmt, ...) {
    va_list args;
    va_start(args, fmt);

    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];

    va_end(args);

    NSLog(@"[SILENT] %@", msg);
}

// ---------- IL2CPP API ----------

typedef void *(*il2cpp_domain_get_t)(void);
typedef void *(*il2cpp_domain_assembly_open_t)(void *, const char *);
typedef void *(*il2cpp_assembly_get_image_t)(void *);
typedef void *(*il2cpp_class_from_name_t)(void *, const char *, const char *);

static il2cpp_domain_get_t p_domain_get = NULL;
static il2cpp_domain_assembly_open_t p_assembly_open = NULL;
static il2cpp_assembly_get_image_t p_assembly_get_image = NULL;
static il2cpp_class_from_name_t p_class_from_name = NULL;

static void *g_Image = NULL;
static void *g_PlayerManagerClass = NULL;
static void *g_PlayerControllerClass = NULL;
static void *g_BipedMapClass = NULL;
static void *g_CameraClass = NULL;

static bool ResolveIL2CPP(void) {
    p_domain_get = (il2cpp_domain_get_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    p_assembly_open = (il2cpp_domain_assembly_open_t)dlsym(RTLD_DEFAULT, "il2cpp_domain_assembly_open");
    p_assembly_get_image = (il2cpp_assembly_get_image_t)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
    p_class_from_name = (il2cpp_class_from_name_t)dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");

    return p_domain_get &&
           p_assembly_open &&
           p_assembly_get_image &&
           p_class_from_name;
}

static void *GetImage(void) {
    if (g_Image) {
        return g_Image;
    }

    if (!ResolveIL2CPP()) {
        LOG333(@"IL2CPP API not found");
        return NULL;
    }

    void *domain = p_domain_get();

    if (!domain) {
        LOG333(@"IL2CPP domain is NULL");
        return NULL;
    }

    void *assembly = p_assembly_open(domain, "Assembly-CSharp");

    if (!assembly) {
        LOG333(@"Assembly-CSharp not found");
        return NULL;
    }

    g_Image = p_assembly_get_image(assembly);

    if (!g_Image) {
        LOG333(@"Assembly image is NULL");
    }

    return g_Image;
}

static void InitClasses(void) {
    void *img = GetImage();

    if (!img) {
        return;
    }

    g_PlayerManagerClass =
        p_class_from_name(img, "Axlebolt.Standoff.Player", "PlayerManager");

    g_PlayerControllerClass =
        p_class_from_name(img, "Axlebolt.Standoff.Player", "PlayerController");

    g_BipedMapClass =
        p_class_from_name(img, "", "BipedMap");

    g_CameraClass =
        p_class_from_name(img, "UnityEngine", "Camera");

    LOG333(
        @"Classes: PM=%p PC=%p BM=%p Cam=%p",
        g_PlayerManagerClass,
        g_PlayerControllerClass,
        g_BipedMapClass,
        g_CameraClass
    );
}

// ---------- SHOOT METHOD HOOK ----------

// По dump.cs метод возвращает List<...>, поэтому тип результата — void*.

static void *(*orig_GunShoot)(
    void *self,
    void *list,
    Vector3 v1,
    Vector3 v2,
    Vector3 v3,
    Vector3 v4,
    float f
) = NULL;

static void *hook_GunShoot(
    void *self,
    void *list,
    Vector3 v1,
    Vector3 v2,
    Vector3 v3,
    Vector3 v4,
    float f
) {
    if (orig_GunShoot) {
        return orig_GunShoot(self, list, v1, v2, v3, v4, f);
    }

    return NULL;
}

// ---------- UNITY FRAMEWORK ----------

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

static bool g_HookAttempted = false;

static void install_hook(void) {
    if (g_HookAttempted) {
        return;
    }

    g_HookAttempted = true;

    uintptr_t base = find_unity_base();

    if (!base) {
        LOG333(@"UnityFramework not found");
        return;
    }

    uintptr_t address = base + 0x170BEA0;

    MSHookFunction(
        (void *)address,
        (void *)hook_GunShoot,
        (void **)&orig_GunShoot
    );

    LOG333(@"Hook request: %p", (void *)address);
}

// ---------- MENU STATE ----------

static bool show_skeleton = false;
static bool show_silent = false;
static bool show_fov = true;

static float fov_radius = 100.0f;

static bool isMenuOpen = false;
static bool imguiInitialized = false;

static Menu *sharedMenu = nil;

// ---------- MENU IMPLEMENTATION ----------

@interface Menu () <MTKViewDelegate>

@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> commandQueue;

@end

@implementation Menu

+ (void)showMenu:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!sharedMenu) {
            sharedMenu = [[Menu alloc] init];
        }

        UIWindow *window = [UIApplication sharedApplication].keyWindow;

        if (!window) {
            window = [UIApplication sharedApplication].windows.firstObject;
        }

        if (!window) {
            LOG333(@"Window not found");
            return;
        }

        if (!sharedMenu.view.superview) {
            sharedMenu.view.frame = window.bounds;
            sharedMenu.view.autoresizingMask =
                UIViewAutoresizingFlexibleWidth |
                UIViewAutoresizingFlexibleHeight;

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

        if (!_device) {
            LOG333(@"Metal device unavailable");
            return self;
        }

        _commandQueue = [_device newCommandQueue];

        if (!_commandQueue) {
            LOG333(@"Metal command queue unavailable");
            return self;
        }

        if (!imguiInitialized) {
            IMGUI_CHECKVERSION();

            ImGui::CreateContext();

            ImGuiIO &io = ImGui::GetIO();
            io.Fonts->AddFontDefault();

            ImGui::StyleColorsDark();

            ImGui_ImplMetal_Init(_device);

            imguiInitialized = true;
        }

        InitClasses();
        install_hook();
    }

    return self;
}

- (void)loadView {
    MTKView *mtkView =
        [[MTKView alloc] initWithFrame:[UIScreen mainScreen].bounds];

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
    if (!imguiInitialized || !self.commandQueue) {
        return;
    }

    ImGuiIO &io = ImGui::GetIO();

    io.DisplaySize = ImVec2(
        view.bounds.size.width,
        view.bounds.size.height
    );

    io.DeltaTime = 1.0f / 60.0f;

    id<MTLCommandBuffer> commandBuffer =
        [self.commandQueue commandBuffer];

    if (!commandBuffer) {
        return;
    }

    MTLRenderPassDescriptor *renderPassDescriptor =
        view.currentRenderPassDescriptor;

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

    // ---------- MENU ----------

    if (isMenuOpen) {
        ImGui::SetNextWindowSize(
            ImVec2(300, 0),
            ImGuiCond_FirstUseEver
        );

        ImGui::Begin(
            "Silent Menu",
            nullptr,
            ImGuiWindowFlags_NoResize |
            ImGuiWindowFlags_NoScrollbar
        );

        ImGui::Checkbox("Skeleton ESP", &show_skeleton);
        ImGui::Checkbox("Silent Aim", &show_silent);

        if (show_silent) {
            ImGui::SliderFloat(
                "FOV",
                &fov_radius,
                10.0f,
                300.0f,
                "%.0f px"
            );

            ImGui::Checkbox("Show FOV", &show_fov);
        }

        ImGui::End();
    }

    // ---------- FOV CIRCLE ----------

    if (show_silent && show_fov) {
        ImDrawList *bg = ImGui::GetBackgroundDrawList();

        ImVec2 center = ImVec2(
            io.DisplaySize.x * 0.5f,
            io.DisplaySize.y * 0.5f
        );

        bg->AddCircle(
            center,
            fov_radius,
            IM_COL32(153, 51, 255, 255),
            64,
            2.0f
        );
    }

    // ---------- SKELETON PLACEHOLDER ----------

    if (show_skeleton) {
        ImDrawList *bg = ImGui::GetBackgroundDrawList();

        ImVec2 center = ImVec2(
            io.DisplaySize.x * 0.5f,
            io.DisplaySize.y * 0.5f
        );

        bg->AddCircleFilled(
            center,
            5.0f,
            IM_COL32(0, 255, 0, 255)
        );
    }

    ImGui::Render();

    ImGui_ImplMetal_RenderDrawData(
        ImGui::GetDrawData(),
        commandBuffer,
        renderEncoder
    );

    [renderEncoder endEncoding];

    [commandBuffer presentDrawable:drawable];
    [commandBuffer commit];
}

// ---------- TOUCH INPUT ----------

- (void)touchesBegan:(NSSet<UITouch *> *)touches
          withEvent:(UIEvent *)event {
    if (!isMenuOpen || !imguiInitialized) {
        return;
    }

    UITouch *touch = touches.anyObject;

    if (!touch) {
        return;
    }

    ImGuiIO &io = ImGui::GetIO();

    CGPoint point = [touch locationInView:self.view];

    io.MousePos = ImVec2(point.x, point.y);
    io.MouseDown[0] = true;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    if (!isMenuOpen || !imguiInitialized) {
        return;
    }

    UITouch *touch = touches.anyObject;

    if (!touch) {
        return;
    }

    ImGuiIO &io = ImGui::GetIO();

    CGPoint point = [touch locationInView:self.view];

    io.MousePos = ImVec2(point.x, point.y);
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
           withEvent:(UIEvent *)event {
    if (!imguiInitialized) {
        return;
    }

    ImGui::GetIO().MouseDown[0] = false;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
               withEvent:(UIEvent *)event {
    if (!imguiInitialized) {
        return;
    }

    ImGui::GetIO().MouseDown[0] = false;
}

- (void)mtkView:(MTKView *)view
drawableSizeWillChange:(CGSize)size {
    // Размер обновляется в drawInMTKView.
}

@end

// ---------- EXTERNAL ENTRY ----------

void setupMenu(void) {
    [Menu showMenu:nil];
}
