// SPDX-License-Identifier: Apache-2.0
// Original production comments, retained verbatim for audit.
module wgpurenderer

// wgpu_renderer.rs:L23:C001
// /// Shader variant for backends with storage buffer support.

// wgpu_renderer.rs:L29:C002
// /// Shader variant for adapters without storage buffers (WebGL2 and some OpenGL ES drivers).

// wgpu_renderer.rs:L35:C003
// /// Subpixel text rendering requires dual-source blending, so it gets its own variants.

// wgpu_renderer.rs:L116:C004
// /// Preferred presentation mode. When `Some`, the renderer will use this

// wgpu_renderer.rs:L117:C005
// /// mode if supported by the surface, falling back to `Fifo`.

// wgpu_renderer.rs:L118:C006
// /// When `None`, defaults to `Fifo` (VSync).

// wgpu_renderer.rs:L119:C007
// ///

// wgpu_renderer.rs:L120:C008
// /// Mobile platforms may prefer `Mailbox` (triple-buffering) to avoid

// wgpu_renderer.rs:L121:C009
// /// blocking in `get_current_texture()` during lifecycle transitions.

// wgpu_renderer.rs:L139:C010
// /// One frame allocation of instance data, ready to bind.

// wgpu_renderer.rs:L142:C011
// /// Index of the allocation's first instance within the bound data. Always

// wgpu_renderer.rs:L143:C012
// /// zero on the storage-buffer path, where the binding offset already

// wgpu_renderer.rs:L144:C013
// /// positions the array; on the texture path the shader indexes the

// wgpu_renderer.rs:L145:C014
// /// shared instance texture absolutely, so draws must offset their

// wgpu_renderer.rs:L146:C015
// /// instance (or vertex) ranges by this value.

// wgpu_renderer.rs:L156:C016
// /// Where one array of instance data was written this frame.

// wgpu_renderer.rs:L181:C017
// /// Shared GPU context reference, used to coordinate device recovery across multiple windows.

// wgpu_renderer.rs:L186:C018
// // Used when storage buffers are unavailable. A uint texture keeps the records available to

// wgpu_renderer.rs:L187:C019
// // both shader stages while preserving integer and floating-point bit patterns exactly.

// wgpu_renderer.rs:L196:C020
// /// GPU resources that must be dropped together during device recovery.

// wgpu_renderer.rs:L228:C021
// /// Read by the headless renderer to create its render target.

// wgpu_renderer.rs:L237:C022
// /// GPU resources of a windowed renderer. A surface is only ever configured against the

// wgpu_renderer.rs:L238:C023
// /// device that owns `core`, so it cannot outlive it: there is no surface-only state.

// wgpu_renderer.rs:L240:C024
// /// Frames can be drawn.

// wgpu_renderer.rs:L245:C025
// /// The native surface is gone (Android `TerminateWindow`, browser context loss) but

// wgpu_renderer.rs:L246:C026
// /// the device, pipelines, and atlas remain so `replace_surface` can resume without

// wgpu_renderer.rs:L247:C027
// /// re-uploading cached textures.

// wgpu_renderer.rs:L249:C028
// /// Released by `destroy`, or dropped for a device recovery that has not succeeded yet.

// wgpu_renderer.rs:L254:C029
// /// Shared GPU context for device recovery coordination (unused on WASM).

// wgpu_renderer.rs:L257:C030
// /// Compositor GPU hint for adapter selection (unused on WASM).

// wgpu_renderer.rs:L289:C031
// /// Creates a new WgpuRenderer from raw window handles.

// wgpu_renderer.rs:L290:C032
// ///

// wgpu_renderer.rs:L291:C033
// /// The `gpu_context` is a shared reference that coordinates GPU context across

// wgpu_renderer.rs:L292:C034
// /// multiple windows. The first window to create a renderer will initialize the

// wgpu_renderer.rs:L293:C035
// /// context; subsequent windows will share it.

// wgpu_renderer.rs:L294:C036
// ///

// wgpu_renderer.rs:L295:C037
// /// # Safety

// wgpu_renderer.rs:L296:C038
// /// The caller must ensure that the window handle remains valid for the lifetime

// wgpu_renderer.rs:L297:C039
// /// of the returned renderer.

// wgpu_renderer.rs:L313:C040
// // Fall back to the display handle already provided via InstanceDescriptor::display.

// wgpu_renderer.rs:L318:C041
// // Use the existing context's instance if available, otherwise create a new one.

// wgpu_renderer.rs:L319:C042
// // The surface must be created with the same instance that will be used for

// wgpu_renderer.rs:L320:C043
// // adapter selection, otherwise wgpu will panic.

// wgpu_renderer.rs:L327:C044
// // Safety: The caller guarantees that the window handle is valid for the

// wgpu_renderer.rs:L328:C045
// // lifetime of this renderer. In practice, the RawWindow struct is created

// wgpu_renderer.rs:L329:C046
// // from the native window handles and the surface is dropped before the window.

