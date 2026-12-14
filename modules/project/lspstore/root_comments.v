module lspstore

// Source-indexed comment preservation from the pinned lsp_store.rs.
// The corresponding executable logic is recorded in the translation map.

// lsp_store.rs:308
// /// `None` for documents without a language, which no `language` filter matches.

// lsp_store.rs:316
// /// The context stands for every document of a language (e.g. for per-language caches),

// lsp_store.rs:317
// /// so `pattern` filters cannot be evaluated and are not considered.

// lsp_store.rs:319
// /// The document has no file system path, so no `pattern` filter matches it.

// lsp_store.rs:321
// /// The absolute path of the document with `/` separators, in the path style of the host it

// lsp_store.rs:322
// /// belongs to, which differs from this machine's for remote projects.

// lsp_store.rs:1552
// // Do not allow multiple concurrent code actions requests for the

// lsp_store.rs:1553
// // same buffer.

// lsp_store.rs:1621
// // Do not allow multiple concurrent formatting requests for the

// lsp_store.rs:1622
// // same buffer.

// lsp_store.rs:1656
// // Create an empty transaction to hold all of the formatting edits.

// lsp_store.rs:1658
// // ensure no transactions created while formatting are

// lsp_store.rs:1659
// // grouped with the previous transaction in the history

// lsp_store.rs:1660
// // based on the transaction group interval

// lsp_store.rs:1702
// // Keep formatting the remaining buffers on failure, surfacing the first error.

// lsp_store.rs:1749
// // When formatting a selection, only the rows it spans may be touched.

// lsp_store.rs:1758
// // A selection ending at column 0 of a row only includes that row's

// lsp_store.rs:1759
// // preceding line break, not its content, so it shouldn't be trimmed.

// lsp_store.rs:1771
// // handle whitespace formatting

// lsp_store.rs:1819
// // Formatter for `code_actions_on_format` that runs before

// lsp_store.rs:1820
// // the rest of the formatters

// lsp_store.rs:1861
// // Only explicitly configured formatters surface their failures;

// lsp_store.rs:1862
// // auto-resolved ones stay silent so a missing optional tool

// lsp_store.rs:1863
// // (e.g. prettier) does not warn on every save.

// lsp_store.rs:1931
// // When selection ranges are provided (via FormatSelections), we pass the

// lsp_store.rs:1932
// // encompassing UTF-16 range to Prettier so it can scope its formatting.

// lsp_store.rs:1933
// // After diffing, we filter the resulting edits to only keep those that

// lsp_store.rs:1934
// // overlap with the original byte-level selection ranges.

// lsp_store.rs:2222
// // note: it may be better to set result to the error and break formatters here

// lsp_store.rs:2223
// // but for now we try to execute the actions that we can resolve and skip the rest

// lsp_store.rs:2291
// // NOTE: code below duplicated from `Self::deserialize_workspace_edit`

// lsp_store.rs:2292
// // but filters out and logs warnings for code actions that require unreasonably

// lsp_store.rs:2293
// // difficult handling on our part, such as:

// lsp_store.rs:2294
// // - applying edits that call commands

// lsp_store.rs:2295
// //   which can result in arbitrary workspace edits being sent from the server that

// lsp_store.rs:2296
// //   have no way of being tied back to the command that initiated them (i.e. we

// lsp_store.rs:2297
// //   can't know which edits are part of the format request, or if the server is done sending

// lsp_store.rs:2298
// //   actions in response to the command)

// lsp_store.rs:2299
// // - actions that create/delete/modify/rename files other than the one we are formatting

// lsp_store.rs:2300
// //   as we then would need to handle such changes correctly in the local history as well

// lsp_store.rs:2301
// //   as the remote history through the ProjectTransaction

// lsp_store.rs:2302
// // - actions with snippet edits, as these simply don't make sense in the context of a format request

// lsp_store.rs:2303
// // Supporting these actions is not impossible, but not supported as of yet.

// lsp_store.rs:2518
// // it may have been removed from history if push_to_history was

