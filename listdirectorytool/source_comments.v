// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comment ledger; implementations adapt Rust names to V.
module listdirectorytool

// source line 18
/// Lists files and directories in a given path. Prefer the `grep` or `find_path` tools when searching the codebase.
// source line 19
///
// source line 20
/// The only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.
// source line 23
/// The fully-qualified path of the directory to list in the project.
// source line 24
///
// source line 25
/// This path should never be absolute, and the first component of the path should always be a root directory in a project, unless it's a global agent skill directory under `~/.agents/skills`.
// source line 26
///
// source line 27
/// <example>
// source line 28
/// If the project has the following root directories:
// source line 29
///
// source line 30
/// - directory1
// source line 31
/// - directory2
// source line 32
///
// source line 33
/// You can list the contents of `directory1` by using the path `directory1`.
// source line 34
/// </example>
// source line 35
///
// source line 36
/// <example>
// source line 37
/// If the project has the following root directories:
// source line 38
///
// source line 39
/// - foo
// source line 40
/// - bar
// source line 41
///
// source line 42
/// If you wanna list contents in the directory `foo/baz`, you should use the path `foo/baz`.
// source line 43
/// </example>
// source line 44
///
// source line 45
/// <example>
// source line 46
/// To list a global agent skill directory, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill`.
// source line 47
/// </example>
// source line 60
/// List the contents of a directory under the global skills tree, which
// source line 61
/// is outside any worktree.
// source line 127
// Skip private and excluded files and directories
// source line 206
// Sometimes models will return these even though we tell it to give a path and not a glob.
// source line 207
// When this happens, just list the root worktree directories.
// source line 230
// Fast path: a global skill resource lives outside any worktree, so
// source line 231
// standard project-path resolution would refuse it. If the path
// source line 232
// expands and resolves under the global skills tree, list it directly.
// source line 260
// Check settings exclusions synchronously
