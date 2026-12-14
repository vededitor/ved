# X11 clipboard translation boundary

This module translates all 31 production functions and 180 comment tokens in
`crates/gpui_linux/src/linux/x11/clipboard.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, lines 1–1287. The function map is
`docs/x11clipboard_translation.json`; original comments remain in
`x11clipboard/source_comments.v` in their source order.

## Native adapter contract

`NativeApi` is required. It supplies the untranslated x11rb connection operations,
X server atom interning, blocking thread and condition primitives, monotonic
clock, logging, and GPUI byte hashing. It does not decide clipboard formats,
selection ownership, fallback conversions, incremental transfer progress,
manager completion, or shutdown order. Those algorithms execute in V.

Each native connection, condition, runtime and join handle has a `NativeHandle`
backed by `sync.arc`. Its supplied native destructor runs once at last-owner
release. `NativeWeak` is non-owning, and `lease['a]` ties native access to its
owner. The runtime owner must retain the native services backing its `NativeApi`
implementation. Resource-bearing adapter state belongs to that runtime lease.
The interface implementation is the typed API dispatch table, not a replacement
for native ownership.

Custom destructors also reset their drained arrays, cached maps and owned display
text. Under the ownership compiler, an explicit `Drop` body must dispose of
these fields itself; popping the native owners alone retains container capacity.

`connect` returns one owned connection and X setup roots. `create_window` receives
all local window flags: inherited depth/class/visual, 1×1 dimensions, zero border,
property-change and structure-notify subscription. Property writes are REPLACE;
selection notifications are non-propagating, use the SelectionNotify response
type, and use the no-event mask. A `PropertyReply` preserves the X reply's
format, type, item count and bytes. `atoms` interns the full source atom inventory,
including all nine image MIME formats and the two case-sensitive UTF-8 MIME atoms.

Every incoming `Event` also owns `debug_text`, the native x11rb event's complete
Debug rendering. `poll_event` and `wait_event` preserve that rendering when
projecting the protocol fields; the unexpected-event diagnostic must not reduce
it to a numeric event kind or invent fields absent from the carrier. Events and
their poll results are owning values because this rendering can outlive the
native poll call. TARGETS errors retain `ClipboardError.debug()` formatting, and
atom-name diagnostics use Rust string-Debug quoting and Unicode escaping. The
Unicode table is reused from the repository's Rust-derived formatter data at
`gpuiprofiler/debug_unicode.v`, with its MIT provenance and license retained.

`spawn_server` takes an owned `ServerTask` and starts `run_server` on the named
Clipboard worker. Its `Inner` owner must remain in the task for the entire worker
lifetime, including while waiting for an X event. `spawn_handover` takes an owned
`HandoverTask` and starts `shut_down` on a Clipboard handover worker. On spawn
failure the rejected task must be destroyed. Successful join handles implement
ordinary thread join/detach ownership. Neither thread entry point borrows a stack
frame. The deterministic test adapter queues these exact task values and drives
them when joined; it retains no alternative clipboard implementation.

Condition adapters expose a monotonic notification epoch in addition to native
notify/wait. `wait_condition` must atomically compare/register against its supplied
epoch before sleeping, so a notification between releasing the V state lock and
entering a native wait is not lost. Writes update the selection and notify while
holding its V lock, then record the post-notification epoch. Handover records its
epoch before the conversion request while holding the state lock. The adapter
must honor forever/until waits and distinguish timeout from an unexpected wake.
This represents parking_lot's lock/condition registration without an unsafe
borrow across a blocking native call.

The application creates one `ClipboardProcess` registry, representing Rust's
process statics. Clones share that registry. `clipboard(display)` reuses the
current clipboard regardless of a later display argument. The last client uses
the source's exact three-strong-owner condition (global, worker, client), removes
the current clipboard before scheduling handover, and permits a new independent
clipboard while the previous one finishes. Call `wait_for_clipboard_handovers`
before process exit. Native `thread_key` identifies atom-name cache partitions;
cache lookup/insert remains local V logic. Returning owned strings replaces the
source's leaked static strings while preserving cached values per native thread.

## Source behavior intentionally preserved

Owner reads iterate stored data before requested format order; remote reads use
the preferred supported TARGETS entry and then fallback conversion rules. Text
aliases are advertised but exact format matching is retained for content serving.
INCR starts extend the original deadline by 10 ms; each actual chunk resets it to
now + 10 ms. Empty chunks complete the transfer. Manager completion requires both
content written and notification, in either order, including property zero
notifications. `set_image` computes its requested format atom but stores PNG as
in the pinned source. Latin-1 expands byte values to Unicode; other text must be
valid UTF-8. Platform failure conversions, join panic messages and the source's
worker-stopped strong-count behavior remain explicit.

## Validation scope

The behavior suite exercises direct owner reads, image and text conversion,
TARGETS preference/fallback/error paths, incremental segments and timeouts,
request responses, selection loss, both handover event orders, no-content and
worker-stopped paths, and native destruction through strong/weak handles. It also
checks constructor failure releases. Ownership fixtures reject moved native and
data owners and a native lease escaping its owner, with an imported positive
control. The normal and ASAN/UBSAN gates use unmodified upstream V with
`-ownership -gc none`; a live X server is a remaining integration boundary.
