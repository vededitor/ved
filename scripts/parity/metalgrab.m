// SPDX-License-Identifier: GPL-3.0-or-later
// Test-only capture of a process's own Metal window drawable, injected with
// DYLD_INSERT_LIBRARIES. It needs no screen-recording permission. Settings:
//   ZG_OUT=path.png ZG_DELAY=seconds ZG_SIZE=1000x700 ZG_QUIT=1 ZG_APPEARANCE=dark
//   ZG_KEYS="shift+down*2 shift+end" posts key presses two seconds before the capture;
//   "wait" pauses half a second and "space" types a space.
//   ZG_MOUSE="x,y" moves the pointer to a point in window points, from the top
//   left, two seconds before the capture; ZG_CLICK=1 also clicks there, and
//   ZG_CLICK=right right-clicks; ZG_MOUSE_THEN="x,y" then moves it on. The
//   views are then displayed, since Zed draws only while its display link
//   runs, which macOS pauses for a window in the background.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <objc/runtime.h>

static id<MTLTexture> last_texture;
// The texture of the last drawable the app presented, which it has drawn,
// unlike one it has only acquired.
static id<MTLTexture> presented_texture;
static id<CAMetalDrawable> (*original_next)(id, SEL);
static void (*original_present_drawable)(id, SEL, id);
static void (*original_drawable_present)(id, SEL);

static void grab_present_drawable(id buffer, SEL sel, id<CAMetalDrawable> drawable) {
    if (drawable) presented_texture = drawable.texture;
    original_present_drawable(buffer, sel, drawable);
}

static void grab_drawable_present(id<CAMetalDrawable> drawable, SEL sel) {
    presented_texture = drawable.texture;
    original_drawable_present(drawable, sel);
}

// hook_drawable_present catches drawables presented directly, as GPUI does
// while presenting with a Core Animation transaction.
static void hook_drawable_present(id<CAMetalDrawable> drawable) {
    if (original_drawable_present || !drawable) return;
    Method present = class_getInstanceMethod([(id)drawable class], @selector(present));
    if (!present) return;
    original_drawable_present = (void *)method_getImplementation(present);
    method_setImplementation(present, (IMP)grab_drawable_present);
}

static id<CAMetalDrawable> grab_next(CAMetalLayer *layer, SEL sel) {
    if (layer.framebufferOnly) layer.framebufferOnly = NO;
    id<CAMetalDrawable> drawable = original_next(layer, sel);
    if (drawable) last_texture = drawable.texture;
    hook_drawable_present(drawable);
    return drawable;
}

// CAMetalDisplayLink hands GPUI its drawables through its updates rather
// than nextDrawable, so the grabber records those too.
static id<CAMetalDrawable> (*original_update_drawable)(id, SEL);

static id<CAMetalDrawable> grab_update_drawable(id update, SEL sel) {
    id<CAMetalDrawable> drawable = original_update_drawable(update, sel);
    if (drawable) {
        CAMetalLayer *layer = drawable.layer;
        if (layer.framebufferOnly) layer.framebufferOnly = NO;
        last_texture = drawable.texture;
        hook_drawable_present(drawable);
    }
    return drawable;
}

static NSWindow *main_window(void) {
    for (NSWindow *w in NSApp.windows) if (w.isVisible && w.contentView) return w;
    return nil;
}

