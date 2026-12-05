# Sixth ten-file ownership batch after rank 300

**All ten selected Rust sources are translated and the collective gate passed.**
The maps cover **430 production functions**, **247
original comment tokens**, and **10,545 lines** in covered production
sections. Ranks 1–300 were excluded. Selection checked exact source paths against
existing translations and reservations at repository baseline `dda77ed8037a5d967870f5e4ebabfd72c1ce259d`.
The pinned Zed revision is `1ee5d079e0c70319134f3579db345be210b808bb`.

## Source coverage

| Rank | V module / guide | Full Rust source path | Functions | Comments | Groups | Rejections | Positive controls |
| ---: | --- | --- | ---: | ---: | ---: | ---: | ---: |
| 301 | [`entryviewstate`](entryviewstate_adapters.md) / [map](entryviewstate_translation.json) | `crates/agent_ui/src/entry_view_state.rs` | 39 | 22 | 12 | 3 | 1 |
| 311 | [`editorheader`](editorheader_adapters.md) / [map](editorheader_translation.json) | `crates/editor/src/element/header.rs` | 11 | 4 | 12 | 2 | 1 |
| 313 | [`imageviewer`](imageviewer_adapters.md) / [map](imageviewer_translation.json) | `crates/image_viewer/src/image_viewer.rs` | 56 | 13 | 14 | 2 | 1 |
| 321 | [`toolchainselector`](toolchainselector_adapters.md) / [map](toolchainselector_translation.json) | `crates/toolchain_selector/src/toolchain_selector.rs` | 30 | 9 | 23 | 2 | 1 |
| 322 | [`branchdiff`](branchdiff_adapters.md) / [map](branchdiff_translation.json) | `crates/git_ui/src/branch_diff.rs` | 49 | 5 | 15 | 3 | 1 |
| 351 | [`wasmhostv080`](wasmhostv080_adapters.md) / [map](wasmhostv080_translation.json) | `crates/extension_host/src/wasm_host/wit/since_v0_8_0.rs` | 73 | 4 | 46 | 4 | 1 |
| 357 | [`externalagents`](externalagents_adapters.md) / [map](externalagents_translation.json) | `crates/settings_ui/src/pages/external_agents_page.rs` | 30 | 52 | 12 | 2 | 1 |
| 360 | [`copilotsignin`](copilotsignin_adapters.md) / [map](copilotsignin_translation.json) | `crates/copilot_ui/src/sign_in.rs` | 38 | 6 | 15 | 2 | 1 |
| 379 | [`daplog`](daplog_adapters.md) / [map](daplog_translation.json) | `crates/debugger_tools/src/dap_log.rs` | 41 | 4 | 14 | 3 | 1 |
| 391 | [`elementcore`](elementcore_adapters.md) / [map](elementcore_translation.json) | `crates/gpui/src/element.rs` | 63 | 128 | 13 | 6 | 1 |
| **Total** | **10 sources** | | **430** | **247** | **176** | **29** | **10** |

The [selection manifest](top400_after300_batch6_selection.json) records source Git
blob identities. Linked maps cover complete production ranges, including suffixes
after inline tests, and associate original functions and comments with V code.
Rust test-only bodies are excluded; the ports supply focused regressions.

## Collective validation

The [execution receipt](top400_after300_batch6_validation.json) records unmodified
**V 0.5.2 6d98ebd**, revision `6d98ebd4b2500a8a3916552cb74eeda432aeecff`, and these hashes:

- Tested ownership executable SHA-256: `1363275fe462f50f1343c7323468dcac1faf7297bf1bcccef121893b331e6ba3`.
- Validator SHA-256: `7f7d2944f2613293378d951e9c15296b3c0c3dfde21fb53b79005322d071c54d`.
- Receipt SHA-256: `60718739a6801936873f7b135b7625a7a8f38ca4a89b09fb3ee3c8634837e9e8`.

