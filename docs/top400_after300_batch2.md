# Second batch after rank 300

This batch translates ten previously untranslated entries from ranks 301–400 of
[`top400.txt`](../top400.txt). The pinned Zed source revision is
`1ee5d079e0c70319134f3579db345be210b808bb`. The production inventory covers **213
functions and 1,081 comment tokens**. Inline Rust test modules and test-only
helpers are excluded as recorded in each translation map; focused V tests are
provided separately. Generated action and settings declarations are also
translated, beyond the handwritten functions counted by the source inventory.

**Validation passed:** ten production builds, **124 behavioral groups normally
and with ASan/UBSan, and 38 negative ownership fixtures**. The combined example
also passed normal and sanitizer execution. The finalizer verified the exact
source and input fingerprints of all ten module receipts before performing
those fresh combined runs. The
[final validation report](top400_after300_batch2_validation.json) records the
actual result, compiler identity, execution scope, and file fingerprints.

## Sources and module guides

| Rank | Module and integration guide | Pinned source | Functions | Comments |
| --- | --- | --- | ---: | ---: |
| 308 | [shellutil](shellutil_adapters.md) | `crates/util/src/shell.rs` | 40 | 58 |
| 316 | [foldingranges](foldingranges_adapters.md) | `crates/editor/src/folding_ranges.rs` | 3 | 3 |
| 337 | [editablecontext](editablecontext_adapters.md) | `crates/edit_prediction_context/src/editable_context.rs` | 31 | 50 |
| 344 | [ropechunk](ropechunk_adapters.md) | `crates/rope/src/chunk.rs` | 49 | 30 |
| 345 | [themeschema](themeschema_adapters.md) | `crates/theme_settings/src/schema.rs` | 6 | 3 |
| 367 | [editoractions](editoractions_adapters.md) | `crates/editor/src/actions.rs` | 2 | 361 |
| 374 | [macoskeyboard](macoskeyboard_adapters.md) | `crates/gpui_macos/src/keyboard.rs` | 7 | 24 |
| 377 | [linelayout](linelayout_adapters.md) | `crates/gpui/src/text_system/line_layout.rs` | 36 | 74 |
| 394 | [bracketranges](bracketranges_adapters.md) | `crates/language/src/buffer/bracket_ranges.rs` | 27 | 86 |
| 397 | [workspacecontent](workspacecontent_adapters.md) | `crates/settings_content/src/workspace.rs` | 12 | 392 |
| **Total** | **10 modules** | | **213** | **1,081** |

The [selection manifest](top400_after300_batch2_selection.json) records source
blob identities, reservations, and publication status. Each module's
`<module>_translation.json` maps its production functions and comments to V
files; `source_comments.v` preserves the indexed comment text. The module guides
above describe the implemented algorithms, ownership API, and external contracts.

## Ownership and integration boundaries

The ports use owning values, explicit apostrophe lifetimes, independently cloned
storage, and real `sync.arc.Arc`/`Weak` handles where the Rust source shares
ownership. Positive tests check retained owners and borrowed views; negative
fixtures require the expected moved-value or local-storage diagnostic at the
marked source line. Exact Arc counts and Weak expiration are checked where
applicable. Custom destructors release original fields, and task/collector
completion releases retained captures explicitly where required by this V
revision. Details are in the [compiler notes](top400_after300_batch2_compiler_notes.md).

Missing sibling modules remain typed, executable integration boundaries:

| Modules | External contract and practical limitation |
| --- | --- |
| `shellutil` | Environment, filesystem, native paths, executable lookup, and logging are supplied by `ShellRuntime`. Unix defaults use V OS services. Windows system-shell lookup requires the host's GPUI adapter. Quoting and parsing logic, including pinned shlex behavior, is local. |
| `foldingranges` | Editor/project/LSP/display-map services and scheduling belong to the host. Local task stages preserve debounce, request order, weak upgrades, installation, and notification; host callbacks must provide actual waiting and application-context updates. |
| `editablecontext` | `ContextHost` supplies project, Git, BM25, path, logging, and exact Rust FxHasher services. Its `await_*` callbacks expose sequential completed results; the host supplies the task executor and CRDT anchor resolution. The hash callback must match the pinned Rust path/row/salt contract. |
| `ropechunk` | Rope coordinate and summary types are local value adapters. The default grapheme callback uses upstream V's **Unicode 13** tables; a supplied `GraphemeBoundary` callback is needed to match a different Rust Unicode segmentation version exactly. |
| `themeschema`, `editoractions`, `workspacecontent` | Typed color/settings/action records and local conversion, default, merge, and JSON behavior are implemented. Native dispatch, editor event handlers, full settings integration, and schemars presentation/reference machinery remain external. JSON adapters validate UTF-8, escapes, and surrogate pairing before external decoding. |
| `macoskeyboard` | `NativeKeyboardApi` owns and releases native input-source retains. The host supplies macOS TIS/Objective-C operations; the unbound provider returns the source's null-handle result. All 59 mapping tables and 1,282 character pairs are translated. |
| `linelayout` | Native shaping and ICU break indices require `PlatformTextSystem` providers. Local wrapping, coordinates, cache reconciliation, and shared lifetimes are implemented. The cache uses a vector with collision checks: **lookup/removal are O(n)**, rather than the source hash map's average O(1). |
| `bracketranges` | Immutable snapshots supply grammar, syntax-node, query, and resolved row-chunk data. The default provider filters supplied query records; a `QueryProvider` connects actual Tree-sitter queries. Repair and colorization are local. Some typed set adapters use linear membership checks. |

