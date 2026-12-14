// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include "live_appkit.h"

// Compare a top-left rectangle in window points using the actual PNG scale. An invalid comparison must
// fail both equality and inequality assertions.
int zp_test_png_region_matches(const char *first, const char *second, int windowWidth, int windowHeight,
                               int x, int y, int width, int height) {
    @autoreleasepool {
        NSData *firstData = [NSData dataWithContentsOfFile:@(first)];
        NSData *secondData = [NSData dataWithContentsOfFile:@(second)];
        if (!firstData || !secondData) return -1;
        NSBitmapImageRep *a = [NSBitmapImageRep imageRepWithData:firstData];
        NSBitmapImageRep *b = [NSBitmapImageRep imageRepWithData:secondData];
        if (!a.bitmapData || !b.bitmapData || a.isPlanar || b.isPlanar ||
            a.bitsPerPixel != 32 || b.bitsPerPixel != 32 || a.bitmapFormat != b.bitmapFormat ||
            a.pixelsWide != b.pixelsWide || a.pixelsHigh != b.pixelsHigh ||
            windowWidth <= 0 || windowHeight <= 0 ||
            x < 0 || y < 0 || width <= 0 || height <= 0 ||
            x > windowWidth - width || y > windowHeight - height) return -1;
        NSInteger left = x * a.pixelsWide / windowWidth;
        NSInteger right = (x + width) * a.pixelsWide / windowWidth;
        NSInteger top = y * a.pixelsHigh / windowHeight;
        NSInteger bottom = (y + height) * a.pixelsHigh / windowHeight;
        if (left >= right || top >= bottom) return -1;
        for (NSInteger row = top; row < bottom; row++) {
            if (memcmp(a.bitmapData + row * a.bytesPerRow + left * 4,
                       b.bitmapData + row * b.bytesPerRow + left * 4, (right - left) * 4)) return 0;
        }
        return 1;
    }
}

static NSPasteboard *private_clipboard;
static IMP original_general_pasteboard;

static id test_general_pasteboard(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    return private_clipboard;
}

void zp_test_use_private_clipboard(void) {
    private_clipboard = NSPasteboard.pasteboardWithUniqueName;
    Method general = class_getClassMethod(NSPasteboard.class, @selector(generalPasteboard));
    original_general_pasteboard = method_setImplementation(general, (IMP)test_general_pasteboard);
}

int zp_test_clipboard_matches(const char *text) {
    @autoreleasepool {
        NSString *copied = [private_clipboard stringForType:NSPasteboardTypeString];
        return [copied isEqualToString:[NSString stringWithUTF8String:text]];
    }
}

// The private clipboard's text, for failure messages. The caller frees it.
char *zp_test_clipboard_text(void) {
    @autoreleasepool {
        NSString *copied = [private_clipboard stringForType:NSPasteboardTypeString];
        return strdup(copied ? copied.UTF8String : "");
    }
}

void zp_test_release_private_clipboard(void) {
    Method general = class_getClassMethod(NSPasteboard.class, @selector(generalPasteboard));
    method_setImplementation(general, original_general_pasteboard);
    [private_clipboard releaseGlobally];
    private_clipboard = nil;
}

static NSArray<NSURL *> *finder_selection;
static IMP finder_select;

static void capture_finder_selection(id receiver, SEL selector, NSArray<NSURL *> *urls) {
    (void)receiver;
    (void)selector;
    finder_selection = [urls copy];
}

void zp_test_capture_finder_selection(void) {
    Method select = class_getInstanceMethod(NSWorkspace.class, @selector(activateFileViewerSelectingURLs:));
    finder_select = method_setImplementation(select, (IMP)capture_finder_selection);
}

int zp_test_finish_finder_selection(const char *path) {
    Method select = class_getInstanceMethod(NSWorkspace.class, @selector(activateFileViewerSelectingURLs:));
    method_setImplementation(select, finder_select);
    NSURL *url = finder_selection.firstObject;
    const char *actual = url.fileSystemRepresentation;
    BOOL matches = finder_selection.count == 1 && url.isFileURL && actual && !strcmp(actual, path);
    finder_selection = nil;
    return matches;
}

