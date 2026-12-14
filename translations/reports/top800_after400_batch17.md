# Twenty ownership translations after rank 400 — batch 17

All **20 announced sources** are translated and published incrementally on
`main`. They were previously untranslated at selection baseline
`3fc51903b2dc47a606f465675a130c2911b7cf82`. The batch maps **663 production
Rust functions**, preserves **784 production comment tokens**,
and covers **15,432 production-section Rust lines** from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The announced ranks are **462, 464, 466, 468, 469, 470, 472, 474, 475, 476, 479, 480, 481, 482, 483, 484, 490, 491, 494, 497**. Ranks **1–400** and the additional requested
exclusions **498, 499, 500, 502, 505, 506, 508, 513, 521, 524, 527, 529, 532, 536, 543, 546, 557, 564, 572, 582** were excluded. The immutable
[selection proof](top800_after400_batch17_selection_proof.json) checks earlier
primary mappings, completion claims, reservations and source-path references;
the [completed selection](top800_after400_batch17_selection.json) records the
exact source blobs and each module's completion receipt.

## Source-by-source results

| Rank | Source and module | Rust functions | Comments | Behavior groups | Ownership rejections |
| ---: | --- | ---: | ---: | ---: | ---: |
| 462 | [pathwinding](pathwinding_adapters.md): `crates/gpui/src/path_winding.rs` | 42 | 101 | 7 | 1 |
| 464 | [schedulerexecutor](schedulerexecutor_adapters.md): `crates/scheduler/src/executor.rs` | 49 | 130 | 11 | 2 |
| 466 | [openrouterclient](openrouterclient_adapters.md): `crates/open_router/src/open_router.rs` | 23 | 23 | 3 | 1 |
| 468 | [uikeybinding](uikeybinding_adapters.md): `crates/ui/src/components/keybinding.rs` | 45 | 33 | 8 | 1 |
| 469 | [gpuiinputexample](gpuiinputexample_adapters.md): `crates/gpui/examples/input.rs` | 51 | 0 | 10 | 1 |
| 470 | [replkernels](replkernels_adapters.md): `crates/repl/src/kernels/mod.rs` | 36 | 7 | 7 | 1 |
| 472 | [helixboundary](helixboundary_adapters.md): `crates/vim/src/helix/boundary.rs` | 54 | 59 | 6 | 1 |
| 474 | [llamacppclient](llamacppclient_adapters.md): `crates/llama_cpp/src/llama_cpp.rs` | 21 | 60 | 3 | 1 |
| 475 | [remoteconnectionapi](remoteconnectionapi_adapters.md): `crates/remote_connection/src/remote_connection.rs` | 30 | 22 | 6 | 1 |
| 476 | [extensionheadless](extensionheadless_adapters.md): `crates/extension_host/src/headless_host.rs` | 19 | 0 | 4 | 1 |
| 479 | [languagegrammar](languagegrammar_adapters.md): `crates/language_core/src/grammar.rs` | 28 | 28 | 12 | 2 |
| 480 | [predictionrunner](predictionrunner_adapters.md): `crates/edit_prediction_cli/src/predict.rs` | 9 | 11 | 5 | 1 |
| 481 | [editorclipboard](editorclipboard_adapters.md): `crates/editor/src/clipboard.rs` | 17 | 23 | 14 | 1 |
| 482 | [miniprofilerui](miniprofilerui_adapters.md): `crates/miniprofiler_ui/src/miniprofiler_ui.rs` | 24 | 6 | 10 | 1 |
| 483 | [callcore](callcore_adapters.md): `crates/call/src/call_impl/mod.rs` | 50 | 5 | 10 | 1 |
| 484 | [extensionlspadapter](extensionlspadapter_adapters.md): `crates/language_extension/src/extension_lsp_adapter.rs` | 32 | 16 | 4 | 1 |
| 490 | [lspextcommand](lspextcommand_adapters.md): `crates/project/src/lsp_store/lsp_ext_command.rs` | 53 | 44 | 12 | 1 |
| 491 | [webimemirror](webimemirror_adapters.md): `crates/gpui_web/src/ime_mirror.rs` | 22 | 190 | 8 | 1 |
| 494 | [releasetasks](releasetasks_adapters.md): `tooling/xtask/src/tasks/workflows/release.rs` | 27 | 10 | 5 | 1 |
| 497 | [syntaxtreeview](syntaxtreeview_adapters.md): `crates/language_tools/src/syntax_tree_view.rs` | 31 | 16 | 9 | 1 |

