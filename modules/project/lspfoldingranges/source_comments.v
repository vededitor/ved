// SPDX-License-Identifier: GPL-3.0-or-later
module lspfoldingranges

// Exact production comments from crates/project/src/lsp_store/folding_ranges.rs.

// Rust line 98
/// Returns a task that resolves to the folding ranges for the given buffer.

// Rust line 99
///

// Rust line 100
/// Caches results per buffer version so repeated calls for the same version

// Rust line 101
/// return immediately. Deduplicates concurrent in-flight requests.
