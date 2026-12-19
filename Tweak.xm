// В начале файла (после импортов) добавь:
#include <stdio.h>

// Замени hook_methods на этот:
static void hook_methods(void* context) {
    LOG(@"_sr_checks_methods called");
    if (orig_methods) orig_methods(context);
    
    uintptr_t base = get_unity_base();
    if (base) {
        uint32_t status = *(uint32_t*)(base + 0x41C8C58);
        g_LastMethodsStatus = status;
        g_MethodsStatusValid = YES;
        LOG(@"_sr_checks_methods status: %u", status);
        
        // Лог в файл
        FILE *f = fopen("/tmp/333.log", "a");
        if (f) {
            fprintf(f, "_sr_checks_methods called, status=%u\n", status);
            fclose(f);
        }
    }
}
