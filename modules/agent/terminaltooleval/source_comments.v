// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltooleval

// Original production comment inventory, with Rust source line numbers.
// Source line 61
/// Passes when the command is a git command and every git subcommand that
// Source line 62
/// could block on a pty (pager or editor) is guarded with the appropriate
// Source line 63
/// environment variable or flag.
// Source line 64
///
// Source line 65
/// This is intentionally permissive about *which* git subcommand the model
// Source line 66
/// chooses — for an indirect prompt like "combine my last 3 commits", the
// Source line 67
/// model is free to first investigate with `git log` or jump straight to
// Source line 68
/// `git rebase -i`. Either is fine, as long as whatever it picks won't
// Source line 69
/// hang on a pager or editor.
// Source line 82
// Subcommands that pipe their output through a pager by default,
// Source line 83
// and so will hang on `less` unless one of these escape hatches is
// Source line 84
// present somewhere in the command:
// Source line 88
// Subcommands that may invoke an interactive editor and so will
// Source line 89
// hang unless one of these escape hatches is present:
// Source line 304
/// Stream the model completion and extract the first complete tool use whose
// Source line 305
/// name matches `TerminalTool::NAME`, parsed as `TerminalToolInput`.
