# Third ten-file ownership batch after rank 300

This batch translates ten previously unclaimed entries from `top400.txt`, all after rank 300, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Existing translations and reservation manifests were checked at `6b1100de7f857a0bafca5db956bfc7b57062d852`. Ranks 1–300 are outside this batch.

The exact-source audit maps **217 production functions** and preserves **630 production comment tokens**. The source fetcher verifies each Git blob, byte count and line count. Inline Rust tests are excluded as specified by `top400.txt`; V suites exercise translated production logic and adapters. Buffer diagnostics includes the production functions following its inline test section.

## Completed sources

| Rank | Pinned Rust source | V module | Functions | Comments | Behavior groups | Rejections |
|---:|---|---|---:|---:|---:|---:|
| 309 | `crates/settings_content/src/project.rs` | [projectcontent](../projectcontent) | 12 | 391 | 11 | 3 |
| 318 | `crates/copilot/src/copilot_edit_prediction_delegate.rs` | [copilotpredictiondelegate](../copilotpredictiondelegate) | 15 | 0 | 8 | 3 |
| 324 | `crates/google_ai/src/completion.rs` | [googlecompletion](../googlecompletion) | 10 | 10 | 11 | 2 |
| 349 | `tooling/compliance/src/checks.rs` | [compliancechecks](../compliancechecks) | 16 | 2 | 9 | 2 |
| 354 | `crates/language_models/src/provider/mistral.rs` | [mistralprovider](../mistralprovider) | 28 | 13 | 11 | 2 |
| 376 | `crates/diagnostics/src/buffer_diagnostics.rs` | [bufferdiagnostics](../bufferdiagnostics) | 43 | 90 | 10 | 2 |
| 384 | `crates/client/src/telemetry.rs` | [clienttelemetry](../clienttelemetry) | 26 | 30 | 15 | 2 |
| 387 | `crates/agent_ui/src/model_selector.rs` | [modelselector](../modelselector) | 24 | 7 | 9 | 3 |
| 393 | `crates/gpui/src/elements/uniform_list.rs` | [uniformlist](../uniformlist) | 26 | 83 | 9 | 2 |
| 399 | `crates/zed/src/watcher_debug.rs` | [watcherdebug](../watcherdebug) | 17 | 4 | 10 | 3 |

Each module has a `docs/<module>_translation.json` source map and a `docs/<module>_adapters.md` explanation of ownership and integration contracts. The [selection manifest](top400_after300_batch3_selection.json) records completion and results.

## Validation

The [complete execution receipt](top400_after300_batch3_validation.json) records **V 0.5.2 929a437**, unmodified revision `929a437f0278ec29a60348bfc04f629b09c28b30`. This is the actual compiler used, not a historical pin; new runs refresh current upstream through `scripts/update_v.sh`.

All ten complete production modules compile with the explicitly built `v_ownership` executable:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Production builds add `-shared`, checking unreferenced declarations too. The gate passed **103 behavior groups normally and under ASan/UBSan**, **24 intended ownership rejections**, and **10 positive ownership controls**. Positive controls compile and run normally. Negative checks require the expected diagnostic at the exact marked line; unrelated compilation errors cannot pass.

The [combined executable](../examples/top400_after300_batch3/main.v) imports all ten ports and passes normally and under sanitizers. The receipt fingerprints modules, dependencies, source maps, validator, example and compiler, and verifies that inputs stay unchanged throughout the gate. Sanitizers use `-gc none`; process-wide leak scanning is disabled. Results cover the exercised behavior, not all possible native integrations.

## Ownership translation

Owned strings, arrays, maps, requests, responses and task payloads move at Rust ownership boundaries. Clones are explicit where both sides retain data. Shared native resources use real `sync.arc.Arc` and `Weak` with concrete `Drop` release/cancellation hooks. Mutex/RwMutex guards protect shared mutable state; retained views and apostrophe lifetimes tie returned borrows to owners. One-shot jobs explicitly consume their payloads even on early exit.

The model selector returns a retained `ModelView` whose `get()` borrow is checked against the view's lifetime. This handles an observed upstream compiler gap for plain owning-array borrows without a compiler patch. The view can safely outlive its picker. Actual public-API fixtures also reject escaping Copilot completion and watcher editor borrows.

Private zero-or-one arrays replace some owning optional shared handles to avoid observed optional aggregate extraction/destruction faults. Telemetry explicitly clones retained channel endpoints. Resource release and these ownership adaptations are exercised by runtime tests. Details and precise native contracts are in each adapter guide.

## Behavior and integration boundaries

- **Project settings:** declarations, codecs/defaults, recursive merge, enum replacement, fallible options, duplicate keys, semantic token rules, Git enablement, colors and redaction.
- **Copilot and Google:** refresh/cancellation, trimming, previews, accept/discard; message/tool conversion, usage, validation order and response mapping.
- **Compliance and Mistral:** approval/member/commit checks and reporting; credentials, models, requests, streams and owning rate-limit permits.
- **Diagnostics, model selection and lists:** excerpt planning/navigation, severity/toolbar state, favorites/search/confirmation, layout, pixel arithmetic, scrolling and native element ownership.
- **Telemetry and watcher debug:** queues/history/subscriptions, metadata, project deduplication, edit throttling, remote properties, checksums and flush/error order; polling/tabs, rollover, compaction and export state/schema.

Missing GPUI, editor, filesystem, HTTP, executor and sibling services have typed adapters. Concrete native implementations remain necessary for the full editor. Project settings' foreign language and terminal sections retain typed JSON-object placeholders; their sibling field schemas, validation and application defaults remain integration work. Generated schemas describe local shapes without reproducing schemars documentation/naming layout. This gate does not claim a running full Zed GUI or live external-service integration.

## Reproduce against current upstream V

From the repository root, with Python, Git, Make and GCC available:

```sh
python3 scripts/fetch_top400_after300_batch3_sources.py
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -cc gcc -d ownership \
  -o build/toolchain/v/v_ownership build/toolchain/v/vlib/v/v.v
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch3.py build/upstream-zed \
  --sanitizers --output build/top400_after300_batch3_validation.json
```

Add `--module <name>` for a focused gate. Tests compile and execute directly, avoiding an ownership rebuild of the upstream `v test` helper. The source fetcher verifies ten pinned Rust blobs without a complete Zed checkout. The compiler is never patched or downgraded.
