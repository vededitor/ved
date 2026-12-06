// SPDX-License-Identifier: GPL-3.0-or-later
module copypathtool

// Rust line 22
/// Copies a file or directory in the project, and returns confirmation that the copy succeeded.

// Rust line 23
/// Directory contents will be copied recursively.

// Rust line 24
///

// Rust line 25
/// This tool should be used when it's desirable to create a copy of a file or directory without modifying the original.

// Rust line 26
/// It's much more efficient than doing this by separately reading and then writing the file or directory's contents, so this tool should be preferred over that approach whenever copying is the goal.

// Rust line 27
/// The only supported paths outside the project are descendants of `~/.agents/skills`, for global agent skills.

// Rust line 30
/// The source path of the file or directory to copy.

// Rust line 31
/// If a directory is specified, its contents will be copied recursively.

// Rust line 32
///

// Rust line 33
/// <example>

// Rust line 34
/// If the project has the following files:

// Rust line 35
///

// Rust line 36
/// - directory1/a/something.txt

// Rust line 37
/// - directory2/a/things.txt

// Rust line 38
/// - directory3/a/other.txt

// Rust line 39
///

// Rust line 40
/// You can copy the first file by providing a source_path of "directory1/a/something.txt"

// Rust line 41
/// </example>

// Rust line 43
/// The destination path where the file or directory should be copied to.

// Rust line 44
///

// Rust line 45
/// <example>

// Rust line 46
/// To copy "directory1/a/something.txt" to "directory2/b/copy.txt", provide a destination_path of "directory2/b/copy.txt"

// Rust line 47
/// </example>

// Rust line 146
// Symlink escape authorization replaces (rather than supplements)

// Rust line 147
// the normal tool-permission prompt. The symlink prompt already

// Rust line 148
// requires explicit user approval with the canonical target shown,

// Rust line 149
// which is strictly more security-relevant than a generic confirm.

// Rust line 179
// A global skill path is resolved again where the operation is

// Rust line 180
// applied, so it's passed as the agent wrote it.