All ten complete production builds passed, together with **176
behavior groups** normally and under ASAN/UBSAN, **29 intended
ownership rejections**, and **10 imported positive controls**.
The [combined executable](../examples/top400_after300_batch6/main.v) also compiled and ran normally
and sanitized. Rejection checks require the expected diagnostic at the marked
source file and line; unrelated compilation failures do not count.
Runtime double-free and sanitizer diagnostics also fail the gate, even if the
process returns zero.

All compilations use the recorded flags:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Production adds `-shared`. Test files are compiled directly into executable test
runners and then executed. The validator clears ambient compiler flags and test
filters, compares the ownership executable and launcher identities with the
checkout, and checks that source, dependency, example, map, ranking, auditor,
validator and compiler fingerprints remain unchanged throughout execution. This
report writer additionally verifies recorded source/input hashes before writing.
The collective receipt is the final result; focused receipts describe their own
earlier snapshots.

## Ownership and review decisions

Rust ownership is represented by moves, apostrophe lifetime borrows, actual
`sync.arc.Arc`/Weak allocations, checked mutable views and concrete native `Drop`
callbacks. Owned futures retain requests, readers, callbacks, native errors and
other captures across pending polls. Weak updates follow the original success,
failure and closed-owner branches. Completion and cancellation release native
owners and their retained captures.

The unchanged upstream compiler exposed generic weak-alias, nested-reference and
cleanup issues. Concrete Weak/Arc wrappers, explicit returns in settings
branches, scoped releases, indexed borrows and consuming transfers address the
observed cases in the translated code. No compiler patches, downgrades or disabled
ownership checks are used. The fixtures exercise actual public view/getter and
moved-value boundaries.

Source review and regressions retain these details:

- Image zoom uses Rust Unicode whitespace, optional leading plus, decimal/u32
  bounds and saturating rounded float-to-i32 conversion, including NaN/infinities.
- DAP workers continue draining and yielding after their weak store dies. The
  queue retains **256 messages**, and cleanup keeps **nine terminated sessions**
  in source order alongside live sessions.
- Branch toolbar callbacks read the current active item at click time; review,
  deployment and persistence retain their asynchronous ordering and captures.
- External-agent sorting uses full Rust Unicode lowercase through a required
  primitive, preserving expansions and contextual mappings before local sorting.
- Element views bind both the view and returned reference to the exact owner;
  erased drawable and render-once conversions consume their native allocations.
- Wasm preserves outer traps versus inner failures, native error causes and HTTP
  status distinctions: fetch rejects 4xx/5xx, streaming adds no status rejection,
  and downloads require 2xx. All six formats retain their source stages:
  uncompressed, gzip, gzip-tar, zip, bzip2 and bzip2-tar.
  Schema parsing keeps the source's context-only Display and the native cause
  behind its Debug representation and error chain.

Toolchain snapshots and rendered callbacks have exact native retention checks;
Copilot continuations preserve observation, cancellation and detached request
lifetimes. The entry-state and editor-header ports likewise retain their local
event/render decisions. Each linked adapter guide documents its detailed scope.

## Native boundaries and limits

Missing GPUI, project, settings, editor, database, HTTP, Wasmtime, filesystem and
executor operations use required typed adapters. Local algorithms, callback
bodies, render plans and future continuations execute in V; imported primitives
remain explicit integration work. Controlled adapters exercise the selected
behavior without claiming a running native editor or live service integration.

Native release totals, strong counts and actual Weak expiry check success,
failure, cancellation and retained-capture paths. Sanitizers run with
`ASAN_OPTIONS=detect_leaks=0` and
`UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`: process-wide leak scanning is
disabled, so separate native lifetime assertions provide essential evidence.
Source inventories and passing tests support the translation; they are not a
formal equivalence proof.

## Reproduce

From the repository root, with a checkout containing the pinned Zed source blobs:

```bash
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
TMPDIR="$PWD/build/tmp" V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch6.py /path/to/pinned/zed \
  --sanitizers --output build/top400_after300_batch6_validation.json
```

Use `--module NAME` for a focused check. Omitting it checks all ten modules and
both combined variants. The update script follows current upstream V; the
recorded revision identifies this run and does not pin future validation.
