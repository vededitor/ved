# SVG preview (rank 837)

The translation keeps singleton-buffer detection, ASCII-case-insensitive SVG
extensions, default/follow modes, source subscriptions, edited/saved refreshes,
old-image eviction, preview reuse, adjacent-pane focus behavior, three registered
actions, tab metadata and the complete UI2 render state. A non-SVG active item
clears the displayed image while retaining the previously followed buffer, as
the pinned Rust source does. Following the same SVG does not re-render it.

Each render request owns a cancellation resource. Replacing the refresh owner
cancels the old request. The host completes with a generation identifier, so an
already-canceled task cannot overwrite a newer result. Stale results release their
image owner. A current image is replaced before the old image is passed to the
UI2 window's drop_image operation; drop-image failures are intentionally ignored
as in Rust. Images, buffers, focus and subscriptions retain real Arc resources.
Workspaces remain weak; temporary upgrades are released explicitly after calls.

`Ui2Host` is the missing native/sibling boundary for SVG rendering, buffer
snapshots, subscriptions, task scheduling, workspace panes and file icons.
`start_render` must schedule work, retain its owned text snapshot and route
completion to the view. `open_buffer` represents the awaited project operation;
the native integration schedules it and displays returned errors through the
workspace notification service. These methods do not introduce a blocking UI
event loop. UI2 consumes `RenderedPreview`, including image sizing, error/empty
states, focus, theme background and the image fallback warning. No Rust UI is
used. Actual SVG rasterization and native windows remain external services.

The map includes all 21 production functions and the original two comment tokens.
Tests cover paths, singleton selection, stale results, image disposal, task
replacement, following, action routing, pane reuse and automatic scope cleanup of
all native leases. Imported fixtures check shared image ownership and move
rejection. Free-function bodies keep resource cleanup on the current V compiler's
normal ownership path without changing the compiler. A rendered frame is an
owned value and must be consumed by the UI2 renderer or bound in a named scope;
the current compiler does not reliably destroy an unnamed aggregate projected
directly in an expression. The lifecycle tests consume named frames and verify
that replacing an image leaves no retained image owner.
