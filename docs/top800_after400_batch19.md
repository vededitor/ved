# Eighteen ownership translations after rank 400 — batch 19

All **18 announced sources** are translated, individually validated and published
incrementally on `main`. The batch maps **749 production Rust functions** and
preserves **1,030 production comment tokens**. The [aggregate receipt](top800_after400_batch19_validation.json)
records passing fresh normal and ASAN/UBSAN execution of the combined example.

This batch selected **18 sources from the 20 requested**. At selection baseline
`ec7ffacbcaa10b5f0303a15530d99d16f072624a`, the repository already contained
**747/800 completed ranked sources**. Eighteen eligible, untouched sources
remained after applying the rank range and exclusions. All 18 numbers were
announced before translation. The source snapshot is Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The announced ranks are **401, 402, 403, 404, 405, 406, 407, 408, 409, 410, 411,
412, 414, 415, 416, 419, 423, 425**. Ranks **1–400** and the requested exclusions
**427, 429, 431, 433, 435, 436, 439, 440, 441, 444, 445, 446, 447, 448, 454, 455,
456, 457, 459, 460** were excluded.

The immutable [selection proof](top800_after400_batch19_selection_proof.json)
checks that the selected source identities had no earlier primary mapping,
completion claim or reservation, and that their module directories were absent
at the named baseline. The [selection manifest](top800_after400_batch19_selection.json)
records source blobs and completed module receipts. The two additional requested
translations remain outside this 18-source selection.

## Source-by-source results

| Rank | Source and module | Rust functions | Comments | Behavior groups | Ownership rejections | Module gate |
| ---: | --- | ---: | ---: | ---: | ---: | --- |
| 401 | [darwincommand](darwincommand_translation.json): `crates/util/src/command/darwin.rs` | 33 | 26 | 6 | 2 | [Passed](top800_after400_batch19_darwincommand_validation.json) |
| 402 | [debugstackframes](debugstackframes_translation.json): `crates/debugger_ui/src/session/running/stack_frame_list.rs` | 29 | 11 | 9 | 2 | [Passed](top800_after400_batch19_debugstackframes_validation.json) |
| 403 | [projectterminals](projectterminals_translation.json): `crates/project/src/terminals.rs` | 15 | 24 | 8 | 2 | [Passed](top800_after400_batch19_projectterminals_validation.json) |
| 404 | [settingsnumberfield](settingsnumberfield_translation.json): `crates/settings_ui/src/components/number_field.rs` | 60 | 16 | 3 | 1 | [Passed](top800_after400_batch19_settingsnumberfield_validation.json) |
| 405 | [componentpreview](componentpreview_translation.json): `crates/component_preview/src/component_preview.rs` | 37 | 16 | 3 | 1 | [Passed](top800_after400_batch19_componentpreview_validation.json) |
| 406 | [windowa11y](windowa11y_translation.json): `crates/gpui/src/window/a11y.rs` | 32 | 198 | 3 | 2 | [Passed](top800_after400_batch19_windowa11y_validation.json) |
| 407 | [titlebarcollab](titlebarcollab_translation.json): `crates/title_bar/src/collab.rs` | 10 | 5 | 3 | 1 | [Passed](top800_after400_batch19_titlebarcollab_validation.json) |
| 408 | [themesettingscore](themesettingscore_translation.json): `crates/theme_settings/src/settings.rs` | 52 | 125 | 3 | 1 | [Passed](top800_after400_batch19_themesettingscore_validation.json) |
| 409 | [docspreprocessor](docspreprocessor_translation.json): `crates/docs_preprocessor/src/main.rs` | 31 | 36 | 12 | 3 | [Passed](top800_after400_batch19_docspreprocessor_validation.json) |
| 410 | [editorscroll](editorscroll_translation.json): `crates/editor/src/scroll.rs` | 63 | 35 | 14 | 2 | [Passed](top800_after400_batch19_editorscroll_validation.json) |
| 411 | [workflowsteps](workflowsteps_translation.json): `tooling/xtask/src/tasks/workflows/steps.rs` | 106 | 65 | 9 | 1 | [Passed](top800_after400_batch19_workflowsteps_validation.json) |
| 412 | [projectsearchquery](projectsearchquery_translation.json): `crates/project/src/search.rs` | 43 | 52 | 12 | 1 | [Passed](top800_after400_batch19_projectsearchquery_validation.json) |
| 414 | [repleditor](repleditor_translation.json): `crates/repl/src/repl_editor.rs` | 17 | 11 | 5 | 1 | [Passed](top800_after400_batch19_repleditor_validation.json) |
| 415 | [predictionscorecli](predictionscorecli_translation.json): `crates/edit_prediction_cli/src/score.rs` | 13 | 10 | 10 | 1 | [Passed](top800_after400_batch19_predictionscorecli_validation.json) |
| 416 | [gitstageddiff](gitstageddiff_translation.json): `crates/git_ui/src/staged_diff.rs` | 44 | 5 | 7 | 1 | [Passed](top800_after400_batch19_gitstageddiff_validation.json) |
| 419 | [trustedworktrees](trustedworktrees_translation.json): `crates/project/src/trusted_worktrees.rs` | 21 | 100 | 6 | 1 | [Passed](top800_after400_batch19_trustedworktrees_validation.json) |
| 423 | [crashreporting](crashreporting_translation.json): `crates/crashes/src/crashes.rs` | 27 | 76 | 4 | 1 | [Passed](top800_after400_batch19_crashreporting_validation.json) |
| 425 | [gpuistyled](gpuistyled_translation.json): `crates/gpui/src/styled.rs` | 116 | 219 | 3 | 1 | [Passed](top800_after400_batch19_gpuistyled_validation.json) |

