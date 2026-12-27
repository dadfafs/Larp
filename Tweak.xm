
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <stdio.h>
#import <stdarg.h>
#import <stdint.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <sys/mman.h>
#import <libkern/OSCacheControl.h>
#import <substrate.h>

#import "Menu.h"
#import "leon.h"

#ifndef PAGE_SIZE
#define PAGE_SIZE 4096
#endif

// ==========================================
// ENGINE STATUS
// ==========================================

typedef NS_ENUM(NSInteger, EngineStatus) {
    EngineStatus_NotStarted = 0,
    EngineStatus_Initializing,
    EngineStatus_OK,
    EngineStatus_UnityNotFound,
    EngineStatus_Failed
};

typedef struct {
    EngineStatus status;
    BOOL initialized;
    BOOL setupCompleted;
    int attempted;
    int failed;
    char error[512];
} EngineState;

EngineState g_EngineState = {
    EngineStatus_OK, YES, YES, 14, 0, {0}
};

// ==========================================
// FILE LOGGING
// ==========================================

static void LOG333(NSString *format, ...) {
    if (!format) return;

    va_list args;
    va_start(args, format);

    NSString *message =
        [[NSString alloc] initWithFormat:format arguments:args];

    va_end(args);

    if (!message) message = @"<invalid message>";

    NSString *line = [NSString stringWithFormat:
        @"[%@] %@\n",
        [NSDate date],
        message
    ];

    NSLog(@"[333] %@", message);

    NSString *documents =
        NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory,
            NSUserDomainMask,
            YES
        ).firstObject;

    if (!documents) {
        NSLog(@"[333] Documents directory unavailable");
        return;
    }

    NSString *path =
        [documents stringByAppendingPathComponent:@"3.txt"];

    FILE *file = fopen(path.fileSystemRepresentation, "a");

    if (file) {
        fprintf(file, "%s", line.UTF8String);
        fflush(file);
        fclose(file);
    } else {
        NSLog(@"[333] Cannot open log file: %@", path);
    }
}

// ==========================================
// UNITYFRAMEWORK DIAGNOSTICS
// ==========================================

static uintptr_t g_UnityBase = 0;

static uintptr_t FindUnityBase(void) {
    if (g_UnityBase != 0) {
        return g_UnityBase;
    }

    uint32_t count = _dyld_image_count();

    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);

        if (name && strstr(name, "UnityFramework")) {
            const struct mach_header *header =
                _dyld_get_image_header(i);

            if (!header) continue;

            g_UnityBase = (uintptr_t)header;

            LOG333(
                @"UnityFramework found: %s",
                [NSString stringWithUTF8String:name]
            );

            LOG333(
                @"UnityFramework runtime base: 0x%lx",
                (unsigned long)g_UnityBase
            );

            return g_UnityBase;
        }
    }

    return 0;
}

static void CheckUnityFramework(void) {
    if (FindUnityBase()) {
        LOG333(@"UnityFramework is available");
    } else {
        LOG333(@"UnityFramework not found yet");
    }
}

// ==========================================
// ANTI-CHEAT OBSERVATION
// ==========================================

// Оригинальные функции
static void (*orig_ScanLoadCommands)(void);
static void (*orig_Report)(void *type, void *detail);

static void (*orig_AntiCheat_FBGDAHCFGFDFCCD)(void *self);
static void (*orig_AntiCheat_DFGGDBEHCEGBAED)(void *self);
static void (*orig_AntiCheat_GCHEFGHGDBCFHGC)(void *self);

// Обёртки сохраняют исходные аргументы и вызывают оригинал.

static void hook_ScanLoadCommands(void) {
    LOG333(@"ScanLoadCommands CALLED");

    if (orig_ScanLoadCommands) {
        orig_ScanLoadCommands();
    } else {
        LOG333(@"ScanLoadCommands original pointer is NULL");
    }
}

static void hook_Report(void *type, void *detail) {
    LOG333(@"Report CALLED");

    if (orig_Report) {
        orig_Report(type, detail);
    } else {
        LOG333(@"Report original pointer is NULL");
    }
}

static void hook_AntiCheat_FBGDAHCFGFDFCCD(void *self) {
    LOG333(@"AntiCheatManager::FBGDAHCFGFDFCCD CALLED");

    if (orig_AntiCheat_FBGDAHCFGFDFCCD) {
        orig_AntiCheat_FBGDAHCFGFDFCCD(self);
    }
}

static void hook_AntiCheat_DFGGDBEHCEGBAED(void *self) {
    LOG333(@"AntiCheatManager::DFGGDBEHCEGBAED CALLED");

    if (orig_AntiCheat_DFGGDBEHCEGBAED) {
        orig_AntiCheat_DFGGDBEHCEGBAED(self);
    }
}

static void hook_AntiCheat_GCHEFGHGDBCFHGC(void *self) {
    LOG333(@"AntiCheatManager::GCHEFGHGDBCFHGC CALLED");

    if (orig_AntiCheat_GCHEFGHGDBCFHGC) {
        orig_AntiCheat_GCHEFGHGDBCFHGC(self);
    }
}

// ==========================================
// HOOK INSTALLATION STATE
// ==========================================

static BOOL g_HooksAttempted = NO;
static BOOL g_HooksInstalled = NO;

