# Twenty ownership ports after rank 400 — batch 18

Completed **20 previously untranslated sources** from `top800.txt`: **753 production functions/declarations**, **814 original production comment tokens**, and **17,129 production-section Rust lines**. All selected ranks exceed 400. Their numbers were printed before translation, and parallel work was published incrementally to `main`.

## Selected sources

| Rank | Pinned Rust source | V module | Functions | Behavior groups |
| ---: | --- | --- | ---: | ---: |
| 427 | `crates/remote/src/transport/wsl.rs` | [wsltransport](../wsltransport) | 37 | 10 |
| 429 | `crates/gpui/src/interactive.rs` | [gpuiinteractive](../gpuiinteractive) | 44 | 5 |
| 431 | `crates/markdown/src/html/html_parser.rs` | [markdownhtmlparser](../markdownhtmlparser) | 26 | 7 |
| 433 | `crates/git_ui/src/git_panel/branch_mode.rs` | [gitbranchmode](../gitbranchmode) | 45 | 10 |
| 435 | `crates/edit_prediction_cli/src/synthesize.rs` | [predictionsynthesis](../predictionsynthesis) | 28 | 9 |
| 436 | `crates/gpui/src/elements/img.rs` | [gpuiimage](../gpuiimage) | 40 | 7 |
| 439 | `crates/debugger_ui/src/session/running/console.rs` | [debuggerconsole](../debuggerconsole) | 24 | 10 |
| 440 | `crates/gpui/src/app/context.rs` | [gpuiappcontext](../gpuiappcontext) | 64 | 11 |
| 441 | `crates/git_ui/src/blame_ui.rs` | [gitblameui](../gitblameui) | 17 | 8 |
| 444 | `crates/acp_tools/src/acp_tools.rs` | [acptools](../acptools) | 30 | 10 |
| 445 | `crates/project/src/image_store.rs` | [projectimagestore](../projectimagestore) | 48 | 9 |
| 446 | `crates/gpui_wgpu/src/wgpu_context.rs` | [wgpucontext](../wgpucontext) | 32 | 9 |
| 447 | `crates/git_ui/src/solo_diff_view.rs` | [gitsolodiff](../gitsolodiff) | 41 | 7 |
| 448 | `crates/gpui_web/src/platform.rs` | [webplatform](../webplatform) | 74 | 7 |
| 454 | `crates/editor/src/debugger_hover.rs` | [debuggerhover](../debuggerhover) | 29 | 8 |
| 455 | `crates/edit_prediction_cli/src/anthropic_client.rs` | [predictionanthropic](../predictionanthropic) | 24 | 8 |
| 456 | `crates/edit_prediction_metrics/src/main.rs` | [predictionmetricscli](../predictionmetricscli) | 24 | 8 |
| 457 | `crates/extensions_ui/src/components/extension_card.rs` | [extensioncard](../extensioncard) | 27 | 7 |
| 459 | `crates/tab_switcher/src/tab_switcher.rs` | [tabswitcher](../tabswitcher) | 31 | 8 |
| 460 | `crates/gpui/src/color.rs` | [gpuicolor](../gpuicolor) | 68 | 11 |

The [selection proof](top800_after400_batch18_selection_proof.json) verifies that these sources had no primary translation map, completion claim, reservation, or existing target module at immutable baseline `7611351f63f4d0207eac988f983ba91d1bc4bbbe`. That baseline contained **747/800** completed source paths. The final [coverage report](top800_after400_batch18_coverage.json) attributes this batch's twenty additions separately from concurrent additions.

Every source is pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, with its Git blob recorded in the [selection manifest](top800_after400_batch18_selection.json). Each `docs/<module>_translation.json` maps all production functions and records the exact production ranges and source comments. The audit compares these against the pinned Rust checkout, excluding source test-only sections. The V behavior suites separately exercise the translated behavior.

## Ownership and integration decisions

All production builds use actual `v -ownership`, `-gc none`, and `-no-skip-unused`. Owned strings, vectors, callback captures, task payloads, requests, handles, and results retain concrete V owners. Shared native resources use explicit Arc clones; weak observers use actual Weak handles. Native destructors, subscriptions, leases, tasks, cancellation, and transaction scopes have explicit contracts and release tests.

The current V compiler does not reproduce every Rust lifetime rejection. Observed storage-lifetime gaps are closed by the port representations and documented in the individual adapter guides:

