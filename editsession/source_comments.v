// SPDX-License-Identifier: GPL-3.0-or-later
module editsession

// Complete source-comment archive; behavioral comments also accompany the V logic.

// Source line 32
/// Operating mode used internally by `EditSession`/`Pipeline` to choose between

// Source line 33
/// applying granular edits (the `edit_file` tool) or replacing/creating the

// Source line 34
/// entire file content (the `write_file` tool).

// Source line 41
/// A single edit operation that replaces old text with new text

// Source line 42
/// Properly escape all text fields as valid JSON strings.

// Source line 43
/// Remember to escape special characters like newlines (`\n`) and quotes (`"`) in JSON strings.

// Source line 46
/// The exact text to find in the file. This will be matched using fuzzy matching

// Source line 47
/// to handle minor differences in whitespace or formatting.

// Source line 48
///

// Source line 49
/// Be minimal with replacements:

// Source line 50
/// - For unique lines, include only those lines

// Source line 51
/// - For non-unique lines, include enough context to identify them

// Source line 53
/// The text to replace it with

// Source line 357
/// The destination of an edit session, identified by its absolute path on

// Source line 358
/// disk. `project_path` is `Some` for files that live inside one of the

// Source line 359
/// project's worktrees (i.e. that the standard project-path machinery can

// Source line 360
/// resolve), and `None` for global skill files reached through the

// Source line 361
/// `~/.agents/skills` allowlist.

// Source line 529
// ACP numbers lines from 1.

// Source line 547
// An exact range may start mid-line, where the retained prefix already

// Source line 548
// provides the first replacement line's indentation.

// Source line 553
// Query row 0 is excluded: its delta is `first_line_delta`,

// Source line 554
// which intentionally differs when the model stripped the

// Source line 555
// first line's indentation.

// Source line 1007
/// Edits a buffer and reports the edit to the action log in the same effect

// Source line 1008
/// cycle. This ensures the action log's subscription handler sees the version

// Source line 1009
/// already updated by `buffer_edited`, so it does not misattribute the agent's

// Source line 1010
/// edit as a user edit.

// Source line 1061
/// Prompts the user about how to handle a dirty buffer that the agent

// Source line 1062
/// wants to edit (`EditSessionMode::Edit`) or overwrite

// Source line 1063
/// (`EditSessionMode::Write`), and performs the chosen action so the

// Source line 1064
/// edit session can proceed (or returns `Err` to cancel).

// Source line 1065
///

// Source line 1066
/// If the user resolves the dirty state externally (e.g. cmd-s or

// Source line 1067
/// reload) while the prompt is visible, the prompt is dismissed

// Source line 1068
/// automatically.

// Source line 1160
/// Mirrors [`resolve_path`]'s pre-auth validation for the global-skill

// Source line 1161
/// branch: returns `Ok(Some(abs_path))` if the path lives under

// Source line 1162
/// `~/.agents/skills` and is in a valid state for the requested mode,

// Source line 1163
/// `Ok(None)` if the path isn't a global skill at all (so the caller should

// Source line 1164
/// fall through to project-path resolution), or `Err(message)` if the path

// Source line 1165
/// is a global skill but can't be used (missing in Edit mode, parent

// Source line 1166
/// missing in Write mode, etc.).

// Source line 1167
///

// Source line 1168
/// Errors returned from here surface to the model as tool-result errors

// Source line 1169
/// without prompting the user — same contract as [`resolve_path`]. The

// Source line 1170
/// idea is that "file doesn't exist" or "parent isn't a directory" are

// Source line 1171
/// model mistakes, not decisions the user should be asked to approve.

// Source line 1204
// The skills are on a machine whose path style may differ

// Source line 1205
// from this one's, so the parent isn't `Path::parent`.
