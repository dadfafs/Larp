#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import <dlfcn.h>
#import "Menu.h"

// ==========================================
// 1. КОРОБКА: СКРЫВАЕМ НАШ DYLIB ОТ АНТИЧИТА
// ==========================================

// Оригинальные функции, которые мы перехватим
static uint32_t (*orig_dyld_image_count)(void) = NULL;
static const char* (*orig_dyld_get_image_name)(uint32_t image_index) = NULL;

// Наши "врущие" функции
static uint32_t hook_dyld_image_count(void) {
    // Говорим античиту, что загружено на 1 библиотеку меньше (прячем наш dylib)
    uint32_t count = orig_dyld_image_count();
    return count > 0 ? count - 1 : 0; 
}

static const char* hook_dyld_get_image_name(uint32_t image_index) {
    const char* name = orig_dyld_get_image_name(image_index);
    if (name) {
        // Если античит пытается прочитать имя нашего dylib или сабстрата - подменяем на системную библиотеку
        if (strstr(name, "333.dylib") || strstr(name, "CydiaSubstrate")) {
            return "/usr/lib/libSystem.B.dylib"; 
        }
    }
    return name;
}

// Функция для подмены адресов (без Substrate, чисто через память)
void hook_dyld() {
    void *handle = dlopen("/usr/lib/libSystem.B.dylib", RTLD_LAZY);
    if (handle) {
        void *count_addr = dlsym(handle, "_dyld_image_count");
        void *name_addr = dlsym(handle, "_dyld_get_image_name");
        
        if (count_addr) {
            vm_protect(mach_task_self(), (mach_vm_address_t)count_addr, sizeof(void*), false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
            vm_write(mach_task_self(), (mach_vm_address_t)count_addr, (vm_offset_t)&hook_dyld_image_count, sizeof(void*));
            vm_protect(mach_task_self(), (mach_vm_address_t)count_addr, sizeof(void*), false, VM_PROT_READ | VM_PROT_EXECUTE);
        }
        if (name_addr) {
            vm_protect(mach_task_self(), (mach_vm_address_t)name_addr, sizeof(void*), false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
            vm_write(mach_task_self(), (mach_vm_address_t)name_addr, (vm_offset_t)&hook_dyld_get_image_name, sizeof(void*));
            vm_protect(mach_task_self(), (mach_vm_address_t)name_addr, sizeof(void*), false, VM_PROT_READ | VM_PROT_EXECUTE);
        }
    }
}

// ==========================================
// 2. МГНОВЕННЫЙ ПАТЧ АНТИЧИТА
// ==========================================

void patch_anticheat_now(const struct mach_header* mh, intptr_t vmaddr_slide) {
    Dl_info info;
    if (dladdr(mh, &info) && strstr(info.dli_fname, "UnityFramework")) {
        uintptr_t baseAddr = (uintptr_t)mh;
        mach_port_t port = mach_task_self();
        unsigned int ret = 0xD65F03C0; // Инструкция RET (возврат)

        // Патчим все методы античита SRIosAc
        uintptr_t offsets[] = {
            0x184B8E8, // Install
            0x184C970, // ScanLoadCommands
            0x184C2C0, // Report
            0x184DD74, // Post
            0x184BDDC, // ScanImages
            0x184E01C  // Verdict
        };

        for (int i = 0; i < 6; i++) {
            uintptr_t addr = baseAddr + offsets[i];
            vm_protect(port, (mach_vm_address_t)addr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
            vm_write(port, (mach_vm_address_t)addr, (vm_offset_t)&ret, 4);
            vm_protect(port, (mach_vm_address_t)addr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);
        }
    }
}

// Запускаем коробку и патч при старте
%ctor {
    hook_dyld();
    _dyld_register_func_for_add_image(patch_anticheat_now);
}

// ==========================================
// 3. ПЛАВАЮЩАЯ КНОПКА (ЛЕОН)
// ==========================================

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
            if (!leonImage) leonImage = [UIImage imageWithContentsOfFile:@"/Library/Application Support/333/icon.png"];
            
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
    
    // Барьер экрана
    CGFloat halfW = view.bounds.size.width / 2;
    CGFloat halfH = view.bounds.size.height / 2;
    newCenter.x = MAX(halfW, MIN(view.superview.bounds.size.width - halfW, newCenter.x));
    newCenter.y = MAX(halfH, MIN(view.superview.bounds.size.height - halfH, newCenter.y));
    
    view.center = newCenter;
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view];
}
%end
