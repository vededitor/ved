# Cursor position boundaries

The rank 847 translation implements all nine production functions and retains
all six comments. It computes character counts in Unicode scalars, maps caret
coordinates into underlying buffers, follows the greatest selection ID and
preserves the original mode, line-count and display-formatting branches.

Typed host callbacks provide editor snapshots, focus and subscription resources,
settings, notification, workspace lookup and GoToLine modal actions. Render
commands retain tooltip focus handles while click targets remain weak. Native
resource handles release once when their final shared owner disappears.

Owned pollable tasks preserve snapshot-at-execution behavior, cancellation,
replacement and weak target checks. The host polls the scheduled task and calls
timer_elapsed after the exact Duration when a non-singleton editor requires
debouncing. A non-editor pane clears the displayed position and subscription
without cancelling an existing update for a still-live editor, matching Rust.

The current compiler requires the owning render and click bodies in free helpers
to ensure temporary cleanup. Click guards release upgraded cursor and workspace
owners explicitly. Post-click strong-count assertions detect accidental retention.
Tests assert focus and subscription release, expired targets,
task ordering, Unicode positions and rendering behavior. Attaching the callbacks
to the GPUI event loop remains integration work.
