// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment ledger for pinned Zed tool_permissions.rs.
// Executable V comments are adapted inline; source tokens below are verbatim.
module agenttoolpermissions

// Rust source line 24
/// Result of resolving a path within the project with symlink safety checks.

// Rust source line 25
///

// Rust source line 26
/// See [`resolve_project_path`].

// Rust source line 29
/// The path resolves to a location safely within the project boundaries.

// Rust source line 31
/// The path resolves through a symlink to a location outside the project.

// Rust source line 32
/// Agent tools should prompt the user before proceeding with access.

// Rust source line 34
/// The project-relative path (before symlink resolution).

// Rust source line 36
/// The canonical (real) filesystem path the symlink points to.

// Rust source line 41
/// Asynchronously canonicalizes the absolute paths of all worktrees in a

// Rust source line 42
/// project using the provided `Fs`. The returned paths can be passed to

// Rust source line 43
/// [`resolve_project_path`] and related helpers so that they don't need to

// Rust source line 44
/// perform blocking filesystem I/O themselves.

// Rust source line 73
/// The kind for a path that resolved into the project's global skills. Only

// Rust source line 74
/// the machine the skills are on can resolve a path into them, so

// Rust source line 75
/// [`sensitive_settings_kind`], which looks on this machine, can miss a remote

// Rust source line 76
/// one.

// Rust source line 83
/// Returns the kind of sensitive settings or agent skills location this path targets, if any:

// Rust source line 84
/// either inside a `.zed/` local-settings directory, inside `.agents/skills/`, or inside

// Rust source line 85
/// the global config dir.

// Rust source line 86
///

// Rust source line 87
/// `canonical_worktree_roots` should be the result of

// Rust source line 88
/// [`canonicalize_worktree_roots`]; it's used to re-check the local

// Rust source line 89
/// `.zed/` and `.agents/skills/` protections against the canonical form

// Rust source line 90
/// of `path`, which catches two classes of bypass that the raw-component

// Rust source line 91
/// scan misses:

// Rust source line 92
///

// Rust source line 93
///   1. `..` traversal, e.g. `.agents/foo/../skills/SKILL.md`. The raw

// Rust source line 94
///      components are `[.agents, foo, .., skills, SKILL.md]`, so the

// Rust source line 95
///      consecutive-pair match in [`is_agents_skills_path`] fails.

// Rust source line 96
///   2. Intra-project symlinks, e.g. a symlink `safe -> .zed` followed

// Rust source line 97
///      by `safe/settings.json`. `resolve_project_path` correctly classes

// Rust source line 98
///      this as *not* a symlink escape (it stays inside the project), so

// Rust source line 99
///      the raw-path check is our only line of defense and it doesn't see

// Rust source line 100
///      `.zed` either.

// Rust source line 101
///

// Rust source line 102
/// After canonicalizing we strip the matching worktree root before

// Rust source line 103
/// re-scanning components, so that a worktree literally rooted at a path

// Rust source line 104
/// like `~/projects/.zed/foo` doesn't classify every file inside it as

// Rust source line 105
/// `.zed/` local-settings — only files that have `.zed` (or

// Rust source line 106
/// `.agents/skills`) inside the worktree are flagged.

// Rust source line 114
// Fast path: scan the raw path components before any I/O. Covers the

// Rust source line 115
// common case where the agent passes a path that literally contains

// Rust source line 116
// `.zed/` or `.agents/skills/`.

// Rust source line 128
// Re-check the local protections against the canonical path,

// Rust source line 129
// restricted to within the project's worktrees, to catch `..`

// Rust source line 130
// and intra-project-symlink bypasses (see doc comment above).

// Rust source line 145
// The canonical path can only live inside one worktree, so

// Rust source line 146
// stop after the first match.

// Rust source line 168
/// Resolves a path within the project, checking for symlink escapes.

// Rust source line 169
///

// Rust source line 170
/// This is the primary entry point for agent tools that need to resolve a

// Rust source line 171
/// user-provided path string into a validated `ProjectPath`. It combines

// Rust source line 172
/// path lookup (`find_project_path`) with symlink safety verification.

// Rust source line 173
///

// Rust source line 174
/// `canonical_worktree_roots` should be obtained from

// Rust source line 175
/// [`canonicalize_worktree_roots`] before calling this function so that no

// Rust source line 176
/// blocking I/O is needed here.

// Rust source line 177
///

// Rust source line 178
/// # Returns

// Rust source line 179
///

// Rust source line 180
/// - `Ok(ResolvedProjectPath::Safe(project_path))` — the path resolves to a

// Rust source line 181
///   location within the project boundaries.

// Rust source line 182
/// - `Ok(ResolvedProjectPath::SymlinkEscape { .. })` — the path resolves

// Rust source line 183
///   through a symlink to a location outside the project. Agent tools should

// Rust source line 184
///   prompt the user before proceeding.

// Rust source line 185
/// - `Err(..)` — the path could not be found in the project or could not be

// Rust source line 186
///   verified. The error message is suitable for returning to the model.

// Rust source line 203
// Fast path: if the entry exists in the snapshot and is not marked

// Rust source line 204
// external, we know it's safe (the background scanner already verified).

// Rust source line 210
// Entry is external (set by the worktree scanner when a symlink's

// Rust source line 211
// canonical target is outside the worktree root). Return the

// Rust source line 212
// canonical path if the entry has one, otherwise fall through to

// Rust source line 213
// filesystem-level canonicalization.

// Rust source line 226
// For missing/create-mode paths (or external descendants without their own

