#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <mach/mach.h>
#import <mach/vm_map.h>
#import <mach/vm_region.h>
#import <sys/types.h>
#import <sys/ptrace.h>
#import <errno.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <stdio.h>
#import <string.h>
#import "Menu.h"
#import "leon.h"
#import "dobby.h"

#define ENGINE_LOG_FILE @"333.log"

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

static NSLock *g_StateLock;
EngineState g_EngineState = { EngineStatus_NotStarted, NO, NO, 0, 0, {0} };
static dispatch_queue_t g_EngineQueue;

// ==========================================
// ЛОГГЕР
// ==========================================
static NSDateFormatter *g_DateFormatter;
static dispatch_queue_t g_LogQueue;

static void init_logger(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        g_LogQueue = dispatch_queue_create("com.drop.log", DISPATCH_QUEUE_SERIAL);
        g_DateFormatter = [[NSDateFormatter alloc] init];
        g_DateFormatter.dateFormat = @"yyyy-MM-dd HH:mm:ss.SSS";
    });
}

static NSString *EngineLogPath(void) {
    NSArray *paths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
    NSString *documents = paths.firstObject;
    if (!documents) return nil;
    return [documents stringByAppendingPathComponent:ENGINE_LOG_FILE];
}

static void log_to_file_sync(const char *message) {
    if (!message) return;
    init_logger();
    NSString *path = EngineLogPath();
    if (!path) return;
    NSString *ts = [g_DateFormatter stringFromDate:[NSDate date]];
    NSString *line = [NSString stringWithFormat:@"[%@] %s\n", ts, message];
    dispatch_sync(g_LogQueue, ^{
        FILE *file = fopen(path.fileSystemRepresentation, "a");
        if (file) {
            fputs(line.UTF8String, file);
            fflush(file);
            fclose(file);
        }
    });
}

static void log_to_file(const char *message) {
    if (!message) return;
    init_logger();
    NSString *path = EngineLogPath();
    if (!path) return;
    NSString *ts = [g_DateFormatter stringFromDate:[NSDate date]];
    NSString *line = [NSString stringWithFormat:@"[%@] %s\n", ts, message];
    dispatch_async(g_LogQueue, ^{
        FILE *file = fopen(path.fileSystemRepresentation, "a");
        if (file) {
            fputs(line.UTF8String, file);
            fflush(file);
            fclose(file);
        }
    });
}

#define LOG(fmt, ...) NSLog(@"[333] " fmt, ##__VA_ARGS__)

// ==========================================
// ДИАГНОСТИКА: CODE SIGNATURE FLAGS / VM PROTECTION / SELF-TRACE
// ==========================================
// csops/ptrace не объявлены в публичных заголовках — рантайм-символы
// в libSystem. extern "C" обязателен: файл компилируется как
// Objective-C++, иначе компилятор мангловал бы имя под C++ и линкер
// не находил бы символ из libsystem_kernel.dylib.
extern "C" int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
#define CS_OPS_STATUS 0
#define CS_DEBUGGED   0x10000000

// PT_TRACE_ME не объявлен в публичных заголовках на iOS, значение 0 —
// стандартное для ptrace trace-self (совпадает с BSD/XNU исходниками).
#define PT_TRACE_ME 0
extern "C" int ptrace(int request, pid_t pid, caddr_t addr, int data);

static void log_cs_flags(void) {
    uint32_t flags = 0;
    int rc = csops(getpid(), CS_OPS_STATUS, &flags, sizeof(flags));
    char buf[160];
    snprintf(buf, sizeof(buf), "DIAG CSOPS rc=%d flags=0x%x CS_DEBUGGED=%d",
             rc, flags, (flags & CS_DEBUGGED) != 0);
    log_to_file_sync(buf);
}

// Переводит процесс в трассируемое состояние, что на джейлбрейке
// обычно поднимает CS_DEBUGGED и снимает запрет на запись в код-страницы
// с maxprot, допускающим VM_PROT_EXECUTE. На не-джейлбрейкнутом окружении
// (sideload без полного AMFI-патча) ожидаемо может вернуть -1/EPERM —
// это диагностируется логом ниже, а не маскируется.
static void try_self_trace(void) {
    errno = 0;
    int rc = ptrace(PT_TRACE_ME, 0, 0, 0);
    char buf[128];
    snprintf(buf, sizeof(buf), "DIAG PTRACE_ME rc=%d errno=%d", rc, errno);
    log_to_file_sync(buf);
    log_cs_flags(); // повторный замер сразу после — подтвердить, что флаг реально встал
}

