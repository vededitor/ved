# Second after-700 translation increment

## Scope and source identity

The request was for 20 additional untranslated files from `top800.txt`, with ranks 1–700 excluded. At the starting commit `c25c5463ce349019aace2d8822fb0f77f7e5976d`, only **seven** sources in ranks 701–800 were both untranslated and unreserved. This increment translates those seven. The remaining thirteen require a scope extension beyond the existing list; they are not counted as completed or selected here.

The immutable [selection proof](after700_batch2_selection_proof.json) checks source identities against the baseline Git tree, translation maps, batch manifests, reservations, and module directories. Rank 779, `crates/util/src/process.rs`, was already reserved by another session and remains outside this selection. Eligibility is established from the baseline, not inferred from completion metadata created during this work.

All selected Rust files come from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Their individual Git blob IDs are recorded in the [selection manifest](after700_batch2_selection.json) and module translation maps. Production ranges span all 3,516 source lines. The inventory covers **243 production function declarations and 247 source comment tokens**. The visual-test screenshot helper is additionally implemented and tested even though the source inventory classifies it as test support.

| Rank | Pinned Rust source | V module | Functions | Comments | Source lines |
|---:|---|---|---:|---:|---:|
| 708 | `crates/refineable/derive_refineable/src/derive_refineable.rs` | [`deriverefineable`](../deriverefineable) | 17 | 4 | 548 |
| 711 | `crates/gpui_ios/src/ios/platform.rs` | [`iosplatform`](../iosplatform) | 65 | 39 | 519 |
| 721 | `crates/sandbox_linux/src/seccomp.rs` | [`linuxseccomp`](../linuxseccomp) | 11 | 67 | 487 |
| 737 | `crates/gpui_platform/benches/primitives.rs` | [`primitivesbench`](../primitivesbench) | 14 | 19 | 443 |
| 744 | `crates/gpui/src/app/visual_test_context.rs` | [`visualtestcontext`](../visualtestcontext) | 42 | 75 | 485 |
| 767 | `tooling/lints/ui/map_lookup_then_insert.rs` | [`maplookuplint`](../maplookuplint) | 74 | 43 | 573 |
| 788 | `crates/benchmarks/benches/editor_render.rs` | [`editorrenderbench`](../editorrenderbench) | 20 | 0 | 461 |

The source audit verifies exact source blobs, complete production ranges, declaration mappings to actual V production symbols, and retention of every source comment. Behavioral tests separately exercise control flow and ownership; declaration coverage alone does not establish semantic equivalence.

## Ownership translation

Every production module is compiled with the upstream ownership checker, with the C backend and garbage collection disabled. Owned Rust values move through V owner aggregates. Borrowed accessors use explicit named lifetimes. Shared native handles and callback captures use `sync.arc`; final destruction releases nested owners explicitly. Compile-negative controls exercise moved-value reuse, escaping borrows, and unsafe native-adapter admission. Independent positive controls demonstrate legal borrowing, cloning, and release.

- `deriverefineable` consumes its AST, preserves source-local generation decisions, emits usable V refinement methods, and implements nested optional owners with clone, take, and borrowed access. Its generated consumer is compiled and executed.
- `iosplatform` preserves shared platform state, callback replacement and reentrancy, display notifications, controller traversal, URL routing, credential jobs, cancellation, and native resource release.
- `linuxseccomp` preserves both architecture policies and emits the classic-BPF instruction stream. Its listener owns the descriptor and native adapter; consuming conversion transfers the descriptor. Tests interpret filters as data and use a recording installer.
- `primitivesbench` preserves geometry, random draw order, paint and scene commands, lazy case initialization, benchmark timing boundaries, metrics, and window lifecycle. Canvas callbacks retain the shared rectangle owner.
- `visualtestcontext` preserves scoped application access, off-screen window options, entity/global leases, event order, Unicode text input, futures, polling timers, screenshots, and cancellation. Callback results use a documented closed set of owned types.
- `maplookuplint` translates the runtime behavior of the Rust lint input fixtures, including custom key methods, binary-key encoding, owned string moves, borrowed insertion, and a deferred captured owner. It does not implement Rust/Clippy diagnostic matching.
- `editorrenderbench` preserves all six benchmark registrations, editor settings and operations, deterministic generated content, path borrowing, shared files, and callback/native ownership.

