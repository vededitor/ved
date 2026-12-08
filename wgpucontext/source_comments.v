// SPDX-License-Identifier: Apache-2.0
module wgpucontext

// Source line 24
/// Errors reported by wgpu's device-wide callbacks.

// Source line 25
///

// Source line 26
/// A device has exactly one lost callback and one uncaptured-error callback, so this

// Source line 27
/// state is installed once per device and shared by every renderer using it. Renderers

// Source line 28
/// keep their own handle so they can keep observing a loss after the context that

// Source line 29
/// produced it has been dropped for recovery.

// Source line 55
/// Returns true if the GPU device was lost (e.g., due to driver crash, suspend/resume).

// Source line 66
/// Returns the latest error once per observer, without consuming shared state.

// Source line 67
/// Start each observer at zero, including after switching devices, so errors

// Source line 68
/// raised during construction are observed. Multiple errors between observations

// Source line 69
/// coalesce into the latest error; this is not an error queue.

// Source line 79
/// The generation an observer should start from to see only errors raised after

// Source line 80
/// this call, for a renderer joining a device other renderers already used.

// Source line 108
/// wgpu-core refuses to create a surface when neither the instance nor the surface

// Source line 109
/// target carries a display handle, and `SurfaceTarget::Canvas` always passes `None`.

// Source line 110
/// The WebGL2 backend never reads the handle (WebGPU bypasses wgpu-core entirely), so

// Source line 111
/// a unit web display handle on the instance satisfies the check.

// Source line 162
// Select an adapter by actually testing surface configuration with the real device.

// Source line 163
// This is the only reliable way to determine compatibility on hybrid GPU systems.

// Source line 189
// Creating a device takes tens of milliseconds, and benchmarks create a headless

// Source line 190
// renderer for every window they open, so the process shares one device until it

// Source line 191
// is lost. A static rather than a thread-local: the cached device is never dropped,

// Source line 192
// because wgpu's queue reads its own thread-locals on drop and would panic if

// Source line 193
// dropped while a thread's thread-locals are being destroyed.

// Source line 276
/// Both candidates are 8-bit RGBA-ordered or BGRA-ordered formats: headless readback

// Source line 277
/// copies rows as 4 bytes per pixel and only swizzles, so no other formats may be added

// Source line 278
/// here without updating it.

// Source line 344
// wgpu passes usage bits straight to the browser without knowing

// Source line 345
// whether it recognizes this one.

// Source line 511
/// Select an adapter and create a device, testing that the surface can actually be configured.

// Source line 512
/// This is the only reliable way to determine compatibility on hybrid GPU systems, where

// Source line 513
/// adapters may report surface compatibility via get_capabilities() but fail when actually

// Source line 514
/// configuring (e.g., NVIDIA reporting Vulkan Wayland support but failing because the

// Source line 515
/// Wayland compositor runs on the Intel GPU).

// Source line 543
// Log all available adapters (in sorted order)

// Source line 557
// Test each adapter by creating a device and configuring the surface

// Source line 601
/// Sort adapters into a single priority order. Tiers (from highest to lowest):

// Source line 602
///

// Source line 603
/// 1. ZED_DEVICE_ID match — explicit user override

// Source line 604
/// 2. Compositor GPU match — the GPU the display server is rendering on

// Source line 605
/// 3. Device type (Discrete > Integrated > Other > Virtual > Cpu).

// Source line 606
///    "Other" ranks above "Virtual" because OpenGL seems to count as "Other".

// Source line 607
/// 4. Backend — prefer Vulkan/Metal/Dx12 over GL/etc.

// Source line 616
// Backends like OpenGL report device=0 for all adapters, so

// Source line 617
// device-based matching is only meaningful when non-zero.

// Source line 654
/// Try to use an adapter with a surface by creating a device and testing configuration.

// Source line 655
/// Returns the device and queue if successful, allowing them to be reused.

// Source line 672
// Test with the configuration the renderer will use, so that it doesn't need to

// Source line 673
// configure the surface a second time.

// Source line 757
/// Returns true if the GPU device was lost (e.g., due to driver crash, suspend/resume).

// Source line 758
/// When this returns true, the context should be recreated.

// Source line 763
/// The device-wide error state, shared with renderers on this device.
