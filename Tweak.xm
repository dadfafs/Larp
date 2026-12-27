#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <substrate.h>
#import "Menu.h"
#import "leon.h"

// ---------- ЛОГ В 3.txt ----------
static void ac_log(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:[NSString stringWithUTF8String:fmt] arguments:args];
    va_end(args);

    NSLog(@"[ACLOG] %@", msg);

    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *path = [docs stringByAppendingPathComponent:@"3.txt"];
    FILE *f = fopen([path UTF8String], "a");
    if (f) {
        fprintf(f, "%s\n", [msg UTF8String]);
        fclose(f);
    }
}

// ---------- ОРИГИНАЛЫ ----------
static void (*orig_ScanLoadCommands)(void);
static void (*orig_Report)(void *type, void *detail);
static void (*orig_AntiCheat_FBGDAHCFGFDFCCD)(void *self);
static void (*orig_AntiCheat_DFGGDBEHCEGBAED)(void *self);
static void (*orig_AntiCheat_GCHEFGHGDBCFHGC)(void *self);

// ---------- ХУКИ ----------
static void hook_ScanLoadCommands(void) {
    ac_log("ScanLoadCommands CALLED");
    if (orig_ScanLoadCommands) orig_ScanLoadCommands();
}

static void hook_Report(void *type, void *detail) {
    ac_log("Report CALLED");
    if (orig_Report) orig_Report(type, detail);
}

static void hook_AntiCheat_FBGDAHCFGFDFCCD(void *self) {
    ac_log("AntiCheatManager::FBGDAHCFGFDFCCD CALLED");
    if (orig_AntiCheat_FBGDAHCFGFDFCCD) orig_AntiCheat_FBGDAHCFGFDFCCD(self);
}

static void hook_AntiCheat_DFGGDBEHCEGBAED(void *self) {
    ac_log("AntiCheatManager::DFGGDBEHCEGBAED CALLED");
    if (orig_AntiCheat_DFGGDBEHCEGBAED) orig_AntiCheat_DFGGDBEHCEGBAED(self);
}

static void hook_AntiCheat_GCHEFGHGDBCFHGC(void *self) {
    ac_log("AntiCheatManager::GCHEFGHGDBCFHGC CALLED");
    if (orig_AntiCheat_GCHEFGHGDBCFHGC) orig_AntiCheat_GCHEFGHGDBCFHGC(self);
}

// ---------- ПОИСК БАЗЫ UnityFramework ----------
static uintptr_t find_unityframework_base(void) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            return (uintptr_t)_dyld_get_image_header(i);
        }
    }
    return 0;
}

// ---------- УСТАНОВКА ХУКОВ ----------
static void install_ac_hooks(void) {
    ac_log("install_ac_hooks START");

    uintptr_t base = find_unityframework_base();
    if (!base) {
        ac_log("UnityFramework base NOT found");
        return;
    }
    ac_log("UnityFramework base = 0x%lx", (unsigned long)base);

    MSHookFunction((void *)(base + 0x184C970), (void *)hook_ScanLoadCommands, (void **)&orig_ScanLoadCommands);
    MSHookFunction((void *)(base + 0x184C2C0), (void *)hook_Report, (void **)&orig_Report);
    MSHookFunction((void *)(base + 0x1849068), (void *)hook_AntiCheat_FBGDAHCFGFDFCCD, (void **)&orig_AntiCheat_FBGDAHCFGFDFCCD);
    MSHookFunction((void *)(base + 0x1849CF4), (void *)hook_AntiCheat_DFGGDBEHCEGBAED, (void **)&orig_AntiCheat_DFGGDBEHCEGBAED);
    MSHookFunction((void *)(base + 0x184A170), (void *)hook_AntiCheat_GCHEFGHGDBCFHGC, (void **)&orig_AntiCheat_GCHEFGHGDBCFHGC);

    ac_log("AC hooks installed");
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

// ---------- КОНСТРУКТОР ----------
__attribute__((constructor))
static void init_dylib(void) {
    @autoreleasepool {
        ac_log("DYLIB LOADED");
        install_ac_hooks();
    }
}