// lsp_store.rs:2519
// // false in deserialize_workspace_edit. If so push it so we

// lsp_store.rs:2520
// // can merge it with the format transaction

// lsp_store.rs:2521
// // and pop the combined transaction off the history stack

// lsp_store.rs:2522
// // later if push_to_history is false

// lsp_store.rs:2556
// // NOTE: if this case is hit, the proper thing to do is to for each buffer, merge the extra transaction

// lsp_store.rs:2557
// // into the existing transaction in project_transaction if there is one, and if there isn't one in project_transaction,

// lsp_store.rs:2558
// // add it so it's included, and merge it into the format transaction when its created later

// lsp_store.rs:2606
// // TODO(#22930): In the case of formatting multibuffer selections, this buffer may

// lsp_store.rs:2607
// // not have been sent to the language server. This seems like a fairly systemic

// lsp_store.rs:2608
// // issue, though, the resolution probably is not specific to formatting.

// lsp_store.rs:2609
// //

// lsp_store.rs:2610
// // TODO: Instead of using current snapshot, should use the latest snapshot sent to

// lsp_store.rs:2611
// // LSP.

// lsp_store.rs:2897
// // Some formatters (e.g. `cargo fmt`) rewrite files on disk instead of

// lsp_store.rs:2898
// // printing the formatted contents to stdout. Treating empty stdout as the

// lsp_store.rs:2899
// // new buffer contents would erase the buffer, so leave it untouched.

// lsp_store.rs:4476
// /// Prunes per-server cached LSP data of servers no longer relevant for the buffer, and

// lsp_store.rs:4477
// /// returns the relevant servers that were not fetched for yet.

// lsp_store.rs:4478
// /// `None` means the cache covers all relevant servers and can be returned as is.

// lsp_store.rs:4479
// ///

// lsp_store.rs:4480
// /// `fetched_servers` tracks the servers a completed fetch has queried, not the ones that

// lsp_store.rs:4481
// /// answered: a server that returned no data (not capable, errored, or not known to the

// lsp_store.rs:4482
// /// queried remote host) would otherwise be considered perpetually missing and every call

// lsp_store.rs:4483
// /// would re-fetch.

// lsp_store.rs:4484
// ///

// lsp_store.rs:4485
// /// An empty `current_servers` set does not prune: on remote clients it may mean the

// lsp_store.rs:4486
// /// language server statuses have not synced yet, while data of genuinely removed servers

// lsp_store.rs:4487
// /// is cleaned up via the `remove_server_data` methods.

// lsp_store.rs:4509
// /// The [`proto::LspQuery`] envelope can filter the query by at most one server.

// lsp_store.rs:4510
// /// Evictions are per-server, so a missing set larger than one is rare: fall back to an

// lsp_store.rs:4511
// /// unfiltered query then, which is correct as the extra results merely refresh the

// lsp_store.rs:4512
// /// non-missing servers' cache entries.

// lsp_store.rs:4538
// /// Unregisters the completed fetch and reports whether its results are still

// lsp_store.rs:4539
// /// relevant: an eviction, a buffer version reset, or a superseding fetch (whose

// lsp_store.rs:4540
// /// server set covers this one's) all clear or replace the registration, in which

// lsp_store.rs:4541
// /// case the results must be discarded.

// lsp_store.rs:4554
// /// Unregisters a fetch that has queried the given server, so that, when the server

// lsp_store.rs:4555
// /// is removed, a still-running fetch cannot re-insert the removed server's data

// lsp_store.rs:4556
// /// after its cache entries were cleaned up.

// lsp_store.rs:4604
// // ssh host and collab host

// lsp_store.rs:4605
// // collab guest

// lsp_store.rs:4704
// // To send delta requests for semantic tokens, the previous tokens

// lsp_store.rs:4705
// // need to be kept between buffer changes.

// lsp_store.rs:4825
// // "content modified" and "server cancelled the request" are noisy failure

// lsp_store.rs:4826
// // modes of rust-analyzer where requests are denied before it has loaded a

// lsp_store.rs:4827
// // project.