static BOOL write_png(id<MTLTexture> texture, const char *path) {
    if (!texture) return NO;
    NSUInteger w = texture.width, h = texture.height, row = w * 4;
    id<MTLDevice> device = texture.device;
    id<MTLBuffer> buffer = [device newBufferWithLength:row * h options:MTLResourceStorageModeShared];
    id<MTLCommandQueue> queue = [device newCommandQueue];
    id<MTLCommandBuffer> commands = [queue commandBuffer];
    id<MTLBlitCommandEncoder> blit = [commands blitCommandEncoder];
    [blit copyFromTexture:texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0)
               sourceSize:MTLSizeMake(w, h, 1) toBuffer:buffer destinationOffset:0
      destinationBytesPerRow:row destinationBytesPerImage:row * h];
    [blit endEncoding];
    [commands commit];
    [commands waitUntilCompleted];
    // Write the drawable's bytes unconverted, tagged sRGB like the editor raster.
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGBitmapInfo info = texture.pixelFormat == MTLPixelFormatRGBA8Unorm
        ? (CGBitmapInfo)kCGImageAlphaNoneSkipLast | kCGBitmapByteOrder32Big
        : (CGBitmapInfo)kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little;
    CGDataProviderRef data = CGDataProviderCreateWithData(NULL, buffer.contents, row * h, NULL);
    CGImageRef image = CGImageCreate(w, h, 8, 32, row, space, info, data, NULL, false, kCGRenderingIntentDefault);
    NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:path]];
    CGImageDestinationRef file = CGImageDestinationCreateWithURL((__bridge CFURLRef)url, CFSTR("public.png"), 1, NULL);
    CGImageDestinationAddImage(file, image, NULL);
    BOOL ok = CGImageDestinationFinalize(file);
    CFRelease(file); CGImageRelease(image); CGDataProviderRelease(data); CGColorSpaceRelease(space);
    fprintf(stderr, "metalgrab: %s %lux%lu format %lu\n", ok ? "wrote" : "failed", (unsigned long)w,
            (unsigned long)h, (unsigned long)texture.pixelFormat);
    return ok;
}

// Other apps' windows can cover the captured one. macOS then reports it as
// occluded and GPUI stops drawing, so the harness reports it as visible.
static NSWindowOcclusionState grab_occlusion_state(NSWindow *window, SEL sel) {
    return NSWindowOcclusionStateVisible;
}

// Launched apps activate themselves, which would take the keyboard from
// whoever is using this Mac, so the grabber ignores their requests.
static void grab_no_activation(id app, SEL sel) {}
static void grab_no_activation_flag(id app, SEL sel, BOOL flag) {}

static BOOL force_key;
static BOOL (*original_is_key)(id, SEL);

// macOS 14 does not let a background app activate itself, so the harness
// reports the window as key while it types.
static BOOL grab_is_key(NSWindow *window, SEL sel) {
    return force_key || original_is_key(window, sel);
}

static BOOL (*original_is_active)(id, SEL);

static BOOL grab_is_active(NSApplication *app, SEL sel) {
    return force_key || original_is_active(app, sel);
}

struct named_key { const char *name; unsigned short code; unichar character; };

static const struct named_key named_keys[] = {
    {"left", 123, NSLeftArrowFunctionKey}, {"right", 124, NSRightArrowFunctionKey},
    {"down", 125, NSDownArrowFunctionKey}, {"up", 126, NSUpArrowFunctionKey},
    {"home", 115, NSHomeFunctionKey}, {"end", 119, NSEndFunctionKey},
    {"pageup", 116, NSPageUpFunctionKey}, {"pagedown", 121, NSPageDownFunctionKey},
};

// ansi_key_code returns the US layout's virtual key code for a character.
static unsigned short ansi_key_code(unichar character) {
    // `\0` rather than `\x00`: a hex escape would swallow the `b` after it.
    static const char *const layout = "asdfhgzxcv\0bqweryt123465=97-80]ou[ip\0lj'k;\\,/nm.";
    if (character >= 'A' && character <= 'Z') character += 32;
    if (character == ' ') return 49;
    if (character == '`') return 50;
    for (unsigned short code = 0; layout[code] || code < 47; code++) {
        if ((unichar)layout[code] == character && layout[code]) return code;
    }
    return 0;
}