static void log_region_protection(uintptr_t addr) {
    vm_address_t region_addr = (vm_address_t)addr;
    vm_size_t region_size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t info_count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object_name;
    kern_return_t kr = vm_region_64(mach_task_self(), &region_addr, &region_size,
                                     VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info,
                                     &info_count, &object_name);
    char buf[192];
    if (kr == KERN_SUCCESS) {
        snprintf(buf, sizeof(buf),
                 "DIAG REGION addr=0x%lx kr=%d region_start=0x%lx size=0x%lx prot=%d maxprot=%d",
                 (unsigned long)addr, kr, (unsigned long)region_addr,
                 (unsigned long)region_size, info.protection, info.max_protection);
    } else {
        snprintf(buf, sizeof(buf), "DIAG REGION addr=0x%lx kr=%d (vm_region_64 FAILED)", (unsigned long)addr, kr);
    }
    log_to_file_sync(buf);
}

// Возвращает true, если адрес принадлежит сегменту с maxprot, допускающим
// VM_PROT_EXECUTE. Используется safe_attach, чтобы отсеять цели, патч
// которых структурно невозможен без kernel r/w, вместо молчаливого -1.
static BOOL region_allows_exec(uintptr_t addr) {
    vm_address_t region_addr = (vm_address_t)addr;
    vm_size_t region_size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t info_count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object_name;
    kern_return_t kr = vm_region_64(mach_task_self(), &region_addr, &region_size,
                                     VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info,
                                     &info_count, &object_name);
    if (kr != KERN_SUCCESS) return YES; // не смогли проверить — не блокируем, пусть решает DobbyHook
    return (info.max_protection & VM_PROT_EXECUTE) != 0;
}

// Определяет сегмент Mach-O (по невыровненному/unslid адресу), которому
// принадлежит target, и логирует его имя и initprot. Нужно, чтобы
// отличить "код в __TEXT с нестандартной защитой" от "резолвер попал
// не в тело функции, а в __DATA/__DATA_CONST (stub/GOT/lazy pointer)".
static void log_segment_for_address(uintptr_t addr) {
    if (!g_EngineHeader) return;
    const struct mach_header_64 *header64 = (const struct mach_header_64 *)g_EngineHeader;
    uintptr_t cur = (uintptr_t)header64 + sizeof(struct mach_header_64);
    uintptr_t unslid = addr - (uintptr_t)g_EngineSlide;

    for (uint32_t i = 0; i < header64->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize == 0 || lc->cmdsize > 0x10000) break;
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (unslid >= seg->vmaddr && unslid < seg->vmaddr + seg->vmsize) {
                char buf[192];
                snprintf(buf, sizeof(buf), "DIAG SEGMENT addr=0x%lx segname=%.16s segprot=0x%x",
                         (unsigned long)addr, seg->segname, seg->initprot);
                log_to_file_sync(buf);
                return;
            }
        }
        cur += lc->cmdsize;
    }
    char buf[96];
    snprintf(buf, sizeof(buf), "DIAG SEGMENT addr=0x%lx NOT FOUND IN ANY SEGMENT", (unsigned long)addr);
    log_to_file_sync(buf);
}

// ==========================================
// ПОИСК ОБРАЗА UnityFramework
// ==========================================
static const struct mach_header *g_EngineHeader = NULL;
static intptr_t g_EngineSlide = 0;

static BOOL find_engine_image(void) {
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        if (strstr(name, "UnityFramework") != NULL) {
            g_EngineHeader = _dyld_get_image_header(i);
            g_EngineSlide = _dyld_get_image_vmaddr_slide(i);
            return g_EngineHeader != NULL;
        }
    }
    return NO;
}

static uintptr_t get_engine_base(void) {
    return (uintptr_t)g_EngineHeader;
}

