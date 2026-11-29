module lspstore

// Source-indexed comment preservation from the pinned lsp_store.rs.
// The corresponding executable logic is recorded in the translation map.

// lsp_store.rs:5388
// // We run early exits on non-existing buffers AFTER we mark the buffer as registered in order to handle buffer saving.

// lsp_store.rs:5389
// // When a new unnamed buffer is created and saved, we will start loading it's language. Once the language is loaded, we go over all "language-less" buffers and try to fit that new language

// lsp_store.rs:5390
// // with them. However, we do that only for the buffers that we think are open in at least one editor; thus, we need to keep tab of unnamed buffers as well, even though they're not actually registered with any language

// lsp_store.rs:5391
// // servers in practice (we don't support non-file URI schemes in our LSP impl).

// lsp_store.rs:5437
// // Closing the buffer does not change which servers are relevant

// lsp_store.rs:5438
// // to its path, so pushed diagnostics stay: a running server may

// lsp_store.rs:5439
// // still describe the file. Pulled document diagnostics need an

// lsp_store.rs:5440
// // open document to be refreshed, so they are dropped, except for

// lsp_store.rs:5441
// // servers whose workspace pull still owns the path's verdict.

// lsp_store.rs:5494
// // Our remote connection got closed

// lsp_store.rs:5508
// // If the language registry has been reloaded, then remove and

// lsp_store.rs:5509
// // re-assign the languages on all open buffers.

// lsp_store.rs:5518
// // Detach before the language is unassigned: the

// lsp_store.rs:5519
// // detachment resolves the buffer's servers through

// lsp_store.rs:5520
// // its current language, and with the language gone

// lsp_store.rs:5521
// // it skips didClose and leaks the per-server state

// lsp_store.rs:5522
// // while still dropping the snapshots.

// lsp_store.rs:5563
// // Deprioritize the invisible worktrees so main worktrees' language servers can be started first,

// lsp_store.rs:5564
// // and reused later in the invisible worktrees.

// lsp_store.rs:5590
// // Also register buffers that already have a language with

// lsp_store.rs:5591
// // any newly-available language servers (e.g., from extensions

// lsp_store.rs:5592
// // that finished loading after buffers were restored).

// lsp_store.rs:5673
// // If the buffer has a language, set it and start the language server if we haven't already.

// lsp_store.rs:5764
// // A detached server keeps running and may legitimately re-publish for this path,

// lsp_store.rs:5765
// // since publishes are applied by path with no regard for registration. So only

// lsp_store.rs:5766
// // drop what it already said: clear the (path, server) diagnostics everywhere,

// lsp_store.rs:5767
// // exempting servers whose workspace-diagnostics pull owns the verdict, mirroring

// lsp_store.rs:5768
// // the buffer-close path. Anything a live server still asserts comes back on its

// lsp_store.rs:5769
// // next publish; a verdict from a server that stopped tracking the file has no

// lsp_store.rs:5770
// // other way to ever go away.

// lsp_store.rs:6051
// // Without the host's adapter we cannot compute its language id. Callers that the host

// lsp_store.rs:6052
// // re-filters may fail open, while consumers of synced metadata must fail closed.

// lsp_store.rs:6212
// // `FormatSelections` should only surface when a formatter can honor the

// lsp_store.rs:6213
// // selected ranges. Code actions can still run as part of formatting, but

// lsp_store.rs:6214
// // they operate on the whole buffer rather than the selected text.

// lsp_store.rs:6424
// // Always clear cached stylizers so that changes to language-specific

// lsp_store.rs:6425
// // semantic token rules (e.g. from extension install/uninstall) are

// lsp_store.rs:6426
// // picked up. Stylizers are recreated lazily, so this is cheap.

// lsp_store.rs:9639
// /// Returns the diagnostic summary for a specific project path.

// lsp_store.rs:9743
// // If the line ending differs from what this server was last sent, the LF-normalized

// lsp_store.rs:9744
// // rope is byte-identical so `edits_since` yields no diffs. We must resync the whole

