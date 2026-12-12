#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import "dobby.h"
#import "Menu.h"
#import "leon.h"

// --- БАЗА UNITY ---
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) return _dyld_get_image_vmaddr_slide(i);
    }
    return 0;
}

// ==========================================
// 1. СКРЫТИЕ ИМЕН БИБЛИОТЕК ОТ DYLD
// ==========================================
static const char* (*orig_dyld_get_image_name)(uint32_t idx) = NULL;
static const char* hook_dyld_get_image_name(uint32_t idx) {
    if (!orig_dyld_get_image_name) return "/usr/lib/libSystem.B.dylib";
    const char* name = orig_dyld_get_image_name(idx);
    if (name && (strstr(name, "333") || strstr(name, "ElleKit") || strstr(name, "CydiaSubstrate"))) {
        return "/usr/lib/libSystem.B.dylib";
    }
    return name;
}

// ==========================================
// 2. ЗАГЛУШКИ ДЛЯ АНТИЧИТА
// ==========================================
// SRIosAc
static void (*orig_Install)() = NULL;
static void (*orig_ScanImages)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_ScanBundle)() = NULL;
static void (*orig_ScanFrameworkText)() = NULL;
static void (*orig_ScanJailbreak)() = NULL;
static void (*orig_ScanFridaPort)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;
static bool (*orig_IsSystemDylib)(void*) = NULL;
static bool (*orig_IsSystemPath)(void*) = NULL;
static void (*orig_Verdict)() = NULL;

// Фоновые процессы и Менеджер
static void (*orig_RunnerUpdate)(void*) = NULL;
static void (*orig_WatcherCreate)() = NULL;
static void (*orig_ACM_Init)(void*) = NULL;

// Наши пустые функции
static void hook_Install() { }
static void hook_ScanImages() { }
static void hook_ScanLoadCommands() { }
static void hook_ScanBundle() { }
static void hook_ScanFrameworkText() { }
static void hook_ScanJailbreak() { }
static void hook_ScanFridaPort() { }
static void hook_Report(void* s, void* t, void* d) { }
static void hook_Post(void* s, void* t, void* d) { }
static bool hook_IsSystemDylib(void* s) { return true; }
static bool hook_IsSystemPath(void* s) { return true; }
static void hook_Verdict() { }
static void hook_RunnerUpdate(void* s) { }
static void hook_WatcherCreate() { }
static void hook_ACM_Init(void* s) { }

void setup_bypass() {
    uintptr_t base = get_unity_base();
    if (!base) return;

    // SRIosAc Сканеры
    DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
    DobbyHook((void*)(base + 0x184BDDC), (void*)hook_ScanImages, (void**)&orig_ScanImages);
    DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
    DobbyHook((void*)(base + 0x184D688), (void*)hook_ScanBundle, (void**)&orig_ScanBundle);
    DobbyHook((void*)(base + 0x184CDD8), (void*)hook_ScanFrameworkText, (void**)&orig_ScanFrameworkText);
    DobbyHook((void*)(base + 0x184DBD4), (void*)hook_ScanJailbreak, (void**)&orig_ScanJailbreak);
    DobbyHook((void*)(base + 0x184C614), (void*)hook_ScanFridaPort, (void**)&orig_ScanFridaPort);
    DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
    DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
    DobbyHook((void*)(base + 0x184CD40), (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib);
    DobbyHook((void*)(base + 0x184C4F8), (void*)hook_IsSystemPath, (void**)&orig_IsSystemPath);
    DobbyHook((void*)(base + 0x184DFB8), (void*)hook_Verdict, (void**)&orig_Verdict); 

    // Отключаем таймер (SRIosAc.Runner.Update)
    DobbyHook((void*)(base + 0x184ED1C), (void*)hook_RunnerUpdate, (void**)&orig_RunnerUpdate);

    // Отключаем следящего за файлами (FilesWatcherAutoStarter.Create)
    DobbyHook((void*)(base + 0x184AF98), (void*)hook_WatcherCreate, (void**)&orig_WatcherCreate);

    // Отключаем инициализацию AntiCheatManager
    DobbyHook((void*)(base + 0x1849068), (void*)hook_ACM_Init, (void**)&orig_ACM_Init);
}

// ==========================================
// 3. ЗАПУСК
// ==========================================
%ctor {
    // Сразу хукаем dyld (скрываем файлы)
    void *h = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY);
    if (h) {
        DobbyHook(dlsym(h, "_dyld_get_image_name"), (void*)hook_dyld_get_image_name, (void**)&orig_dyld_get_image_name);
    }
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            setup_bypass();
        });
    });
}
%end

// ==========================================
// 4. КНОПКА ЛЕОНА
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
