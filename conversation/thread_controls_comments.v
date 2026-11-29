// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// Verbatim source-comment ledger for this translated production range.

// thread_view.rs:4084
// // Temporarily always enable ACP edit controls. This is temporary, to lessen the

// thread_view.rs:4085
// // impact of a nasty bug that causes them to sometimes be disabled when they shouldn't

// thread_view.rs:4086
// // be, which blocks you from being able to accept or reject edits. This switches the

// thread_view.rs:4087
// // bug to be that sometimes it's enabled when it shouldn't be, which at least doesn't

// thread_view.rs:4088
// // block you from using the panel.

// thread_view.rs:4096
// // Drop shadows have no opaque surface to blend into on a transparent

// thread_view.rs:4097
// // window, so they render as a dark halo; only apply them when opaque.

// thread_view.rs:4182
// // Sort edited files alphabetically for consistency with Git diff view

// thread_view.rs:4450
// // Embedded child rows keep their session-labelled prompt in the parent permission area.

// thread_view.rs:5319
// // If tail following is active and the entry is not yet expanded, we'll

// thread_view.rs:5320
// // want to anchor the list's scroll position, to prevent it from

// thread_view.rs:5321
// // automatically scrolling to the end of the compaction context element,

// thread_view.rs:5322
// // which would feel off, as we assume the user is trying to read it from

// thread_view.rs:5323
// // top to bottom.

// thread_view.rs:5487
// // A subagent that reports its own state shows that. Otherwise, as for a native

// thread_view.rs:5488
// // subagent saved before it recorded outcomes, its outcome is its parent's tool call.

// thread_view.rs:5523
// // An ACP subagent can only be cancelled when its parent advertises `cancel` for it.

// thread_view.rs:6335
// // The lock is struck only when the *merged* result is unsandboxed (the

// thread_view.rs:6336
// // agent runs with ambient permissions). A layer that is merely wide open

// thread_view.rs:6337
// // but still sandboxed keeps the closed lock.

// thread_view.rs:6349
// // No sandbox at all because the user turned it off in settings: the

// thread_view.rs:6350
// // per-thread layer is moot, so don't show it.

// thread_view.rs:6352
// // Sandboxed by settings, but disabled for this thread: show the

// thread_view.rs:6353
// // settings scope (greyed) for context above the disabled status.

// thread_view.rs:6368
// // Omit the per-thread section when it grants nothing extra.

// thread_view.rs:6641
// // A toggle would be dishonest for models that always think at every

// thread_view.rs:6642
// // effort level: only offer the effort selector.

// thread_view.rs:6815
// // A click has no secondary confirm of its own, so

// thread_view.rs:6816
// // it goes by the same modifier a picker row does.

// thread_view.rs:7402
// /// A display-ready snapshot of a sandbox policy for the status tooltip.

// thread_view.rs:7403
// ///

// thread_view.rs:7404
// /// The opaque `HostFilesystemLocation`s in a policy are stringified up front,

// thread_view.rs:7405
// /// when this is built, so the tooltip state (which outlives the build and is

// thread_view.rs:7406
// /// captured by the lazy tooltip closure) never holds the locations' fds open.

// thread_view.rs:7413
// /// The filesystem write-access portion of a [`SandboxPolicyDisplay`].

// thread_view.rs:7420
// /// A single writable entry to display in the sandbox tooltip: either a real host

// thread_view.rs:7421
// /// location (already stringified for display) or the Linux-only host-isolated

// thread_view.rs:7422
// /// `/tmp` overlay, which has no backing host path and is purely a label.

// thread_view.rs:7426
// // Only ever constructed on Linux (the bwrap `--tmpfs /tmp` overlay), so the

// thread_view.rs:7427
// // variant is gated to match and avoid dead-code warnings elsewhere.

// thread_view.rs:7433
// /// Display a policy verbatim (used for the per-thread overrides, which carry

// thread_view.rs:7434
// /// no implicit baseline grants). Takes the policy by reference and stringifies