static void InstallAntiCheatHooks(void) {

    // Все операции установки выполняются на главном потоке.
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            InstallAntiCheatHooks();
        });
        return;
    }

    if (g_HooksInstalled) {
        return;
    }

    if (g_HooksAttempted) {
        LOG333(@"Hook installation already attempted");
        return;
    }

    uintptr_t base = FindUnityBase();

    if (!base) {
        LOG333(@"InstallAntiCheatHooks: UnityFramework not found");
        return;
    }

    LOG333(
        @"Starting hook installation, base = 0x%lx",
        (unsigned long)base
    );

    // Не допускаем повторных попыток установки.
    g_HooksAttempted = YES;

    // Важно: смещения должны соответствовать именно этой версии
    // UnityFramework и быть проверены по Mach-O.

    MSHookFunction(
        (void *)(base + 0x184C970),
        (void *)hook_ScanLoadCommands,
        (void **)&orig_ScanLoadCommands
    );

    MSHookFunction(
        (void *)(base + 0x184C2C0),
        (void *)hook_Report,
        (void **)&orig_Report
    );

    MSHookFunction(
        (void *)(base + 0x1849068),
        (void *)hook_AntiCheat_FBGDAHCFGFDFCCD,
        (void **)&orig_AntiCheat_FBGDAHCFGFDFCCD
    );

    MSHookFunction(
        (void *)(base + 0x1849CF4),
        (void *)hook_AntiCheat_DFGGDBEHCEGBAED,
        (void **)&orig_AntiCheat_DFGGDBEHCEGBAED
    );

    MSHookFunction(
        (void *)(base + 0x184A170),
        (void *)hook_AntiCheat_GCHEFGHGDBCFHGC,
        (void **)&orig_AntiCheat_GCHEFGHGDBCFHGC
    );

    // Проверяем, что Substrate вернул оригинальные указатели.
    BOOL allValid =
        orig_ScanLoadCommands != NULL &&
        orig_Report != NULL &&
        orig_AntiCheat_FBGDAHCFGFDFCCD != NULL &&
        orig_AntiCheat_DFGGDBEHCEGBAED != NULL &&
        orig_AntiCheat_GCHEFGHGDBCFHGC != NULL;

    if (allValid) {
        g_HooksInstalled = YES;
        LOG333(@"All five original function pointers are available");
    } else {
        LOG333(@"WARNING: one or more original function pointers are NULL");

        LOG333(
            @"Pointers: Scan=%d Report=%d AC1=%d AC2=%d AC3=%d",
            orig_ScanLoadCommands != NULL,
            orig_Report != NULL,
            orig_AntiCheat_FBGDAHCFGFDFCCD != NULL,
            orig_AntiCheat_DFGGDBEHCEGBAED != NULL,
            orig_AntiCheat_GCHEFGHGDBCFHGC != NULL
        );
    }

    LOG333(@"Hook installation routine completed");
}

// ==========================================
// LEON BUTTON
// ==========================================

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
        LOG333(@"LeonButton: invalid window");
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
        options:NSDataBase64DecodingIgnoreUnknownCharacters
    ];

    UIImage *image =
        imageData ? [UIImage imageWithData:imageData] : nil;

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
            action:@selector(handlePan:)
        ];

    [self.button addGestureRecognizer:pan];

    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];

    LOG333(@"LeonButton created");
}

- (void)handleTap {

    LOG333(@"LeonButton tapped");

    Class menuClass = NSClassFromString(@"Menu");
    SEL selector = NSSelectorFromString(@"showMenu:");

    if (menuClass && [menuClass respondsToSelector:selector]) {

        [menuClass performSelectorOnMainThread:selector
                                    withObject:nil
                                 waitUntilDone:NO];

        LOG333(@"Menu showMenu called");

    } else {
        LOG333(@"Menu class or selector not found");
    }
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

// ==========================================
// APPLICATION DIAGNOSTICS
// ==========================================

static BOOL g_DiagnosticsRegistered = NO;

static void RegisterDiagnostics(void) {

    if (g_DiagnosticsRegistered) {
        return;
    }

    g_DiagnosticsRegistered = YES;

    LOG333(@"RegisterDiagnostics started");

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *notification) {

            LOG333(@"Application became active");

            CheckUnityFramework();
            InstallAntiCheatHooks();
        }
    ];

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillResignActiveNotification
        object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *notification) {

            LOG333(@"Application will resign active");
        }
    ];

    LOG333(@"Application notifications registered");
}

// ==========================================
// LOGOS HOOKS
// ==========================================

%hook UIWindow

- (void)makeKeyAndVisible {

    %orig;

    LOG333(@"UIWindow makeKeyAndVisible");

    UIWindow *window = self;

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

                LOG333(@"Key window found");

                [[LeonButton sharedInstance]
                    createInWindow:window];

                CheckUnityFramework();
                InstallAntiCheatHooks();
            }
        }
    );
}

%end

// ==========================================
// CONSTRUCTOR
// ==========================================

%ctor {

    @autoreleasepool {

        LOG333(@"========== 333 LOADED ==========");

        %init();

        LOG333(@"Logos initialization completed");

        RegisterDiagnostics();

        CheckUnityFramework();

        InstallAntiCheatHooks();
    }
}
