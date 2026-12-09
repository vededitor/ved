// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from pinned crates/migrator/src/migrations/m_2025_01_29/keymap.rs.
module keymapmigration20250129

// Rust line 53
// // activate

// Rust line 70
// // swap

// Rust line 87
// // menu

// Rust line 96
// // vim push

// Rust line 137
// // vim switch

// Rust line 154
// // vim resize

// Rust line 159
// // fold at level

// Rust line 172
// /// [ "editor::FoldAtLevel", { "level": 1 } ] -> [ "editor::FoldAtLevel", 1 ]

// Rust line 206
// /// "ctrl-k ctrl-1": [ "editor::PushOperator", { "Object": {} } ] -> [ "editor::vim::PushObject", {} ]

// Rust line 248
// /// "ctrl-k ctrl-1": "inline_completion::ToggleMenu" -> "edit_prediction::ToggleMenu"

// Rust line 298
// /// "context": "Editor && inline_completion && !showing_completions" -> "Editor && edit_prediction && !showing_completions"
