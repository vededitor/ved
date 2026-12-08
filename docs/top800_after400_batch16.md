# Twenty ownership ports after rank 400 — batch 16

Completed **20 previously untranslated sources** from `top800.txt`, covering
**650 production functions/declarations**, **703 original
production comment tokens**, and **14,078 production-section Rust lines**.
All selected ranks are greater than 400. Their numbers were printed before
translation began, and the translations were developed in parallel and published
incrementally to `main`.

The immutable [selection proof](top800_after400_batch16_selection_proof.json)
checks committed primary maps, completion claims, reservations, and module
directories at baseline `8fac0564b7b0d75a09c0447c8ff814b5849e039d`. None of the twenty
sources had a prior claim at that baseline. The immutable baseline inventory
measured **707/800** completed source paths, compared with the user-reported
687. Concurrent sessions' additions are reported separately in the final
[coverage inventory](top800_after400_batch16_coverage.json).

## Translated sources

| Rank | Pinned Rust source | V module | Functions | Behavior groups |
| ---: | --- | --- | ---: | ---: |
| 498 | `crates/onboarding/src/basics_page.rs` | [onboardingbasics](../onboardingbasics) | 16 | 6 |
| 499 | `crates/agent_ui/src/agent_registry_ui.rs` | [agentregistryui](../agentregistryui) | 24 | 6 |
| 500 | `crates/project/src/toolchain_store.rs` | [projecttoolchainstore](../projecttoolchainstore) | 27 | 5 |
| 502 | `crates/language_model/src/language_model.rs` | [languagemodelapi](../languagemodelapi) | 69 | 7 |
| 505 | `crates/edit_prediction_context/src/edit_prediction_context.rs` | [predictioncontextcore](../predictioncontextcore) | 13 | 4 |
| 506 | `crates/gpui/src/platform/threaded_dispatcher.rs` | [threadeddispatcher](../threadeddispatcher) | 27 | 2 |
| 508 | `crates/git_ui/src/commit_modal.rs` | [gitcommitmodal](../gitcommitmodal) | 20 | 7 |
| 513 | `crates/rpc/src/proto_client.rs` | [rpcprotoclient](../rpcprotoclient) | 30 | 6 |
| 521 | `crates/sum_tree/src/cursor.rs` | [sumtreecursor](../sumtreecursor) | 57 | 8 |
| 524 | `crates/git_ui/src/conflict_view.rs` | [gitconflictview](../gitconflictview) | 18 | 6 |
| 527 | `crates/git_ui/src/unstaged_diff.rs` | [gitunstageddiff](../gitunstageddiff) | 48 | 9 |
| 529 | `crates/sandbox_linux/src/sandbox_linux.rs` | [linuxsandboxruntime](../linuxsandboxruntime) | 34 | 4 |
| 532 | `crates/onboarding/src/onboarding.rs` | [onboardingflow](../onboardingflow) | 27 | 8 |
| 536 | `crates/extension_host/src/wasm_host/wit/since_v0_6_0.rs` | [wasmhostv060](../wasmhostv060) | 62 | 5 |
| 543 | `crates/askpass/src/askpass.rs` | [askpasscore](../askpasscore) | 20 | 5 |
| 546 | `crates/sandbox_linux/src/supervisor.rs` | [linuxsandboxsupervisor](../linuxsandboxsupervisor) | 19 | 4 |
| 557 | `crates/collab_ui/src/channel_view.rs` | [channelview](../channelview) | 40 | 12 |
| 564 | `crates/gpui/src/view.rs` | [gpuiview](../gpuiview) | 43 | 7 |
| 572 | `crates/collab/src/db.rs` | [collabdb](../collabdb) | 23 | 7 |
| 582 | `crates/gpui/src/executor.rs` | [gpuiexecutor](../gpuiexecutor) | 33 | 6 |

