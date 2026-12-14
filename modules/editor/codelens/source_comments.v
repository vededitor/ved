// SPDX-License-Identifier: GPL-3.0-or-later
module codelens

// Exact source comment preservation for code_lens.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
// Adapted comments also appear beside translated logic.
// Source L277
// Reconcile blocks for `buffer_id` against the latest `actions`.
// Source L278
// 
// Source L279
// Lenses without a command cannot be rendered, as it's the only textual data in the [`lsp::CodeLens`].
// Source L280
// Worst case, we can know it only after asynchronously issuing a resolve request to the server.
// Source L281
// To avoid flickering during typing, keep a placeholder block for each lens and replace it with a resolved command's block when available,
// Source L282
// or with a synthetic "0 references" title if the server resolve did not return a command.
// Source L283
// 
// Source L284
// Also keep the old block until the fresh resolve lands, to avoid flickering during typing.
// Source L585
// Whether two lens lines would render the same on screen — same indent
// Source L586
// and same titles in the same order. Used to skip recreating a renderer
// Source L587
// (and thus a click handler) when nothing about the displayed line
// Source L588
// changed; the captured [`CodeAction`] inside the existing renderer keeps
// Source L589
// pointing at the right spot because its anchors track buffer edits.
// Source L599
// Text rendered for a code lens item, or `None` if it should not render
// Source L600
// (placeholder while resolve is in flight).
