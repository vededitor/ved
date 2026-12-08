# Twenty translations after rank 400 — batch 14

**Completed: twenty translations with ownership validation.** The
[selection manifest](top800_after400_batch14_selection.json) records twenty
completed translations. The
[aggregate report](top800_after400_batch14_validation.json) verifies all twenty
production modules, **180 behavior groups**,
**31 intended ownership rejections**, and **20 imported positive controls**.
Behavior suites and positive controls pass both normal and ASAN/UBSAN execution.
The fresh [combined example](../examples/top800_after400_batch14/main.v) also
passes normal and sanitized builds and execution. Collection verified every
module, dependency, compiler and validation-input fingerprint before its fresh
combined run. A draft source map or reservation does not count as completed
validation.

## Scope and provenance

This batch selects exactly twenty previously untranslated entries of
`top800.txt`, all after rank 400. The immutable selection baseline is
`73dfb17e65a4c026f4700d07a2d3130ff3b04551`. The
[selection proof](top800_after400_batch14_selection_proof.json) checks existing
primary mappings, completion claims, manifest entries and reservations at that
tree. Every selected module was absent and none of the twenty source paths was
already claimed. Ranks 1–400 are excluded from the twenty-source selection.

The [committed coverage inventory](top800_after400_batch14_coverage.json)
examines published commit `e508c7a7eff7d1235f0709b87fc5bce24d0c64e5` and records
all twenty selected sources as published primary translations. Ranked coverage
increases from **667/800** at this batch's selection baseline to
**687/800 (85.875%)**. Coverage of ranks 1–400 remains **399/400** and ranks
1–200 remains **199/200**. Concurrent batch-15 reservations are preserved and
excluded from the completed-source count. This committed-tree inventory checks
published mappings, completion evidence and production files; it does not rerun
all historical translations or claim complete native editor integration.

All source mappings use Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production inventory contains
**416 Rust functions, 906 original production comment tokens and 13,684
production-section lines**. The source audit excludes Rust test-only blocks and
includes production code occurring after test blocks. Macro declarations and
derived behavior are translated in addition to those explicit function counts.

| Rank | Rust source | V module and adapter guide | Functions | Comments | Evidence |
| ---: | --- | --- | ---: | ---: | --- |
| 418 | `crates/settings_content/src/editor.rs` | [editorsettingscontent](editorsettingscontent_adapters.md) | 14 | 420 | [Map](editorsettingscontent_translation.json), [gate](top800_after400_batch14_editorsettingscontent_validation.json) |
| 434 | `crates/editor/src/rewrap.rs` | [editorrewrap](editorrewrap_adapters.md) | 10 | 16 | [Map](editorrewrap_translation.json), [gate](top800_after400_batch14_editorrewrap_validation.json) |
| 438 | `crates/language_model/src/registry.rs` | [languagemodelregistry](languagemodelregistry_adapters.md) | 47 | 56 | [Map](languagemodelregistry_translation.json), [gate](top800_after400_batch14_languagemodelregistry_validation.json) |
| 450 | `crates/language_model_selector/src/language_model_selector.rs` | [languagemodelselector](languagemodelselector_adapters.md) | 31 | 4 | [Map](languagemodelselector_translation.json), [gate](top800_after400_batch14_languagemodelselector_validation.json) |
| 451 | `crates/edit_prediction/src/example_spec.rs` | [editpredictionspec](editpredictionspec_adapters.md) | 10 | 28 | [Map](editpredictionspec_translation.json), [gate](top800_after400_batch14_editpredictionspec_validation.json) |
| 458 | `crates/workspace/src/security_modal.rs` | [securitymodal](securitymodal_adapters.md) | 17 | 25 | [Map](securitymodal_translation.json), [gate](top800_after400_batch14_securitymodal_validation.json) |
| 461 | `crates/agent_ui/src/terminal_thread_metadata_store.rs` | [terminalthreadmetadata](terminalthreadmetadata_adapters.md) | 33 | 0 | [Map](terminalthreadmetadata_translation.json), [gate](top800_after400_batch14_terminalthreadmetadata_validation.json) |
| 465 | `crates/zed_actions/src/lib.rs` | [zedactions](zedactions_adapters.md) | 4 | 204 | [Map](zedactions_translation.json), [gate](top800_after400_batch14_zedactions_validation.json) |
| 477 | `crates/ui/src/components/button/toggle_button.rs` | [togglebuttongroup](togglebuttongroup_adapters.md) | 29 | 13 | [Map](togglebuttongroup_translation.json), [gate](top800_after400_batch14_togglebuttongroup_validation.json) |
| 486 | `crates/gpui/examples/shadow.rs` | [shadowexample](shadowexample_adapters.md) | 10 | 15 | [Map](shadowexample_translation.json), [gate](top800_after400_batch14_shadowexample_validation.json) |
| 503 | `crates/language/src/proto.rs` | [languageproto](languageproto_adapters.md) | 33 | 30 | [Map](languageproto_translation.json), [gate](top800_after400_batch14_languageproto_validation.json) |
| 517 | `crates/git_ui/src/stash_picker.rs` | [gitstashpicker](gitstashpicker_adapters.md) | 27 | 2 | [Map](gitstashpicker_translation.json), [gate](top800_after400_batch14_gitstashpicker_validation.json) |
| 519 | `crates/edit_prediction_metrics/src/prediction_score.rs` | [predictionscore](predictionscore_adapters.md) | 20 | 0 | [Map](predictionscore_translation.json), [gate](top800_after400_batch14_predictionscore_validation.json) |
| 520 | `crates/tabular_data_preview/src/renderer/table_header.rs` | [tabularheader](tabularheader_adapters.md) | 23 | 27 | [Map](tabularheader_translation.json), [gate](top800_after400_batch14_tabularheader_validation.json) |
| 525 | `crates/collab_ui/src/collab_panel/channel_modal.rs` | [channelmodal](channelmodal_adapters.md) | 23 | 1 | [Map](channelmodal_translation.json), [gate](top800_after400_batch14_channelmodal_validation.json) |
| 531 | `crates/ui/src/components/context_menu/preview.rs` | [contextmenupreview](contextmenupreview_adapters.md) | 12 | 0 | [Map](contextmenupreview_translation.json), [gate](top800_after400_batch14_contextmenupreview_validation.json) |
| 544 | `crates/git_ui/src/commit_tooltip.rs` | [gitcommittooltip](gitcommittooltip_adapters.md) | 16 | 7 | [Map](gitcommittooltip_translation.json), [gate](top800_after400_batch14_gitcommittooltip_validation.json) |
| 551 | `crates/json_schema_store/src/json_schema_store.rs` | [jsonschemastore](jsonschemastore_adapters.md) | 16 | 16 | [Map](jsonschemastore_translation.json), [gate](top800_after400_batch14_jsonschemastore_validation.json) |
| 588 | `crates/workspace/src/welcome.rs` | [welcomepage](welcomepage_adapters.md) | 28 | 1 | [Map](welcomepage_translation.json), [gate](top800_after400_batch14_welcomepage_validation.json) |
| 599 | `crates/edit_prediction_cli/src/repair.rs` | [predictionrepair](predictionrepair_adapters.md) | 13 | 41 | [Map](predictionrepair_translation.json), [gate](top800_after400_batch14_predictionrepair_validation.json) |

