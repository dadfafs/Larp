#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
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

// ---------- IL2CPP ----------
extern "C" {
    void *il2cpp_domain_get(void);
    void *il2cpp_domain_assembly_open(void *domain, const char *name);
    void *il2cpp_assembly_get_image(void *assembly);
    void *il2cpp_class_from_name(void *image, const char *ns, const char *name);
    void *il2cpp_class_get_method_from_name(void *klass, const char *name, int argsCount);
    const char *il2cpp_string_chars(void *str);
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
    const char *t = type ? il2cpp_string_chars(type) : "NULL";
    const char *d = detail ? il2cpp_string_chars(detail) : "NULL";
    ac_log("Report CALLED: type=%s detail=%s", t, d);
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

%ctor {
    @autoreleasepool {
        %init();
        ac_log("DYLIB LOADED");
        install_ac_hooks();
    }
}
