// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module editfiletool

// edit_file_tool.rs:L24:C001
// /// This is a tool for applying edits to an existing file.

// edit_file_tool.rs:L25:C002
// ///

// edit_file_tool.rs:L26:C003
// /// Before using this tool, use the `read_file` tool to understand the file's contents and context.

// edit_file_tool.rs:L27:C004
// /// To create a new file or overwrite an existing one with completely new contents, use the `write_file` tool instead.

// edit_file_tool.rs:L28:C005
// ///

// edit_file_tool.rs:L29:C006
// /// The only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.

// edit_file_tool.rs:L30:C007
// ///

// edit_file_tool.rs:L31:C008
// /// `read_file` prefixes each line of its output with a line number right-aligned in a

// edit_file_tool.rs:L32:C009
// /// 6-character field followed by a single tab, then the line's actual content. When you

// edit_file_tool.rs:L33:C010
// /// derive `old_text` or `new_text` from that output, strip this prefix and keep only what

// edit_file_tool.rs:L34:C011
// /// comes after the tab, preserving the original indentation (tabs and spaces) exactly.

// edit_file_tool.rs:L35:C012
// /// Never include any part of the line number prefix in `old_text` or `new_text`.

// edit_file_tool.rs:L38:C013
// /// The full path of the file to edit in the project.

// edit_file_tool.rs:L39:C014
// ///

// edit_file_tool.rs:L40:C015
// /// WARNING: When specifying which file path need changing, you MUST start each path with one of the project's root directories, unless it's a global agent skill under `~/.agents/skills`.

// edit_file_tool.rs:L41:C016
// ///

// edit_file_tool.rs:L42:C017
// /// The following examples assume we have two root directories in the project:

// edit_file_tool.rs:L43:C018
// /// - /a/b/backend

// edit_file_tool.rs:L44:C019
// /// - /c/d/frontend

// edit_file_tool.rs:L45:C020
// ///

// edit_file_tool.rs:L46:C021
// /// <example>

// edit_file_tool.rs:L47:C022
// /// `backend/src/main.rs`

// edit_file_tool.rs:L48:C023
// ///

// edit_file_tool.rs:L49:C024
// /// Notice how the file path starts with `backend`. Without that, the path would be ambiguous and the call would fail!

// edit_file_tool.rs:L50:C025
// /// </example>

// edit_file_tool.rs:L51:C026
// ///

// edit_file_tool.rs:L52:C027
// /// <example>

// edit_file_tool.rs:L53:C028
// /// `frontend/db.js`

// edit_file_tool.rs:L54:C029
// /// </example>

// edit_file_tool.rs:L55:C030
// ///

// edit_file_tool.rs:L56:C031
// /// <example>

// edit_file_tool.rs:L57:C032
// /// To edit a global agent skill file, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill/SKILL.md`.

// edit_file_tool.rs:L58:C033
// /// </example>

// edit_file_tool.rs:L61:C034
// /// List of edit operations to apply sequentially.

// edit_file_tool.rs:L62:C035
// /// Each edit finds `old_text` in the file and replaces it with `new_text`.
