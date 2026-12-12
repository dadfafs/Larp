#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <mach/mach.h>
#import "Menu.h"

// --- БАЙПАС АНТИЧИТА (БЛОКИРУЕМ ВСЕ) ---
void patch_anticheat() {
    const char *fileName = "UnityFramework";
    uintptr_t baseAddr = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, fileName)) {
            baseAddr = _dyld_get_image_vmaddr_slide(i);
            break;
        }
    }
    
    if (baseAddr) {
        mach_port_t port = mach_task_self();
        unsigned int ret = 0xD65F03C0; // Инструкция RET (возврат)
        
        // 1. Патчим Install (0x184B8E8)
        uintptr_t installAddr = baseAddr + 0x184B8E8;
        vm_protect(port, (mach_vm_address_t)installAddr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        vm_write(port, (mach_vm_address_t)installAddr, (vm_offset_t)&ret, 4);
        vm_protect(port, (mach_vm_address_t)installAddr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);

        // 2. Патчим Report (0x184C2C0) - чтобы не готовил отчет
        uintptr_t reportAddr = baseAddr + 0x184C2C0;
        vm_protect(port, (mach_vm_address_t)reportAddr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        vm_write(port, (mach_vm_address_t)reportAddr, (vm_offset_t)&ret, 4);
        vm_protect(port, (mach_vm_address_t)reportAddr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);

        // 3. Патчим Post (0x184DD74) - чтобы не отправлял бан на сервер
        uintptr_t postAddr = baseAddr + 0x184DD74;
        vm_protect(port, (mach_vm_address_t)postAddr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        vm_write(port, (mach_vm_address_t)postAddr, (vm_offset_t)&ret, 4);
        vm_protect(port, (mach_vm_address_t)postAddr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);

        // 4. Патчим ScanLoadCommands (0x184C970)
        uintptr_t scanAddr = baseAddr + 0x184C970;
        vm_protect(port, (mach_vm_address_t)scanAddr, 4, false, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
        vm_write(port, (mach_vm_address_t)scanAddr, (vm_offset_t)&ret, 4);
        vm_protect(port, (mach_vm_address_t)scanAddr, 4, false, VM_PROT_READ | VM_PROT_EXECUTE);
    }
}

%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    // Вызываем патч как можно раньше (через 1 секунду)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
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
            
            // Ищем Леона (png, webp, jpg) во всех возможных местах
            UIImage *leonImage = nil;
            NSArray *extensions = @[@"png", @"webp", @"jpg", @"jpeg"];
            for (NSString *ext in extensions) {
                NSString *path = [[NSBundle mainBundle] pathForResource:@"icon" ofType:ext];
                if (path) { leonImage = [UIImage imageWithContentsOfFile:path]; break; }
            }
            if (!leonImage) leonImage = [UIImage imageNamed:@"icon.png"];
            if (!leonImage) leonImage = [UIImage imageWithContentsOfFile:@"/Library/Application Support/333/icon.png"];
            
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