// lsp_store.rs:15090
// /// A document selector with the patterns of its filters compiled when it is registered, as

// lsp_store.rs:15091
// /// documents are matched against it as often as on every edit.

// lsp_store.rs:15104
// /// Rejects unusable patterns up front, so that matching never has to decide what they mean.

// lsp_store.rs:15146
// // Hosts only share selectors they compiled. Should a guest still fail to compile a

// lsp_store.rs:15147
// // pattern, dropping its filter leaves it matching no document, while failing here would

// lsp_store.rs:15148
// // discard the server's other capabilities.

// lsp_store.rs:15181
// // Checked last, since it runs the glob.

// lsp_store.rs:15211
// // Bound work on server-supplied patterns before the regex compiler's own limits apply.

// lsp_store.rs:15215
// /// Compiles an LSP glob pattern into a regular expression matching paths with `/` separators.

// lsp_store.rs:15216
// ///

// lsp_store.rs:15217
// /// Uses LSP glob semantics: `*` and `?` match characters (not bytes) within a path segment,

// lsp_store.rs:15218
// /// a `**` segment matches any number of segments, `{a,b}` matches either sub-pattern, and

// lsp_store.rs:15219
// /// `[a-z]` or `[!a-z]` matches a character in or out of a range within a path segment.

// lsp_store.rs:15220
// /// Unlike VS Code's parser, consecutive `**` segments are equivalent to one, and character

// lsp_store.rs:15221
// /// classes cannot consume `/`, even when a negation or range would otherwise include it.

// lsp_store.rs:15222
// ///

// lsp_store.rs:15223
// /// With `normalize_drive_letters`, the drive letters of absolute Windows paths are lowercased

// lsp_store.rs:15224
// /// in each alternative after brace expansion, as braces can enclose or even produce them.

// lsp_store.rs:15227
// // Expand complete paths so `**` inside an alternative can absorb adjacent separators.

// lsp_store.rs:15267
// // Charge intermediate expansions too, so deeply nested single-choice groups

// lsp_store.rs:15268
// // cannot cause unbounded rescanning and copying even with few final alternatives.

// lsp_store.rs:15325
// // A leading `]`, also after negation, is a literal member rather than the delimiter.

// lsp_store.rs:15352
// // A terminal globstar owns its separator, but cannot extend the preceding

// lsp_store.rs:15353
// // segment (e.g. `/root/**` must not match `/rooted/`).

// lsp_store.rs:15375
// // A following `**` that ends the pattern brings its own separator.

// lsp_store.rs:15387
// /// Members are escaped and only a `-` between two members forms a range, as in the JavaScript

// lsp_store.rs:15388
// /// regular expressions VS Code compiles classes into, so a `-` endpoint (e.g. `[--0]`) keeps

// lsp_store.rs:15389
// /// its meaning instead of being reinterpreted by the regex parser.

// lsp_store.rs:15416
// /// Splits a brace-expanded glob without interpreting separators inside character classes.

// lsp_store.rs:15456
// /// The base of a relative pattern, read in either path style, as the one of the host is only

// lsp_store.rs:15457
// /// known when matching, with `/` separators and without a trailing one.

// lsp_store.rs:15484
// // VS Code's fsPath lowercases the drive letter, so drive prefixes of absolute patterns

// lsp_store.rs:15485
// // are canonicalized like those of Windows paths when matching. This leaves the matches

// lsp_store.rs:15486
// // of Unix paths unchanged, as they start with `/` rather than a drive letter.

// lsp_store.rs:15500
// // The base URI is on the same host as the document, so it is read in the same path style.

// lsp_store.rs:15509
// // Case-equivalent components can have different UTF-8 lengths (e.g. K and k), so

// lsp_store.rs:15510
// // consume the candidate's components rather than slicing at the base's byte length.

// lsp_store.rs:15512
// // The base may be the document itself, leaving an empty path for the pattern, which

// lsp_store.rs:15513
// // `**` matches. A path running out before the base does fails to match its components.

