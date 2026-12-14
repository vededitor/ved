# Tenth ownership batch beyond rank 400

## Completed scope

This batch translates **20 previously untranslated sources** from `top800.txt`,
at ranks **424–694**, excluding ranks 1–400. The immutable selection baseline is
`c25c5463ce349019aace2d8822fb0f77f7e5976d`. The [selection proof](top800_after400_batch10_selection_proof.json)
checks prior primary translation maps, source identities, completion claims,
reservations, and module directories at that commit. None of the selected
sources had an earlier accepted translation or reservation. Concurrent work in
the separate after-700 batch is preserved.

The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`.
Complete production maps cover **315 functions**, **592 original
production comment tokens**, and **9,121 production-section Rust lines**.
Logic comments remain next to the translated behavior where applicable; exact
comment inventories and Rust source locations are also retained in each module.
Production after inline Rust tests is included. Test-only Rust sections are
excluded from production counts and are covered by focused executable V tests.

| Rank | V module and notes | Rust source | Functions | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|
| 424 | [contextserverhttp](contextserverhttp.md) | `crates/context_server/src/transport/http.rs` | 13 | 57 | 12 |
| 437 | [editordocumentcolors](editordocumentcolors.md) | `crates/editor/src/document_colors.rs` | 8 | 0 | 7 |
| 442 | [ollamaclient](ollamaclient.md) | `crates/ollama/src/ollama.rs` | 15 | 3 | 8 |
| 507 | [hangtelemetry](hangtelemetry.md) | `crates/hang_telemetry/src/hang_telemetry.rs` | 15 | 68 | 7 |
| 515 | [filediffview](filediffview.md) | `crates/git_ui_core/src/file_diff_view.rs` | 26 | 4 | 8 |
| 554 | [openaicompatible](openaicompatible.md) | `crates/language_models/src/provider/open_ai_compatible.rs` | 26 | 4 | 6 |
| 558 | [tabulartable](tabulartable.md) | `crates/tabular_data_preview/src/table_view.rs` | 22 | 41 | 7 |
| 565 | [pickerpreview](pickerpreview.md) | `crates/picker_preview/src/picker_preview.rs` | 19 | 19 | 8 |
| 592 | [predictioncontextretrieval](predictioncontextretrieval.md) | `crates/edit_prediction_cli/src/retrieve_context.rs` | 10 | 25 | 8 |
| 595 | [gitblame](gitblame.md) | `crates/git/src/blame.rs` | 13 | 43 | 15 |
| 598 | [predictionjumps](predictionjumps.md) | `crates/edit_prediction_metrics/src/jumps.rs` | 22 | 7 | 17 |
| 604 | [googleprovider](googleprovider.md) | `crates/language_models/src/provider/google.rs` | 27 | 13 | 8 |
| 616 | [uiindentguides](uiindentguides.md) | `crates/ui/src/components/indent_guides.rs` | 15 | 35 | 6 |
| 628 | [storedprompts](storedprompts.md) | `crates/prompt_store/src/prompts.rs` | 11 | 41 | 10 |
| 647 | [lspdocumentcolors](lspdocumentcolors.md) | `crates/project/src/lsp_store/document_colors.rs` | 8 | 0 | 7 |
| 665 | [debuggeruicore](debuggeruicore.md) | `crates/debugger_ui/src/debugger_ui.rs` | 2 | 35 | 7 |
| 680 | [lspinlayhints](lspinlayhints.md) | `crates/project/src/lsp_store/inlay_hints.rs` | 23 | 29 | 9 |
| 691 | [pickerrender](pickerrender.md) | `crates/picker/src/render.rs` | 7 | 11 | 7 |
| 692 | [perfrunner](perfrunner.md) | `tooling/perf/src/implementation.rs` | 13 | 113 | 6 |
| 694 | [lspservertree](lspservertree.md) | `crates/project/src/manifest_tree/server_tree.rs` | 20 | 44 | 6 |
| **Total** | **20 sources** | | **315** | **592** | **169** |

## Compiler and validation

All gates use unmodified **V 0.5.3 e34fe25**, source revision
`e34fe25f53d38cdd1174b562bc70da33b4e2824b`, and the explicit upstream
`v_ownership` executable. Its SHA-256 is
`f6fe09a0772c61245f7f418dbed06fc4b58f2c574afcf8620e11927e1b1d1e52`.
The gate checks the launcher version, embedded compiler revision, source-tree
cleanliness, and compiler executable identity. No compiler patches are used.

Production and behavioral compiler flags are:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

All twenty production modules compile with unused declarations included.
**169 behavior groups** pass normally and under **AddressSanitizer and
UndefinedBehaviorSanitizer**. **26 negative ownership/API fixtures** are
rejected at the exact annotated source line and diagnostic. **20 imported
positive controls** compile and run normally and under sanitizers. One negative
fixture specifically verifies that an owned inlay-hint snapshot cannot be
returned as an interior reference; its diagnostic is a result-type mismatch,
while the other fixtures exercise moves and owner/borrow constraints.

The [combined example](../examples/top800_after400_batch10/main.v) imports all
twenty modules. A fresh normal compile/run and a fresh ASan/UBSan compile/run
both pass after collection of the module gates.

The [aggregate receipt](top800_after400_batch10_validation.json) records
`verified_module_gates_and_fresh_combined_execution`. Each module gate ran on
its own final sources. The collector rechecks complete source and dependency
file sets, source/map/validator hashes, compiler identity, flags, every test and
fixture, and the pinned source inventory. It binds the historical selection
proof to the selected identities, runs the combined example, and checks the
snapshots again. It does not describe collected module executions as a new
execution of every individual test. Per-module receipts are linked from the
[completed selection](top800_after400_batch10_selection.json).

Sanitizer runs use `ASAN_OPTIONS=detect_leaks=0`; global leak scanning is disabled.
Targeted lifetime checks additionally verify actual Arc/Weak counts, native
release callbacks, task cancellation, and C allocation counters. The receipt
does not claim an exhaustive absence of every possible allocation leak.

## Ownership translation and source parity

Strings, arrays, contexts, requests, jobs, and returned elements move where the
Rust source transfers ownership. Explicit V borrows and named lifetimes model
shared access; real `sync.arc.Arc` and `Weak` values retain shared entities and
allow stale callbacks to expire. Native leaf destructors and same-local Arc
finalizers cover normal exits, errors, cancellation, and callback-returned
owners. Scoped cleanup also releases heap-promoted headers where the current V
compiler needs a free-function helper to emit that release.

The final review produced several concrete corrections with executable checks:

- Prompt catalog and inlay-cache views retain their owner's named lifetime.
  Their item getters return explicit owned snapshots because current V can
  otherwise accept a second accessor that returns a dangling interior pointer.
  Inlay mutable views use scoped replacement/setter methods to preserve updates
  to the stored cache. Tests retain these values after cache/context destruction
  and check native shared owners and final release.
- File-diff loading releases the first workspace upgrade before asynchronous
  buffer loading and upgrades it again for pane insertion. Closing the workspace
  during loading therefore prevents insertion. Callbacks retain weak view/base
  relationships, and debounce loops restart a fresh 250 ms timer with timer-first
  selection. All save-option flags and defaults, opaque font/highlight owners,
  and the exact toolbar rem spacing are retained.
- Picker preview cancellation releases queued jobs and request owners. Weak
  callbacks skip expired previews. Reused-buffer and awaited-buffer returns
  release both project-path payloads and their promoted headers. Highlight
  values retained by rendered elements survive preview clearing and release
  when the element is destroyed.
- Google and OpenAI-compatible request configuration leaves the existing
  first-400 completion modules untouched. Their immutable request types require
  explicit deep copies of retained transcript/tool fields at the integration
  boundary before the consumed original is released. Sanitized tests inspect
  nested data after that transfer, and rate-limit permits survive with streams.
- HTTP transport retains detached SSE bodies/senders and authenticated DELETE
  captures independently of the transport. Source-specific retry/challenge,
  notification, header, ping, continuation, and EOF behavior is preserved.
  Whitespace handling uses Rust's exact Unicode White_Space set.
- Git blame is checked against three unchanged pinned golden fixtures, including
  every entry field. The parser preserves metadata inheritance, quoted/octal
  path decoding, zero-SHA handling, and process/error ordering. Prompt rendering
  retains Unicode clipping biases, diagnostic ordering, reload/error behavior,
  and watcher teardown. Retrieval and jump metrics preserve byte offsets,
  newline rules, ordered matching, and the distinction between exact anchors
  and the context relevance window.

The source-by-source notes linked above explain the remaining module-specific
algorithms, adapters, and validation cases. Source license provenance is retained;
the tabular-preview crate declares no package license, so its port does not
invent an SPDX identifier.

## Native integration contracts

Missing sibling/platform functions have typed adapters so all production
modules compile. These contracts cover GPUI/editor rendering, filesystem and
application executors, buffer snapshots/anchors, project and language-server
operations, HTTP/OAuth/credentials, telemetry sampling/symbolication, and process
I/O. The local source algorithms and state transitions remain in V. Adapter hosts
must retain scheduled captures, implement cancellation and native release, and
supply the documented asynchronous operations. Existing translated provider
capability and completion-conversion modules are called directly where available.

The module gates and combined example validate the translated behavior and
ownership at these boundaries. Native application attachment uses the host
contracts described in each module's notes.

## Reproduction

With the pinned, unmodified V checkout, build the explicit ownership compiler:

```sh
./v -d ownership -o v_ownership vlib/v/v.v
```

Run every module and the combined example in one sequential validation:

```sh
V_COMPILER=/path/to/v/v_ownership \
  python3 scripts/validate_top800_after400_batch10.py /path/to/pinned/zed \
  --sanitizers --output build/top800_after400_batch10_fresh_validation.json
```

For parallel work, select modules using repeated `--module` arguments with
separate output files. `scripts/collect_top800_after400_batch10.py` accepts those
reports with repeated `--report` arguments, verifies their exact current inputs,
and performs the fresh combined execution. Changed sources or incomplete gates
are rejected.

Ports were pushed incrementally to `main` with lease-checked branch updates.
The immutable publication and coverage evidence is recorded after the completed
source/evidence commit.
