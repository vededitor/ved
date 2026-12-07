// SPDX-License-Identifier: GPL-3.0-or-later
module editorpersistence

// Original production comments; SQL statements are preserved in schema.v.

// Rust line 98
// Current schema shape using pseudo-rust syntax:

// Rust line 99
// editors(

// Rust line 100
//   item_id: usize,

// Rust line 101
//   workspace_id: usize,

// Rust line 102
//   path: Option<PathBuf>,

// Rust line 103
//   scroll_top_row: usize,

// Rust line 104
//   scroll_vertical_offset: f32,

// Rust line 105
//   scroll_horizontal_offset: f32,

// Rust line 106
//   contents: Option<String>,

// Rust line 107
//   language: Option<String>,

// Rust line 108
//   mtime_seconds: Option<i64>,

// Rust line 109
//   mtime_nanos: Option<i32>,

// Rust line 110
// )

// Rust line 111
//

// Rust line 112
// editor_selections(

// Rust line 113
//   item_id: usize,

// Rust line 114
//   editor_id: usize,

// Rust line 115
//   workspace_id: usize,

// Rust line 116
//   start: usize,

// Rust line 117
//   end: usize,

// Rust line 118
// )

// Rust line 119
//

// Rust line 120
// editor_folds(

// Rust line 121
//   item_id: usize,

// Rust line 122
//   editor_id: usize,

// Rust line 123
//   workspace_id: usize,

// Rust line 124
//   start: usize,

// Rust line 125
//   end: usize,

// Rust line 126
//   start_fingerprint: Option<String>,

// Rust line 127
//   end_fingerprint: Option<String>,

// Rust line 128
// )

// Rust line 148
// Since sqlite3 doesn't support ALTER COLUMN, we create a new

// Rust line 149
// table, move the data over, drop the old table, rename new table.

// Rust line 153
// <-- No longer "NOT NULL"

// Rust line 157
// New

// Rust line 158
// New

// Rust line 209
// File-level fold persistence: store folds by file path instead of editor_id.

// Rust line 210
// This allows folds to survive tab close and workspace cleanup.

// Rust line 211
// Follows the breakpoints pattern in workspace/src/persistence.rs.

// Rust line 235
// https://www.sqlite.org/limits.html

// Rust line 236
// > <..> the maximum value of a host parameter number is SQLITE_MAX_VARIABLE_NUMBER,

// Rust line 237
// > which defaults to <..> 32766 for SQLite versions after 3.32.0.

// Rust line 266
// Returns the scroll top row, and offset

// Rust line 387
// Clear existing folds for this file

// Rust line 392
// Insert each fold (matches breakpoints pattern)
