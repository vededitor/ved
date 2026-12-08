# Linked editing boundaries

The rank 858 port implements all nine functions and retains twenty comments.
Refresh tasks own scheduler tokens and weak editor/project references. Every
request starts before responses are awaited. Strong guards end before waits;
buffer handles remain retained while their snapshots and responses are read.
Replacement cancels the old task, empty selections preserve the cache, and a
rename begun during requests clears the cache without notifying.

Typed host operations supply GPUI context access, selection-to-buffer mapping,
LSP requests, buffer snapshots and edit submission. Snapshots resolve opaque
anchors at use time. The text adapter must supply exact CRDT/bias anchor order
where offsets alone do not distinguish anchors. The port implements containment,
sibling pairing, ordering, cache merging and notification decisions.

Lookup returns an owned immutable range group because an optional borrowed
projection is not reliably checked by the current compiler. Edit application
consumes its accumulator, retains shared text until submission, resolves against
the current snapshot and clips left expansion to UTF-8 boundaries. Tests cover
weak expiry across waits, request ordering, exact anchor ordering, rename races,
multi-buffer edits and last-owner release.
