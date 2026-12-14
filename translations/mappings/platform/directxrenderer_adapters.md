# DirectX renderer translation

This module translates rank 199, `crates/gpui_windows/src/directx_renderer.rs`,
from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (source blob
`ad733bd8d36ba80b7fc827385fee0f0e5a71f63e`). The machine-readable function and
comment map is `docs/directxrenderer_translation.json`. All 70 production
functions and 48 source comment tokens are covered. The feature-gated
`render_to_image` implementation is also translated.

## Local behavior

The V implementation constructs both window and composition swap chains,
render targets, depth textures, global and instance buffers, shader pipelines,
blend/depth/rasterizer/sampler state, and DirectComposition objects. It retains
the source's native descriptor values and creation order. Font information is
initialized once behind a mutex, matching the Rust `OnceLock` value.

Frame processing packs the global and batch constants, uploads all primitive
arrays, appends paths through their typed dependency, draws the reverse opaque
quad pass, then follows scene batch order with the source's quad/path cursors,
depth ranges, annotations and texture lookups. Windows surface and native-view
branches retain their original no-op behavior. A missing optional native view
is represented by one null binding where Rust passes a slice of one `Option`;
an empty unbind request remains a distinct operation.

Buffer growth uses the next power of two, the 256 MiB limit and checked native
32-bit sizes. A failed replacement keeps the original buffer and view alive.
Resize clamps dimensions to one, preserves the source's early size update,
unbinds old targets and drops their references before resizing the swap chain.
Failed native operations propagate context without falsely reporting success.

Device recovery releases the old resources, unbinds/clears/flushes the old
context, releases composition/devices, and builds a replacement owner. Every
completed replacement resource is released on failure. Successful atlas reset
and target binding precede installation of the replacement. Recovery skips
frames until `mark_drawable`, including the headless readback path. Retry
decisions remain an imported dependency.

Headless readback creates a staging texture, copies and maps it, removes native
row padding, converts BGRA to RGBA, and unmaps on success and failure. GPU
information preserves lossy UTF-16 decoding, null trimming, vendor labels and
the four-component driver version with its logged fallback.

## Ownership

`NativeResource` is a move-only V owner with a real destructor. Its callback
releases a native retain exactly once. `NativeHandle` is held by real
`sync.arc.Arc` owners; cloning a handle performs an actual Arc retain. Borrowed
`DirectXDevices` inputs are retained independently by the renderer. Returned
sprite-atlas owners and GPU-information strings can outlive the renderer.

`DirectXRenderer` and the temporary `DeviceReplacement` own their full native
state. Their destructors release the original fields through mutable cleanup
helpers, followed by their shared backend/atlas owners. Zero-or-one arrays
represent optional owned native objects and permit whole-value moves. Recovery
installation moves its stored objects with `pop`, preserving unique owners.

`Annotation['a]` contains explicit lifetime-bound borrows and calls EndEvent
from `Drop`. Its constructor's narrow unsafe aggregate initialization does not
erase those lifetime types. `RawShaderBytes` has a concrete destructor that releases its byte array and retained native blob; this also makes the owner-bound byte loan explicit to the compiler. `RawShaderBytes.as_bytes['a]` and
`StructuredBuffer.label['a]` return borrows tied to their owners. Shader byte
storage and native shader blobs remain alive for the duration of those borrows.

Validation with unmodified V `de1134a` required concrete owning result pairs for texture/view
creation and explicit deferred cleanup for replacement buffers, constant-buffer
arrays and annotation slots. Recovery construction is a separate owned factory
so error exits destroy its local resources before control returns to the
mutable renderer. The compiler itself is unmodified. Test assertions around
fallible calls live in small helper scopes because certain inline result guards
otherwise caused generated cleanup to be omitted; native-owner assertions are
retained and check the actual Arc counts and destructor callbacks.

## Typed dependency boundary

`Backend.call` receives a `NativeCall` with a typed `NativeOp` and explicit
descriptor fields. It returns `NativeReply`, whose native objects are retained
Arc owners and whose data buffers are owned values. A Windows implementation
must map these requests to the corresponding Direct3D, DXGI, DirectComposition
and DirectWrite operations, and provide native retain/release callbacks.

The backend also supplies imported path packing, GPUI depth and gamma helpers,
logging, recovery decisions and generated release shader bytecode. Instance
arrays carry explicit checked ABI strides: shadows 112, quads 160, underlines
64, monochrome/subpixel sprites 112, polychrome sprites 96, path paints 112,
path curves 40 and path tiles 56 bytes. Sibling scene/atlas implementations can
replace these adapters without changing the renderer's local control flow.

Unavailable dependencies return typed errors. A nonzero native resource without
a release implementation fails explicitly. The adapters do not manufacture a
successful GPU operation. Linux validation uses deterministic native fixtures;
it does not claim a live Windows driver integration or a completed editor build.

## Shaders and validation

The original `shaders.hlsl` and `alpha_correction.hlsl` are included byte for byte
with their Apache-2.0 license. Release bytecode selection preserves all eight
shader modules and both shader stages. Debug compilation preserves the entry
names, shader profiles, standard include handler, strictness/debug flags and
compiler error-blob handling.

Fourteen focused behavior groups exercise native construction/failure unwind,
buffer growth, shaders, batch rendering, callback annotations, resize, recovery,
GPU metadata, readback, null bindings and resource lifetimes. The fixtures own
real Arc handles: after each case every retained count returns to its baseline,
then each native destructor is observed exactly once. Recovery failure tests
inject faults at 22 stages. Sanitizer runs disable leak scanning for the V
runtime; exact native-owner accounting remains enabled. Actual compiler
revisions, commands, results and source hashes are recorded in the translation
manifest and batch validation report.
