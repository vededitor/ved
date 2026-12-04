# Third ownership batch after rank 150

**Completed and validated.** The ten source translations are published at commit `38ecfb6ddd620418dc76f54c579f13fa4a07334b`. The final consolidated gate passed on unmodified upstream **V 0.5.2**, revision `7dc68cf26611dce23b75b477a7632761786fae58`, with ownership checking enabled. Every one of its 36 recorded steps passed, including all production builds, **107 normal behavior groups**, the combined native executable, the source audit, and four ownership rejection cases plus a native positive control.

This batch translates ten more ranked Rust sources into executable V production logic using `-ownership`. The audited scope contains **726 production functions and 730 real Rust comment tokens**. Separately recorded module sanitizer runs passed **107 AddressSanitizer groups and 30 UndefinedBehaviorSanitizer groups** on their actual earlier compilers, `369a192` and `38400776`. The combined ten-module executable also passed under **ASan and UBSan on `7dc68cf`**. That combined integration check is additional to the focused group counts.

The [validation record](top200_after150_batch3_validation.json), [pinned-source audit](top200_after150_batch3_source_audit.json), and [coverage ledger](top200_after150_batch3_coverage.json) record the complete results and provenance. All **122 validated source and adapter-document hashes** match the published source commit. The sanitizer figures count focused test groups, not individual assertions or real native application sessions.

## Source selection and provenance

The source is pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, as recorded in `top 200.txt`. The selection baseline was `76d1344c366f5e48d50cd64b6773c304f3f9264c`, whose coverage ledger counted 152 unique ranked source files. Every source selected for this batch has a rank greater than 150. Rank 165 was reserved by another session, so this batch selected the unreserved rank 157 instead.

Each module has a `docs/<module>_translation.json` record with the exact Rust path, pinned commit, Git blob identity, production ranges, function-to-V mappings, exact source comments, validation results, and hashes of validated files. The `docs/<module>_adapters.md` document identifies imported APIs and their ownership contracts. Inline Rust test modules and explicitly guarded test-support-only functions are outside the production inventory; conditional production behavior retains the corresponding distinction.

| Rank | Rust source | V module | Production functions | Comment tokens | Normal / ASan groups | UBSan groups |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 157 | `crates/sum_tree/src/sum_tree.rs` | [sumtree](../sumtree) · [Map](sumtree_translation.json) | 81 | 76 | 14 / 14 | — |
| 160 | `crates/project/src/context_server_store.rs` | [contextserverstore](../contextserverstore) · [Map](contextserverstore_translation.json) | 55 | 132 | 8 / 8 | 8 |
| 162 | `crates/gpui_windows/src/direct_write.rs` | [directwrite](../directwrite) · [Map](directwrite_translation.json) | 71 | 37 | 9 / 9 | — |
| 166 | `crates/debugger_ui/src/session/running.rs` | [debuggerrunning](../debuggerrunning) · [Map](debuggerrunning_translation.json) | 70 | 12 | 9 / 9 | — |
| 168 | `crates/picker/src/picker.rs` | [picker](../picker) · [Map](picker_translation.json) | 112 | 184 | 12 / 12 | — |
| 176 | `crates/project/src/buffer_store.rs` | [bufferstore](../bufferstore) · [Map](bufferstore_translation.json) | 74 | 23 | 9 / 9 | 9 |
| 182 | `crates/gpui_apple/src/metal_renderer.rs` | [metalrenderer](../metalrenderer) · [Map](metalrenderer_translation.json) | 52 | 116 | 8 / 8 | — |
| 187 | `crates/call/src/call_impl/room.rs` | [callroom](../callroom) · [Map](callroom_translation.json) | 66 | 28 | 13 / 13 | 13 |
| 189 | `crates/gpui_windows/src/events.rs` | [windowsevents](../windowsevents) · [Map](windowsevents_translation.json) | 75 | 108 | 12 / 12 | — |
| 191 | `crates/vim/src/state.rs` | [vimstate](../vimstate) · [Map](vimstate_translation.json) | 70 | 14 | 13 / 13 | — |
| **Total** | **10 ranked sources** | **10 modules** | **726** | **730** | **107 / 107** | **30** |

