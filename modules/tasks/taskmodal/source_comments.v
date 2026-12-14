// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments from the pinned Rust source.
module taskmodal

// Rust source line 25
/// A modal used to spawn new tasks.

// Rust source line 40
/// Task template amendments to do before resolving the context.

// Rust source line 43
/// See [`RevealTarget`].

// Rust source line 113
// We remove this candidate manually instead of .taking() the candidates, as we already know the index;

// Rust source line 114
// it doesn't make sense to requery the inventory for new candidates, as that's potentially costly and more often than not it should just return back

// Rust source line 115
// the original list without a removed entry.

// Rust source line 187
// todo(debugger): We're always adding lsp tasks here even if prefer_lsp is false

// Rust source line 188
// We should move the filter to new_candidates instead of on current

// Rust source line 189
// and add a test for this

// Rust source line 328
// todo(debugger): We're always adding lsp tasks here even if prefer_lsp is false

// Rust source line 329
// We should move the filter to new_candidates instead of on current

// Rust source line 330
// and add a test for this

