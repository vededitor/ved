# Filesystem watcher debug window

Rank 399 translates all 17 production functions and all source comment tokens from `crates/zed/src/watcher_debug.rs`, lines 1–521, at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

The implementation covers singleton window activation, all three tabs, local event formatting, read-only editor configuration, normalized diff updates, local-worktree deduplication/sorting, recording snapshots, 250 ms polling, event rollover, editor compaction with selection/scroll/focus restoration, export and cancellation/error state, focus routing and the complete rendering description.

Event rollover issues exactly the original two buffer edits: remove the dropped prefix and append new events at the original buffer length. It preserves retained native anchors. Compaction uses the source's saturating `max(2 * length, 64 KiB)` threshold and releases the replaced editor lease. The JSON exporter retains the exact source schema, including native/poll backend names, optional null fields, and unsigned 128-bit timestamps encoded as decimal numbers. It emits pretty JSON and correctly escapes control characters and UTF-8 paths.

## Ownership and native boundaries

`NativeHandle` owns a concrete `Release` context; native allocation release and context destruction happen once. App state, editor, recording, filesystem, prompts and tasks use actual Arc owners. Snapshots own root arrays and clone only the Arc event owners. Poll and save jobs capture a Weak view identity; a closed view is never retained by them. Their `run` methods explicitly consume and destroy all captures on every exit. The view owns its recording and cancellation lease. `editor` returns a lifetime-bound borrow.

`Host` is a required interface for missing GPUI/editor/filesystem/workspace/time/executor operations, with no successful dummy defaults. The window adapter invokes `new_view`, titles, activates and focuses the created native window; the poll adapter invokes `poll` on the still-live view; the save-completion adapter invokes `finish_save`. Scheduling methods queue owned jobs and must not execute them inline while construction is incomplete. Blocking export work runs on the native background executor; final view updates are routed to its application context.

`local_clock` is the imported chrono checked UTC-to-local-clock conversion. This module first rejects timestamps exceeding signed 64-bit milliseconds, then handles conversion failure and renders the exact `HH:MM:SS.mmm` fallback format. Native text diff, normalization, anchor behavior and OS path dialogs remain their original imported service boundaries. The renderer consumes `RenderedView`; enum tab actions route to `select_tab`, and the export button routes to `save`.

## Validation

Latest unmodified upstream V revision `929a437f0278ec29a60348bfc04f629b09c28b30` passes all production declarations with `-ownership -nocache -no-parallel -cc gcc -gc none -no-skip-unused -shared`. Ten behavior groups pass, covering rollover edit coordinates, compaction selection preservation and old-owner release, window reuse, export success/cancel/failure, u128 JSON and weak polling. Three negative fixtures reject moved export reuse, an escaping event borrow, and a borrow returned by the actual `editor` API after its view drops; the positive control clones a snapshot and checks retained event ownership. Native UI and live filesystem integration require concrete host implementations.
