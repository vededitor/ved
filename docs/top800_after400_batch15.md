# Twenty ownership ports after rank 400 — batch 15

Completed **20 previously unclaimed source-file ports** from `top800.txt`, preserving all **387 production functions/declarations**, **548 production comment tokens**, and **12,403 production source lines** in their translation inventories. All selected ranks are greater than 400.

The [selection manifest](top800_after400_batch15_selection.json) is complete. The [eligibility proof](top800_after400_batch15_selection_proof.json) checks primary maps, partial claims, reservations and existing module directories at baseline `6024e561fef76e39ef5e3a86d358ff6a2893cb1a`. The pinned Zed source revision is `1ee5d079e0c70319134f3579db345be210b808bb`; each translation map records the exact source Git blob, production ranges, function targets and comment inventory.

## Translated files

| Rank | Rust source | V module | Production functions/declarations |
|---:|---|---|---:|
| 428 | `crates/gpui/src/svg_renderer.rs` | [`gpuisvgrenderer`](../gpuisvgrenderer) | 19 |
| 473 | `crates/extension/src/extension_builder.rs` | [`extensionbuilder`](../extensionbuilder) | 13 |
| 488 | `crates/language_models/src/provider/deepseek.rs` | [`deepseekprovider`](../deepseekprovider) | 29 |
| 492 | `crates/extension_cli/src/main.rs` | [`extensioncli`](../extensioncli) | 10 |
| 496 | `crates/dap_adapters/src/javascript.rs` | [`javascriptdap`](../javascriptdap) | 12 |
| 511 | `crates/search/src/text_finder.rs` | [`searchtextfinder`](../searchtextfinder) | 27 |
| 523 | `crates/language_models/src/provider/open_ai.rs` | [`openaiprovider`](../openaiprovider) | 33 |
| 534 | `crates/gpui_macos/src/events.rs` | [`macosevents`](../macosevents) | 6 |
| 535 | `crates/edit_prediction_cli/src/openai_client.rs` | [`predictionopenaiclient`](../predictionopenaiclient) | 24 |
| 547 | `crates/gpui/examples/native_view.rs` | [`nativeviewexample`](../nativeviewexample) | 13 |
| 559 | `crates/benchmarks/benches/edit_file_tool.rs` | [`editfilebenchmark`](../editfilebenchmark) | 17 |
| 561 | `crates/project/src/bookmark_store.rs` | [`projectbookmarkstore`](../projectbookmarkstore) | 24 |
| 568 | `crates/editor/src/bookmarks.rs` | [`editorbookmarks`](../editorbookmarks) | 24 |
| 571 | `crates/language_models/src/provider/vercel_ai_gateway.rs` | [`vercelgatewayprovider`](../vercelgatewayprovider) | 31 |
| 574 | `crates/repl/src/kernels/wsl_kernel.rs` | [`wslkernel`](../wslkernel) | 15 |
| 576 | `crates/editor/src/code_actions.rs` | [`editorcodeactions`](../editorcodeactions) | 15 |
| 578 | `crates/gpui_macos/src/display_link.rs` | [`macosdisplaylink`](../macosdisplaylink) | 26 |
| 585 | `crates/editor/src/split_editor_view.rs` | [`spliteditorview`](../spliteditorview) | 21 |
| 597 | `crates/context_server/src/client.rs` | [`contextserverclient`](../contextserverclient) | 19 |
| 600 | `tooling/perf/src/main.rs` | [`perfcli`](../perfcli) | 9 |

Every module has `docs/<module>_translation.json` and `docs/<module>_adapters.md`. Original comments are retained in each module's `source_comments.v`, with source-line references. Additional V comments explain ownership adaptations.

## Ownership model

Rust owned strings, vectors, state and task captures become V owners. Borrows use `&`, `mut` and named apostrophe lifetimes where they escape through returned views. Shared Rust `Arc`/`Weak` handles use explicit `sync.arc` owners and clones. Owned interface containers, native resources, subscriptions and cancellation guards have explicit teardown behavior. Destructors and `drop_owned` transfers release resources on both success and early-error paths.

