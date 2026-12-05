// SPDX-License-Identifier: GPL-3.0-or-later
// Complete original comment tokens retained alongside the translated logic.
module agentsandbox

// Rust source line 1
//! Agent-side glue for the [`sandbox`] crate.
// Rust source line 2
//!
// Rust source line 3
//! Centralizes the "should agent-run terminal commands be sandboxed for this
// Rust source line 4
//! process?" check so the system prompt, the terminal tool, and any other
// Rust source line 5
//! caller see the same answer (and so the `target_os` gate lives in one
// Rust source line 6
//! place instead of scattered across the agent crate).
// Rust source line 7
//!
// Rust source line 8
//! The current policy is: enabled iff the user has the `sandboxing` feature
// Rust source line 9
//! flag turned on, the project is local, the platform has an integration, and
// Rust source line 10
//! the user has not persistently allowed unsandboxed execution (the
// Rust source line 11
//! `allow_unsandboxed` sandbox setting). Setting `allow_unsandboxed`
// Rust source line 12
//! persistently turns sandboxing off for the model-facing surface entirely:
// Rust source line 13
//! the plain (non-sandboxed) `terminal` tool is exposed and the system prompt
// Rust source line 14
//! omits the sandbox section, since every command would run without a wrap
// Rust source line 15
//! anyway. The model-requested `unsandboxed: true` escape approved "once" or
// Rust source line 16
//! "for this thread" does NOT change the prompt/tool set — the sandboxed tool
// Rust source line 17
//! stays exposed and only the individual command runs without a wrap. See
// Rust source line 18
//! `sandboxing_enabled_for_project` and `ThreadSandboxGrants`.
// Rust source line 19
//!
// Rust source line 20
//! macOS (Seatbelt), Linux (Bubblewrap), and Windows (Process Security Environment)
// Rust source line 21
//! have real sandbox integrations; on platforms without one the per-command
// Rust source line 22
//! wrap is a no-op, so commands run with the agent's ambient permissions even
// Rust source line 23
//! when the flag is on.
// Rust source line 24
//!
// Rust source line 25
//! Naming note: this module is about agent terminal sandboxing specifically.
// Rust source line 26
//! Other agent operations (e.g. file edits) are gated separately.
// Rust source line 37
/// The directory subtrees the sandbox always grants write access to for a
// Rust source line 38
/// project: its worktree roots. This is the single source of truth shared by
// Rust source line 39
/// the terminal tool (which hands these to the sandbox as
// Rust source line 40
/// [`acp_thread::SandboxWrap::writable_paths`]) and the status UI (which lists
// Rust source line 41
/// them), so the two can't drift if the set ever changes.
// Rust source line 49
/// The candidate `.git` paths the sandbox protects for a project. Locating these
// Rust source line 50
/// requires Git knowledge the sandbox layer can't derive itself: a worktree's
// Rust source line 51
/// `.git`, a linked worktree's common dir (which lives outside the worktree),
// Rust source line 52
/// and every discovered repository's git/common dirs.
// Rust source line 59
// Protect `<worktree>/.git` even when it doesn't exist yet, so a command
// Rust source line 60
// can't `git init` and then write to the freshly created metadata.
// Rust source line 61
//
// Rust source line 62
// We don't gate this on the worktree's scanned root being a directory:
// Rust source line 63
// that state can be stale/pending, and for a *single-file* worktree
// Rust source line 64
// (e.g. `settings.json` opened on its own) this synthesizes
// Rust source line 65
// `settings.json/.git`, which can never exist. That impossible path is
// Rust source line 66
// resolved authoritatively at capture time — the real filesystem
// Rust source line 67
// reports `NotADirectory`, and `SandboxWrap::to_policy` skips a
// Rust source line 68
// protected path that can't exist — so it never reaches enforcement.
// Rust source line 87
/// What sandbox a thread applies to agent terminal commands, as one value the
// Rust source line 88
/// UI renders and enforcement builds from. "No sandbox" is its own variant
// Rust source line 89
/// rather than a maximally-permissive [`SandboxPolicy`] so that a wide-open but
// Rust source line 90
/// real sandbox (e.g. `allow_fs_write_all` + `allow_all_hosts`) stays
// Rust source line 91
/// distinguishable from running with no sandbox at all. The sandbox still
// Rust source line 92
/// enforces invariants such as read-only Git metadata, while unsandboxed commands
// Rust source line 93
/// run with ambient permissions.
// Rust source line 96
/// No OS sandbox is applied; commands run with ambient permissions.
// Rust source line 98
/// A sandbox is applied with this scope.
// Rust source line 103
/// Combine two layers (e.g. the persistent settings and this thread's
// Rust source line 104
/// grants).
// Rust source line 105
///
// Rust source line 106
/// This is treated as an allowlist - i.e. merging a sandbox that allows
// Rust source line 107
/// resource A with a sandbox that allows resource B creates a sandbox with
// Rust source line 108
/// access to both resource A and resource B.
// Rust source line 120
/// Whether no OS sandbox is applied.
// Rust source line 125
/// Attach the project's protected paths to a sandboxed layer. The settings
// Rust source line 126
/// and grants don't know the project's `.git` locations, so the caller
// Rust source line 127
/// computes them via [`sandbox_git_dirs`]. A no-op for `Unsandboxed`.
// Rust source line 132
// Capture each protected location (pinning its inode / canonical
// Rust source line 133
// path). A location that can't be captured is dropped — fail-closed.
// Rust source line 144
/// The sandbox the user's persistent settings establish for every thread, as a
// Rust source line 145
/// [`ThreadSandbox`]. The persistent `allow_unsandboxed` setting removes the
// Rust source line 146
/// sandbox entirely; otherwise the writable-path and host grants form its
// Rust source line 147
/// scope. The per-thread overrides come from [`ThreadSandboxGrants::thread_sandbox`].
// Rust source line 156
/// Translate the persistent "allow always" sandbox settings into the
// Rust source line 157
/// cross-platform [`SandboxPolicy`] used for display. This is the "from your
// Rust source line 158
/// settings" half of the sandbox status surface; the per-thread overrides come
// Rust source line 159
/// from [`ThreadSandboxGrants::to_policy`].
// Rust source line 170
// Route each grant through the verifying reopen (or a fresh capture
// Rust source line 171
// for legacy bare-string grants) so the enforced path is the one
// Rust source line 172
// vetted at approval time. A grant that fails to reopen is logged
// Rust source line 173
// and dropped (fail-closed) rather than silently swallowed, then the
// Rust source line 174
// survivors are reduced to a minimal cover on their canonical paths.
// Rust source line 205
/// Whether the sandboxed terminal can be exposed for this project.
// Rust source line 206
///
// Rust source line 207
/// The persistent `allow_unsandboxed` setting turns sandboxing off for the
// Rust source line 208
/// model-facing surface: when it's set we expose the plain `terminal` tool and
// Rust source line 209
/// omit the sandbox section from the system prompt, because every command would
// Rust source line 210
/// run without a wrap regardless. This is deliberately keyed off the
// Rust source line 211
/// *persistent* setting only. A model-requested `unsandboxed: true` escape that
// Rust source line 212
/// the user approves "once" or "for this thread" keeps the sandboxed tool and
// Rust source line 213
/// prompt in place, since the model is still operating in the sandbox model and
// Rust source line 214
/// only escaping individual commands (tracked in `ThreadSandboxGrants`).
// Rust source line 225
// Git Bash is not yet compatible with the native Windows sandbox.
// Rust source line 226
// Furthermore, packaged (MSIX) applications are not yet compatible either.
// Rust source line 227
// So, we avoid selecting Git Bash or MSIX versions of PowerShell when the
// Rust source line 228
// native Windows sandbox is enabled.
// Rust source line 242
/// The name of the shell [`terminal_shell`] picks, for the system prompt.
// Rust source line 251
/// Whether agent-run terminal commands should be wrapped in an OS-level
// Rust source line 252
/// sandbox for this process. See module docs for the policy.
// Rust source line 257
/// Whether sandboxing is *applicable* for this project at all — the feature is
// Rust source line 258
/// enabled, the project is local, and the platform has a sandbox integration —
// Rust source line 259
/// independent of the persistent `allow_unsandboxed` setting. Used by the UI to
// Rust source line 260
/// distinguish "sandboxing isn't relevant here" (don't show the indicator) from
// Rust source line 261
/// "sandboxing is available but turned off in settings" (show it, struck out).
// Rust source line 272
/// Network escalation requested for (or granted to) a sandboxed command.
// Rust source line 273
///
// Rust source line 274
/// Network access in the sandbox is allowlisted by hostname: by default
// Rust source line 275
/// commands have no outbound network, and an escalation lifts that for a
// Rust source line 276
/// specific set of hosts (or, as a broad escape hatch, every host). The host
// Rust source line 277
/// patterns are exact hostnames (`github.com`) or leading-`*.` subdomain
// Rust source line 278
/// wildcards (`*.npmjs.org`); they're validated when constructed so the
// Rust source line 279
/// variants here always hold well-formed patterns.
// Rust source line 282
/// No network escalation — the conversation's default (blocked) applies.
// Rust source line 285
/// Allow connections only to these host patterns.
// Rust source line 287
/// Allow connections to any host ("arbitrary network access").
// Rust source line 292
/// Whether this asks for any network access beyond the default (blocked).
// Rust source line 297
/// The host patterns this request names, or an empty slice for the
// Rust source line 298
/// `None`/`AnyHost` variants.
// Rust source line 307
/// A request for elevated sandbox permissions for a single terminal command.
// Rust source line 308
///
// Rust source line 309
/// Built from the model-controlled `terminal` tool input after the user has
// Rust source line 310
/// authorized the baseline command. All paths here have already been resolved
// Rust source line 311
/// to absolute, canonicalized paths by the caller — never raw, model-provided
// Rust source line 312
/// strings, and never the model-controlled working directory.
// Rust source line 315
/// Outbound network access requested for this command.
// Rust source line 318
/// Allow unrestricted filesystem writes (the broad escape hatch).
// Rust source line 320
/// Run the command fully outside the sandbox.
// Rust source line 322
/// Concrete paths the command needs to write to, each paired with the
// Rust source line 323
/// canonical target resolved at approval time. Each grants its whole
// Rust source line 324
/// subtree. These are never globs — write access is always a concrete path subtree
// Rust source line 329
/// Whether this request asks for anything beyond the default sandbox
// Rust source line 330
/// scope, and therefore needs user approval.
// Rust source line 339
/// In-memory record of the sandbox permissions the user approved "for the
// Rust source line 340
/// rest of the thread".
// Rust source line 341
///
// Rust source line 342
/// Lives on the `Thread` and is shared (via `Rc<RefCell<…>>`) with each tool
// Rust source line 343
/// call's event stream so a later command requesting an already-granted
// Rust source line 344
/// permission can skip the approval prompt. Persistent "allow always" grants
// Rust source line 345
/// are stored separately in [`SandboxPermissions`].
// Rust source line 348
/// Whether arbitrary-host network access has been granted for the thread.
// Rust source line 350
/// Host patterns granted network access for the thread. Each covers its
// Rust source line 351
/// whole subdomain space; redundant entries are pruned on insert.
// Rust source line 355
/// Whether the user approved running commands *without* a sandbox for the
// Rust source line 356
/// rest of the thread when the OS sandbox could not be created (the
// Rust source line 357
/// fallback prompt's "Allow for this thread"). Distinct from
// Rust source line 358
/// `unsandboxed`, which records a model-requested escape; this is a
// Rust source line 359
/// user-acknowledged degradation because the sandbox is unavailable.
// Rust source line 361
/// Paths granted write access for the thread, each paired with the canonical
// Rust source line 362
/// target resolved at approval time. Each covers its whole subtree; redundant
// Rust source line 363
/// children are pruned on insert (by canonical target).
// Rust source line 368
/// Whether the union of thread grants and persistent "allow always" grants
// Rust source line 369
/// covers everything `request` asks for, so the command can run without
// Rust source line 370
/// prompting again.
// Rust source line 371
///
// Rust source line 372
/// Network coverage uses host-pattern subsumption (`*.foo.com` covers
// Rust source line 373
/// `api.foo.com`); write coverage is pure subtree containment. Both are
// Rust source line 374
/// fully deterministic and never widen scope, because grants are concrete
// Rust source line 375
/// patterns/paths rather than globs.
// Rust source line 382
// The persistent `allow_unsandboxed` setting is intentionally not
// Rust source line 383
// consulted here: when it's set, sandboxing is removed from the
// Rust source line 384
// model-facing surface (the plain `terminal` tool is exposed
// Rust source line 385
// instead of the sandboxed one), so the model can't issue an
// Rust source line 386
// `unsandboxed: true` request at all. Only a "for this thread"
// Rust source line 387
// grant suppresses the re-prompt while the sandboxed tool is
// Rust source line 388
// active — see `sandboxing_enabled_for_project`.
// Rust source line 399
// A full-access write grant covers any concrete write request at the
// Rust source line 400
// authorization layer; protected paths are enforced by the sandbox.
// Rust source line 415
/// Whether the requested network escalation is already granted by the
// Rust source line 416
/// thread grants unioned with persistent "allow always" grants.
// Rust source line 437
/// Whether the user allowed running commands unsandboxed for the rest of
// Rust source line 438
/// the thread (the fallback prompt's "Allow for this thread"). Distinct
// Rust source line 439
/// from the persistent `allow_unsandboxed` setting.
// Rust source line 444
/// Whether the user approved running model-requested `unsandboxed: true`
// Rust source line 445
/// commands for the rest of the thread. Once granted, every command in the
// Rust source line 446
/// thread runs without a sandbox (the model can no longer scope access),
// Rust source line 447
/// mirroring the `sandbox_fallback` grant.
// Rust source line 452
/// Record that the user approved running commands unsandboxed for the rest
// Rust source line 453
/// of the thread when the sandbox can't be created. Only the Linux and
// Rust source line 454
/// Windows sandboxes can fail to create a sandbox, so this is gated to
// Rust source line 455
/// those platforms.
// Rust source line 461
/// The sandbox this thread's grants establish on top of the settings, as a
// Rust source line 462
/// [`ThreadSandbox`]. A standing "run unsandboxed" grant (a model-requested
// Rust source line 463
/// escape approved for the thread, or the sandbox-creation fallback) removes
// Rust source line 464
/// the sandbox entirely; otherwise the granted writable paths and hosts form
// Rust source line 465
/// its scope. This is the "overridden in this thread" half of the sandbox
// Rust source line 466
/// status surface; the persistent half comes from [`settings_thread_sandbox`].
// Rust source line 475
/// Translate the per-thread overrides into the cross-platform
// Rust source line 476
/// [`SandboxPolicy`] used for display. This is the "overridden in this
// Rust source line 477
/// thread" half of the sandbox status surface; the persistent half comes
// Rust source line 478
/// from [`settings_sandbox_policy`].
// Rust source line 489
// Route each grant through the verifying reopen (or a fresh
// Rust source line 490
// capture for legacy bare-string grants) so the enforced path is
// Rust source line 491
// the one vetted at approval time. A grant that fails to reopen
// Rust source line 492
// is logged and dropped (fail-closed) rather than silently
// Rust source line 493
// swallowed, then the survivors are reduced to a minimal cover
// Rust source line 494
// on their canonical paths.
// Rust source line 528
/// Serialize these grants for persistence in the thread's database row.
// Rust source line 529
/// Host patterns are written in canonical string form so they round-trip
// Rust source line 530
/// through [`HostPattern::parse`] on load.
// Rust source line 546
/// Rebuild thread grants from the persisted form. Host patterns that no
// Rust source line 547
/// longer parse (e.g. after a hand-edit) are dropped with a warning rather
// Rust source line 548
/// than failing the whole thread load.
// Rust source line 569
/// Record everything in `request` as granted for the rest of the thread,
// Rust source line 570
/// pruning entries that become redundant.
// Rust source line 588
/// Compute the effective sandbox permissions to enforce for a command: the
// Rust source line 589
/// union of persistent "allow always" grants, thread grants, and this
// Rust source line 590
/// specific command's request.
// Rust source line 591
///
// Rust source line 592
/// This is what makes standing grants "stick": every sandboxed command
// Rust source line 593
/// applies the accumulated grants, so the model can write to a previously
// Rust source line 594
/// approved path (or reach a previously approved host) without
// Rust source line 595
/// re-requesting it. Passing the current `request` in also covers "allow
// Rust source line 596
/// once" grants, which are enforced for this command without being recorded
// Rust source line 597
/// for the thread.
// Rust source line 641
/// Parse persisted host strings into patterns, dropping (and logging) any
// Rust source line 642
/// that fail to validate. Persisted strings are written in canonical form
// Rust source line 643
/// (see `persist_sandbox_always_permission`), so this normally succeeds; the
// Rust source line 644
/// filter is defensive against hand-edited settings.
// Rust source line 659
/// Insert `granted` into a write-grant set, keeping it minimal by comparing each
// Rust source line 660
/// entry's canonical (resolved) target. Mirrors [`util::paths::insert_subtree`]:
// Rust source line 661
/// skip the new grant if an existing entry's canonical is an ancestor-or-equal
// Rust source line 662
/// of it, and prune existing entries whose canonical descends from the new one.
// Rust source line 679
/// Insert `pattern` into a host-pattern set, keeping it minimal: skip it if an
// Rust source line 680
/// existing entry already subsumes it, and drop existing entries it subsumes.
// Rust source line 681
/// The host-pattern analogue of [`util::paths::insert_subtree`].
