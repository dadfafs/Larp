#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import "Menu.h"

// --- БАЙПАС АНТИЧИТА ---
void patch_anticheat() {
    const char *fileName = "UnityFramework";
    uintptr_t baseAddr = 0;
    
    // Ищем базу UnityFramework
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, fileName)) {
            baseAddr = _dyld_get_image_vmaddr_slide(i);
            break;
        }
    }
    
    if (baseAddr) {
        mach_port_t port = mach_task_self();
        
        // 1. Патчим SRIosAc.Install (0x184B8E8) -> ставим RET (чтобы сканер не запускался)
        uintptr_t installAddr = baseAddr + 0x184B8E8;
        vm_protect(port, (mach_vm_address_t)installAddr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        unsigned int ret = 0xD65F03C0; // Инструкция RET для ARM64
        vm_write(port, (mach_vm_address_t)installAddr, (vm_offset_t)&ret, 4);
        vm_protect(port, (mach_vm_address_t)installAddr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);

        // 2. Патчим SRIosAc.IsSystemDylib (0x184CD40) -> заставляем возвращать true (1)
        uintptr_t sysAddr = baseAddr + 0x184CD40;
        vm_protect(port, (mach_vm_address_t)sysAddr, 8, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        uint32_t code[2] = {0x52800020, 0xD65F03C0}; // mov w0, #1 ; ret
        vm_write(port, (mach_vm_address_t)sysAddr, (vm_offset_t)code, 8);
        vm_protect(port, (mach_vm_address_t)sysAddr, 8, false, VM_PROT_READ | VM_PROT_EXECUTE);
    }
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    // Вызываем патч античита через 3 секунды после загрузки движка
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        patch_anticheat();
    });
}
%end

%hook UIWindow

- (void)makeKeyAndVisible {
    %orig;
    
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(20, 100, 60, 60);
            
            UIImage *leonImage = [UIImage imageNamed:@"icon.png"];
            if (!leonImage) {
                leonImage = [UIImage imageWithContentsOfFile:@"/Library/Application Support/333/icon.png"];
            }
            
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
    view.center = CGPointMake(view.center.x + translation.x, view.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:view.superview];
    [view.superview bringSubviewToFront:view];
}
%end