- GPUI input accessors borrow from a concrete owning receiver. The negative fixtures cover escaping path and keyboard-event payloads, including owned keystroke storage.
- Color values remain copyable scalars with their source layout and numeric behavior. Serialized color text has an explicit owner, allowing a meaningful moved-value rejection.
- Metrics argument access returns an owned argument value containing independent text. The returned value remains valid when the argument vector is moved or destroyed.
- App contexts retain the native App handle they use while recording the source origin lifetime. Entity borrow guards retain their App and lease. Their exposed App views own a retained native handle; sanitizer tests explicitly move the outer owners before using the surviving guarded state.
- Optional callbacks/resources use explicit owning slots where necessary. Shared UI and image-store state has deterministic final-release cleanup. Source weak-versus-strong capture decisions, current-window resolution, pending activation, and callback retention remain local V behavior.

The compiler is unchanged. The combined example preserves source-rank import order: this compiler reports moved Anthropic message parameters with the reverse synthesis/Anthropic order, although the function bodies and assertions are unchanged. The [toolchain record](top800_after400_batch18_toolchain.md) documents this observed integration constraint. Cleanup-sensitive branches are expressed through ordinary owning helpers and explicit destructors where required by its current code generation. Runtime checks assert final releases and Weak expiration; successful compilation alone is not treated as proof of correct cleanup.

## Translated behavior

The ports retain the source algorithms, decisions, ordering, and failure handling. Examples include HTML traversal with an explicit work stack tested at 12,000 nested elements; color conversion, parsing, numeric ordering and C layout; input-event views; image frame timing and caches; coalesced image loading and exact remote byte counts; tab and branch lifecycle behavior; debugger console evaluation/output ordering; Git blame and diff callbacks; native/browser GPU adapter ranking, fallback, error observation, and headless recovery; and prediction parsing, reports, synthesis, streaming, caching, and transaction behavior.

Missing operating-system, GPU, browser, App/Window, editor, filesystem, RPC, database, codec, and sibling operations have typed adapter interfaces. Their contracts specify native ownership and error handling; concrete native implementations are still required. They do not replace the translated algorithms with success stubs. Each module's `docs/<module>_adapters.md` distinguishes its local logic from the external implementation that a complete editor integration must supply.

## Verified results

| Check | Result |
| --- | ---: |
| Selection eligibility and exact production source audits | 20 passed |
| Full production module compilation | 20 passed |
| Behavior test functions/groups | 169 passed |
| Expected ownership rejections | 27 passed |
| Imported positive ownership controls | 20 passed |
| Behavior suites and positives under ASAN/UBSAN | Passed |
| Combined twenty-module executable | Passed normally and under ASAN/UBSAN |

The [aggregate receipt](top800_after400_batch18_validation.json) verifies the unchanged module, dependency, source-map, validation-input, and compiler fingerprints of the individual fresh gates, then freshly builds and runs the [combined example](../examples/top800_after400_batch18/main.v). Its execution model is **verified module gates and fresh combined execution**. It does not describe the previously completed module suites as a second execution.

Negative ownership fixtures must fail at their marked source line with the recorded diagnostic. Imported positive controls must compile and execute normally and with sanitizers. The separate [publication proof](top800_after400_batch18_publication.json) compares the actual committed files with these execution receipts. Each completed module also has `docs/top800_after400_batch18_<module>_validation.json`.

## Toolchain and reproduction

Compiler: **V 0.5.3 076d37f**, full unmodified upstream revision `076d37f0e3a365a2edf523bf477f37d21844a12c`. The [toolchain record](top800_after400_batch18_toolchain.md) contains its executable SHA-256 and validation details.

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

The combined build additionally uses `-parallel-cc` with `VJOBS=1`. Sanitizer builds add AddressSanitizer and UndefinedBehaviorSanitizer. Runtime configuration is `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Targeted resource checks remain enabled; global leak detection is not claimed.

With a Zed source checkout at the pinned revision:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top800_after400_batch18.py /path/to/pinned/zed --sanitizers --output build/batch18_fresh_validation.json
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/collect_top800_after400_batch18.py /path/to/pinned/zed --report build/batch18_fresh_validation.json --output build/batch18_fresh_collection.json
```

Future compiler refreshes generate new validation identities. The published receipts describe the exact compiler above. Individual gates can use `--module <name>` and be collected with repeated `--report` arguments, with the newest gate for a module placed last.

## Publication

Validated groups were published to `main` with expected-parent checks and non-forced updates. Concurrent commits were incorporated without overwriting their files. Selection proof, modules, corrected integration behavior, and aggregate evidence have separate commits. Publication and coverage records name their immutable source snapshot; coverage measures completed pinned source paths and does not claim that every Zed feature is attached to a running desktop editor.
