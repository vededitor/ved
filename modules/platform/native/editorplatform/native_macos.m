// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#include "native_macos.h"

static _Thread_local const char *last_error = "native window has been released";

static int fail(const char *message) {
    last_error = message;
    return 0;
}

const char *zp_error(void *handle) {
    (void)handle;
    return last_error;
}

@interface ZPQueuedEvent : NSObject {
@public
    zp_event value;
}
@property(nonatomic, strong) NSData *text;
@end

@implementation ZPQueuedEvent
@end

@class ZPView;

@interface ZPHost : NSObject <NSWindowDelegate> {
@public
    CGContextRef canvas;
    int width, height, clip_depth;
    CGFloat scale;
    uint32_t background;
    // A UI2-hosted raster borrows UI2's NSWindow for sheets, panels and appearance.
    BOOL hosted;
}
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) ZPView *view;
@property(nonatomic, strong) NSMutableArray<ZPQueuedEvent *> *events;
@property(nonatomic, strong) id editorFont;
@property(nonatomic, strong) id interfaceFont;
@property(nonatomic, strong) id interfaceItalicFont;
// Lilex's bold, italic and bold italic faces, indexed by zp_text_color.style.
@property(nonatomic, strong) NSArray *editorStyleFonts;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSImage *> *sidebarIcons;
- (void)queue:(zp_event)event text:(NSData *)text;
@end

@interface ZPView : NSView <NSTextInputClient> {
    double _pendingRows;
    NSPoint _scrollOrigin;
    BOOL _hasScrollOrigin;
    BOOL _momentumOnly;
}
- (void)resetScrollGesture;
@property(nonatomic, weak) ZPHost *host;
@property(nonatomic) CGImageRef image;
@property(nonatomic, copy) NSAttributedString *markedText;
@property(nonatomic) NSRange markedSelection;
@property(nonatomic) zp_event inputKey;
@property(nonatomic) uint8_t inputCharacter;
@property(nonatomic, strong) NSTrackingArea *pointerTracking;
@end

@implementation ZPHost

- (void)dealloc {
    if (canvas) CGContextRelease(canvas);
}

- (void)queue:(zp_event)event text:(NSData *)text {
    ZPQueuedEvent *queued = [ZPQueuedEvent new];
    queued->value = event;
    queued.text = text;
    [self.events addObject:queued];
}

- (BOOL)windowShouldClose:(NSWindow *)window {
    [self queue:(zp_event){.kind = ZP_CLOSE} text:nil];
    // The V controller decides whether to save, discard, or cancel.
    return NO;
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    [self queue:(zp_event){.kind = ZP_FOCUS, .focused = 1} text:nil];
}

- (void)windowDidResignKey:(NSNotification *)notification {
    [self.view resetScrollGesture];
    [self queue:(zp_event){.kind = ZP_FOCUS} text:nil];
}

- (void)queueResize {
    NSSize size = self.view.bounds.size;
    [self queue:(zp_event){.kind = ZP_RESIZE, .width = (int)size.width,
                          .height = (int)size.height} text:nil];
}

- (void)windowDidResize:(NSNotification *)notification {
    [self queueResize];
}

- (void)windowDidChangeBackingProperties:(NSNotification *)notification {
    [self queueResize];
}
@end

// The V event ABI uses the same key identities as the X11 host.
static unsigned int modifiers(NSEvent *event) {
    NSEventModifierFlags flags = event.modifierFlags;
    return ((flags & NSEventModifierFlagShift) ? 1 : 0) |
           ((flags & NSEventModifierFlagControl) ? 4 : 0) |
           ((flags & NSEventModifierFlagOption) ? 8 : 0) |
           ((flags & NSEventModifierFlagCommand) ? 64 : 0);
}

static uint64_t key_code(NSEvent *event) {
    NSString *keys = event.charactersIgnoringModifiers;
    if (keys.length == 0) return 0;
    unichar key = [keys characterAtIndex:0];
    switch (key) {
        case NSBackspaceCharacter:
        case NSDeleteCharacter: return 0xff08;
        case NSDeleteFunctionKey: return 0xffff;
        case NSTabCharacter:
        case NSBackTabCharacter: return 0xff09;
        case NSCarriageReturnCharacter:
        case NSNewlineCharacter:
        case NSEnterCharacter: return 0xff0d;
        case 0x1b: return 0xff1b;
        case NSHomeFunctionKey: return 0xff50;
        case NSLeftArrowFunctionKey: return 0xff51;
        case NSUpArrowFunctionKey: return 0xff52;
        case NSRightArrowFunctionKey: return 0xff53;
        case NSDownArrowFunctionKey: return 0xff54;
        case NSPageUpFunctionKey: return 0xff55;
        case NSPageDownFunctionKey: return 0xff56;
        case NSEndFunctionKey: return 0xff57;
        case NSF2FunctionKey: return 0xffbf;
        case NSF3FunctionKey: return 0xffc0;
        case NSF5FunctionKey: return 0xffc2;
        case NSF10FunctionKey: return 0xffc7;
        default: return key < 0x80 ? key : 0;
    }
}

@implementation ZPView

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isOpaque { return YES; }

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (self.pointerTracking) [self removeTrackingArea:self.pointerTracking];
    NSTrackingAreaOptions options = NSTrackingMouseEnteredAndExited | NSTrackingMouseMoved |
                                     NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect;
    self.pointerTracking = [[NSTrackingArea alloc] initWithRect:NSZeroRect options:options
                                                         owner:self userInfo:nil];
    [self addTrackingArea:self.pointerTracking];
}

- (void)dealloc {
    if (_image) CGImageRelease(_image);
}

- (void)setImage:(CGImageRef)image {
    if (image) CGImageRetain(image);
    if (_image) CGImageRelease(_image);
    _image = image;
    self.needsDisplay = YES;
}

- (void)drawRect:(NSRect)dirtyRect {
    if (_image) {
        CGContextDrawImage(NSGraphicsContext.currentContext.CGContext, self.bounds, _image);
    } else {
        [NSColor.windowBackgroundColor setFill];
        NSRectFill(dirtyRect);
    }
}

- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if ((event.modifierFlags & NSEventModifierFlagCommand) && self.window.firstResponder == self) {
        [self keyDown:event];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

- (void)keyDown:(NSEvent *)event {
    zp_event key = {.kind = ZP_KEY, .key = key_code(event), .modifiers = modifiers(event)};
    if (key.modifiers & (4 | 64)) {
        [self.host queue:key text:nil];
        return;
    }
    if (key.key >= 0xff00 && !self.hasMarkedText) {
        [self.host queue:key text:nil];
        return;
    }
    // AppKit resolves keyboard layouts and sends committed UTF-8 through
    // insertText, including text that spans several code points.
    NSString *characters = event.characters;
    if (!self.hasMarkedText && characters.length == 1 && [characters characterAtIndex:0] < 0x80) {
        self.inputCharacter = [characters characterAtIndex:0];
    }
    self.inputKey = key;
    [self interpretKeyEvents:@[event]];
    self.inputKey = (zp_event){0};
    self.inputCharacter = 0;
}

- (void)insertText:(id)value replacementRange:(NSRange)replacementRange {
    NSString *text = [value isKindOfClass:NSAttributedString.class] ? [value string] : value;
    NSData *bytes = [text dataUsingEncoding:NSUTF8StringEncoding];
    BOOL composed = self.hasMarkedText;
    [self unmarkText];
    if (!bytes || bytes.length > ZP_CLIP_LIMIT || (bytes.length && memchr(bytes.bytes, 0, bytes.length))) {
        [self.host queue:(zp_event){.kind = ZP_INPUT_ERROR}
                    text:[@"Input must be UTF-8 text without NUL and at most 16 MiB."
                          dataUsingEncoding:NSUTF8StringEncoding]];
        return;
    }
    if (bytes.length) {
        // ASCII letters also identify the editor's single-key prompt choices.
        uint64_t key = bytes.length == 1 ? *(const uint8_t *)bytes.bytes : 0;
        BOOL direct = !composed && key != 0 && key == self.inputCharacter;
        // Space is a sidebar shortcut when pressed without modifiers.
        unsigned int space_modifiers = direct && key == ' ' ? self.inputKey.modifiers : 0;
        [self.host queue:(zp_event){.kind = ZP_KEY, .key = key,
            .modifiers = space_modifiers, .direct_text = direct} text:bytes];
    }
}

- (void)doCommandBySelector:(SEL)selector {
    if (self.inputKey.key >= 0xff00) [self.host queue:self.inputKey text:nil];
}

- (void)setMarkedText:(id)value selectedRange:(NSRange)selection replacementRange:(NSRange)replacement {
    self.markedText = [value isKindOfClass:NSAttributedString.class] ? value :
        [[NSAttributedString alloc] initWithString:value];
    self.markedSelection = selection;
}

- (void)unmarkText { self.markedText = nil; }
- (BOOL)hasMarkedText { return self.markedText.length != 0; }
- (NSRange)markedRange { return NSMakeRange(self.hasMarkedText ? 0 : NSNotFound, self.markedText.length); }
- (NSRange)selectedRange { return self.hasMarkedText ? self.markedSelection : NSMakeRange(NSNotFound, 0); }
- (NSArray<NSAttributedStringKey> *)validAttributesForMarkedText { return @[]; }

- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)range
                                               actualRange:(NSRangePointer)actual {
    if (!self.hasMarkedText || range.location >= self.markedText.length) return nil;
    range.length = MIN(range.length, self.markedText.length - range.location);
    if (actual) *actual = range;
    return [self.markedText attributedSubstringFromRange:range];
}