The combined example demonstrates these module APIs together. Native platform
integration and complete-editor performance are outside this batch's validation
scope.

## Compiler and reproduction

The recorded compiler is unmodified **V 0.5.2**, revision
**`bad3f65fc0ab2d9702967f16ee2c678564bf67c3`**. Serial GCC bootstrap recovered this
same upstream source after the default bootstrap failed. No compiler patches,
disabled ownership checks, or compiler downgrades were used.

With the upstream checkout and standard compiler prepared, the exact successful
ownership-compiler build was the following command inside `build/toolchain/v`.
These instructions start at this repository's root:

```sh
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
bash scripts/update_v.sh
(
    cd build/toolchain/v
    ./v -nocache -no-parallel -cc gcc -cflags '-pipe' \
        -d ownership -gc none -prealloc -o v_ownership cmd/v
)
export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
```

For a new validation, follow the repository's current-upstream refresh policy
before building; the new report records whichever unmodified upstream revision
is actually used. The validator never refreshes or rebuilds a shared compiler.
It invokes the fingerprinted `v_ownership` executable directly because the
regular `v -ownership` launcher can delegate to a separately cached checker.

With the pinned Zed checkout at `../zed-source`, run the source inventory and
the full fresh gate from the repository root:

```sh
python3 scripts/audit_top400_after300_batch2.py ../zed-source
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
    python3 scripts/validate_top400_after300_batch2.py ../zed-source \
    --sanitizers --output docs/top400_after300_batch2_validation.json
```

The gate uses `-ownership -b c -cc gcc -gc none -no-parallel -W
-no-skip-unused`. It compiles every production module, directly builds and runs
every V test file, repeats behavior suites with ASan/UBSan, checks all negative
fixtures, and builds/runs the
[combined example](../examples/top400_after300_batch2/main.v) normally and with
sanitizers. Add `--module ropechunk`, for example, to run a focused module gate;
that does not constitute a full-batch result.

Ambient compiler flags and test-selection controls are normalized. `V_SKIP_VVMRC=1`
prevents compiler-version forwarding. Python assertions must remain enabled.
The gate checks source/dependency file sets, source maps, validation scripts,
the example, compiler identity, and relevant environment values. ASan leak
detection is explicitly disabled; these results do not claim leak freedom for
the upstream V standard library under `-gc none`.

## Evidence and final report assembly

The published aggregate identifies module suites as verified earlier executions
and the combined runs as fresh executions. Nine suites completed before an
optional-owner extraction bug stopped the initial workspace settings sanitizer
run. That failure is preserved in
[the archived pre-fix report](top400_after300_batch2_pre_fix_validation.json).
The settings result now keeps its payload private and provides explicit
`clone_value()` and `into_value()` operations; its complete 18-group/five-fixture
gate was rerun successfully after the correction.

The [finalizer](../scripts/finalize_top400_after300_batch2.py) verifies every
module receipt against current source, exact test and fixture inventories,
compiler identity, normalized environment, and its original execution evidence.
It then freshly runs the combined example and the compile-only checker probe.
The finalizer does not rerun the unchanged module suites. Its invocation for
matching receipts and the recorded compiler is:

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
    python3 scripts/finalize_top400_after300_batch2.py ../zed-source
```

After a compiler or source change, use the full fresh validator above; existing
receipts intentionally fail identity checks when their inputs change.

## Known checker limitation

The separate [borrow-after-move reproducer](top400_after300_batch2_borrow_after_move.v.txt)
was accepted by this upstream checker even though Rust would reject borrowing
the consumed style through `syntax_overrides`. It is **compile-checked only and
never executed**. The full gate records its current outcome separately from the
38 negative fixtures; unrelated compiler failures do not count as an ownership
rejection. Production code does not use that invalid ownership pattern.

Passing the included ownership tests demonstrates the checked APIs and fixtures,
not universal Rust-equivalent enforcement by this compiler. See the
[compiler observations](top400_after300_batch2_compiler_notes.md) and
[final JSON report](top400_after300_batch2_validation.json) for the precise scope.