static NSURL *default_app_url;
static IMP default_app_open;
static BOOL default_app_accepted;

static BOOL capture_default_app_open(id receiver, SEL selector, NSURL *url) {
    (void)receiver;
    (void)selector;
    default_app_url = url;
    return default_app_accepted;
}

void zp_test_capture_default_app_open(int accepted) {
    default_app_accepted = accepted != 0;
    Method open = class_getInstanceMethod(NSWorkspace.class, @selector(openURL:));
    default_app_open = method_setImplementation(open, (IMP)capture_default_app_open);
}

int zp_test_finish_default_app_open(const char *path) {
    Method open = class_getInstanceMethod(NSWorkspace.class, @selector(openURL:));
    method_setImplementation(open, default_app_open);
    const char *actual = default_app_url.fileSystemRepresentation;
    BOOL matches = path ? default_app_url.isFileURL && actual && !strcmp(actual, path) : default_app_url == nil;
    default_app_url = nil;
    return matches;
}

static BOOL canceled_path_panel;

static void schedule_path_panel_cancel(Class panel_class) {
    canceled_path_panel = NO;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.3 repeats:NO block:^(NSTimer *timer) {
        NSWindow *panel = NSApp.modalWindow;
        if ([panel isKindOfClass:panel_class]) {
            canceled_path_panel = YES;
            [(NSSavePanel *)panel cancel:nil];
        } else {
            [NSApp abortModal];
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSModalPanelRunLoopMode];
}

void zp_test_schedule_open_cancel(void) {
    schedule_path_panel_cancel(NSOpenPanel.class);
}

int zp_test_did_cancel_open_panel(void) {
    return canceled_path_panel;
}

void zp_test_schedule_save_cancel(void) {
    schedule_path_panel_cancel(NSSavePanel.class);
}

int zp_test_did_cancel_save_panel(void) {
    return canceled_path_panel;
}

// Supply the system panel's successful result without driving the separate
// file picker process. The actual panel is exercised above for cancellation.
@interface ZPTestOpenPanel : NSObject
@property(nonatomic) BOOL canChooseFiles;
@property(nonatomic) BOOL canChooseDirectories;
@property(nonatomic) BOOL allowsMultipleSelection;
@property(nonatomic, strong) NSURL *directoryURL;
@property(nonatomic, copy) NSArray<NSURL *> *URLs;
@end

@implementation ZPTestOpenPanel
- (NSModalResponse)runModal { return NSModalResponseOK; }
- (void)orderOut:(id)sender { (void)sender; }
@end

static ZPTestOpenPanel *test_open_panel;
static IMP open_panel_factory;

static id test_open_panel_factory(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    return test_open_panel;
}

void zp_test_select_open_paths(const char *folder, const char *first, const char *last) {
    @autoreleasepool {
        test_open_panel = [ZPTestOpenPanel new];
        test_open_panel.URLs = @[
            [NSURL fileURLWithFileSystemRepresentation:folder isDirectory:YES relativeToURL:nil],
            [NSURL fileURLWithFileSystemRepresentation:first isDirectory:NO relativeToURL:nil],
            [NSURL fileURLWithFileSystemRepresentation:last isDirectory:NO relativeToURL:nil],
        ];
        Method factory = class_getClassMethod(NSOpenPanel.class, @selector(openPanel));
        open_panel_factory = method_setImplementation(factory, (IMP)test_open_panel_factory);
    }
}

int zp_test_finish_open_selection(const char *directory) {
    @autoreleasepool {
        Method factory = class_getClassMethod(NSOpenPanel.class, @selector(openPanel));
        method_setImplementation(factory, open_panel_factory);
        const char *actual = test_open_panel.directoryURL.fileSystemRepresentation;
        BOOL matched = actual && !strcmp(actual, directory);
        BOOL configured = test_open_panel.canChooseFiles && test_open_panel.canChooseDirectories &&
                          test_open_panel.allowsMultipleSelection;
        test_open_panel = nil;
        return matched && configured;
    }
}

@interface ZPTestSavePanel : NSObject
@property(nonatomic) BOOL canCreateDirectories;
@property(nonatomic, strong) NSURL *directoryURL;
@property(nonatomic, strong) NSURL *URL;
@property(nonatomic, copy) NSString *nameFieldStringValue;
@end

@implementation ZPTestSavePanel
- (NSModalResponse)runModal { return self.URL ? NSModalResponseOK : NSModalResponseCancel; }
- (void)orderOut:(id)sender { (void)sender; }
@end

static NSArray<ZPTestSavePanel *> *test_save_panels;
static NSUInteger test_save_index;
static IMP save_panel_factory;

static id test_save_panel_factory(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    if (test_save_index >= test_save_panels.count) return nil;
    return test_save_panels[test_save_index++];
}

void zp_test_select_save_paths(const char *first, const char *second, int count) {
    @autoreleasepool {
        const char *paths[] = {first, second};
        NSMutableArray<ZPTestSavePanel *> *panels = [NSMutableArray new];
        for (int index = 0; index < count; index++) {
            ZPTestSavePanel *panel = [ZPTestSavePanel new];
            if (paths[index]) {
                panel.URL = [NSURL fileURLWithFileSystemRepresentation:paths[index]
                                                          isDirectory:NO relativeToURL:nil];
            }
            [panels addObject:panel];
        }
        test_save_panels = panels;
        test_save_index = 0;
        Method factory = class_getClassMethod(NSSavePanel.class, @selector(savePanel));
        save_panel_factory = method_setImplementation(factory, (IMP)test_save_panel_factory);
    }
}

int zp_test_finish_save_selection(const char *directory, const char *filename, int count) {
    @autoreleasepool {
        Method factory = class_getClassMethod(NSSavePanel.class, @selector(savePanel));
        method_setImplementation(factory, save_panel_factory);
        ZPTestSavePanel *first = test_save_panels.firstObject;
        const char *actual_directory = first.directoryURL.fileSystemRepresentation;
        const char *actual_filename = first.nameFieldStringValue.UTF8String;
        BOOL matched = actual_directory && !strcmp(actual_directory, directory) &&
                       actual_filename && !strcmp(actual_filename, filename);
        BOOL configured = first.canCreateDirectories && test_save_index == (NSUInteger)count;
        test_save_panels = nil;
        return matched && configured;
    }
}

static BOOL canceled_alert;
static NSWindow *test_editor_window(void);

static NSButton *find_cancel_button(NSView *view) {
    if ([view isKindOfClass:NSButton.class] && [((NSButton *)view).title isEqualToString:@"Cancel"]) {
        return (NSButton *)view;
    }
    for (NSView *child in view.subviews) {
        NSButton *button = find_cancel_button(child);
        if (button) return button;
    }
    return nil;
}

void zp_test_schedule_alert_cancel(void) {
    canceled_alert = NO;
    NSTimer *timer = [NSTimer timerWithTimeInterval:0.3 repeats:NO block:^(NSTimer *timer) {
        (void)timer;
        NSWindow *parent = test_editor_window();
        NSWindow *sheet = parent.attachedSheet;
        NSButton *cancel = find_cancel_button(sheet.contentView);
        if (cancel) {
            canceled_alert = YES;
            [cancel performClick:nil];
        } else if (sheet) {
            [parent endSheet:sheet returnCode:NSModalResponseCancel];
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:timer forMode:NSDefaultRunLoopMode];
}

int zp_test_did_cancel_alert(void) {
    return canceled_alert;
}

static NSMutableArray<NSAlert *> *observed_alerts;
static int alert_answers[2];
static IMP begin_alert_sheet;
static BOOL observed_sheet_parent;

static void test_begin_alert_sheet(NSAlert *alert, SEL selector, NSWindow *parent,
                                  void (^completion)(NSModalResponse)) {
    (void)selector;
    observed_sheet_parent &= [parent.contentView conformsToProtocol:@protocol(NSTextInputClient)];
    NSUInteger index = observed_alerts.count;
    [observed_alerts addObject:alert];
    if (index >= 2 || !alert_answers[index]) {
        completion(NSModalResponseCancel);
    } else {
        completion(NSAlertFirstButtonReturn + alert_answers[index] - 1);
    }
}

void zp_test_answer_alerts(int first, int second) {
    @autoreleasepool {
        observed_alerts = [NSMutableArray new];
        observed_sheet_parent = YES;
        alert_answers[0] = first;
        alert_answers[1] = second;
        Method method = class_getInstanceMethod(NSAlert.class, @selector(beginSheetModalForWindow:completionHandler:));
        begin_alert_sheet = method_setImplementation(method, (IMP)test_begin_alert_sheet);
    }
}

int zp_test_finish_alerts(const char *primary, const char *alternate, int count, int destructive_primary) {
    @autoreleasepool {
        Method method = class_getInstanceMethod(NSAlert.class, @selector(beginSheetModalForWindow:completionHandler:));
        method_setImplementation(method, begin_alert_sheet);
        BOOL matched = observed_sheet_parent && observed_alerts.count == (NSUInteger)count;
        for (NSAlert *alert in observed_alerts) {
            NSArray<NSButton *> *buttons = alert.buttons;
            if (buttons.count != (*alternate ? 3 : 2)) {
                matched = NO;
                break;
            }
            matched &= [buttons.firstObject.title isEqualToString:[NSString stringWithUTF8String:primary]];
            if (*alternate) {
                matched &= [buttons[1].title isEqualToString:[NSString stringWithUTF8String:alternate]];
                matched &= alert.window.initialFirstResponder == buttons[1];
            }
            matched &= [buttons.lastObject.title isEqualToString:@"Cancel"];
            matched &= [buttons.lastObject.keyEquivalent isEqualToString:@"\033"];
            if (@available(macOS 11.0, *)) matched &= buttons.firstObject.hasDestructiveAction == !!destructive_primary;
            NSString *confirm_key = destructive_primary ? @"" : @"\r";
            matched &= [buttons.firstObject.keyEquivalent isEqualToString:confirm_key];
        }
        observed_alerts = nil;
        return matched;
    }
}

int zp_test_restore_trashed_fixture(const char *path) {
    @autoreleasepool {
        NSFileManager *files = NSFileManager.defaultManager;
        NSURL *original = [NSURL fileURLWithFileSystemRepresentation:path isDirectory:NO relativeToURL:nil];
        NSURL *trash = [files URLForDirectory:NSTrashDirectory inDomain:NSUserDomainMask
                           appropriateForURL:original.URLByDeletingLastPathComponent create:NO error:NULL];
        NSURL *item = [trash URLByAppendingPathComponent:original.lastPathComponent];
        return item && [files moveItemAtURL:item toURL:original error:NULL];
    }
}

static NSWindow *test_editor_window(void) {
    for (NSWindow *window in NSApp.orderedWindows) {
        if ([window.contentView conformsToProtocol:@protocol(NSTextInputClient)]) return window;
    }
    return nil;
}

int zp_test_post_key(const char *characters, unsigned int virtual_key, int flags) {
    @autoreleasepool {
        NSWindow *window = test_editor_window();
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
        NSWindow *window = test_editor_window();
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

int zp_test_post_mouse_move(double x, double y) {
    return send_pointer(x, y, 0, NSEventTypeMouseMoved, NO, 0);
}

int zp_test_send_primary_click(double x, double y, int pressed, int option) {
    // NSWindow can consume a synthetic first click to activate the window.
    return send_pointer(x, y, 1, pressed ? NSEventTypeLeftMouseDown : NSEventTypeLeftMouseUp,
                        YES, option ? NSEventModifierFlagOption : 0);
}

int zp_test_send_primary_drag(double x, double y, int option) {
    return send_pointer(x, y, 1, NSEventTypeLeftMouseDragged, YES, option ? NSEventModifierFlagOption : 0);
}

static int send_scroll(int horizontal, int vertical, NSPoint point, CGScrollEventUnit unit,
                       CGScrollPhase phase, CGMomentumScrollPhase momentum) {
    @autoreleasepool {
        NSView *view = test_editor_window().contentView;
        if (!view) return 0;
        CGEventRef wheel = CGEventCreateScrollWheelEvent(NULL, unit, 2, -vertical, -horizontal);
        if (!wheel) return 0;
        // A windowless NSEvent reports screen coordinates as locationInWindow.
        // Supply the view's window point with Quartz's top-down Y axis.
        NSPoint location = [view convertPoint:NSMakePoint(point.x, NSHeight(view.bounds) - point.y) toView:nil];
        CGEventSetLocation(wheel, CGPointMake(location.x, NSMaxY(NSScreen.screens.firstObject.frame) - location.y));
        if (phase) CGEventSetIntegerValueField(wheel, kCGScrollWheelEventScrollPhase, phase);
        if (momentum) CGEventSetIntegerValueField(wheel, kCGScrollWheelEventMomentumPhase, momentum);
        NSEvent *event = [NSEvent eventWithCGEvent:wheel];
        CFRelease(wheel);
        if (!event || event.hasPreciseScrollingDeltas != (unit == kCGScrollEventUnitPixel)) return 0;
        if (phase == kCGScrollPhaseBegan && !(event.phase & NSEventPhaseBegan)) return 0;
        if (momentum == kCGMomentumScrollPhaseBegin && !(event.momentumPhase & NSEventPhaseBegan)) return 0;
        if (momentum == kCGMomentumScrollPhaseContinue && !(event.momentumPhase & NSEventPhaseChanged)) return 0;
        if (phase == kCGScrollPhaseEnded && !(event.phase & NSEventPhaseEnded)) return 0;
        if (phase == kCGScrollPhaseCancelled && !(event.phase & NSEventPhaseCancelled)) return 0;
        if (momentum == kCGMomentumScrollPhaseEnd && !(event.momentumPhase & NSEventPhaseEnded)) return 0;
        [view scrollWheel:event];
        return 1;
    }
}

int zp_test_send_scroll(int horizontal, int vertical, double x, double y) {
    return send_scroll(horizontal, vertical, NSMakePoint(x, y), kCGScrollEventUnitLine, 0, kCGMomentumScrollPhaseNone);
}

int zp_test_send_trackpad_scroll(int horizontal, int vertical, int began, double x, double y) {
    return send_scroll(horizontal, vertical, NSMakePoint(x, y), kCGScrollEventUnitPixel,
                       began ? kCGScrollPhaseBegan : kCGScrollPhaseChanged, kCGMomentumScrollPhaseNone);
}

int zp_test_end_touch(void) {
    return send_scroll(0, 0, NSZeroPoint, kCGScrollEventUnitPixel, kCGScrollPhaseEnded, kCGMomentumScrollPhaseNone);
}

int zp_test_begin_momentum(int horizontal, int vertical, double x, double y) {
    return send_scroll(horizontal, vertical, NSMakePoint(x, y), kCGScrollEventUnitPixel, 0, kCGMomentumScrollPhaseBegin);
}

int zp_test_continue_momentum(int vertical, double x, double y) {
    return send_scroll(0, vertical, NSMakePoint(x, y), kCGScrollEventUnitPixel, 0, kCGMomentumScrollPhaseContinue);
}

int zp_test_cancel_scroll(void) {
    return send_scroll(0, 0, NSZeroPoint, kCGScrollEventUnitPixel, kCGScrollPhaseCancelled, kCGMomentumScrollPhaseNone);
}

int zp_test_end_momentum(int vertical) {
    return send_scroll(0, vertical, NSZeroPoint, kCGScrollEventUnitPixel, 0, kCGMomentumScrollPhaseEnd);
}

int zp_test_cycle_window_focus(void) {
    @autoreleasepool {
        NSWindow *window = test_editor_window();
        if (!window.delegate) return 0;
        [window.delegate windowDidResignKey:[NSNotification notificationWithName:NSWindowDidResignKeyNotification object:window]];
        [window.delegate windowDidBecomeKey:[NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:window]];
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
        NSWindow *window = test_editor_window();
        if (!window) return 0;
        [window performClose:nil];
        return 1;
    }
}

int zp_test_set_dark_appearance(int dark) {
    @autoreleasepool {
        NSWindow *window = test_editor_window();
        if (!window) return 0;
        if (dark < 0) {
            window.appearance = nil;
        } else {
            window.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
        }
        return 1;
    }
}
