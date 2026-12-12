#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <string.h>
#import "dobby.h"
#import "Menu.h"

uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

// --- КОРОБКА: СКРЫВАЕМ БИБЛИОТЕКИ ЧЕРЕЗ DOBBY ---
static uint32_t (*orig_dyld_image_count)(void) = NULL;
static const char* (*orig_dyld_get_image_name)(uint32_t image_index) = NULL;

static uint32_t hook_dyld_image_count(void) {
    uint32_t count = orig_dyld_image_count();
    return count > 0 ? count - 1 : 0; 
}
static const char* hook_dyld_get_image_name(uint32_t image_index) {
    const char* name = orig_dyld_get_image_name(image_index);
    if (name && (strstr(name, "333.dylib") || strstr(name, "ElleKit") || strstr(name, "CydiaSubstrate"))) {
        return "/usr/lib/libSystem.B.dylib"; // Подменяем на системную
    }
    return name;
}

// --- БАЙПАС АНТИЧИТА ---
static void (*orig_Install)() = NULL;
static void (*orig_ScanImages)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;

static void hook_Install() { }
static void hook_ScanImages() { }
static void hook_ScanLoadCommands() { }
static void hook_Report(void* self, void* type, void* detail) { }
static void hook_Post(void* self, void* type, void* detail) { }

void setup_bypass() {
    void *handle = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY);
    if (handle) {
        void *count_addr = dlsym(handle, "_dyld_image_count");
        void *name_addr = dlsym(handle, "_dyld_get_image_name");
        if (count_addr) DobbyHook(count_addr, (void*)hook_dyld_image_count, (void**)&orig_dyld_image_count);
        if (name_addr) DobbyHook(name_addr, (void*)hook_dyld_get_image_name, (void**)&orig_dyld_get_image_name);
    }

    uintptr_t base = get_unity_base();
    if (!base) return;

    DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
    DobbyHook((void*)(base + 0x184BDDC), (void*)hook_ScanImages, (void**)&orig_ScanImages);
    DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
    DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
    DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        setup_bypass();
    });
}
%end

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60);
            
            // Ищем картинку везде, где только можно
            UIImage *leonImage = [UIImage imageNamed:@"icon.png"];
            if (!leonImage) {
                leonImage = [UIImage imageWithContentsOfFile:@"/Library/Application Support/333/icon.png"];
            }
            if (!leonImage) {
                leonImage = [UIImage imageWithContentsOfFile:[NSString stringWithFormat:@"%@/icon.png", [[NSBundle mainBundle] bundlePath]]];
            }
            
            if (leonImage) [button setImage:leonImage forState:UIControlStateNormal];
            else {
                [button setTitle:@"L" forState:UIControlStateNormal];
                button.backgroundColor = [UIColor purpleColor];
            }
            
            button.layer.cornerRadius = 30;
            button.clipsToBounds = YES;
            
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [button addGestureRecognizer:pan];
            [button addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:button];
            [self bringSubviewToFront:button];
        });
    });
}

%new
- (void)drag:(UIPanGestureRecognizer *)pan {
    UIView *view = pan.view;
    CGPoint translation = [pan translationInView:view.superview];
    CGPoint newCenter = CGPointMake(view.center.x + translation.x, view.center.y + translation.y);
    CGFloat halfW = view.bounds.size.width / 2;
    CGFloat halfH = view.bounds.size.height / 2;
    newCenter.x = MAX(halfW, MIN(view.superview.bounds.size.width - halfW, newCenter.x));
    newCenter.y = MAX(halfH, MIN(view.superview.bounds.size.height - halfH, newCenter.y));
    view.center = newCenter;
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view];
}
%end
