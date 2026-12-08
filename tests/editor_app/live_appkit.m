// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#include "live_appkit.h"

int zp_test_post_key(const char *characters, unsigned int virtual_key, int flags) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        NSString *keys = [NSString stringWithUTF8String:characters];
        NSEventModifierFlags modifiers = 0;
        if (flags & 1) modifiers |= NSEventModifierFlagCommand;
        if (flags & 2) modifiers |= NSEventModifierFlagShift;
        if (flags & 4) modifiers |= NSEventModifierFlagOption;
        if (flags & 8) modifiers |= NSEventModifierFlagControl;
        NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                         location:NSZeroPoint
                         modifierFlags:modifiers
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

static int send_pointer(double x, double y, int count, NSEventType type, BOOL directlyToView,
                        NSEventModifierFlags modifiers) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        NSView *view = window.contentView;
        NSPoint location = [view convertPoint:NSMakePoint(x, NSHeight(view.bounds) - y) toView:nil];
        BOOL released = type == NSEventTypeLeftMouseUp || type == NSEventTypeOtherMouseUp;
        NSEvent *event = [NSEvent mouseEventWithType:type
                         location:location
                         modifierFlags:modifiers
                         timestamp:NSProcessInfo.processInfo.systemUptime
                         windowNumber:window.windowNumber
                         context:nil
                         eventNumber:0
                         clickCount:count
                         pressure:released ? 0 : 1];
        if (type == NSEventTypeOtherMouseDown || type == NSEventTypeOtherMouseUp) {
            // AppKit's initializer leaves the button number unset for other mouse events.
            CGEventRef pointer = event.CGEvent;
            if (!pointer) return 0;
            CGEventSetIntegerValueField(pointer, kCGMouseEventButtonNumber, kCGMouseButtonCenter);
            event = [NSEvent eventWithCGEvent:pointer];
            if (!event) return 0;
        }
        if (!directlyToView) {
            [NSApp postEvent:event atStart:NO];
        } else if (type == NSEventTypeLeftMouseDown) {
            [view mouseDown:event];
        } else if (type == NSEventTypeLeftMouseDragged) {
            [view mouseDragged:event];
        } else {
            [view mouseUp:event];
        }
        return 1;
    }
}

int zp_test_post_click(double x, double y, int count, int pressed) {
    return send_pointer(x, y, count, pressed ? NSEventTypeLeftMouseDown : NSEventTypeLeftMouseUp, NO, 0);
}

int zp_test_post_drag(double x, double y) {
    return send_pointer(x, y, 1, NSEventTypeLeftMouseDragged, NO, 0);
}

int zp_test_send_primary_click(double x, double y, int pressed, int option) {
    // NSWindow can consume a synthetic first click to activate the window.
    return send_pointer(x, y, 1, pressed ? NSEventTypeLeftMouseDown : NSEventTypeLeftMouseUp,
                        YES, option ? NSEventModifierFlagOption : 0);
}

int zp_test_send_primary_drag(double x, double y, int option) {
    return send_pointer(x, y, 1, NSEventTypeLeftMouseDragged, YES, option ? NSEventModifierFlagOption : 0);
}

int zp_test_send_scroll(int horizontal, int vertical) {
    @autoreleasepool {
        NSView *view = NSApp.windows.firstObject.contentView;
        if (!view) return 0;
        CGEventRef wheel = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 2, -vertical, -horizontal);
        if (!wheel) return 0;
        NSEvent *event = [NSEvent eventWithCGEvent:wheel];
        CFRelease(wheel);
        if (!event) return 0;
        [view scrollWheel:event];
        return 1;
    }
}

int zp_test_post_right_click(double x, double y) {
    return send_pointer(x, y, 1, NSEventTypeRightMouseDown, NO, 0);
}

int zp_test_post_middle_click(double x, double y, int pressed) {
    return send_pointer(x, y, 1, pressed ? NSEventTypeOtherMouseDown : NSEventTypeOtherMouseUp, NO, 0);
}

int zp_test_request_close(void) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        [window performClose:nil];
        return 1;
    }
}

int zp_test_set_dark_appearance(int dark) {
    @autoreleasepool {
        NSWindow *window = NSApp.windows.firstObject;
        if (!window) return 0;
        if (dark < 0) {
            window.appearance = nil;
        } else {
            window.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        }
        return 1;
    }
}