Every source has a `docs/<module>_translation.json` map tying each production
function to actual V declarations and retaining exact original comment text and
source line numbers. Inline/standalone Rust tests are outside the production
ranking scope; translated behavior suites exercise the source algorithms.

## Behavior and ownership

- **#462 `pathwinding`:** CPU path bins, quadratic clipping, winding/backdrops, count sorting and tile merging. See the [adapter contract](pathwinding_adapters.md).
- **#464 `schedulerexecutor`:** Typed tasks/futures, dispatch, timeout ownership recovery, cancellation, dedicated/realtime queues and thread affinity. See the [adapter contract](schedulerexecutor_adapters.md).
- **#466 `openrouterclient`:** Models, request/response codecs and streaming HTTP boundaries. See the [adapter contract](openrouterclient_adapters.md).
- **#468 `uikeybinding`:** Keystroke construction, platform labels, lookup and presentation. See the [adapter contract](uikeybinding_adapters.md).
- **#469 `gpuiinputexample`:** UTF-8/UTF-16 editing, selection, composition, clipboard and input/render callbacks. See the [adapter contract](gpuiinputexample_adapters.md).
- **#470 `replkernels`:** Kernel specifications, environment conversion, launch/discovery and status behavior. See the [adapter contract](replkernels_adapters.md).
- **#472 `helixboundary`:** Immediate/fuzzy text objects, nesting, scans, inner/outer selection and UTF-8 boundaries. See the [adapter contract](helixboundary_adapters.md).
- **#474 `llamacppclient`:** Model/request codecs, completion paths, progress reporting and streaming boundaries. See the [adapter contract](llamacppclient_adapters.md).
- **#475 `remoteconnectionapi`:** Connection variants, shared pool lifetime, download/status UI and prompt cancellation. See the [adapter contract](remoteconnectionapi_adapters.md).
- **#476 `extensionheadless`:** Headless extension registration, loading, versions and language integration. See the [adapter contract](extensionheadless_adapters.md).
- **#479 `languagegrammar`:** Query builders, captures, injections, brackets, overrides, errors and shared native lifetimes. See the [adapter contract](languagegrammar_adapters.md).
- **#480 `predictionrunner`:** Backend selection, prompts, host-defined formats, requests and prediction application. See the [adapter contract](predictionrunner_adapters.md).
- **#481 `editorclipboard`:** Paste distribution, Markdown/image handling, copy/cut/trim, kill ring and native selection/display adapters. See the [adapter contract](editorclipboard_adapters.md).
- **#482 `miniprofilerui`:** Profiler state, task lifetime, filtering, recording, sorting and UI projections. See the [adapter contract](miniprofilerui_adapters.md).
- **#483 `callcore`:** Room state, shared pending invitations, joining/leaving, cancellation and project/location behavior. See the [adapter contract](callcore_adapters.md).
- **#484 `extensionlspadapter`:** Extension-backed LSP configuration, binaries, initialization, labels and workspace behavior. See the [adapter contract](extensionlspadapter_adapters.md).
- **#490 `lspextcommand`:** Five extension commands, anchors, LSP/proto conversion, typed runnable JSON and task construction. See the [adapter contract](lspextcommand_adapters.md).
- **#491 `webimemirror`:** Browser input/composition mirror, UTF offsets, before-input ordering and selection synchronization. See the [adapter contract](webimemirror_adapters.md).
- **#494 `releasetasks`:** Release workflow construction, job dependencies, platform branches and generated actions. See the [adapter contract](releasetasks_adapters.md).
- **#497 `syntaxtreeview`:** Syntax tree state, layers, navigation, hover/selection, toolbar state and weak/shared view lifetime. See the [adapter contract](syntaxtreeview_adapters.md).