The final source audit passed for all ten modules against the pinned checkout and was independently rechecked while preparing this report. It checks ranked paths and blob identities, production function mappings to existing V symbols, and exact comment preservation. Its Rust lexer distinguishes comments from strings, raw strings, character literals, and nested block comments; URL literals do not inflate the comment total. These structural checks complement the executable behavior and ownership tests.

## Implemented behavior and imported boundaries

The V modules contain the local algorithms, state transitions, closures, async continuations, render decisions, event branches, and default trait/delegate behavior from their selected Rust files. Typed adapters supply APIs belonging to other source files or native frameworks. Their signatures describe borrowed inputs, consumed payloads, retained Arcs, weak callbacks, unique resource releases, and asynchronous completion or cancellation.

The boundary remains material to what has been validated:

- `sumtree` implements the persistent summary-tree algorithms locally. The separate Rust `cursor.rs` module remains an explicit dependency adapter: its temporary index is eager, and the full original cursor performance/API has not been claimed. Rayon-equivalent scheduling currently executes indexed chunk jobs in order on one thread while retaining the source construction logic and tree shape.
- `contextserverstore` and `bufferstore` implement configuration, maintenance, OAuth, load deduplication, peer transfer, search, cancellation, and state decisions locally. Project services, RPC, native credentials, transport construction, storage, and executor operations remain typed imported boundaries.
- `debuggerrunning`, `picker`, and `vimstate` retain executable UI/state logic, rendering plans, callbacks, persistence decisions, and captured owners. GPUI widget primitives, debugger/project services, database execution, and native scheduling require their host implementations.
- `directwrite`, `metalrenderer`, and `windowsevents` translate the local font, rendering, and event logic while representing COM, Metal, window-system calls, and native handles through explicit adapters. Original Metal shader assets and their license are preserved. Compiling and testing the translated logic with deterministic native fixtures does not establish a working Windows or macOS editor runtime.
- `callroom` implements room lifecycle, participant and project updates, reconnect behavior, LiveKit event decisions, publication cancellation, mute/deafen transitions, and media cleanup in V. Live RPC servers, user/project stores, LiveKit, microphones, screen capture, audio playback, and GPUI execution remain external services. The fixtures do not connect to those live services or capture real devices.

The coverage count below measures translated ranked Rust sources. It does not measure the proportion of a complete, linked, native Zed application that is ready to run.

## Ownership implementation and corrections

### Genuine Arc ownership and generic sum-tree cleanup

Shared Rust owners use real upstream `sync.arc.Arc` and `Weak`; unique owners and jobs move by value. Borrowed APIs use V references, mutable borrows, and explicit apostrophe lifetimes where a returned view must be tied to its owner. Native resource and task leases have concrete destructors and exact release tests. Owning synchronized payloads use ordinary fields in Arc allocations, with a private mutex initialized at its final address and lifetime-bound guards that explicitly release the lock before reentrant callbacks.

The persistent tree uses real Arc nodes and copy on write. Cloning a tree shares its existing nodes. Mutation clones a node only when another strong owner exists, retains child Arcs, and invokes the typed Rust-trait-equivalent clone operations for owned item and summary values. Unique-node mutation occurs under the exclusive tree borrow. Tests verify that old snapshots retain their original items and summaries after another tree changes.

During this port, upstream V `369a192` could omit recursive cleanup for an Arc directly nested in some generic aggregates. `sumtree.Strong[T]` therefore owns a concrete `ArcSlot` containing one heap `ArcBox[T]`. Its typed finalizer drops the actual Arc and frees that box once. A clone owns a distinct box containing an Arc clone of the same allocation. The slot does not introduce a substitute reference counter. The same mechanism owns generic seek-target state. Tests include ordinary scope destruction, owned keys/summaries/dimensions, persistent snapshots, explicit temporary cleanup, and exact final resource releases.

### Configuration destructor and borrowed-command escape

The optional `Configuration.command()` API exposes a borrowed command tied to the configuration. Review on upstream V `38400776` found that an explicit getter lifetime alone did not reject a local configuration's escaping field borrow: the compiler could heap-promote the receiver. This was corrected at the port's ownership boundary with a **real `Configuration` destructor**.

