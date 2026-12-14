# Asset cache adapters

Rank 884 translates every production function and comment. `CachedLoad[T]`
retains one loaded success or failure value (the caller may choose a result-like
T), returns independent clones, and deduplicates subscribers until publication.
Publication changes state before notifying subscribers and rejects a second
completion. Publishing after cache destruction discards the result.

Rust Rc/Weak become real ownership-mode Arc/Weak. State is a private, type-erased
allocation with a matching concrete destructor, as in the existing watchchannel
module, so cleanup includes generic T. `CachedLoad` owns its task separately from
the state. Publishing cannot cancel its own executor task by replacing the state.
Task destruction cancels and releases the executor handle exactly once.

`new_cached_load` returns the cache and its weak `Completion`. The external ui2
executor schedules the actual future, owns the Task callbacks and publishes its
result through Completion on the UI thread. This explicitly represents GPUI's
missing task and foreground-notification APIs without importing GPUI. The callbacks
receive native owned handles and must be static, with no borrowed captures.
Calling cache methods and publish concurrently is not supported, matching Rc and
RefCell's UI-thread confinement in Rust.

Asset::load and AssetLogger are generic typed loader dispatch. The logger preserves
failure propagation and records the original diagnostic prefix. The generic hash
function delegates to an explicit source-aware hasher supplied by the collections
adapter; callers must provide the Rust Hash encoding/Fx algorithm when matching
existing cache IDs. It does not silently substitute a different hash algorithm.
Resource URI/path/embedded values retain shared owned strings.

Behavior tests verify cached copies, subscriber deduplication, ordering before
notification, cancellation timing, late publication, resource reference counts,
loader errors, and hash delegation. Ownership fixtures check repeated borrowed
access and reject reuse of the task after moving it into the cache.

The successful-publication regression additionally verifies that dropping the
cache makes a preexisting weak state reference fail to upgrade, and that a
resource payload is destroyed exactly once after ordinary scope exit. Upstream
V retained the temporary strong reference produced by Weak.upgrade without an
explicit cleanup in this path, so the free publication helper uses
`defer { owner.drop() }`. Loading stores no placeholder T: the loaded payload is
allocated only at publication and destroyed by the concrete state release hook.
These adaptations preserve the Rust enum/resource lifetime without changing V.