- (NSUInteger)characterIndexForPoint:(NSPoint)point { return NSNotFound; }

- (NSRect)firstRectForCharacterRange:(NSRange)range actualRange:(NSRangePointer)actual {
    if (actual) *actual = self.markedRange;
    return [self.window convertRectToScreen:
            [self convertRect:NSMakeRect(64, NSHeight(self.bounds) - 70, 1, 20) toView:nil]];
}

- (void)queuePointer:(NSEvent *)event kind:(int)kind button:(int)button {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    [self.host queue:(zp_event){.kind = kind, .button = button,
        .click_count = kind == ZP_MOUSE_DOWN ? (int)event.clickCount : 0,
        .modifiers = modifiers(event), .x = point.x, .y = NSHeight(self.bounds) - point.y} text:nil];
}

- (void)mouseDown:(NSEvent *)event {
    [self.inputContext discardMarkedText];
    [self queuePointer:event kind:ZP_MOUSE_DOWN button:1];
}
- (void)mouseDragged:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_MOVE button:1]; }
- (void)mouseEntered:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_MOVE button:0]; }
- (void)mouseMoved:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_MOVE button:0]; }
- (void)mouseExited:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_LEAVE button:0]; }
- (void)mouseUp:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_UP button:1]; }
- (void)otherMouseDown:(NSEvent *)event {
    if (event.buttonNumber != 2) return;
    [self.inputContext discardMarkedText];
    [self queuePointer:event kind:ZP_MOUSE_DOWN button:2];
}
- (void)otherMouseUp:(NSEvent *)event {
    if (event.buttonNumber == 2) [self queuePointer:event kind:ZP_MOUSE_UP button:2];
}
- (void)rightMouseDown:(NSEvent *)event {
    [self.inputContext discardMarkedText];
    [self queuePointer:event kind:ZP_MOUSE_DOWN button:3];
}
- (void)rightMouseUp:(NSEvent *)event { [self queuePointer:event kind:ZP_MOUSE_UP button:3]; }

- (void)resetScrollGesture {
    _hasScrollOrigin = NO;
    _momentumOnly = NO;
    _pendingRows = 0;
}

- (void)scrollWheel:(NSEvent *)event {
    if ((event.phase | event.momentumPhase) & NSEventPhaseCancelled) {
        [self resetScrollGesture];
        return;
    }
    // After finger lift only momentum can continue the previous gesture.
    if (_momentumOnly && event.momentumPhase == NSEventPhaseNone) [self resetScrollGesture];
    _momentumOnly = (event.phase & NSEventPhaseEnded) || event.momentumPhase != NSEventPhaseNone;
    static const double pixels_per_step = 32;
    BOOL precise = event.hasPreciseScrollingDeltas;
    double dx = -event.scrollingDeltaX / (precise ? pixels_per_step : 1);
    double dy = -event.scrollingDeltaY;
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    // The sidebar and document share this view. Keep hit testing at the
    // gesture origin through finger lift and the ensuing momentum.
    if (!precise || (event.phase == NSEventPhaseNone && event.momentumPhase == NSEventPhaseNone)) {
        _hasScrollOrigin = NO;
    } else if (event.phase & NSEventPhaseBegan) {
        _scrollOrigin = point;
        _hasScrollOrigin = YES;
        _pendingRows = 0;
    }
    if (_hasScrollOrigin) point = _scrollOrigin;
    if (precise) {
        // Accumulate trackpad pixels until they cover a whole editor row.
        _pendingRows += dy * 3 / pixels_per_step;
        double rows = trunc(_pendingRows);
        _pendingRows -= rows;
        dy = rows / 3;
    } else if (dy) {
        // A vertical wheel step starts a new scroll without trackpad residue.
        _pendingRows = 0;
    }
    // Apply the last momentum delta before discarding any fractional row.
    if (event.momentumPhase & NSEventPhaseEnded) [self resetScrollGesture];
    if (dx || dy) {
        [self.host queue:(zp_event){.kind = ZP_SCROLL, .dx = dx, .dy = dy,
                                    .x = point.x, .y = NSHeight(self.bounds) - point.y} text:nil];
    }
}
@end

static ZPHost *host_for(void *handle) {
    if (!handle) fail("native window has been released");
    return (__bridge ZPHost *)handle;
}

static int resize_canvas(ZPHost *host, int width, int height, CGFloat scale) {
    if (width <= 0 || height <= 0 || width * scale > 8192 || height * scale > 8192 ||
        width * scale * height * scale > 32 * 1024 * 1024) {
        return fail("Window dimensions exceed native surface limits");
    }
    if (host->canvas && width == host->width && height == host->height && scale == host->scale) return 1;
    CGColorSpaceRef rgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!rgb) return fail("Cannot create Quartz color space");
    CGContextRef canvas = CGBitmapContextCreate(NULL, ceil(width * scale), ceil(height * scale),
        8, 0, rgb, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(rgb);
    if (!canvas) return fail("Cannot allocate Quartz drawing surface");
    CGContextScaleCTM(canvas, scale, scale);
    if (host->canvas) CGContextRelease(host->canvas);
    host->canvas = canvas;
    host->width = width;
    host->height = height;
    host->scale = scale;
    host->clip_depth = 0;
    return 1;
}

void *zp_open(const char *title, int width, int height, int headless) {
    @autoreleasepool {
        ZPHost *host = [ZPHost new];
        host.events = [NSMutableArray array];
        if (!resize_canvas(host, width, height, 1)) return NULL;
        host->hosted = headless == 2;
        if (!headless) {
            if (!NSThread.isMainThread) {
                fail("AppKit windows must be opened on the main thread");
                return NULL;
            }
            NSApplication *app = NSApplication.sharedApplication;
            if (app.activationPolicy != NSApplicationActivationPolicyRegular) {
                if (![app setActivationPolicy:NSApplicationActivationPolicyRegular]) {
                    fail("AppKit cannot activate a desktop application");
                    return NULL;
                }
                [app finishLaunching];
            }
            NSRect frame = NSMakeRect(0, 0, width, height);
            NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                       NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;
            host.window = [[NSWindow alloc] initWithContentRect:frame styleMask:style
                                 backing:NSBackingStoreBuffered defer:NO];
            if (!host.window) {
                fail("Cannot open an AppKit window");
                return NULL;
            }
            host.window.releasedWhenClosed = NO;
            host.window.acceptsMouseMovedEvents = YES;
            host.window.minSize = NSMakeSize(320, 255);
            host.window.title = [NSString stringWithUTF8String:title] ?: @"Zed V";
            host.view = [[ZPView alloc] initWithFrame:frame];
            host.view.host = host;
            host.window.contentView = host.view;
            host.window.delegate = host;
            [host.window center];
            if (!resize_canvas(host, width, height, host.window.backingScaleFactor)) return NULL;
            [host.window makeFirstResponder:host.view];
            [host.window makeKeyAndOrderFront:nil];
            if (@available(macOS 14.0, *)) {
                [app activate];
            } else {
                [app activateIgnoringOtherApps:YES];
            }
        }
        return (__bridge_retained void *)host;
    }
}

void zp_close(void *handle) {
    if (!handle) return;
    @autoreleasepool {
        ZPHost *host = (__bridge_transfer ZPHost *)handle;
        // UI2 owns a hosted raster's window.
        if (host->hosted) return;
        host.window.delegate = nil;
        [host.window close];
    }
}

int zp_reveal_in_finder(const char *path) {
    if (!NSThread.isMainThread) return fail("Reveal in Finder requires the main thread");
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithFileSystemRepresentation:path isDirectory:NO relativeToURL:nil];
        if (!url) return fail("Cannot create a file URL for Finder");
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[url]];
        return 1;
    }
}

int zp_open_in_default_app(const char *path) {
    if (!NSThread.isMainThread) return fail("Opening a file with macOS requires the main thread");
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithFileSystemRepresentation:path isDirectory:NO relativeToURL:nil];
        if (!url) return fail("Cannot create a file URL for macOS");
        if (![NSWorkspace.sharedWorkspace openURL:url]) return fail("macOS could not open this item");
        return 1;
    }
}

int zp_trash_file(const char *path, char **trashed_path) {
    @autoreleasepool {
        *trashed_path = NULL;
        NSURL *url = [NSURL fileURLWithFileSystemRepresentation:path isDirectory:NO relativeToURL:nil];
        if (!url) return fail("Cannot create a file URL for Trash");
        NSURL *result = nil;
        if (![NSFileManager.defaultManager trashItemAtURL:url resultingItemURL:&result error:NULL]) {
            return fail("macOS could not move this item to Trash");
        }
        const char *location = result.fileSystemRepresentation;
        if (location) *trashed_path = strdup(location);
        return 1;
    }
}

static void set_panel_directory(NSSavePanel *panel, const char *directory) {
    if (*directory) {
        panel.directoryURL = [NSURL fileURLWithFileSystemRepresentation:directory
                                                           isDirectory:YES relativeToURL:nil];
    }
}

static void restore_editor_focus(ZPHost *host) {
    // The native host polls events instead of running NSApplication's window loop.
    // Return command-key delivery to the editor after the modal closes.
    if (host.window.isVisible) {
        [host.window makeKeyAndOrderFront:nil];
        [host.window makeFirstResponder:host.view ?: host.window.contentView];
    }
}

static void close_path_panel(ZPHost *host, NSSavePanel *panel) {
    [panel orderOut:nil];
    restore_editor_focus(host);
}