// ==========================================
// РЕЗОЛВ АДРЕСА ПО ИМЕНИ СИМВОЛА (LC_SYMTAB)
// ==========================================
static uintptr_t resolve_symbol_by_name(const char *symbol_name) {
    if (!g_EngineHeader || !symbol_name) return 0;
    if (g_EngineHeader->magic != MH_MAGIC_64 && g_EngineHeader->magic != MH_CIGAM_64) {
        return 0;
    }

    const struct mach_header_64 *header64 = (const struct mach_header_64 *)g_EngineHeader;
    uintptr_t cur = (uintptr_t)header64 + sizeof(struct mach_header_64);

    struct symtab_command *symtab_cmd = NULL;
    struct segment_command_64 *linkedit_seg = NULL;

    for (uint32_t i = 0; i < header64->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize == 0 || lc->cmdsize > 0x10000) {
            break;
        }
        if (lc->cmd == LC_SEGMENT_64) {
            struct segment_command_64 *seg = (struct segment_command_64 *)lc;
            if (strncmp(seg->segname, SEG_LINKEDIT, sizeof(seg->segname)) == 0) {
                linkedit_seg = seg;
            }
        } else if (lc->cmd == LC_SYMTAB) {
            symtab_cmd = (struct symtab_command *)lc;
        }
        cur += lc->cmdsize;
    }

    if (!symtab_cmd || !linkedit_seg) return 0;

    uintptr_t linkedit_base = (uintptr_t)g_EngineSlide + linkedit_seg->vmaddr - linkedit_seg->fileoff;
    const struct nlist_64 *symtab = (const struct nlist_64 *)(linkedit_base + symtab_cmd->symoff);
    const char *strtab = (const char *)(linkedit_base + symtab_cmd->stroff);

    for (uint32_t i = 0; i < symtab_cmd->nsyms; i++) {
        const struct nlist_64 *entry = &symtab[i];
        if (entry->n_un.n_strx == 0) continue;
        if ((entry->n_type & N_STAB) != 0) continue;
        if ((entry->n_type & N_TYPE) != N_SECT) continue;
        const char *name = strtab + entry->n_un.n_strx;
        if (strcmp(name, symbol_name) == 0) {
            return (uintptr_t)(entry->n_value + g_EngineSlide);
        }
    }
    return 0;
}

// ==========================================
// БЕЗОПАСНОЕ ЧТЕНИЕ ПАМЯТИ
// ==========================================
static BOOL safe_read_memory(vm_address_t address, void *outBuf, vm_size_t size) {
    vm_size_t outSize = 0;
    kern_return_t kr = vm_read_overwrite(mach_task_self(),
                                          address,
                                          size,
                                          (vm_address_t)outBuf,
                                          &outSize);
    return (kr == KERN_SUCCESS && outSize == size);
}

// ==========================================
// HANDLERS
// ==========================================
static void (*orig_handler_jailbroken)() = NULL;
static void (*orig_handler_tweaks)() = NULL;
static void (*orig_handler_spot)() = NULL;
static void (*orig_handler_hashes)() = NULL;
static void (*orig_handler_images)() = NULL;
static void (*orig_handler_intruders)() = NULL;
static void (*orig_handler_manifest_reset)() = NULL;
static void (*orig_handler_manifest_add)() = NULL;
static void (*orig_handler_dptr)() = NULL;
static void (*orig_handler_bundle_images)() = NULL;
static void (*orig_handler_runtime)() = NULL;
static void (*orig_handler_methods_allowed)() = NULL;
static void (*orig_handler_methods)(void*) = NULL;
static void (*orig_handler_host_report)(const char*, const char*) = NULL;

static void handler_jailbroken() { LOG(@"handler_jailbroken blocked"); }
static void handler_tweaks() { LOG(@"handler_tweaks blocked"); }
static void handler_spot() { LOG(@"handler_spot blocked"); }
static void handler_hashes() { LOG(@"handler_hashes blocked"); }
static void handler_images() { LOG(@"handler_images blocked"); }
static void handler_intruders() { LOG(@"handler_intruders blocked"); }
static void handler_manifest_reset() { LOG(@"handler_manifest_reset blocked"); }
static void handler_manifest_add() { LOG(@"handler_manifest_add blocked"); }
static void handler_dptr() { LOG(@"handler_dptr blocked"); }
static void handler_bundle_images() { LOG(@"handler_bundle_images blocked"); }
static void handler_runtime() { LOG(@"handler_runtime blocked"); }
static void handler_methods_allowed() { LOG(@"handler_methods_allowed blocked"); }

static void handler_methods(void* context) {
    LOG(@"handler_methods called");
    if (orig_handler_methods) orig_handler_methods(context);
}

static void handler_host_report(const char* type, const char* detail) {
    (void)detail;
    LOG(@"handler_host_report blocked (type=%s)", type ? type : "null");
}

typedef struct {
    const char* label;
    const char* symbol_name;
    uintptr_t fallback_offset;
    void* replacement;
    void** original;
} HandlerDef;

