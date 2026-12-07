// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#include "live_appkit.h"

int zp_test_post_key(const char *characters, unsigned int virtual_key, int command) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        NSString *keys = [NSString stringWithUTF8String:characters];
        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                         location:NSZeroPoint
                         modifierFlags:command ? NSEventModifierFlagCommand : 0
                         timestamp:NSProcessInfo.processInfo.systemUptime
                         windowNumber:window.windowNumber
                         context:nil
                         characters:keys
                         charactersIgnoringModifiers:keys
                         isARepeat:NO
                         keyCode:virtual_key];
        [NSApp postEvent:event atStart:NO];
        return 1;
    }
}

int zp_test_request_close(void) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        [window performClose:nil];
        return 1;
    }
}