// post_key posts one "mod+mod+key" press, for example "shift+end".
static void post_key(NSString *spec) {
    NSEventModifierFlags flags = 0;
    NSArray<NSString *> *parts = [spec componentsSeparatedByString:@"+"];
    for (NSUInteger i = 0; i + 1 < parts.count; i++) {
        NSString *part = parts[i];
        if ([part isEqualToString:@"shift"]) flags |= NSEventModifierFlagShift;
        else if ([part isEqualToString:@"cmd"]) flags |= NSEventModifierFlagCommand;
        else if ([part isEqualToString:@"alt"]) flags |= NSEventModifierFlagOption;
        else if ([part isEqualToString:@"ctrl"]) flags |= NSEventModifierFlagControl;
    }
    NSString *key = parts.lastObject;
    if ([key isEqualToString:@"space"]) key = @" ";
    // Keys without the function-key flags the arrows carry.
    static const struct named_key plain_keys[] = {
        {"enter", 36, '\r'}, {"tab", 48, '\t'}, {"backspace", 51, 0x7f}, {"escape", 53, 0x1b},
    };
    unsigned short code = 0;
    unichar character = 0;
    for (size_t i = 0; i < sizeof named_keys / sizeof named_keys[0]; i++) {
        if ([key isEqualToString:@(named_keys[i].name)]) {
            code = named_keys[i].code;
            character = named_keys[i].character;
            flags |= NSEventModifierFlagFunction | NSEventModifierFlagNumericPad;
        }
    }
    for (size_t i = 0; i < sizeof plain_keys / sizeof plain_keys[0]; i++) {
        if ([key isEqualToString:@(plain_keys[i].name)]) {
            code = plain_keys[i].code;
            character = plain_keys[i].character;
        }
    }
    if (!character && key.length == 1) {
        character = [key characterAtIndex:0];
        // Apps read the key code for shortcuts, so give characters theirs.
        code = ansi_key_code(character);
        if (flags & NSEventModifierFlagShift && character >= 'a' && character <= 'z') character -= 32;
    }
    if (!character) {
        fprintf(stderr, "metalgrab: unknown key %s\n", key.UTF8String);
        return;
    }
    NSWindow *window = main_window();
    NSString *chars = [NSString stringWithCharacters:&character length:1];
    for (NSEventType type = NSEventTypeKeyDown; ; type = NSEventTypeKeyUp) {
        NSEvent *event = [NSEvent keyEventWithType:type location:NSZeroPoint modifierFlags:flags
                                         timestamp:NSProcessInfo.processInfo.systemUptime
                                      windowNumber:window.windowNumber context:nil characters:chars
                       charactersIgnoringModifiers:chars isARepeat:NO keyCode:code];
        // Call the first responder directly: the apps start in the background,
        // where AppKit does not route key events to them.
        NSResponder *responder = window.firstResponder;
        if (type == NSEventTypeKeyDown) [responder keyDown:event]; else [responder keyUp:event];
        if (type == NSEventTypeKeyUp) break;
    }
}

// display_views draws the window now. GPUI's content view draws in
// displayLayer: through the layer's nextDrawable, which the grabber sees;
// its Metal display link hands out drawables the grabber never sees.
// Sokol's view is a subview of the content view.
static void display_views(void) {
    NSView *content = main_window().contentView;
    NSView *hit = [content hitTest:NSMakePoint(10, 10)];
    for (NSView *view in @[content, hit ?: content]) {
        [view.layer setNeedsDisplay];
        [view setNeedsDisplay:YES];
        [view displayIfNeeded];
        if ([view respondsToSelector:@selector(displayLayer:)]) [(id)view displayLayer:view.layer];
        if (view == hit) break;
    }
}

// post_mouse moves the pointer over the window's content by calling its view
// directly, as post_key does for keys.
static void post_mouse(double x, double y, BOOL may_click) {
    NSWindow *window = main_window();
    NSView *view = window.contentView;
    NSPoint point = NSMakePoint(x, view.bounds.size.height - y);
    NSEvent *event = [NSEvent mouseEventWithType:NSEventTypeMouseMoved location:point modifierFlags:0
                                       timestamp:NSProcessInfo.processInfo.systemUptime
                                    windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:0
                                        pressure:0];
    NSView *target = [view hitTest:point] ?: view;
    [target mouseMoved:event];
    const char *click_setting = getenv("ZG_CLICK");
    if (may_click && click_setting && *click_setting) {
        BOOL right = strcmp(click_setting, "right") == 0;
        NSEventType down = right ? NSEventTypeRightMouseDown : NSEventTypeLeftMouseDown;
        NSEventType up = right ? NSEventTypeRightMouseUp : NSEventTypeLeftMouseUp;
        for (NSEventType type = down; ; type = up) {
            NSEvent *click = [NSEvent mouseEventWithType:type location:point modifierFlags:0
                                               timestamp:NSProcessInfo.processInfo.systemUptime
                                            windowNumber:window.windowNumber context:nil eventNumber:0 clickCount:1
                                                pressure:1];
            if (right) {
                // GPUI reads the button from buttonNumber, which a synthesized
                // right click leaves at 0, the left button.
                CGEventRef copy = CGEventCreateCopy(click.CGEvent);
                CGEventSetIntegerValueField(copy, kCGMouseEventButtonNumber, kCGMouseButtonRight);
                NSEvent *numbered = [NSEvent eventWithCGEvent:copy];
                CFRelease(copy);
                fprintf(stderr, "metalgrab: right button %ld at %.1f,%.1f\n", (long)numbered.buttonNumber,
                        numbered.locationInWindow.x, numbered.locationInWindow.y);
                if (numbered.window == window || numbered.windowNumber == window.windowNumber) click = numbered;
                if (type == down) [target rightMouseDown:click]; else [target rightMouseUp:click];
            } else {
                if (type == down) [target mouseDown:click]; else [target mouseUp:click];
            }
            if (type == up) break;
        }
    }
}

