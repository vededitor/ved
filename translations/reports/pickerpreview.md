# Editor-backed picker preview translation

This module translates all nineteen production functions and nineteen comments in `crates/picker_preview/src/picker_preview.rs`, lines 1–442, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 565). Exact Rust owners, function lines, ranges, and comments are recorded in `pickerpreview_translation.json`. The lightweight backend wrapper and its state methods share the corresponding `EditorPreviewHandle` entry points; the wrapper's serialized entity update is represented by the host's UI-thread contract.

## Behavior

Construction creates a headerless read/write multibuffer, an editor without a project association, and the complete source configuration: read-only and disabled input, forbidden vertical scrolling, disabled scrollbars/minimap/diagnostics/excerpt expansion/zoom, configured line numbers, hidden auxiliary gutters and guides, an unfocused cursor, and no soft wrapping. The edited subscription refreshes a persistent single-row highlight. The initial message is `No results to preview`.

Every update cancels the previous pending task and clears the single-row anchor. Non-path sources release the retained worktree. Path loads find or create an invisible worktree, retain it, reuse an already open buffer when possible, otherwise await opening it, and show the root cause on failure. Symbol loads await the symbol's buffer, clip both UTF-16 endpoints with left bias, create before/after anchors and offsets, then update and notify. Symbol-open failures log and leave the existing content without notification. Weak callbacks skip updates after the preview is destroyed.

Buffer updates replace the message with the editor, choose excerpt context using the exact six-pixel minimum line-height ceiling plus two rows, and focus on the highlight's start row. They clear row and background highlights before mapping anchors into the excerpt. Missing anchors leave those highlights cleared. Ordinary matches use row and background highlights. An empty match at an empty last line stores a persistent anchor, allowing later edits to keep highlighting that row. Refresh uses the next-row anchor, `Anchor::Max` for an empty final row, or the last point as appropriate; an unresolvable anchor still clears old row highlights and notifies.

Scrolling uses the first background highlight, centers the start row where possible, and keeps the horizontal position as far left as the match allows. It temporarily enables vertical scrolling, sets the position, and forbids vertical scrolling again. Resize adjustment reuses this behavior.

Rendering preserves right/below corner styles, hidden layout, centered muted message styling and original message highlights, and the full editor with the occluding `picker-preview-editor` overlay. Rendered editor handles and highlight styles own their data independently of the preview state.

## Ownership and missing services

`EditorPreviewHandle` uses real Arc ownership. Native project, buffer, worktree, editor, multibuffer, and request handles retain their native resources; the last owner invokes the release adapter. Tasks and subscriptions use unique, once-only cancellation/release leases. Async jobs and edited callbacks hold real weak preview references. Consumed preview updates, request and snapshot owners, and upgraded-preview owners have explicit same-local finalizers where the current compiler needs them; their containing state keeps generated recursive cleanup. Highlighted text clones preserve independently owned strings and shared immutable style payloads.

`PathJob.load_buffer` forwards to the free `load_path_buffer` helper. This keeps the exact load sequence while allowing the current compiler to reclaim the promoted project-path owner header on both the open-buffer reuse return and the asynchronous-open path. The generated C was checked for the corresponding header release as well as the Arc payload finalizer.

`HostApi` supplies missing GPUI/project/editor services. It schedules the owned path/symbol job, bridges native future awaits, and serializes the job's UI updates in the window context. Canceling a task must release its queued job and stop further execution. Buffer and multibuffer snapshot interfaces supply native anchor resolution, UTF-16 clipping, excerpt mapping, display positions, and geometry. These operations belong to sibling modules; no substitute Unicode or anchor algorithm is used here. The local load branching, cancellation order, error handling, highlight selection, scrolling, rendering, and callback behavior remain in V. `MissingServices` provides compileable typed placeholders that identify an unconnected service.

## Validation

Tests cover initialization order, line-number configuration, all rendering layouts, highlight clearing and anchor mapping, empty-EOF persistence after editing, unresolvable anchors, first-range scrolling, disabled scrolling restoration, asynchronous worktree/open-buffer reuse and errors, symbol clipping and failure behavior, canceled queues, weak late callbacks, exact native release counts, and highlighted text retained by rendered elements after clearing the preview. Imported controls reject reusing a moved lease and moving a rendered element while a child is borrowed at their intended lines, and accept an independently cloned styled message. The batch10 gate compiles every production function with unmodified upstream V ownership mode and runs normal and ASAN/UBSAN behavior and positive-control executables.

Source license: GPL-3.0-or-later.
