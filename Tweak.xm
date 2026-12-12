#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <strings.h>
#import <sys/sysctl.h>
#import <unistd.h>
#import <objc/runtime.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// Ручное объявление ptrace (нет заголовка)
extern int ptrace(int request, pid_t pid, caddr_t addr, int data);

// ==========================================
// 1. БАЗА UNITY
// ==========================================
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

// ==========================================
// 2. ХУКИ СТРОК (C)
// ==========================================
static char* (*orig_strstr)(const char*, const char*) = NULL;
static char* hook_strstr(const char* hay, const char* needle) {
    if (!hay || !needle) return orig_strstr(hay, needle);
    if (strstr(needle, "333") || strstr(needle, "ElleKit") || strstr(needle, "Cydia") || strstr(needle, "Substrate")) return NULL;
    return orig_strstr(hay, needle);
}

static int (*orig_strcmp)(const char*, const char*) = NULL;
static int hook_strcmp(const char* s1, const char* s2) {
    if (!s1 || !s2) return orig_strcmp(s1, s2);
    if (strstr(s2, "333") || strstr(s2, "ElleKit") || strstr(s2, "Cydia") || strstr(s2, "Substrate")) return 1;
    return orig_strcmp(s1, s2);
}

static int (*orig_strcasecmp)(const char*, const char*) = NULL;
static int hook_strcasecmp(const char* s1, const char* s2) {
    if (!s1 || !s2) return orig_strcasecmp(s1, s2);
    if (strcasestr(s2, "333") || strcasestr(s2, "ElleKit") || strcasestr(s2, "Cydia") || strcasestr(s2, "Substrate")) return 1;
    return orig_strcasecmp(s1, s2);
}

// ==========================================
// 3. ХУКИ СТРОК (OBJ-C)
// ==========================================
static BOOL (*orig_containsString)(id, SEL, NSString*) = NULL;
static BOOL hook_containsString(id s, SEL c, NSString* arg) {
    NSString* selfStr = (NSString*)s;
    if ([selfStr containsString:@"333"] || [selfStr containsString:@"ElleKit"] || [selfStr containsString:@"Cydia"] || [selfStr containsString:@"Substrate"]) return NO;
    if ([arg containsString:@"333"] || [arg containsString:@"ElleKit"] || [arg containsString:@"Cydia"] || [arg containsString:@"Substrate"]) return NO;
    return orig_containsString(s, c, arg);
}

static BOOL (*orig_isEqualToString)(id, SEL, NSString*) = NULL;
static BOOL hook_isEqualToString(id s, SEL c, NSString* arg) {
    NSString* selfStr = (NSString*)s;
    if ([selfStr containsString:@"333"] || [selfStr containsString:@"ElleKit"] || [selfStr containsString:@"Cydia"] || [selfStr containsString:@"Substrate"]) return NO;
    if ([arg containsString:@"333"] || [arg containsString:@"ElleKit"] || [arg containsString:@"Cydia"] || [arg containsString:@"Substrate"]) return NO;
    return orig_isEqualToString(s, c, arg);
}

// ==========================================
// 4. ХУКИ DYLD (ЗАГОЛОВКИ)
// ==========================================
static const char* (*orig_dyld_get_image_name)(uint32_t) = NULL;
static const char* hook_dyld_get_image_name(uint32_t idx) {
    const char* name = orig_dyld_get_image_name(idx);
    if (name && (strstr(name, "333") || strstr(name, "ElleKit") || strstr(name, "Cydia") || strstr(name, "Substrate"))) {
        return "/usr/lib/libSystem.B.dylib";
    }
    return name;
}

static const struct mach_header* (*orig_dyld_get_image_header)(uint32_t) = NULL;
static const struct mach_header* hook_dyld_get_image_header(uint32_t idx) {
    const char* name = orig_dyld_get_image_name(idx);
    if (name && (strstr(name, "333") || strstr(name, "ElleKit") || strstr(name, "Cydia") || strstr(name, "Substrate"))) {
        return orig_dyld_get_image_header(0); 
    }
    return orig_dyld_get_image_header(idx);
}

// ==========================================
// 5. ФАЙЛЫ (OBJ-C)
// ==========================================
static BOOL (*orig_fileExistsAtPath)(id, SEL, NSString*) = NULL;
static BOOL hook_fileExistsAtPath(id s, SEL c, NSString* p) {
    if (p && ([p containsString:@"333"] || [p containsString:@"ElleKit"] || [p containsString:@"Cydia"] || [p containsString:@"Substrate"])) return NO;
    return orig_fileExistsAtPath(s, c, p);
}

