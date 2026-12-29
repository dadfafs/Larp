#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#import <substrate.h>

#import <stdio.h>
#import <string.h>
#import <stdarg.h>
#import <stdint.h>

#import "Menu.h"
#import "leon.h"

// =====================================================
// ENGINE STATE
// =====================================================

struct EngineState {
    NSInteger status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
};

struct EngineState g_EngineState = {
    0,
    NO,
    NO,
    0,
    0,
    {0}
};

extern void setupMenu(void);

// =====================================================
// LOGGING
// =====================================================

static void LOG333(NSString *format, ...) {
    if (!format) return;

    va_list args;
    va_start(args, format);

    NSString *message =
        [[NSString alloc] initWithFormat:format arguments:args];

    va_end(args);

    if (!message) return;

    NSString *documents =
        NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory,
            NSUserDomainMask,
            YES
        ).firstObject;

    if (documents) {
        NSString *path =
            [documents stringByAppendingPathComponent:@"3.txt"];

        NSString *line =
            [NSString stringWithFormat:@"%@\n", message];

        @synchronized ([NSObject class]) {
            FILE *file = fopen(path.fileSystemRepresentation, "a");

            if (file) {
                fputs(line.UTF8String, file);
                fflush(file);
                fclose(file);
            }
        }
    }

    NSLog(@"[333] %@", message);
}

// =====================================================
// UNITY FRAMEWORK DETECTION
// =====================================================

static uintptr_t find_unity_base(void) {
    const char *target = "UnityFramework";

    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);

        if (name && strstr(name, target)) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }

    return 0;
}

static void check_unity(void) {
    static int attempts = 0;

    uintptr_t base = find_unity_base();

    if (base) {
        LOG333(
            @"UnityFramework detected: 0x%llX",
            (unsigned long long)base
        );
        return;
    }

    attempts++;

    if (attempts < 15) {
        dispatch_after(
            dispatch_time(
                DISPATCH_TIME_NOW,
                (int64_t)NSEC_PER_SEC
            ),
            dispatch_get_main_queue(),
            ^{
                check_unity();
            }
        );
    } else {
        LOG333(@"UnityFramework was not detected");
    }
}

// =====================================================
// GUNSHOOT ABI / PASS-THROUGH DIAGNOSTIC
// =====================================================

struct Vector3 {
    float x;
    float y;
    float z;
};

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
        return orig_GunShoot(
            self,
            list,
            v1,
            v2,
            v3,
            v4,
            f
        );
    }

    return NULL;
}

// =====================================================
// HOOK INITIALIZATION
// =====================================================

static BOOL g_HookAttempted = NO;

static void install_hook(void) {
    if (g_HookAttempted) {
        return;
    }

    uintptr_t base = find_unity_base();

    if (!base) {
        LOG333(@"GunShoot: UnityFramework not found yet");
        return;
    }

    uintptr_t address = base + 0x170BEA0;

    LOG333(
        @"GunShoot diagnostic target: %p",
        (void *)address
    );

    // The address and function ABI must be verified against v21.
    // This is a pass-through diagnostic hook.
    MSHookFunction(
        (void *)address,
        (void *)hook_GunShoot,
        (void **)&orig_GunShoot
    );

    if (orig_GunShoot) {
        g_HookAttempted = YES;
        LOG333(@"GunShoot original pointer received");
    } else {
        LOG333(@"GunShoot original pointer is NULL");
    }
}

// =====================================================
// APPLICATION LIFECYCLE
// =====================================================

static void RegisterHooks(void) {
    static BOOL registered = NO;

    if (registered) return;
    registered = YES;

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {

        LOG333(@"Application became active");

        install_hook();

        for (UIScene *scene in
             UIApplication.sharedApplication.connectedScenes) {

            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }

            UIWindowScene *windowScene =
                (UIWindowScene *)scene;

            for (UIWindow *window in windowScene.windows) {
                if (!window) continue;

                install_menu_gesture(window);

                if (window.isKeyWindow) {
                    [[LeonButton sharedInstance]
                        createInWindow:window];
                }
            }
        }
    }];

    LOG333(@"Application lifecycle observer registered");
}

// =====================================================
// MENU GESTURE
// =====================================================

static const char kMenuGestureKey = 0;

