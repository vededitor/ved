# WGPU context translation

`wgpucontext` translates `crates/gpui_wgpu/src/wgpu_context.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (top800 rank 446).
The adjacent JSON maps all 32 production functions, including the conditional
headless/benchmark functions, and every production comment. Rust's final test
module is excluded from that inventory.

## Behavior retained in V

The port parses four-digit hexadecimal PCI IDs with Rust's Unicode whitespace
trim semantics, handles the environment's absent/invalid/value cases, and
stably ranks adapters by explicit device override, compositor match, device
class and backend. Device ID zero never matches either hint. Native selection
tests each actual surface configuration, skips software adapters when asked,
retains a successful device/queue, and continues after capability, device,
configuration or validation failures.

Device creation selects dual-source blending, chooses the WebGL or ordinary
downlevel limit base, retains adapter resolution/alignment, chooses an atlas
texture format and builds the explicit device descriptor. WebGL on the web
prefers RGBA; other paths prefer BGRA with the source's RGBA fallback. Native
and browser backend identities remain distinguishable, including native GL
versus browser GL. Browser setup preserves WebGPU detection only for Auto,
the unit display handle, canvas compatibility, high-performance preference,
disabled fallback/limit buckets, and unexpected-backend rejection. Transient
attachment support probes the browser only for a browser WebGPU context.

Device error state uses an atomic lost flag and mutex-protected generation and
latest message. Generations wrap, observers maintain independent cursors,
errors coalesce, and a normal Destroyed notification does not mark the device
lost. Callback owners retain the same error state so an observer can outlive
the originating context.

Headless rendering checks RGBA then BGRA render/readback support, retries device
failures, emits the software-benchmark warning, and shares a cached context
until loss. The application must retain one `HeadlessCache` for process
lifetime, matching the Rust static's teardown requirement. Explicit cache
scopes exist for ownership tests.

## Missing native services

`Backend` is the typed adapter for the WGPU instance/adapter/device/surface
library, the renderer's surface configuration function, the environment,
logging and browser reflection. Each method represents one missing native or
sibling operation. Ranking, feature/format decisions, retry order, descriptor
construction, error-state updates and cache policy execute in V.

Native implementations must translate the small usage/backend bitsets to the
corresponding WGPU constants; the numbers in this standalone module are local
typed flags, not an ABI claim. `DeviceDescriptor.web_gl_limits` selects
`Limits::downlevel_webgl2_defaults()` versus `downlevel_defaults()`. The binding
then applies the actual WGPU `using_resolution(adapter.limits())` and
`using_alignment(adapter.limits())` operations. The descriptor's limit values
describe that choice; they are not a substitute for the library's full default
limit structure. The adapter's native lease permits fetching the full native
limits when binding those operations.

Native device requests, adapter enumeration, web detection/adapter requests
and validation-scope completion are represented as awaited-completion methods.
The binding installs and retains the two owned callback objects for the native
device lifetime. Instance creation must retain any provided display owners.
GPU handles and surface configurations are owning native leases provided by
the existing `platformscheduler.NativeHandle` dependency. Tests use native
allocation/release counters; they do not initialize a physical GPU or browser.

## Ownership and tests

Contexts, adapters, prepared device slots, browser results, callback captures,
error states and headless caches move and release their original owners in
Drop. Clone retains native handles and shared error state. Array owners that
hold adapters during sorting/selection have an explicit owning wrapper, so
remaining candidates are released on early return and failed attempts release
their device and queue. Native lease release uses a narrow, exclusive Drop
bridge to the dependency's public Arc field; it neither clones the lease nor
exposes a mutable alias.

`WgpuContext.errors['a]` returns an actual `&'a DeviceErrorState` loan. Imported
negative fixtures reject escaping that loan from a local context and reusing a
moved error-state owner. The imported positive retains shared error data and
observes it independently. Behavior groups cover Unicode/environment parsing,
stable priorities, descriptors and format fallback, surface retries and
cleanup, software rejection, error coalescing/wrap/loss, browser setup and
transient probing, headless reuse/recovery, and retained callback ownership.
The focused batch18 receipt records the unmodified compiler and sanitizer
results. As in the other batch modules, owning return values should be bound
before projecting fields on the current compiler.
