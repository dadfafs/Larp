#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <pthread.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// ==========================================
// 1. ПОТОКОБЕЗОПАСНОСТЬ
// ==========================================
#define LOG(fmt, ...) NSLog(@"[333] " fmt, ##__VA_ARGS__)

static pthread_mutex_t g_StateMutex = PTHREAD_MUTEX_INITIALIZER;
static BOOL g_BypassInitialized = NO;
static int g_LastStatus = 0;

typedef enum {
    BypassStatus_OK = 0,
    BypassStatus_UnityNotFound,
    BypassStatus_HookFailed,
    BypassStatus_InvalidAddress,
    BypassStatus_AlreadyInitialized
} BypassStatus;

void log_status(BypassStatus status) {
    switch(status) {
        case BypassStatus_OK: LOG(@"Status: OK"); break;
        case BypassStatus_UnityNotFound: LOG(@"Status: Unity not found"); break;
        case BypassStatus_HookFailed: LOG(@"Status: Hook failed"); break;
        case BypassStatus_InvalidAddress: LOG(@"Status: Invalid address"); break;
        case BypassStatus_AlreadyInitialized: LOG(@"Status: Already initialized"); break;
    }
}

// ==========================================
// 2. ПОИСК БАЗЫ UNITY (По заголовку)
// ==========================================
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
// 3. ЗАГЛУШКИ
// ==========================================
static void (*orig_RunOff)(void*) = NULL;
static void (*orig_WatcherCreate)() = NULL;
static void (*orig_ACM_Start)(void*) = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;

static void hook_RunOff(void* s) { LOG(@"RunOff blocked"); }
static void hook_WatcherCreate() { LOG(@"WatcherCreate blocked"); }
static void hook_ACM_Start(void* s) { LOG(@"ACM Start blocked"); }
static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }

// ==========================================
// 4. БЕЗОПАСНАЯ УСТАНОВКА ХУКОВ
// ==========================================
bool safe_hook(const char* name, uintptr_t base, uintptr_t offset, void* replacement, void** original) {
    if (!base || !offset) {
        LOG(@"Hook %s: invalid base/offset", name);
        return false;
    }
    
    uintptr_t target = base + offset;
    if (target < 0x100000000) {
        LOG(@"Hook %s: address too low (0x%lx)", name, target);
        return false;
    }

    int result = DobbyHook((void*)target, replacement, original);
    if (result == 0) {
        LOG(@"Hook %s: SUCCESS", name);
        return true;
    } else {
        LOG(@"Hook %s: FAILED (code %d)", name, result);
        return false;
    }
}

// ==========================================
// 5. ИНИЦИАЛИЗАЦИЯ БАЙПАСА (Потокобезопасно)
// ==========================================
BypassStatus setup_bypass() {
    pthread_mutex_lock(&g_StateMutex);
    
    if (g_BypassInitialized) {
        log_status(BypassStatus_AlreadyInitialized);
        pthread_mutex_unlock(&g_StateMutex);
        return BypassStatus_AlreadyInitialized;
    }

    uintptr_t base = get_unity_base();
    if (!base) {
        g_LastStatus = BypassStatus_UnityNotFound;
        log_status(g_LastStatus);
        pthread_mutex_unlock(&g_StateMutex);
        return g_LastStatus;
    }

    bool allOk = true;
    if (!safe_hook("SRIosAc.RunOff", base, 0x184BC2C, (void*)hook_RunOff, (void**)&orig_RunOff)) allOk = false;
    if (!safe_hook("Watcher.Create", base, 0x184AF98, (void*)hook_WatcherCreate, (void**)&orig_WatcherCreate)) allOk = false;
    if (!safe_hook("ACM.Start", base, 0x1849CF4, (void*)hook_ACM_Start, (void**)&orig_ACM_Start)) allOk = false;
    if (!safe_hook("SRIosAc.Report", base, 0x184C2C0, (void*)hook_Report, (void**)&orig_Report)) allOk = false;
    if (!safe_hook("SRIosAc.Post", base, 0x184DD74, (void*)hook_Post, (void**)&orig_Post)) allOk = false;

    if (allOk) {
        g_BypassInitialized = YES;
        g_LastStatus = BypassStatus_OK;
    } else {
        g_LastStatus = BypassStatus_HookFailed;
    }
    
    log_status(g_LastStatus);
    pthread_mutex_unlock(&g_StateMutex);
    return g_LastStatus;
}

// ==========================================
// 6. КНОПКА ЛЕОНА (Без конфликтов)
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
    dispatch_once(&onceToken, ^{
        instance = [[LeonButton alloc] init];
    });
    return instance;
}

- (void)createInWindow:(UIWindow*)window {
    if (self.button) {
        [window bringSubviewToFront:self.button];
        return;
    }

    self.button = [UIButton buttonWithType:UIButtonTypeCustom];
    CGFloat size = 60.0;
    CGFloat screenWidth = window.bounds.size.width;
    CGFloat screenHeight = window.bounds.size.height;
    
    // Адаптивная позиция с учетом Safe Area
    CGFloat safeTop = 0;
    if (@available(iOS 11.0, *)) {
        safeTop = window.safeAreaInsets.top;
    }
    self.button.frame = CGRectMake(screenWidth - size - 20, screenHeight / 2 + safeTop, size, size);
    
    NSData *data = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    UIImage *img = data ? [UIImage imageWithData:data] : nil;
    
    if (img) {
        [self.button setImage:img forState:UIControlStateNormal];
    } else {
        LOG(@"Leon image failed to load!");
        [self.button setTitle:@"L" forState:UIControlStateNormal];
        self.button.backgroundColor = [UIColor purpleColor];
    }
    
    // Настройка жестов (без конфликтов)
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
    } else {
        LOG(@"Menu class not found!");
    }
}
@end

// ==========================================
// 7. ЗАПУСК (Без лишних потоков)
// ==========================================
%ctor {
    // Ничего не делаем, просто ждем загрузки приложения
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // Ждем 6 секунд для загрузки Unity
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!g_BypassInitialized) {
                setup_bypass();
            }
        });
    });
}
%end

// ==========================================
// 8. СОЗДАНИЕ КНОПКИ
// ==========================================
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[LeonButton sharedInstance] createInWindow:self];
    });
}
%end