// Rust source line 227
// canonical_path), resolve symlink safety through snapshot metadata rather

// Rust source line 228
// than std::fs canonicalization. This keeps behavior correct for non-local

// Rust source line 229
// worktrees and in-memory fs backends.

// Rust source line 269
/// Prompts the user for permission when a path resolves through a symlink to a

// Rust source line 270
/// location outside the project. This check is an additional gate after

// Rust source line 271
/// settings-based deny decisions: even if a tool is configured as "always allow,"

// Rust source line 272
/// a symlink escape still requires explicit user approval.

// Rust source line 317
/// Creates a single authorization prompt for multiple symlink escapes.

// Rust source line 318
/// Each escape is a `(display_path, canonical_target)` pair.

// Rust source line 319
///

// Rust source line 320
/// Accepts `&[(&str, PathBuf)]` to match the natural return type of

// Rust source line 321
/// [`detect_symlink_escape`], avoiding intermediate owned-to-borrowed

// Rust source line 322
/// conversions at call sites.

// Rust source line 353
/// Collects symlink escape info for a path without creating an authorization task.

// Rust source line 354
/// Returns `Some((display_path, canonical_target))` if the path escapes via symlink.

// Rust source line 369
/// Collects symlink escape info for two paths (source and destination) and

// Rust source line 370
/// returns any escapes found. This deduplicates the common pattern used by

// Rust source line 371
/// tools that operate on two paths (copy, move).

// Rust source line 372
///

// Rust source line 373
/// Returns a `Vec` of `(display_path, canonical_target)` pairs for paths

// Rust source line 374
/// that escape the project via symlink. The returned vec borrows the display

// Rust source line 375
/// paths from the input strings.

// Rust source line 396
/// Checks authorization for file edits, handling symlink escapes and

// Rust source line 397
/// sensitive settings paths.

// Rust source line 398
///

// Rust source line 399
/// # Authorization precedence

// Rust source line 400
///

// Rust source line 401
/// When a symlink escape is detected, the symlink authorization prompt

// Rust source line 402
/// *replaces* (rather than supplements) the normal tool-permission prompt.

// Rust source line 403
/// This is intentional: the symlink prompt already requires explicit user

// Rust source line 404
/// approval and displays the canonical target, which provides strictly more

// Rust source line 405
/// security-relevant information than the generic tool confirmation. Requiring

// Rust source line 406
/// two sequential prompts for the same operation would degrade UX without

// Rust source line 407
/// meaningfully improving security, since the user must already approve the

// Rust source line 408
/// more specific symlink-escape prompt.

// Rust source line 409
///

// Rust source line 410
/// # Edits inside the project

// Rust source line 411
///

// Rust source line 412
/// A `confirm` default deliberately doesn't prompt for edits inside the

// Rust source line 413
/// project, because those are reviewed after the fact. An `always_confirm`

// Rust source line 414
/// pattern is an explicit request to prompt for a path, so it prompts inside

// Rust source line 415
/// the project too.

// Rust source line 440
// The raw-path sensitivity checks are synchronous (pure path inspection).

// Rust source line 441
// We still have to spawn anyway to resolve symlink escapes against the

// Rust source line 442
// worktree, but we can short-circuit straight to the appropriate

// Rust source line 443
// SensitiveSettingsKind on these fast paths and skip the async

// Rust source line 444
// `sensitive_settings_kind` canonicalization step below.

// Rust source line 452
// Resolve the path and check for symlink escapes.

// Rust source line 481
// Create-mode paths may not resolve yet, so also inspect the parent path

// Rust source line 482
// for symlink escapes before applying settings-based allow decisions.

// Rust source line 509
// Check sensitive settings asynchronously. Short-circuit on the

// Rust source line 510
// raw-path fast paths to skip the canonicalization in

// Rust source line 511
// `sensitive_settings_kind`; the slow path still runs for paths

// Rust source line 512
// that don't trivially look sensitive, so `..` traversal and

// Rust source line 513
// intra-project-symlink bypasses are still caught there.

// Rust source line 579
// Settings are not consulted again here because they are only

// Rust source line 580
// evaluated against the raw path, which can miss a pattern that

// Rust source line 581
// matched the normalized one.

// Rust source line 609
/// The user's choice when prompted about how to handle unsaved changes

// Rust source line 610
/// in a buffer that the agent wants to edit or overwrite.

// Rust source line 613
/// Save the buffer's pending edits to disk, then proceed.

// Rust source line 614
/// (Edit-mode prompt only.)

// Rust source line 616
/// Discard the buffer's pending edits (reload from disk), then proceed.

// Rust source line 618
/// Keep the buffer's pending edits and cancel the agent's operation.

// Rust source line 619
/// (Overwrite-mode prompt only.)

// Rust source line 623
/// Which prompt to show when the agent encounters a dirty buffer.

// Rust source line 626
/// The agent wants to apply targeted edits on top of the current

// Rust source line 627
/// content. Offers Save (persist edits, then edit on top) vs Discard

// Rust source line 628
/// (revert to disk, then edit).

// Rust source line 630
/// The agent wants to overwrite the file's entire contents. Offers

// Rust source line 631
/// Keep (cancel the overwrite to preserve the user's work) vs

// Rust source line 632
/// Discard (reload from disk and let the agent overwrite).

// Rust source line 636
/// Prompts the user about how to handle a dirty buffer that the agent

// Rust source line 637
/// wants to edit or overwrite. Returns the chosen action; the caller is

// Rust source line 638
/// responsible for actually performing the corresponding side effect

// Rust source line 639
/// (save / reload / cancel) before continuing.
