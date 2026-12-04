# Bracket colorization (rank 159)

This module translates all eleven production functions and the asynchronous
closures in `crates/editor/src/bracket_colorization.rs`, lines 1–388, at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. The trailing inline test module is
outside the ranking list's translation scope. The three source comment lines
are retained beside the implementation and in `source_comments.v`; the exact
source identity and declaration map are in `bracketcolorization_translation.json`.

The V implementation retains the early returns and invalidation rules, visible
excerpt filtering, snapshot and chunk ownership, duplicate chunk suppression,
context clipping, optional anchor failure, color modulo, ordered range insertion,
highlight application, APCA threshold search, nearest lightness choice, and
greedy cyclic color ordering. The original `max_by` equality and `swap_remove`
semantics are preserved.

## Ownership and asynchronous completion

`AccentColors` and native snapshots use real `sync.arc.Arc` owners. The optional
editor palette is represented by an array containing zero or one Arc, so its
payload can be borrowed without extracting an additional optional Arc owner. Cloning a
snapshot retains its resource; it does not manufacture an unowned handle.
`NativeResource` implements `Drop`, with a native release/cancellation callback.
`ColorizeJob` and `ColorizeResult` are owning values. Read-only computations take
borrowed references, and mutation uses `mut` parameters.

`Editor.accent_data` is a zero-or-one-element owned Arc array. This retains the
source's optional palette and lets the implementation borrow its payload
directly. A repeated-preparation regression check verifies that no palette
owner is lost or accumulated when jobs are prepared and completed.

`Editor.colorize_brackets` prepares an owned job and moves it into `Host.schedule`.
The native scheduler calls `run_colorize_job` on its owned job, then moves the
result back to `Editor.apply_colorize_result` on the UI thread. Its task token
must cancel the pending continuation when dropped. The host must bind the editor
weakly, matching the source's fallible `editor.update`; a destroyed editor must
not be dereferenced. Replacing the task token cancels the previous task.

`Host` explicitly declares the missing GPUI scheduler, buffer/tree-sitter calls,
anchor ordering and conversion, theme color transforms, and APCA implementation.
Their defaults panic with dependency-specific messages. The source file imports
these implementations; it does not contain them. Default highlight storage is a
working local map; a native renderer can override the clear/apply callbacks.

## Validation

The full production module builds with current unmodified upstream V
`0.5.2 94e0969` (`94e0969dbedad6922644123ceaf18ee55919e719`) using
`-ownership -W -gc none -enable-globals -cc gcc -nocache -no-parallel -no-skip-unused -shared`.
Focused tests cover threshold search, alpha preservation, nearest candidate,
cyclic ordering, real Arc sharing, chunk caching, context clipping, and dropping
an entire pair when either anchor cannot be mapped. Color tests supply a
deterministic external color adapter and test the translated selection logic;
they do not claim to validate the unported theme or native renderer.

Repeated preparation is also checked: two jobs and their results leave the
retained palette at its original strong count.
