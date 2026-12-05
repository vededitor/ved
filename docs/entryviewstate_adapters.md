# Agent entry view state (rank 301)

The module translates all 39 production functions in
`crates/agent_ui/src/entry_view_state.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Its 22 original comment tokens are
preserved in `source_comments.v` and indexed by the translation map. The inline
Rust tests and the `#[cfg(test)] has_content` accessor are excluded.

## Executable state and callbacks

The local state implements every expansion set, automatic thought tracking,
all four thinking-display modes, and the exact distinction between open and
constrained preview blocks. Removing an entry range reindexes compactions,
thought keys, manual overrides, and the automatic key, while preserving
tool-call and session-message IDs.

Live, Restore, and Materialize synchronization retain their distinct behavior.
Restore defers invisible tool content and remembers its IDs; later materializing
those IDs suppresses new-view events. Authorization makes content visible even
without explicit expansion. Materialize does not repeat the terminal lifecycle.
An already materialized, completed, process-backed terminal with no retained
output emits the background event only on the source's lifecycle paths. Patch
hunks are flattened in source order, indexed by native entity ID, and stale
patch views and restored IDs are removed. Ordinary terminal/diff entries are
retained exactly as in the source.

Message synchronization preserves focused editable drafts and avoids resetting
unchanged read-only content. It always updates read-only status, checks whether
all source blocks can be represented in v1, and records a source version only
when content is refreshed. Assistant scrolling watches only the final thought's
source version, preserving the source's behavior when the same version appears
at a different chunk index.

Detached message callbacks capture their original entry index. Detached diff
callbacks own the diff and multibuffer, inspect only the first selected buffer
and its first range, convert that range's start offset, and emit a path/position
only when the native buffer and path exist. Both use real Weak target owners;
native integration unregisters a detached subscription when its source editor
or target view is destroyed.

## Imported interfaces

`Runtime` is the required typed boundary for ACP thread snapshots, block
conversion, editor/terminal construction, focus and scroll handles, source
message updates, text settings, and GPUI event delivery. Immutable native
source blocks and message-editor event payloads have typed Arc owners; the
native adapter supplies their complete imported content. Snapshots own their
entity clones until local synchronization completes.

Terminal construction carries the exact read-only predicate, bottom corner
radii of 0.375 rem, 0.5-rem content padding, and embedded 1000-line limit.
`DiffEditorOptions` carries every source editor setter, including disabled
diagnostics/minimap/wrapping, read-only content sizing, delegated excerpt
opening, expanded hunks, and the hidden-unstaged hunk renderer. Text size is
computed locally as the imported small-text rem value multiplied by the agent
UI font size. The native adapter applies those options and retains native
editor/terminal dependencies as their imported constructors do.

## Ownership

Native entities use actual `sync.arc.Arc[NativeLease]` owners and Weak handles.
The final owner invokes its native release function exactly once. Removed or
replaced entries release their editor, terminal, focus, and scroll owners.
Callbacks own their strong captures and only weakly reference the view state.
Owning arrays are traversed through indexed borrows or moved via `pop_left`;
custom destructors replace owning fields to release elements and storage.

`entry`, `message_editor`, and the content-map getter return lifetime-bound
views into their original owner. A view owns a reference array, releases that
array through Drop, and exposes a borrowed `value()`; it does not copy the entry
or native handle. Both returning such a view beyond its state and returning its
value beyond the view are exercised by ownership rejection fixtures. A separate
fixture rejects reuse of a consumed `EntryViewState`, and an imported positive
control demonstrates normal moves and actual Weak expiry.

Behavior tests cover thinking transitions, removal/reindexing, message drafts,
read-only refresh, deferred restore, authorization visibility, terminal
lifecycle, stale patch cleanup, diff/message callback branches, scroll version
tracking, all editor/terminal options, font updates, and native owner release.
The batch receipt records the actual upstream compiler, full-declaration flags,
test execution, sanitizer result, and exact ownership diagnostics.
