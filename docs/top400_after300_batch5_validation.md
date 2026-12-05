# Fifth ten-file translation batch after rank 300

**All ten selected Rust sources are translated and every collective gate passed.** This batch skips ranks 1–300 and selects ten distinct, previously unclaimed sources from the remaining `top400.txt` entries. The source maps cover **224 production functions**, **90 original comment tokens**, and **9,203 lines in the covered production sections**.

The pinned Zed source is `1ee5d079e0c70319134f3579db345be210b808bb`. Selection was checked against existing primary translation maps and reservation manifests at target-repository baseline `9815b8b7a4912e2920dcc37e3ce6e0e06b769b25`. Inline Rust test modules and test-only accessors are excluded from the production-function inventory; the ports provide new behavior and ownership regressions. Production suffixes after inline tests are retained.

## Source coverage

| Rank | V module and adapter guide | Rust source | Functions | Comment tokens | Behavior groups | Ownership rejections |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 317 | [`manageprofiles`](manageprofiles_adapters.md) | `manage_profiles_modal.rs` | 18 | 5 | 8 | 2 |
| 329 | [`threaditem`](threaditem_adapters.md) | `thread_item.rs` | 32 | 9 | 8 | 2 |
| 336 | [`cloudprovider`](cloudprovider_adapters.md) | `cloud.rs` | 36 | 5 | 11 | 2 |
| 338 | [`divinspector`](divinspector_adapters.md) | `div_inspector.rs` | 19 | 30 | 10 | 2 |
| 355 | [`quickactionbar`](quickactionbar_adapters.md) | `quick_action_bar.rs` | 8 | 0 | 10 | 2 |
| 361 | [`prettierstore`](prettierstore_adapters.md) | `prettier_store.rs` | 19 | 1 | 18 | 4 |
| 389 | [`threadsearchbar`](threadsearchbar_adapters.md) | `thread_search_bar.rs` | 30 | 16 | 10 | 2 |
| 392 | [`predictionsetup`](predictionsetup_adapters.md) | `edit_prediction_provider_setup.rs` | 12 | 0 | 13 | 3 |
| 396 | [`memoryview`](memoryview_adapters.md) | `memory_view.rs` | 38 | 14 | 14 | 2 |
| 398 | [`activityindicator`](activityindicator_adapters.md) | `activity_indicator.rs` | 12 | 10 | 16 | 2 |
| **Total** | **10 source files** | | **224** | **90** | **118** | **23** |

Full source paths, source Git blob identities, and module selection are in the [selection manifest](top400_after300_batch5_selection.json). Each module has a corresponding `*_translation.json` mapping original function names/owners/lines to the V declarations and recording every preserved comment token.

## Collective validation

- Compiler: **V 0.5.2 ea59386**, unmodified upstream revision `ea59386a5b072f7beba5367a8d9b490947e4d12d`.
- Tested ownership executable SHA-256: `d7771333b280995377979a83c6934d4a12efa79be342d6240316ebccf3de0e6d`.
- Ten complete-declaration production builds passed. The build does not discard unused production functions.
- All **118 behavior groups** passed normally and under **ASan/UBSan**.
- All **23 ownership rejection fixtures** failed at their intended ownership diagnostic, including its exact file and marked source line.
- All **10 imported positive ownership controls** compiled and ran.
- The [combined ten-module example](../examples/top400_after300_batch5/main.v) compiled and ran normally and under **ASan/UBSan**.
- Source, dependency, compiler, audit, validator, translation-map, and example fingerprints remained unchanged throughout the run.

All builds use:

```text
 -ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Production checks additionally use `-shared`. Behavior test files are compiled directly into executable test runners and executed. The validator clears ambient compiler/test filters, checks the tested ownership executable and regular launcher versions against the checkout, and rejects changed inputs. The source audit requires ten unique selections, exact complete production ranges from the pinned source inventory, matching function declarations and explicit receivers, and the complete comment inventory. It masks comments and string literals when checking declarations. These structural checks complement source review and behavior tests; they do not constitute a formal equivalence proof.

The [machine-readable receipt](top400_after300_batch5_validation.json) contains exact compiler identity, flags, per-module results, intended diagnostics, and SHA-256 fingerprints. Earlier module-specific receipts retain the compiler and snapshot actually tested at those checkpoints. The collective receipt is the final batch result.

## Ownership and behavior decisions

Rust shared references use real `sync.arc.Arc` and `Weak` allocations. Unique requests, subscriptions, callbacks, builders and task states move through owned V values. Native leases have concrete release callbacks; weak UI captures expire when their actual owners disappear. Mutable shared state uses checked exclusive guards corresponding to GPUI/RefCell access. Borrowed APIs use current apostrophe lifetime syntax.

The current upstream compiler exposed concrete cleanup and nested-reference tracking gaps during validation. The translations keep ownership checking enabled and use indexed borrowed traversal, explicit shared-owner clones, consuming transfers, scoped idempotent releases, and complete custom destructors for the affected cases. Settings/plugin/instance field views retain a direct source borrow and own their reference slots, so both escaping the view and escaping its returned value are rejected. The compiler was neither patched nor downgraded.

Regression-driven corrections preserve several source details:

- Profile settings and render snapshots release their native owners after modal/callback use.
- Thread item paths retain platform-specific separator behavior, including literal Unix backslashes.
- Cloud sign-in retains a Weak State, preserves connected-status payload changes, and keeps the source watcher and notification ordering.
- Inspector render plans own their displayed editors while reset listeners remain weak.
- Toolbar settings callbacks retain their source captures and apply Vim/Helix overrides in the original notification order.
- Prettier tasks retain state across pending polls, preserve retries and wrapper-save ordering, share startup results, and allow detached work to finish at the original weak-store boundaries.
- Thread search retains native snapshots and stable anchors, cancels old scans/subscriptions, and releases painted results during navigation and dismissal.
- Prediction setup retains API-key tasks only across consecutive rendered frames, reevaluates live URLs at each source call, and restarts a retired URL when it appears again.
- Memory view retains source range/scroll arithmetic, pointer interpretation and write rules; row/picker snapshots release their scroll owner. The imported Unicode predicate preserves Rust Alphabetic semantics.
- Activity status creation remains pending until the native buffer result arrives, follows the original closed-workspace continuation order, and preserves numeric versus string progress tokens.

## Native boundaries and limits

Missing GPUI, editor, settings, filesystem, HTTP, Node, debugger, credential and executor modules are represented by typed adapter contracts. The V code implements the selected source-local decisions, state changes, callback bodies, rendering plans and asynchronous continuations. Native adapters supply the imported operations and realize the render plans. Their required functions do not silently report production success.

The tests use controlled implementations of those contracts. They verify exact native release totals and actual Weak expiry on exercised success, failure, cancellation, retained-view and closed-owner paths. ASan/UBSan use `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`; process-wide leak scanning is disabled. The separate resource lifetime assertions verify the tested native owners. Live GPUI rendering and external services require their native implementations.

## Reproduce

Run from the repository root with a Zed checkout containing the pinned source blobs:

```bash
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch5.py /path/to/pinned/zed \
  --sanitizers --output build/top400_after300_batch5_validation.json
```

Use `--module NAME` for a focused check. Omitting it validates all ten modules and both combined executable variants. The update script follows current upstream V; the revision recorded above is evidence for this run, not a compiler pin for future work.