int zp_choose_open_paths(void *handle, const char *directory, void **selection) {
    *selection = NULL;
    ZPHost *host = host_for(handle);
    if (!host || !host.window || !NSThread.isMainThread) {
        fail("The system Open panel requires an AppKit window on the main thread");
        return -1;
    }
    @autoreleasepool {
        NSOpenPanel *panel = NSOpenPanel.openPanel;
        if (!panel) {
            fail("Cannot create the system Open panel");
            return -1;
        }
        panel.canChooseFiles = YES;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = YES;
        set_panel_directory(panel, directory);
        NSModalResponse response = [panel runModal];
        NSArray<NSURL *> *urls = response == NSModalResponseOK ? panel.URLs : nil;
        close_path_panel(host, panel);
        if (response != NSModalResponseOK) return 0;

        if (urls.count > INT_MAX) {
            fail("Too many paths selected");
            return -1;
        }
        *selection = (__bridge_retained void *)urls;
        return (int)urls.count;
    }
}

char *zp_copy_open_path(void *selection, int index) {
    @autoreleasepool {
        NSArray<NSURL *> *urls = (__bridge NSArray<NSURL *> *)selection;
        const char *path = urls[index].fileSystemRepresentation;
        char *copy = path ? strdup(path) : NULL;
        if (!copy) fail("Cannot read a path from the Open panel");
        return copy;
    }
}

void zp_release_open_paths(void *selection) {
    if (selection) CFRelease(selection);
}

int zp_choose_save_path(void *handle, const char *directory, const char *filename, char **selection) {
    *selection = NULL;
    ZPHost *host = host_for(handle);
    if (!host || !host.window || !NSThread.isMainThread) {
        fail("The system Save panel requires an AppKit window on the main thread");
        return -1;
    }
    @autoreleasepool {
        NSSavePanel *panel = NSSavePanel.savePanel;
        if (!panel) {
            fail("Cannot create the system Save panel");
            return -1;
        }
        panel.canCreateDirectories = YES;
        panel.nameFieldStringValue = [NSString stringWithUTF8String:filename] ?: @"Untitled";
        set_panel_directory(panel, directory);
        NSModalResponse response = [panel runModal];
        NSURL *url = response == NSModalResponseOK ? panel.URL : nil;
        close_path_panel(host, panel);
        if (response != NSModalResponseOK) return 0;

        const char *path = url.fileSystemRepresentation;
        *selection = path ? strdup(path) : NULL;
        if (!*selection) {
            fail("Cannot read the destination from the Save panel");
            return -1;
        }
        return 1;
    }
}

int zp_confirm_file_action(void *handle, const char *message, const char *detail,
                           const char *primary, const char *alternate, int destructive_primary) {
    ZPHost *host = host_for(handle);
    if (!host || !host.window.isVisible || !NSThread.isMainThread || host.window.attachedSheet) {
        fail("Cannot attach a system confirmation to the editor window");
        return -1;
    }
    @autoreleasepool {
        NSAlert *alert = [NSAlert new];
        alert.alertStyle = NSAlertStyleWarning;
        alert.messageText = [NSString stringWithUTF8String:message] ?: @"Confirm File Action";
        alert.informativeText = [NSString stringWithUTF8String:detail] ?: @"";
        NSButton *confirm = [alert addButtonWithTitle:[NSString stringWithUTF8String:primary]];
        if (*alternate) [alert addButtonWithTitle:[NSString stringWithUTF8String:alternate]];
        NSButton *cancel = [alert addButtonWithTitle:@"Cancel"];
        cancel.keyEquivalent = @"\033";
        if (destructive_primary) {
            if (@available(macOS 11.0, *)) confirm.hasDestructiveAction = YES;
            // Return must not trigger Reload or Replace.
            confirm.keyEquivalent = @"";
        }
        if (*alternate) alert.window.initialFirstResponder = alert.buttons[1];

        __block BOOL complete = NO;
        __block NSModalResponse response = NSModalResponseCancel;
        [alert beginSheetModalForWindow:host.window completionHandler:^(NSModalResponse result) {
            response = result;
            complete = YES;
        }];
        // The editor owns the event loop. Dispatch AppKit events until the sheet closes.
        while (!complete && host.window.isVisible) {
            @autoreleasepool {
                NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.05];
                NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline
                                                      inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event) [NSApp sendEvent:event];
                [NSApp updateWindows];
            }
        }
        if (!complete && host.window.attachedSheet == alert.window) {
            [host.window endSheet:alert.window returnCode:NSModalResponseCancel];
        }
        restore_editor_focus(host);
        if (response == NSAlertFirstButtonReturn) return 1;
        if (*alternate && response == NSAlertSecondButtonReturn) return 2;
        return 0;
    }
}

void zp_event_clear(zp_event *event) {
    free(event->text);
    *event = (zp_event){0};
}

int zp_poll(void *handle, int wait_ms, zp_event *out) {
    ZPHost *host = host_for(handle);
    if (!host) return -1;
    @autoreleasepool {
        if (host.events.count == 0 && host.window) {
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:MAX(0, wait_ms) / 1000.0];
            NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:deadline
                                                  inMode:NSDefaultRunLoopMode dequeue:YES];
            if (event) [NSApp sendEvent:event];
            [NSApp updateWindows];
        }
        ZPQueuedEvent *queued = host.events.firstObject;
        if (!queued) return 0;
        [host.events removeObjectAtIndex:0];
        *out = queued->value;
        if (queued.text) {
            out->text_len = queued.text.length;
            out->text = malloc(out->text_len + 1);
            if (!out->text) {
                fail("Cannot allocate native input text");
                return -1;
            }
            if (out->text_len) memcpy(out->text, queued.text.bytes, out->text_len);
            out->text[out->text_len] = '\0';
        }
        return 1;
    }
}

int zp_resize(void *handle, int width, int height) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    return resize_canvas(host, width, height, host.view ? host.window.backingScaleFactor : host->scale);
}

int zp_resize_scaled(void *handle, int width, int height, double scale) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (host.view) return fail("An AppKit window follows its own backing scale");
    if (!(scale >= 1 && scale <= 4)) return fail("Window scale must be between 1 and 4");
    return resize_canvas(host, width, height, scale);
}

int zp_attach_window(void *handle, void *window) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (!host->hosted) return fail("Only a hosted raster can attach to a host window");
    if (!window || !NSThread.isMainThread) return fail("The host window must be attached on the main thread");
    host.window = (__bridge NSWindow *)window;
    return 1;
}

int zp_pixel_size(void *handle, int *width, int *height) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    *width = (int)CGBitmapContextGetWidth(host->canvas);
    *height = (int)CGBitmapContextGetHeight(host->canvas);
    return 1;
}

// Copy premultiplied sRGB RGBA rows without padding.
int zp_copy_rgba(void *handle, uint8_t *pixels, size_t len) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    size_t width = CGBitmapContextGetWidth(host->canvas);
    size_t height = CGBitmapContextGetHeight(host->canvas);
    size_t row = width * 4;
    if (!pixels || len < row * height) return fail("Pixel buffer is smaller than the raster");
    const uint8_t *source = CGBitmapContextGetData(host->canvas);
    size_t stride = CGBitmapContextGetBytesPerRow(host->canvas);
    if (!source) return fail("Quartz raster has no pixel data");
    if (stride == row) {
        memcpy(pixels, source, row * height);
    } else {
        for (size_t y = 0; y < height; y++) memcpy(pixels + y * row, source + y * stride, row);
    }
    return 1;
}

// UI2 normalizes pointer events. AppKit still reports the click count and
// unscaled wheel deltas of the event it is dispatching.
int zp_current_click_count(void) {
    NSEvent *event = NSApp.currentEvent;
    switch (event.type) {
        case NSEventTypeLeftMouseDown:
        case NSEventTypeRightMouseDown:
        case NSEventTypeOtherMouseDown: return (int)MAX(1, event.clickCount);
        default: return 1;
    }
}

int zp_current_scroll(double *dx, double *dy) {
    NSEvent *event = NSApp.currentEvent;
    if (event.type != NSEventTypeScrollWheel) return -1;
    *dx = event.scrollingDeltaX;
    *dy = event.scrollingDeltaY;
    return event.hasPreciseScrollingDeltas ? 1 : 0;
}

// Run work from the main run loop, outside the UI2 frame that is drawing.
void zp_main_async(void (*callback)(void *), void *context) {
    dispatch_async_f(dispatch_get_main_queue(), context, callback);
}

int zp_set_editor_fonts(void *handle, const uint8_t *mono, int mono_len,
                        const uint8_t *sans, int sans_len, const uint8_t *italic, int italic_len) {
    ZPHost *host = host_for(handle);
    if (!host || !mono || mono_len <= 0 || !sans || sans_len <= 0 || !italic || italic_len <= 0)
        return fail("Missing embedded editor fonts");
    @autoreleasepool {
        NSData *mono_data = [NSData dataWithBytes:mono length:mono_len];
        NSData *sans_data = [NSData dataWithBytes:sans length:sans_len];
        NSData *italic_data = [NSData dataWithBytes:italic length:italic_len];
        id editor_font = CFBridgingRelease(CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)mono_data));
        id interface_font = CFBridgingRelease(CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)sans_data));
        id italic_font = CFBridgingRelease(CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)italic_data));
        if (!editor_font || !interface_font || !italic_font) return fail("Cannot load embedded editor fonts");
        host.editorFont = editor_font;
        host.interfaceFont = interface_font;
        host.interfaceItalicFont = italic_font;
        return 1;
    }
}