// post_tokens posts presses from index on; "key*3" repeats one, and "wait"
// posts the rest half a second later, after a modal has had time to open.
static void post_tokens(NSArray<NSString *> *tokens, NSUInteger index) {
    for (NSUInteger at = index; at < tokens.count; at++) {
        NSString *token = tokens[at];
        if (token.length == 0) continue;
        if ([token isEqualToString:@"wait"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                post_tokens(tokens, at + 1);
            });
            return;
        }
        NSArray<NSString *> *repeat = [token componentsSeparatedByString:@"*"];
        int count = repeat.count > 1 ? repeat[1].intValue : 1;
        for (int i = 0; i < count; i++) post_key(repeat[0]);
    }
}

// post_keys posts space-separated presses.
static void post_keys(const char *keys) {
    post_tokens([@(keys) componentsSeparatedByString:@" "], 0);
}

// Each app gets a private find pasteboard, which Zed reads to seed its search
// query, so captures neither depend on nor change the system's.
static NSPasteboard *private_find_pasteboard;
static IMP original_pasteboard_named;
static NSPasteboard *grab_pasteboard_named(id self, SEL _cmd, NSPasteboardName name) {
    if ([name isEqualToString:NSPasteboardNameFind]) {
        if (!private_find_pasteboard) private_find_pasteboard = [NSPasteboard pasteboardWithUniqueName];
        return private_find_pasteboard;
    }
    return ((NSPasteboard *(*)(id, SEL, NSPasteboardName))original_pasteboard_named)(self, _cmd, name);
}

