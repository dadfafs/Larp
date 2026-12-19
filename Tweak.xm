#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <pthread.h>
#import <stdio.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

#define LOG(fmt, ...) NSLog(@"[333] " fmt, ##__VA_ARGS__)

typedef enum {
    BypassStatus_OK = 0,
    BypassStatus_UnityNotFound,
    BypassStatus_HookFailed,
    BypassStatus_InvalidAddress,
    BypassStatus_AlreadyInitialized
} BypassStatus;

static pthread_mutex_t g_StateMutex = PTHREAD_MUTEX_INITIALIZER;
static BOOL g_BypassInitialized = NO;
static BypassStatus g_LastStatus = BypassStatus_OK;

// ГЛОБАЛЬНЫЕ ПЕРЕМЕННЫЕ ДЛЯ ИНДИКАТОРА (видны из Menu.mm)
BOOL g_MethodsStatusValid = NO;
uint32_t g_LastMethodsStatus = 0xFFFFFFFF;

void log_status(BypassStatus status) {
    switch(status) {
        case BypassStatus_OK: LOG(@"Status: OK"); break;
        case BypassStatus_UnityNotFound: LOG(@"Status: Unity not found"); break;
        case BypassStatus_HookFailed: LOG(@"Status: Hook failed"); break;
        case BypassStatus_InvalidAddress: LOG(@"Status: Invalid address"); break;
        case BypassStatus_AlreadyInitialized: LOG(@"Status: Already initialized"); break;
    }
}

uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            const struct mach_header *header = _dyld_get_image_header(i);
            intptr_t slide = _dyld_get_image_vmaddr_slide(i);
            if (header) {
                uintptr_t base = (uintptr_t)header + slide;
                LOG(@"Unity base found at: 0x%lx", base);
                return base;
            }
        }
    }
    return 0;
}

// ==========================================
// ЗАГЛУШКИ ДЛЯ ВСЕХ 13 ФУНКЦИЙ ЗАЩИТЫ
// ==========================================
static void (*orig_jailbroken)() = NULL;
static void (*orig_tweaks)() = NULL;
static void (*orig_spot)() = NULL;
static void (*orig_hashes)() = NULL;
static void (*orig_images)() = NULL;
static void (*orig_intruders)() = NULL;
static void (*orig_manifest_reset)() = NULL;
static void (*orig_manifest_add)() = NULL;
static void (*orig_dptr)() = NULL;
static void (*orig_bundle_images)() = NULL;
static void (*orig_runtime)() = NULL;
static void (*orig_methods_allowed)() = NULL;
static void (*orig_methods)(void*) = NULL;

static void hook_jailbroken() { LOG(@"_sr_checks_jailbroken blocked"); }
static void hook_tweaks() { LOG(@"_sr_checks_tweaks blocked"); }
static void hook_spot() { LOG(@"_sr_checks_spot blocked"); }
static void hook_hashes() { LOG(@"_sr_checks_hashes blocked"); }
static void hook_images() { LOG(@"_sr_checks_images blocked"); }
static void hook_intruders() { LOG(@"_sr_checks_intruders blocked"); }
static void hook_manifest_reset() { LOG(@"_sr_checks_manifest_reset blocked"); }
static void hook_manifest_add() { LOG(@"_sr_checks_manifest_add blocked"); }
static void hook_dptr() { LOG(@"_sr_checks_dptr blocked"); }
static void hook_bundle_images() { LOG(@"_sr_checks_bundle_images blocked"); }
static void hook_runtime() { LOG(@"_sr_checks_runtime blocked"); }
static void hook_methods_allowed() { LOG(@"_sr_checks_methods_allowed blocked"); }

// Хук на _sr_checks_methods: вызываем оригинал и читаем глобальную переменную
static void hook_methods(void* context) {
    LOG(@"_sr_checks_methods called");
    if (orig_methods) orig_methods(context);
    
    uintptr_t base = get_unity_base();
    if (base) {
        uint32_t status = *(uint32_t*)(base + 0x41C8C58);
        g_LastMethodsStatus = status;
        g_MethodsStatusValid = YES;
        LOG(@"_sr_checks_methods status: %u", status);
        
        // Лог в файл (NSTemporaryDirectory — доступно через «Файлы»)
        NSString *logPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"333.log"];
        FILE *f = fopen([logPath UTF8String], "a");
        if (f) {
            fprintf(f, "_sr_checks_methods called, status=%u\n", status);
            fclose(f);
        }
    }
}

bool safe_hook(const char* name, uintptr_t base, uintptr_t offset, void* replacement, void** original) {
    if (!base || !offset) { LOG(@"Hook %s: invalid base/offset", name); return false; }
    uintptr_t target = base + offset;
    if (target < 0x100000000) { LOG(@"Hook %s: address too low (0x%lx)", name, target); return false; }
    int result = DobbyHook((void*)target, replacement, original);
    if (result == 0) { LOG(@"Hook %s: SUCCESS", name); return true; }
    else { LOG(@"Hook %s: FAILED (code %d)", name, result); return false; }
}