int zp_set_editor_font_styles(void *handle, const uint8_t *bold, int bold_len, const uint8_t *italic, int italic_len,
                              const uint8_t *bold_italic, int bold_italic_len) {
    ZPHost *host = host_for(handle);
    if (!host || !bold || bold_len <= 0 || !italic || italic_len <= 0 || !bold_italic || bold_italic_len <= 0)
        return fail("Missing embedded editor font styles");
    @autoreleasepool {
        const uint8_t *bytes[] = {bold, italic, bold_italic};
        int lengths[] = {bold_len, italic_len, bold_italic_len};
        NSMutableArray *fonts = [NSMutableArray array];
        for (int i = 0; i < 3; i++) {
            NSData *data = [NSData dataWithBytes:bytes[i] length:lengths[i]];
            id descriptor = CFBridgingRelease(CTFontManagerCreateFontDescriptorFromData((__bridge CFDataRef)data));
            if (!descriptor) return fail("Cannot load embedded editor font styles");
            [fonts addObject:descriptor];
        }
        host.editorStyleFonts = fonts;
        return 1;
    }
}

// Overlay scrollers hide when idle, which Zed follows for its scrollbars.
int zp_overlay_scrollers(void) {
    return NSScroller.preferredScrollerStyle == NSScrollerStyleOverlay;
}

int zp_dark_appearance(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    @autoreleasepool {
        NSAppearance *appearance = host.window.effectiveAppearance ?: NSApplication.sharedApplication.effectiveAppearance;
        return [[appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
            isEqualToString:NSAppearanceNameDarkAqua];
    }
}

void zp_set_titlebar_background(void *handle, double r, double g, double b) {
    ZPHost *host = host_for(handle);
    if (!host.window) return;
    @autoreleasepool {
        NSColor *color = [NSColor colorWithSRGBRed:r green:g blue:b alpha:1];
        if (!host.window.titlebarAppearsTransparent) host.window.titlebarAppearsTransparent = YES;
        if (![host.window.backgroundColor isEqual:color]) host.window.backgroundColor = color;
    }
}

static CGRect drawing_rect(ZPHost *host, double x, double y, double w, double h) {
    return CGRectMake(x, host->height - y - h, w, h);
}

int zp_begin_frame(void *handle, double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    while (host->clip_depth > 0) {
        CGContextRestoreGState(host->canvas);
        host->clip_depth--;
    }
    CGContextSaveGState(host->canvas);
    CGContextSetBlendMode(host->canvas, kCGBlendModeCopy);
    CGContextSetRGBFillColor(host->canvas, r, g, b, a);
    CGContextFillRect(host->canvas, CGRectMake(0, 0, host->width, host->height));
    CGContextRestoreGState(host->canvas);
    host->background = *(const uint32_t *)CGBitmapContextGetData(host->canvas);
    return 1;
}

static double round_half_toward_zero(double value);

// snapped_rect snaps a rectangle's edges to device pixels in GPUI's top-down
// space, with halves toward zero, as Window::paint_quad does.
static CGRect snapped_rect(ZPHost *host, CGRect rect) {
    CGContextRef canvas = host->canvas;
    CGAffineTransform to_device = CGContextGetCTM(canvas);
    double canvas_height = (double)CGBitmapContextGetHeight(canvas);
    if (canvas_height <= 0 || to_device.a <= 0) return rect;
    CGRect device = CGRectApplyAffineTransform(rect, to_device);
    double left = round_half_toward_zero(CGRectGetMinX(device));
    double right = fmax(left, round_half_toward_zero(CGRectGetMaxX(device)));
    double top = round_half_toward_zero(canvas_height - CGRectGetMaxY(device));
    double bottom = fmax(top, round_half_toward_zero(canvas_height - CGRectGetMinY(device)));
    CGRect snapped = CGRectMake(left, canvas_height - bottom, right - left, bottom - top);
    return CGRectApplyAffineTransform(snapped, CGAffineTransformInvert(to_device));
}

int zp_fill_rect(void *handle, double x, double y, double w, double h,
                 double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (w < 0 || h < 0) return fail("Rectangle dimensions must be nonnegative");
    CGContextSetRGBFillColor(host->canvas, r, g, b, a);
    CGContextFillRect(host->canvas, snapped_rect(host, drawing_rect(host, x, y, w, h)));
    return 1;
}

int zp_fill_ellipse(void *handle, double x, double y, double w, double h,
                    double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (w < 0 || h < 0) return fail("Ellipse dimensions must be nonnegative");
    CGContextSetRGBFillColor(host->canvas, r, g, b, a);
    CGContextFillEllipseInRect(host->canvas, drawing_rect(host, x, y, w, h));
    return 1;
}

int zp_draw_icon(void *handle, const char *name, const uint8_t *svg, int len,
                 double x, double y, double size, double r, double g, double b, double a);

static double selection_curve_width(double start_x, double end_x, double radius) {
    double half = (end_x - start_x) / 2;
    return half < radius ? half : radius;
}

// One rounded selection shape, following GPUI's HighlightedRange::paint_lines:
// quadratic corners between consecutive rows of the selection.
static void fill_selection_lines(ZPHost *host, double start_y, double line_height, double radius, int count,
                                 const double *starts, const double *ends) {
    if (count <= 0) return;
    CGMutablePathRef path = CGPathCreateMutable();
    double h = host->height;
#define P(x, y) (x), h - (y)
    double top = selection_curve_width(starts[0], ends[0], radius);
    CGPathMoveToPoint(path, NULL, P(ends[0] - top, start_y));
    CGPathAddQuadCurveToPoint(path, NULL, P(ends[0], start_y), P(ends[0], start_y + radius));
    for (int i = 0; i < count; i++) {
        double bottom_y = start_y + (i + 1) * line_height;
        double right = ends[i];
        if (i + 1 < count) {
            double next = ends[i + 1];
            if (next == right) {
                CGPathAddLineToPoint(path, NULL, P(right, bottom_y));
            } else if (next < right) {
                double width = selection_curve_width(next, right, radius);
                CGPathAddLineToPoint(path, NULL, P(right, bottom_y - radius));
                CGPathAddQuadCurveToPoint(path, NULL, P(right, bottom_y), P(right - width, bottom_y));
                CGPathAddLineToPoint(path, NULL, P(next + width, bottom_y));
                CGPathAddQuadCurveToPoint(path, NULL, P(next, bottom_y), P(next, bottom_y + radius));
            } else {
                double width = selection_curve_width(right, next, radius);
                CGPathAddLineToPoint(path, NULL, P(right, bottom_y - radius));
                CGPathAddQuadCurveToPoint(path, NULL, P(right, bottom_y), P(right + width, bottom_y));
                CGPathAddLineToPoint(path, NULL, P(next - width, bottom_y));
                CGPathAddQuadCurveToPoint(path, NULL, P(next, bottom_y), P(next, bottom_y + radius));
            }
        } else {
            double width = selection_curve_width(starts[i], right, radius);
            CGPathAddLineToPoint(path, NULL, P(right, bottom_y - radius));
            CGPathAddQuadCurveToPoint(path, NULL, P(right, bottom_y), P(right - width, bottom_y));
            CGPathAddLineToPoint(path, NULL, P(starts[i] + width, bottom_y));
            CGPathAddQuadCurveToPoint(path, NULL, P(starts[i], bottom_y), P(starts[i], bottom_y - radius));
        }
    }
    double last_start = starts[count - 1];
    if (starts[0] > last_start) {
        double width = selection_curve_width(last_start, starts[0], radius);
        double second_top = start_y + line_height;
        CGPathAddLineToPoint(path, NULL, P(last_start, second_top + radius));
        CGPathAddQuadCurveToPoint(path, NULL, P(last_start, second_top), P(last_start + width, second_top));
        CGPathAddLineToPoint(path, NULL, P(starts[0] - width, second_top));
        CGPathAddQuadCurveToPoint(path, NULL, P(starts[0], second_top), P(starts[0], second_top - radius));
    }
    CGPathAddLineToPoint(path, NULL, P(starts[0], start_y + radius));
    CGPathAddQuadCurveToPoint(path, NULL, P(starts[0], start_y), P(starts[0] + top, start_y));
    CGPathCloseSubpath(path);
#undef P
    CGContextAddPath(host->canvas, path);
    CGContextFillPath(host->canvas);
    CGPathRelease(path);
}

// Draw Zed's elevated surface (ElevationIndex::ElevatedSurface): two shadows,
// a rounded fill and a one-point border.
int zp_stroke_rounded_rect(void *handle, double x, double y, double w, double h, double radius,
                           double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    CGContextRef canvas = host->canvas;
    CGRect rect = drawing_rect(host, x, y, w, h);
    CGPathRef border = CGPathCreateWithRoundedRect(CGRectInset(rect, 0.5, 0.5), radius - 0.5, radius - 0.5, NULL);
    CGContextSetRGBStrokeColor(canvas, r, g, b, a);
    CGContextSetLineWidth(canvas, 1);
    CGContextAddPath(canvas, border);
    CGContextStrokePath(canvas);
    CGPathRelease(border);
    return 1;
}

int zp_draw_elevated_surface(void *handle, double x, double y, double w, double h, double radius,
                             double br, double bg, double bb, double ba,
                             double er, double eg, double eb, double ea, double near_alpha) {
    const double shadows[2][3] = {{2, 3, 0.12}, {1, 0, near_alpha}};
    return zp_draw_shadowed_surface(handle, x, y, w, h, radius, br, bg, bb, ba, er, eg, eb, ea, shadows, 2, 1);
}

// Zed's buffer header: a rounded box, with GPUI's shadow_md while it
// sticks to the top of a multibuffer.
int zp_draw_header_surface(void *handle, double x, double y, double w, double h, double radius,
                           double br, double bg, double bb, double ba,
                           double er, double eg, double eb, double ea, int sticky) {
    const double shadows[2][3] = {{4, 6, 0.1}, {2, 4, 0.1}};
    return zp_draw_shadowed_surface(handle, x, y, w, h, radius, br, bg, bb, ba, er, eg, eb, ea, shadows,
                                    sticky ? 2 : 0, 1);
}

// Zed's ModalSurface elevation, light or dark: offset, blur and alpha.
int zp_draw_modal_surface(void *handle, double x, double y, double w, double h, double radius,
                          double br, double bg, double bb, double ba,
                          double er, double eg, double eb, double ea, int dark) {
    const double shadows[4][3] = {{2, 3, dark ? 0.12 : 0.06}, {3, 6, dark ? 0.08 : 0.06}, {6, 12, 0.04},
                                  {1, 0, dark ? 0.12 : 0.04}};
    return zp_draw_shadowed_surface(handle, x, y, w, h, radius, br, bg, bb, ba, er, eg, eb, ea, shadows, 4, 1);
}

int zp_draw_shadowed_surface(void *handle, double x, double y, double w, double h, double radius,
                             double br, double bg, double bb, double ba,
                             double er, double eg, double eb, double ea, const double shadows[][3], int count,
                             int device_space) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    CGContextRef canvas = host->canvas;
    // Shadow offsets and blurs ignore the canvas's scale; device_space
    // gives them in points by scaling to device pixels.
    double unit = device_space ? CGContextGetCTM(canvas).a : 1;
    // GPUI's blur spreads further than Core Graphics' for the same radius.
    double blur_scale = device_space ? 1.5 : 1;
    CGRect rect = drawing_rect(host, x, y, w, h);
    CGPathRef shape = CGPathCreateWithRoundedRect(rect, radius, radius, NULL);
    for (int i = 0; i < count; i++) {
        CGContextSaveGState(canvas);
        CGColorRef color = CGColorCreateGenericRGB(0, 0, 0, shadows[i][2]);
        // The canvas is flipped, so a downward offset is negative.
        CGContextSetShadowWithColor(canvas, CGSizeMake(0, -shadows[i][0] * unit), shadows[i][1] * unit * blur_scale, color);
        CGContextSetRGBFillColor(canvas, br, bg, bb, ba);
        CGContextAddPath(canvas, shape);
        CGContextFillPath(canvas);
        CGContextRestoreGState(canvas);
        CGColorRelease(color);
    }
    CGContextSetRGBFillColor(canvas, br, bg, bb, ba);
    CGContextAddPath(canvas, shape);
    CGContextFillPath(canvas);
    CGPathRelease(shape);
    CGPathRef border = CGPathCreateWithRoundedRect(CGRectInset(rect, 0.5, 0.5), radius - 0.5, radius - 0.5, NULL);
    CGContextSetRGBStrokeColor(canvas, er, eg, eb, ea);
    CGContextSetLineWidth(canvas, 1);
    CGContextAddPath(canvas, border);
    CGContextStrokePath(canvas);
    CGPathRelease(border);
    return 1;
}