Each completed source has a `docs/<module>_translation.json` map connecting its
production functions to V declarations and retaining original comment text and
line numbers. The source audit verifies the exact Rust blob and all production
sections, including production code after inline test modules. Test-only Rust
functions are outside the production counts. Comment counts refer to parsed
comment tokens, not words; the original tokens also remain in each module's
`source_comments.v` archive.

## Behavior and ownership

- **401 `darwincommand`:** Command configuration, environment ordering, PATH/cwd resolution, stdio and pipe setup, spawn error cleanup, output/status and child release. The [Darwin adapter contract](darwincommand_adapters.md) covers libc/Mach and asynchronous process services.
- **402 `debugstackframes`:** Frame grouping and filtering, selected-thread refresh, delayed empty-list replacement, selection preservation, persistence, navigation and render models. See the [stack-frame adapter contract](debugstackframes_adapters.md).
- **403 `projectterminals`:** Task and interactive terminals, destination-scoped toolchain activation, environment precedence, remote/local transitions, cloning and prepared Windows quoting. See the [terminal adapter contract](projectterminals_adapters.md).
- **404 `settingsnumberfield`:** Exact signed/unsigned numeric specializations, floating-point rounding, saturation, parsing, step modifiers, keyboard/focus synchronization and accessibility actions. Native UI values and callbacks are described in its [translation map](settingsnumberfield_translation.json).
- **405 `componentpreview`:** Registry grouping/filtering, preview selection and reset, page rendering, workspace state and deferred persistence. Its [translation map](componentpreview_translation.json) identifies the registry, UI, scheduler and database adapters.
- **406 `windowa11y`:** Accessibility tree construction, focus and active descendants, node release repair, stable synthetic IDs, debug snapshots and subtree ownership. Its [translation map](windowa11y_translation.json) specifies typed AccessKit values and the exclusive subtree lease.
- **407 `titlebarcollab`:** Participant rendering, connection indicators, mute/deafen controls, screen menus and ordered sharing tasks. The [translation map](titlebarcollab_translation.json) records screen, room, canvas, telemetry and host scheduling boundaries.
- **408 `themesettingscore`:** Theme/font settings and getters, refresh/observer behavior and conditional theme overrides. The [translation map](themesettingscore_translation.json) describes typed settings/schema conversions and shared-theme ownership.
- **409 `docspreprocessor`:** Frontmatter, action/keybinding templates, ordered keymap lookup, schema validation orchestration, renderer dispatch, HTML metadata and AI-discovery output, component-aware native path handling and ordered typed logging. See the [preprocessor adapter contract](docspreprocessor_adapters.md).
- **410 `editorscroll`:** Shared split-view anchors, independent horizontal bounds, overscroll modes, save/hide timing, thumb states, cursor margins and remote/database restoration. See the [scrolling adapter contract](editorscroll_adapters.md).
- **411 `workflowsteps`:** Consuming workflow builders, platform scripts, checkout/test/artifact options, app-token typestate, reference operations, bot commits and pull-request steps. See the [workflow adapter contract](workflowsteps_adapters.md).
- **412 `projectsearchquery`:** Text/regex construction, Unicode matching, replacement captures and escaping, path/protocol filters, subrange offsets and incremental stream detection. See the [search adapter contract](projectsearchquery_adapters.md).
- **414 `repleditor`:** Jupytext and Markdown code selection, kernel/session actions, installation jobs, command errors and execution dispatch. See the [REPL adapter contract](repleditor_adapters.md).
- **415 `predictionscorecli`:** Owned background scoring, teacher-region cleanup, expected-patch fallback, context coverage, reports, paired token percentiles and summary JSON. See the [scoring adapter contract](predictionscorecli_adapters.md).
- **416 `gitstageddiff`:** Workspace reuse, repository selection, read-only diff configuration, hunk unstaging, toolbar state, item forwarding and subscription release. See the [staged-diff adapter contract](gitstageddiff_adapters.md).
- **419 `trustedworktrees`:** Trust hierarchy and restrictions, host-separated persistence, event/RPC propagation, worktree removal and Windows casing races. See the [trust adapter contract](trustedworktrees_adapters.md).
- **423 `crashreporting`:** Lazy connection/retry and keepalive ownership, crash messages and atomic tag batches, panic-data redaction, abort-message parsing, minidump lifecycle and platform-specific request construction. The [translation map](crashreporting_translation.json) specifies the native recording adapters and caller-scheduled runtime boundaries.
- **425 `gpuistyled`:** Consuming layout and typography builders, unit-preserving style values, text decorations and mutable style projections. Its [translation map](gpuistyled_translation.json) identifies sibling GPUI types and macros.

