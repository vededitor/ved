// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepathlink

// Original production commentary retained verbatim from the pinned Rust source.
// Rust source line 25
/// How a path-like string gets matched against files by [`resolve_open_target`].

// Rust source line 28
/// Only exact matches (absolute, `cwd`-relative, or worktree-root-relative), so broken document links resolve to `None`.

// Rust source line 30
/// Additionally guess terminal-output paths: strip git diff `a/`/`b/` prefixes and scan worktrees for trailing path matches.

// Rust source line 112
/// Returns the byte offset just past the first unbalanced `(` in `text`, or

// Rust source line 113
/// `None` if all parentheses are balanced.

// Rust source line 410
// An inexact path must not resolve to an unrelated file sharing its trailing components.