// Fill a selection like GPUI's HighlightedRange::paint. A first row that starts
// right of the second row's end is a separate shape.
int zp_fill_selection(void *handle, double start_y, double line_height, double radius, int count,
                      const double *starts, const double *ends, double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (count <= 0) return 1;
    CGContextSetRGBFillColor(host->canvas, r, g, b, a);
    if (count >= 2 && starts[0] > ends[1]) {
        fill_selection_lines(host, start_y, line_height, radius, 1, starts, ends);
        fill_selection_lines(host, start_y + line_height, line_height, radius, count - 1, starts + 1, ends + 1);
    } else {
        fill_selection_lines(host, start_y, line_height, radius, count, starts, ends);
    }
    return 1;
}

static double round_half_toward_zero(double value);

// GPUI's Window::paint_svg renders an SVG at twice its device size into an
// alpha mask, and draws it at half that size with its origin rounded to a
// device pixel. The linear sampler averages each 2x2 block.
static void draw_icon_mask(ZPHost *host, NSImage *icon, double x, double y, double size,
                           double r, double g, double b, double a) {
    CGContextRef canvas = host->canvas;
    CGAffineTransform to_device = CGContextGetCTM(canvas);
    double scale = to_device.a;
    CGRect device = CGRectApplyAffineTransform(drawing_rect(host, x, y, size, size), to_device);
    double canvas_height = (double)CGBitmapContextGetHeight(canvas);
    if (canvas_height <= 0) canvas_height = host->height * scale;
    if (scale <= 0) return;
    // Snap the bounds' edges in GPUI's top-down device space.
    double left = round_half_toward_zero(CGRectGetMinX(device));
    double right = fmax(left, round_half_toward_zero(CGRectGetMaxX(device)));
    double top = round_half_toward_zero(canvas_height - CGRectGetMaxY(device));
    double bottom = fmax(top, round_half_toward_zero(canvas_height - CGRectGetMinY(device)));
    size_t tile_width = (size_t)ceil((right - left) * 2), tile_height = (size_t)ceil((bottom - top) * 2);
    if (tile_width == 0 || tile_height == 0) return;
    size_t width = (tile_width + 1) / 2, rows = (tile_height + 1) / 2;
    double origin_x = round_half_toward_zero((left + right) / 2 - tile_width / 4.0);
    double origin_top = round_half_toward_zero((top + bottom) / 2 - tile_height / 4.0);
    CGRect target = CGRectMake(origin_x, canvas_height - origin_top - rows, width, rows);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    uint8_t *large = calloc(tile_width * tile_height * 4, 1), *bytes = calloc(width * rows, 1);
    CGContextRef mask = large && bytes ? CGBitmapContextCreate(large, tile_width, tile_height, 8, tile_width * 4, rgb,
                                                                 kCGImageAlphaPremultipliedLast) : NULL;
    if (mask) {
        CGContextSetShouldAntialias(mask, true);
        CGContextSetInterpolationQuality(mask, kCGInterpolationHigh);
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithCGContext:mask flipped:NO]];
        [icon drawInRect:NSMakeRect(0, 0, tile_width, tile_height) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1];
        [NSGraphicsContext restoreGraphicsState];
        CGContextRelease(mask);
        for (size_t row = 0; row < rows; row++) {
            for (size_t column = 0; column < width; column++) {
                unsigned sum = 0;
                for (size_t dy = 0; dy < 2; dy++) {
                    for (size_t dx = 0; dx < 2; dx++) {
                        size_t sy = row * 2 + dy, sx = column * 2 + dx;
                        if (sy < tile_height && sx < tile_width) sum += large[(sy * tile_width + sx) * 4 + 3];
                    }
                }
                bytes[row * width + column] = (uint8_t)((sum + 2) / 4);
            }
        }
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, width * rows, NULL);
        CGImageRef image = CGImageCreate(width, rows, 8, 8, width, gray, kCGImageAlphaNone, provider, NULL, false,
                                         kCGRenderingIntentDefault);
        if (image) {
            CGRect user = CGRectApplyAffineTransform(target, CGAffineTransformInvert(to_device));
            CGContextSaveGState(canvas);
            CGContextClipToMask(canvas, user, image);
            CGContextSetRGBFillColor(canvas, r, g, b, a);
            CGContextFillRect(canvas, user);
            CGContextRestoreGState(canvas);
            CGImageRelease(image);
        }
        CGDataProviderRelease(provider);
        CGColorSpaceRelease(gray);
    }
    CGColorSpaceRelease(rgb);
    free(large);
    free(bytes);
}

int zp_draw_sidebar_icon(void *handle, const char *name, const uint8_t *svg, int len,
                         double x, double y, double r, double g, double b, double a) {
    return zp_draw_icon(handle, name, svg, len, x, y, 16, r, g, b, a);
}

// Draw a tinted SVG icon in a size x size box at (x, y).
int zp_draw_icon(void *handle, const char *name, const uint8_t *svg, int len,
                 double x, double y, double size, double r, double g, double b, double a) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    @autoreleasepool {
        if (!host.sidebarIcons) host.sidebarIcons = [NSMutableDictionary new];
        NSString *key = [NSString stringWithUTF8String:name];
        NSImage *icon = host.sidebarIcons[key];
        if (!icon) {
            icon = [[NSImage alloc] initWithData:[NSData dataWithBytes:svg length:(NSUInteger)len]];
            if (!icon) return fail("Cannot decode a built-in sidebar icon");
            host.sidebarIcons[key] = icon;
        }

        draw_icon_mask(host, icon, x, y, size, r, g, b, a);
    }
    return 1;
}

int zp_clip(void *handle, double x, double y, double w, double h) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (host->clip_depth == 32) return fail("Native clip stack limit exceeded");
    if (w < 0 || h < 0) return fail("Clip dimensions must be nonnegative");
    CGContextSaveGState(host->canvas);
    CGContextClipToRect(host->canvas, drawing_rect(host, x, y, w, h));
    host->clip_depth++;
    return 1;
}

// Move the drawing origin. The translation is popped like a clip.
int zp_push_origin(void *handle, double x, double y) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (host->clip_depth == 32) return fail("Native clip stack limit exceeded");
    CGContextSaveGState(host->canvas);
    CGContextTranslateCTM(host->canvas, x, -y);
    host->clip_depth++;
    return 1;
}

int zp_unclip(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (host->clip_depth == 0) return fail("Native clip stack is empty");
    CGContextRestoreGState(host->canvas);
    host->clip_depth--;
    return 1;
}