Rust owners become consuming V values; shared resources use `sync.arc.Arc` and
`Weak`, and independent copies use explicit cloning. Immutable inputs borrow
through `&T`; mutation uses exclusive `mut` parameters. Named lifetimes retain
borrowed string, settings, action and snapshot views. Owned requests/jobs retain
their inputs across external scheduling, with cancellation or stale-generation
checks where the source requires them.

Several adaptations address observed behavior of the current unmodified V
checker and generated cleanup:

- Accessibility subtree construction consumes the node builder and `finish()`
  returns it. This owning lease enforces the source's exclusive mutable access
  through move checking.
- The active scrollbar accessor returns a `Copy` snapshot of its two enum fields.
  This preserves their observed values without exposing an optional alias that
  the current checker allowed to coexist with manager mutation. Tests retain
  the snapshot across a state change and verify its stability.
- Native resource owners release their original resources and captured owners.
  The regex's raw PCRE2 program has its own small `Drop` value, leaving derived
  cleanup to release the enclosing capture-name map. Other custom destructors
  explicitly release or reset owned descendants. Resource counters, Arc counts,
  Weak expiry and selected ASAN poison probes check the original allocations.
- Documentation action lookup is a borrowed `Resources` receiver with an explicit
  return lifetime. Its negative control rejects an action reference escaping the
  local resources; a separate control rejects a relative path view into local
  storage. The positive control keeps the borrowed owner alive.

These are tested ownership adaptations for this batch, with no compiler patch or
ownership bypass. They do not claim complete equivalence between every current
V ownership-checker rule and Rust's borrow checker.

## Validation evidence

The completed module gates use unmodified **V 0.5.3 a00ad8d**, revision
`a00ad8d85bae2603dac4efb7081d614bdf7ae6ac`. The validator checks the actual
compiler's embedded revision, executable hash, version and clean tracked
upstream source. See the [toolchain record](top800_after400_batch19_toolchain.md).

