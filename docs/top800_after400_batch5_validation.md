# Twenty additional ownership translations after rank 400

All **20 previously untranslated sources** in the [batch-five selection](top800_after400_batch5_selection.json) are complete. Ranks 1–400 of `top800.txt` were excluded. Selection was reserved against repository snapshot `115fd496c8e34b17681179cb7395b31406d89f89`; the Rust sources are pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Parallel agents translated separate modules, and completed ports were published incrementally to `main` with compare-and-swap branch updates that preserve concurrent work.

The source audit accounts for **418 production functions or required declarations**, **274 production comment tokens**, and **8,257 production-section Rust lines**. Function maps point to V declarations in the translated modules. Original production comments remain in implementation files or indexed source-comment files. Upstream test-only sections are outside this production inventory; the V suites exercise the translated behavior and ownership.

## Sources and checks

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 745 | `crates/workspace/src/status_bar.rs` | [`workspacestatusbar`](../workspacestatusbar/) | 27 | 31 | 7 | 3 |
| 749 | `crates/dap/src/adapters.rs` | [`dapadapterregistry`](../dapadapterregistry/) | 36 | 21 | 10 | 4 |
| 750 | `crates/workspace/src/searchable.rs` | [`workspacesearchable`](../workspacesearchable/) | 65 | 4 | 8 | 3 |
| 752 | `crates/recent_projects/src/sidebar_recent_projects.rs` | [`sidebarrecentprojects`](../sidebarrecentprojects/) | 15 | 0 | 10 | 3 |
| 753 | `crates/editor/src/editor_settings.rs` | [`editorsettingscore`](../editorsettingscore/) | 7 | 36 | 6 | 2 |
| 755 | `crates/fuzzy_nucleo/src/paths.rs` | [`fuzzynucleopaths`](../fuzzynucleopaths/) | 18 | 8 | 6 | 2 |
| 758 | `crates/project/src/environment.rs` | [`projectenvironment`](../projectenvironment/) | 14 | 17 | 9 | 3 |
| 761 | `crates/gpui/src/debug_overlay.rs` | [`gpuidebugoverlay`](../gpuidebugoverlay/) | 15 | 23 | 6 | 2 |
| 762 | `crates/zed/src/zed/app_menus.rs` | [`zedappmenus`](../zedappmenus/) | 1 | 1 | 5 | 2 |
| 764 | `crates/gpui_web/src/dispatcher.rs` | [`webdispatcher`](../webdispatcher/) | 22 | 26 | 9 | 3 |
| 768 | `crates/edit_prediction/src/data_collection.rs` | [`predictiondatacollection`](../predictiondatacollection/) | 7 | 5 | 16 | 5 |
| 769 | `crates/agent_servers/src/custom.rs` | [`customagentserver`](../customagentserver/) | 14 | 1 | 7 | 3 |
| 771 | `crates/mistral/src/mistral.rs` | [`mistralclient`](../mistralclient/) | 15 | 3 | 6 | 3 |
| 772 | `crates/git_ui/src/git_runtime_diagnostics.rs` | [`gitruntimediagnostics`](../gitruntimediagnostics/) | 9 | 42 | 6 | 2 |
| 775 | `crates/repl/src/repl_store.rs` | [`replstorecore`](../replstorecore/) | 26 | 5 | 7 | 2 |
| 776 | `crates/edit_prediction_ui/src/edit_prediction_context_view.rs` | [`predictioncontextview`](../predictioncontextview/) | 12 | 2 | 9 | 3 |
| 778 | `crates/repl/src/repl_sessions_ui.rs` | [`replsessionsui`](../replsessionsui/) | 12 | 17 | 8 | 2 |
| 784 | `crates/sidebar/src/thread_switcher.rs` | [`threadswitcher`](../threadswitcher/) | 29 | 1 | 7 | 2 |
| 797 | `crates/platform_title_bar/src/platform_title_bar.rs` | [`platformtitlebar`](../platformtitlebar/) | 17 | 18 | 7 | 3 |
| 798 | `crates/extension/src/extension_host_proxy.rs` | [`extensionhostproxy`](../extensionhostproxy/) | 57 | 13 | 11 | 2 |

Each module includes `docs/<module>_translation.json`, `docs/<module>_adapters.md`, behavior tests, ownership fixtures, and a completed validation receipt. The selection links each source to its receipt.

## Validation result

The [aggregate receipt](top800_after400_batch5_validation.json) verifies all twenty completed module receipts against the final source bytes, complete fixture file sets, function/comment maps, transitive local dependency hashes, validation scripts, and compiler identity. It then freshly compiles and executes the [combined twenty-module example](../examples/top800_after400_batch5/main.v) normally and under AddressSanitizer/UndefinedBehaviorSanitizer.