// thread_view.rs:7435
// /// its locations immediately, so no fd is retained past this call.

// thread_view.rs:7455
// /// Fold the always-granted baseline writable paths (the project's worktree

// thread_view.rs:7456
// /// roots, derived from the same source the terminal tool uses) and, on Linux,

// thread_view.rs:7457
// /// the host-isolated `/tmp` overlay into a settings policy for display. These

// thread_view.rs:7458
// /// are part of what the sandbox grants whenever it's active but aren't

// thread_view.rs:7459
// /// persistent-settings entries, so they're shown in the "from your settings"

// thread_view.rs:7460
// /// section rather than stored. A no-op when the fs is unrestricted (rendered as

// thread_view.rs:7461
// /// "All paths"), since there's nothing to scope.

// thread_view.rs:7469
// // Dedup by display string. We deliberately don't open the locations'

// thread_view.rs:7470
// // fds to dedup by inode here: this is a display-only tooltip and the

// thread_view.rs:7471
// // string is the location's identity for that purpose. The string can

// thread_view.rs:7472
// // only diverge from the captured inode while a symlink-swap is

// thread_view.rs:7473
// // actively in progress, and in that case the bind validator refuses

// thread_view.rs:7474
// // to run the command at all (see the `sandbox` crate) — so showing the

// thread_view.rs:7475
// // requested path is always safe, and not worth a blocking syscall on

// thread_view.rs:7476
// // the render path.

// thread_view.rs:7487
// // `mut` is only needed on Linux, where the isolated `/tmp` entry is

// thread_view.rs:7488
// // pushed below.

// thread_view.rs:7492
// // The ephemeral, host-isolated tmpfs at /tmp is Linux-specific (the

// thread_view.rs:7493
// // bwrap `--tmpfs /tmp` overlay). It's a display-only label, not a

// thread_view.rs:7494
// // real host path, so it can't be a captured location.

// thread_view.rs:7524
// /// Whether a policy grants nothing worth surfacing, used to decide whether to

// thread_view.rs:7525
// /// show the per-thread overrides section at all.

// thread_view.rs:7544
// /// Rows for the write-access group: a message for the "all"/"none" cases, or one

// thread_view.rs:7545
// /// row per granted path.

// thread_view.rs:7557
// // The display string was captured up front.

// thread_view.rs:7568
// /// Rows for the network-access group: a message for the "all"/"none" cases, or

// thread_view.rs:7569
// /// one row per allowed domain.

// thread_view.rs:13322
// // For native agent (Zed Agent), use the specific model name (e.g., "Claude 3.5 Sonnet")

// thread_view.rs:13323
// // For ACP agents, use the agent name (e.g., "Claude Agent", "Gemini CLI")

// thread_view.rs:13324
// // This provides better clarity about what refused the request

// thread_view.rs:13332
// // ACP agent - use the agent name (e.g., "Claude Agent", "Gemini CLI")

// thread_view.rs:13396
// // Zooming a diagram grows/shrinks its block; pause tail-following so the

// thread_view.rs:13397
// // viewport stays put instead of snapping back to the bottom. The list

// thread_view.rs:13398
// // resumes following on its own once the content returns to the bottom.

// thread_view.rs:13797
// // When auto-compaction is available (the model's context window is large

// thread_view.rs:13798
// // enough), the thread is compacted automatically before it reaches the

// thread_view.rs:13799
// // limit, so there's no need to warn the user. Models with a context

// thread_view.rs:13800
// // window that's too small can't be auto-compacted, so we fall back to

// thread_view.rs:13801
// // the normal warning.

// thread_view.rs:13851
// /// Returns the model to offer as a downgrade target when the current model

// thread_view.rs:13852
// /// requires data retention consent (e.g. Opus 4.8 for Fable).

// thread_view.rs:13920
// // Resume the failed turn only once the in-memory settings reflect

// thread_view.rs:13921
// // consent, otherwise the resent request would be rejected again.
