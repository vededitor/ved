// SPDX-License-Identifier: Apache-2.0
#import <AppKit/AppKit.h>
#include "bridge.h"

// A single fixed-size example window. All UI operations run on the main thread.
static NSWindow *window;
static NSString *status, *headings[3], *labels[3];
static NSColor *fills[3], *borders[3];
static NSRect frames[3];
static int thicknesses[3];

static NSString *string(const unsigned char *s) {
    return [NSString stringWithUTF8String:(const char *)s];
}
static NSColor *rgb(unsigned value) {
    return [NSColor colorWithSRGBRed:(value >> 16) / 255.
                              green:((value >> 8) & 255) / 255.
                               blue:(value & 255) / 255. alpha:1];
}
static void text(NSString *s, NSRect rect, NSFont *font, NSColor *color, BOOL center) {
    NSDictionary *attrs = @{NSFontAttributeName:font, NSForegroundColorAttributeName:color};
    NSSize size = [s sizeWithAttributes:attrs];
    [s drawAtPoint:NSMakePoint(center ? NSMidX(rect) - size.width/2 : rect.origin.x,
                               NSMidY(rect) - size.height/2) withAttributes:attrs];
}
@interface FocusDemoView : NSView
@end
@implementation FocusDemoView
- (BOOL)isFlipped { return YES; }
- (void)resetCursorRects {
    for (int i = 0; i < 3; i++) [self addCursorRect:frames[i] cursor:NSCursor.pointingHandCursor];
}
- (void)drawRect:(NSRect)dirty {
    [rgb(0xf3f4f6) setFill];
    NSRectFill(self.bounds);
    text(self.window.title, NSMakeRect(32,32,736,32), [NSFont boldSystemFontOfSize:24], rgb(0x111827), NO);
    [rgb(0xdbeafe) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(32,88,736,52) xRadius:6 yRadius:6] fill];
    text(status, NSMakeRect(48,88,704,52), [NSFont systemFontOfSize:16], rgb(0x1e3a8a), NO);
    for (int i = 0; i < 3; i++) {
        NSRect frame = frames[i];
        text(headings[i], NSMakeRect(frame.origin.x,frame.origin.y-28,frame.size.width,20),
             [NSFont boldSystemFontOfSize:14], rgb(0x374151), NO);
        int t = thicknesses[i];
        if (t) {
            [borders[i] setFill];
            [[NSBezierPath bezierPathWithRoundedRect:frame xRadius:6 yRadius:6] fill];
        }
        [fills[i] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(frame,t,t) xRadius:6-t yRadius:6-t] fill];
        text(labels[i], frame, [NSFont systemFontOfSize:16], NSColor.whiteColor, YES);
    }
}
@end

bool fv_begin(void) {
    [NSApplication sharedApplication];
    [NSApp finishLaunching];
    return [NSFont systemFontOfSize:16] != nil;
}
void fv_open(int width, int height, const unsigned char *title) {
    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,width,height)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    window.releasedWhenClosed = NO;
    window.title = string(title);
    window.acceptsMouseMovedEvents = YES;
    window.contentView = [[FocusDemoView alloc] initWithFrame:window.contentView.bounds];
    [window center];
}
void fv_activate(void) {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    [window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}
void fv_row(int i, const unsigned char *heading, const unsigned char *label,
            float x, float y, float width, float height, const unsigned char *fill,
            const unsigned char *border, int thickness) {
    headings[i] = string(heading);
    labels[i] = string(label);
    frames[i] = NSMakeRect(x,y,width,height);
    fills[i] = rgb(strtoul((const char *)fill, NULL, 16));
    thicknesses[i] = thickness;
    borders[i] = thickness ? rgb(strtoul((const char *)border, NULL, 16)) : nil;
}
void fv_draw(const unsigned char *message) {
    status = string(message);
    [window.contentView display];
}
bool fv_check(int i, const unsigned char *color) {
    @autoreleasepool {
        NSView *view = window.contentView;
        // Render to a known sRGB target independent of the display profile.
        size_t width = view.bounds.size.width, height = view.bounds.size.height;
        CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef bitmap = CGBitmapContextCreate(NULL, width, height, 8, width*4, space,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(space);
        if (!bitmap) return false;
        CGContextTranslateCTM(bitmap, 0, height);
        CGContextScaleCTM(bitmap, 1, -1);
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:bitmap flipped:YES];
        [view drawRect:view.bounds];
        [NSGraphicsContext restoreGraphicsState];
        size_t x = frames[i].origin.x + 2, y = NSMidY(frames[i]);
        const unsigned char *data = CGBitmapContextGetData(bitmap);
        const unsigned char *pixel = data + 4*(y*width+x);
        unsigned actual = (pixel[0]<<16) | (pixel[1]<<8) | pixel[2];
        CGContextRelease(bitmap);
        unsigned expected = strtoul((const char *)color,NULL,16);
        if (actual != expected) NSLog(@"Border %d expected %06x, got %06x", i+1, expected, actual);
        return actual == expected;
    }
}
int fv_next(float *x, float *y) {
    while (window.visible) {
        @autoreleasepool {
            NSEvent *e = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantFuture
                inMode:NSDefaultRunLoopMode dequeue:YES];
            if (e.type == NSEventTypeKeyDown) {
                if (e.keyCode == 48) return (e.modifierFlags & NSEventModifierFlagShift) ? 2 : 1;
                if ((e.modifierFlags & NSEventModifierFlagCommand) &&
                    [e.charactersIgnoringModifiers.lowercaseString isEqual:@"q"]) return 3;
            }
            if (e.window == window && (e.type == NSEventTypeMouseMoved || e.type == NSEventTypeLeftMouseDown ||
                e.type == NSEventTypeLeftMouseUp || e.type == NSEventTypeLeftMouseDragged)) {
                NSPoint p = [window.contentView convertPoint:e.locationInWindow fromView:nil];
                if (p.y >= 0 || e.type == NSEventTypeLeftMouseUp) {
                    *x = p.x; *y = p.y;
                    if (e.type == NSEventTypeLeftMouseDown) return 4;
                    if (e.type == NSEventTypeLeftMouseUp) return 5;
                    [NSApp sendEvent:e];
                    return 6;
                }
            }
            [NSApp sendEvent:e];
            [NSApp updateWindows];
        }
    }
    return 0;
}
void fv_close(void) {
    [window close];
    window = nil;
}