static NSString *decode(const char *text, int len) {
    if (len < 0 || (unsigned int)len > ZP_CLIP_LIMIT || (len && memchr(text, 0, len))) {
        fail("Text must be UTF-8 without NUL and at most 16 MiB");
        return nil;
    }
    NSString *decoded = [[NSString alloc] initWithBytes:text length:len encoding:NSUTF8StringEncoding];
    if (!decoded) fail("Text contains invalid UTF-8");
    // Foundation strips an initial BOM, but here the bytes belong to a document line.
    if (decoded && len >= 3 && memcmp(text, "\xef\xbb\xbf", 3) == 0) {
        return [@"\uFEFF" stringByAppendingString:decoded];
    }
    return decoded;
}

// Byte ranges arrive checked and ordered. Walk their UTF-8 boundaries once to
// find the UTF-16 indices required by the attributed string.
static NSUInteger advance_utf16(const char *text, int *offset, NSUInteger index, int end) {
    while (*offset < end) {
        unsigned char byte = text[(*offset)++];
        if ((byte & 0xc0) != 0x80) index += byte >= 0xf0 ? 2 : 1;
    }
    return index;
}

typedef enum { ZP_FONT_EDITOR, ZP_FONT_UI, ZP_FONT_UI_ITALIC } zp_font_kind;

static NSDictionary *text_attributes(ZPHost *host, double size, zp_font_kind kind) {
    if (!isfinite(size) || size <= 0 || size > 512) {
        fail("Invalid font size");
        return nil;
    }
    id descriptor = kind == ZP_FONT_EDITOR ? host.editorFont :
                    kind == ZP_FONT_UI_ITALIC ? host.interfaceItalicFont : host.interfaceFont;
    id font = descriptor
        ? CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)descriptor, size, NULL))
        : [NSFont monospacedSystemFontOfSize:size weight:NSFontWeightRegular];
    if (!font) {
        fail("Cannot create Core Text font");
        return nil;
    }
    CTFontRef ct_font = (__bridge CTFontRef)font;
    UniChar space = ' ';
    CGGlyph glyph = 0;
    CTFontGetGlyphsForCharacters(ct_font, &space, &glyph, 1);
    NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
    paragraph.tabStops = @[];
    paragraph.defaultTabInterval = CTFontGetAdvancesForGlyphs(ct_font, kCTFontOrientationHorizontal, &glyph, NULL, 1)
        * ZP_TAB_COLUMNS;
    return @{NSFontAttributeName: font, NSParagraphStyleAttributeName: paragraph};
}

// The editor font's digit metrics, which size Zed's gutter: the bounding-box
// width and advance of '0', and the font's descent. GPUI's em_width is the
// bounding-box width of 'm'.
int zp_editor_digit_metrics(void *handle, double size, double *width, double *advance, double *descent,
                            double *em_width) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    @autoreleasepool {
        NSDictionary *attributes = text_attributes(host, size, ZP_FONT_EDITOR);
        if (!attributes) return 0;
        CTFontRef font = (__bridge CTFontRef)attributes[NSFontAttributeName];
        UniChar zero = '0';
        CGGlyph glyph = 0;
        if (!CTFontGetGlyphsForCharacters(font, &zero, &glyph, 1)) return fail("The editor font has no digit zero");
        CGRect bounds = CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationHorizontal, &glyph, NULL, 1);
        *width = bounds.size.width;
        *advance = CTFontGetAdvancesForGlyphs(font, kCTFontOrientationHorizontal, &glyph, NULL, 1);
        *descent = CTFontGetDescent(font);
        UniChar em = 'm';
        CGGlyph em_glyph = 0;
        if (!CTFontGetGlyphsForCharacters(font, &em, &em_glyph, 1)) return fail("The editor font has no letter m");
        *em_width = CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationHorizontal, &em_glyph, NULL, 1).size.width;
        return 1;
    }
}

// A color range of a line in UTF-16 indices.
typedef struct {
    CFIndex start;
    CFIndex end;
    double r, g, b;
} zp_glyph_color;

// set_font_runs sets the font of each run of a line. Like GPUI's font_runs,
// a run ends wherever the color or the face changes, and like its
// layout_line, every other run is a hair larger, which keeps Core Text from
// shaping ligatures across runs. The first run keeps its exact size.
static void set_font_runs(ZPHost *host, NSMutableAttributedString *attributed, double size, zp_font_kind kind,
                          const zp_glyph_color *colors, const int *styles, int count) {
    CFIndex length = (CFIndex)attributed.length, at = 0;
    int next = 0;
    BOOL nudge = NO;
    while (at < length) {
        while (next < count && colors[next].end <= at) next++;
        int style = 0;
        CFIndex end = length;
        if (next < count && colors[next].start <= at) {
            style = styles[next];
            end = colors[next].end;
            // Merge following ranges of the same color and face.
            for (int later = next + 1; later < count; later++) {
                if (colors[later].start != end || styles[later] != style || colors[later].r != colors[next].r
                    || colors[later].g != colors[next].g || colors[later].b != colors[next].b) {
                    break;
                }
                end = colors[later].end;
            }
        } else if (next < count) {
            end = colors[next].start;
        }
        if (style || nudge) {
            id descriptor = style && kind == ZP_FONT_EDITOR && host.editorStyleFonts.count == 3
                ? host.editorStyleFonts[style - 1] : (kind == ZP_FONT_EDITOR ? host.editorFont : nil);
            double run_size = nudge ? nextafter(size, INFINITY) : size;
            id font = descriptor
                ? CFBridgingRelease(CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)descriptor, run_size, NULL))
                : nil;
            if (font) [attributed addAttribute:NSFontAttributeName value:font range:NSMakeRange(at, end - at)];
        }
        nudge = !nudge;
        at = end;
    }
}

// colored_layout shapes a line with its font runs. Colors do not affect
// shaping; each color range is returned in UTF-16 indices.
static CTLineRef colored_layout(ZPHost *host, NSString *text, double size, zp_font_kind kind, const char *utf8,
                                const zp_text_color *colors, int count, zp_glyph_color *glyph_colors) {
    if (!text) return NULL;
    NSMutableDictionary *attributes = [text_attributes(host, size, kind) mutableCopy];
    if (!attributes) return NULL;
    attributes[(__bridge NSString *)kCTForegroundColorFromContextAttributeName] = @YES;
    NSMutableAttributedString *attributed = [[NSMutableAttributedString alloc] initWithString:text attributes:attributes];
    int offset = 0;
    NSUInteger index = 0;
    int *styles = count > 0 ? calloc(count, sizeof(int)) : NULL;
    if (count > 0 && !styles) {
        fail("Cannot allocate text styles");
        return NULL;
    }
    for (int i = 0; i < count; i++) {
        NSUInteger begin = advance_utf16(utf8, &offset, index, colors[i].start);
        index = advance_utf16(utf8, &offset, begin, colors[i].end);
        uint32_t rgb = colors[i].rgb;
        glyph_colors[i] = (zp_glyph_color){
            (CFIndex)begin, (CFIndex)index, ((rgb >> 16) & 255) / 255.0, ((rgb >> 8) & 255) / 255.0, (rgb & 255) / 255.0
        };
        styles[i] = colors[i].style & (ZP_TEXT_BOLD | ZP_TEXT_ITALIC);
    }
    if (count > 0 && kind == ZP_FONT_EDITOR) set_font_runs(host, attributed, size, kind, glyph_colors, styles, count);
    free(styles);
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attributed);
    if (!line) fail("Cannot shape text with Core Text");
    return line;
}

static CTLineRef layout(ZPHost *host, NSString *text, double size, zp_font_kind kind) {
    return colored_layout(host, text, size, kind, NULL, NULL, 0, NULL);
}

// GPUI draws text from glyph masks (gpui_apple text_system and the
// monochrome sprite shader): each glyph is rasterized alone at its device
// pixel plus a quarter-pixel horizontal variant, into an alpha-only
// bitmap with subpixel positioning and no quantization. With font smoothing,
// Core Graphics thickens strokes by the fill's luminance, so GPUI fills with
// a gray chosen from the text color. The color is then blended through the
// mask. Drawing the same way keeps zed.v's glyph edges identical to Zed's.
static const int zp_subpixel_variants = 4;

static double round_half_toward_zero(double value) {
    double rounded = round(value);
    return fabs(value - trunc(value)) == 0.5 ? trunc(value) : rounded;
}

static bool font_smoothing_allowed(void) {
    static int allowed = -1;
    if (allowed < 0) {
        CFPropertyListRef value = CFPreferencesCopyAppValue(CFSTR("AppleFontSmoothing"), kCFPreferencesCurrentApplication);
        allowed = 1;
        if (value) {
            int number = 1;
            if (CFGetTypeID(value) == CFNumberGetTypeID() && CFNumberGetValue(value, kCFNumberIntType, &number)) {
                allowed = number != 0;
            }
            CFRelease(value);
        }
    }
    return allowed;
}

static int glyph_dilation(double r, double g, double b) {
    if (!font_smoothing_allowed()) return 0;
    double luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    int level = (int)floor(4 * luminance + 0.5);
    return level < 0 ? 0 : (level > 4 ? 4 : level);
}

