#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import "Menu.h"
#import "leon.h"

// Заглушка состояния для Menu.mm, чтобы меню отображало статус OK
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

EngineState g_EngineState = { EngineStatus_OK, YES, YES, 14, 0, {0} };

// ==========================================
// LEON BUTTON
// ==========================================
@interface LeonButton : NSObject
@property (nonatomic, strong) UIButton *button;
@property (nonatomic, weak) UIWindow *window;
+ (instancetype)sharedInstance;
- (void)createInWindow:(UIWindow *)window;
@end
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

@implementation LeonButton
// ---------- IL2CPP ----------
extern "C" {
    void *il2cpp_domain_get(void);
    void *il2cpp_domain_assembly_open(void *domain, const char *name);
    void *il2cpp_assembly_get_image(void *assembly);
    void *il2cpp_class_from_name(void *image, const char *ns, const char *name);
    void *il2cpp_class_get_method_from_name(void *klass, const char *name, int argsCount);
    const char *il2cpp_string_chars(void *str);
}

+ (instancetype)sharedInstance {
    static LeonButton *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LeonButton alloc] init];
    });
    return instance;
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
static void hook_Report(void *type, void *detail) {
    const char *t = type ? il2cpp_string_chars(type) : "NULL";
    const char *d = detail ? il2cpp_string_chars(detail) : "NULL";
    ac_log("Report CALLED: type=%s detail=%s", t, d);
    if (orig_Report) orig_Report(type, detail);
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
static void hook_AntiCheat_FBGDAHCFGFDFCCD(void *self) {
    ac_log("AntiCheatManager::FBGDAHCFGFDFCCD CALLED");
    if (orig_AntiCheat_FBGDAHCFGFDFCCD) orig_AntiCheat_FBGDAHCFGFDFCCD(self);
}

    [self.button addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.button addGestureRecognizer:pan];
static void hook_AntiCheat_DFGGDBEHCEGBAED(void *self) {
    ac_log("AntiCheatManager::DFGGDBEHCEGBAED CALLED");
    if (orig_AntiCheat_DFGGDBEHCEGBAED) orig_AntiCheat_DFGGDBEHCEGBAED(self);
}

    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];
static void hook_AntiCheat_GCHEFGHGDBCFHGC(void *self) {
    ac_log("AntiCheatManager::GCHEFGHGDBCFHGC CALLED");
    if (orig_AntiCheat_GCHEFGHGDBCFHGC) orig_AntiCheat_GCHEFGHGDBCFHGC(self);
}

- (void)handleTap {
    Class menuClass = NSClassFromString(@"Menu");
    SEL selector = NSSelectorFromString(@"showMenu:");
    if (menuClass && [menuClass respondsToSelector:selector]) {
        [menuClass performSelectorOnMainThread:selector withObject:nil waitUntilDone:NO];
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

- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    UIView *superview = view.superview;
    if (!superview) return;
// ---------- УСТАНОВКА ХУКОВ ----------
static void install_ac_hooks(void) {
    ac_log("install_ac_hooks START");

    CGPoint translation = [gesture translationInView:superview];
    CGPoint center = view.center;
    center.x += translation.x;
    center.y += translation.y;
    uintptr_t base = find_unityframework_base();
    if (!base) {
        ac_log("UnityFramework base NOT found");
        return;
    }
    ac_log("UnityFramework base = 0x%lx", (unsigned long)base);

    CGFloat halfWidth = CGRectGetWidth(view.bounds) / 2;
    CGFloat halfHeight = CGRectGetHeight(view.bounds) / 2;
    center.x = MAX(halfWidth, MIN(CGRectGetWidth(superview.bounds) - halfWidth, center.x));
    center.y = MAX(halfHeight, MIN(CGRectGetHeight(superview.bounds) - halfHeight, center.y));
    MSHookFunction((void *)(base + 0x184C970), (void *)hook_ScanLoadCommands, (void **)&orig_ScanLoadCommands);
    MSHookFunction((void *)(base + 0x184C2C0), (void *)hook_Report, (void **)&orig_Report);
    MSHookFunction((void *)(base + 0x1849068), (void *)hook_AntiCheat_FBGDAHCFGFDFCCD, (void **)&orig_AntiCheat_FBGDAHCFGFDFCCD);
    MSHookFunction((void *)(base + 0x1849CF4), (void *)hook_AntiCheat_DFGGDBEHCEGBAED, (void **)&orig_AntiCheat_DFGGDBEHCEGBAED);
    MSHookFunction((void *)(base + 0x184A170), (void *)hook_AntiCheat_GCHEFGHGDBCFHGC, (void **)&orig_AntiCheat_GCHEFGHGDBCFHGC);

    view.center = center;
    [gesture setTranslation:CGPointZero inView:superview];
    ac_log("AC hooks installed");
}

// ---------- КНОПКА (как было) ----------
@interface LeonButton : NSObject
@property (nonatomic, strong) UIButton *button;
@property (nonatomic, weak) UIWindow *window;
+ (instancetype)sharedInstance;
- (void)createInWindow:(UIWindow *)window;
@end

@implementation LeonButton
// ... оставь как в твоём коде ...
@end

// ==========================================
// LOGOS HOOKS
// ==========================================
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
@@ -134,5 +128,7 @@ EngineState g_EngineState = { EngineStatus_OK, YES, YES, 14, 0, {0} };
%ctor {
    @autoreleasepool {
        %init();
        ac_log("DYLIB LOADED");
        install_ac_hooks();
    }
}
