# Python language support (rank 65)

`pythonlang` translates production lines 1–3023 of `crates/languages/src/python.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`: 108 function bodies, 77 comments, 137 macro sites, 110 closures, two derives and 13 separate async blocks. The trailing Rust tests are excluded according to `top 200.txt`. All production comments are retained in `source_comments.v`; explanations also accompany the corresponding V logic.

The module implements completion sorting/labels, Python server configurations, Ruff schema conversion, manifest selection, task contexts/templates, environment ranking/conversion/activation, environment overrides/cache, and installation orchestration for Ty, Pyright, PyLSP, BasedPyright, Ruff and Pyrefly. Identical adapter methods share implementations selected by `ServerKind`; every original method is mapped in `python_translation_map.json`.

## Ownership and scheduling

Compile using actual V `-ownership`. Owning strings/collections remain owning values. Read methods use `&` receivers/parameters, mutation uses `mut`, and retained snapshots clone independent storage. `Native` contains a real `sync.arc.Arc[NativeResource]`. Its numeric ID is only a dispatch key; its final owner calls the supplied release callback. `Host` requires native leases or explicit `static_context: true`.

Missing native services have typed `Request`/`Reply` contracts. The default callback returns a missing-adapter error and executes no processes or downloads. Native operations return their actual results. Source-local choices, iteration, ordering, merging, retries and result checks remain V code.

Source async methods use synchronous `Host.request(context_id, &Request) !Reply` calls. A host must wait for the native outcome or pump its scheduler until the outcome is available. The caller owns its Adapter/provider, borrowed for the whole operation; consequently Host/native context leases survive every sequential wait. Requests own captured data, and callbacks may borrow them only until return. Any native work retained after return must clone its captures and leases. Scheduler placement, cancellation delivery and GPUI foreground/background execution remain integration boundaries. This explicitly replaces `Arc<Self>` async captures with caller ownership and whole-call borrowing; it does not pretend to implement GPUI's executor.

PyLSP's `OnceCell<Result<Arc<Path>, String>>` is an exclusive `mut Adapter` cache. Both its first success and its first failure are cached and cloned for later callers. Ruff's mutex guard is a separate move-only `CachedBinaryGuard`. Command resolution consumes it; named owning request storage releases the request lease before schema-process execution.

## EnvironmentApi scoped borrows

The pinned compiler admitted source moves after some functions returned structs containing references, including a named-lifetime map field. No dangling probe was executed. The production API avoids that unsupported pattern: `EnvironmentApi` owns only `global_search_locations`; each method explicitly borrows the project map and Host for its call. All returned strings/arrays are owned copies. The enclosing provider operation retains its input borrows throughout its native work.

Calls associated with one cache must use the same logical environment and Host. PET discovery/resolution must honor the translated EnvironmentApi overrides using the supplied project environment and cannot retain a borrowed Request. Initial `PATH` entries are cached immediately, even if nonexistent. Only an empty cache invokes process `PATH`/`Path`, appends unique PET defaults and filters nonexistent locations. `HOME` overrides `USERPROFILE`, then PET's native home. Explicit project values, including empty strings, override native environment variables.

## Native and sibling contracts

