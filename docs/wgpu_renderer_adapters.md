# WGPU renderer translation and native adapter contract

This module translates all 61 production functions in
[`crates/gpui_wgpu/src/wgpu_renderer.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_wgpu/src/wgpu_renderer.rs),
including the headless renderer enabled by upstream's `bench-support` feature.
The source is pinned to Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`a9b32890dc549fdea050b0902c634034cfb43a0a`, and is Apache-2.0 licensed.
The final Rust test module is recorded as excluded from production translation;
the V tests exercise the translated implementation.

`wgpu_renderer_source_inventory.json` records the exact source bytes and spans.
`wgpu_renderer_translation_map.json` maps every production function, macro,
closure and derive to V symbols. All 141 production comments are preserved in
`wgpu_renderer_comment_preservation.json`, with V adaptations beside the relevant
implementation. The four WGSL assets in `wgpurenderer/shaders/` are copied
verbatim from the same Zed commit; their blob hashes are in
`wgpu_renderer_upstream.json`.

## What executes in V

The implementation makes the renderer's decisions locally: surface format,
alpha and presentation selection; state transitions; recovery coordination;
shader variants and pipeline/layout descriptors; instance storage allocation,
alignment, growth, upload and row splitting; path-array reservation; atlas cache
generation checks; opaque prepass and batch order; depth and viewport setup;
frame acquisition/reconfiguration; and headless buffer sizing, row unpadding,
BGRA conversion and error propagation.

`NativeApi` describes operations supplied by the missing native GPU, windowing,
atlas and sibling primitive modules. It does not replace the renderer with a
single "render" callback. The recording implementation in `behavior_test.v`
checks descriptors, uploaded bytes, resource owners, command order and errors.
It does not claim to rasterize pixels or validate a real GPU driver.

| Files | Responsibility |
| --- | --- |
| `types.v`, `ownership.v` | Data layouts, unique and shared owners, resource dependency lifetimes |
| `adapters.v` | Typed contracts and explicit placeholders for missing external modules |
| `pipelines.v`, `core.v` | Exact shader assembly, resource descriptors, renderer core and depth target |
| `instances.v` | Storage and texture instance transports, alignment, growth and path uploads |
| `render.v` | Atlas cache, pass recording, batch dispatch and draw ranges |
| `surface.v` | Window/canvas setup, surface configuration, draw lifecycle and recovery |
| `headless.v` | Offscreen targets, readback, image assembly and mapping errors |

## Ownership and compiler requirements

Compile with the unmodified V ownership compiler. The validated compiler is
V commit `58cece9a8099580f3df35101b5d5208a4a884497`; its
[`doc/ownership.md`](https://github.com/vlang/v/blob/58cece9a8099580f3df35101b5d5208a4a884497/doc/ownership.md)
defines the ownership rules used here. The module emits a compile error without
`-ownership`.

Borrowed Rust inputs are `&T` in V, mutable receivers use `mut`, and owned
arguments move. Structs whose scalar fields would otherwise make them copyable
are marked `Owned` when the Rust type is not `Copy`: `SurfaceOptions`,
`SurfaceConfiguration`, `RenderingParameters`, `InstanceAllocation` and the
transferred `ContextSnapshot`. POD uniform structures remain copyable. Explicit
`IClone` derives are used for independent descriptor/test data copies, while
native shared resources implement `.clone()` by cloning `sync.arc.Arc`.

`Resource` owns an `Arc[ResourceCore]`. Its last owner releases the native handle
exactly once, then destroys the owners of its dependencies. A bind group thus
keeps the old instance buffer or texture alive after capacity growth; a texture
view keeps its texture alive; a pipeline retains its layout and shader; a
mapping ticket retains its buffer. The device and host remain alive until their
dependent resources are released. There is no integer-only ownership registry
standing in for reference counting.

`Host` shares one `HostCore`. Its single-element `[]NativeApi` owns the boxed
adapter and any nested V owners. Final cleanup calls `close()` and frees this
owning array, invoking dynamic cleanup of the implementation. Custom `Drop`
methods explicitly destroy their own owning fields because this compiler does
not add field destruction after a custom `drop()`.

Windowed renderer states own surface and core together, core only, or neither.
The surface field precedes the core field so scope cleanup releases the surface
first. Explicit `destroy()` uses the same order. Recovery transfers unique
owners through `pop()` and retains shared owners explicitly, keeping the atlas
identity and subpixel layout stable.

### Compatibility with the pinned compiler

The pinned compiler has an imported-method ownership metadata mismatch: local
and parameter cleanup can be omitted from imported method bodies, while the
equivalent free function emits the required drops. Thirty methods therefore
immediately forward their unchanged borrows/owned arguments to private
`*_impl` free functions. Those functions hold the actual implementation; both
entry point and helper are included in the translation map. This is a source
adaptation, not a compiler patch or disabled ownership check.

Other ownership-sensitive boundaries use ordinary explicit owner operations:
resource creation consumes an `Owned` request and clones dependency `Arc`s into
the returned allocation; recovery moves entries out of temporary owner arrays;
atlas cache lookups copy only native IDs while borrowing the owning cache; and
pipeline construction borrows its optional texture layout. These choices avoid
shallow copies of owners and make scope destruction observable in the tests.

## Implementing `NativeApi`

Construct a host with `new_host(adapter)`, then supply a shared context slot for
`new_renderer`, or use a concrete context with `new_renderer_from_surface` or
`new_renderer_from_canvas`. `new_headless_renderer(&host)` requests a headless
context through the same contract. `MissingNativeApi` is an embeddable
placeholder: unavailable GPU/platform operations return an explicit error or
panic with the operation name. Its optional logging and empty-host cleanup are
the only no-op defaults.

### Handles and synchronous borrows

Every returned native handle is a separately retained reference transferred to
the V caller. `release_resource(kind, id)` releases exactly that reference.
`ContextSnapshot` transfers one reference for each of instance, adapter, device,
queue and error sink; it is consumed once by `adopt_context`. Snapshots taken
from a shared slot must retain all five references before returning. Storing
IDs in a slot retains them, and clearing or destroying the slot releases them.

`create_resource` borrows its descriptor only for the call. If the native API
stores descriptor strings, bytes or resource IDs, it must copy the data or
retain the relevant native references. It must never keep pointers into a V
descriptor. Local `Resource` dependencies retain the references needed by later
render commands even if native bind-group wrappers do not do so themselves.

An acquired frame handle is owned until presentation or rejection completes;
presentation does not invalidate the V owner. A suboptimal frame is dropped
before surface reconfiguration. The acquired frame's actual dimensions drive
the render target and viewport.

### Descriptor interpretation

Descriptors expose all decisions made by this Rust file. Unspecified values
are the upstream wgpu defaults documented beside the interface: two-dimensional
textures with one mip/layer/sample and no extra view formats; unmapped buffers;
no dynamic offsets or binding arrays; counterclockwise front face, filled
triangle strips, no culling, and default multisampling, stencil and depth bias.
Depth format is 32-bit float with `Greater` comparison. Only opaque quads write
depth and omit blending.

Blend modes have the following meanings:

| Mode | Color | Alpha |
| --- | --- | --- |
| `none` | No blend state | No blend state |
| `alpha` | Source alpha / one minus source alpha | One / one minus source alpha |
| `premultiplied` | One / one minus source alpha | One / one minus source alpha |
| `subpixel` | Source 1 / one minus source 1 | One / one minus source alpha |

All blend operations are add. `color_only` masks out alpha writes for subpixel
text. The effective subpixel pipeline flag is the requested capability AND the
device feature; the core retains the original advertised capability for its
public query, matching upstream.

Use the exported format constants for the six formats interpreted locally.
Other native formats use `native_texture_format(native_id, srgb)`, preserving
their complete identity and sRGB classification through capability fallback,
surface configuration and pipeline construction. Distinct unknown formats are
not collapsed into a single enum value.

`begin_pass` creates the source's color-clear/store and depth-clear-to-zero/
discard render pass. `submit(queue, none)` submits an empty command list and
flushes staged queue writes after a frame-recording failure. The encoder owner
remains valid for cleanup after submission, even if native submission consumes
its command buffer internally.

### Missing sibling modules

`Scene` contains owned POD bytes for the upstream primitive arrays and typed
batch ranges. The adapter creating a scene must use the upstream layouts:
quad stride 160, shadow 112, underline 64, monochrome/subpixel sprite 112 and
polychrome sprite 96 bytes. Path paint, curve and tile strides are 112, 40 and
56 bytes. These values are preserved from the included WGSL/source layouts.

`append_path` implements the sibling `PaintedPath.append_to` operation, including
rebased path indices. The renderer still computes all three total reservations,
allocates them together, performs uploads and chooses bindings. Atlas texture
queries return a retained texture-view reference and its generation. An unavailable
texture remains `none`, causing the source's stale-sprite skip behavior.

`quad_depth_scale`, `quad_depth` and `gamma_correction_ratios` correspond to
functions defined outside this Rust file. They are typed missing-function
adapters rather than invented replacements. Gamma and contrast environment
parsing and source-specific clamp/max behavior remain local; the existing
`geometry.parse_pixels` float parser supplies strict Rust-compatible f32 parsing.

### Headless mapping

`start_mapping` returns an owned callback/receiver ticket that keeps its buffer
alive. Releasing the ticket safely disposes the receiver or cancels its native
callback. `poll` and `await_mapping` each receive the source's 30-second timeout.
An `await_mapping` error represents a receive failure; `MappingResult.map_error`
represents a GPU map failure, preserving their distinct messages.

`mapped_bytes` returns an owned byte copy and releases any native mapped-range
guard before it returns. The renderer then unmaps the buffer, including on image
assembly failure. This explicit boundary costs one host-side copy but ensures
the native mapped view cannot outlive the mapping. The V implementation removes
row padding, swaps BGRA channels when needed and verifies image dimensions.

## Validation

Run from the repository root with the ownership compiler available as
`V_COMPILER`:

```sh
bash scripts/build_ranks_89_97.sh wgpurenderer
bash scripts/test_wgpu_renderer.sh
python3 scripts/check_wgpu_renderer_ownership.py
bash scripts/sanitize_ranks_89_97.sh wgpurenderer
python3 scripts/audit_ranks_89_97.py /path/to/pinned/zed --module wgpurenderer
```

The full declaration build uses `-no-skip-unused`, so uncalled public methods
must also compile. Four real compiler rejection fixtures cover moved resources,
escaped core borrows, moving while borrowed and scalar-only Rust owners; a
positive fixture compiles and executes explicit cloning and borrowing.

Nine behavior groups check surface preferences, shader/pipeline/layout choices,
strict environment parsing, both instance transports, old-buffer retention,
render order and acquired dimensions, atlas generations, recovery and release
order, padded readback and mapping errors, and failure-path queue flushing.
Before each recording-backend reset, every native reference from the preceding
scenario must be zero. The final scope also draws a frame and verifies all
native owners, the host and the boxed adapter are released exactly once.

AddressSanitizer runs these behavior groups with leak detection disabled in the
sandbox; it checks invalid memory accesses and frees. Explicit native counters
separately check native-resource lifetime leaks. V's ownership documentation
states that standard-library allocations still rely on the garbage collector;
these tests do not claim all standard-library heap allocations are leak-free
under `-gc none`. No physical GPU, native window or live raster output is tested.
