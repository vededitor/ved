// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

// Exact original production comment corpus; behavior is implemented in sibling files.

// Rust source line 70
// /// Clears all cached stylizers.

// Rust source line 71
// ///

// Rust source line 72
// /// This is called when settings change to ensure that any modifications to

// Rust source line 73
// /// language-specific semantic token rules (e.g. from extension install/uninstall)

// Rust source line 74
// /// are picked up. Stylizers are recreated lazily on next use.

// Rust source line 161
// // With multiple servers refreshed, query all of them instead of fanning out

// Rust source line 162
// // filtered queries — the non-refreshed ones kept their tokens and answer

// Rust source line 163
// // with cheap deltas.

// Rust source line 251
// // A targeted fetch that sent no requests (e.g. the server

// Rust source line 252
// // lost the capability or does not serve this buffer) must

// Rust source line 253
// // not drop the other servers' cached tokens.

// Rust source line 414
// /// Marks the server's semantic tokens as refresh-pending in every buffer, to be

// Rust source line 415
// /// invalidated by the next query, and notifies the observers.

// Rust source line 589
// // Token indices are only meaningful with the provider's legend, so do not

// Rust source line 590
// // guess when the guest cannot reconstruct the host's selector context.

// Rust source line 648
// /// The range of the token in the buffer.

// Rust source line 649
// ///

// Rust source line 650
// /// Guaranteed to contain a buffer id.

// Rust source line 765
// // We don't do `collect` here due to the filter map not pre-allocating

// Rust source line 766
// // we'd rather over allocate here than not since we have to re-allocate into an arc slice anyways

// Rust source line 769
// // 5000 was chosen by profiling, on a decent machine this will take about 1ms per chunk

// Rust source line 770
// // This is to avoid blocking the main thread for hundreds of milliseconds at a time for very big files

// Rust source line 771
// // If we every change the below code to not query the underlying rope 6 times per token we can bump this up

// Rust source line 826
// /// Bumped on every eviction so that fetches started against the evicted state

// Rust source line 827
// /// cannot write their stale results into the new one.

// Rust source line 848
// /// All the semantic token tokens for a buffer.

// Rust source line 849
// ///

// Rust source line 850
// /// This aggregates semantic tokens from multiple language servers in a specific order.

// Rust source line 851
// /// Semantic tokens later in the list will override earlier ones in case of overlap.

// Rust source line 857
// /// All the semantic tokens for a buffer, from a single language server.

// Rust source line 860
// /// Each value is:

// Rust source line 861
// /// data[5*i] - deltaLine: token line number, relative to the start of the previous token

// Rust source line 862
// /// data[5*i+1] - deltaStart: token start character, relative to the start of the previous token (relative to 0 or the previous token’s start if they are on the same line)

// Rust source line 863
// /// data[5*i+2] - length: the length of the token.

// Rust source line 864
// /// data[5*i+3] - tokenType: will be looked up in SemanticTokensLegend.tokenTypes. We currently ask that tokenType < 65536.

// Rust source line 865
// /// data[5*i+4] - tokenModifiers: each set bit will be looked up in SemanticTokensLegend.tokenModifiers

// Rust source line 866
// ///

// Rust source line 867
// /// See https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/ for more.

// Rust source line 878
// // A single item from `data`.

// Rust source line 887
// /// A semantic token, independent of its position.