BypassStatus setup_bypass() {
    pthread_mutex_lock(&g_StateMutex);
    if (g_BypassInitialized) { log_status(BypassStatus_AlreadyInitialized); pthread_mutex_unlock(&g_StateMutex); return BypassStatus_AlreadyInitialized; }
    uintptr_t base = get_unity_base();
    if (!base) { g_LastStatus = BypassStatus_UnityNotFound; log_status(g_LastStatus); pthread_mutex_unlock(&g_StateMutex); return g_LastStatus; }

    bool allOk = true;
    if (!safe_hook("_sr_checks_jailbroken", base, 0x20FF40, (void*)hook_jailbroken, (void**)&orig_jailbroken)) allOk = false;
    if (!safe_hook("_sr_checks_tweaks", base, 0x210070, (void*)hook_tweaks, (void**)&orig_tweaks)) allOk = false;
    if (!safe_hook("_sr_checks_spot", base, 0x210550, (void*)hook_spot, (void**)&orig_spot)) allOk = false;
    if (!safe_hook("_sr_checks_hashes", base, 0x210668, (void*)hook_hashes, (void**)&orig_hashes)) allOk = false;
    if (!safe_hook("_sr_checks_images", base, 0x210D3C, (void*)hook_images, (void**)&orig_images)) allOk = false;
    if (!safe_hook("_sr_checks_intruders", base, 0x211040, (void*)hook_intruders, (void**)&orig_intruders)) allOk = false;
    if (!safe_hook("_sr_checks_manifest_reset", base, 0x211B8C, (void*)hook_manifest_reset, (void**)&orig_manifest_reset)) allOk = false;
    if (!safe_hook("_sr_checks_manifest_add", base, 0x211BC0, (void*)hook_manifest_add, (void**)&orig_manifest_add)) allOk = false;
    if (!safe_hook("_sr_checks_dptr", base, 0x2122B0, (void*)hook_dptr, (void**)&orig_dptr)) allOk = false;
    if (!safe_hook("_sr_checks_bundle_images", base, 0x2127D8, (void*)hook_bundle_images, (void**)&orig_bundle_images)) allOk = false;
    if (!safe_hook("_sr_checks_runtime", base, 0x212A98, (void*)hook_runtime, (void**)&orig_runtime)) allOk = false;
    if (!safe_hook("_sr_checks_methods_allowed", base, 0x212EB8, (void*)hook_methods_allowed, (void**)&orig_methods_allowed)) allOk = false;
    if (!safe_hook("_sr_checks_methods", base, 0x212FD8, (void*)hook_methods, (void**)&orig_methods)) allOk = false;

    if (allOk) { g_BypassInitialized = YES; g_LastStatus = BypassStatus_OK; }
    else { g_LastStatus = BypassStatus_HookFailed; }
    log_status(g_LastStatus);
    pthread_mutex_unlock(&g_StateMutex);
    return g_LastStatus;
}

// ==========================================
// КНОПКА ЛЕОНА
// ==========================================
@interface LeonButton : NSObject
@property (nonatomic, strong) UIButton *button;
+ (instancetype)sharedInstance;
- (void)createInWindow:(UIWindow*)window;
@end

@implementation LeonButton
+ (instancetype)sharedInstance {
    static LeonButton *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[LeonButton alloc] init]; });
    return instance;
}
- (void)createInWindow:(UIWindow*)window {
    if (self.button) { [window bringSubviewToFront:self.button]; return; }
    self.button = [UIButton buttonWithType:UIButtonTypeCustom];
    CGFloat size = 60.0;
    CGFloat screenWidth = window.bounds.size.width;
    CGFloat screenHeight = window.bounds.size.height;
    CGFloat safeTop = 0;
    if (@available(iOS 11.0, *)) safeTop = window.safeAreaInsets.top;
    self.button.frame = CGRectMake(screenWidth - size - 20, screenHeight / 2 + safeTop, size, size);
    NSData *data = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    UIImage *img = data ? [UIImage imageWithData:data] : nil;
    if (img) [self.button setImage:img forState:UIControlStateNormal];
    else { LOG(@"Leon image failed to load!"); [self.button setTitle:@"L" forState:UIControlStateNormal]; self.button.backgroundColor = [UIColor purpleColor]; }
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    pan.cancelsTouchesInView = NO;
    [self.button addGestureRecognizer:pan];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
    tap.cancelsTouchesInView = NO;
    [self.button addGestureRecognizer:tap];
    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];
}
- (void)handlePan:(UIPanGestureRecognizer*)pan {
    UIView *v = pan.view;
    CGPoint translation = [pan translationInView:v.superview];
    CGPoint newCenter = CGPointMake(v.center.x + translation.x, v.center.y + translation.y);
    CGFloat hw = v.bounds.size.width / 2;
    CGFloat hh = v.bounds.size.height / 2;
    CGFloat maxX = v.superview.bounds.size.width - hw;
    CGFloat maxY = v.superview.bounds.size.height - hh;
    newCenter.x = MAX(hw, MIN(maxX, newCenter.x));
    newCenter.y = MAX(hh, MIN(maxY, newCenter.y));
    v.center = newCenter;
    [pan setTranslation:CGPointZero inView:v.superview];
}
- (void)handleTap:(UITapGestureRecognizer*)tap {
    Class menuClass = NSClassFromString(@"Menu");
    if (menuClass && [menuClass respondsToSelector:@selector(showMenu:)]) {
        [menuClass performSelector:@selector(showMenu:) withObject:nil];
    } else { LOG(@"Menu class not found!"); }
}
@end

// ==========================================
// ЗАПУСК
// ==========================================
%ctor { }

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!g_BypassInitialized) setup_bypass();
        });
    });
}
%end

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[LeonButton sharedInstance] createInWindow:self];
    });
}
%end
