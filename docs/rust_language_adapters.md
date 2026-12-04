# Rust language adapter translation (rank 108)

This V module translates all 35 production function bodies and all 36 production comments in `crates/languages/src/rust.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source's inline test module (lines 1437–2504) is excluded. Focused V regressions exercise the translated decisions.

## Ownership

Owned Rust strings, paths, vectors, JSON values, diagnostics, completions, task templates, cargo metadata, and binaries become owning V aggregates. Read functions accept references; modification uses `mut`; consuming parameters transfer ownership. All retained copies use explicit `.clone()`. `package_name_from_pkgid` borrows its input and returns an independently owned package-name copy. The private `split_off_suffix['a]` helper keeps its explicit borrowed lifetime within the parser. This safe ownership adaptation adds a copy compared with Rust's returned borrowed substring; see [the compiler limitation record](rust_language_compiler_limitations.md).

`Host` retains a real `sync.arc.Arc[NativeAdapter]`, replacing the captured Rust `Arc<dyn LspAdapterDelegate>` and native language context. Clones retain the same delegate; the adapter payload and callback are destroyed when the last owner drops. No raw pointer impersonates shared ownership. Native work is a blocking request/completion boundary: the handler must await its operation before returning. This keeps source-local sequencing and errors while leaving scheduling to the missing application runtime.

## External module placeholders

`placeholder_host()` compiles but returns explicit errors for native operations. Embed with `new_host(state, handler)`; the owned state and callback must retain the native delegate/language identity for as long as a Host clone exists.

| Request | Contract |
| --- | --- |
| log | Record the supplied level in path and message in text. Logging failures do not alter source decisions. |
| semantic_rules | Load rust/semantic_token_rules.json, validate UTF-8, parse the external SemanticTokenRules JSONC format; present=false means missing asset. |
| highlight | Run native Rust grammar highlighting; ranges and returned runs use UTF-8 byte offsets relative to the requested display range. Native missing grammar/configuration or parse failure returns empty runs (present=false is also accepted as an empty native highlight result); labels remain present. A disconnected handler returns an error. |
| highlight_id | Look up a native grammar highlight identifier. Missing grammar/name returns present=false and retains the source's optional-label suppression for this branch. |
| path_parent / path_join / path_file_name | Apply exact native Rust Path semantics, or normalized RelPath semantics when relative_path=true (manifest search). Parent/file-name use present=false for absent components; drive, UNC, and verbatim roots have no parent. Join appends text to path and returns the native result in text. |
| path_strip_prefix / path_equal | Apply native Path component comparison. Strip-prefix returns present=false on mismatch, otherwise component_count is the remaining path's component count. Equality returns its boolean in success. V retains all ancestor iteration and package/target selection. |
| parse_snippet | Parse the external Snippet syntax and supply text plus ordered tabstops; the final stop is the implicit end stop. Local V code handles nested placeholder rendering. |
| runnable_task | Deserialize the first argument as the external Runnable and convert it through the external runnable_to_task_template; invalid data returns an error or present=false. |
| language_server_command | Resolve the external LSP binary while honoring path lookup enabled, download disabled, prerelease disabled and the caller's cache guard. |
| shell_env / which / worktree_root / resolve_relative_path | Supply the delegate's environment, executable lookup, worktree root, and path resolution. |
| metadata | Return found or not_found; every other filesystem failure is an error. Override detection intentionally ignores such errors; manifest discovery propagates them. |
| canonicalize / manifest_exists / read_dir | Native filesystem operations. manifest_exists checks a non-directory path; read_dir retains native iteration order and fails on any entry error. |
| exec | Execute path with args, optional env, and current directory in text; pipe both streams. Return decoded stdout in text, lossy stderr in stderr and exit success. Cargo/schema output requires valid UTF-8; stdout_utf8_lossy=true requests lossy UTF-8 for rustup. |
| try_exec | Return an error for launch failure or unsuccessful exit. Success means execution completed, not merely dispatched. |
| latest_release | Query rust-lang/rust-analyzer with require_assets=true and the supplied prerelease flag. |
| read_binary_metadata | Decode external GithubBinaryMetadata; present=false means absent. |
| download | Download and verify expected digest; extract according to asset_kind at destination path. |
| make_executable / remove_matching / write_binary_metadata | Apply permission change, remove all siblings except text, then persist metadata_version=1 plus digest. remove_matching errors are ignored as in the external source utility. |

Native stdout decoding and grammar/snippet/JSONC parsers are external contracts, not substitute implementations. A connected application host is required for those services. Every source-local selection, merge, loop, sorting, path/target selection, task construction, diagnostics transformation, and error branch executes in V.

Native Path operations also require the host. This preserves Windows root/prefix semantics that V's generic os.dir does not provide. The source-local manifest, context, and metadata loops remain in V; target_info_from_metadata and test_fragment accept a borrowed Host to obtain those path operations. Linux regressions supply native-style paths plus explicit drive/UNC root responses. This exercises the host contract and root-stop decisions; a live Windows integration was not run.

## Preserved source details

- Toolchain override probing precedes PATH lookup; candidate binaries are validated with --help.
- Matching downloaded metadata permits reuse only after --version succeeds. Digest mismatch forces download.
- Cache lookup chooses the **last non-metadata entry in native directory order**, without sorting.
- Cargo target selection preserves the source's greater-than comparison for relative component counts, even though its comment says most specific. A matching target uses the manifest currently selected by that loop.
- Context computes a test fragment before fetching target metadata, using the newly empty context map; main.rs consequently falls back to --.
- Diagnostic sanitation strips the newline immediately before a closing inline-code backtick at line end; markup messages are left unchanged.
- Full function signatures, signature prefixes, snippets with nested tabstops, alias details, filter ranges, and symbol-kind highlighting retain source decisions.
- All nine cargo task templates retain ordering, tags, working directories, feature arguments, and custom target-directory insertion immediately after the cargo subcommand.

## Validation

Run `bash scripts/update_v.sh`, then `V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/validate_rust_language.sh`. The script checks and compiles with `-ownership`, builds a native shared library with every function emitted, runs 14 behavior groups with `-gc none`, and verifies four ownership fixtures: three expected move rejections and one retained-value/Arc acceptance run. Run `V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/sanitize_rust_language.sh` to exercise the same 14 behavior groups and retained-ownership fixture with GCC AddressSanitizer and UndefinedBehaviorSanitizer; leak detection is disabled for standard-library allocations under `-gc none`. Workflow artifacts record the actual unmodified compiler version and revision. The source audit independently compares bodies, comments, and provenance against the pinned Rust file.

The code is a modified derivative of Zed, copyright its contributors, licensed GPL-3.0-or-later. Native integration is not a complete Zed GUI/runtime.

Executed results for this port are recorded in [rust_language_validation.json](rust_language_validation.json). The native shared build, 14 behavior groups, all four ownership fixtures, and ASan/UBSan runs passed on the recorded unmodified V compiler.
