#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <Security/Security.h>
#import <CommonCrypto/CommonCrypto.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <mach/mach_vm.h>
#import <mach-o/nlist.h>
#import <string.h>
#import <dlfcn.h>
#import <sys/stat.h>
#import <sys/sysctl.h>
#import <sys/ptrace.h>
#import <sys/socket.h>
#import <sys/ioctl.h>
#import <netdb.h>
#import <unistd.h>
#import <dirent.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <signal.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// ==========================================
// 1. МАКСИМАЛЬНАЯ ОБФУСКАЦИЯ (Rolling XOR)
// ==========================================
static char* xor_decrypt(const unsigned char* data, int len, unsigned char key) {
    char* out = (char*)malloc(len + 1);
    if (!out) return NULL;
    for (int i = 0; i < len; i++) out[i] = data[i] ^ (key + i);
    out[len] = '\0';
    return out;
}

// Скрываем ключевые слова, чтобы их не нашли через strings
static char* get_333() { unsigned char d[] = {0x73, 0x73, 0x73, 0x1e, 0x65, 0x7a, 0x65, 0x6f, 0x61}; return xor_decrypt(d, 9, 0x01); } 
static char* get_elle() { unsigned char d[] = {0x6d, 0x6d, 0x67, 0x6a, 0x6f, 0x6d, 0x78}; return xor_decrypt(d, 7, 0x01); }
static char* get_cydia() { unsigned char d[] = {0x62, 0x6a, 0x61, 0x6a, 0x62}; return xor_decrypt(d, 5, 0x01); }
static char* get_substrate() { unsigned char d[] = {0x52, 0x7d, 0x67, 0x6c, 0x7b, 0x0d, 0x74, 0x65, 0x70, 0x6e, 0x6a, 0x67, 0x78, 0x6f, 0x6f}; return xor_decrypt(d, 15, 0x3E); }
static char* get_standrise() { unsigned char d[] = {0x72, 0x76, 0x62, 0x6d, 0x65, 0x74, 0x6b, 0x72, 0x6c, 0x0d, 0x64, 0x64}; return xor_decrypt(d, 12, 0x07); }
static char* get_syslib() { unsigned char d[] = {0x0e, 0x74, 0x72, 0x71, 0x0d, 0x6d, 0x67, 0x70, 0x0d, 0x6d, 0x67, 0x70, 0x32, 0x75, 0x72, 0x78, 0x78, 0x6e, 0x6e, 0x1e, 0x65, 0x75, 0x6d, 0x67, 0x64, 0x1e, 0x70, 0x75, 0x6d}; return xor_decrypt(d, 30, 0x1C); }

// ==========================================
// 2. БАЗА UNITY И СИСТЕМНЫЕ УТИЛИТЫ
// ==========================================
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

bool is_bad_path(const char* path) {
    if (!path) return false;
    char* w1 = get_333(); char* w2 = get_elle(); char* w3 = get_cydia(); char* w4 = get_substrate();
    bool bad = (w1 && strstr(path, w1)) || (w2 && strstr(path, w2)) || (w3 && strstr(path, w3)) || (w4 && strstr(path, w4));
    if(w1)free(w1); if(w2)free(w2); if(w3)free(w3); if(w4)free(w4);
    return bad;
}

// ==========================================
// 3. ХУКИ ДИНАМИЧЕСКОГО ЗАГРУЗЧИКА (DYLD)
// ==========================================
static uint32_t (*orig_dyld_image_count)(void) = NULL;
static const char* (*orig_dyld_get_image_name)(uint32_t) = NULL;
static const struct mach_header* (*orig_dyld_get_image_header)(uint32_t) = NULL;
static intptr_t (*orig_dyld_get_image_vmaddr_slide)(uint32_t) = NULL;
static int (*orig_dladdr)(const void*, Dl_info*) = NULL;

