// SPDX-License-Identifier: GPL-3.0-or-later
module documentsymbols

// Exact production Rust comment-token ledger.
// Rust line 20
/// Returns all document outline items for a buffer, using LSP or
// Rust line 21
/// tree-sitter based on the `document_symbols` setting.
// Rust line 22
/// External consumers (outline modal, outline panel, breadcrumbs) should use this.
// Rust line 61
/// Whether the buffer at `cursor` has LSP document symbols enabled.
// Rust line 77
/// Filters editor-local LSP document symbols to the ancestor chain
// Rust line 78
/// containing `cursor`. Never triggers an LSP request.
// Rust line 142
/// Fetches document symbols from the LSP for buffers that have the setting
// Rust line 143
/// enabled. Called from `update_lsp_data` on edits, server events, etc.
// Rust line 144
/// When the fetch completes, stores results in `self.lsp_document_symbols`
// Rust line 145
/// and triggers `refresh_outline_symbols_at_cursor` so breadcrumbs pick up the new data.
// Rust line 248
/// Finds where the symbol name appears in the buffer and returns combined
// Rust line 249
/// (tree-sitter + semantic token) highlights for those positions.
// Rust line 250
///
// Rust line 251
/// First tries to find the name verbatim near the selection range so that
// Rust line 252
/// complex names (`impl Trait for Type`) get full highlighting. Falls back
// Rust line 253
/// to word-by-word matching for cases like `impl<T> Trait<T> for Type`
// Rust line 254
/// where the LSP name doesn't appear verbatim in the buffer.
