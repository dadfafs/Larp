// ============================================================
// Tweak.xm
// ============================================================

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

#import <stdio.h>
#import <string.h>
#import <stdarg.h>
#import <stdint.h>

#import "Menu.h"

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
    0, NO, YES, 0, 0, {0}
};

// =====================================================
// FORWARD DECLARATIONS
// =====================================================

static void LOG333(NSString *format, ...);
static uintptr_t find_unity_base(void);
static void check_unity(void);
static void install_menu_gesture(UIWindow *window);
static void RegisterHooks(void);
static void InstallGesturesInAllWindows(void);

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

        @synchronized ([NSObject class]) {
            FILE *file = fopen(path.fileSystemRepresentation, "a");

            if (file) {
                fprintf(file, "%s\n", message.UTF8String);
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
    static BOOL detected = NO;

    if (detected) return;

    uintptr_t base = find_unity_base();

    if (base) {
        detected = YES;

        // Бэкенд теперь реально сообщает меню, что движок найден —
        // раньше это только логировалось, а Menu.mm вечно висел
        // в состоянии "completed && !initialized".
        g_EngineState.status = 1;
        g_EngineState.initialized = YES;
        g_EngineState.error[0] = '\0';

        LOG333(
            @"UnityFramework detected: 0x%llX",
            (unsigned long long)base
        );

        return;
    }

    g_EngineState.attempted++;
    attempts++;

    if (attempts < 15) {
        dispatch_after(
            dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),
            dispatch_get_main_queue(),
            ^{
                check_unity();
            }
        );
    } else {
        g_EngineState.failed++;

        snprintf(
            g_EngineState.error,
            sizeof(g_EngineState.error),
            "%s",
            "UnityFramework was not detected after 15s"
        );

        LOG333(@"UnityFramework was not detected");
    }
}

// =====================================================
// MENU GESTURE
// =====================================================

static const char kMenuGestureKey = 0;

static void install_menu_gesture(UIWindow *window) {
    if (!window) return;

    if (objc_getAssociatedObject(window, &kMenuGestureKey)) {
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

    LOG333(@"Three-finger double-tap gesture installed");
}

// =====================================================
// INSTALL ON ALL WINDOWS
// =====================================================

static void InstallGesturesInAllWindows(void) {
    if (![NSThread isMainThread]) {
        dispatch_async(
            dispatch_get_main_queue(),
            ^{
                InstallGesturesInAllWindows();
            }
        );
        return;
    }

    UIApplication *application =
        [UIApplication sharedApplication];

    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in application.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) {
                continue;
            }

            UIWindowScene *windowScene =
                (UIWindowScene *)scene;

            for (UIWindow *window in windowScene.windows) {
                install_menu_gesture(window);
            }
        }
    } else {
        for (UIWindow *window in application.windows) {
            install_menu_gesture(window);
        }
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

        check_unity();
        InstallGesturesInAllWindows();
    }];

    LOG333(@"Application lifecycle observer registered");
}

// =====================================================
// WINDOW HOOK
// =====================================================

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;

    install_menu_gesture(self);

    UIWindow *window = self;

    dispatch_after(
        dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(1 * NSEC_PER_SEC)
        ),
        dispatch_get_main_queue(),
        ^{
            if (window && window.rootViewController) {
                install_menu_gesture(window);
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
        LOG333(@"Menu initialization started");
        LOG333(@"LeonButton disabled");
        LOG333(@"Three-finger double-tap enabled");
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
            "Menu loaded; waiting for UnityFramework"
        );

        %init();

        LOG333(@"Logos initialization done");

        RegisterHooks();

        dispatch_async(
            dispatch_get_main_queue(),
            ^{
                check_unity();
                InstallGesturesInAllWindows();

                LOG333(@"Initial window scan completed");
            }
        );
    }
}
