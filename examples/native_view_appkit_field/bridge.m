// SPDX-License-Identifier: Apache-2.0
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include "bridge.h"

static uint64_t retain_object(id object) {
    return (uint64_t)(__bridge_retained void *)object;
}
static id object(uint64_t handle) { return (__bridge id)(void *)handle; }
static NSWindow *window(uint64_t handle) { return object(handle); }
void af_release(uint64_t handle) {
    if (handle) CFRelease((CFTypeRef)(void *)handle);
}

bool af_fonts(void) {
    return [NSThread isMainThread] && [NSFont systemFontOfSize:14] != nil;
}
uint64_t af_window(bool hidden) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (!hidden) [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        [NSApp finishLaunching];
        NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 600)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable
            backing:NSBackingStoreBuffered defer:NO];
        w.releasedWhenClosed = NO;
        w.title = @"Native view and AppKit field";
        w.backgroundColor = [NSColor colorWithSRGBRed:32./255 green:36./255 blue:40./255 alpha:1];
        NSTextField *label = [NSTextField labelWithString:@""];
        label.tag = 1019;
        label.textColor = [NSColor colorWithWhite:221./255 alpha:1];
        label.frame = NSMakeRect(8, 570, 550, 22);
        label.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
        [w.contentView addSubview:label];
        [w center];
        return retain_object(w);
    }
}
void af_close(uint64_t handle) {
    [window(handle) close];
    af_release(handle);
}
uint64_t af_string(const unsigned char *text) {
    return retain_object([NSString stringWithUTF8String:(const char *)text]);
}
uint64_t af_web(uint64_t html) {
    WKWebView *view = [[WKWebView alloc] init];
    [view loadHTMLString:object(html) baseURL:nil];
    return retain_object(view);
}
uint64_t af_text(uint64_t text) {
    NSTextView *field = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 220, 22)];
    field.string = object(text);
    return retain_object(field);
}
uint64_t af_attach(uint64_t handle, uint64_t web) {
    NSView *parent = window(handle).contentView;
    NSView *view = object(web);
    view.frame = NSMakeRect(0, 0, parent.bounds.size.width, parent.bounds.size.height - 38);
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [parent addSubview:view];
    return retain_object(parent);
}
double af_width(uint64_t handle) { return window(handle).contentView.bounds.size.width; }
double af_height(uint64_t handle) { return window(handle).contentView.bounds.size.height; }
bool af_flipped(uint64_t handle) { return window(handle).contentView.isFlipped; }
void af_add(uint64_t handle, uint64_t field, double x, double y, double width, double height, uint64_t mask) {
    NSView *view = object(field);
    view.frame = NSMakeRect(x, y, width, height);
    view.autoresizingMask = mask;
    [window(handle).contentView addSubview:view];
}
bool af_focus(uint64_t handle, uint64_t view) {
    return [window(handle) makeFirstResponder:object(view)];
}
uint64_t af_responder(uint64_t handle) {
    NSResponder *r = window(handle).firstResponder;
    return [r isKindOfClass:NSView.class] ? (uint64_t)(__bridge void *)r : 0;
}
bool af_inside(uint64_t responder, uint64_t view) {
    return [(NSView *)object(responder) isDescendantOf:object(view)];
}
void af_label(uint64_t handle, const unsigned char *text) {
    NSTextField *label = (NSTextField *)[window(handle).contentView viewWithTag:1019];
    label.stringValue = [NSString stringWithUTF8String:(const char *)text];
}
void af_activate(uint64_t handle, bool force) {
    [window(handle) makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:force];
}
bool af_wait(uint64_t handle, int milliseconds, bool hidden) {
    @autoreleasepool {
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:milliseconds / 1000.];
        while (deadline.timeIntervalSinceNow > 0) {
            if (!hidden && !window(handle).visible) return false;
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
            [NSApp updateWindows];
        }
        return hidden || window(handle).visible;
    }
}
