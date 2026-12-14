# Project image store translation

`projectimagestore` translates all production code in
`crates/project/src/image_store.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, top800 rank 445.
The adjacent inventory maps all 48 functions/declarations and preserves every
production comment in `source_comments.v`.

## Local behavior

Image IDs enforce the source's nonzero constraint. Metadata distinguishes SVG
from raster data, preserves file size, and computes the exact extended-color
channel/bit-depth mapping. GPUI image creation accepts exactly PNG, JPEG, WebP,
GIF, BMP, TIFF, ICO and PNM after format guessing; unknown byte formats must
successfully parse as SVG. Known unsupported formats fail explicitly.
Extension checks keep the worktree-root fallback, lowercase matching, and
source exclusion of SVG project items.

Stores return existing live images, coalesce overlapping requests by project
path, remove loading entries before completion, and retain only weak opened
image references. Local loading uses the returned file's actual path and entry
ID. Worktree changes prefer entry-ID lookup, fall back to path lookup, clean
expired images, update path and entry indexes, preserve disk state when mtime
is absent, and mark missing entries deleted. File updates retain the source's
event distinction: disk changes to present emit ReloadNeeded; path or disk
changes emit FileHandleChanged and notify; entry-only changes do neither.

Reload jobs preserve the old image on failure, log failures, emit Reloaded on
success, and complete their ticket. Replacing an owned task cancels its prior
native task. Dropping a queued reload job cancels and wakes its ticket, matching
the source oneshot sender being dropped. Reloading a set deduplicates image IDs;
empty sets succeed even on remote stores, and nonempty remote sets fail.

## Remote behavior

Open requests validate the returned image ID and wait for matching received
images. State messages replace that ID's assembly; chunks require a known ID,
append in arrival order, and complete only when received bytes equal the stated
size. The source's behavior for oversized input is retained: it remains pending.
Metadata failure is logged and leaves metadata absent; image-format and file
conversion errors still fail. Completed entities fan out to all listeners,
remain strongly cached for a subsequent waiter, enter the weak opened map, and
emit ImageAdded. Missing message variants warn. File/worktree validation and
their error contexts remain local.

## Explicit missing services

`Bindings` supplies worktree snapshots and binary reads, filesystem bytes,
native path extension/join semantics, raster/SVG libraries, entity-ID allocation,
RPC, subscriptions/events, and scheduler operations. Each binding corresponds
to a missing sibling/native call. Store maps, file-change rules, request
coalescing, listener fanout, byte assembly, format decisions, metadata policy and
event ordering are V logic.

`spawn_open_fn` consumes an `OpenJob`; `spawn_reload_fn` consumes a `ReloadJob`
and returns its cancellation owner. A scheduler executes each job's `run`
method, with filesystem/RPC callbacks representing awaited completions. It
must release canceled queued jobs. Watch and reload-ticket adapters can
register an owned `Waker` before suspending: registration and completion are
serialized, and registration after completion wakes immediately. Completion
invokes callbacks after unlocking, allowing safe scheduler reentry. Native
wait adapters use this protocol rather than polling a freed sender.

Project image sources retain a weak Project owner. Their custom image callback
uses the current asset context even when that Project has expired, allowing
already-cached results. The actual asset loader upgrades the Project, opens the
image, retains its image bytes and calls the renderer. These current-context
asset, Project, and renderer services remain typed bindings.

## Ownership and validation

Images, stores, loading watches, reload tickets, project handles and native
leases have actual Arc ownership; opened-map and callback captures use Weak.
Native leases invoke final release exactly once. Public snapshots own their
File and Image Arcs. Interior mutation is confined to private cells and paired
mutex locks; no cell pointer or mutable alias escapes. Drop releases owned
fields, wakes canceled store watches, and destroys the mutex allocation.

The behavior suite covers metadata/color/format choices, local coalescing and
canonical paths, rename/entry/delete updates, reload success/failure and task
ownership, remote fanout/cache/oversized chunks, malformed inputs, metadata
failure, weak-owner cancellation and project asset lifetime. Imported fixtures
reject moved ImageEntity reuse and escaping a File loan from a local snapshot;
the positive retains real image data through Arc/Weak upgrades. The focused
batch18 validation receipt records the unmodified compiler and normal plus
address/undefined sanitizer results.

## Current compiler constraints

Collections that must release entity owners at scope exit use explicit owning
wrappers (`ImageList`, `ImageResult`, and `ReceivedImage`) with Drop. Their
array slots are cleared in place before the allocation is freed. This avoids
borrowing/cloning a field during destruction and proves weak entity expiration
in the behavior tests. Consumers should bind owned return values before taking
field projections. The current compiler does not reliably clean anonymous
owning temporaries used only through a projected scalar field. No compiler
patches are used. The source uses builtin `drop_owned` where needed; a local
helper with that name would shadow the compiler intrinsic and is not defined.