Concrete lifecycle checks cover native WebKit focus handles, temporary SVG trees, bookmark borrows, deferred editor callbacks, streamed provider state, context-server subscriptions and cancellation, partially acquired WSL sockets/processes, and per-window dispatch sources. The macOS display registry deliberately retains one native link per display, as the Rust source requires because CoreVideo stop does not join the callback thread.

## Validation results

The [aggregate report](top800_after400_batch15_validation.json) verifies the current module/dependency/source-map fingerprints against all individual execution reports and then freshly compiles and runs the [combined example](../examples/top800_after400_batch15/main.v).

| Check | Result |
|---|---:|
| Source-file eligibility and exact source audit | 20 passed |
| Production module compilation | 20 passed |
| Behavior test functions/groups | 111 passed |
| Expected ownership rejections | 23 passed |
| Positive ownership controls | 20 passed |
| Behavior suites and positive controls with ASan/UBSan | Passed |
| Combined example importing all twenty modules | Passed normally and with ASan/UBSan |

Individual receipts are `docs/top800_after400_batch15_<module>_validation.json`. The aggregate execution model is **verified module gates plus a fresh combined execution**. It checks that source files, dependencies, maps, validation scripts and the compiler still match the original individual runs; it does not describe the collected module tests as a second fresh execution.

Compiler: **V 0.5.3 1a6b628**, full upstream revision **`1a6b62893f0be4b3079e3daf531c76c025b4d09d`**, unmodified, with the integrated ownership checker. The receipt records the executable SHA-256 and verifies that no alternative ownership delegate replaced it. Actual negative fixtures demonstrate that the checker runs.

Production/test flags:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

The combined build additionally uses `-parallel-cc` with `VJOBS=1` so generated native units compile one at a time. Sanitizer runs use AddressSanitizer and UndefinedBehaviorSanitizer with `detect_leaks=0`; dedicated resource counters check critical native cleanup. These results do not claim global leak-detector coverage. The current upstream `vfmt` bootstrap failed its own ownership checks; the compiler source was kept unchanged.

## Adapter scope

Missing sibling, native and async-runtime operations have typed interfaces or callbacks. Their production defaults report a missing adapter or fail explicitly when the original callback has no error return. Local parsing, conversion, selection, caching, state transitions, stream mapping, timeout/cancellation and teardown logic is implemented in the ports. Test hosts and the combined example supply explicit in-memory implementations for their required boundaries.

Native GPUI/macOS/WebKit, usvg/resvg/fontdb, HTTP/credentials/database access, asynchronous executors, Criterion, WSL/Jupyter services and related platform integration still require their documented adapters. Compilation coverage is the twenty modules, their current local dependencies and their combined example; a complete native editor build remains separate integration work.

## Re-running the gates

Prepare a source checkout at the pinned Zed revision, then use the repository's managed upstream compiler workflow:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top800_after400_batch15.py /path/to/pinned/zed --sanitizers --output build/batch15_fresh_validation.json
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/collect_top800_after400_batch15.py /path/to/pinned/zed --report build/batch15_fresh_validation.json --output build/batch15_fresh_collection.json
```

The source auditor verifies the pinned source blobs. A future compiler refresh produces a new, independently recorded compiler identity; the existing report describes the exact unmodified compiler above.

## Incremental publication

Ports were published to `main` in validated groups while the remaining translations continued:

- `18010c66dd9cbd18994a0bf315f3aa98b8da982b`: reservation and immutable eligibility proof.
- `44013826651d114698c7a1c11b0db03cf8173703`: macOS events, JavaScript DAP, Vercel provider, split editor.
- `a0d9f519ed2b3b1e8e16c2d3e907a630d58d69f1`: native view, performance CLI, bookmark store, OpenAI provider.
- `72bc85b63c0fac26f759a8986249e6c2f26b287f`: extension CLI/builder, editor bookmarks, prediction OpenAI client.
- `cfc5a23b053cfb8778d8dd151f8012ee584e0401`: SVG renderer, text finder, edit-file benchmarks, DeepSeek provider.
- `8fbeef0e00e2dcf104ab91d86803c30a0c500d63`: display links and code actions.

The final publication adds WSL, the context-server client, the combined example and aggregate evidence. Each publication uses a checked current-main parent and a non-forced ref update, preserving concurrent commits.