// wgpu_renderer.rs:L388:C047
// /// Returns the surface configuration for `config`, along with the transparent and

// wgpu_renderer.rs:L389:C048
// /// opaque alpha modes that the surface supports.

// wgpu_renderer.rs:L499:C049
// // Adapter selection configures the surface with this same configuration when it

// wgpu_renderer.rs:L500:C050
// // creates the context, so only configure it here when that did not happen.

// wgpu_renderer.rs:L589:C051
// // Path tiles read their curves and paints too. The texture transport

// wgpu_renderer.rs:L590:C052
// // reads all three from the one instance texture.

// wgpu_renderer.rs:L734:C053
// // Diagnostic guard: verify the device actually has

// wgpu_renderer.rs:L735:C054
// // DUAL_SOURCE_BLENDING. We have a crash report (ZED-5G1) where a

// wgpu_renderer.rs:L736:C055
// // feature mismatch caused a wgpu-hal abort, but we haven't

// wgpu_renderer.rs:L737:C056
// // identified the code path that produces the mismatch. This

// wgpu_renderer.rs:L738:C057
// // guard prevents the crash and logs more evidence.

// wgpu_renderer.rs:L739:C058
// // Remove this check once:

// wgpu_renderer.rs:L740:C059
// // a) We find and fix the root cause, or

// wgpu_renderer.rs:L741:C060
// // b) There are no reports of this warning appearing for some time.

// wgpu_renderer.rs:L1001:C061
// /// Records the new drawable size and reconfigures the surface when one is present.

// wgpu_renderer.rs:L1002:C062
// /// The size is kept even without GPU resources so that recovery restores it.

// wgpu_renderer.rs:L1073:C063
// /// Returns `None` once GPU resources have been released by `destroy` or a pending

// wgpu_renderer.rs:L1074:C064
// /// device recovery.

// wgpu_renderer.rs:L1101:C065
// // Bail out early if the surface has been unconfigured (e.g. during

// wgpu_renderer.rs:L1102:C066
// // Android background/rotation transitions).  Attempting to acquire

// wgpu_renderer.rs:L1103:C067
// // a texture from an unconfigured surface can block indefinitely on

// wgpu_renderer.rs:L1104:C068
// // some drivers (Adreno).

// wgpu_renderer.rs:L1119:C069
// // TBD. Does retrying more actually help?

// wgpu_renderer.rs:L1135:C070
// // Textures must be destroyed before the surface can be reconfigured.

// wgpu_renderer.rs:L1153:C071
// // The acquired texture is the authority on frame dimensions; the surface

// wgpu_renderer.rs:L1154:C072
// // configuration is only a request.

// wgpu_renderer.rs:L1364:C073
// // Queue writes are staged before encoding; flush them even if the frame fails.

// wgpu_renderer.rs:L1413:C074
// // Quads are written first, so their instance indices are their

// wgpu_renderer.rs:L1414:C075
// // indices in `scene.quads` on both transports, which the quad depths

// wgpu_renderer.rs:L1415:C076
// // rely on.

// wgpu_renderer.rs:L1461:C077
// // Quad shaders assign each quad its own depth.

// wgpu_renderer.rs:L1462:C078
// // In every other batch type, the depth is fixed to the position of the quad cursor.

// wgpu_renderer.rs:L1545:C079
// // Surfaces are macOS-only for video playback and are not

// wgpu_renderer.rs:L1546:C080
// // implemented by the WGPU renderer.

// wgpu_renderer.rs:L1548:C081
// // Native views are only composited by the Metal renderer.

// wgpu_renderer.rs:L1736:C082
// // The atlas has released this texture; the batch belongs to a stale

// wgpu_renderer.rs:L1737:C083
// // paint that will be replaced once its view re-renders.

// wgpu_renderer.rs:L1761:C084
// /// The alignment of an allocation of `byte_len` bytes of `stride`-sized

// wgpu_renderer.rs:L1762:C085
// /// records, and the bytes it takes up from that aligned offset.

// wgpu_renderer.rs:L1764:C086
// // wgpu rejects zero-sized bindings, so empty primitive arrays still

// wgpu_renderer.rs:L1765:C087
// // reserve the 16-byte minimum.

// wgpu_renderer.rs:L1768:C088
// // The texture transport has no binding offset: the shader indexes

// wgpu_renderer.rs:L1769:C089
// // the instance texture absolutely, so each allocation must start on

// wgpu_renderer.rs:L1770:C090
// // a whole instance (a stride multiple) and a whole texel, and must

// wgpu_renderer.rs:L1771:C091
// // end on a texel boundary so the zero padding of its final partial

// wgpu_renderer.rs:L1772:C092
// // texel cannot overlap the next allocation.

// wgpu_renderer.rs:L1782:C093
// /// The most space `instances` can take up, including alignment padding.

// wgpu_renderer.rs:L1790:C094
// /// Grows the instance data up front if `size` more bytes won't fit, so the