static HandlerDef g_Handlers[] = {
    {"handler_jailbroken",       "_sr_checks_jailbroken",       0x20FF40, (void*)handler_jailbroken,       (void**)&orig_handler_jailbroken},
    {"handler_tweaks",           "_sr_checks_tweaks",           0x210070, (void*)handler_tweaks,           (void**)&orig_handler_tweaks},
    {"handler_spot",             "_sr_checks_spot",             0x210550, (void*)handler_spot,             (void**)&orig_handler_spot},
    {"handler_hashes",           "_sr_checks_hashes",           0x210668, (void*)handler_hashes,           (void**)&orig_handler_hashes},
    {"handler_images",           "_sr_checks_images",           0x210D3C, (void*)handler_images,           (void**)&orig_handler_images},
    {"handler_intruders",        "_sr_checks_intruders",        0x211040, (void*)handler_intruders,        (void**)&orig_handler_intruders},
    {"handler_manifest_reset",   "_sr_checks_manifest_reset",   0x211B8C, (void*)handler_manifest_reset,   (void**)&orig_handler_manifest_reset},
    {"handler_manifest_add",     "_sr_checks_manifest_add",     0x211BC0, (void*)handler_manifest_add,     (void**)&orig_handler_manifest_add},
    {"handler_dptr",             "_sr_checks_dptr",             0x2122B0, (void*)handler_dptr,             (void**)&orig_handler_dptr},
    {"handler_bundle_images",    "_sr_checks_bundle_images",    0x2127D8, (void*)handler_bundle_images,    (void**)&orig_handler_bundle_images},
    {"handler_runtime",          "_sr_checks_runtime",          0x212A98, (void*)handler_runtime,          (void**)&orig_handler_runtime},
    {"handler_methods_allowed",  "_sr_checks_methods_allowed",  0x212EB8, (void*)handler_methods_allowed,  (void**)&orig_handler_methods_allowed},
    {"handler_methods",          "_sr_checks_methods",          0x212FD8, (void*)handler_methods,          (void**)&orig_handler_methods},
    {"handler_host_report",      "__ZL11host_reportPKcS0_",     0x20F134, (void*)handler_host_report,      (void**)&orig_handler_host_report},
};

static bool safe_attach(const HandlerDef *h, uintptr_t base) {
    if (!base) return false;

    char logbuf[320];
    uintptr_t target = 0;
    const char *source = "none";

    uintptr_t bySymbol = resolve_symbol_by_name(h->symbol_name);
    if (bySymbol) {
        target = bySymbol;
        source = "symbol";
    } else if (h->fallback_offset) {
        target = base + h->fallback_offset;
        source = "offset-fallback";
    }

    if (!target) {
        snprintf(logbuf, sizeof(logbuf), "ATTACH %s: NOT RESOLVED (symbol missing and no offset)", h->label);
        log_to_file_sync(logbuf);
        return false;
    }

    snprintf(logbuf, sizeof(logbuf), "ATTACH %s: source=%s target=0x%lx", h->label, source, (unsigned long)target);
    log_to_file_sync(logbuf);

    uint8_t bytes[16] = {0};
    if (!safe_read_memory((vm_address_t)target, bytes, sizeof(bytes))) {
        snprintf(logbuf, sizeof(logbuf), "ATTACH %s: UNREADABLE MEMORY at 0x%lx, skip", h->label, (unsigned long)target);
        log_to_file_sync(logbuf);
        return false;
    }

    char hexbuf[64] = {0};
    size_t pos = 0;
    for (int i = 0; i < 16 && pos + 3 < sizeof(hexbuf); i++) {
        pos += snprintf(hexbuf + pos, sizeof(hexbuf) - pos, "%02x ", bytes[i]);
    }
    snprintf(logbuf, sizeof(logbuf), "ATTACH %s: bytes=%s", h->label, hexbuf);
    log_to_file_sync(logbuf);

    // DIAG: протекция страницы и сегмент-владелец — до попытки патча.
    log_region_protection(target);
    log_segment_for_address(target);

    // GATE: если maxprot на этой странице никогда не допустит
    // VM_PROT_EXECUTE, патч структурно невозможен без kernel r/w.
    // Не тратим попытку на DobbyHook — фиксируем причину явно.
    if (!region_allows_exec(target)) {
        snprintf(logbuf, sizeof(logbuf), "ATTACH %s: SKIPPED maxprot lacks VM_PROT_EXECUTE, cannot ever patch here", h->label);
        log_to_file_sync(logbuf);
        return false;
    }

    int result = DobbyHook((void*)target, h->replacement, h->original);
    snprintf(logbuf, sizeof(logbuf), "ATTACH %s: result=%d", h->label, result);
    log_to_file_sync(logbuf);

    return result == 0;
}