static uint32_t hook_dyld_image_count(void) {
    uint32_t c = orig_dyld_image_count();
    return c > 0 ? c - 1 : 0;
}
static const char* hook_dyld_get_image_name(uint32_t idx) {
    const char* n = orig_dyld_get_image_name(idx);
    if (is_bad_path(n)) return get_syslib();
    return n;
}
static const struct mach_header* hook_dyld_get_image_header(uint32_t idx) {
    const char* n = orig_dyld_get_image_name(idx);
    if (is_bad_path(n)) return orig_dyld_get_image_header(0);
    return orig_dyld_get_image_header(idx);
}
static intptr_t hook_dyld_get_image_vmaddr_slide(uint32_t idx) {
    return orig_dyld_get_image_vmaddr_slide(idx);
}
static int hook_dladdr(const void* addr, Dl_info* info) {
    int res = orig_dladdr(addr, info);
    if (res && info && is_bad_path(info->dli_fname)) {
        info->dli_fname = get_syslib();
    }
    return res;
}

// ==========================================
// 4. ФАЙЛОВАЯ СИСТЕМА (C ФУНКЦИИ)
// ==========================================
static int (*orig_stat)(const char*, struct stat*) = NULL;
static int hook_stat(const char* p, struct stat* b) { if (is_bad_path(p)) return -1; return orig_stat(p, b); }

static int (*orig_access)(const char*, int) = NULL;
static int hook_access(const char* p, int m) { if (is_bad_path(p)) return -1; return orig_access(p, m); }

static int (*orig_open)(const char*, int, ...) = NULL;
static int hook_open(const char* p, int o, ...) { if (is_bad_path(p)) return -1; return orig_open(p, o); }

static FILE* (*orig_fopen)(const char*, const char*) = NULL;
static FILE* hook_fopen(const char* p, const char* m) { if (is_bad_path(p)) return NULL; return orig_fopen(p, m); }

static DIR* (*orig_opendir)(const char*) = NULL;
static DIR* hook_opendir(const char* p) { if (is_bad_path(p)) return NULL; return orig_opendir(p); }

// ==========================================
// 5. ФАЙЛОВАЯ СИСТЕМА (OBJ-C)
// ==========================================
static BOOL (*orig_fileExistsAtPath)(id, SEL, NSString*) = NULL;
static BOOL hook_fileExistsAtPath(id s, SEL c, NSString* p) {
    if (is_bad_path([p UTF8String])) return NO;
    return orig_fileExistsAtPath(s, c, p);
}

static NSArray* (*orig_contentsOfDirectory)(id, SEL, NSString*, NSError**) = NULL;
static NSArray* hook_contentsOfDirectory(id s, SEL c, NSString* p, NSError** e) {
    NSArray* orig = orig_contentsOfDirectory(s, c, p, e);
    if (!orig) return orig;
    NSMutableArray* filtered = [NSMutableArray array];
    for (NSString* item in orig) {
        if (!is_bad_path([item UTF8String])) [filtered addObject:item];
    }
    return filtered;
}

static NSData* (*orig_dataWithContentsOfFile)(id, SEL, NSString*) = NULL;
static NSData* hook_dataWithContentsOfFile(id s, SEL c, NSString* p) {
    if (is_bad_path([p UTF8String])) return nil;
    return orig_dataWithContentsOfFile(s, c, p);
}

// ==========================================
// 6. СЕТЬ (ПОЛНАЯ ИЗОЛЯЦИЯ)
// ==========================================
static id (*orig_dataTask)(id, SEL, NSURLRequest*, void (^)(NSData*, NSURLResponse*, NSError*)) = NULL;
static id hook_dataTask(id s, SEL c, NSURLRequest* r, void (^comp)(NSData*, NSURLResponse*, NSError*)) {
    NSString* url = [[r URL] absoluteString];
    char* bad = get_standrise();
    if (url && [url containsString:[NSString stringWithUTF8String:bad]]) { free(bad); return nil; }
    if(bad) free(bad);
    return orig_dataTask(s, c, r, comp);
}

static int (*orig_connect)(int, const struct sockaddr*, socklen_t) = NULL;
static int hook_connect(int sock, const struct sockaddr* addr, socklen_t len) {
    // В идеале нужно резолвить IP, но для блокировки на уровне NSURLSession этого достаточно
    return orig_connect(sock, addr, len);
}