static void draw_run_mask(ZPHost *host, CTRunRef run, CFIndex first, CFIndex limit, CGPoint origin,
                          double r, double g, double b, double a) {
    CGContextRef canvas = host->canvas;
    CFIndex count = CTRunGetGlyphCount(run);
    if (count <= 0) return;
    CTFontRef font = CFDictionaryGetValue(CTRunGetAttributes(run), kCTFontAttributeName);
    CGGlyph *glyphs = malloc(sizeof(CGGlyph) * count);
    CGPoint *positions = malloc(sizeof(CGPoint) * count);
    CGPoint *device = malloc(sizeof(CGPoint) * count);
    CGRect *rects = malloc(sizeof(CGRect) * count);
    if (!glyphs || !positions || !device || !rects) goto done;
    CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs);
    CTRunGetPositions(run, CFRangeMake(0, 0), positions);
    CTFontGetBoundingRectsForGlyphs(font, kCTFontOrientationDefault, glyphs, rects, count);
    // The CTM maps to the bitmap's pixels, with the origin at the bottom left.
    CGAffineTransform to_device = CGContextGetCTM(canvas);
    double scale = to_device.a;
    CGRect bounds = CGRectNull;
    for (CFIndex i = first; i < limit; i++) {
        CGPoint point = CGPointApplyAffineTransform(
            CGPointMake(origin.x + positions[i].x, origin.y + positions[i].y), to_device);
        // Window::paint_glyph rounds the origin to a quarter pixel across and
        // a whole pixel down, with halves toward zero.
        device[i] = CGPointMake(round_half_toward_zero(point.x * zp_subpixel_variants) / zp_subpixel_variants,
                                round_half_toward_zero(point.y));
        CGRect glyph = rects[i];
        if (CGRectIsEmpty(glyph)) continue;
        CGRect scaled = CGRectMake(device[i].x + glyph.origin.x * scale, device[i].y + glyph.origin.y * scale,
                                   glyph.size.width * scale, glyph.size.height * scale);
        bounds = CGRectUnion(bounds, scaled);
    }
    if (CGRectIsNull(bounds)) goto done;
    bounds = CGRectIntegral(CGRectInset(bounds, -2, -2));
    size_t width = (size_t)bounds.size.width, rows = (size_t)bounds.size.height;
    uint8_t *bytes = calloc(width * rows, 1);
    if (!bytes) goto done;
    CGContextRef mask = CGBitmapContextCreate(bytes, width, rows, 8, width, NULL, kCGImageAlphaOnly);
    if (mask) {
        CGContextSetAllowsAntialiasing(mask, true);
        CGContextSetShouldAntialias(mask, true);
        CGContextSetAllowsFontSubpixelPositioning(mask, true);
        CGContextSetShouldSubpixelPositionFonts(mask, true);
        CGContextSetAllowsFontSubpixelQuantization(mask, false);
        CGContextSetShouldSubpixelQuantizeFonts(mask, false);
        int dilation = glyph_dilation(r, g, b);
        CGContextSetAllowsFontSmoothing(mask, dilation > 0);
        CGContextSetShouldSmoothFonts(mask, dilation > 0);
        CGContextSetGrayFillColor(mask, dilation > 0 ? dilation * 0.25 : 0, 1);
        for (CFIndex i = first; i < limit; i++) {
            CGContextSaveGState(mask);
            CGContextTranslateCTM(mask, device[i].x - bounds.origin.x, device[i].y - bounds.origin.y);
            CGContextScaleCTM(mask, scale, scale);
            CGPoint zero = CGPointZero;
            CTFontDrawGlyphs(font, &glyphs[i], &zero, 1, mask);
            CGContextRestoreGState(mask);
        }
        CGContextRelease(mask);
        // The coverage becomes a gray clip mask for the canvas.
        CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
        CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, bytes, width * rows, NULL);
        CGImageRef image = CGImageCreate(width, rows, 8, 8, width, gray, kCGImageAlphaNone, provider, NULL, false,
                                         kCGRenderingIntentDefault);
        if (image) {
            CGRect user = CGRectApplyAffineTransform(bounds, CGAffineTransformInvert(to_device));
            CGContextSaveGState(canvas);
            CGContextClipToMask(canvas, user, image);
            CGContextSetRGBFillColor(canvas, r, g, b, a);
            CGContextFillRect(canvas, user);
            CGContextRestoreGState(canvas);
            CGImageRelease(image);
        }
        CGDataProviderRelease(provider);
        CGColorSpaceRelease(gray);
    }
    free(bytes);
done:
    free(glyphs);
    free(positions);
    free(device);
    free(rects);
}

// draw_line_masks draws each run of a line through glyph masks. Like GPUI's
// ShapedLine::paint, color does not affect shaping: each glyph takes the
// color of the range that holds its first character. Color emoji keep Core
// Text's drawing.
static void draw_line_masks(ZPHost *host, CTLineRef line, CGPoint origin, double r, double g, double b, double a,
                            const zp_glyph_color *colors, int color_count) {
    CFArrayRef runs = CTLineGetGlyphRuns(line);
    for (CFIndex index = 0; index < CFArrayGetCount(runs); index++) {
        CTRunRef run = CFArrayGetValueAtIndex(runs, index);
        CFDictionaryRef attributes = CTRunGetAttributes(run);
        CTFontRef font = CFDictionaryGetValue(attributes, kCTFontAttributeName);
        if (!font || (CTFontGetSymbolicTraits(font) & kCTFontTraitColorGlyphs)) {
            CGContextSetTextPosition(host->canvas, origin.x, origin.y);
            CTRunDraw(run, host->canvas, CFRangeMake(0, 0));
            continue;
        }
        CFIndex count = CTRunGetGlyphCount(run);
        if (count <= 0) continue;
        if (color_count == 0) {
            draw_run_mask(host, run, 0, count, origin, r, g, b, a);
            continue;
        }
        CFIndex *indices = malloc(sizeof(CFIndex) * count);
        if (!indices) continue;
        CTRunGetStringIndices(run, CFRangeMake(0, 0), indices);
        CFIndex first = 0;
        int previous = -2;
        for (CFIndex glyph = 0; glyph <= count; glyph++) {
            int color = -1;
            if (glyph < count) {
                for (int i = 0; i < color_count; i++) {
                    if (indices[glyph] >= colors[i].start && indices[glyph] < colors[i].end) {
                        color = i;
                        break;
                    }
                }
            }
            if (glyph == count || (glyph > first && color != previous)) {
                if (previous >= 0) {
                    draw_run_mask(host, run, first, glyph, origin, colors[previous].r, colors[previous].g,
                                  colors[previous].b, a);
                } else {
                    draw_run_mask(host, run, first, glyph, origin, r, g, b, a);
                }
                first = glyph;
            }
            previous = color;
        }
        free(indices);
    }
}

static int draw_text(ZPHost *host, const char *text, int len, double x, double y,
                     double size, double r, double g, double b, double a, zp_font_kind kind,
                     const zp_text_color *colors, int count) {
    if (!host) return 0;
    @autoreleasepool {
        zp_glyph_color *glyph_colors = count > 0 ? malloc(sizeof(zp_glyph_color) * count) : NULL;
        if (count > 0 && !glyph_colors) return fail("Cannot allocate text colors");
        CTLineRef line = colored_layout(host, decode(text, len), size, kind, text, colors, count, glyph_colors);
        if (!line) {
            free(glyph_colors);
            return 0;
        }
        CGFloat ascent;
        CTLineGetTypographicBounds(line, &ascent, NULL, NULL);
        CGContextSetRGBFillColor(host->canvas, r, g, b, a);
        draw_line_masks(host, line, CGPointMake(x, host->height - y - ascent), r, g, b, a, glyph_colors, count);
        CFRelease(line);
        free(glyph_colors);
        return 1;
    }
}

int zp_draw_colored_text(void *handle, const char *text, int len, double x, double y,
                        double size, double r, double g, double b, double a,
                        const zp_text_color *colors, int count) {
    return draw_text(host_for(handle), text, len, x, y, size, r, g, b, a, ZP_FONT_EDITOR, colors, count);
}

int zp_draw_text(void *handle, const char *text, int len, double x, double y,
                 double size, double r, double g, double b, double a) {
    return zp_draw_colored_text(handle, text, len, x, y, size, r, g, b, a, NULL, 0);
}

int zp_draw_ui_text(void *handle, const char *text, int len, double x, double y,
                    double size, double r, double g, double b, double a) {
    return draw_text(host_for(handle), text, len, x, y, size, r, g, b, a, ZP_FONT_UI, NULL, 0);
}

int zp_draw_ui_italic_text(void *handle, const char *text, int len, double x, double y,
                           double size, double r, double g, double b, double a) {
    return draw_text(host_for(handle), text, len, x, y, size, r, g, b, a, ZP_FONT_UI_ITALIC, NULL, 0);
}

static int measure_text(ZPHost *host, const char *text, int len, double size, zp_font_kind kind,
                        double *width, double *height, double *ascent) {
    if (!host) return 0;
    @autoreleasepool {
        CTLineRef line = layout(host, decode(text, len), size, kind);
        if (!line) return 0;
        CGFloat line_ascent, descent, leading;
        *width = CTLineGetTypographicBounds(line, &line_ascent, &descent, &leading);
        *height = ceil(line_ascent + descent + leading);
        *ascent = line_ascent;
        CFRelease(line);
        return 1;
    }
}

int zp_measure(void *handle, const char *text, int len, double size,
               double *width, double *height, double *ascent) {
    return measure_text(host_for(handle), text, len, size, ZP_FONT_EDITOR, width, height, ascent);
}

int zp_measure_ui_text(void *handle, const char *text, int len, double size,
                       double *width, double *height, double *ascent) {
    return measure_text(host_for(handle), text, len, size, ZP_FONT_UI, width, height, ascent);
}

int zp_measure_ui_italic_text(void *handle, const char *text, int len, double size,
                              double *width, double *height, double *ascent) {
    return measure_text(host_for(handle), text, len, size, ZP_FONT_UI_ITALIC, width, height, ascent);
}