// ==========================================
// УСТАНОВКА ХУКОВ
// ==========================================
static void setup_engine_async(uintptr_t base, int count) {
    for (int i = 0; i < count; i++) {
        dispatch_async(g_EngineQueue, ^{
            const HandlerDef *h = &g_Handlers[i];
            BOOL success = safe_attach(h, base);

            [g_StateLock lock];
            if (!success) {
                g_EngineState.failed++;
                size_t used = strlen(g_EngineState.error);
                size_t room = sizeof(g_EngineState.error) - used - 1;
                if (room > 0) {
                    strncat(g_EngineState.error, h->label, room);
                    strncat(g_EngineState.error, "; ", sizeof(g_EngineState.error) - strlen(g_EngineState.error) - 1);
                }
            }
            g_EngineState.attempted++;
            BOOL done = (g_EngineState.attempted == count);
            int fail = g_EngineState.failed;
            if (done) {
                g_EngineState.initialized = (fail == 0);
                g_EngineState.setupCompleted = YES;
                g_EngineState.status = (fail == 0) ? EngineStatus_OK : EngineStatus_Failed;
            }
            [g_StateLock unlock];

            if (done) LOG(@"Hooks finalized: attempted=%d failed=%d", count, fail);
        });
    }
}

// ==========================================
// ENGINE SETUP
// ==========================================
EngineStatus setup_engine(void) {
    [g_StateLock lock];
    if (g_EngineState.status == EngineStatus_Initializing || g_EngineState.status == EngineStatus_OK) {
        EngineStatus current = g_EngineState.status;
        [g_StateLock unlock];
        return current;
    }
    g_EngineState.status = EngineStatus_Initializing;
    g_EngineState.initialized = NO;
    g_EngineState.setupCompleted = NO;
    g_EngineState.attempted = 0;
    g_EngineState.failed = 0;
    g_EngineState.error[0] = '\0';
    [g_StateLock unlock];

    log_cs_flags();

    if (!find_engine_image()) {
        [g_StateLock lock];
        g_EngineState.status = EngineStatus_UnityNotFound;
        [g_StateLock unlock];
        log_to_file("UNITY_FRAMEWORK_NOT_FOUND");
        return EngineStatus_UnityNotFound;
    }

    uintptr_t base = get_engine_base();
    int count = sizeof(g_Handlers) / sizeof(g_Handlers[0]);
    if (count == 0) {
        [g_StateLock lock];
        g_EngineState.initialized = YES;
        g_EngineState.setupCompleted = YES;
        g_EngineState.status = EngineStatus_OK;
        [g_StateLock unlock];
        return EngineStatus_OK;
    }

    setup_engine_async(base, count);
    return EngineStatus_Initializing;
}

// ==========================================
// LEON BUTTON
// ==========================================
@interface LeonButton : NSObject
@property (nonatomic, strong) UIButton *button;
@property (nonatomic, weak) UIWindow *window;
+ (instancetype)sharedInstance;
- (void)createInWindow:(UIWindow *)window;
@end

