// SPDX-License-Identifier: GPL-3.0-or-later
// Test-only capture of a process's own Metal window drawable, injected with
// DYLD_INSERT_LIBRARIES. It needs no screen-recording permission. Settings:
//   ZG_OUT=path.png ZG_DELAY=seconds ZG_SIZE=1000x700 ZG_QUIT=1 ZG_APPEARANCE=dark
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        write_png(last_texture, path);
        if (quit) exit(0);
    });
}
