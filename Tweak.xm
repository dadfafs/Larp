#import <UIKit/UIKit.h>
#import <substrate.h>
#import <mach-o/dyld.h>
#import "Menu.h"

// Получаем базовый адрес движка игры
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            return _dyld_get_image_vmaddr_slide(i);
        }
    }
    return 0;
}

// --- ХУКИ АНТИЧИТА (SRIosAc) ---

// 1. Отключаем сканер файлов
static void (*orig_ScanLoadCommands)() = NULL;
static void hook_ScanLoadCommands() { /* Ничего не делаем */ }

// 2. Отключаем сканер картинок
static void (*orig_ScanImages)() = NULL;
static void hook_ScanImages() { /* Ничего не делаем */ }

// 3. Говорим, что все файлы системные
static bool (*orig_IsSystemDylib)(void*) = NULL;
static bool hook_IsSystemDylib(void* str) { return true; }

// 4. Отключаем создание отчета
static void (*orig_Report)(void*, void*, void*) = NULL;
static void hook_Report(void* self, void* type, void* detail) { /* Ничего не делаем */ }

// 5. Отключаем отправку на сервер (Post)
static void (*orig_Post)(void*, void*) = NULL;
static void hook_Post(void* self, void* type, void* detail) { /* Ничего не делаем */ }

// 6. Убиваем фоновый таймер античита (Runner.Update)
static void (*orig_Update)(void*) = NULL;
static void hook_Update(void* self) { /* Таймер не тикает, сканер не запускается */ }

void bypass_anticheat() {
    uintptr_t base = get_unity_base();
    if (!base) return;

    // Хукаем все методы класса SRIosAc
    MSHookFunction((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
    MSHookFunction((void*)(base + 0x184BDDC), (void*)hook_ScanImages, (void**)&orig_ScanImages);
    MSHookFunction((void*)(base + 0x184CD40), (void*)hook_IsSystemDylib, (void**)&orig_IsSystemDylib);
    MSHookFunction((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
    MSHookFunction((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
    
    // Убиваем таймер обновления (Runner.Update)
    MSHookFunction((void*)(base + 0x184ED1C), (void*)hook_Update, (void**)&orig_Update);
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    // Ждем 2 секунды, чтобы движок загрузился, и ставим хуки
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        bypass_anticheat();
    });
}
%end

// --- КНОПКА ЛЕОНА ---
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60);
            
            UIImage *leonImage = nil;
            NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
            NSString *path1 = [bundlePath stringByAppendingPathComponent:@"icon.png"];
            leonImage = [UIImage imageWithContentsOfFile:path1];
            if (!leonImage) leonImage = [UIImage imageNamed:@"icon.png"];
            
            if (leonImage) {
                [button setImage:leonImage forState:UIControlStateNormal];
            } else {
                [button setTitle:@"L" forState:UIControlStateNormal];
                button.backgroundColor = [UIColor purpleColor];
            }
            
            UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
            [button addGestureRecognizer:pan];
            [button addTarget:[Menu class] action:@selector(showMenu:) forControlEvents:UIControlEventTouchUpInside];
            
            [self addSubview:button];
            [self bringSubviewToFront:button];
        });
    });
}

%new
- (void)drag:(UIPanGestureRecognizer *)pan {
    UIView *view = pan.view;
    CGPoint translation = [pan translationInView:view.superview];
    CGPoint newCenter = CGPointMake(view.center.x + translation.x, view.center.y + translation.y);
    
    CGFloat halfW = view.bounds.size.width / 2;
    CGFloat halfH = view.bounds.size.height / 2;
    newCenter.x = MAX(halfW, MIN(view.superview.bounds.size.width - halfW, newCenter.x));
    newCenter.y = MAX(halfH, MIN(view.superview.bounds.size.height - halfH, newCenter.y));
    
    view.center = newCenter;
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view];
}
%end