static void install_menu_gesture(UIWindow *window) {
    if (!window) return;

    if (objc_getAssociatedObject(
            window,
            &kMenuGestureKey
        )) {
        return;
    }

    UITapGestureRecognizer *gesture =
        [[UITapGestureRecognizer alloc]
            initWithTarget:[Menu class]
                    action:@selector(showMenu:)];

    gesture.numberOfTouchesRequired = 3;
    gesture.numberOfTapsRequired = 2;

    gesture.cancelsTouchesInView = NO;
    gesture.delaysTouchesBegan = NO;
    gesture.delaysTouchesEnded = NO;

    [window addGestureRecognizer:gesture];

    objc_setAssociatedObject(
        window,
        &kMenuGestureKey,
        gesture,
        OBJC_ASSOCIATION_RETAIN_NONATOMIC
    );

    LOG333(@"Menu gesture installed");
}

// =====================================================
// LEON BUTTON
// =====================================================

@interface LeonButton : NSObject

@property (nonatomic, strong) UIButton *button;
@property (nonatomic, weak) UIWindow *window;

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

    if (!window || !window.rootViewController) {
        return;
    }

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

    self.button =
        [UIButton buttonWithType:UIButtonTypeCustom];

    self.button.frame = CGRectMake(
        CGRectGetWidth(bounds) - size - 20,
        CGRectGetHeight(bounds) / 2 + safeTop,
        size,
        size
    );

    self.button.autoresizingMask =
        UIViewAutoresizingFlexibleLeftMargin |
        UIViewAutoresizingFlexibleTopMargin;

    NSData *imageData =
        [[NSData alloc]
            initWithBase64EncodedString:LEON_BASE64
                                options:NSDataBase64DecodingIgnoreUnknownCharacters];

    UIImage *image =
        imageData ? [UIImage imageWithData:imageData] : nil;

    if (image) {
        [self.button setImage:image
                     forState:UIControlStateNormal];
    } else {
        [self.button setTitle:@"L"
                     forState:UIControlStateNormal];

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

    CGPoint translation =
        [gesture translationInView:superview];

    CGPoint center = view.center;

    center.x += translation.x;
    center.y += translation.y;

    CGFloat halfWidth =
        CGRectGetWidth(view.bounds) / 2;

    CGFloat halfHeight =
        CGRectGetHeight(view.bounds) / 2;

    center.x = MAX(
        halfWidth,
        MIN(
            CGRectGetWidth(superview.bounds) - halfWidth,
            center.x
        )
    );

    center.y = MAX(
        halfHeight,
        MIN(
            CGRectGetHeight(superview.bounds) - halfHeight,
            center.y
        )
    );

    view.center = center;

    [gesture setTranslation:CGPointZero
                   inView:superview];
}

@end

// =====================================================
// WINDOW HOOK
// =====================================================

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;

    UIWindow *window = self;

    install_menu_gesture(window);

    dispatch_after(
        dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(2 * NSEC_PER_SEC)
        ),
        dispatch_get_main_queue(),
        ^{
            if (window &&
                window.rootViewController &&
                window.isKeyWindow) {

                [[LeonButton sharedInstance]
                    createInWindow:window];
            }
        }
    );
}

%end

// =====================================================
// CONSTRUCTOR
// =====================================================

%ctor {
    @autoreleasepool {
        LOG333(@"================================");
        LOG333(@"333 tweak loaded");
        LOG333(@"UI and diagnostics initialized");
        LOG333(@"UnityFramework detection enabled");
        LOG333(@"================================");

        g_EngineState.status = 0;
        g_EngineState.initialized = NO;
        g_EngineState.setupCompleted = YES;
        g_EngineState.attempted = 0;
        g_EngineState.failed = 0;

        snprintf(
            g_EngineState.error,
            sizeof(g_EngineState.error),
            "%s",
            "UI loaded; gameplay handlers are not verified"
        );

        %init();

        LOG333(@"Logos initialization done");

        RegisterHooks();

        install_hook();

        dispatch_async(
            dispatch_get_main_queue(),
            ^{
                check_unity();

                for (UIScene *scene in
                     UIApplication.sharedApplication.connectedScenes) {

                    if (![scene isKindOfClass:[UIWindowScene class]]) {
                        continue;
                    }

                    UIWindowScene *windowScene =
                        (UIWindowScene *)scene;

                    for (UIWindow *window in windowScene.windows) {
                        install_menu_gesture(window);

                        if (window.isKeyWindow) {
                            [[LeonButton sharedInstance]
                                createInWindow:window];
                        }
                    }
                }
            }
        );
    }
}
