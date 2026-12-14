# Linked editing ranges

The production logic from `crates/editor/src/linked_editing_ranges.rs` is split
between range lookup/refresh and deferred edit application. The source map lists
each source function and its V helpers; the original production comments are
preserved with source line anchors.

`refresh_linked_ranges` installs an owning pending task. Replacing or dropping
that task releases its scheduler token. Its editor and project references are
weak. A task upgrades each weak reference only for its corresponding context
update, releases that guard before waiting, starts every linked-edit request
before awaiting results, and retains buffer owners while each response is read.
An empty selection set preserves the old cache. A rename that begins during the
requests clears the cache without notifying, matching the source.

The host provides missing GPUI context, multibuffer mapping, LSP request, native
entity, scheduling and buffer-edit operations. A text snapshot supplies current
anchor offsets and, where coincident CRDT/bias positions need distinguishing,
their exact anchor order. The port performs containment, pair generation,
sorting, filtering, merging, notification decisions and edit resolution itself.

Lookup returns an owned immutable snapshot of a range group. This preserves the
read result without exposing the current compiler's unchecked optional-reference
escape. Applying edits consumes the accumulator. Buffer handles and shared text
use `sync.arc`; ranges retain opaque anchors until the current buffer snapshot
resolves them. Empty-range backspace expansion saturates at zero and clips to
the preceding UTF-8 boundary.