@implementation LeonButton
+ (instancetype)sharedInstance {
    static LeonButton *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ instance = [[LeonButton alloc] init]; });
    return instance;
}
- (void)createInWindow:(UIWindow *)window {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self createInWindow:window]; });
        return;
    }
    if (!window || !window.rootViewController) return;
    if (self.button && self.window == window) { [window bringSubviewToFront:self.button]; return; }
    if (self.button) { [self.button removeFromSuperview]; self.button = nil; }
    self.window = window;
    CGFloat size = 60.0;
    CGRect bounds = window.bounds;
    CGFloat safeTop = window.safeAreaInsets.top;
    self.button = [UIButton buttonWithType:UIButtonTypeCustom];
    self.button.frame = CGRectMake(CGRectGetWidth(bounds) - size - 20, CGRectGetHeight(bounds) / 2 + safeTop, size, size);
    self.button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
    NSData *imageData = [[NSData alloc] initWithBase64EncodedString:LEON_BASE64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
    UIImage *image = imageData ? [UIImage imageWithData:imageData] : nil;
    if (image) [self.button setImage:image forState:UIControlStateNormal];
    else { [self.button setTitle:@"L" forState:UIControlStateNormal]; self.button.backgroundColor = UIColor.purpleColor; }
    [self.button addTarget:self action:@selector(handleTap) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.button addGestureRecognizer:pan];
    [window addSubview:self.button];
    [window bringSubviewToFront:self.button];
}
- (void)handleTap {
    Class menuClass = NSClassFromString(@"Menu");
    SEL selector = NSSelectorFromString(@"showMenu:");
    if (menuClass && [menuClass respondsToSelector:selector]) {
        [menuClass performSelectorOnMainThread:selector withObject:nil waitUntilDone:NO];
    }
}
- (void)handlePan:(UIPanGestureRecognizer *)gesture {
    UIView *view = gesture.view;
    UIView *superview = view.superview;
    if (!superview) return;
    CGPoint translation = [gesture translationInView:superview];
    CGPoint center = view.center;
    center.x += translation.x;
    center.y += translation.y;
    CGFloat halfWidth = CGRectGetWidth(view.bounds) / 2;
    CGFloat halfHeight = CGRectGetHeight(view.bounds) / 2;
    center.x = MAX(halfWidth, MIN(CGRectGetWidth(superview.bounds) - halfWidth, center.x));
    center.y = MAX(halfHeight, MIN(CGRectGetHeight(superview.bounds) - halfHeight, center.y));
    view.center = center;
    [gesture setTranslation:CGPointZero inView:superview];
}
@end

// ==========================================
// INITIALIZATION
// ==========================================
static void initialize_engine_objects(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        g_StateLock = [[NSLock alloc] init];
        g_EngineQueue = dispatch_queue_create("com.drop.engine", DISPATCH_QUEUE_SERIAL);
        init_logger();
        log_to_file("ENGINE_OBJECTS_INITIALIZED");
    });
}

static void schedule_engine_setup(NSUInteger attempt) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [g_StateLock lock];
        BOOL initialized = g_EngineState.initialized;
        [g_StateLock unlock];
        if (initialized) return;
        EngineStatus result = setup_engine();
        if (result == EngineStatus_UnityNotFound && attempt + 1 < 10) {
            schedule_engine_setup(attempt + 1);
        }
    });
}

// ==========================================
// LOGOS HOOKS
// ==========================================
// %group должна быть объявлена ДО любого текстового вхождения
// %init(UnityHooks) в файле — Logos однопроходный.
%group UnityHooks
%hook UnityAppController
- (void)applicationDidBecomeActive:(UIApplication *)application {
    %orig;
    log_to_file("APPLICATION_DID_BECOME_ACTIVE");
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        schedule_engine_setup(0);
    });
}
%end
%end

// ==========================================
// GATING ДЛЯ UnityAppController HOOK
// ==========================================
static dispatch_once_t g_UnityHooksInitOnce;

static void try_init_unity_hooks(void) {
    dispatch_once(&g_UnityHooksInitOnce, ^{
        log_to_file("UNITY_HOOKS_INIT_CALLED");
        %init(UnityHooks);
    });
}

static void unity_image_added(const struct mach_header *mh, intptr_t slide) {
    Dl_info info;
    if (dladdr(mh, &info) && info.dli_fname && strstr(info.dli_fname, "UnityFramework") != NULL) {
        log_to_file("UNITYFRAMEWORK_IMAGE_SEEN");
        dispatch_async(dispatch_get_main_queue(), ^{
            if (objc_getClass("UnityAppController")) {
                try_init_unity_hooks();
            } else {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    try_init_unity_hooks();
                });
            }
        });
    }
}

%ctor {
    @autoreleasepool {
        initialize_engine_objects();
        LOG(@"TWEAK LOADED");
        log_to_file("TWEAK_LOADED");

        // Попытка поднять CS_DEBUGGED до первой попытки DobbyHook —
        // на джейлбрейке обычно разблокирует запись на страницах,
        // чей maxprot допускает VM_PROT_EXECUTE.
        try_self_trace();

        %init();

        if (objc_getClass("UnityAppController")) {
            log_to_file("UNITYAPPCONTROLLER_ALREADY_LOADED");
            try_init_unity_hooks();
        } else {
            log_to_file("UNITYAPPCONTROLLER_NOT_YET_LOADED_REGISTERING_DYLD_CALLBACK");
            _dyld_register_func_for_add_image(unity_image_added);
        }
    }
}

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