// wgpu_renderer.rs:L1791:C095
// /// allocations that follow land in the same buffer or texture.

// wgpu_renderer.rs:L1888:C096
// // All three arrays are bound together, so they must not be split by a

// wgpu_renderer.rs:L1889:C097
// // grow partway through.

// wgpu_renderer.rs:L1959:C098
// // The capacity check in write_instance_binding should make this

// wgpu_renderer.rs:L1960:C099
// // unreachable. Truncating silently would leave stale bytes in the

// wgpu_renderer.rs:L1961:C100
// // texture and draw garbage for the remaining instances.

// wgpu_renderer.rs:L2046:C101
// // Bind groups created earlier in the frame keep the previous buffer or

// wgpu_renderer.rs:L2047:C102
// // texture alive, so allocations written before the grow remain valid;

// wgpu_renderer.rs:L2048:C103
// // only subsequent writes land in the new allocation.

// wgpu_renderer.rs:L2072:C104
// /// Mark the surface as unconfigured so rendering is skipped until a new

// wgpu_renderer.rs:L2073:C105
// /// surface is provided via [`replace_surface`](Self::replace_surface).

// wgpu_renderer.rs:L2074:C106
// ///

// wgpu_renderer.rs:L2075:C107
// /// This does **not** drop the renderer — the device, queue, atlas, and

// wgpu_renderer.rs:L2076:C108
// /// pipelines stay alive.  Use this when the native window is destroyed

// wgpu_renderer.rs:L2077:C109
// /// (e.g. Android `TerminateWindow`) but you intend to re-create the

// wgpu_renderer.rs:L2078:C110
// /// surface later without losing cached atlas textures.

// wgpu_renderer.rs:L2089:C111
// /// Replace the wgpu surface with a new one (e.g. after Android destroys

// wgpu_renderer.rs:L2090:C112
// /// and recreates the native window).  Keeps the device, queue, atlas, and

// wgpu_renderer.rs:L2091:C113
// /// all pipelines intact so cached `AtlasTextureId`s remain valid.

// wgpu_renderer.rs:L2092:C114
// ///

// wgpu_renderer.rs:L2093:C115
// /// The `instance` **must** be the same [`wgpu::Instance`] that was used to

// wgpu_renderer.rs:L2094:C116
// /// create the adapter and device (i.e. from the [`WgpuContext`]).  Using a

// wgpu_renderer.rs:L2095:C117
// /// different instance will cause a "Device does not exist" panic because

// wgpu_renderer.rs:L2096:C118
// /// the wgpu device is bound to its originating instance.

// wgpu_renderer.rs:L2150:C119
// // Release surface-bound GPU resources eagerly so the underlying native

// wgpu_renderer.rs:L2151:C120
// // window can be destroyed before the renderer itself is dropped.

// wgpu_renderer.rs:L2155:C121
// /// Returns true if the GPU device was lost and recovery is needed.

// wgpu_renderer.rs:L2160:C122
// /// Returns true if a redraw is needed because GPU state was cleared.

// wgpu_renderer.rs:L2161:C123
// /// Calling this method clears the flag.

// wgpu_renderer.rs:L2166:C124
// /// Recovers from a lost GPU device by recreating the renderer with a new context.

// wgpu_renderer.rs:L2167:C125
// ///

// wgpu_renderer.rs:L2168:C126
// /// Call this after detecting `device_lost()` returns true.

// wgpu_renderer.rs:L2169:C127
// ///

// wgpu_renderer.rs:L2170:C128
// /// This method coordinates recovery across multiple windows:

// wgpu_renderer.rs:L2171:C129
// /// - The first window to call this will recreate the shared context

// wgpu_renderer.rs:L2172:C130
// /// - Subsequent windows will adopt the already-recovered context

// wgpu_renderer.rs:L2180:C131
// // Check if another window already recovered the context

// wgpu_renderer.rs:L2202:C132
// // Drop old resources to release Arc<Device>/Arc<Queue> and GPU resources

// wgpu_renderer.rs:L2206:C133
// // Wait briefly for the GPU driver to stabilize, then try to

// wgpu_renderer.rs:L2207:C134
// // recreate the context without software renderers. If this fails

// wgpu_renderer.rs:L2208:C135
// // the caller should request another frame and retry — the real GPU

// wgpu_renderer.rs:L2209:C136
// // may need more time to come back (e.g. after suspend/resume).

// wgpu_renderer.rs:L2292:C137
// // The device may be shared with earlier renderers; observe only errors raised from

// wgpu_renderer.rs:L2293:C138
// // here on, including any while this renderer builds its pipelines.

// wgpu_renderer.rs:L2382:C139
// /// Copies the current render target back to the CPU. Dimensions come from the

// wgpu_renderer.rs:L2383:C140
// /// target texture itself, so the copy can never disagree with what was rendered.

// wgpu_renderer.rs:L2529:C141
// // Fall back to the display handle already provided via InstanceDescriptor::display.