The destructor releases the original command, remote launchers, extension JSON, URL, headers, and optional OAuth payload. Private mutable payload helpers destroy the original storage in place. This avoids the observed behavior in which passing a borrowed field projection directly to `drop_owned` clones and destroys only the clone. The generated C was checked for actual original-field destruction, with no replacement maps/arrays or derived clones used to disguise retention. The corrected configuration now rejects the invalid optional command borrow while valid borrows remain usable.

All eight context-server behavior groups, its full production gate, ASan/UBSan, the four ownership rejection cases, and the native positive control passed after this correction on unmodified V `38400776d4062c7669a5a63dcb5d789ce25c0f0a`.

### Capture lifetime, cancellation, and native destruction

The suites test the ownership consequences of behavior: replacing or dropping tasks releases queued captures; stale callbacks do not retain entity owners; weak handles fail to upgrade after the final strong owner disappears; scoped native handles release once; and published media streams are moved into state and destroyed when removed. Canceled successful media publication retains its publication until the detached unpublish job finishes, including the distinct screen/Wayland sound and event branches. Native callbacks that reenter the same state are tested after lock release.

No compiler patches, ownership-disabled builds, substitute reference counters, or empty marker destructors were used. The implementation contains narrowly scoped ownership adapters and cleanup operations whose behavior is checked with resource counters and sanitizer runs.

## Validation evidence and compiler revisions

Each new validation run follows `AGENTS.md`: use the latest unmodified upstream V available for that run and record its actual revision. Historical module evidence retains the compiler that produced it. Later upstream advances are validated separately; earlier results are not relabeled as having used the newer compiler.

| Gate | Recorded result | Compiler scope |
| --- | --- | --- |
| Final full production builds | **All ten passed** with `-ownership -no-skip-unused -shared` | Unmodified `7dc68cf26611dce23b75b477a7632761786fae58` |
| Final normal behavior suites | **107 groups passed** | `7dc68cf` |
| Recorded per-module AddressSanitizer | **107 groups passed** | `369a19248be1d70ae9f36d0c5473496f9df6024f` for seven modules; `38400776d4062c7669a5a63dcb5d789ce25c0f0a` for `contextserverstore`, `picker`, and `callroom` |
| Recorded per-module UndefinedBehaviorSanitizer | **30 groups passed** | `bufferstore`: 9 on `369a192`; `contextserverstore`: 8 and `callroom`: 13 on `38400776` |
| Pinned-source function/comment audit | **Passed: 726 functions, 730 comment tokens** | Exact pinned Rust source and validated V mappings |
| Final ownership rejection tests and native positive control | **4 rejection cases and 1 positive native program passed** | `7dc68cf` |
| Combined ten-module native executable | **Built and ran successfully** with `-no-skip-unused` | `7dc68cf` |
| Combined ten-module ASan/UBSan executable | **Built and ran successfully**, all production bodies included | `7dc68cf`; both address and undefined-behavior sanitizers enabled |
| Published-source hash comparison | **122 recorded file hashes matched** | Published source commit `38ecfb6ddd620418dc76f54c579f13fa4a07334b` |

ASan runs set `ASAN_OPTIONS=detect_leaks=0`; exact native-resource and Arc counts independently test translated ownership rather than treating the disabled leak detector as proof of no retention. UBSan runs use `-fsanitize=address,undefined` and `UBSAN_OPTIONS=halt_on_error=1`. The callroom module record includes both its six lifecycle/state/event groups and seven media groups under both sanitizers on `38400776`. Modules with no recorded UBSan run are not counted toward the 30-group UBSan total.

The production gate uses `-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel -no-skip-unused -shared`. Focused behavior executables use ownership with the same warning, allocator, compiler, and cache settings. The harness treats known runtime failure diagnostics as failures even if a process incorrectly exits zero. It records gate commands, exit codes, and logs alongside validated per-module file hashes.

### Negative ownership cases

`scripts/check_top200_after150_batch3_ownership.py` requires each invalid program to fail at its own source location with the expected ownership diagnostic:

| Case | Required rejection |
| --- | --- |
| `generic_arc_owner_move` | Use of `sumtree.Strong[string]` after moving it to a consumer |
| `generic_arc_borrow_escape` | Returning a borrowed string from a local strong owner |
| `context_native_resource_move` | Use of a unique context-server native resource after moving it |
| `context_command_borrow_escape` | Returning the optional borrowed command from a local configuration |