## Retained behavior

The editor-settings port includes all eleven settings records and 95 optional
fields, complete enum domains and aliases, numeric wrappers, defaults, merge
rules, codecs and schema metadata. The action port expands 150 concrete action
types, preserving namespaces, aliases, target gating, skipped/internal actions,
payload equality, required fields and Serde decoding behavior. Explicit
application registration replaces Rust's linker inventory. The outline
callback keeps its one-time shared initialization contract.

The wrapping implementation retains paragraph selection, comment prefixes,
indentation, grapheme boundaries, script transitions and source punctuation
rules. Prediction examples retain Markdown sections, cursor markers, patches,
front matter and owned/shared file paths. Prediction scoring preserves candidate
tie-breaking, total float ordering, cursor offsets, multi-document matching,
context coverage and the existing executable metric engines. Repair retains
feedback generation, cached shared clients, immediate/deferred results, batch
polling, reprocessing and error propagation. Protocol conversion retains wire
values, vector clocks, operation chunking, anchors, diagnostics and transactions.

The component and workspace ports retain render descriptions and their state
transitions. This includes toggle-button rounding, accessible labels and all
fourteen component previews; all eight context-menu examples, callbacks,
persistent rebuilds, placement, debug selectors and keyed state; all fifty
shadow examples; trust choices and modal dismissal; stash search/selection,
commit tooltips, welcome-page actions and channel management. The table header
retains natural ordering, fuzzy matching, hidden/frozen columns, filtering,
sorting and callback data.

The schema store retains static/dynamic caches, invalidation, LSP resolution,
feature-flag injection, action-name conversion and file associations. Embedded
TypeScript/package schemas are pinned source assets. The model registry retains
provider identities, ordering, extension registration, authorization, active
models, events and task cancellation. Model selection retains its source UI
selection and refresh rules. Terminal metadata retains local/remote contexts,
titles, indexes, queued database work, reloads and migrations.

## Ownership and integration boundaries

Rust-owned strings, vectors, maps and aggregate values become owning V values.
Borrowed inputs and views use reference parameters and current apostrophe
lifetimes. Mutable receivers preserve exclusive update boundaries; independent
snapshots clone explicitly. Shared entities, clients, providers, tasks and
native resources use upstream `sync.arc` Arc/Weak ownership and explicit release
or cancellation hooks. Consuming builders transfer complete owners rather than
extracting owning fields from aggregates.

Each module includes a positive imported ownership control and negative
fixtures that must fail at their marked source line for the intended ownership
reason. Behavior tests include shared-count, Weak-expiry and native-release
checks where those resource contracts apply. Test execution keeps `-ownership`
and `-gc none` enabled.

Missing native or sibling services use the typed adapter contracts linked in
the table. They include GPUI rendering and event loops, filesystem/database
operations, LSP responses, native model/teacher clients, scheduling, selected
parsers and serializers, and existing third-party diff engines. Source-local
algorithms and state transitions remain in the translated modules. A complete
native Zed application still requires those host implementations; successful
module compilation does not claim a working editor GUI.

