# Diagnostics view native adapters

This module translates every production function in `crates/diagnostics/src/diagnostics.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. Source comments remain beside their logic; the JSON map records all source functions and comments.

`Host` describes missing GPUI, editor, multibuffer, project, diagnostic-renderer, language, TreeSitter, and workspace operations. `Adapter` supplies explicit compileable placeholders that panic when an unbound operation is called. Native integrations implement or override those operations. Source-local control flow is in `view.v`, `tasks.v`, `context.v`, and `items.v`.

Native entities, tasks, subscriptions, snapshots, and markdown objects use the existing `lsplogstore.Entity` Arc-owned lease. Weak view/editor/workspace handles preserve the corresponding Rust weak ownership. Host-created task handles must cancel on final release; `spawn` owns its `Work` until completion or cancellation. The scheduler polls work on the UI executor, releases completed work, and reports errors. Replacing the summary task cancels the prior debounce, and clearing the excerpt task cancels automatic updates.

`BufferSnapshot` owns its native immutable snapshot and diagnostic entries. Anchor tokens remain opaque: the host resolves them against the supplied snapshot, including when edits occur between initial diagnostic collection and final excerpt insertion. Diagnostic messages carry the representation used by `rendered_eq`, supplied by the language adapter. The diagnostic-renderer binding supplies owned blocks and resolves optional project-language information before invoking the existing renderer.

TreeSitter methods borrow the owned snapshot. Expansion tasks retain that snapshot across parent-walk yields. Context calculations, child-interval selection, outline-size checks, indentation searches, row limits, saturation, excerpt ordering, group severity filtering, selection retention, and initial focus/selection changes are implemented locally.

The host retains detached subscriptions and executes their typed event entry points. It creates an identity before constructing a view and retains that identity when installing the view. Workspace cloning returns an owned identity/view pair. Item event conversion returns the editor-produced ordered event list in place of invoking Rust's callback. UI rendering returns owned element descriptions for the native renderer, including actions, colors, focus handles, and conditional children. `save_as` preserves the source's unreachable panic.

Behavior tests use an in-memory host; they do not establish a working native diagnostics UI. Ownership rejection fixtures independently verify illegal moves and active borrows, with an imported positive fixture verifying supported cloning and local helpers.

Worker and toolbar weak upgrades use explicit idempotent release guards. The
real weak-expiry regression releases the last external view owner after pending
work and toolbar access, then verifies worker cancellation and expired toolbar
access. This detects native retains that a no-op release callback cannot expose.
