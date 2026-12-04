module metalrenderer

// Original logic and safety comments from the pinned Rust production source.

// Rust source line 41:
// /// Metal requires the offset a buffer is bound at to be 256-byte aligned.

// Rust source line 75:
// // SAFETY: Each buffer has one CPU writer and returns to the mutex-protected pool only after GPU completion.

// Rust source line 94:
// // Buffers are write only which can benefit from the combined cache

// Rust source line 95:
// // https://developer.apple.com/documentation/metal/mtlresourceoptions/cpucachemodewritecombined

// Rust source line 122:
// /// For headless rendering, tracks whether output should be opaque

// Rust source line 124:
// /// Whether the last scene drawn to the layer let native views show through it.

// Rust source line 142:
// /// Offscreen render target reused across `render_scene` calls when

// Rust source line 143:
// /// rendering headlessly without reading pixels back.

// Rust source line 149:
// /// Creates a new MetalRenderer with a CAMetalLayer for window-based rendering.

// Rust source line 161:
// /// Creates a renderer for a CAMetalLayer owned by a platform view, such as

// Rust source line 162:
// /// the backing layer UIKit creates for a view whose `layerClass` is

// Rust source line 163:
// /// `CAMetalLayer`. The renderer retains the layer.

// Rust source line 184:
// // SAFETY: The constant is extern, from Core Graphics

// Rust source line 192:
// // Support direct-to-display rendering if the window is not transparent

// Rust source line 193:
// // https://developer.apple.com/documentation/metal/managing-your-game-window-for-metal-in-macos

// Rust source line 196:
// // Allow texture reading for visual tests and UI automation screenshots

// Rust source line 197:
// // (captures without ScreenCaptureKit). Only debug builds pay the

// Rust source line 198:
// // presentation cost, even when `test-support` is compiled in.

// Rust source line 202:
// // UIKit sizes a view's backing layer itself; only AppKit-hosted

// Rust source line 203:
// // layers need to track their superlayer's bounds.

// Rust source line 211:
// /// Creates a new headless MetalRenderer for offscreen rendering without a window.

// Rust source line 212:
// ///

// Rust source line 213:
// /// This renderer can render scenes to images without requiring a CAMetalLayer,

// Rust source line 214:
// /// window, or AppKit. Use `render_scene_to_image()` to render scenes.

// Rust source line 223:
// // Prefer low‐power integrated GPUs on Intel Mac. On Apple

// Rust source line 224:
// // Silicon, there is only ever one GPU, so this is equivalent to

// Rust source line 225:
// // `metal::Device::system_default()`.

// Rust source line 232:
// // For some reason `all()` can return an empty list, see https://github.com/zed-industries/zed/issues/37689

// Rust source line 233:
// // In that case, we fall back to the system default device.

// Rust source line 270:
// // Shared memory can be used only if CPU and GPU share the same memory space.

// Rust source line 271:
// // https://developer.apple.com/documentation/metal/setting-resource-storage-modes

// Rust source line 272:
// // iOS does not support managed resources. Its simulator may report a

// Rust source line 273:
// // non-unified host GPU even though resources must still use shared storage.

// Rust source line 275:
// // Only Apple GPUs can create shared-storage textures on macOS.

// Rust source line 276:
// // https://developer.apple.com/documentation/metal/mtlgpufamily

// Rust source line 351:
// // Blending is off so that the transparent output replaces what was drawn beneath it.

// Rust source line 373:
// // SAFETY: The output pointer is writable and both optional attribute dictionaries are absent.

// Rust source line 382:
// // SAFETY: The successful create call transfers ownership of this non-null cache.

// Rust source line 454:
// // nothing to do

// Rust source line 467:
// // Native views sit beneath the layer, so it can only be opaque, and

// Rust source line 468:
// // eligible for direct-to-display presentation, while none are showing.

// Rust source line 481:
// // The drawable was sized when the layer handed it out, which can be

// Rust source line 482:
// // before a resize the layer has since taken.

// Rust source line 548:
// // SAFETY: Metal copies the live block and invokes it once after this frame completes.

// Rust source line 549:
// // Its captures own the frame resources and use the pool mutex when returning the buffer.

// Rust source line 557:
// /// Renders the scene to a texture and returns the pixel data as an RGBA image.

// Rust source line 558:
// /// This does not present the frame to screen - useful for visual testing

// Rust source line 559:
// /// where we want to capture what would be rendered without displaying it.

// Rust source line 560:
// ///

// Rust source line 561:
// /// Note: This requires a layer-backed renderer. For headless rendering,

// Rust source line 562:
// /// use `render_scene_to_image()` instead.

// Rust source line 574:
// // Taking a drawable would cost the window one of its few drawables,

// Rust source line 575:
// // so render into a texture we own.

// Rust source line 579:
// /// Renders a scene to an image without requiring a window or CAMetalLayer.

// Rust source line 580:
// ///

// Rust source line 581:
// /// This is the primary method for headless rendering. It creates an offscreen

// Rust source line 582:
// /// texture, renders the scene to it, and returns the pixel data as an RGBA image.

// Rust source line 593:
// // Headless callers do not have a Cocoa event-loop pool to release

// Rust source line 594:
// // autoreleased command buffers and render-pass descriptors.