// Foundation and Core Text index UTF-16. The V document indexes UTF-8 bytes.
static NSUInteger utf16_offset(const char *text, int len, int offset) {
    if (offset >= 0 && offset <= len && (offset == len || (text[offset] & 0xc0) != 0x80)) {
        NSString *prefix = decode(text, offset);
        if (prefix) return prefix.length;
    }
    fail("Text offset is outside the string or splits UTF-8");
    return NSNotFound;
}

static int utf8_offset(NSString *text, NSUInteger offset) {
    return (int)[[text substringToIndex:offset] lengthOfBytesUsingEncoding:NSUTF8StringEncoding];
}

double zp_caret_x(void *handle, const char *text, int len, double size, int offset) {
    ZPHost *host = host_for(handle);
    if (!host) return -1.0e200;
    @autoreleasepool {
        NSUInteger index = utf16_offset(text, len, offset);
        if (index == NSNotFound) return -1.0e200;
        CTLineRef line = layout(host, decode(text, len), size, ZP_FONT_EDITOR);
        if (!line) return -1.0e200;
        CGFloat x = CTLineGetOffsetForStringIndex(line, index, NULL);
        CFRelease(line);
        return x;
    }
}

int zp_hit_test(void *handle, const char *text, int len, double size, double x) {
    ZPHost *host = host_for(handle);
    if (!host) return -1;
    if (!isfinite(x)) {
        fail("Non-finite text hit-test coordinate");
        return -1;
    }
    @autoreleasepool {
        NSString *decoded = decode(text, len);
        CTLineRef line = layout(host, decoded, size, ZP_FONT_EDITOR);
        if (!line) return -1;
        CFIndex index = CTLineGetStringIndexForPosition(line, CGPointMake(x, 0));
        if (index == kCFNotFound) index = x <= 0 ? 0 : decoded.length;
        if ((NSUInteger)index < decoded.length) {
            NSRange cluster = [decoded rangeOfComposedCharacterSequenceAtIndex:index];
            if ((NSUInteger)index != cluster.location) {
                CGFloat left = CTLineGetOffsetForStringIndex(line, cluster.location, NULL);
                CGFloat right = CTLineGetOffsetForStringIndex(line, NSMaxRange(cluster), NULL);
                index = fabs(x - left) <= fabs(x - right) ? cluster.location : NSMaxRange(cluster);
            }
        }
        CFRelease(line);
        return utf8_offset(decoded, MIN((NSUInteger)index, decoded.length));
    }
}

int zp_cluster_boundary(void *handle, const char *text, int len, int offset, int direction) {
    if (!host_for(handle)) return -1;
    if (direction == 0) {
        fail("Invalid grapheme movement direction");
        return -1;
    }
    @autoreleasepool {
        NSString *decoded = decode(text, len);
        if (!decoded) return -1;
        NSUInteger index = utf16_offset(text, len, offset);
        if (index == NSNotFound) return -1;
        if (direction < 0 && index > 0) {
            index = [decoded rangeOfComposedCharacterSequenceAtIndex:index - 1].location;
        } else if (direction > 0 && index < decoded.length) {
            index = NSMaxRange([decoded rangeOfComposedCharacterSequenceAtIndex:index]);
        }
        return utf8_offset(decoded, index);
    }
}

int zp_grapheme_boundaries(void *handle, const char *text, int len, int32_t *offsets) {
    if (!host_for(handle)) return -1;
    @autoreleasepool {
        NSString *decoded = decode(text, len);
        if (!decoded) return -1;
        int count = 0, byte = 0;
        NSUInteger index = 0;
        offsets[count++] = 0;
        while (index < decoded.length) {
            NSUInteger end = NSMaxRange([decoded rangeOfComposedCharacterSequenceAtIndex:index]);
            // Walk the UTF-8 once as Foundation advances through UTF-16.
            while (index < end) {
                index += (unsigned char)text[byte] >= 0xf0 ? 2 : 1;
                byte++;
                while (byte < len && (text[byte] & 0xc0) == 0x80) byte++;
            }
            offsets[count++] = byte;
        }
        return count;
    }
}

int zp_wrap_starts(void *handle, const char *text, int len, double size, double width,
                   int32_t *offsets, int capacity, int ui_font) {
    ZPHost *host = host_for(handle);
    if (!host) return -1;
    if (!isfinite(width) || width <= 0) {
        fail("Invalid line wrap width");
        return -1;
    }
    @autoreleasepool {
        NSString *decoded = decode(text, len);
        NSDictionary *attributes = text_attributes(host, size, ui_font ? ZP_FONT_UI : ZP_FONT_EDITOR);
        if (!decoded || !attributes) return -1;
        NSAttributedString *line = [[NSAttributedString alloc] initWithString:decoded attributes:attributes];
        CTTypesetterRef typesetter = CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)line);
        if (!typesetter) {
            fail("Cannot create Core Text typesetter");
            return -1;
        }
        int byte = 0, count = 1;
        if (capacity > 0) offsets[0] = 0;
        for (NSUInteger start = 0; start < decoded.length;) {
            CFIndex length = CTTypesetterSuggestLineBreak(typesetter, start, width);
            NSUInteger end = length > 0 ? start + (NSUInteger)length : start;
            if (end >= decoded.length) break;
            NSRange cluster = [decoded rangeOfComposedCharacterSequenceAtIndex:end];
            end = cluster.location > start ? cluster.location : NSMaxRange(cluster);
            if (end >= decoded.length) break;
            // Translate in one pass. A native break at a composed sequence may
            // fall between surrogate pairs or before a combining character.
            while (start < end) {
                start += (unsigned char)text[byte] >= 0xf0 ? 2 : 1;
                byte++;
                while (byte < len && (text[byte] & 0xc0) == 0x80) byte++;
            }
            if (count < capacity) offsets[count] = byte;
            count++;
        }
        CFRelease(typesetter);
        return count;
    }
}

int zp_present(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (!host.view) return 1;
    @autoreleasepool {
        CGImageRef image = CGBitmapContextCreateImage(host->canvas);
        if (!image) return fail("Cannot create Quartz frame image");
        host.view.image = image;
        CGImageRelease(image);
        [host.view displayIfNeeded];
        return 1;
    }
}

int zp_title(void *handle, const char *title) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (!host.window) return fail("Headless surfaces have no OS window title");
    @autoreleasepool {
        NSString *name = [NSString stringWithUTF8String:title];
        if (!name) return fail("Window title must be valid UTF-8");
        if (![host.window.title isEqualToString:name]) host.window.title = name;
        return 1;
    }
}

int zp_clipboard_set(void *handle, const char *text, int len) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (!host.window) return fail("OS clipboard requires an AppKit window");
    @autoreleasepool {
        NSString *value = decode(text, len);
        if (!value) return 0;
        NSPasteboard *board = NSPasteboard.generalPasteboard;
        [board clearContents];
        if (![board setString:value forType:NSPasteboardTypeString]) {
            return fail("Cannot write text to the macOS clipboard");
        }
        return 1;
    }
}

int zp_clipboard_request(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    if (!host.window) return fail("OS clipboard requires an AppKit window");
    @autoreleasepool {
        NSString *value = [NSPasteboard.generalPasteboard stringForType:NSPasteboardTypeString];
        NSData *text = [value dataUsingEncoding:NSUTF8StringEncoding];
        zp_event reply = {.kind = ZP_CLIPBOARD, .clipboard_reply = 1};
        if (!text || text.length > ZP_CLIP_LIMIT || (text.length && memchr(text.bytes, 0, text.length))) {
            reply.kind = ZP_INPUT_ERROR;
            text = [@"Clipboard must contain UTF-8 text without NUL and at most 16 MiB."
                    dataUsingEncoding:NSUTF8StringEncoding];
        }
        [host queue:reply text:text];
        return 1;
    }
}

int zp_write_png(void *handle, const char *path) {
    ZPHost *host = host_for(handle);
    if (!host) return 0;
    @autoreleasepool {
        NSURL *url = [NSURL fileURLWithFileSystemRepresentation:path isDirectory:NO relativeToURL:nil];
        CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)url,
                                                                     CFSTR("public.png"), 1, NULL);
        if (!file) return fail("Cannot create PNG output");
        CGImageRef image = CGBitmapContextCreateImage(host->canvas);
        if (image) CGImageDestinationAddImage(file, image, NULL);
        BOOL written = image && CGImageDestinationFinalize(file);
        if (image) CGImageRelease(image);
        CFRelease(file);
        return written ? 1 : fail("Cannot write PNG output");
    }
}

uint64_t zp_ink_pixels(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return UINT64_MAX;
    if (host.view) {
        fail("Pixel inspection requires an image surface");
        return UINT64_MAX;
    }
    const uint32_t *pixels = CGBitmapContextGetData(host->canvas);
    size_t stride = CGBitmapContextGetBytesPerRow(host->canvas) / sizeof(*pixels);
    uint64_t count = 0;
    for (int y = 0; y < host->height; y++) {
        for (int x = 0; x < host->width; x++) count += pixels[y * stride + x] != host->background;
    }
    return count;
}

uint64_t zp_pixel_checksum(void *handle) {
    ZPHost *host = host_for(handle);
    if (!host) return UINT64_MAX;
    if (host.view) {
        fail("Pixel inspection requires an image surface");
        return UINT64_MAX;
    }
    const uint8_t *pixels = CGBitmapContextGetData(host->canvas);
    size_t stride = CGBitmapContextGetBytesPerRow(host->canvas);
    uint64_t hash = 1469598103934665603ULL;
    for (int y = 0; y < host->height; y++) {
        for (int x = 0; x < host->width * 4; x++) {
            hash ^= pixels[y * stride + x];
            hash *= 1099511628211ULL;
        }
    }
    return hash;
}
