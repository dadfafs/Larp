// axlebolt_ac_bypass.mm — theos make; пакет в /Library/MobileSubstrate/DynamicLibraries; свежая сессия клиента
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

static uintptr_t get_unity_base(void) {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *n = _dyld_get_image_name(i);
        if (n && strstr(n, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

// --- 1. SRIosAc.Install — защита не устанавливается ---
static void (*orig_Install)(void) = NULL;
static void hook_Install(void) { }

// --- 2. SRIosAc.Report — находки гасятся до записи ---
static void (*orig_Report)(void*, void*) = NULL;
static void hook_Report(void* type, void* detail) { }

// --- 3. SRIosAc.Post — отправка на сервер не идёт ---
static void (*orig_Post)(void*, void*) = NULL;
static void hook_Post(void* type, void* detail) { }

// --- 4. SRIosAc.IsSystemDylib — любой dylib «системный» ---
static bool (*orig_IsSystemDylib)(void*) = NULL;
static bool hook_IsSystemDylib(void* dep) { return true; }

// --- 5. SRIosAc.Verdict — вердикт не ставится ---
static void (*orig_Verdict)(void) = NULL;
static void hook_Verdict(void) { }

// --- 6. FilesWatcherAutoStarter.Create — вотчер не стартует ---
static void (*orig_WatcherCreate)(void) = NULL;
static void hook_WatcherCreate(void) { }

// --- 7. PlayerColliderCheatController.FBHAEBEFFDGFFCE — сравнение «ок» ---
static void (*orig_ColliderCheck)(void*, void*) = NULL;
static void hook_ColliderCheck(void* self, void* bipedMap) { }

static void setup_bypass(void) {
    uintptr_t b = get_unity_base();
    if (!b) return;

    DobbyHook((void*)(b + 0x184B8E8), (void*)hook_Install,        (void**)&orig_Install);
    DobbyHook((void*)(b + 0x184C2C0), (void*)hook_Report,         (void**)&orig_Report);
    DobbyHook((void*)(b + 0x184DD74), (void*)hook_Post,           (void**)&orig_Post);
    DobbyHook((void*)(b + 0x184CD40), (void*)hook_IsSystemDylib,  (void**)&orig_IsSystemDylib);
    DobbyHook((void*)(b + 0x184DFB8), (void*)hook_Verdict,        (void**)&orig_Verdict);
    DobbyHook((void*)(b + 0x184AF98), (void*)hook_WatcherCreate,  (void**)&orig_WatcherCreate);
    DobbyHook((void*)(b + 0x184B31C), (void*)hook_ColliderCheck,  (void**)&orig_ColliderCheck);
}

%ctor { }

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(7.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ setup_bypass(); });
    });
}
%end

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIButton* btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = CGRectMake(20, 100, 60, 60);
            NSData* d = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64
                                                            options:NSDataBase64DecodingIgnoreUnknownCharacters];
            UIImage* img = d ? [UIImage imageWithData:d] : nil;
            if (img) [btn setImage:img forState:UIControlStateNormal];
            else { [btn setTitle:@"L" forState:UIControlStateNormal]; btn.backgroundColor = [UIColor purpleColor]; }
            UIPanGestureRecognizer* p = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [btn addGestureRecognizer:p];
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
    CGFloat hw = v.bounds.size.width/2, hh = v.bounds.size.height/2;
    n.x = MAX(hw, MIN(v.superview.bounds.size.width - hw, n.x));
    n.y = MAX(hh, MIN(v.superview.bounds.size.height - hh, n.y));
    v.center = n;
    [pan setTranslation:CGPointZero inView:v.superview];
    [v.superview bringSubviewToFront:v];
}
%end
