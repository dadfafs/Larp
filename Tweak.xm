#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import "dobby.h"
#import "Menu.h"

// --- ПОЛУЧЕНИЕ БАЗЫ UNITY ---
uintptr_t get_unity_base() {
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            return _dyld_get_image_vmaddr_slide(i);
        }
    }
    return 0;
}

// --- БАЙПАС АНТИЧИТА (SRIosAc) ---
static void (*orig_Install)() = NULL;
static void (*orig_ScanImages)() = NULL;
static void (*orig_ScanLoadCommands)() = NULL;
static void (*orig_Report)(void*, void*, void*) = NULL;
static void (*orig_Post)(void*, void*, void*) = NULL;

static void hook_Install() { }
static void hook_ScanImages() { }
static void hook_ScanLoadCommands() { }
static void hook_Report(void* self, void* type, void* detail) { }
static void hook_Post(void* self, void* type, void* detail) { }

void setup_bypass() {
    uintptr_t base = get_unity_base();
    if (!base) return;

    // Перехватываем функции античита по оффсетам из дампа
    DobbyHook((void*)(base + 0x184B8E8), (void*)hook_Install, (void**)&orig_Install);
    DobbyHook((void*)(base + 0x184BDDC), (void*)hook_ScanImages, (void**)&orig_ScanImages);
    DobbyHook((void*)(base + 0x184C970), (void*)hook_ScanLoadCommands, (void**)&orig_ScanLoadCommands);
    DobbyHook((void*)(base + 0x184C2C0), (void*)hook_Report, (void**)&orig_Report);
    DobbyHook((void*)(base + 0x184DD74), (void*)hook_Post, (void**)&orig_Post);
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    // Ждем 2 секунды (чтобы движок игры прогрузился) и ставим хуки
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        setup_bypass();
    });
}
%end

// --- ПЛАВАЮЩАЯ КНОПКА (ЛЕОН) ---
%hook UIWindow
- (void)makeKeyAndVisible {
    %orig;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60);
            
            // Ищем Леона в корне игры (файл должен называться icon.png)
            UIImage *leonImage = [UIImage imageNamed:@"icon.png"];
            
            if (leonImage) {
                [button setImage:leonImage forState:UIControlStateNormal];
            } else {
                [button setTitle:@"L" forState:UIControlStateNormal];
                button.backgroundColor = [UIColor purpleColor];
            }
            
            button.layer.cornerRadius = 30;
            button.clipsToBounds = YES;
            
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
    
    // Барьер, чтобы кнопка не улетала за края экрана
    CGFloat halfW = view.bounds.size.width / 2;
    CGFloat halfH = view.bounds.size.height / 2;
    newCenter.x = MAX(halfW, MIN(view.superview.bounds.size.width - halfW, newCenter.x));
    newCenter.y = MAX(halfH, MIN(view.superview.bounds.size.height - halfH, newCenter.y));
    
    view.center = newCenter;
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view];
}
%end
