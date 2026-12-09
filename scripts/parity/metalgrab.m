// SPDX-License-Identifier: GPL-3.0-or-later
// Test-only capture of a process's own Metal window drawable, injected with
// DYLD_INSERT_LIBRARIES. It needs no screen-recording permission. Settings:
//   ZG_OUT=path.png ZG_DELAY=seconds ZG_SIZE=1000x700 ZG_QUIT=1 ZG_APPEARANCE=dark
//   ZG_KEYS="shift+down*2 shift+end" posts key presses two seconds before the capture.
#import <AppKit/AppKit.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <objc/runtime.h>

static id<MTLTexture> last_texture;
static id<CAMetalDrawable> (*original_next)(id, SEL);

static id<CAMetalDrawable> grab_next(CAMetalLayer *layer, SEL sel) {
    if (layer.framebufferOnly) layer.framebufferOnly = NO;
    id<CAMetalDrawable> drawable = original_next(layer, sel);
    if (drawable) last_texture = drawable.texture;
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
    unsigned short code = 0;
    unichar character = 0;
    for (size_t i = 0; i < sizeof named_keys / sizeof named_keys[0]; i++) {
        if ([key isEqualToString:@(named_keys[i].name)]) {
            code = named_keys[i].code;
            character = named_keys[i].character;
            flags |= NSEventModifierFlagFunction | NSEventModifierFlagNumericPad;
        }
    }
    if (!character && key.length == 1) character = [key characterAtIndex:0];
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

// post_keys posts space-separated presses; "key*3" repeats one.
static void post_keys(const char *keys) {
    for (NSString *token in [@(keys) componentsSeparatedByString:@" "]) {
        if (token.length == 0) continue;
        NSArray<NSString *> *repeat = [token componentsSeparatedByString:@"*"];
        int count = repeat.count > 1 ? repeat[1].intValue : 1;
        for (int i = 0; i < count; i++) post_key(repeat[0]);
    }
}

__attribute__((constructor)) static void install(void) {
    const char *out = getenv("ZG_OUT");
    if (!out) return;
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
        fprintf(stderr, "metalgrab: window %p content %.0fx%.0f scale %.1f\n", window,
                window.contentView.bounds.size.width, window.contentView.bounds.size.height,
                window.backingScaleFactor);
    });
    const char *keys = getenv("ZG_KEYS");
    if (keys && *keys) {
        char *copy = strdup(keys);
        // Activation is asynchronous, so activate a second before typing.
        Method key = class_getInstanceMethod([NSWindow class], @selector(isKeyWindow));
        original_is_key = (void *)method_getImplementation(key);
        method_setImplementation(key, (IMP)grab_is_key);
        Method active = class_getInstanceMethod([NSApplication class], @selector(isActive));
        original_is_active = (void *)method_getImplementation(active);
        method_setImplementation(active, (IMP)grab_is_active);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 3) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (@available(macOS 14.0, *)) [NSApp activate]; else [NSApp activateIgnoringOtherApps:YES];
            NSWindow *window = main_window();
            [window makeKeyAndOrderFront:nil];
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
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((delay - 2) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            post_keys(copy);
            NSWindow *window = main_window();
            fprintf(stderr, "metalgrab: posted %s active %d key %d\n", copy, NSApp.isActive, window.isKeyWindow);
        });
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        write_png(last_texture, path);
        if (quit) exit(0);
    });
}
