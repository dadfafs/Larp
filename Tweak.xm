#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <stdarg.h>
#import <stdio.h>
#import <string.h>
#import <stdint.h>
#import "Menu.h"
#import "leon.h"

static void ac_log(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:[NSString stringWithUTF8String:fmt] arguments:args];
    va_end(args);
    if (!msg) msg = @"<invalid>";
    NSLog(@"[ACLOG] %@", msg);
    NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *path = [docs stringByAppendingPathComponent:@"3.txt"];
    FILE *f = fopen([path UTF8String], "a");
    if (f) { fprintf(f, "%s\n", [msg UTF8String]); fclose(f); }
}

%ctor {
    @autoreleasepool {
        %init();
        ac_log("DYLIB LOADED");
    }
}
