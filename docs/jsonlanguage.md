# JSON language support (`jsonlanguage`)

Rank 608 ports `crates/languages/src/json.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `28ece19a0f4c54e49a0313ecf7b032ca08619db3`. The map covers all 24 production functions in lines 1–423 and 520–665, including the package-version server adapter after the inline tests. Original production comments are retained in `source_comments.v`.

The module implements package and Composer task templates, dynamic script tasks and variable/cwd/tag fields; quoted completion filtering with strict JSON string escapes, UTF-8 and surrogate handling; formatter/validation/schema configuration; proxy settings; project overrides; relative schema URL resolution; npm installation and caches; GitHub release asset selection; archive dispatch, installation and cleanup; and cached version-server selection. Existing `utilcore` JSON types and merge/union functions preserve object merge, array union and scalar override semantics. Lenient JSON document parsing and the sibling `PackageJsonData` helper are typed native boundaries; the parser must return object properties in the source parser's iteration order. Task generation itself is implemented here.

## Ownership and asynchronous integration

Native language registries, node runtimes, worktrees, delegates, responses and directory cursors use explicit `Handle` owners backed by `arc.Arc`. Clone extends shared ownership. The last strong owner calls the native resource's release callback once. `native_handle` is unsafe admission: the callback must be static and the resource must own its retained state. The safe `handle` constructor represents an identity in an external or test registry without taking responsibility for native destruction.

Rust futures that capture cloned runtimes, delegates, paths or versions become consuming job values: `AssociatedTasks`, `VersionCheckJob`, `NodeInstallJob`, `WorkspaceJob` and `ReleaseInstallJob`. They retain every captured owner, can be submitted to the missing GPUI/native executor, and execute through borrowed native APIs. Their `execute` methods implement the entire original operation sequence. Native API methods supply the results of the corresponding awaited I/O operation. This port does not provide GPUI's scheduler or a full HTTP/npm/filesystem runtime.

Each job has an idempotent custom Drop; consuming execution uses an explicit owner scope to release retained state on all returns. The HTTP response has an explicit scope Drop, including failed copy/extraction paths. Cancellation tests drop unexecuted tasks and jobs, both at the end of a named owner scope and with `drop_owned(job)`. Use those forms for disposal: this compiler did not emit the retained destructor for `_ := job` in the targeted cleanup probe. Release counters verify the buffer, worktree, language registry, runtime, delegate, response and directory cursor lifetimes. `LanguageServerBinary` owns its path, optional environment and arguments; named `path['a]` and `args['a]` accessors tie borrows to that owner.

The native ABI uses owned path strings, semantic-version text and platform names corresponding to Rust's `std::env::consts`; host adapters supply OS-specific path/URI conversion, error Display text, clock/executor behavior and native identifiers. Parsed `Uri` values contain a scheme and the optional result of `to_file_path`. The local worktree-relative transformation implements component prefix checking, separator normalization and `RelPath` parent-component normalization; its behavior was checked against the pinned `crates/path/src/rel_path.rs` dependency. Schema URLs beginning with `.` or `~` are passed to the native delegate resolver unchanged.

## Preserved details and boundaries

The JSON adapter ignores the supplied latest-version argument when installing and requests the latest npm package, as upstream does. The package-version adapter selects the first matching release asset, preserves its optional digest, and follows the source's archive extension dispatch. An existing destination skips download/extraction/copy/cleanup. Otherwise copy precedes removal of every other entry. The cached version adapter returns the last directory entry encountered, including a directory or temporary-looking entry, and aborts/logs a failed entry. These behaviors are tested without real network or filesystem mutations.

The four original JSON tests are translated, with additional coverage for Unicode, malformed strings, package/composer error paths, requested URI defaults, schema union/proxy precedence, all supported release platforms, missing assets, npm decisions, installed/cached binaries, archive branches, early errors and retained-owner cancellation.

## Validation

The standard rank-600 gate compiles all production declarations with the latest unmodified V compiler and ownership enabled. It runs thirteen behavior groups, three negative ownership fixtures (adapter move, binary argument borrow escape, safe native admission) and an imported positive control, and repeats runnable checks under ASan/UBSan. Native resource counters verify actual cleanup; the shared gate does not enable LeakSanitizer and this module makes no global allocation-leak claim.

```v
import jsonlanguage

mut items := [jsonlanguage.CompletionItem{label: '"dark"'}]
jsonlanguage.unquote_filter_texts(mut items)
assert items[0].filter_text or { '' } == 'dark'
```
