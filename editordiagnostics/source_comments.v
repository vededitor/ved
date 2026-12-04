// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comment ledger for the pinned diagnostics.rs source.
module editordiagnostics

// Rust line 123
/// Attempts to expand the diagnostic at the current cursor position,

// Rust line 124
/// updating the cursor position to the diagnostic's start point.

// Rust line 125
///

// Rust line 126
/// In case there's no diagnostic at the current cursor position, this will

// Rust line 127
/// fallback to finding the next or previous diagnostic instead, depending

// Rust line 128
/// on the provided `direction`.

// Rust line 270
/// Disable inline diagnostics rendering for this editor.

// Rust line 425
// Ensure that, even if there's no global renderer set, we still use

// Rust line 426
// an empty set of blocks, such that we can record the active group

// Rust line 427
// below instead of bailing out.

// Rust line 579
// `ActiveDiagnostic::All` is a special mode where editor's diagnostics are managed by the external view,

// Rust line 580
// skip any LSP updates for it.
