
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <stdio.h>
#import <stdarg.h>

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
    EngineStatus_OK, YES, YES, 14, 0, {0}
};

// ==========================================
// FILE LOGGING
// ==========================================

static void LOG333(NSString *format, ...) {
    if (!format) return;

    va_list args;
    va_start(args, format);

    NSString *message = [[NSString alloc]
        initWithFormat:format
        arguments:args];

    va_end(args);

    if (!message) return;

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

    if (!documents) return;

    NSString *path =
        [documents stringByAppendingPathComponent:@"3.txt"];

    FILE *file = fopen(path.UTF8String, "a");

    if (file) {
        fprintf(file, "%s", line.UTF8String);
        fflush(file);
        fclose(file);
    }
}

// ==========================================
// UNITYFRAMEWORK DIAGNOSTICS
// ==========================================

static BOOL g_UnityFound = NO;

static void CheckUnityFramework(void) {
    uint32_t count = _dyld_image_count();

    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);

        if (name && strstr(name, "UnityFramework")) {
            if (!g_UnityFound) {
                g_UnityFound = YES;
                LOG333(@"UnityFramework loaded: %s", name);
            }
            return;
        }
    }

    LOG333(@"UnityFramework not found yet");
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

    UIImage *image = imageData
        ? [UIImage imageWithData:imageData]
        : nil;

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

static void RegisterDiagnostics(void) {
    LOG333(@"RegisterDiagnostics started");

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
        object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *notification) {

            LOG333(@"Application became active");
            CheckUnityFramework();
        }];

    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillResignActiveNotification
        object:nil
        queue:[NSOperationQueue mainQueue]
        usingBlock:^(NSNotification *notification) {

            LOG333(@"Application will resign active");
        }];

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
        dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{

            if (window &&
                window.rootViewController &&
                window.isKeyWindow) {

                LOG333(@"Key window found");

                [[LeonButton sharedInstance]
                    createInWindow:window];

                CheckUnityFramework();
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
    }
}
