# Metal renderer translation and native contracts

`metalrenderer` translates rank 182, `crates/gpui_apple/src/metal_renderer.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The production scope is lines 1–1667. The trailing Rust test module is excluded. The layer image helper behind Rust's `test-support` feature is also implemented, in addition to every function counted by the production inventory.

## Executable V logic

The V module selects the Metal device, configures the layer, builds all nine pipeline descriptors and the two depth states, applies transparency and native-view opacity changes, allocates and reuses depth textures, and orders frame encoding and presentation. The main draw loop retains the opaque-quad prepass, quad-cursor depth calculations, path-to-tile range conversion, all primitive-specific buffer/texture slots, missing-atlas-texture handling, CoreVideo plane validation and error cleanup, and the unreachable subpixel-sprite branch.

The instance writer owns its writable buffer. It aligns reservations to 256 bytes, preserves prior bindings while growing, doubles the shared pool size subject to the 256 MiB limit, selects shared/write-combined or managed storage, publishes managed dirty ranges, and retains only the final largest buffer in the pool. `FrameCompletion.complete` takes its frame resources once under a mutex, returns the matching buffer to the pool, and releases the CoreVideo wrappers. A dropped, uncalled completion releases its resources without returning an unfinished frame's buffer. Repeated completion is harmless.

The headless paths validate dimensions, scope an autorelease pool, distinguish Apple shared textures from Intel managed textures, synchronize managed readback, swap BGRA to RGBA locally, and cache a private texture for nonblocking benchmark submission. Window rendering sizes the viewport from the actual drawable texture, including the resize race described in the source.

## Ownership model

Rust `Retained`/`CFRetained` values are `sync.arc.Arc[metalrenderer.NativeHandle]` owners around a `NativeResource` lease. A lease calls the supplied native release function exactly once. An adapter must supply an owning native retain for each newly wrapped object; cloning a V Arc shares that retain. `NativeHandle.raw` is the native identity when the release context differs from the raw native object. `NativeResource.id` is passed only to its release callback.

Rust `Arc<Mutex<InstanceBufferPool>>` is `Context`, which owns an Arc of an ordinary payload cell with a private mutex. The mutex is initialized after allocation at its final address. Private lifetime guards borrow that cell and are explicitly dropped before control returns or a native completion callback can run. There are no owned values inside V `shared` fields. `InstanceBuffer`, `FilledBuffer`, `InstanceBufferWriter`, and `FrameResources` are non-clonable `Owned` values. Instance bindings retain the native buffer while frame encoding uses it. Owner arrays are accessed by borrowed index, or consumed with `pop`, so incidental iterator clones do not keep native resources alive.

`Backend.completed(resource, command_buffer, completion)` consumes the completion owner. The native bridge must copy/retain that owner with its live Objective-C completion block, invoke `completion.complete()` when GPU reads have finished, and drop the owner when Metal releases the block. The module's completion cell serializes concurrent or repeated invocations. Native Metal commands retain their encoded buffers/textures through GPU completion, just as in the Rust source; the bridge must preserve that API guarantee.

## External operations

`Backend.call` receives a typed `NativeCall` and returns a typed owning `NativeReply`. Its operations correspond to individual imported Objective-C/Metal/CoreVideo calls, with simple descriptor fields grouped into data values. It does not replace a renderer algorithm. The default returns an explicit `missing metalrenderer native dependency` error. `Backend.shader_assets`, `append_path`, `quad_depth_scale`, `quad_depth`, and `completed` likewise report their named missing dependency by default.

| Contract | Required native behavior |
| --- | --- |
| Device enumeration/default and properties | Return owning handles and the native removable, low-power, unified-memory, and Apple-family properties. Device preference remains in V. |
| Layer operations | Forward device/format/colorspace/opacity/drawable limits/debug framebuffer settings/resize tracking/transaction mode. The autoresizing flag means width and height sizable together. |
| Pipeline/depth/texture descriptors | Apply the supplied descriptors exactly. All pipeline blending factors, depth format, compare mode, usage and storage decisions are chosen in V. |
| `new_buffer`, `write_buffer`, `did_modify_range` | Allocate the requested byte length/storage; copy the supplied bytes into the specified exclusive reservation; publish the requested managed dirty range beginning at zero. No pointer into a native buffer escapes into an owned V value. |
| `set_vertex_bytes` | Copy the supplied bytes immediately, matching Metal's documented copy semantics. The module emits little-endian i32 viewport/texture dimensions, f32 depth scale, u32 quad counts, and 32-byte `SurfaceBounds`; Apple Metal targets use these layouts. |
| Buffer/texture binding and drawing | Bind the supplied object, offset and index; draw a triangle strip with the specified start/count/instance count/base instance. Metal retains resources used by encoded commands. |
| Render pass | Attach color and depth textures, clear color/depth, store color and discard depth, then use the locally computed viewport. |
| CoreVideo | Return the raw pixel-format FourCC in `NativeReply.count`; `0x34323066` is full-range bi-planar 420. Plane creation returns status in `integer` and an owning CVMetalTexture handle. `cv_metal_texture` returns a retained Metal texture view. Plane dimensions/formats are chosen and checked in V. |
| Atlas | Resolve the requested atlas texture ID to an optional owner. An empty handle list means the atlas texture is absent and skips that sprite batch. |
| Readback | Fill exactly `height * bytes_per_row` BGRA bytes for the requested full 2D region at mip level zero. V performs the channel swap and validates the returned byte count. |
| Autorelease pool | `autorelease_pool_begin` returns its token in `count`; `autorelease_pool_end` drains that token. Both success and error exits leave the pool scope. |
| Scene POD arrays | `InstanceArray` is the imported GPUI packed instance array, with its actual native element stride and bytes. Default GPUI strides match the existing renderer translation; the bridge must keep bytes and generated shader ABI consistent. `append_path` is the imported `PaintedPath::append_to` operation and appends the original path's paint/curve/tile records. V controls upload order, reservation and all batching. |
| Scene ordering and depth helpers | `Scene.batches` is the imported iterator's ordered output; `quad_depth_scale` and `quad_depth` are imported GPUI helpers. The V loop computes cursors and calls them in the same branches as Rust. |

Native void operations can fail at the placeholder boundary so unsupported platforms compile and report their precise missing dependency. Successful native calls must return the same result as the original operation; the adapter must not silently fabricate rendering output.

## Preserved shaders and asset boundary

`assets/shaders.metal` is an exact copy of the pinned upstream shader source. `assets/LICENSE-APACHE` is the full pinned upstream Apache license. `shader_source()` embeds the shader file into the module. The original crate's build script generates `scene.h` with cbindgen from imported GPUI structures and, for the normal build, invokes Apple's `xcrun metal`/`metallib` tools. Those generated/native build artifacts are not available on this Linux host.

For `Backend.runtime_shaders == true`, supply the generated ABI header in `ShaderAssets.scene_header`; V concatenates it with the preserved shader source and requests native library compilation. Otherwise supply the compiled library bytes in `ShaderAssets.metallib`. Empty required assets produce explicit errors. The adapter must use the pinned GPUI ABI or regenerate both shader header and instance encoding together. The shader is preserved in its native Metal language, not replaced with a placeholder.

## Validation scope

The full production module is compiled with the unmodified upstream V ownership compiler, including unused production functions. Focused executable fixtures implement only the imported native contracts and assert local allocation/render/control behavior. They cover pipeline configuration and failure cleanup; device fallback/iOS rules; aligned growth and dirty ranges; completion once/cancellation/size mismatch; every primitive batch; depth caching and native-view opacity; partial CoreVideo failure; headless readback/storage/cache; layer-size rounding; missing sprites/drawables; and exact retained-owner release counts. AddressSanitizer exercises the same cases. These are native-contract fixtures on Linux; they do not claim execution on an Apple GPU.