// lsp_store.rs:9745
// // document, otherwise the server keeps the stale line endings indefinitely.

// lsp_store.rs:9839
// // `didSave` registrations may select documents that were never opened in the server,

// lsp_store.rs:9840
// // so every server of the worktree is a candidate.

// lsp_store.rs:9947
// // TODO this asynchronous job runs concurrently with extension (de)registration and may take enough time for a certain extension

// lsp_store.rs:9948
// // to stop and unregister its language server wrapper.

// lsp_store.rs:9949
// // This is racy : an extension might have already removed all `local.language_servers` state, but here we `.clone()` and hold onto it anyway.

// lsp_store.rs:9950
// // This now causes errors in the logs, we should find a way to remove such servers from the processing everywhere.

// lsp_store.rs:9962
// // Multiple things can happen when a workspace environment (selected toolchain + settings) change:

// lsp_store.rs:9963
// // - We might shut down a language server if it's no longer enabled for a given language (and there are no buffers using it otherwise).

// lsp_store.rs:9964
// // - We might also shut it down when the workspace configuration of all of the users of a given language server converges onto that of the other.

// lsp_store.rs:9965
// // - In the same vein, we might also decide to start a new language server if the workspace configuration *diverges* from the other.

// lsp_store.rs:9966
// // - In the easiest case (where we're not wrangling the lifetime of a language server anyhow), if none of the roots of a single language server diverge in their configuration,

// lsp_store.rs:9967
// // but it is still different to what we had before, we're gonna send out a workspace configuration update.

// lsp_store.rs:9968
// //

// lsp_store.rs:9969
// // Settings-store changes reach this loop via `on_settings_changed` -> `request_workspace_config_refresh`,

// lsp_store.rs:9970
// // which writes to `external_refresh_requests`. Observing `SettingsStore` here as well would cause every

// lsp_store.rs:9971
// // settings change to drive the loop twice and emit duplicate `workspace/didChangeConfiguration` notifications.

// lsp_store.rs:10070
// // A removed path takes its stored diagnostics with it, or reopening a file

// lsp_store.rs:10071
// // recreated at the same path replays them from the worktree store via

// lsp_store.rs:10072
// // initialize_buffer, showing verdicts about content that no longer exists.

// lsp_store.rs:10202
// // Only remote clients get their language servers set from proto

// lsp_store.rs:10300
// // A path's diagnostics are dropped per server, through the same merge machinery that

// lsp_store.rs:10301
// // applies them: buffer sets, worktree diagnostics, summaries, downstream propagation

// lsp_store.rs:10302
// // and the DiagnosticsUpdated event all follow from one call.

// lsp_store.rs:11865
// // After saving a buffer using a language server that doesn't provide a disk-based progress token,

// lsp_store.rs:11866
// // kick off a timer that will reset every time the buffer is saved. If the timer eventually fires,

// lsp_store.rs:11867
// // simulate disk-based diagnostics being finished so that other pieces of UI (e.g., project

// lsp_store.rs:11868
// // diagnostics view, diagnostic status bar) can update. We don't emit an event right away because

// lsp_store.rs:11869
// // the language server might take some time to publish diagnostics.

// lsp_store.rs:12061
// // Await on tasks sequentially so that the order of application of edits is deterministic

// lsp_store.rs:12062
// // (at least with regards to the order of registration of language servers)

// lsp_store.rs:13008
// // Returns a list of all of the worktrees which no longer have a language server and the root path

// lsp_store.rs:13009
// // for the stopped server

// lsp_store.rs:13022
// // Remove this server ID from all entries in the given worktree.

// lsp_store.rs:13473
// // Ensure that primary diagnostics are always the most severe

// lsp_store.rs:13640
// // If the language server for this key doesn't match the server id, don't store the

// lsp_store.rs:13641
// // server. Which will cause it to be dropped, killing the process

// lsp_store.rs:13651
// // Update language_servers collection with Running variant of LanguageServerState

// lsp_store.rs:13652
// // indicating that the server is up and running and ready

