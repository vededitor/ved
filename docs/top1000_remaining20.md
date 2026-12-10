# Twenty-source V ownership translation batch

All twenty file numbers were printed before translation began:

**821, 825, 828, 829, 831, 833, 834, 840, 969, 970, 971, 972, 973, 974, 975, 976, 977, 978, 979, 980.**

Eight entries had earlier reservation records but no module or translation map on baseline `6f2415f0e36a1a926d648f2f2ce0e59dc26fae03`. The twelve sources at 969–980 had no primary translation. Rank 959 was excluded because its supporting implementation already exists in `uilabel`. The [selection manifest](top1000_remaining20_selection.json) and [baseline proof](top1000_remaining20_selection_proof.json) record the source identities and checks.

The source is pinned to Zed revision [`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb), matching `top1000.txt`. Every downloaded source was verified against its Git blob SHA. Parallel workers translated four groups of five files.

## Sources and coverage

The source maps cover **176 production functions/declarations, 222 original production-section comments and 5,448 production-section Rust lines**. Inline test modules and test-support-only functions are excluded consistently with the ranking instructions. Each module includes the translated implementation, original-comment provenance, behavior tests, imported ownership controls, `docs/<module>_translation.json`, and `docs/<module>_adapters.md`.

| Rank | Rust source | V module | Functions / declarations | Comments |
|---:|---|---|---:|---:|
| 821 | `tooling/xtask/src/tasks/gpui/registry.rs` | [gpuiregistry](../gpuiregistry) | 7 | 0 |
| 825 | `crates/which_key/src/which_key.rs` | [whichkey](../whichkey) | 6 | 9 |
| 828 | `crates/debugger_ui/src/persistence.rs` | [debuggerpersistence](../debuggerpersistence) | 11 | 0 |
| 829 | `crates/diagnostics/src/diagnostic_renderer.rs` | [diagnosticrenderer](../diagnosticrenderer) | 9 | 0 |
| 831 | `crates/tabular_data_preview/src/table_data_engine/filtering_by_column.rs` | [tablecolumnfilter](../tablecolumnfilter) | 9 | 23 |
| 833 | `crates/util/src/shell_env.rs` | [utilshellenv](../utilshellenv) | 8 | 21 |
| 834 | `crates/edit_prediction/src/fim.rs` | [predictionfim](../predictionfim) | 5 | 4 |
| 840 | `crates/vim/src/digraph.rs` | [vimdigraphinput](../vimdigraphinput) | 7 | 3 |
| 969 | `crates/language_models/src/settings.rs` | [lmprovidersettings](../lmprovidersettings) | 2 | 2 |
| 970 | `crates/benchmarks/benches/markdown_renderer.rs` | [markdownrendererbench](../markdownrendererbench) | 21 | 1 |
| 971 | `crates/settings_ui/src/pages/audio_test_window.rs` | [audiotestwindow](../audiotestwindow) | 8 | 2 |
| 972 | `crates/gpui/examples/image_gallery.rs` | [imagegalleryexample](../imagegalleryexample) | 9 | 0 |
| 973 | `crates/project/src/lsp_store/rust_analyzer_ext.rs` | [rustanalyzercommands](../rustanalyzercommands) | 5 | 5 |
| 974 | `crates/workspace/src/workspace_settings.rs` | [workspacesettings](../workspacesettings) | 8 | 22 |
| 975 | `crates/gpui_macos/src/screen_capture.rs` | [macscreencapture](../macscreencapture) | 9 | 6 |
| 976 | `crates/mermaid_render/src/mermaid_render.rs` | [mermaidcore](../mermaidcore) | 2 | 68 |
| 977 | `crates/fuzzy/src/paths.rs` | [fuzzypaths](../fuzzypaths) | 15 | 4 |
| 978 | `crates/gpui/src/app/headless_app_context.rs` | [headlessappcontext](../headlessappcontext) | 27 | 49 |
| 979 | `crates/benchmarks/benches/display_map.rs` | [displaymapbench](../displaymapbench) | 4 | 0 |
| 980 | `crates/settings/src/settings_file.rs` | [settingsfile](../settingsfile) | 4 | 3 |

## Ownership and UI2

All production and test builds use V ownership mode. Borrowed reads use reference receivers/parameters. Owned inputs transfer into tasks, result objects and callbacks. Immutable shared identities and native leases use `sync.arc.Arc`; subscriptions that must not retain their source use `Weak`. Scalar native handles have owning release tokens. Named borrowed lifetimes remain visible in the headless context API.

The UI boundary is UI2 throughout. The new modules do not import Rust UI. UI2 host contracts describe rendering, event scheduling, audio, image loading and native screen capture without inventing successful external effects. Missing sibling/native functions are explicit typed placeholders with error or callback behavior documented per module. The selected-file decisions, filtering, formatting, state transitions, matching, task routing and cleanup remain in V.

Runtime testing and independent source review resolved several ownership-sensitive cases: borrowing optional values without consuming their owners, retaining display-map snapshots after setup, closing watcher result senders on completion/cancellation, once-only settings updates, cancellation of native load tasks, and disposal of abandoned native completion results. Release counters and Arc/Weak assertions cover selected final-owner paths in addition to sanitizer execution.

The shell capture adapter retains its command/process owners, closes the parent's pipe writer before reading to EOF, and releases process and pipe resources on success and early errors. Its parser validates every JSON member before duplicate-key replacement and rejects invalid Unicode scalar values. Other compatibility checks preserve Rust's slash-first relative-path ordering, saturating float-to-integer casts, and optional leading `+` in a numeric random seed.

There is one small supporting edit to `workspacecontent/json.v`: its aliases decoder fills the owning map through a mutable helper before returning it. The public API and JSON behavior are unchanged. The workspace settings suite covers alias round trips, continued use of the decoded owner and invalid-container errors.

## Validation and reproduction

The [final validation report](top1000_remaining20_validation.json) is authoritative for current files. It verifies each module's exact source/dependency fingerprints against a completed gate and freshly builds/runs the single [combined example](../examples/top1000_remaining20/main.v), normally and under AddressSanitizer/UndefinedBehaviorSanitizer. Individual receipts record all behavior groups and imported positive/negative ownership checks. Historical receipts may describe earlier revisions; the collector selects only receipts matching the current bytes.

The completed checks cover **98 behavior groups, 23 imported positive ownership controls and 25 expected ownership rejections** across the twenty modules. Every module's behavior suite passes both normal and ASan/UBSan execution. The combined normal and sanitizer executables both print `All 20 translated modules passed the combined ownership example.`

Validation uses the latest unmodified upstream compiler selected for this batch, **V 0.5.3 `ed03b9e`**, revision `ed03b9e733efb2351b89811145d17f7163052019`, built with `-prod -d ownership -prealloc -parallel-cc`. The [toolchain record](top1000_remaining20_toolchain.json) records the compiler and build-log hashes. No historical compiler patch, downgrade or ownership bypass was used.

Core build flags are `-ownership -gc none -no-skip-unused -W`, with GCC, no compiler cache, and explicit module search paths. ASan/UBSan runs use `-fsanitize=address,undefined`; leak detection is disabled. Native release/cancellation tests establish the specifically tested ownership paths, not a general absence of leaks or equivalence to every Rust borrow-checker rule.

```sh
python3 scripts/fetch_top1000_remaining20_sources.py
V_COMPILER=/absolute/path/to/latest/v \
  python3 scripts/validate_top1000_remaining20.py --sanitizers \
  --output docs/top1000_remaining20_fresh_validation.json
```

To reuse unchanged completed module gates and rebuild the combined program:

```sh
V_COMPILER=/absolute/path/to/validated/v \
  python3 scripts/collect_top1000_remaining20.py
```

The collector requires the same compiler executable and unchanged source/audit inputs as the chosen receipts. A newer compiler should run the full validation command first. `TRANSLATION_BUILD_ROOT` can place temporary compiler outputs on a larger writable volume.

The upstream ownership compiler could not build its own `v fmt`/`v test` helper tools because those helper sources triggered ownership diagnostics. Tests were compiled directly as executables with ownership enabled, then executed; no helper failure was counted as a passing test.

## Remaining external attachments

These gates establish compilation and the documented behavior of the twenty translated modules. They do not establish full desktop integration for every external service. Native UI2 rendering, device I/O, real filesystem event streams, process/HTTP services, ScreenCaptureKit and several editor sibling services require the documented adapters. The fuzzy path executor preserves the source's partitions and results but runs its portable partitions sequentially until an actual UI2 parallel executor is attached. Benchmark tests validate workload/call semantics and lazy iteration, not native timing equivalence.

The work is published incrementally to `main`. The requested repository URL now redirects from `vlang/zed.v` to `vededitor/ved`; publication follows that redirect and keeps the requested branch.