static NSArray* (*orig_contentsOfDirectory)(id, SEL, NSString*, NSError**) = NULL;
static NSArray* hook_contentsOfDirectory(id s, SEL c, NSString* p, NSError** e) {
    NSArray* orig = orig_contentsOfDirectory(s, c, p, e);
    if (!orig) return orig;
    NSMutableArray* filtered = [NSMutableArray array];
    for (NSString* item in orig) {
        if (!([item containsString:@"333"] || [item containsString:@"ElleKit"] || [item containsString:@"Cydia"] || [item containsString:@"Substrate"])) [filtered addObject:item];
    }
    return filtered;
}

static NSData* (*orig_dataWithContentsOfFile)(id, SEL, NSString*) = NULL;
static NSData* hook_dataWithContentsOfFile(id s, SEL c, NSString* p) {
    if (p && ([p containsString:@"333"] || [p containsString:@"ElleKit"] || [p containsString:@"Cydia"] || [p containsString:@"Substrate"])) return nil;
    return orig_dataWithContentsOfFile(s, c, p);
}

// ==========================================
// 6. СЕТЬ
// ==========================================
static id (*orig_dataTask)(id, SEL, NSURLRequest*, void (^)(NSData*, NSURLResponse*, NSError*)) = NULL;
static id hook_dataTask(id s, SEL c, NSURLRequest* r, void (^comp)(NSData*, NSURLResponse*, NSError*)) {
    NSString* url = [[r URL] absoluteString];
    if (url && ([url containsString:@"standrise.cc"] || [url containsString:@"/api/ios/ac"])) return nil;
    return orig_dataTask(s, c, r, comp);
}

// ==========================================
// 7. АНТИ-ОТЛАДКА
// ==========================================
static int (*orig_sysctl)(int*, u_int, void*, size_t*, void*, size_t) = NULL;
static int hook_sysctl(int* name, u_int namelen, void* info, size_t* size, void* n, size_t ns) {
    if (namelen == 4 && name[0] == CTL_KERN && name[1] == KERN_PROC && name[2] == KERN_PROC_PID) {
        int res = orig_sysctl(name, namelen, info, size, n, ns);
        if (res == 0 && info) ((struct kinfo_proc*)info)->kp_proc.p_flag &= ~P_TRACED;
        return res;
    }
    return orig_sysctl(name, namelen, info, size, n, ns);
}

static int (*orig_ptrace)(int, pid_t, caddr_t, int) = NULL;
static int hook_ptrace(int r, pid_t p, caddr_t a, int d) { return 0; }

static pid_t (*orig_getppid)(void) = NULL;
static pid_t hook_getppid(void) { return 1; }

static char* (*orig_getenv)(const char*) = NULL;
static char* hook_getenv(const char* n) {
    if (n && (strcmp(n, "DYLD_INSERT_LIBRARIES") == 0 || strcmp(n, "DYLD_FRAMEWORK_PATH") == 0)) return NULL;
    return orig_getenv(n);
}

// ==========================================
// 8. АНТИЧИТ (SRIOSAC)
// ==========================================
static void (*orig_Install)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;
static bool (*orig_IsSystemDylib)(void*) = NULL;
static void (*orig_Verdict)() = NULL;

static void hook_Install() { }
static void hook_ScanLoadCommands() { }
static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }
static bool hook_IsSystemDylib(void* s) { return true; }
static void hook_Verdict() { }