// lsp_store.rs:13744
// // Tell the language server about every open buffer in the worktree that matches the language.

// lsp_store.rs:13745
// // Also check for buffers in worktrees that reused this server

// lsp_store.rs:13748
// // Find all worktrees that have this server in their language server tree

// lsp_store.rs:13789
// // didOpen

// lsp_store.rs:14029
// // In remote (SSH/collab) mode there are no local `language_servers`, but

// lsp_store.rs:14030
// // `language_server_statuses` is kept in sync with the upstream and carries each

// lsp_store.rs:14031
// // server's registered name, which is enough to look the adapter up in the registry.

// lsp_store.rs:14063
// // let abs_path = worktree_handle.read(cx).abs_path();

// lsp_store.rs:14420
// /// Gets all result_ids for a workspace diagnostics pull request.

// lsp_store.rs:14421
// /// First, it tries to find buffer's result_id retrieved via the diagnostics pull; if it fails, it falls back to the workspace disagnostics pull result_id.

// lsp_store.rs:14422
// /// The latter is supposed to be of lower priority as we keep on pulling diagnostics for open buffers eagerly.

// lsp_store.rs:14487
// /// Triggers a workspace diagnostics pull on all running language servers

// lsp_store.rs:14488
// /// and returns a [`Task`] that resolves once the requests have completed.

// lsp_store.rs:14489
// ///

// lsp_store.rs:14490
// /// This reuses the same background refresh loops as

// lsp_store.rs:14491
// /// [`Self::pull_workspace_diagnostics`], but provides a completion signal

// lsp_store.rs:14492
// /// so callers can wait for fresh diagnostics before reading them.

// lsp_store.rs:14521
// /// Refreshes `textDocument/diagnostic` for all open buffers associated with the given server.

// lsp_store.rs:14522
// /// This is called in response to `workspace/diagnostic/refresh` to comply with the LSP spec,

// lsp_store.rs:14523
// /// which requires refreshing both workspace and document diagnostics.

// lsp_store.rs:14660
// // The LSP spec recommends that "diagnostics from a document pull should win over diagnostics from a workspace pull."

// lsp_store.rs:14661
// // Since we actively pull diagnostics for documents with open buffers, we ignore contents of workspace pulls for these documents.

// lsp_store.rs:14754
// // Send a fake diagnostic update which clears the state for the registration ID

// lsp_store.rs:14834
// // Have not found a unique chunk for the query range — be lenient and let the query to be spawned,

// lsp_store.rs:14835
// // there, a buffer version-based check will be performed and outdated requests discarded.

// lsp_store.rs:14881
// // rust-analyzer likes to error with this when its still loading up

// lsp_store.rs:15041
// /// Gets what's stored in the LSP data for the given buffer.

// lsp_store.rs:15046
// /// Gets the most recent LSP data for the given buffer: if the data is absent or out of date,

// lsp_store.rs:15047
// /// new [`BufferLspData`] will be created to replace the previous state.

// lsp_store.rs:15965
// // Clamp timeout duration at a minimum of [`DEFAULT_LSP_REQUEST_TIMEOUT`] to mitigate useless loops from re-trying connections with smaller timeouts from project settings.

// lsp_store.rs:15966
// // This allows users to increase the duration if need be

// lsp_store.rs:16007
// // Absorb refresh requests that queued up in the meantime, so their

// lsp_store.rs:16008
// // waiters are resolved by this attempt instead of waiting behind it.

// lsp_store.rs:16080
// // Release everyone waiting on this refresh (e.g. the agent's

// lsp_store.rs:16081
// // diagnostics tool), including waiters that queued up while the

// lsp_store.rs:16082
// // request was in flight, so they can fall back to cached

// lsp_store.rs:16083
// // diagnostics instead of waiting through every retry.

// lsp_store.rs:16108
// // https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#diagnostic_refresh

// lsp_store.rs:16109
// // >  If a server closes a workspace diagnostic pull request the client should re-trigger the request.