// lsp_store.rs:15581
// // Some related requests have distinct methods but share one registration method.

// lsp_store.rs:15816
// // Language servers may report files in symlinked external

// lsp_store.rs:15817
// // directories by their canonical path. These directories are

// lsp_store.rs:15818
// // known only after they are scanned. `scan_complete` resolves

// lsp_store.rs:15819
// // immediately for worktrees that are not scanning.

// lsp_store.rs:15926
// // Binary updates are about the binary that might not have any language server id at that point.

// lsp_store.rs:15927
// // Reuse `LanguageServerUpdate` for them and provide a fake id that won't be used on the receiver side.

// lsp_store.rs:16398
// /// Query language servers in order of users preference, up until one capable of handling the request is found.

// lsp_store.rs:16400
// /// Query a specific language server.

// lsp_store.rs:16474
// // Returns true if language server should be notified

// lsp_store.rs:16495
// /// Globs keyed by registration ID.

// lsp_store.rs:16497
// /// Compiled from `globs`, lazily on `is_match`. `None` when stale.

// lsp_store.rs:16595
// /// A prompt requested by LSP server.

// lsp_store.rs:16878
// /// There is no documentation for this completion.

// lsp_store.rs:16880
// /// A single line of documentation.

// lsp_store.rs:16882
// /// Multiple lines of plain text documentation.

// lsp_store.rs:16884
// /// Markdown documentation.

// lsp_store.rs:16886
// /// Markdown displayed as a noninteractive label.

// lsp_store.rs:16888
// /// Both single line and multiple lines of plain text documentation.

// lsp_store.rs:17356
// /// Converts the related information of a published diagnostic, putting the locations

// lsp_store.rs:17357
// /// of the document it was published for into that document's coordinates so that they

// lsp_store.rs:17358
// /// are converted and followed like the diagnostic's own range.

// lsp_store.rs:17382
// /// Returns `None` when the server does not want `didSave` for the buffer, otherwise whether

// lsp_store.rs:17383
// /// the notification should include the buffer's text.

// lsp_store.rs:17396
// // We do not have any save info. Kind affects didChange only.

// lsp_store.rs:17407
// // Later registrations take precedence over earlier ones. Registrations without a selector

// lsp_store.rs:17408
// // stand for the documents the client selects for the server, like the static options.

// lsp_store.rs:17421
// // Static options only cover the documents the server was opened with, while

// lsp_store.rs:17422
// // registrations may select any document, like the manifests a server reloads on save.

// lsp_store.rs:17431
// // Server wants didSave but didn't specify includeText.

// lsp_store.rs:17433
// // Server doesn't want didSave at all.

// lsp_store.rs:17435
// // Server provided SaveOptions.

// lsp_store.rs:17449
// // Later registrations take precedence over earlier ones and the static options, so

// lsp_store.rs:17450
// // searching from the latest one stops at the first registration selecting the buffer.

// lsp_store.rs:17472
// /// Completion items are displayed in a `UniformList`.

// lsp_store.rs:17473
// /// Usually, those items are single-line strings, but in LSP responses,

// lsp_store.rs:17474
// /// completion items `label`, `detail` and `label_details.description` may contain newlines or long spaces.

// lsp_store.rs:17475
// /// Many language plugins construct these items by joining these parts together, and we may use `CodeLabel::fallback_for_completion` that uses `label` at least.

// lsp_store.rs:17476
// /// All that may lead to a newline being inserted into resulting `CodeLabel.text`, which will force `UniformList` to bloat each entry to occupy more space,

// lsp_store.rs:17477
// /// breaking the completions menu presentation.

// lsp_store.rs:17478
// ///

// lsp_store.rs:17479
// /// Sanitize the text to ensure there are no newlines, or, if there are some, remove them and also remove long space sequences if there were newlines.

// lsp_store.rs:17516
// // Only modify the label if newlines were removed.

// lsp_store.rs:17579
// /// Apply edits to the buffer that will become part of the formatting transaction.

// lsp_store.rs:17580
// /// Fails if the buffer has been edited since the start of that transaction.
