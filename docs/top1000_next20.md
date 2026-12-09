# Twenty-source ownership batch: ranks 948–968

This batch translates twenty previously unclaimed Rust files into V with
ownership checking and UI2 host contracts. All twenty rank numbers were printed
before translation began:

**948, 949, 950, 951, 952, 953, 954, 955, 956, 957, 958, 960, 961, 962, 963,
964, 965, 966, 967, 968.**

Rank 959 was excluded because `uilabel` already contains supporting
control-character logic. The selection was checked against repository baseline
`2aa57c9ba2b16574828c95cc71b84382b9f538a9`. The immutable
[selection](top1000_next20_selection.json) records source blobs and inventory;
the [selection proof](top1000_next20_selection_proof.json) records the baseline
claim checks. Selection records remain an immutable input to validation;
completion is recorded in each module's translation map and the final report.

The Rust sources are pinned to Zed revision
[`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb).
Parallel workers translated separate modules, with shared compiler validation,
independent review of ownership boundaries and a combined integration gate.

## Translated sources

The counts below are production-section inventories, including declarations and
macros where the source has them. Each module has a translation map at
`docs/<module>_translation.json`, an adapter description at
`docs/<module>_adapters.md`, and original comment provenance in
`<module>/source_comments.v`. The V implementations also explain the adapted
ownership and host behavior beside the corresponding logic.

| Rank | Rust source | V module | Functions / declarations | Comments | Rust lines |
|---:|---|---|---:|---:|---:|
| 948 | `crates/toolchain_selector/src/active_toolchain.rs` | [activetoolchain](../activetoolchain) | 7 | 4 | 274 |
| 949 | `crates/language_model/src/request.rs` | [lmrequestconversion](../lmrequestconversion) | 9 | 24 | 173 |
| 950 | `crates/terminal/src/pty_info.rs` | [ptyinfo](../ptyinfo) | 16 | 22 | 245 |
| 951 | `tooling/xtask/src/tasks/workflows/run_bundling.rs` | [runbundling](../runbundling) | 12 | 2 | 273 |
| 952 | `crates/gpui/examples/gradient.rs` | [gradientexample](../gradientexample) | 5 | 0 | 278 |
| 953 | `crates/journal/src/journal.rs` | [journalcore](../journalcore) | 5 | 8 | 206 |
| 954 | `crates/mermaid_render/src/postprocess/element_fixup.rs` | [mermaidelementfixup](../mermaidelementfixup) | 14 | 19 | 318 |
| 955 | `crates/agent_settings/src/agent_profile.rs` | [agentprofile](../agentprofile) | 11 | 11 | 228 |
| 956 | `crates/vim/src/normal/substitute.rs` | [vimsubstitute](../vimsubstitute) | 2 | 4 | 111 |
| 957 | `crates/edit_prediction_cli/src/qa.rs` | [predictionqa](../predictionqa) | 6 | 16 | 301 |
| 958 | `crates/gpui/src/gpui.rs` | [gpuifacade](../gpuifacade) | 23 | 47 | 355 |
| 960 | `crates/vim/src/helix/duplicate.rs` | [helixduplicate](../helixduplicate) | 5 | 5 | 148 |
| 961 | `crates/project/src/git_store/conflict_set.rs` | [gitconflictset](../gitconflictset) | 9 | 6 | 284 |
| 962 | `crates/encoding_selector/src/encoding_selector.rs` | [encodingselector](../encodingselector) | 18 | 26 | 330 |
| 963 | `crates/editor/src/lsp_ext.rs` | [editorlspext](../editorlspext) | 3 | 0 | 186 |
| 964 | `crates/repl/src/kernels/remote_kernels.rs` | [remotekernels](../remotekernels) | 14 | 5 | 307 |
| 965 | `crates/gpui_apple/src/display_link.rs` | [appledisplaylink](../appledisplaylink) | 28 | 32 | 266 |
| 966 | `crates/gpui_apple/src/keychain.rs` | [applekeychain](../applekeychain) | 8 | 18 | 209 |
| 967 | `crates/agent/src/tools/diagnostics_tool.rs` | [diagnosticstool](../diagnosticstool) | 7 | 44 | 258 |
| 968 | `crates/util_macros/src/util_macros.rs` | [utilmacros](../utilmacros) | 5 | 111 | 285 |
| **Total** | **20 sources** | **20 modules** | **207** | **404** | **5,035** |

## Ownership and UI2 integration

Owners are consumed at transfer boundaries; shared resources use `arc.Arc` and
`arc.Weak` with explicit cloning. Borrowed operations use the current upstream
ownership syntax. Imported positive controls establish valid reuse or sharing,
and negative fixtures require an ownership diagnostic for invalid reuse.

The ports account for the behavior of the current compiler at resource
boundaries. Examples include:

- Active-toolchain subscriptions use an owned slot and explicit idempotent
  release during replacement and final destruction. Tests count releases.
- The PTY process getter returns a scalar snapshot. The remote-kernel working
  directory returns an explicitly `Owned` snapshot. These values can outlive
  the original service without depending on unsupported borrowed-return checks.
- Remote-kernel task leases explicitly release captured owners when their last
  owner is destroyed. Routing and receiving tasks retain their native handles
  through execution or cancellation. Weak-reference tests check final release.
- Apple display-link destruction invalidates the native link and explicitly
  drops the retained callback target. Custom destruction paths have regression
  checks for callback-target lifetime and release order.
- Owned display snapshots and facade entity reservations make transfers visible
  to V's checker. The UI context facade uses typed generic callback records
  where the current compiler cannot emit an unused multi-generic interface.

The individual adapter documents explain these choices and the remaining
compiler limits. The ownership controls test the contracts exposed by these
V APIs; they do not establish general equivalence with every Rust borrow-checker
rule.

UI-facing code targets typed UI2/editor host contracts. Missing services have
compilable typed placeholders: native process inspection, UI subscriptions and
rendering, editor/project tasks, HTTP and WebSocket transport, Jupyter schema
encoding, Apple display-link and keychain operations, and sibling service APIs.
The translated selected-file logic remains in the V modules. Native hosts are
responsible for the external effects and validation listed in the adapter
contracts, including HTTP URI/header validation and task cancellation behavior.
The focused module and combined builds validate these contracts without claiming
that every service is attached to the desktop editor.

## Validation results

The [final report](top1000_next20_validation.json) records all twenty modules as
passed. Its collector verified 17 individual reports, covering 133 module checks,
against the exact current module files, tests, fixtures, maps, pinned Rust
audits, local dependencies, validator inputs and compiler identity. No stale or
ignored receipts remained. It then freshly compiled and ran the
[combined example](../examples/top1000_next20/main.v), both normally and with
AddressSanitizer/UndefinedBehaviorSanitizer, and verified the inputs again.

| Gate | Result |
|---|---:|
| Complete production module builds | 20 passed |
| Behavior test groups | 70 passed |
| Imported positive ownership controls | 20 passed |
| Expected ownership rejections | 23 rejected with ownership diagnostics |
| Fresh combined compile and execution | Passed |
| Fresh combined ASan/UBSan compile and execution | Passed |

The behavior suites for `remotekernels`, `appledisplaylink`, `applekeychain`,
`diagnosticstool` and `utilmacros` also ran separately under ASan/UBSan. The
combined program imports and exercises all twenty modules, but does not replace
each module's full behavior suite. Sanitizer leak detection was disabled;
explicit resource-release counters and Arc/Weak expiry assertions cover
selected final-owner paths. The utility-macro emission fixture additionally
generated V source that was compiled and executed; see the
[emission report](utilmacros_emitted_validation.json).

The compiler was clean, unmodified **V 0.5.3 fca6049**, source revision
`fca6049f1e062f4e6324899232b86f85faf55c64`, built with `-prod -d ownership`.
The [toolchain record](top1000_next20_toolchain_build.json) includes build flags,
the binary fingerprint, positive and negative smoke tests, and the upstream
observation made after the build. This revision was upstream head when the
build started. Upstream advanced during compilation; the recorded comparison
concerns compile-time materialization and documentation rather than the
ownership checker. No compiler patch or downgrade was used. Future work follows
the repository's latest-upstream compiler policy.

The validation flags were:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

The combined executable printed:

```text
20 ownership translations: combined checks passed
```

## Reproduce against a fresh upstream compiler

From the repository root, refresh the compiler, fetch the pinned Rust inputs,
and produce new reports for the new compiler identity:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export V_COMPILER_SOURCE="$PWD/build/toolchain/v"
export V_C_ERROR_BUG_REPORT_DISABLED=1
python3 scripts/fetch_top1000_next20_sources.py
python3 scripts/validate_top1000_next20.py \
  --output build/top1000_next20_revalidation.json
python3 scripts/collect_top1000_next20_validation.py \
  --report build/top1000_next20_revalidation.json \
  --sanitizers \
  --output build/top1000_next20_revalidation_aggregate.json
```

Add `--sanitizers` to the individual validator to run each selected module's
behavior suite under ASan/UBSan as well. Use repeated `--module <name>` arguments
for a focused subset. The collector can consume multiple `--report` arguments
and requires exact successful coverage for all twenty modules before producing
an aggregate. Historical reports from a different compiler or changed input
files cannot satisfy that gate.

## Incremental publication

The requested `vlang/zed.v` URL resolves to `vededitor/ved`. Work was published
to its `main` branch without force updates. These commits contain the selection,
validation tooling and all twenty module translations:

| Commit | Content |
|---|---|
| [`398e5c18`](https://github.com/vededitor/ved/commit/398e5c18d8167cf70c8cee164de82f974ebecae4) | Selection reservation, provenance and validation tooling |
| [`256d2542`](https://github.com/vededitor/ved/commit/256d25426c8df8f7c55a388d20bcc5e4fe3c09f7) | Ranks 949, 952, 954, 955, 963 |
| [`62de3155`](https://github.com/vededitor/ved/commit/62de3155b31c5ae9088dcd098ba08768efdbea26) | Ranks 948, 950, 951, 953, 956, 957, 960, 961 |
| [`1192bcf1`](https://github.com/vededitor/ved/commit/1192bcf1b95dc9d217763b64f2e5b8346ded277f) | Ranks 958, 962, 965, 966, 967, 968 |
| [`63d8c4fd`](https://github.com/vededitor/ved/commit/63d8c4fd49913173703d8ffdb70b703417dd9b6f) | Rank 964 and its final ownership and sanitizer report |

The final integration publication adds this guide, the README entry, the
combined executable source, the receipt collector and the aggregate report.
