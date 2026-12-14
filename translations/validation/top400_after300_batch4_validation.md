# Fourth ten-file ownership batch after rank 300

**All ten selected ports are published on main. The complete fresh-execution gate passed with 145 behavior groups, 24 intended ownership rejections, and 10 positive controls.** The combined executable passed normally and under ASan/UBSan. See the [complete execution receipt](top400_after300_batch4_validation.json).

This report covers exactly the ten sources reserved in `docs/top400_after300_batch4_selection.json`. All ranks are greater than 300; ranks 1–300 were left to the other session. Selection checked existing primary translations and reservation manifests at baseline `3d6712060a07a8bc8dc17441accb7b8721683742`. The Rust source revision is `1ee5d079e0c70319134f3579db345be210b808bb`; each map and receipt records and verifies its exact Git blob.

The ten maps contain **310 function/declaration mappings: 296 function bodies and 14 required trait declarations**, together with **656 production comment tokens**. The trait declarations are one in `proxyconnection`, five in `profileselector`, and eight in `buttonlike`; they are not additional translated bodies. Source comments are preserved inline or in module `source_comments.v` files. OpenAI's production suffix after its inline test module is included. Toggle/button previews are production code and are included. Test-only Rust regions and helpers are excluded according to the inventory's configuration checks.

## Completed sources

“Bodies / declarations” separates implemented source function bodies from required trait methods. Behavior groups are groups in the V test suites, not counts of individual assertions.

| Rank | Pinned Rust source | V module | Bodies / declarations | Comment tokens | Behavior groups | Validation |
|---:|---|---|---:|---:|---:|---|
| 303 | `crates/open_ai/src/open_ai.rs` | `openaiclient` | 31 / 0 | 59 | 15 | Passed |
| 304 | `crates/dap_adapters/src/python.rs` | `pythondap` | 15 / 0 | 11 | 11 | Passed |
| 310 | `crates/language_models/src/provider/lmstudio.rs` | `lmstudioprovider` | 36 / 0 | 15 | 15 | Passed |
| 339 | `crates/proto/src/proto.rs` | `protocore` | 10 / 0 | 2 | 13 | Passed |
| 352 | `crates/http_proxy/src/proxy/connection.rs` | `proxyconnection` | 29 / 1 | 158 | 15 | Passed |
| 353 | `crates/ui/src/components/toggle.rs` | `uitoggle` | 51 / 0 | 63 | 9 | Passed |
| 364 | `crates/edit_prediction/src/zeta.rs` | `zetaprediction` | 11 / 0 | 4 | 26 | Passed |
| 372 | `crates/agent_ui/src/profile_selector.rs` | `profileselector` | 33 / 5 | 26 | 14 | Passed |
| 382 | `crates/ui/src/components/button/button_like.rs` | `buttonlike` | 48 / 8 | 71 | 7 | Passed |
| 385 | `crates/project_panel/src/undo.rs` | `projectundo` | 32 / 0 | 247 | 20 | Passed |

The [central receipt](top400_after300_batch4_validation.json) confirms all ten complete production builds, **145 behavior groups normally and under ASan/UBSan**, **24 exact-line ownership rejections**, and **10 positive controls**. The [combined executable](../examples/top400_after300_batch4/main.v) also compiled and ran in both modes. The complete gate took **372.527 seconds**; source, dependency, validation-input, and compiler fingerprints remained unchanged throughout the run.

The confirmed receipts are:

- `docs/top400_after300_batch4_openaiclient_validation.json`
- `docs/top400_after300_batch4_lmstudioprovider_validation.json`
- `docs/top400_after300_batch4_first_validation.json` (`pythondap`)
- `docs/top400_after300_batch4_protocore_validation.json`
- `docs/top400_after300_batch4_proxyconnection_validation.json`
- `docs/top400_after300_batch4_uitoggle_validation.json`
- `docs/top400_after300_batch4_zetaprediction_validation.json`
- `docs/top400_after300_batch4_profileselector_validation.json`
- `docs/top400_after300_batch4_buttonlike_validation.json`
- `docs/top400_after300_batch4_projectundo_validation.json`

Each port also has `docs/<module>_translation.json` and `docs/<module>_adapters.md`. The source maps identify exact source ranges, function targets, source blob hashes, and comment locations. The audit checks complete structural coverage of the inventory and comment preservation; behavioral tests and independent review address semantics.

## What the ports implement