Each recorded module gate includes a shared-library production build with every
declaration enabled, normal and ASAN/UBSAN behavior runs, negative ownership
fixtures rejected at their expected line, and imported positive controls compiled
and run in both configurations. The production flags are:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none
-no-parallel -W -no-skip-unused
```

The [aggregate receipt](top800_after400_batch19_validation.json) records:

- **18 production module builds passed**, including otherwise-unused declarations.
- **749 production functions** and **1,030 production comment tokens** match the
  pinned source inventory and translation maps.
- **120 behavior groups passed** normally and with ASAN/UBSAN.
- **25 negative ownership controls** failed at their expected source line with the
  expected diagnostic.
- **18 imported positive controls** compiled and ran normally and with ASAN/UBSAN.
- The [combined example](../examples/top800_after400_batch19/main.v) imports all
  18 selected modules and passed fresh normal and ASAN/UBSAN builds and execution.

Module tests were executed by their individual gates. Collection verified those
recorded receipts against current module, dependency, source-map, validation-input
and compiler fingerprints, freshly audited source coverage, then freshly built
and executed the combined example. Its execution model is
`verified_module_receipts_and_fresh_combined_execution`; receipt collection does
not claim a second execution of every individual behavior suite.

The separate [publication proof](top800_after400_batch19_publication.json)
compares an immutable commit's complete validated file sets and Git blobs with
the receipts.
Publication verification establishes committed identity; it does not rerun
behavior tests or establish additional native integration.

Sanitizer leak detection is disabled. The native-release and shared-lifetime
checks establish the ownership paths they exercise, without claiming exhaustive
leak freedom.

## Native and sibling-module boundaries

Missing GPUI, AccessKit/OS accessibility, Darwin process, debugger/DAP, terminal,
remote RPC, screen capture, kernel, database, mdBook/schema, prediction-metric and
scheduler services use typed injectable adapters or named placeholders. The
selected source's decisions and state changes remain in the translated module;
the host supplies the imported operations and real native identities. Required
missing operations return errors or explicit missing-adapter failures where
specified; optional UI sinks may default to no output.

Some portable entry points execute external operations in call order, while
owned job APIs expose the boundary for an asynchronous host. The host must deliver
timer wakeups, subscription/release events and weak-entity expiry according to
the relevant adapter contract. Passing the portable module gates does not establish
full integration of these features into a running desktop editor.

Crash reporting's default native backend records typed operations and reports
unavailable native compression. It does not launch a sidecar process, crash the
application or inspect another process's memory. Native adapters must supply
process creation, IPC, signal attachment, abort requests, memory access, files,
zstd and GPU services. `InitFuture` remains lazy; the caller schedules the owning
keepalive task and server session. Portable tests cover message/branch ordering,
retry and timeout behavior, parsing, file-owner transfer and release through these
adapters, not an end-to-end operating-system crash capture.

Search uses PCRE2 as the native adapter for `fancy_regex`; building the batch
requires PCRE2 headers and the `pcre2-8` library. Unicode/numeric capture names are
adapted and source replacement cases are tested, but the two engines' complete
pattern acceptance, diagnostics and resource limits are not asserted identical.
Default path/snapshot adapters cover documented behavior; live globset, CRDT and
proportional-layout services remain injectable.

## Published coverage

The [committed coverage inventory](top800_after400_batch19_coverage.json) at
`b28b76e29a5b1dd1a4b4703d9f1acbc65d6eb3bb` counts **785/800 (98.125%)** unique
ranked Rust sources with primary production maps, completion evidence and
committed V production code. This includes all **18 sources from this batch**.

The baseline contained **747/800** completed sources, so the earlier **687/800**
progress figure was already stale when this session started. The published count
is **747 baseline + 18 batch additions + 20 concurrent additions = 785**.
Concurrent work is retained and counted by the inventory without being credited
to this batch. The inventory measures committed source translations, not a
complete running editor or a new validation of every earlier translation.

## Reproduce the gates

Run from the repository root. Materialize the exact pinned Rust source snapshot
under `/path/to/zed`; the validator checks each selected source's Git blob
identity. Refresh the current unmodified V compiler before new validation. These
recorded compiler identifiers describe this run and are not pins for later work.

A complete fresh run validates and records one module at a time, then collects
all receipts and builds the combined executable once in each configuration:

```sh
VJOBS=1 bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"

python3 - /path/to/zed <<'PYTHON'
import json
from pathlib import Path
import subprocess
import sys

source_root = sys.argv[1]
selection = json.loads(Path("docs/top800_after400_batch19_selection.json").read_text())
for entry in selection["modules"]:
    module = entry["module"]
    report = f"build/batch19_{module}_fresh_validation.json"
    subprocess.run([
        sys.executable, "scripts/validate_top800_after400_batch19.py", source_root,
        "--module", module, "--sanitizers", "--output", report,
    ], check=True)
    subprocess.run([
        sys.executable, "scripts/record_top800_after400_batch19.py", report,
    ], check=True)

subprocess.run([
    sys.executable, "scripts/collect_top800_after400_batch19.py", source_root,
    "--output", "build/batch19_collected_validation.json",
], check=True)
PYTHON
```

The recorder writes completed module receipts and updates the selection only
when their source/dependency/input fingerprints still match the fresh run. The
collector reads those recorded receipts; it has no `--report` argument. Its
combined builds add `-parallel-cc` with `VJOBS=1` to split generated C while limiting
native compiler memory use. The validator sets `TMPDIR` inside `build/` and
normalizes ambient flags and test filters.

For an incremental module gate, add `--module editorscroll` (or another selected
module) to the validator and record the resulting report. Every module must use
the same compiler identity before collection, so refreshing the compiler also
requires refreshing the other module gates.

After publishing the recorded inputs and aggregate receipt, inspect an immutable
published commit without rebuilding:

```sh
python3 scripts/verify_top800_after400_batch19_publication.py \
  --revision origin/main --output build/batch19_publication.json
python3 scripts/audit_top400_coverage.py --revision origin/main \
  --selection docs/top800_after400_batch19_selection.json \
  --ranking-limit 800 --output build/batch19_coverage.json
```

The original selection proof can be reproduced separately:

```sh
python3 scripts/verify_top800_after400_batch19_selection.py \
  --output build/batch19_selection_proof.json
```
