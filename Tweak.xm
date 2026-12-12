#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// ==========================================
// 1. СИСТЕМА ОШИБОК И ЛОГИРОВАНИЯ
// ==========================================
typedef enum {
    BypassStatus_OK = 0,
    BypassStatus_UnityNotFound,
    BypassStatus_HookFailed,
    BypassStatus_AlreadyInitialized,
    BypassStatus_MemoryError
} BypassStatus;

#define LOG(fmt, ...) NSLog(@"[333] " fmt, ##__VA_ARGS__)

void log_status(BypassStatus status) {
    switch(status) {
        case BypassStatus_OK: LOG(@"Status: OK"); break;
        case BypassStatus_UnityNotFound: LOG(@"Status: UnityFramework not found"); break;
        case BypassStatus_HookFailed: LOG(@"Status: Hook installation failed"); break;
        case BypassStatus_AlreadyInitialized: LOG(@"Status: Bypass already initialized"); break;
        case BypassStatus_MemoryError: LOG(@"Status: Memory error"); break;
    }
}

// ==========================================
// 2. УПРАВЛЕНИЕ СОСТОЯНИЕМ (State Manager)
// ==========================================
typedef struct {
    BOOL isInitialized;
    BOOL isHooksInstalled;
    uintptr_t unityBase;
    BypassStatus lastStatus;
} BypassState;

static BypassState g_BypassState = { NO, NO, 0, BypassStatus_OK };

// ==========================================
// 3. РАБОТА С ПАМЯТЬЮ (Memory Manager)
// ==========================================
uintptr_t find_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            uintptr_t slide = _dyld_get_image_vmaddr_slide(i);
            LOG(@"UnityFramework found at slide: 0x%lx", slide);
            return slide;
        }
    }
    return 0;
}

bool is_address_valid(uintptr_t base, uintptr_t offset) {
    if (!base) return false;
    uintptr_t addr = base + offset;
    // Проверка на принадлежность к исполняемой области (базовая проверка)
    return addr > 0x100000000; 
}

// ==========================================
// 4. МЕНЕДЖЕР ХУКОВ
// ==========================================
typedef struct {
    const char* name;
    uintptr_t offset;
    void* replacement;
    void** original;
    BOOL isInstalled;
} HookInfo;

static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;
static bool (*orig_IsSystemDylib)(void*) = NULL;
static void (*orig_ACM_Init)(void*) = NULL;
static void (*orig_ACM_Start)(void*) = NULL;

static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }
static bool hook_IsSystemDylib(void* s) { return true; }
static void hook_ACM_Init(void* s) { }
static void hook_ACM_Start(void* s) { }

HookInfo hooks[] = {
    {"SRIosAc.Report", 0x184C2C0, (void*)hook_Report, (void**)&orig_Report, NO},
    {"SRIosAc.Post", 0x184DD74, (void*)hook_Post, (void**)&orig_Post, NO},
    {"SRIosAc.IsSystemDylib", 0x184CD40, (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib, NO},
    {"AntiCheatManager.Init", 0x1849068, (void*)hook_ACM_Init, (void**)&orig_ACM_Init, NO},
    {"AntiCheatManager.Start", 0x1849CF4, (void*)hook_ACM_Start, (void**)&orig_ACM_Start, NO}
};

BypassStatus install_hooks() {
    if (!g_BypassState.unityBase) return BypassStatus_UnityNotFound;

    int hooksCount = sizeof(hooks) / sizeof(HookInfo);
    int failedCount = 0;

    for (int i = 0; i < hooksCount; i++) {
        if (!is_address_valid(g_BypassState.unityBase, hooks[i].offset)) {
            LOG(@"Hook %s: invalid address", hooks[i].name);
            failedCount++;
            continue;
        }
        
        uintptr_t target = g_BypassState.unityBase + hooks[i].offset;
        int result = DobbyHook((void*)target, hooks[i].replacement, hooks[i].original);
        
        if (result == 0) {
            hooks[i].isInstalled = YES;
            LOG(@"Hook %s: SUCCESS", hooks[i].name);
        } else {
            LOG(@"Hook %s: FAILED", hooks[i].name);
            failedCount++;
        }
    }

    if (failedCount == 0) {
        g_BypassState.isHooksInstalled = YES;
        return BypassStatus_OK;
    }
    return BypassStatus_HookFailed;
}

// ==========================================
// 5. ОСНОВНОЙ ЗАПУСК
// ==========================================
BypassStatus init_bypass() {
    if (g_BypassState.isInitialized) return BypassStatus_AlreadyInitialized;

    g_BypassState.unityBase = find_unity_base();
    if (!g_BypassState.unityBase) {
        g_BypassState.lastStatus = BypassStatus_UnityNotFound;
        return BypassStatus_UnityNotFound;
    }

    BypassStatus status = install_hooks();
    g_BypassState.lastStatus = status;
    
    if (status == BypassStatus_OK) {
        g_BypassState.isInitialized = YES;
    }
    
    log_status(status);
    return status;
}

// ==========================================
// 6. ХУКИ ЗАПУСКА (Защита от повторной инициализации)
// ==========================================
%ctor {
    // Ничего не делаем на старте, чтобы не крашить dyld
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!g_BypassState.isInitialized) {
                init_bypass();
            }
        });
    });
}
%end

// ==========================================
// 7. КОМПОНЕНТ ИНТЕРФЕЙСА (Leon Component)
// ==========================================
@interface LeonButton : NSObject
+ (instancetype)sharedInstance;
- (void)createButtonInWindow:(UIWindow*)window;
@end

@implementation LeonButton {
    UIButton* _button;
}

+ (instancetype)sharedInstance {
    static LeonButton* instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LeonButton alloc] init];
    });
    return instance;
}

- (void)createButtonInWindow:(UIWindow*)window {
    if (_button) {
        [window bringSubviewToFront:_button];
        return;
    }

    _button = [UIButton buttonWithType:UIButtonTypeCustom];
    _button.frame = CGRectMake(20, 100, 60, 60);
    
    NSData* data = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    UIImage* img = data ? [UIImage imageWithData:data] : nil;
    
    if (img) {
        [_button setImage:img forState:UIControlStateNormal];
    } else {
        [_button setTitle:@"L" forState:UIControlStateNormal];
        _button.backgroundColor = [UIColor purpleColor];
    }
    
    UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [_button addGestureRecognizer:pan];
    [_button addTarget:self action:@selector(handleTap:) forControlEvents:UIControlEventTouchUpInside];
    
    [window addSubview:_button];
    [window bringSubviewToFront:_button];
}

- (void)handlePan:(UIPanGestureRecognizer*)pan {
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

- (void)handleTap:(UIButton*)sender {
    [Menu showMenu:sender];
}
@end

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[LeonButton sharedInstance] createButtonInWindow:self];
    });
}
%end
