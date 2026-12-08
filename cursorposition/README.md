# Cursor position status item ownership port

All nine production functions and six production comments from rank 847 are
translated. The port counts Unicode scalars rather than UTF-8 bytes, handles
underlying-buffer and multi-buffer caret coordinates, follows the greatest
selection ID, and preserves all selection-count/line-count formatting branches.

GPUI scheduling is expressed as a pollable task. The host calls `poll(id)` for a
spawned task and `timer_elapsed(id)` after its exact `uiicon.Duration` expires.
Only non-singleton editors wait for the optional debounce. Replacement or drop
cancels an unfinished task; stale task IDs do nothing. Editor snapshots are read
when the task runs, and editor/workspace/cursor references stay weak. As in Rust,
switching to a non-editor pane removes the subscription and clears the position
without cancelling an already spawned update for a still-live editor.

Typed `Host` callbacks supply native editor, focus, subscription, executor,
notification, active-buffer, and GoToLine modal operations. Snapshot adapters
provide UTF-8 text and mapped underlying-buffer caret prefixes. Selection
summary counting, mode rules, task state, debounce decisions, formatting,
settings mutation, and click-time workspace lookup are implemented here.
Native resource handles release exactly once when their final owner disappears.

Rendering retains focus handles for tooltip use but weakly targets the cursor
and workspace for clicks. Helper functions contain the owning render and click bodies:
the current V backend omitted cleanup for owning temporaries in borrowed
receiver methods. Click guards explicitly release the upgraded cursor and
workspace after the callback, including its early returns. Behavior tests verify source/focus/subscription lifetime,
expired targets, cancellation, formatting, Unicode positions, and mode changes.
