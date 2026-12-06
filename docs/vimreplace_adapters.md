# Vim replace translation boundaries

All nine production functions are translated, including the two registered
action callbacks (`register`/`dispatch`). `EditorHost` names the missing editor,
clipboard, object, motion, native anchor and normal-replace services. An owned
snapshot and revision-bearing anchors carry state across transactions. Snapshots expose the newest selection index independently of buffer ordering.
Exchange captures a pre-edit display point and asks the host to collapse there
after the edit, preserving row/column semantics when earlier edits change lines.
A native
host must resolve anchors against that snapshot, clip UTF-8 columns with right
bias, preserve wrapping-left semantics and implement block-indent edits.
`UnavailableHost` returns explicit errors for snapshots and edits.

The local code handles newline insertion versus character replacement, inverse
replacement stacks, reverse-order undo lookup, selection movement even when no
inverse matches, object/visual/motion exchange dispatch, disjoint/contained/
partially-overlapping ranges, highlight lifecycle, cursor placement and first-
string clipboard selection. Core tests supply a deterministic UTF-8 editor with
revisioned anchors and execute actual text edits. Native block indentation,
visual geometry, rendering events, context lifetimes and sibling normal-replace
remain host operations.

Rust `Arc<str>` maps to actual `sync.arc.Arc[string]`; each edit owns a clone,
and concrete `Edit.drop` releases it. Consumed text is explicitly released on
normal and error returns, with Weak-expiry tests. Inverse strings, edit lists,
snapshots and clipboard values own their storage. Hosts and Vim state are
mutable borrows. All original production comments are retained in
`source_comments.v`, with newline comments alongside the corresponding branch.

Consuming native edit adapters must release their owned edit batch after applying
it; the supplied test host and unavailable adapter call `drop_owned(edits)`
explicitly, covering the current compiler interface-parameter cleanup boundary.
