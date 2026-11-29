module lspstore

// Source-indexed comment preservation from the pinned lsp_store.rs.
// The corresponding executable logic is recorded in the translation map.

// lsp_store.rs:8348
// // We must not use any data such as sortText, filterText, insertText and textEdit to edit `Completion` since they are not supposed to change during resolve.

// lsp_store.rs:8349
// // Refer: https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#textDocument_completion

// lsp_store.rs:8350
// //

// lsp_store.rs:8351
// // We still re-derive new_text here as a workaround for the specific

// lsp_store.rs:8352
// // VS Code TypeScript completion resolve flow that vtsls wraps:

// lsp_store.rs:8353
// // https://github.com/microsoft/vscode/blob/838b48504cd9a2338e2ca9e854da9cec990c4d57/extensions/typescript-language-features/src/languageFeatures/completions.ts#L218

// lsp_store.rs:8354
// //

// lsp_store.rs:8355
// // Some servers (e.g. vtsls with completeFunctionCalls) update

// lsp_store.rs:8356
// // insertText/textEdit during resolve to add snippet content like

// lsp_store.rs:8357
// // function call parentheses.

// lsp_store.rs:8358
// //

// lsp_store.rs:8359
// // vtsls resolve flow:

// lsp_store.rs:8360
// //   https://github.com/yioneko/vtsls/blob/fecf52324a30e72dfab1537047556076720c1a5f/packages/service/src/service/completion.ts#L228-L244

// lsp_store.rs:8361
// // vtsls converter (isSnippet / insertTextFormat):

// lsp_store.rs:8362
// //   https://github.com/yioneko/vtsls/blob/28e075105d7711d635ebf8aefc971bb8e1d2fe65/packages/service/src/utils/converter.ts#L149-L200

// lsp_store.rs:8363
// //

// lsp_store.rs:8364
// // NB: We only update the text content here, NOT the replace/insert

// lsp_store.rs:8365
// // ranges on `Completion`. Those ranges were converted to anchors from

// lsp_store.rs:8366
// // the original response and stay valid across buffer edits. The LSP

// lsp_store.rs:8367
// // ranges in the resolved text_edit are stale when completions are

// lsp_store.rs:8368
// // cached across keystrokes (see #34094).

// lsp_store.rs:8410
// // Some language servers always return `detail` lazily via resolve, regardless of

// lsp_store.rs:8411
// // the resolvable properties Zed advertises. Regenerate labels here to handle this.

// lsp_store.rs:8412
// // See: https://github.com/yioneko/vtsls/issues/213

// lsp_store.rs:8655
// // Zero-width additional edits (e.g. auto-imports at file start, or

// lsp_store.rs:8656
// // rust-analyzer's ref-match `&` insertions) only overlap the primary

// lsp_store.rs:8657
// // edit when they fall strictly inside it. Touching its boundary is fine.

// lsp_store.rs:8658
// //

// lsp_store.rs:8659
// // Ref: https://github.com/zed-industries/zed/issues/26136

// lsp_store.rs:8660
// // Ref: https://github.com/zed-industries/zed/issues/56973

// lsp_store.rs:8680
// // Skip additional edits which overlap with the primary completion edit

// lsp_store.rs:8681
// // https://github.com/zed-industries/zed/pull/1871

// lsp_store.rs:8713
// // We don't really care which caps are passed into the request, as they're ignored by RPC anyways.

// lsp_store.rs:8733
// // Proto requests cause the diagnostics to be pulled from language server(s) on the local side

// lsp_store.rs:8734
// // and then, buffer state updated with the diagnostics received, which will be later propagated to the client.

// lsp_store.rs:8735
// // Do not attempt to further process the dummy responses here.

// lsp_store.rs:8946
// // Let the previous fetch merge its hints into the cache first, so

// lsp_store.rs:8947
// // that the chunk state read below contains its servers' hints too.

// lsp_store.rs:8958
// // `chunk` indexes the chunks of the buffer version this fetch

// lsp_store.rs:8959
// // was started for. If the buffer changed meanwhile, the hint

// lsp_store.rs:8960
// // cache has been rebuilt for the new version and may hold fewer

// lsp_store.rs:8961
// // chunks, so the stale id must not be used to index it.

// lsp_store.rs:9119
// // Response conversion can anchor hints to edits made while the request was pending.

// lsp_store.rs:10597
// // Escape percent-encoded string.

// lsp_store.rs:10599
// // Uri is immutable, so we can't modify the scheme

// lsp_store.rs:10686
// // we want to adhere to the read-only settings of the worktree we came from in case we opened an invisible one

// lsp_store.rs:10833
// // rust-analyzer likes to error with this when its still loading up

// lsp_store.rs:11246
// //////////////////////////////

// lsp_store.rs:11247
// // Below are LSP queries that need to fetch more data,

// lsp_store.rs:11248
// // hence cannot just proxy the request to language server with `query_lsp_locally`.

// lsp_store.rs:11399
// // Pull diagnostics for the buffer even if it was already registered.

// lsp_store.rs:11400
// // This is needed to make test_streamed_lsp_pull_diagnostics pass,

// lsp_store.rs:11401
// // but it's unclear if we need it.

// lsp_store.rs:12392
// // If we have a new buffer_id, that means we're talking to a new client

// lsp_store.rs:12393
// // and want to check for new text_edits in the completion too.
