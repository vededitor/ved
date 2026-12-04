// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comment tokens from the pinned Rust production source.
module greptool

// Rust source line 27
/// Searches the contents of files in the project with a regular expression
// Rust source line 28
///
// Rust source line 29
/// - Prefer this tool to path search when searching for symbols in the project, because you won't need to guess what path it's in.
// Rust source line 30
/// - Supports full regex syntax (eg. "log.*Error", "function\\s+\\w+", etc.)
// Rust source line 31
/// - Pass an `include_pattern` if you know how to narrow your search on the files system
// Rust source line 32
/// - Never use this tool to search for paths. Only search file contents with this tool.
// Rust source line 33
/// - Use this tool when you need to find files containing specific patterns
// Rust source line 34
/// - Results are paginated with 20 matches per page. Use the optional 'offset' parameter to request subsequent pages.
// Rust source line 35
/// - DO NOT use HTML entities solely to escape characters in the tool parameters.
// Rust source line 37
// Reject unknown fields so that a mistyped scoping parameter (e.g. `path`) fails loudly instead
// Rust source line 38
// of being silently dropped, which would widen the search to the whole project.
// Rust source line 41
/// A regex pattern to search for in the entire project. Note that the regex will be parsed by the Rust `regex` crate.
// Rust source line 42
///
// Rust source line 43
/// Do NOT specify a path here! This will only be matched against the code **content**.
// Rust source line 45
/// A glob pattern for the paths of files to include in the search.
// Rust source line 46
/// Supports standard glob patterns like "**/*.rs" or "frontend/src/**/*.ts".
// Rust source line 47
/// If omitted, all files in the project will be searched.
// Rust source line 48
///
// Rust source line 49
/// The glob pattern is matched against the full path including the project root directory.
// Rust source line 50
///
// Rust source line 51
/// <example>
// Rust source line 52
/// If the project has the following root directories:
// Rust source line 53
///
// Rust source line 54
/// - /a/b/backend
// Rust source line 55
/// - /c/d/frontend
// Rust source line 56
///
// Rust source line 57
/// Use "backend/**/*.rs" to search only Rust files in the backend root directory.
// Rust source line 58
/// Use "frontend/src/**/*.ts" to search TypeScript files only in the frontend root directory (sub-directory "src").
// Rust source line 59
/// Use "**/*.rs" to search Rust files across all root directories.
// Rust source line 60
/// </example>
// Rust source line 62
/// Optional starting position for paginated results (0-based).
// Rust source line 63
/// When not provided, starts from the beginning.
// Rust source line 66
/// Whether the regex is case-sensitive. Defaults to false (case-insensitive).
// Rust source line 69
/// The syntax-ancestor prefix includes its first line and up to this many following lines.
// Rust source line 70
/// Defaults to 10.
// Rust source line 71
/// 0 permits only the first line.
// Rust source line 72
/// If this prefix does not contain all matched lines, or no syntax ancestor is available, use context_lines instead.
// Rust source line 75
/// The number of lines to include before and after the matched lines in fallback context.
// Rust source line 76
/// Defaults to 2.
// Rust source line 77
/// Used only when no syntax ancestor is available or its capped prefix does not contain all matched lines.
// Rust source line 83
/// Which page of search results this is.
// Rust source line 163
// Exclude global file_scan_exclusions and private_files settings
// Rust source line 183
// Always match file include pattern against *full project paths* that start with a project root.
// Rust source line 194
// Keep the search alive for the duration of result iteration. Dropping this task is the
// Rust source line 195
// cancellation mechanism; we intentionally do not detach it.
// Rust source line 246
// Check if this file should be excluded based on its worktree settings
// Rust source line 307
// We'd already found a full page of matches, and we just found one more.
// Rust source line 361
// ACP numbers lines from 1.
// Rust source line 366
// Use a fence longer than any backtick run in the snippet so
// Rust source line 367
// matches containing code fences don't break the rendering.