Each module has an exact `docs/<module>_translation.json` mapping and a
`docs/<module>_adapters.md` integration guide. Source identities use pinned Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb` and individual Git blob hashes. The
audit checks every production function declaration, exact production ranges,
and original comment tokens against that source checkout. Source test-only
sections are separate from the production inventory; the V behavior suites
exercise the translated logic and resource boundaries.

## Ownership and integration decisions

Owned strings, vectors, state, handles, callbacks, and task captures remain V
owners under `-ownership`. Explicit clones share the intended native allocation
through `sync.arc.Arc`; Weak handles do not retain their entity. Native leases,
subscriptions, descriptors, transaction locks, and tasks have deterministic
release or cancellation paths. The test suites check Arc counts, Weak expiry,
native final releases, reply uniqueness, FD separation, and cancel/join ordering.

The ports use current apostrophe lifetime syntax. Several public APIs deliberately
make ownership explicit where the unmodified compiler needs a clearer boundary:

- Tree cursors and iterators use direct borrowed struct initialization followed
  by `initialize`. Cursor state is copied with `clone_from` into a directly
  borrowed destination. Explicit destructors enforce escaped-reference and
  borrowed-owner move rejection. A returned item can survive advancement, but
  V conservatively keeps it within the cursor's scope as well as the tree's.
- Transaction guards own their value and lock lease in explicit slots. The
  ordinary consuming function `collabdb.into_inner(guard)` releases the lock
  while transferring the value. Negative fixtures reject an escaped guard
  borrow and reuse of a consumed guard.
- Channel collaboration map accessors return retained Arc-backed read views
  with owned or copy-valued accessors. These views remain valid after their hub
  owner is dropped. Private raw map loans are not exposed as unchecked public
  references.
- GPUI view downcast uses an ordinary consuming function and returns either the
  typed owner or the intact original erased view on mismatch. Cached rendering
  retains exact opacity-bit comparison, replay ranges, access dependencies,
  dirty/refresh behavior, and both hot-reload boundaries.
- Executor scopes retain typed task payloads and expose an owned pending scope,
  scheduling, consuming wait, and destructor cancellation/join. The executor
  [adapter guide](gpuiexecutor_adapters.md) records its captured-borrow construction requirements and the
  compiler's remaining language-level constraints. In particular, the current
  checker accepts some invalid nested-inline or loop-local captures that Rust
  rejects. Captured owners must be declared before and outside scope collection
  and remain alive through construction, start, wait, cancellation, and drop.
  Both the captured payload and its `ScopedJob` must be bound to named locals
  before transfer. Compile-only known-limitation reproducers and supported examples
  are included. These checks do not claim
  full equivalence to Rust's borrow checker. Foreground executor affinity uses
  a runtime thread check; V does not supply Rust's `Rc`-based `Send` exclusion.

These changes are in the translated V code. No compiler patches or downgrades
were used. No pre-existing production V modules were modified for this batch;
the cursor's small attributed Arc bridge is local to its new module.

Missing GPUI/editor services, database drivers, protobuf transport, native
execution, sandbox protocol/policy integration, and other sibling operations
have explicit typed adapter contracts. Local decision-making, conversions,
state transitions, algorithms, ordering, and ownership are implemented in the
ports. Native adapters must supply their documented semantics and report
failures. These checks cover the twenty modules and their combined executable;
native attachment of every service to the desktop editor is separate work.

## Verified results

| Check | Result |
| --- | ---: |
| Selected source eligibility and exact source audits | 20 passed |
| Full production module compilation | 20 passed |
| Behavior test functions/groups | 124 passed |
| Expected ownership rejections | 39 passed |
| Imported positive ownership controls | 20 passed |
| Behavior suites and positive controls under ASAN/UBSAN | Passed |
| Combined twenty-module program | Passed normally and under ASAN/UBSAN |

The [aggregate receipt](top800_after400_batch16_validation.json) verifies every
selected source, dependency, source map, validation input, and compiler hash
against the individual fresh execution reports, then freshly builds and runs
the [combined example](../examples/top800_after400_batch16/main.v). Its execution
model is **verified module gates and fresh combined execution**. It does not
describe the collected module test runs as an additional re-execution.

Individual receipts are `docs/top800_after400_batch16_<module>_validation.json`.
The completed [selection manifest](top800_after400_batch16_selection.json)
records all twenty receipts and source inventories. The separate
[publication proof](top800_after400_batch16_publication.json) checks committed
file identity against those execution records.

Compiler: **V 0.5.3 62aae15**, full upstream revision
`62aae152803a97022b02aac7528ad01ff333ccbe`, unmodified and using the integrated
ownership checker. The [toolchain record](top800_after400_batch16_toolchain.md)
includes its executable hash and build details.

Production/test flags:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

The combined build additionally uses `-parallel-cc` with `VJOBS=1`. Sanitizer
runs use `ASAN_OPTIONS=detect_leaks=0` and
`UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Dedicated resource assertions
cover critical cleanup; the results do not claim global leak-detector coverage.

## Reproduce the checks

Use a Zed source checkout at the pinned revision, then refresh and build the
repository's managed compiler:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top800_after400_batch16.py /path/to/pinned/zed --sanitizers --output build/batch16_fresh_validation.json
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/collect_top800_after400_batch16.py /path/to/pinned/zed --report build/batch16_fresh_validation.json --output build/batch16_fresh_collection.json
```

Future upstream compiler updates produce new independently recorded identities;
the published receipt describes the exact compiler above. Individual module
gates can be run using `--module <name>` and collected with repeated `--report`
arguments, placing the latest report for each module last.

## Publication

All changes were published to `main` with current-parent checks and non-forced
ref updates. Concurrent commits were incorporated without overwriting their
files. Selection and proof were published first, followed by validated module
groups, ownership corrections, and the aggregate evidence. The coverage and
publication-identity records identify their exact committed source snapshot.
