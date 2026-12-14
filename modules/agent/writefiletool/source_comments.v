// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments indexed by pinned Rust source line.
module writefiletool

// source line 20
/// This is a tool for creating a new file or overwriting an existing file with completely new contents.
// source line 21
///
// source line 22
/// To make granular edits to an existing file, prefer the `edit_file` tool instead.
// source line 23
///
// source line 24
/// Before using this tool, verify the directory path is correct (only applicable when creating new files). Use the `list_directory` tool to verify the parent directory exists and is the correct location
// source line 25
///
// source line 26
/// The only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.
// source line 29
/// The full path of the file to create or overwrite in the project.
// source line 30
///
// source line 31
/// WARNING: When specifying which file path need changing, you MUST start each path with one of the project's root directories, unless it's a global agent skill under `~/.agents/skills`.
// source line 32
///
// source line 33
/// The following examples assume we have two root directories in the project:
// source line 34
/// - /a/b/backend
// source line 35
/// - /c/d/frontend
// source line 36
///
// source line 37
/// <example>
// source line 38
/// `backend/src/main.rs`
// source line 39
///
// source line 40
/// Notice how the file path starts with `backend`. Without that, the path would be ambiguous and the call would fail!
// source line 41
/// </example>
// source line 42
///
// source line 43
/// <example>
// source line 44
/// `frontend/db.js`
// source line 45
/// </example>
// source line 46
///
// source line 47
/// <example>
// source line 48
/// To create or overwrite a global agent skill file, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill/SKILL.md`.
// source line 49
/// </example>
// source line 52
/// The entire content for the file.
