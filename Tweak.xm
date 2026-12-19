#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <pthread.h>
#import <stdio.h>
#import <errno.h>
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
BypassStatus setup_bypass(void);

static pthread_mutex_t g_StateMutex = PTHREAD_MUTEX_INITIALIZER;
static BypassStatus g_LastStatus = BypassStatus_OK;

BOOL g_BypassInitialized = NO;
char g_HookError[512] = {0};
int g_FailedHookCount = 0;
int g_AttemptedHookCount = 0;
BOOL g_HookSetupCompleted = NO;

void log_to_file(const char* msg) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (!documents) { NSLog(@"[HookDiag] Documents is nil!"); return; }
    NSString *logPath = [documents stringByAppendingPathComponent:@"333.log"];
    FILE *f = fopen([logPath fileSystemRepresentation], "a");
    if (f) {
        fprintf(f, "[HookDiag] %s\n", msg);
        fflush(f);
        fclose(f);
    } else {
        NSLog(@"[HookDiag] fopen failed: errno=%d (%s)", errno, strerror(errno));
    }
}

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
            if (header) {
                uintptr_t runtime_header = (uintptr_t)header;
                LOG(@"UnityFramework runtime header: 0x%lx", runtime_header);
                return runtime_header;
            }
        }
    }
    return 0;
}

// ==========================================
// ХУК НА applicationDidBecomeActive: (offset 0xFB90)
// ==========================================
static void (*orig_applicationDidBecomeActive)(id self, SEL _cmd, UIApplication *application) = NULL;

static void hook_applicationDidBecomeActive(id self, SEL _cmd, UIApplication *application) {
    LOG(@"applicationDidBecomeActive called (via DobbyHook)");
    log_to_file("APP_DID_BECOME_ACTIVE_CALLED");
    if (orig_applicationDidBecomeActive) {
        orig_applicationDidBecomeActive(self, _cmd, application);
    }
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!g_BypassInitialized) setup_bypass();
        });
    });
}

// ==========================================
// ЗАГЛУШКИ ДЛЯ 13 ФУНКЦИЙ ЗАЩИТЫ + host_report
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
static void (*orig_host_report)(const char*, const char*) = NULL;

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

static void hook_methods(void* context) {
    LOG(@"_sr_checks_methods called");
    if (orig_methods) orig_methods(context);
}

static void hook_host_report(const char* type, const char* detail) {
    LOG(@"host_report blocked (type=%s)", type ? type : "null");
}

bool safe_hook(const char* name, uintptr_t base, uintptr_t offset, void* replacement, void** original) {
    if (!base || !offset) { LOG(@"Hook %s: invalid base/offset", name); return false; }
    uintptr_t target = base + offset;
    if (target < 0x100000000) { LOG(@"Hook %s: address too low (0x%lx)", name, target); return false; }
    int result = DobbyHook((void*)target, replacement, original);
    if (result == 0) { LOG(@"Hook %s: SUCCESS", name); return true; }
    else { LOG(@"Hook %s: FAILED (code %d)", name, result); return false; }
}

struct HookDef {
    const char* name;
    uintptr_t offset;
    void* replacement;
    void** original;
};

static HookDef g_Hooks[] = {
    {"_sr_checks_jailbroken", 0x20FF40, (void*)hook_jailbroken, (void**)&orig_jailbroken},
    {"_sr_checks_tweaks", 0x210070, (void*)hook_tweaks, (void**)&orig_tweaks},
    {"_sr_checks_spot", 0x210550, (void*)hook_spot, (void**)&orig_spot},
    {"_sr_checks_hashes", 0x210668, (void*)hook_hashes, (void**)&orig_hashes},
    {"_sr_checks_images", 0x210D3C, (void*)hook_images, (void**)&orig_images},
    {"_sr_checks_intruders", 0x211040, (void*)hook_intruders, (void**)&orig_intruders},
    {"_sr_checks_manifest_reset", 0x211B8C, (void*)hook_manifest_reset, (void**)&orig_manifest_reset},
    {"_sr_checks_manifest_add", 0x211BC0, (void*)hook_manifest_add, (void**)&orig_manifest_add},
    {"_sr_checks_dptr", 0x2122B0, (void*)hook_dptr, (void**)&orig_dptr},
    {"_sr_checks_bundle_images", 0x2127D8, (void*)hook_bundle_images, (void**)&orig_bundle_images},
    {"_sr_checks_runtime", 0x212A98, (void*)hook_runtime, (void**)&orig_runtime},
    {"_sr_checks_methods_allowed", 0x212EB8, (void*)hook_methods_allowed, (void**)&orig_methods_allowed},
    {"_sr_checks_methods", 0x212FD8, (void*)hook_methods, (void**)&orig_methods},
    {"host_report", 0x20F134, (void*)hook_host_report, (void**)&orig_host_report},
};