__attribute__((constructor)) static void install(void) {
    const char *out = getenv("ZG_OUT");
    if (!out) return;
    Method activate_flag = class_getInstanceMethod([NSApplication class], @selector(activateIgnoringOtherApps:));
    if (activate_flag) method_setImplementation(activate_flag, (IMP)grab_no_activation_flag);
    Method activate = class_getInstanceMethod([NSApplication class], NSSelectorFromString(@"activate"));
    if (activate) method_setImplementation(activate, (IMP)grab_no_activation);
    Method named = class_getClassMethod([NSPasteboard class], @selector(pasteboardWithName:));
    original_pasteboard_named = method_getImplementation(named);
    method_setImplementation(named, (IMP)grab_pasteboard_named);
    Method occlusion = class_getInstanceMethod([NSWindow class], @selector(occlusionState));
    method_setImplementation(occlusion, (IMP)grab_occlusion_state);
    Class update_class = NSClassFromString(@"CAMetalDisplayLinkUpdate");
    Method update_drawable = update_class ? class_getInstanceMethod(update_class, @selector(drawable)) : NULL;
    if (update_drawable) {
        original_update_drawable = (void *)method_getImplementation(update_drawable);
        method_setImplementation(update_drawable, (IMP)grab_update_drawable);
    }
    // Command buffers are instances of a private class, found from one.
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    id<MTLCommandBuffer> sample = [[device newCommandQueue] commandBuffer];
    Method present_drawable = sample ? class_getInstanceMethod([(id)sample class], @selector(presentDrawable:)) : NULL;
    if (present_drawable) {
        original_present_drawable = (void *)method_getImplementation(present_drawable);
        method_setImplementation(present_drawable, (IMP)grab_present_drawable);
    }
    Method m = class_getInstanceMethod([CAMetalLayer class], @selector(nextDrawable));
    original_next = (void *)method_getImplementation(m);
    method_setImplementation(m, (IMP)grab_next);
    double delay = getenv("ZG_DELAY") ? atof(getenv("ZG_DELAY")) : 4;
    const char *size = getenv("ZG_SIZE");
    char *path = strdup(out);
    BOOL quit = getenv("ZG_QUIT") != NULL;
    const char *appearance = getenv("ZG_APPEARANCE");
    if (appearance && strcmp(appearance, "dark") == 0) {
        // zed.v follows the application's appearance. Zed's theme is set in
        // its settings, because it reads the appearance before this runs.
        dispatch_async(dispatch_get_main_queue(), ^{
            NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        });
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSWindow *window = main_window();
        int w = 0, h = 0;
        if (window && size && sscanf(size, "%dx%d", &w, &h) == 2) {
            [window setContentSize:NSMakeSize(w, h)];
            [window center];
        }
        if (window) {
            [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidChangeOcclusionStateNotification
                                                              object:window];
        }
        fprintf(stderr, "metalgrab: window %p content %.0fx%.0f scale %.1f\n", window,
                window.contentView.bounds.size.width, window.contentView.bounds.size.height,
                window.backingScaleFactor);
    });
    // A slow start can let the app apply its own window size after the
    // resize, so resize once more if the size changed, before any input.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 3.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        NSWindow *window = main_window();
        int w = 0, h = 0;
        if (!window || !size || sscanf(size, "%dx%d", &w, &h) != 2) return;
        NSSize content = window.contentView.bounds.size;
        if ((int)content.width == w && (int)content.height == h) return;
        [window setContentSize:NSMakeSize(w, h)];
        [window center];
        fprintf(stderr, "metalgrab: resized again from %.0fx%.0f\n", content.width, content.height);
    });
    const char *keys = getenv("ZG_KEYS");
    const char *pointer = getenv("ZG_MOUSE");
    if ((keys && *keys) || (pointer && *pointer)) {
        char *copy = strdup(keys ? keys : "");
        // Activation is asynchronous, so activate a second before typing.
        Method key = class_getInstanceMethod([NSWindow class], @selector(isKeyWindow));
        original_is_key = (void *)method_getImplementation(key);
        method_setImplementation(key, (IMP)grab_is_key);
        Method active = class_getInstanceMethod([NSApplication class], @selector(isActive));
        original_is_active = (void *)method_getImplementation(active);
        method_setImplementation(active, (IMP)grab_is_active);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 3) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            // The app is never activated, which would send whatever someone
            // types on this Mac into it; it is told it is active instead.
            NSWindow *window = main_window();
            if (!window.isKeyWindow) {
                // Tell the app and its window delegate what activation would.
                force_key = YES;
                [window becomeKeyWindow];
                [NSNotificationCenter.defaultCenter postNotificationName:NSApplicationDidBecomeActiveNotification object:NSApp];
                NSNotification *note = [NSNotification notificationWithName:NSWindowDidBecomeKeyNotification object:window];
                if ([window.delegate respondsToSelector:@selector(windowDidBecomeKey:)]) {
                    [window.delegate windowDidBecomeKey:note];
                }
            }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 2.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            post_keys(copy);
            NSWindow *window = main_window();
            fprintf(stderr, "metalgrab: posted %s active %d key %d\n", copy, NSApp.isActive, window.isKeyWindow);
        });
    }
    const char *mouse = getenv("ZG_MOUSE");
    double mouse_x = 0, mouse_y = 0;
    BOOL moves = mouse && sscanf(mouse, "%lf,%lf", &mouse_x, &mouse_y) == 2;
    if (moves) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 2) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            post_mouse(mouse_x, mouse_y, YES);
            fprintf(stderr, "metalgrab: moved the pointer to %.0f,%.0f\n", mouse_x, mouse_y);
        });
        // ZG_MOUSE_THEN moves the pointer on after the click, for example off
        // a tab whose tooltip would cover the menu it opened.
        double then_x = 0, then_y = 0;
        const char *then = getenv("ZG_MOUSE_THEN");
        if (then && sscanf(then, "%lf,%lf", &then_x, &then_y) == 2) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 1.9) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                post_mouse(then_x, then_y, NO);
            });
        }
    }
    // Display the views even without input: a busy machine can leave the
    // app's display link idle after the resize, so it would keep drawing at
    // its first size.
    {
        for (int i = 1; i <= 4; i++) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 2 + i * 0.3) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                display_views();
            });
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        write_png(presented_texture ?: last_texture, path);
        if (quit) exit(0);
    });
}