// Rust source line 598:
// /// Renders a scene into a new offscreen texture of `size` and reads it

// Rust source line 599:
// /// back, without presenting anything.

// Rust source line 607:
// // SAFETY: The dimensions are positive and this descriptor creates a 2D texture.

// Rust source line 614:
// // Like the atlas, only Apple GPUs can create shared textures on macOS;

// Rust source line 615:
// // Intel Macs cannot, even with unified memory. iOS has no managed storage.

// Rust source line 629:
// // Managed textures require an explicit blit synchronize before the CPU

// Rust source line 630:
// // can read back the rendered data. Without this, get_bytes returns

// Rust source line 631:
// // stale zeros.

// Rust source line 646:
// /// Renders a scene to a reused offscreen texture without reading pixels

// Rust source line 647:
// /// back or blocking on GPU completion.

// Rust source line 648:
// ///

// Rust source line 649:
// /// This mirrors the CPU cost of presenting a frame to a window (scene

// Rust source line 650:
// /// encoding, instance buffer writes, command submission) and is used by

// Rust source line 651:
// /// headless benchmark rendering, where the produced pixels are never

// Rust source line 652:
// /// inspected.

// Rust source line 687:
// // Commit without waiting, mirroring presentation to a real window where

// Rust source line 688:
// // the CPU doesn't block on the GPU.

// Rust source line 722:
// // SAFETY: Metal copies both values, which match every vertex shader's

// Rust source line 723:
// // `GlobalInputIndex_ViewportSize` and `GlobalInputIndex_DepthScale` arguments.

// Rust source line 743:
// // Quad shaders assign each quad its own depth.

// Rust source line 744:
// // In every other batch type, the depth is fixed to the position of the quad cursor.

// Rust source line 832:
// // SAFETY: The size is the size of an existing render target, which the device supports.

// Rust source line 839:
// // The depth buffer never leaves its render pass, so Apple GPUs can keep

// Rust source line 840:
// // it in tile memory without allocating any backing store.

// Rust source line 867:
// // SAFETY: The scene's quads and the copied count match the shader layouts and slots.

// Rust source line 868:
// // Metal retains the buffer, and writer.finish publishes its writes.

// Rust source line 901:
// // SAFETY: The SurfaceBounds instances match the shader layout and slot.

// Rust source line 902:
// // Metal retains the buffer, and writer.finish publishes its writes.

// Rust source line 930:
// // SAFETY: The scene's tile range and its curves and paints match the uploaded shader layouts and slots.

// Rust source line 931:
// // Metal retains the buffers, and writer.finish publishes their writes.

// Rust source line 979:
// // SAFETY: The scene's shadow range matches the uploaded shader layouts and slots.

// Rust source line 980:
// // Metal retains the buffers, and writer.finish publishes their writes.

// Rust source line 1013:
// // SAFETY: The scene's quad range matches the uploaded shader layouts and slots.

// Rust source line 1014:
// // Metal retains the buffers, and writer.finish publishes their writes.

// Rust source line 1047:
// // SAFETY: The scene's underline range matches the uploaded shader layouts and slots.

// Rust source line 1048:
// // Metal retains the buffers, and writer.finish publishes their writes.

// Rust source line 1089:
// // SAFETY: The scene's sprite range and copied sizes match the shader layouts and slots.

// Rust source line 1090:
// // Metal retains the buffers and texture, and writer.finish publishes the instance writes.

// Rust source line 1140:
// // SAFETY: The scene's sprite range and copied sizes match the shader layouts and slots.

// Rust source line 1141:
// // Metal retains the buffers and texture, and writer.finish publishes the instance writes.

// Rust source line 1185:
// // SAFETY: The SurfaceBounds instances match the shader layout and slot.

// Rust source line 1186:
// // Metal retains the buffers, and writer.finish publishes CPU writes before submission.

// Rust source line 1212:
// // SAFETY: The buffer has two planes matching these formats and dimensions, and the output pointer is writable.

// Rust source line 1232:
// // SAFETY: The successful create call transfers ownership of this non-null texture.

// Rust source line 1242:
// // SAFETY: The size is copied from a live value, and both planes match their shader texture slots.

// Rust source line 1243:
// // The frame completion handler retains the CoreVideo wrappers until GPU reads finish.

// Rust source line 1261:
// // SAFETY: This draws one instance within the uploaded scene's surface range.

// Rust source line 1284:
// // SAFETY: Index zero is within the render pass's color attachment array.

// Rust source line 1299:
// // The depth buffer is only needed within this pass.

// Rust source line 1340:
// // Convert BGRA to RGBA (swap B and R channels)

// Rust source line 1368:
// // SAFETY: Index zero is within the pipeline's color attachment array.

// Rust source line 1484:
// // SAFETY: The aligned reservation lies within this frame's exclusively owned buffer and does not overlap prior writes.

// Rust source line 1500:
// // SAFETY: The disjoint source and destination hold the same number of T values, and the destination stays MaybeUninit.

// Rust source line 1575:
// // Metal retains encoded resources until the command buffer completes.

// Rust source line 1576:
// // Only the final, largest buffer is worth keeping in the pool.

// Rust source line 1582:
// /// Vertex buffer slots bound once per render pass and shared by every

// Rust source line 1583:
// /// pipeline. Each primitive's own slots start after these.