BypassStatus setup_bypass() {
    log_to_file("SETUP_BYPASS_CALLED");
    @synchronized([NSObject class]) {
        if (g_BypassInitialized) { log_status(BypassStatus_AlreadyInitialized); return BypassStatus_AlreadyInitialized; }
    }
    uintptr_t base = get_unity_base();
    if (!base) {
        @synchronized([NSObject class]) { g_LastStatus = BypassStatus_UnityNotFound; }
        log_status(BypassStatus_UnityNotFound);
        log_to_file("SETUP_BYPASS_UNITY_NOT_FOUND");
        return BypassStatus_UnityNotFound;
    }

    // Сначала ставим хук на applicationDidBecomeActive (0xFB90)
    safe_hook("applicationDidBecomeActive", base, 0xFB90, (void*)hook_applicationDidBecomeActive, (void**)&orig_applicationDidBecomeActive);

    int count = sizeof(g_Hooks) / sizeof(g_Hooks[0]);
    @synchronized([NSObject class]) {
        g_HookError[0] = '\0';
        g_FailedHookCount = 0;
        g_AttemptedHookCount = 0;
        g_HookSetupCompleted = NO;
    }
    log_to_file("HOOK_SETUP_STARTED");

    dispatch_queue_t hookQueue = dispatch_queue_create("com.drop.hooks", DISPATCH_QUEUE_SERIAL);

    for (int i = 0; i < count; i++) {
        dispatch_async(hookQueue, ^{
            char logbuf[160];
            snprintf(logbuf, sizeof(logbuf), "HOOK_ATTEMPT_STARTED index=%d name=%s", i, g_Hooks[i].name);
            log_to_file(logbuf);

            BOOL success = safe_hook(g_Hooks[i].name, base, g_Hooks[i].offset, g_Hooks[i].replacement, g_Hooks[i].original);
            @synchronized([NSObject class]) {
                if (!success) {
                    g_FailedHookCount++;
                    char buf[128];
                    snprintf(buf, sizeof(buf), "%s; ", g_Hooks[i].name);
                    strncat(g_HookError, buf, sizeof(g_HookError) - strlen(g_HookError) - 1);
                }
                g_AttemptedHookCount++;
                snprintf(logbuf, sizeof(logbuf), "HOOK_COUNTERS attempted=%d failed=%d", g_AttemptedHookCount, g_FailedHookCount);
                log_to_file(logbuf);

                if (g_AttemptedHookCount == count) {
                    log_to_file("HOOK_FINALIZATION_STARTED");
                    g_BypassInitialized = (g_FailedHookCount == 0);
                    g_LastStatus = (g_FailedHookCount == 0) ? BypassStatus_OK : BypassStatus_HookFailed;
                    g_HookSetupCompleted = YES;
                    log_status(g_LastStatus);
                    snprintf(logbuf, sizeof(logbuf), "HOOK_FINALIZATION_FINISHED initialized=%d failed=%d", g_BypassInitialized, g_FailedHookCount);
                    log_to_file(logbuf);
                }
            }
        });
    }
    return BypassStatus_OK;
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
%ctor {
    NSLog(@"[333] TWEAK LOADED");
    log_to_file("TWEAK_LOADED");
    // Ставим хук на applicationDidBecomeActive сразу (по offset 0xFB90)
    uintptr_t base = get_unity_base();
    if (base) {
        safe_hook("applicationDidBecomeActive", base, 0xFB90, (void*)hook_applicationDidBecomeActive, (void**)&orig_applicationDidBecomeActive);
        log_to_file("APP_DID_BECOME_ACTIVE_HOOKED");
    }
}

%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[LeonButton sharedInstance] createInWindow:self];
    });
}
%end
