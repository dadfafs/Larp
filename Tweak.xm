#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <stdarg.h>
#import <stdio.h>
#import <string.h>
#import <stdint.h>
#import "Menu.h"
#import "leon.h"

#ifndef PAGE_SIZE
#define PAGE_SIZE 4096
#endif

// ---------- ЛОГ В 3.txt ----------
static void ac_log(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:[NSString stringWithUTF8String:fmt] arguments:args];
    va_end(args);
    if (!msg) msg = @"<invalid>";
    NSLog(@"[ACLOG] %@", msg);

    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *path = [docs stringByAppendingPathComponent:@"3.txt"];
    FILE *f = fopen([path UTF8String], "a");
    if (f) {
        fprintf(f, "%s\n", [msg UTF8String]);
        fclose(f);
    }
}

// ---------- КНОПКА ----------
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
    self.button.frame = CGRectMake(CGRectGetWidth(bounds) - size - 20, CGRectGetHeight(bounds) / 2 + safeTop, size, size);
    self.button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;

    NSData *imageData = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    UIImage *image = imageData ? [UIImage imageWithData:imageData] : nil;
    if (image) {
        [self.button setImage:image forState:UIControlStateNormal];
    } else {
        [self.button setTitle:@"L" forState:UIControlStateNormal];
        self.button.backgroundColor = UIColor.purpleColor;
    }

    [self.button addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.button addGestureRecognizer:pan];

    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];
}

- (void)handleTap {
    Class menuClass = NSClassFromString(@"Menu");
    SEL selector = NSSelectorFromString(@"showMenu:");
    if (menuClass && [menuClass respondsToSelector:selector]) {
        [menuClass performSelectorOnMainThread:selector withObject:nil waitUntilDone:NO];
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
    center.x = MAX(halfWidth, MIN(CGRectGetWidth(superview.bounds) - halfWidth, center.x));
    center.y = MAX(halfHeight, MIN(CGRectGetHeight(superview.bounds) - halfHeight, center.y));

    view.center = center;
    [gesture setTranslation:CGPointZero inView:superview];
}

@end

// ---------- ХУК ОКНА ----------
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    UIWindow *window = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (window && window.rootViewController && window.isKeyWindow) {
            [[LeonButton sharedInstance] createInWindow:window];
        }
    });
}
%end

// ---------- КОНСТРУКТОР ----------
%ctor {
    @autoreleasepool {
        %init();
        ac_log("DYLIB LOADED");
    }
}