The positive control compiles and runs as native code. It consumes a valid Arc clone, confirms that the original owner remains alive with the expected strong count, and exercises a valid configuration command borrow. The final aggregate run repeated all four rejection cases and this native positive control successfully on `7dc68cf`. The results are included in the [validation record](top200_after150_batch3_validation.json) and in `build/top200_after150_batch3/ownership/results.json` when the harness is run locally.

## Reproduce the gates

Run from the repository root. A new run without `V_COMPILER` refreshes upstream V, builds the unmodified ownership-enabled compiler, and records its actual source revision:

```sh
mkdir -p build/top200_after150_batch3/tmp
TMPDIR="$PWD/build/top200_after150_batch3/tmp" \
ZED_SOURCE_DIR="$PWD/../zed-upstream" \
bash scripts/build_top200_after150_batch3.sh
```

To reuse an already prepared, unmodified ownership compiler without refreshing it again:

```sh
TMPDIR="$PWD/build/top200_after150_batch3/tmp" \
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
V_SOURCE_ROOT="$PWD/build/toolchain/v" \
ZED_SOURCE_DIR="$PWD/../zed-upstream" \
bash scripts/build_top200_after150_batch3.sh
```

For a focused rerun, pass module names, for example:

```sh
TMPDIR="$PWD/build/top200_after150_batch3/tmp" \
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
V_SOURCE_ROOT="$PWD/build/toolchain/v" \
ZED_SOURCE_DIR="$PWD/../zed-upstream" \
bash scripts/build_top200_after150_batch3.sh sumtree contextserverstore callroom
```

The [build script](../scripts/build_top200_after150_batch3.sh) invokes the [verification harness](../scripts/verify_top200_after150_batch3.py), which compiles every production body, discovers and runs every selected `*_test.v` suite, verifies validated source hashes, and audits the pinned source mappings. A complete ten-module run also compiles/runs the [combined example](../examples/top200_after150_batch3) and executes the [ownership rejection and positive controls](../scripts/check_top200_after150_batch3_ownership.py). Results and logs are written under `build/top200_after150_batch3/`. Exact sanitizer commands and their measured compiler revisions are in the individual translation records; the normal batch command does not itself rerun ASan/UBSan.

## Reconciled ranked-source coverage

At published source commit `38ecfb6ddd620418dc76f54c579f13fa4a07334b`, the [reconciled coverage ledger](top200_after150_batch3_coverage.json) counts **172 unique ranked sources out of 200, or 86.0%**. This is a set union:

- **152** sources in the second-after-150 coverage baseline, `docs/top200_after150_batch2_coverage.json`.
- **10** newly covered sources from this batch: ranks **157, 160, 162, 166, 168, 176, 182, 187, 189, 191**.
- **10** additional sources completed by the concurrent session: ranks **110, 112, 117, 118, 125, 126, 130, 131, 146, 165**, recorded in `docs/top200_batch_110_165/coverage.json`.

The baseline, this batch's ten new ranks, and the concurrent session's ten new ranks are disjoint, giving **152 + 10 + 10 = 172**. The concurrent ledger's **170-source snapshot already includes eight sources from this batch**; adding all ten to 170 would double-count those eight. Equivalently, that snapshot gains only the two remaining batch sources, ranks 168 and 187, to reach 172. This set union and the four remaining after-150 ranks were verified using both ledgers as stored in the published source commit. Historical ledgers remain preserved as snapshots.

Only four ranks after the first 150 remain uncovered after this publication:

| Rank | Rust source |
| ---: | --- |
| 170 | `crates/gpui_windows/src/platform.rs` |
| 175 | `crates/gpui_linux/src/linux/x11/window.rs` |
| 196 | `crates/gpui_macos/src/platform.rs` |
| 199 | `crates/gpui_windows/src/directx_renderer.rs` |

The [coverage ledger](top200_after150_batch3_coverage.json) binds this 172-source set to the reviewed publication state. The [validation record](top200_after150_batch3_validation.json) binds the complete gate results and validated file hashes to the same source commit.