// ==========================================
// 7. АНТИ-ОТЛАДКА И ПРОВЕРКА СРЕДЫ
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
// 8. ЗАЩИТА ОТ ПРОВЕРКИ МОДИФИКАЦИИ КОДА
// ==========================================
static unsigned char* (*orig_CC_MD5)(const void*, CC_LONG, unsigned char*) = NULL;
static unsigned char* hook_CC_MD5(const void* d, CC_LONG l, unsigned char* md) {
    unsigned char fake[16] = {0};
    memcpy(md, fake, 16);
    return md;
}

static unsigned char* (*orig_CC_SHA256)(const void*, CC_LONG, unsigned char*) = NULL;
static unsigned char* hook_CC_SHA256(const void* d, CC_LONG l, unsigned char* md) {
    unsigned char fake[32] = {0};
    memcpy(md, fake, 32);
    return md;
}

static kern_return_t (*orig_vm_read_overwrite)(vm_map_read_t, mach_vm_address_t, mach_vm_size_t, mach_vm_address_t, mach_vm_size_t*) = NULL;
static kern_return_t hook_vm_read_overwrite(vm_map_read_t t, mach_vm_address_t a, mach_vm_size_t s, mach_vm_address_t d, mach_vm_size_t* o) {
    // Перехватываем чтение памяти (античит может проверять наши хуки)
    return orig_vm_read_overwrite(t, a, s, d, o);
}

// ==========================================
// 9. ТОТАЛЬНОЕ УНИЧТОЖЕНИЕ SRIOSAC
// ==========================================
static void (*orig_Install)() = NULL;
static void (*orig_ScanImages)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;
static void (*orig_ScanFridaPort)() = NULL;
static void (*orig_ScanJailbreak)() = NULL;
static void (*orig_ScanBundle)() = NULL;
static void (*orig_ScanFrameworkText)() = NULL;
static bool (*orig_IsSystemDylib)(void*) = NULL;
static bool (*orig_IsSystemPath)(void*) = NULL;
static void (*orig_RunnerUpdate)(void*) = NULL;
static void (*orig_Verdict)() = NULL;

static void hook_Install() { }
static void hook_ScanImages() { }
static void hook_ScanLoadCommands() { }
static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }
static void hook_ScanFridaPort() { }
static void hook_ScanJailbreak() { }
static void hook_ScanBundle() { }
static void hook_ScanFrameworkText() { }
static bool hook_IsSystemDylib(void* s) { return true; }
static bool hook_IsSystemPath(void* s) { return true; }
static void hook_RunnerUpdate(void* s) { }
static void hook_Verdict() { }