- All **20 complete production modules** compile, including declarations unused by the examples.
- **160 behavior groups** pass normally and under ASAN/UBSAN.
- **54 negative ownership fixtures** fail at the exact intended diagnostic lines.
- **20 imported positive controls** compile and run normally and under ASAN/UBSAN.
- The combined executable imports and exercises **all 20 modules**, passing normal and sanitized execution.
- The validation runner rejects assertion failures and memory diagnostics even when a generated test runner exits with status zero.

Compiler: **V 0.5.3 7f191cf**, upstream revision `7f191cfec4a8ec331110b5d2b7d513b8bd8f893f`. The compiler sources are unmodified. The explicit `v_ownership` executable's embedded revision and SHA-256 are recorded and checked again during finalization. All production, test, positive-control, and combined builds use:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Ambient compiler/test filters are cleared. Sanitized runs use `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Process-wide leak scanning is disabled; targeted Weak-expiry and exact-once resource counters cover the reviewed cleanup paths. Linux is the validated native platform.

## Ownership and behavior decisions

Owned requests, tasks, event payloads, menu trees, and callback captures move into their consumers. Borrowed getters use explicit receiver-bound lifetimes where the API exposes a view. Shared entities and immutable payloads retain real `sync.arc` allocations, with Weak handles for callbacks that must not retain the originating view. Rust Copy scalars remain copyable; non-Copy records retain their ownership constraints.

Current compiler cleanup behavior requires explicit release on some paths involving generic shared payloads, interface dispatch, and owned parameters borrowed through `Arc.get()`. Concrete drop implementations, guarded cleanup, and explicit task cancellation preserve the affected ownership paths. Regression tests check final-owner expiry and exactly-once cleanup on normal completion, error returns, replacement, cancellation, and expired weak references. The compiler was not patched and garbage collection remains disabled.

Review fixes include preserving shared diagnostic/configuration owners across clones, releasing replaced registry entries and drained collections, avoiding accidental moves from persistent optional fields, and cloning owned environment entries before deletion. Menu installation releases its consumed tree even on an unavailable-host error. REPL refresh and session shutdown retain source ordering while releasing pending job captures and session resources. Prediction capture releases the original optional context strings and explicitly frees rendered diffs rejected by the final size cap.

Behavior coverage includes platform/AI menu branches, editor-setting fallbacks and enum conversion, DAP wire serialization and null/absent distinctions, fuzzy path postprocessing, environment merge/cache logic, Mistral models and streaming codecs, REPL kernel selection and refresh ordering, status/search/sidebar UI state, extension-host forwarding, and prediction context formatting and capture. Each module's receipt lists its test files, ownership controls, and dependency fingerprints.

## Integration boundaries

Typed adapters make missing sibling and native services explicit. Source-local algorithms and state transitions execute in V; each module's `docs/<module>_adapters.md` identifies the service operations that still require native integration and the behavior of unconnected implementations.

These boundaries include GPUI rendering and entity/executor access, browser worker scheduling, native fuzzy matching, syntax and unified-diff services, project filesystem and shell operations, HTTP transports, database and application settings services, and Jupyter/agent processes. Async source operations use owned deferred tasks or documented synchronous callback boundaries. The tests supply deterministic service implementations to exercise sequencing, failure handling, state changes, and resource release. These checks validate the translated modules and their combined executable; they do not constitute a build or end-to-end run of the complete native Zed editor.

## Reproducing checks

Use a Zed source checkout at the pinned revision above with all selected source files available. Refresh and build the unmodified compiler using the repository script, then build its explicit ownership entry point:

```sh
./scripts/update_v.sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership -gc none -prealloc \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
python3 scripts/validate_top800_after400_batch5.py /path/to/pinned/zed \
  --sanitizers --output build/top800_after400_batch5_fresh_validation.json
```

That command freshly runs every module and the combined example. The committed aggregation workflow records completed per-module gates with `record_top800_after400_batch5.py`, then uses `finalize_top800_after400_batch5.py` to verify frozen receipts and freshly execute the combined program. [Published-file verification](top800_after400_batch5_publication.json) compares complete module/dependency file sets and all validated hashes against an immutable Git commit; publication verification is distinct from rerunning native integration.

## Attribution

These are modified V translations of Zed, copyright its contributors, at the pinned source revision. The source crates for `gpuidebugoverlay` and `webdispatcher` declare **Apache-2.0**. Their production files retain Apache SPDX headers; the upstream license and notice are retained in [LICENSES/Apache-2.0.txt](../LICENSES/Apache-2.0.txt). The remaining eighteen source crates declare **GPL-3.0-or-later**, retained in [LICENSE](../LICENSE).
