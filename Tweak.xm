#import <dlfcn.h>
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <string.h>
#import <stdio.h>
#import <stdarg.h>
#import <stdint.h>
#import <stdbool.h>
#import <dispatch/dispatch.h>
#import <substrate.h>

#import "leon.h"

// setupMenu() определён в Menu.mm (обычная C++-линковка, без extern "C" —
// не добавляй extern "C" здесь, иначе mismatch mangled-имён и снова
// undefined symbol на линковке, уже тише и позже.
extern void setupMenu(void);

struct Vector3 {
    float x, y, z;
};

// Состояние хуков, которое читает Menu.mm как extern.
struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} g_EngineState = {0, NO, NO, 0, 0, {0}};

// ---------- ЛОГ ----------
static void LOG333(NSString *fmt, ...) {
    va_list args;
    va_start(args, fmt);

    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:args];

    va_end(args);

    if (!msg) return;

    NSLog(@"[333] %@", msg);

    NSString *docs =
        NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory,
            NSUserDomainMask,
            YES
        ).firstObject;

    if (!docs) return;

    NSString *path = [docs stringByAppendingPathComponent:@"3.txt"];

    FILE *f = fopen(path.fileSystemRepresentation, "a");

    if (f) {
        fprintf(f, "%s\n", msg.UTF8String ?: "");
        fflush(f);
        fclose(f);
    }
}

// ---------- ХУК ВЫСТРЕЛА ----------
static void *(*orig_GunShoot)(
    void *self,
    void *list,
    struct Vector3 v1,
    struct Vector3 v2,
    struct Vector3 v3,
    struct Vector3 v4,
    float f
) = NULL;

static void *hook_GunShoot(
    void *self,
    void *list,
    struct Vector3 v1,
    struct Vector3 v2,
    struct Vector3 v3,
    struct Vector3 v4,
    float f
) {
    if (orig_GunShoot) {
        return orig_GunShoot(self, list, v1, v2, v3, v4, f);
    }

    return NULL;
}

// ---------- UNITY BASE ----------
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

// ---------- УСТАНОВКА ХУКА ----------
static bool g_HookAttempted = false;

static void install_hook(void) {
    if (g_HookAttempted) return;

    g_EngineState.attempted++;

    uintptr_t base = find_unity_base();

    if (!base) {
        g_EngineState.failed++;
        snprintf(g_EngineState.error, sizeof(g_EngineState.error),
                 "UnityFramework not found");
        LOG333(@"UnityFramework not found; waiting for image load");
        return;
    }

    uintptr_t addr = base + 0x170BEA0;

    MSHookFunction(
        (void *)addr,
        (void *)hook_GunShoot,
        (void **)&orig_GunShoot
    );

    g_HookAttempted = true;
    g_EngineState.initialized = YES;
    g_EngineState.setupCompleted = YES;

    LOG333(@"Hook request at %p", (void *)addr);
}

// _dyld_register_func_for_add_image дёргается синхронно на том потоке,
// что грузит образ, и держит внутренний dyld-лок — тяжёлую работу сюда
// не кладём, просто откладываем на отдельную очередь.
static void on_image_added(const struct mach_header *mh, intptr_t vmaddr_slide) {
    if (g_HookAttempted) return;

    Dl_info info;
    if (dladdr(mh, &info) && info.dli_fname &&
        strstr(info.dli_fname, "UnityFramework")) {
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            install_hook();
        });
    }
}

// ---------- РЕГИСТРАЦИЯ СОБЫТИЙ ----------
static void RegisterHooks(void) {
    static BOOL registered = NO;

    if (registered) return;

    registered = YES;

    // Основной путь: срабатывает для уже загруженных образов сразу при
    // регистрации и для каждого следующего — ловит UnityFramework
    // детерминированно, без зависимости от жизненного цикла приложения.
    _dyld_register_func_for_add_image(on_image_added);

    // Резервный путь на случай редких платформ/таймингов.
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {

        LOG333(@"Application became active");
        install_hook();
    }];
}

// ---------- КНОПКА ----------
@interface LeonButton : NSObject

@property (nonatomic, strong) UIButton *button;
@property (nonatomic, unsafe_unretained) UIWindow *window;

+ (instancetype)sharedInstance;
- (void)createInWindow:(UIWindow *)window;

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

- (void)createInWindow:(UIWindow *)window {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self createInWindow:window];
        });
        return;
    }

    if (!window || !window.rootViewController) return;

    if (self.button && self.window == window) {
        [window bringSubviewToFront:self.button];
        return;
    }

    if (self.button) {
        [self.button removeFromSuperview];
        self.button = nil;
    }

    self.window = window;

    CGFloat size = 60.0;
    CGRect bounds = window.bounds;
    CGFloat safeTop = window.safeAreaInsets.top;

    self.button = [UIButton buttonWithType:UIButtonTypeCustom];

    self.button.frame = CGRectMake(
        CGRectGetWidth(bounds) - size - 20,
        CGRectGetHeight(bounds) / 2 + safeTop,
        size,
        size
    );

    self.button.autoresizingMask =
        UIViewAutoresizingFlexibleLeftMargin |
        UIViewAutoresizingFlexibleTopMargin;

    NSData *imageData = [[NSData alloc]
        initWithBase64EncodedString:LEON_BASE64
        options:NSDataBase64DecodingIgnoreUnknownCharacters];

    UIImage *image = imageData ? [UIImage imageWithData:imageData] : nil;

    if (image) {
        [self.button setImage:image forState:UIControlStateNormal];
    } else {
        [self.button setTitle:@"L" forState:UIControlStateNormal];
        self.button.backgroundColor = UIColor.purpleColor;
    }

    [self.button addTarget:self
                    action:@selector(handleTap)
          forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(handlePan:)];

    [self.button addGestureRecognizer:pan];

    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];

    LOG333(@"LeonButton created");
}

- (void)handleTap {
    LOG333(@"LeonButton tapped");
    setupMenu();
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    UIView *superview = view.superview;

    if (!superview) return;

    CGPoint translation = [gesture translationInView:superview];
    CGPoint center = view.center;

    center.x += translation.x;
    center.y += translation.y;

    CGFloat halfWidth = CGRectGetWidth(view.bounds) / 2;
    CGFloat halfHeight = CGRectGetHeight(view.bounds) / 2;

    center.x = MAX(
        halfWidth,
        MIN(CGRectGetWidth(superview.bounds) - halfWidth, center.x)
    );

    center.y = MAX(
        halfHeight,
        MIN(CGRectGetHeight(superview.bounds) - halfHeight, center.y)
    );

    view.center = center;

    [gesture setTranslation:CGPointZero inView:superview];
}

@end

// ---------- WINDOW HOOK ----------
%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;

    UIWindow *window = self;

    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)),
        dispatch_get_main_queue(),
        ^{
            if (window &&
                window.rootViewController &&
                window.isKeyWindow) {

                [[LeonButton sharedInstance] createInWindow:window];
            }
        }
    );
}

%end

// ---------- CONSTRUCTOR ----------
%ctor {
    @autoreleasepool {
        LOG333(@"========== 333 LOADED ==========");

        %init();

        LOG333(@"Logos init done");

        RegisterHooks();
        install_hook();
    }
}