Focused cleanup fixes use explicit owners where current compiler lowering otherwise omits source-local destruction. These include joined-line buffers, encoded-key scratch space, deferred captures, formatted temporaries, and enclosing mutable-state allocations. The recorded generated-C review and the focused allocation receipts identify the measured cleanup evidence.

## Missing module and native APIs

Typed adapters supply the missing sibling and native boundaries: Rust AST/token parsing and additional derive traits; UIKit and keychain services; GPUI application, dispatch, window, text, timer, and renderer integration; RNG and Criterion; native scene sorting and metrics; editor/language services; and seccomp installation. The translated source-local logic calls those adapters. Tests provide deterministic implementations and explicit native release counters. Default missing services fail explicitly where the original operation cannot be supplied locally.

Raw function pointers and interface-erased payloads require explicit unsafe admission with owned-capture and valid-resource contracts. The current V compiler cannot prove all lifetime obligations after erasure into an interface. Private factory fields keep this limitation at the native boundary; compile-only limitation probes are documented and are never executed. These adapters do not establish a complete running Zed application, a live iOS/GPU integration, a native scene batching implementation, or a Rust procedural-macro compiler plugin.

Source quirks are retained: derive `is_some` uses the source body's any-field rule despite its all-fields comment; the source's invalid empty-struct expansion is reported explicitly; map fixture placeholders still have their original no-op/panic behavior; and unsupported iOS hooks preserve their source results.

## Compiler and validation evidence

The compiler is unmodified upstream **V 0.5.3**, revision `e34fe25f53d38cdd1174b562bc70da33b4e2824b`, built as `v3_ownership`. Its executable SHA-256 is `c680d20c86b198b3fc2129b5fe3d94d3a1423c217e363db09878e853928deffe`. The compiler checkout and embedded revision are checked by validation. No compiler patches or version downgrade were used.

All module gates use:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The [collective report](after700_batch2_validation.json) verifies completed module receipts against the exact final source, dependency, map, compiler, and validation-script bytes, then freshly compiles and runs the [combined ownership example](../examples/after700_batch2/main.v) normally and with AddressSanitizer/UndefinedBehaviorSanitizer. Each module gate builds all production declarations, runs every recorded behavior group and positive ownership control under both configurations, and checks each negative fixture against its intended source diagnostic. The report distinguishes completed module gates from the fresh combined run.

Focused allocation receipts also use `-d track_heap`. Their measured scopes must perform allocations and return to zero live tracked allocations. These checks cover the listed scopes only. LeakSanitizer is disabled, so neither the sanitizer runs nor the focused counters assert whole-program leak freedom. Native release counters independently check final resource destruction and cancellation.

The iOS [state-cleanup review](after700_batch2_iosplatform_state_cleanup_review.json) additionally verifies generated mutex destruction and matching aligned frees. Those native aligned allocations bypass some heap hooks on this host, so the heap counters alone do not establish mutex allocation release. A concurrent notification test joins two producers and checks that all 1,000 events remain present.

The [publication proof](after700_batch2_publication.json) binds the collective report to an immutable published Git commit. It verifies every source/input hash and complete module/dependency file sets, preserving unrelated concurrent changes on `main`.

### Gate inventory

The final collective receipt requires every entry below to pass, including normal and ASan/UBSan execution for behavior groups and positive ownership controls. Rejection fixtures must fail at their annotated source diagnostic.

| Module | Behavior groups | Ownership rejections | Positive controls |
|---|---:|---:|---:|
| `deriverefineable` | 7 | 2 | 1 |
| `iosplatform` | 12 | 3 | 1 |
| `linuxseccomp` | 5 | 3 | 1 |
| `primitivesbench` | 17 | 3 | 1 |
| `visualtestcontext` | 8 | 3 | 1 |
| `maplookuplint` | 16 | 4 | 1 |
| `editorrenderbench` | 8 | 3 | 1 |
| **Total** | **73** | **21** | **7** |

To run a module gate from the repository root with the recorded compiler and fetched pinned sources:

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 \
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_after700_batch2.py build/upstream \
  --module deriverefineable --sanitizers \
  --output build/deriverefineable_validation.json
```

Use the selected module name for other gates. Record completed gates with `scripts/record_after700_batch2.py`. Run focused allocation checks, where a module has `cleanup_test.v`, with `python3 scripts/validate_after700_batch2_cleanup.py MODULE`. After all selected gates and their receipts are current, run:

```sh
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/finalize_after700_batch2.py build/upstream
```