// ==========================================
// 9. ИНИЦИАЛИЗАЦИЯ
// ==========================================
static dispatch_once_t onceToken;
void setup_bypass() {
    dispatch_once(&onceToken, ^{
        // Строки (с правильным приведением типов)
        DobbyHook((void*)(char* (*)(const char*, const char*))strstr, (void*)hook_strstr, (void**)&orig_strstr);
        DobbyHook((void*)(int (*)(const char*, const char*))strcmp, (void*)hook_strcmp, (void**)&orig_strcmp);
        DobbyHook((void*)(int (*)(const char*, const char*))strcasecmp, (void*)hook_strcasecmp, (void**)&orig_strcasecmp);
        
        // Obj-C Строки
        Method m0 = class_getInstanceMethod([NSString class], @selector(containsString:));
        if (m0) DobbyHook((void*)method_getImplementation(m0), (void*)hook_containsString, (void**)&orig_containsString);
        Method m1 = class_getInstanceMethod([NSString class], @selector(isEqualToString:));
        if (m1) DobbyHook((void*)method_getImplementation(m1), (void*)hook_isEqualToString, (void**)&orig_isEqualToString);

        // Dyld
        void *h = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY);
        if (h) {
            DobbyHook(dlsym(h, "_dyld_get_image_name"), (void*)hook_dyld_get_image_name, (void**)&orig_dyld_get_image_name);
            DobbyHook(dlsym(h, "_dyld_get_image_header"), (void*)hook_dyld_get_image_header, (void**)&orig_dyld_get_image_header);
        }

        // Файлы
        Method m2 = class_getInstanceMethod([NSFileManager class], @selector(fileExistsAtPath:));
        if (m2) DobbyHook((void*)method_getImplementation(m2), (void*)hook_fileExistsAtPath, (void**)&orig_fileExistsAtPath);
        Method m3 = class_getInstanceMethod([NSFileManager class], @selector(contentsOfDirectoryAtPath:error:));
        if (m3) DobbyHook((void*)method_getImplementation(m3), (void*)hook_contentsOfDirectory, (void**)&orig_contentsOfDirectory);
        Method m4 = class_getInstanceMethod([NSData class], @selector(dataWithContentsOfFile:));
        if (m4) DobbyHook((void*)method_getImplementation(m4), (void*)hook_dataWithContentsOfFile, (void**)&orig_dataWithContentsOfFile);

        // Сеть
        Method m5 = class_getInstanceMethod([NSURLSession class], @selector(dataTaskWithRequest:completionHandler:));
        if (m5) DobbyHook((void*)method_getImplementation(m5), (void*)hook_dataTask, (void**)&orig_dataTask);

        // Отладка
        DobbyHook((void*)sysctl, (void*)hook_sysctl, (void**)&orig_sysctl);
        DobbyHook((void*)ptrace, (void*)hook_ptrace, (void**)&orig_ptrace);
        DobbyHook((void*)getppid, (void*)hook_getppid, (void**)&orig_getppid);
        DobbyHook((void*)getenv, (void*)hook_getenv, (void**)&orig_getenv);

        // Античит
        uintptr_t base = get_unity_base();
        if (base) {
            DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
            DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
            DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
            DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
            DobbyHook((void*)(base + 0x184CD40), (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib);
            DobbyHook((void*)(base + 0x184E01C), (void*)hook_Verdict, (void**)&orig_Verdict);
        }
    });
}

void on_unity_load(const struct mach_header* mh, intptr_t slide) {
    Dl_info info;
    if (dladdr(mh, &info) && strstr(info.dli_fname, "UnityFramework")) {
        setup_bypass();
    }
}

%ctor {
    _dyld_register_func_for_add_image(on_unity_load);
}

// ==========================================
// 10. КНОПКА ЛЕОНА
// ==========================================
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t uiOnce;
    dispatch_once(&uiOnce, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIButton* btn = [UIButton buttonWithType:UIButtonTypeCustom];
            btn.frame = CGRectMake(20, 100, 60, 60);
            
            NSData* data = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
            UIImage* img = data ? [UIImage imageWithData:data] : nil;
            
            if (img) [btn setImage:img forState:UIControlStateNormal];
            else { 
                [btn setTitle:@"L" forState:UIControlStateNormal]; 
                btn.backgroundColor = [UIColor purpleColor]; 
            }
            
            UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [btn addGestureRecognizer:pan];
            [btn addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:btn];
            [self bringSubviewToFront:btn];
        });
    });
}

%new
- (void)drag:(UIPanGestureRecognizer*)pan {
    UIView* v = pan.view;
    CGPoint t = [pan translationInView:v.superview];
    CGPoint n = CGPointMake(v.center.x + t.x, v.center.y + t.y);
    CGFloat hw = v.bounds.size.width / 2;
    CGFloat hh = v.bounds.size.height / 2;
    n.x = MAX(hw, MIN(v.superview.bounds.size.width - hw, n.x));
    n.y = MAX(hh, MIN(v.superview.bounds.size.height - hh, n.y));
    v.center = n;
    [pan setTranslation:CGPointZero inView:v.superview];
    [v.superview bringSubviewToFront:v];
}
%end
