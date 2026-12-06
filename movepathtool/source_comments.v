// SPDX-License-Identifier: GPL-3.0-or-later
module movepathtool

// Rust line 24
/// Moves or rename a file or directory in the project, and returns confirmation that the move succeeded.

// Rust line 25
///

// Rust line 26
/// If the source and destination directories are the same, but the filename is different, this performs a rename. Otherwise, it performs a move.

// Rust line 27
///

// Rust line 28
/// This tool should be used when it's desirable to move or rename a file or directory without changing its contents at all.

// Rust line 29
/// The only supported paths outside the project are descendants of `~/.agents/skills`, for global agent skills.

// Rust line 32
/// The source path of the file or directory to move/rename.

// Rust line 33
///

// Rust line 34
/// <example>

// Rust line 35
/// If the project has the following files:

// Rust line 36
///

// Rust line 37
/// - directory1/a/something.txt

// Rust line 38
/// - directory2/a/things.txt

// Rust line 39
/// - directory3/a/other.txt

// Rust line 40
///

// Rust line 41
/// You can move the first file by providing a source_path of "directory1/a/something.txt"

// Rust line 42
/// </example>

// Rust line 45
/// The destination path where the file or directory should be moved/renamed to.

// Rust line 46
/// If the paths are the same except for the filename, then this will be a rename.

// Rust line 47
///

// Rust line 48
/// <example>

// Rust line 49
/// To move "directory1/a/something.txt" to "directory2/b/renamed.txt",

// Rust line 50
/// provide a destination_path of "directory2/b/renamed.txt"

// Rust line 51
/// </example>

// Rust line 178
// Symlink escape authorization replaces (rather than supplements)

// Rust line 179
// the normal tool-permission prompt. The symlink prompt already

// Rust line 180
// requires explicit user approval with the canonical target shown,

// Rust line 181
// which is strictly more security-relevant than a generic confirm.

// Rust line 211
// A global skill path is resolved again where the operation is

// Rust line 212
// applied, so it's passed as the agent wrote it.