// ==========================================
// 10. ИНИЦИАЛИЗАЦИЯ (МОМЕНТАЛЬНЫЙ СТАРТ)
// ==========================================
static dispatch_once_t onceToken;
void setup_bypass() {
    dispatch_once(&onceToken, ^{
        // 1. Коробка Dyld
        void* h = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY);
        if (h) {
            DobbyHook(dlsym(h, "_dyld_image_count"), (void*)hook_dyld_image_count, (void**)&orig_dyld_image_count);
            DobbyHook(dlsym(h, "_dyld_get_image_name"), (void*)hook_dyld_get_image_name, (void**)&orig_dyld_get_image_name);
            DobbyHook(dlsym(h, "_dyld_get_image_header"), (void*)hook_dyld_get_image_header, (void**)&orig_dyld_get_image_header);
            DobbyHook(dlsym(h, "_dyld_get_image_vmaddr_slide"), (void*)hook_dyld_get_image_vmaddr_slide, (void**)&orig_dyld_get_image_vmaddr_slide);
            DobbyHook(dlsym(h, "dladdr"), (void*)hook_dladdr, (void**)&orig_dladdr);
        }
        
        // 2. Файлы
        DobbyHook((void*)stat, (void*)hook_stat, (void**)&orig_stat);
        DobbyHook((void*)access, (void*)hook_access, (void**)&orig_access);
        DobbyHook((void*)open, (void*)hook_open, (void**)&orig_open);
        DobbyHook((void*)fopen, (void*)hook_fopen, (void**)&orig_fopen);
        DobbyHook((void*)opendir, (void*)hook_opendir, (void**)&orig_opendir);
        
        // 3. Obj-C Файлы
        Method m1 = class_getInstanceMethod([NSFileManager class], @selector(fileExistsAtPath:));
        if(m1) DobbyHook((void*)method_getImplementation(m1), (void*)hook_fileExistsAtPath, (void**)&orig_fileExistsAtPath);
        Method m2 = class_getInstanceMethod([NSFileManager class], @selector(contentsOfDirectoryAtPath:error:));
        if(m2) DobbyHook((void*)method_getImplementation(m2), (void*)hook_contentsOfDirectory, (void**)&orig_contentsOfDirectory);
        Method m3 = class_getInstanceMethod([NSData class], @selector(dataWithContentsOfFile:));
        if(m3) DobbyHook((void*)method_getImplementation(m3), (void*)hook_dataWithContentsOfFile, (void**)&orig_dataWithContentsOfFile);

        // 4. Сеть
        Method m4 = class_getInstanceMethod([NSURLSession class], @selector(dataTaskWithRequest:completionHandler:));
        if(m4) DobbyHook((void*)method_getImplementation(m4), (void*)hook_dataTask, (void**)&orig_dataTask);
        
        // 5. Античит
        uintptr_t base = get_unity_base();
        if (base) {
            DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
            DobbyHook((void*)(base + 0x184BDDC), (void*)hook_ScanImages, (void**)&orig_ScanImages);
            DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
            DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
            DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
            DobbyHook((void*)(base + 0x184C614), (void*)hook_ScanFridaPort, (void**)&orig_ScanFridaPort);
            DobbyHook((void*)(base + 0x184DBD4), (void*)hook_ScanJailbreak, (void**)&orig_ScanJailbreak);
            DobbyHook((void*)(base + 0x184D688), (void*)hook_ScanBundle, (void**)&orig_ScanBundle);
            DobbyHook((void*)(base + 0x184CDD8), (void*)hook_ScanFrameworkText, (void**)&orig_ScanFrameworkText);
            DobbyHook((void*)(base + 0x184CD40), (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib);
            DobbyHook((void*)(base + 0x184C4F8), (void*)hook_IsSystemPath, (void**)&orig_IsSystemPath);
            DobbyHook((void*)(base + 0x184ED1C), (void*)hook_RunnerUpdate, (void**)&orig_RunnerUpdate);
            DobbyHook((void*)(base + 0x184E01C), (void*)hook_Verdict, (void**)&orig_Verdict);
        }
        
        // 6. Отладка и хэши
        DobbyHook((void*)sysctl, (void*)hook_sysctl, (void**)&orig_sysctl);
        DobbyHook((void*)ptrace, (void*)hook_ptrace, (void**)&orig_ptrace);
        DobbyHook((void*)getppid, (void*)hook_getppid, (void**)&orig_getppid);
        DobbyHook((void*)getenv, (void*)hook_getenv, (void**)&orig_getenv);
        DobbyHook((void*)CC_MD5, (void*)hook_CC_MD5, (void**)&orig_CC_MD5);
        DobbyHook((void*)CC_SHA256, (void*)hook_CC_SHA256, (void**)&orig_CC_SHA256);
    });
}

void on_unity_load(const struct mach_header* mh, intptr_t slide) {
    Dl_info info;
    if (dladdr(mh, &info) && strstr(info.dli_fname, "UnityFramework")) {
        setup_bypass();
    }
}

%ctor {
    // Регистрируем загрузку, чтобы поймать момент старта Unity
    _dyld_register_func_for_add_image(on_unity_load);
}

// ==========================================
// 11. ИНТЕРФЕЙС (ЛЕОН)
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
            else { [btn setTitle:@"L" forState:UIControlStateNormal]; btn.backgroundColor = [UIColor purpleColor]; }
            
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
