#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// --- БАЗА UNITY ---
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

// ==========================================
// ТОЧЕЧНЫЙ ПАТЧ АНТИЧИТА (SRIOSAC)
// ==========================================
static void (*orig_Install)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;
static bool (*orig_IsSystemDylib)(void*) = NULL;
static void (*orig_Verdict)() = NULL;

static void hook_Install() { }
static void hook_ScanLoadCommands() { }
static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }
static bool hook_IsSystemDylib(void* s) { return true; }
static void hook_Verdict() { }

void setup_bypass() {
    uintptr_t base = get_unity_base();
    if (!base) return;

    // Бьем только по функциям античита
    DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
    DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
    DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
    DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
    DobbyHook((void*)(base + 0x184CD40), (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib);
    DobbyHook((void*)(base + 0x184E01C), (void*)hook_Verdict, (void**)&orig_Verdict);
}

// ==========================================
// ЗАПУСК С ЗАДЕРЖКОЙ (ЧЕРЕЗ 5 СЕКУНД)
// ==========================================
%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Ждем 5 секунд. Игра загрузится, а античит еще не начнет сканировать (у него задержка 20 сек)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            setup_bypass();
        });
    });
}
%end

// ==========================================
// КНОПКА ЛЕОНА
// ==========================================
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t uiOnce;
    dispatch_once(&uiOnce, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton* btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = CGRectMake(20, 100, 60, 60);
            
            NSData* data = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
            UIImage* img = data ? [UIImage imageWithData:data] : nil;
            
            if (img) [btn setImage:img forState:UIControlStateNormal];
            else { 
                [btn setTitle:@"L" forState:UIControlStateNormal]; 
                btn.backgroundColor = [UIColor purpleColor]; 
            }
            
            UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [btn addGestureRecognizer:pan];
            [btn addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:btn];
            [self bringSubviewToFront:btn];
        });
    });
}

%new
- (void)drag:(UIPanGestureRecognizer*)pan {
    UIView* v = pan.view;
    CGPoint t = [pan translationInView:v.superview];
    CGPoint n = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    CGFloat hw = v.bounds.size.width / 2;
    CGFloat hh = v.bounds.size.height / 2;
    n.x = MAX(hw, MIN(v.superview.bounds.size.width - hw, n.x));
    n.y = MAX(hh, MIN(v.superview.bounds.size.height - hh, n.y));
    v.center = n;
    [pan setTranslation:CGPointZero inView:v.superview];
    [v.superview bringSubviewToFront:v];
}
%end