The latest unmodified compiler exposed cleanup-lowering limitations involving
nested return branches, promoted string owners, optional Arc values, discarded
owned arguments, borrowed local owners and partial aggregate moves. Ordinary
owning helper functions and explicit clone/drop
boundaries preserve behavior without patching the compiler or weakening its
checks. Borrowed-view loan limitations documented in prior batches remain
relevant. ASAN leak detection is disabled; exact resource counters and ownership
controls are targeted evidence, not an exhaustive leak-free guarantee.

The cleanup review also found a method-name mismatch in this compiler revision.
The [ownership checker](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/types/checker_ownership_d_ownership.v)
uses the [type checker's module-qualified method name](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/types/checker.v),
while the [C generator's cleanup lookup](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/vlib/v/gen/c/fn.v)
leaves an already dotted method name unchanged. Retained generated code showed
missing cleanup for owned method-local values and consumed task receivers. The
affected translated APIs now delegate resource-owning bodies to ordinary
functions or explicitly release whole owners after their last use. Tests check
native release counts, Arc counts and weak expiry on successful, skipped and
error paths. These adaptations keep both the public APIs and upstream compiler
unchanged.

Allocations crossing consuming standard-library APIs, including
`strings.Builder` writes/`str`, and compiler-promoted heap wrappers remain
outside these cleanup guarantees. The source passes those owners according to
the API's ownership contract; the gate does not establish that every allocation
inside the compiler or standard library is reclaimed.

### Existing dependency compatibility repair

The new toggle-button module imports the existing `buttonlike` implementation.
The fresh compiler rejected its consuming `ButtonLike.child` builder after
an inline append. A small equivalent helper now performs that append through
a mutable borrow before the complete owner returns. The existing module's
seven behavior groups passed normally and under ASAN/UBSAN; the separate
[regression record](top800_after400_batch14_buttonlike_regression.json) preserves
that evidence without replacing its historical validation.

`buttonlike` is rank **382**. This is a dependency compatibility repair, not one
of the twenty newly translated sources. It is the only intended change to
existing V production code in this batch; the twenty new translations remain
after rank 400.

## Compiler and validation

The [toolchain record](top800_after400_batch14_toolchain.md) identifies unmodified
upstream **V 0.5.3**, revision
`2ca397c45647f94f834dc5397c6f2c1c253552e0`, using the production-built direct
ownership entry point `build/toolchain/v/v_ownership`. The upstream refresh,
bootstrap interruption, successful direct-driver build and executable hashes
are recorded. The repository's production compiler requirement remains enabled.
The executable SHA-256 is
`448f4c3f133f2cd960dc7a36313f2be3321dea825033ae92e333548aa73adb6c`.

Production modules compile with all declarations retained:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

Behavior suites and imported positive controls compile and execute normally and
with GCC AddressSanitizer plus UndefinedBehaviorSanitizer. Negative controls
require the expected ownership rejection. A zero exit code accompanied by a
memory diagnostic still fails the gate. `-nocache` avoids stale generated
ownership/destructor code from previous compiler builds.

The final collector verified unchanged source, mapping, local-dependency,
validation-script and compiler fingerprints for all twenty completed gates.
It records collected module execution separately from its fresh combined build
and execution, both of which passed normally and with ASAN/UBSAN. The combined
example uses upstream `-parallel-cc` and `VJOBS=1` to reduce peak native-compiler
memory while keeping the full ownership and sanitizer flags.

The [aggregate receipt](top800_after400_batch14_validation.json) records
execution, while the [coverage inventory](top800_after400_batch14_coverage.json)
records published source completion. The separate
[publication proof](top800_after400_batch14_publication.json) checks that an
immutable published tree contains the validated files and input hashes; that
identity check does not claim another execution run or native GUI integration.
Individual source maps, module receipts and adapter contracts are linked in the
twenty-source table above.

## Reproduction

Refresh the upstream compiler as required by `AGENTS.md`; the recorded revision
is provenance for this run, not a pin for future work. Set `V_COMPILER` to the
actual production ownership executable.

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch14.py /path/to/pinned/zed-source \
  --module editorsettingscontent --sanitizers \
  --output build/batch14_editorsettingscontent_gate.json

python3 scripts/audit_top800_after400_batch14.py /path/to/pinned/zed-source
python3 scripts/verify_top800_after400_batch14_selection.py \
  --output docs/top800_after400_batch14_selection_proof.json
```

Run module gates sequentially on memory-constrained hosts. Pass all twenty
successful gate files to `scripts/collect_top800_after400_batch14.py` using
repeated `--report` arguments. Recording a module receipt requires a complete,
sanitized fresh gate; reservations do not count as completed sources.

## Attribution

The GPUI shadow example retains Apache-2.0 attribution. The other selected Zed
sources retain GPL-3.0-or-later attribution. Original source comments are
preserved, and each module is a modified V translation of its pinned Rust source.
The wrapping module records the provenance and attribution of its pinned Unicode
script data in its own adapter guide and supporting files.