| Request family | Host responsibility |
| --- | --- |
| `path_*`, `relative_path`, `split_paths`, `norm_case` | Exact pinned Path/PathBuf/RelPath behavior for the selected platform. Preserve roots, empty parent components, non-UTF-8 Unix paths and Windows native path encoding. Convert display/UTF-8/URI only when requested. Return component counts and signed native path ordering. |
| Filesystem requests | Implement source filesystem/PET utilities, one-line UTF-8 reads, native directory order, executable permissions and cleanup. `exists.has_directory` distinguishes unconstrained lookup from explicit file/directory lookup. `remove_except` keeps `other_path` and follows upstream `remove_matching` logging/error behavior. |
| `settings`, `task_settings`, `terminal_settings`, `active_toolchain` | Supply actual settings/GPUI snapshots. `settings.present` distinguishes absent settings from explicit null. Terminal venv settings supply their Conda manager; absence selects Auto. |
| `semantic_rules` | Load `python/semantic_token_rules.json`, validate UTF-8 and parse comment-tolerant settings JSON. Source assertion failures become explicit boundary errors. |
| `highlight`, `filtered_label` | Native highlighting and `CodeLabel::filtered`. The latter receives text, original label byte length in `depth`, optional filter text and runs. Unsupported kinds differ from supported kinds without highlights. |
| `which`, `shell_env`, `try_exec`, `process`, `download_dir` | Delegate lookup/environment and actual native processes. `try_exec` errors on validation failure; `process` returns stdout and exit success, with spawn/output errors propagated. `other_path` is the working directory. Ruff captures stdout/stderr. |
| `latest_release`, `download`, metadata requests | Pinned release selection, archive extraction, checksum validation and metadata serialization. Release queries require assets and exclude prereleases. Metadata version is 1 with optional expected digest. |
| Node/npm requests | Exact NodeRuntime/delegate methods. `npm_should_install` uses `VersionStrategy::Latest(version)`. Fetch intentionally installs the package's latest version, matching source behavior. |
| `pet_discover`, `pet_resolve` | Configure source PET locators, including Conda and Poetry, apply EnvironmentApi overrides and return native environment records. Discovery receives workspace ancestors in order; V owns sorting/conversion/dedup. Resolution prefers `resolved[0]` over discovered `environment`. |
| Environment serialization | Exact PET PythonEnvironment serde, including native path encoding, enum validation and all `extra` fields. V performs wrapper flattening and optional activation-map handling. BasedPyright validates only PET environment data, not wrapper activation scripts. |
| Shell operations | Pinned `try_quote` and `activate_keyword`; unsafe-to-quote names return absent. V decides activation commands and never falls back to `activate base`. |
| `language_server_command` | Ruff command resolution consumes its guard with path lookup enabled, binary downloads disabled and prereleases disabled. |
| `log` | Deliver diagnostics at their supplied level; missing logging is ignored as in source logging's non-result interface. |

## Preserved details and dependency checks

Nested Pyright analysis settings win conflicts with legacy flat settings; both sections receive the merged object. Pyright replaces a scalar `python` section when inserting a picked interpreter, while BasedPyright preserves it. BasedPyright disables organize imports for Ruff and defaults to standard type checking. PyLSP only uses default plugins when user settings are absent and preserves explicit Jedi/Mypy settings.

Environment sorting is stable: declaration name, reverse subproject/worktree distance, environment priority, Conda prefix, then executable path. Adjacent dedup compares **name, path and language_name only**. The pinned Toolchain PartialEq explicitly excludes JSON metadata from equality. Five task templates preserve Rust defaults and exact `"$VARIABLE"` quoting. `show_summary`/`show_command` are false under derived Default; serde's `default_true` affects deserialization only.

Unicode trim reuses `utilpaths.trim_unicode` for declarations and Ruff enums. The Python executable probe uses ASCII trim, matching source `trim_ascii()`. Archive installers preserve digest-check/revalidation order, redownload behavior, permission changes, cleanup and metadata writes.

Verified dependencies at the pinned revision:

- `crates/task/src/task.rs`, blob `75d50938f861c1034c8602aea267c6ea4da14295`: task-variable spelling.
- `crates/task/src/task_template.rs`, blob `635715c0be19a79dfbb7459de8171325cd9e7f12`: complete task fields/defaults.
- `crates/util/src/shell.rs`, blob `65f68cdf50692cbbeb3ab8919de01181933834ff`: shell serde keys/system default.
- `crates/github_releases/src/releases.rs`, blob `1074d97c8750bf8b68e72dfff9ee4fec6da0c35e`: require-assets/prerelease argument order.
- `crates/language_core/src/toolchain.rs`, blob `66e9fba27c7c9d248c6c2ae15cb828ac16ed2a31`: identity-only Toolchain PartialEq.

Focused tests use deterministic in-memory host callbacks and perform no real network/package installation. See `python_validation.json`, `python_ownership_validation.json`, and `python_compiler_limitations.md` for measured gates and limits.
