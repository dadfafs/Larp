
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <stdarg.h>
#import <stdio.h>

#import "Menu.h"
#import "leon.h"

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
    EngineStatus_OK, YES, YES, 0, 0, {0}
};

// ==========================================
// LOGGING
// ==========================================

static void ac_log(const char *fmt, ...) {
    if (!fmt) return;

    va_list args;
    va_start(args, fmt);

    NSString *format = [NSString stringWithUTF8String:fmt];
    NSString *message = [[NSString alloc]
        initWithFormat:format
        arguments:args];

    va_end(args);

    if (!message) return;

    NSString *line = [NSString stringWithFormat:
        @"[%@] %@",
        [NSDate date],
        message
    ];

    NSLog(@"[333] %@", line);

    NSString *documents =
        NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory,
            NSUserDomainMask,
            YES
        ).firstObject;

    if (!documents) return;

    NSString *path =
        [documents stringByAppendingPathComponent:@"3.txt"];

    FILE *file = fopen(path.UTF8String, "a");

    if (file) {
        fprintf(file, "%s\n", line.UTF8String);
        fflush(file);
        fclose(file);
    }
}

// ==========================================
// LEON BUTTON
// ==========================================

@interface LeonButton : NSObject

@property (nonatomic, strong) UIButton *button;
@property (nonatomic, weak) UIWindow *window;

+ (instancetype)sharedInstance;

- (void)createInWindow:(UIWindow *)window;
- (void)handleTap;
- (void)handlePan:(UIPanGestureRecognizer *)gesture;

@end

@implementation LeonButton

+ (instancetype)sharedInstance {
    static LeonButton *instance;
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

    self.button = [UIButton buttonWithType:UIButtonTypeCustom];

    self.button.frame = CGRectMake(
        CGRectGetWidth(bounds) - size - 20,
        CGRectGetHeight(bounds) / 2,
        size,
        size
    );

    self.button.autoresizingMask =
        UIViewAutoresizingFlexibleLeftMargin |
        UIViewAutoresizingFlexibleTopMargin;

    NSData *imageData = [[NSData alloc]
        initWithBase64EncodedString:LEON_BASE64
        options:NSDataBase64DecodingIgnoreUnknownCharacters];

    UIImage *image = imageData
        ? [UIImage imageWithData:imageData]
        : nil;

    if (image) {
        [self.button setImage:image forState:UIControlStateNormal];
    } else {
        [self.button setTitle:@"L" forState:UIControlStateNormal];
        self.button.backgroundColor = UIColor.purpleColor;
    }

    self.button.layer.cornerRadius = size / 2;
    self.button.clipsToBounds = YES;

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

    ac_log("LeonButton created");
}

- (void)handleTap {
    ac_log("LeonButton tapped");

    Class menuClass = NSClassFromString(@"Menu");
    SEL selector = NSSelectorFromString(@"showMenu:");

    if (menuClass && [menuClass respondsToSelector:selector]) {
        [menuClass performSelectorOnMainThread:selector
                                    withObject:nil
                                 waitUntilDone:NO];

        ac_log("Menu showMenu called");
    } else {
        ac_log("Menu class or showMenu selector not found");
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    UIView *superview = view.superview;

    if (!view || !superview) return;

    CGPoint translation =
        [gesture translationInView:superview];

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
// UNITYFRAMEWORK DIAGNOSTICS
// ==========================================

static BOOL g_UnityLogged = NO;

static void log_loaded_unityframework(void) {
    uint32_t count = _dyld_image_count();

    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);

        if (name && strstr(name, "UnityFramework")) {
            if (!g_UnityLogged) {
                ac_log("UnityFramework loaded: %s", name);
                g_UnityLogged = YES;
            }
            return;
        }
    }

    ac_log("UnityFramework not found in loaded images");
}

// ==========================================
// APPLICATION LIFECYCLE
// ==========================================

static void setup_diagnostics(void) {
    ac_log("Diagnostic setup started");

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *notification) {
            ac_log("UIApplicationDidBecomeActive");
            log_loaded_unityframework();

            UIWindow *window = nil;

            for (UIScene *scene in
                 UIApplication.sharedApplication.connectedScenes) {

                if (scene.activationState !=
                    UISceneActivationStateForegroundActive) {
                    continue;
                }

                if (![scene isKindOfClass:[UIWindowScene class]]) {
                    continue;
                }

                UIWindowScene *windowScene = (UIWindowScene *)scene;

                for (UIWindow *candidate in windowScene.windows) {
                    if (candidate.isKeyWindow &&
                        candidate.rootViewController) {
                        window = candidate;
                        break;
                    }
                }

                if (window) break;
            }

            if (!window) {
                ac_log("Active key window not found");
                return;
            }

            [[LeonButton sharedInstance] createInWindow:window];
        }];

    ac_log("Diagnostic setup completed");
}

// ==========================================
// LOGOS
// ==========================================

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;

    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.rootViewController) {
            [[LeonButton sharedInstance] createInWindow:self];
        }
    });
}

%end

// ==========================================
// CONSTRUCTOR
// ==========================================

%ctor {
    @autoreleasepool {
        ac_log("333 DYLIB LOADED");

        %init();

        setup_diagnostics();

        log_loaded_unityframework();
    }
}