Owned Rust values use consuming V values, explicit Clone implementations where
the source clones, named lifetime borrows for retained views, and real Arc/Weak
handles for shared resources. Owned jobs keep data alive across asynchronous
host scheduling. Cancellation, weak expiry and native release behavior have
targeted checks. Mutable owners expose immutable snapshot helpers where reading
an owned optional field would otherwise move it out. Explicit cleanup boundaries
handle observed compiler lowering gaps without modifying the compiler.

The clipboard regressions include overlapping expanded selections, weak expiry
after a liveness check, per-excerpt file/row projection and wrapped display-line
cuts. Call tests exercise multiple pending invitations sharing one room-creation
result, including failures. LSP tests verify flattened tagged runnable JSON,
required/default/null fields, UTF-16 anchors, argument order and quoting.

## Validation evidence

The unmodified compiler is **V 0.5.3 62aae15**, revision
`62aae152803a97022b02aac7528ad01ff333ccbe`. Its identity, executable hash, embedded revision,
production build requirement and clean upstream source are checked by the
validator. See the [toolchain record](top800_after400_batch17_toolchain.md).

- **20 production module builds passed**, including otherwise-unused declarations,
  with `-ownership -gc none -no-skip-unused -W` and the full flags in the receipt.
- **154 behavior groups passed** normally and with ASAN/UBSAN.
- **22 negative ownership fixtures** failed at their expected source line with the expected diagnostic.
- **21 imported positive controls** compiled and ran normally and with ASAN/UBSAN.
- The [combined executable](../examples/top800_after400_batch17/main.v) imports
  all twenty modules and passed fresh normal and ASAN/UBSAN builds and execution.

The [aggregate receipt](top800_after400_batch17_validation.json) collects fresh
module gates only after checking module, dependency, source-map, validation-input
and compiler fingerprints. It then executes the combined example freshly.
The separate [publication proof](top800_after400_batch17_publication.json)
verifies the committed Git blobs against those validated bytes; it is a
publication identity check, not another execution claim.

Sanitizer leak detection is disabled. Targeted native-release and shared-lifetime
checks establish the tested ownership behavior, without claiming exhaustive
leak freedom.

## Native and sibling-module boundaries

Missing GPUI, browser DOM, tree-sitter, LSP store, worktree, HTTP, subprocess,
platform scheduler and other sibling services have typed placeholders or
adapter contracts. The selected source's algorithms and orchestration remain
in the translated modules. Host callbacks or owned requests represent imported
operations so the modules compile and can be integrated incrementally.

Each adapter guide states the concrete fallback and required native hooks.
Passing these gates establishes these modules and their combined example;
it does not establish complete native integration of all twenty features into
the desktop editor.

## Published coverage

The [committed coverage inventory](top800_after400_batch17_coverage.json) at
`ce1f2b0d7eb4c21001db56d7ab98373a14f4301a` counts **746/800 (93.25%)** unique ranked Rust sources
with primary production maps, completion evidence and committed V code.
It includes these **20** additions and concurrent work from other sessions.
The batch baseline already contained 707 completed sources, so the older
687/800 README count was stale when this session started. Concurrent additions
are retained and are not credited to this batch.

## Reproduce the gates

Use a current unmodified production V compiler, and materialize the exact pinned
Rust sources under `/path/to/zed`. The validator verifies source blob identities.

```sh
VJOBS=1 bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"

python3 scripts/validate_top800_after400_batch17.py /path/to/zed \
  --sanitizers --output build/batch17_fresh_validation.json

python3 scripts/collect_top800_after400_batch17.py /path/to/zed \
  --report build/batch17_fresh_validation.json \
  --output build/batch17_collected_validation.json
```

For one source, add `--module editorclipboard` (or another selected module) to
the validator. The collector accepts repeated `--report` arguments when fresh
gates were run separately.

Read-only verification of a published commit:

```sh
python3 scripts/verify_top800_after400_batch17_publication.py \
  --revision origin/main --output build/batch17_publication.json
python3 scripts/audit_top400_coverage.py --revision origin/main \
  --selection docs/top800_after400_batch17_selection.json \
  --ranking-limit 800 --output build/batch17_coverage.json
```
