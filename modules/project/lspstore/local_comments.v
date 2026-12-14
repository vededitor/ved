module lspstore

// Source-indexed comment preservation from the pinned lsp_store.rs.
// The corresponding executable logic is recorded in the translation map.

// lsp_store.rs:1
// //! LSP store provides unified access to the language server protocol.

// lsp_store.rs:2
// //! The consumers of LSP store can interact with language servers without knowing exactly which language server they're interacting with.

// lsp_store.rs:3
// //!

// lsp_store.rs:4
// //! # Local/Remote LSP Stores

// lsp_store.rs:5
// //! This module is split up into three distinct parts:

// lsp_store.rs:6
// //! - [`LocalLspStore`], which is ran on the host machine (either project host or SSH host), that manages the lifecycle of language servers.

// lsp_store.rs:7
// //! - [`RemoteLspStore`], which is ran on the remote machine (project guests) which is mostly about passing through the requests via RPC.

// lsp_store.rs:8
// //!   The remote stores don't really care about which language server they're running against - they don't usually get to decide which language server is going to responsible for handling their request.

// lsp_store.rs:9
// //! - [`LspStore`], which unifies the two under one consistent interface for interacting with language servers.

// lsp_store.rs:10
// //!

// lsp_store.rs:11
// //! Most of the interesting work happens at the local layer, as bulk of the complexity is with managing the lifecycle of language servers. The actual implementation of the LSP protocol is handled by [`lsp`] crate.

// lsp_store.rs:186
// /// Refresh messages carry a monotonic id for backwards compatibility only: older peers

// lsp_store.rs:187
// /// use it to order refreshes, while current ones re-mark pending refreshes on arrival.

// lsp_store.rs:188
// /// The envelope's own message id cannot be used, as old peers compare the payload field.

// lsp_store.rs:273
// /// Settings that affect language server identity.

// lsp_store.rs:274
// ///

// lsp_store.rs:275
// /// Dynamic settings (`LspSettings::settings`) are excluded because they can be

// lsp_store.rs:276
// /// updated via `workspace/didChangeConfiguration` without restarting the server.

// lsp_store.rs:382
// // buffer_id -> server_id -> vec of snapshots

// lsp_store.rs:428
// /// Returns the running language server for the given ID. Note if the language server is starting, it will not be returned.

// lsp_store.rs:935
// // Return existing binary and kick the existing work to the background.

// lsp_store.rs:940
// // If download fails, this results in the existing binary.

// lsp_store.rs:1034
// // We've already queried workspace configuration of this URI.

// lsp_store.rs:1093
// // Even though we don't have handling for these requests, respond to them to

// lsp_store.rs:1094
// // avoid stalling any language server like `gopls` which waits for a response

// lsp_store.rs:1095
// // to these requests when initializing.

// lsp_store.rs:1250
// // Respond before pulling: awaiting a round-trip to the same server

// lsp_store.rs:1251
// // here can deadlock servers that bound their request concurrency

// lsp_store.rs:1252
// // and await this response.

// lsp_store.rs:3089
// // Some diagnostics are based on files on disk instead of buffers'

// lsp_store.rs:3090
// // current contents. Adjust these diagnostics' ranges to reflect

// lsp_store.rs:3091
// // any unsaved edits.

// lsp_store.rs:3092
// // Do not alter the reused ones though, as their coordinates were stored as anchors

// lsp_store.rs:3093
// // and were properly adjusted on reuse.

// lsp_store.rs:3106
// // Expand empty ranges by one codepoint. Only the diagnostic's own range is

// lsp_store.rs:3107
// // widened: the related locations are reported back as the server framed them.

// lsp_store.rs:3109
// // This will be go to the next boundary when being clipped

// lsp_store.rs:3119
// // Some language servers (e.g. Python parsers reporting a missing `:`)

// lsp_store.rs:3120
// // report a diagnostic whose range starts at the end of a line and ends

// lsp_store.rs:3121
// // at the start of the next one. That range contains nothing but the

// lsp_store.rs:3122
// // line terminator itself, so there is no glyph left to underline and

// lsp_store.rs:3123
// // the diagnostic renders invisibly even though it's real. Only collapse

// lsp_store.rs:3124
// // ranges that are exactly the terminator (checked via the precise end

// lsp_store.rs:3125
// // position above) so genuinely multi-line diagnostics that merely start

// lsp_store.rs:3126
// // at an end-of-line are left untouched.

// lsp_store.rs:3518
// // Some language servers report version 0 even if the buffer hasn't been opened yet.

// lsp_store.rs:3519
// // We detect this case and treat it as if the version was `None`.

// lsp_store.rs:3730
// // Clip invalid ranges provided by the language server.

// lsp_store.rs:3734
// // Combine any LSP edits that are adjacent.

// lsp_store.rs:3735
// //

// lsp_store.rs:3736
// // Also, combine LSP edits that are separated from each other by only

// lsp_store.rs:3737
// // a newline. This is important because for some code actions,

// lsp_store.rs:3738
// // Rust-analyzer rewrites the entire buffer via a series of edits that

// lsp_store.rs:3739
// // are separated by unchanged newline characters.

// lsp_store.rs:3740
// //

// lsp_store.rs:3741
// // In order for the diffing logic below to work properly, any edits that

// lsp_store.rs:3742
// // cancel each other out must be combined into one.

// lsp_store.rs:3761
// // For multiline edits, perform a diff of the old and new text so that

// lsp_store.rs:3762
// // we can identify the changes more precisely, preserving the locations

// lsp_store.rs:3763
// // of any anchors positioned in the unchanged regions.

// lsp_store.rs:3856
// // An LSP "rename symbol" can also rename the file, with the text edit

// lsp_store.rs:3857
// // applied only to the in-memory buffer. Persist it before renaming, or

// lsp_store.rs:3858
// // fs.rename moves the stale on-disk content and the files' contents swap.

// lsp_store.rs:3892
// // Preserve the entry id across the rename so an open buffer follows it

// lsp_store.rs:3893
// // to the new path, instead of being stranded at the old path when the

// lsp_store.rs:3894
// // filesystem watcher reports the deletion before the creation. Only a

// lsp_store.rs:3895
// // rename within one worktree can do this; anything else falls back to

// lsp_store.rs:3896
// // the watcher.

// lsp_store.rs:3986
// // Since this buffer is not focused, apply a normal edit.

// lsp_store.rs:4017
// // Check if the edit that triggered that edit has been made by this participant.

// lsp_store.rs:4234
// // For an unrooted glob like `**/Cargo.toml`, watch it within each worktree,

// lsp_store.rs:4235
// // rather than adding a new watcher for `/`.

// lsp_store.rs:16769
// /// List of language servers that will be added to the workspace once it's initialization completes.