The OpenAI client includes its built-in/custom model catalog, capability and reasoning metadata, message/content transitions, request/response codecs, HTTP ordering, event-stream framing, error classification, and owning embedding tasks. It retains the production suffix after the inline tests. The Python debugger port covers interpreter/toolchain selection, debugpy wheel/version handling, separate once-initialized success/error caches, launch/attach argument conversion, and the complete embedded configuration schema.

The LM Studio provider covers discovery, settings overrides, configuration UI, key-state interaction, request conversion, rate limiting, and owning completion streams. Completed and canceled fetches, provider destruction, and stream success/failure/cancellation have passing native-release count checks. The proxy port covers header parsing and limits, absolute/origin-form requests, allowlist/pinned-address routing, CONNECT chaining/authentication, denial responses, events, and both directions of byte pumping with native descriptor cleanup.

The UI ports include complete consuming builders, style/color/layout/accessibility decisions, callbacks, tooltips, and previews. Profile selection additionally covers ordered candidates, restricted tools, profile cycling, synchronous/asynchronous fuzzy requests, cancellation, stale queries, confirmation, dismissal, and complete render branches. The undo manager implements history/cursor behavior, history limits, batch inversion order, cancellation, failure removal, dirty-file prompts, filesystem error messages, and worker/notification sequencing.

Zeta prediction includes provider/version selection, prompt construction, diagnostics, model-output handling, UTF-8 edit trimming and cursor placement, background/application-stage completion, patch-result handling, usage/backoff/update-required behavior, settled jobs, and acceptance requests. Its 26 behavior groups combine 15 pipeline groups and 11 independent pure-text/prompt groups.

## Protocol bindings and source-local macro behavior

`protocore/generate_catalog.py` verifies the pinned `proto.rs` blob and generates reviewable metadata for:

| Binding category | Count |
|---|---:|
| Messages | 398 |
| Request/response pairs | 223 |
| LSP request/response/deduplication bindings | 21 |
| Entity bindings | 206 |

These counts come from `protocore/catalog.json` and `docs/protocore_translation.json`. They describe generated bindings, not extra function bodies in the 296-body total. The translation preserves source query names, write permissions, cancellation/deduplication policy, entity IDs, and the foreground exception for `ToggleLspLogs`. Source-local envelope movement, checked variant extraction, typed dispatch, timestamp/nonce conversion, and worktree/repository chunking are implemented. Generated protobuf wire schemas and native codecs remain required integration contracts.

## Ownership adaptations

All production and fixture builds keep V ownership checking enabled. Rust moves become consuming V APIs; source borrows become short-lived references and explicit lifetime-bound projections where applicable. Immutable shared data and native leases use actual `sync.arc.Arc` owners. Captures that should not keep their source entity alive use actual Weak owners. Mutable shared cells use locks or atomic operations rather than duplicated mutable aliases.

Ownership checks include request/stream reuse, callback/render-plan transfer, source async-job consumption, borrowed ID/JSON/version views escaping their owners, and consumed edit text. The Zeta fixture puts two calls to `PredictionJob.run_background` in an otherwise unused function; `-no-skip-unused` still diagnoses the second call. Positive controls verify retained owners, valid live borrows, independent native descriptors, and Weak expiry after the final strong owner drops.

Several source-specific lifetimes are explicit:

- Python path/error caches retain shared owners in separately guarded once cells.
- Proxy stream cloning duplicates the native descriptor; an Arc clone does not substitute for a new descriptor. Pump jobs own their stream captures and join handles.
- UI render trees own callbacks, native leases, and tooltip captures. Shared keyboard/pointer callbacks retain one allocation until its final owner drops.
- Profile search tasks retain provider/candidate/cancellation owners and release them on completion or cancellation. Atomic ordering is stronger than Rust's relaxed ordering while preserving source decisions.
- Undo/redo owns its history and receiver in one consuming worker, with weak workspace/panel references. Prompt creation and waiting are separate so transient entity/snapshot owners are released before waiting. Tests check strong counts and discarded-history expiry.
- Prediction work transfers owned captures from background jobs to application completion and detached jobs. Prompt related files move through an owning container; edit strings and events retain shared allocations.

The unmodified compiler still accepts some raw local-field address escapes. The ports use retained owners or supported explicit lifetime-bound APIs where relevant, and fixtures test actual public APIs. Passing these tests is not a claim that V currently rejects every program Rust's borrow checker rejects. No compiler patches, ownership-checking exemptions, or downgraded compiler were used.

## Compiler and validation method

The final receipt identifies **V 0.5.2 `03b6396`**, full revision `03b6396996becea6f8a2d9fbce698aa978dcd54c`, from an unmodified upstream checkout. The explicit compiler is `build/toolchain/v/v_ownership`, SHA-256:

```text
eae1a5830d8af183604d431aa13eb4e68af771c563229cf8543486138e02e00e
```

The actual shared flags are:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The validator builds a shared production library with every declaration, directly compiles/runs each `*_test.v` suite, checks negative diagnostics on their annotated lines, and compiles/runs positive controls. It does not rely on the V test runner to select a different compiler. Sanitizer runs use AddressSanitizer and UndefinedBehaviorSanitizer with `detect_leaks=0`; native-release counters, Arc counts, and Weak-expiry assertions provide additional lifetime checks. Leak detection is disabled because standard-library allocations under `-gc none` are outside the port's ownership cleanup guarantees.

The receipt fingerprints module files, local dependencies, source maps, validator scripts, selection identity, and compiler executable. The validator checks these again after execution and rejects changes during the gate. It verifies that the compiler checkout remains unmodified. These consistency checks passed in the final combined receipt.

## Reproducing validation

Run from the repository root. Repository policy requires refreshing the latest unmodified upstream compiler for new work; this may produce a newer revision than the historical receipt, and the new receipt records its actual identity. `scripts/update_v.sh` builds the regular driver only. Explicitly bootstrap the ownership executable before setting `V_COMPILER`:

```bash
bash scripts/update_v.sh
mkdir -p build/tmp/batch4_toolchain
TMPDIR="$PWD/build/tmp/batch4_toolchain" \
  build/toolchain/v/v -nocache -no-parallel -cc gcc -gc none -d ownership \
  -o build/toolchain/v/v_ownership build/toolchain/v/vlib/v/v.v
python3 scripts/fetch_top400_after300_batch4_sources.py build/upstream-zed
python3 scripts/audit_top400_after300_batch4.py build/upstream-zed
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch4.py build/upstream-zed \
  --sanitizers --output build/top400_after300_batch4_validation.json
```

For a focused run, add `--module <module>` to the validator. The source fetcher verifies the exact blob hash, byte count, and line count; an existing mismatched source is rejected. The complete gate additionally builds/runs the ten-module example.

## Native integration limits

These are compiling translations of selected production modules. Required typed adapters represent services and sibling modules that have not yet been ported; missing services do not silently return successful placeholders.

Native GPUI rendering, event/focus handling, async scheduling, HTTP/credential services, OS streams/processes/filesystem operations, imported model/tokenizer/fuzzy algorithms, and generated protobuf wire bindings still need implementations. UI nodes are owned native render plans. Protocol payload contracts retain complete encoded data for native schema codecs. Prediction anchor tuples carry source snapshot identity, byte offset, and bias; they must resolve against that exact retained native snapshot rather than the current mutable buffer's offsets.

The behavior suites use deterministic typed implementations of these boundaries. They verify local decisions, ordering, data preservation, errors, and ownership transfer; they do not claim a live editor, real provider/network end-to-end run, native UI rendering, or complete generated-protobuf integration. Adapter documents state each module's precise native contracts.

## Incremental publication

| Commit | Batch contribution |
|---|---|
| [`b341880`](https://github.com/vlang/zed.v/commit/b34188059d398fc37d13222bde607c5e2e35c459) | Reserved the ten sources after rank 300 |
| [`b3f9f85`](https://github.com/vlang/zed.v/commit/b3f9f85ef29bcd5497f7ab3133a16b652f5f9f84) | Python debug adapter and tooling |
| [`96b374b`](https://github.com/vlang/zed.v/commit/96b374b4956862e281d13428e2486d220a5ccf1c) | Protocol core and button-like controls |
| [`71da8c2`](https://github.com/vlang/zed.v/commit/71da8c2261a3b6da5a95d828b880f3229721dea8) | Proxy connection handling |
| [`278beb1`](https://github.com/vlang/zed.v/commit/278beb1b2eef47e5f14168ba04212ac541cb7ce6) | OpenAI client, toggle controls, project undo, and protocol width correction |
| [`d2f789a`](https://github.com/vlang/zed.v/commit/d2f789ae44eb55e726964ca8a56ca20c0e5a85c6) | Profile selector |
| [`5c66a51`](https://github.com/vlang/zed.v/commit/5c66a511d1bb49abc62cc8a99c637af9878ac62c) | Zeta prediction |
| [`0b0a73d`](https://github.com/vlang/zed.v/commit/0b0a73d323874eba2c95bc3b117043392f7666b5) | LM Studio provider and combined ten-module example |

Each publication advanced main with an expected-parent check and without a force update. The final receipt records the exact validated bytes; publication verification compares committed files against those fingerprints. Unrelated commits from other sessions are preserved.
