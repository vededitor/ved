// SPDX-License-Identifier: Apache-2.0
module directxrenderer

// Exact Rust comment tokens in the production scope, keyed by source line.

// Rust line 51
/// Whether we want to skip drwaing due to device lost events.

// Rust line 52
///

// Rust line 53
/// In that case we want to discard the first frame that we draw as we got reset in the middle of a frame

// Rust line 54
/// meaning we lost all the allocated gpu textures and scene resources.

// Rust line 58
/// Direct3D objects

// Rust line 71
// Direct3D rendering objects

// Rust line 78
// Cached viewport

// Rust line 356
// skip drawing this frame, we just recovered from a device lost event

// Rust line 357
// and so likely do not have the textures anymore that are required for drawing

// Rust line 364
/// Clear the render target for `background_appearance` and encode every

// Rust line 365
/// primitive batch of `scene` into it, without presenting. Shared by

// Rust line 366
/// [`draw`](Self::draw) (which then presents) and

// Rust line 367
/// [`render_to_image`](Self::render_to_image) (which reads the target back

// Rust line 368
/// instead), so the two cannot drift.

// Rust line 407
// Quad shaders assign each quad its own depth.

// Rust line 408
// In every other batch type, the depth is fixed to the position of the quad cursor.

// Rust line 441
// Native views are only composited on macOS.

// Rust line 463
/// Render `scene` to an offscreen CPU image **without presenting** so

// Rust line 464
/// the window need never be shown or visible (the macOS headless path

// Rust line 465
/// goes through MetalRenderer; this is the Windows analogue). Draws into

// Rust line 466
/// the existing render target, copies it into a `D3D11_USAGE_STAGING`

// Rust line 467
/// texture, maps it, and converts BGRA to RGBA.

// Rust line 474
// A pending device-lost recovery (`skip_draws`) leaves the atlas holding

// Rust line 475
// tile references from the previous device; drawing before the forced

// Rust line 476
// re-render rebuilds them panics in `DirectXAtlasTextures::texture`.

// Rust line 492
// A CPU-readable copy of the render target.

// Rust line 519
// SAFETY: `Map` succeeded, so `pData` points at `RowPitch * height`

// Rust line 520
// readable bytes for as long as the mapping is held, and `RowPitch >=

// Rust line 521
// row_bytes` (it only ever adds trailing padding). `pixels` is sized

// Rust line 522
// `row_bytes * height`, so every copy stays in bounds on both sides,

// Rust line 523
// and the regions cannot overlap (`pixels` is a fresh allocation).

// Rust line 533
// The render target is BGRA; image::RgbaImage expects RGBA.

// Rust line 544
// Equal endpoints collapse every shader depth to the same value.

// Rust line 580
// Clear the render target before resizing

// Rust line 587
// Resizing the swap chain requires a call to the underlying DXGI adapter, which can return the device removed error.

// Rust line 588
// The app might have moved to a monitor that's attached to a different graphics device.

// Rust line 589
// When a graphics device is removed or reset, the desktop resolution often changes, resulting in a window size change.

// Rust line 590
// But here we just return the error, because we are handling device lost scenarios elsewhere.

// Rust line 1275
/// Draws opaque rectangles ahead of everything else, writing depth so that

// Rust line 1276
/// later passes skip the pixels they cover.

// Rust line 1302
/// Draws every quad, last first. The vertex shader drops all but opaque

// Rust line 1303
/// rectangles.

// Rust line 1315
// Drawing front to back lets the depth test skip pixels that a later

// Rust line 1316
// quad already covers.

// Rust line 1363
// Composition SwapChains only support the DXGI_SCALING_STRETCH Scaling.

// Rust line 1509
// https://learn.microsoft.com/en-us/windows/win32/api/d3d11/ns-d3d11-d3d11_blend_desc

// Rust line 1582
// It does not make sense to draw transparent subpixel-rendered text, since it cannot be meaningfully alpha-blended onto anything else.

// Rust line 1855
// really dirty trick because winapi bindings are unhappy otherwise
