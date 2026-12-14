# Security modal translation boundaries

All 17 production Rust functions, the modal state transitions, edited trust-scope validation, path/host labels, dismissal decisions, refresh comparisons, rendering choices, and callback bodies are implemented in securitymodal. Original production comments are retained.

The existing utilpaths module supplies the previously translated portable Rust path semantics, including component boundaries, drive-letter comparison, UNC roots, parent paths, and tilde joining. Text trimming uses Unicode White_Space. Restricted worktrees are represented as an array keyed by unique worktree ID; equality is order independent and trust requests deduplicate IDs and parent paths, preserving the source map/set behavior.

The external GPUI renderer consumes RenderedModal, including widget labels, style operations, scroll behavior, key context, action bindings, and focus ownership. Dispatch executes the source callbacks and checks a genuine weak modal identity before mutation. Native mouse events map to click actions; keyboard events map to confirm/security actions, preserving propagation differences. The input editor adapter maps text, error, and read-only state onto the live field.

Runtime is the typed boundary for TrustedWorktrees, WorkspaceDb, telemetry, notifications and dismiss events. Its queued trust and restriction requests are consumed by the host; the module makes the original decision about which worktree IDs and absolute paths to write. The native store is a real Arc owner held only weakly by the modal. Global absence and expired-store branches are implemented locally.

TaskLease owns the native home-directory task lease. A host supplies its release hook, retains any hook closure environment for all calls, and releases that environment itself. HomeCompletion keeps the asynchronous task alive, carries a weak modal reference, applies the completed home directory only to the matching live modal, logs expiration, and notifies. Native task scheduling and cancellation are external interfaces; no scheduler is simulated as already complete.

Owned modal/task/view values, actual Arc clones, weak upgrades, and explicit owning helper parameters preserve transfer and cleanup. Behavior tests exercise validation errors, singleton/multiple/file paths, default/overridden scopes, inherited restrictions, global disappearance, callback expiry, and exact shared-owner counts. The ownership fixtures consume an actual native task Arc through the constructor and require the compiler to reject its subsequent use.
