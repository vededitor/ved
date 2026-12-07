# WGPU atlas

All production methods are translated: cache insertion/removal, newest-texture allocation
search, free-list slot reuse, generation wrapping, monochrome/color format selection,
pending upload retention/removal, row-layout calculation, full-pixel BGRA-to-RGBA swizzling,
missing-texture lookups, clearing, and device-loss recovery. Device loss preserves the source's
existing maximum texture size and monotonically advancing generation counter.

Devices, queues, textures, and texture views use `sync.arc` owners. A returned view retains
its texture after atlas removal or destruction. Native texture/view leases call `GpuApi`
release operations exactly when their last owner drops. The atlas owns a real mutex with
`Drop` cleanup. Its small `unsafe` blocks permit interior mutation only within that mutex's
critical section; no mutable state or reference escapes. Storage references use explicit
apostrophe lifetimes tied to their borrowed storage owner.

`GpuApi` is the native WGPU service boundary. It receives every source texture descriptor
and upload-layout field; the supplied adapter is responsible for GPU creation, writes, and
destruction. Unit tests use a recorder and therefore do not require a GPU. `TileBuilder`
and the key cache stand in for the missing `AtlasState` integration. `TileResult` represents
Rust's result containing an optional tile; builder data is owned and upload functions borrow
its bytes before making the required retained upload copy.
Flushing moves that retained buffer into the synchronous write descriptor and explicitly
releases it after the borrowed GPU write, or immediately if its texture is missing.

The missing `etagere::BucketedAtlasAllocator` is isolated as a rectangle allocator adapter.
Its functional guillotine allocator supports allocation, deallocation and space reuse;
packing coordinates and fragmentation behavior can differ from etagere. Replacing this
adapter leaves all translated atlas lifecycle logic intact.

Behavior tests cover cached builder suppression, deferred uploads, format/row layout,
removed-upload cancellation, texture-slot generation reuse, freed-space reuse, native view
lifetime, clear/device recovery, missing/error builder results, allocation failure, and
trailing bytes in swizzle input. Ownership fixtures verify borrowed input preservation,
explicit key clones, rejection of a moved key, and rejection of a reference escaping local
storage. Two concurrent cache misses also verify that the mutex permits only one allocation.
