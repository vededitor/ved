# Ownership batch eight: twenty sources beyond rank 400

Completed **20 previously untranslated Rust source files** from `top800.txt`, using parallel agents and independent source/ownership review. All selected production functions and comments have mapped V translations. The combined executable imports all twenty modules and exercises every imported positive ownership control.

The pinned Rust source is `1ee5d079e0c70319134f3579db345be210b808bb`. The [completed selection](top800_after400_batch8_selection.json) records ranks, paths, exact source blobs, source licenses and individual validation receipts. Production maps cover **256 functions or required declarations**, **474 original comment tokens** and **7,558 production-section Rust lines**. Production sections after inline Rust test modules are included. Original comments are preserved inline or in compiling comment archives.

## Selection and source coverage

Ranks **1–400 were excluded**. The [historical selection proof](top800_after400_batch8_selection_proof.json) inspects immutable baseline `757a89371b447b2fefcb64e4b1665228b826eea6`. It checks 8,884 Git blobs, 1,631 metadata JSON files, 522 primary source-identity records, 412 manifest module records and 3 reservations. None of the twenty selected source identities had a primary map, manifest claim, reservation or completed translation; all selected module directories were absent.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 417 | `crates/gpui/src/window/native_view.rs` | [`gpuinativeview`](../gpuinativeview/) | 16 | 103 | 5 | 1 |
| 463 | `crates/edit_prediction/src/udiff.rs` | [`predictionudiff`](../predictionudiff/) | 7 | 5 | 5 | 1 |
| 530 | `crates/agent_skills/global_skill_paths.rs` | [`globalskillpaths`](../globalskillpaths/) | 16 | 63 | 4 | 1 |
| 540 | `crates/language/src/runnable.rs` | [`languagerunnable`](../languagerunnable/) | 10 | 3 | 4 | 1 |
| 573 | `crates/edit_prediction_cli/src/split_dataset.rs` | [`splitdataset`](../splitdataset/) | 6 | 39 | 8 | 1 |
| 591 | `crates/workspace/src/tasks.rs` | [`workspacetasks`](../workspacetasks/) | 9 | 0 | 5 | 1 |
| 609 | `crates/gpui/src/elements/anchored.rs` | [`gpuianchored`](../gpuianchored/) | 16 | 40 | 3 | 1 |
| 635 | `crates/agent_ui/src/conversation_view/subagent_card.rs` | [`subagentcard`](../subagentcard/) | 13 | 43 | 6 | 1 |
| 640 | `crates/title_bar/src/application_menu.rs` | [`applicationmenu`](../applicationmenu/) | 12 | 27 | 6 | 2 |
| 642 | `crates/agent_ui/src/agent_connection_store.rs` | [`agentconnections`](../agentconnections/) | 14 | 1 | 6 | 1 |
| 648 | `crates/theme/src/fallback_themes.rs` | [`fallbackthemes`](../fallbackthemes/) | 4 | 10 | 4 | 1 |
| 653 | `crates/language_models/src/language_models.rs` | [`languagemodelsinit`](../languagemodelsinit/) | 5 | 6 | 5 | 1 |
| 677 | `crates/language_model/src/api_key.rs` | [`apikeystate`](../apikeystate/) | 18 | 22 | 7 | 1 |
| 683 | `crates/git_ui/src/multi_diff_view.rs` | [`multidiffview`](../multidiffview/) | 24 | 4 | 6 | 1 |
| 690 | `crates/agent_servers/src/acp/session_updates.rs` | [`acpsessionupdates`](../acpsessionupdates/) | 10 | 9 | 5 | 1 |
| 706 | `crates/agent/src/tools/fetch_tool.rs` | [`fetchtool`](../fetchtool/) | 9 | 75 | 8 | 1 |
| 717 | `crates/editor/src/mouse_context_menu.rs` | [`mousecontextmenu`](../mousecontextmenu/) | 5 | 13 | 4 | 1 |
| 727 | `crates/theme_selector/src/icon_theme_selector.rs` | [`iconthemeselector`](../iconthemeselector/) | 19 | 1 | 3 | 1 |
| 740 | `crates/vim/src/normal/mark.rs` | [`vimmark`](../vimmark/) | 10 | 4 | 4 | 1 |
| 743 | `crates/sqlez/src/statement.rs` | [`sqlezstatement`](../sqlezstatement/) | 33 | 6 | 6 | 3 |

Each module has production V, behavior tests, imported ownership fixtures, an exact `docs/<module>_translation.json` inventory and a `docs/<module>_adapters.md` boundary description. The audit checks complete production ranges, function/comment inventories, pinned source blobs and mapped V declarations. These checks support review; they are not a formal equivalence proof.

## Validation

The [aggregate receipt](top800_after400_batch8_validation.json) verifies all completed module gates against exact source, dependency, validation-script and compiler identities. It regenerates the historical selection proof, rechecks every frozen receipt, and freshly builds/runs the [combined executable](../examples/top800_after400_batch8/main.v).

- **20 complete production modules** compile with ownership checking and unused declarations included.
- **104 behavior groups** pass normally and under AddressSanitizer/UndefinedBehaviorSanitizer.
- **23 negative ownership fixtures** fail at the expected source line with the intended ownership diagnostic.
- **21 imported positive controls** compile and execute normally and under both sanitizers.
- The combined executable passes normal and sanitized execution.
- The runner rejects assertion failures and memory diagnostics even if a generated test runner returns status zero.

Compiler: **V 0.5.3 325230c**, unmodified upstream revision `325230cf47b32d3c5f76c079227d0c9e88d5dbc5`. The explicit `v_ownership` executable, embedded source revision, bootstrap identity and executable SHA-256 are recorded and rechecked. The managed compiler was refreshed from upstream; it was not patched or downgraded.

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Ambient compiler flags and test filters are cleared. Sanitized execution uses `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Global leak scanning is disabled. Targeted Weak-expiry, shared-owner, native-release and cancellation checks cover the exercised lifetimes. Validation runs on Linux; native UI and other unavailable services use typed host adapters.

## Ownership decisions

Owned strings, arrays, requests, menu trees, tasks and callback captures move into their consumers. Synchronous inputs use borrows and named lifetimes where appropriate. Shared entities, clients, credentials and native leases use actual `sync.arc.Arc`/`Weak` owners. Explicit clones retain shared owners, and Drop implementations release native resources and owned fields.

Current upstream V does not enforce every aggregate or returned-reference loan exactly as Rust does. Conservative storage ownership handles the gaps exposed by focused probes. SQLite statements retain their native connection through an Arc lease. Text/blob results are explicit owning `ColumnSnapshot` aggregates: they survive other column reads, stepping, reset and statement destruction. Native bytes are copied once; `into_column` consumes the snapshot. Dedicated rejection fixtures verify moves of statements and both column snapshot types.

Language-model observers retain Weak registry tokens and shared client/credential owners. Guards are explicitly released on every return path; tests verify strong counts and registry expiry. Runnable grouping allocates independent output groups. Prediction results and opened-buffer maps use explicit owning containers for partial moves. Application-menu trees use owned flat arenas with deep clones; rendered controls retain callback handle snapshots across menu rebuilds. Diff-view tests verify editor retention after view disposal and release of both subscriptions.

## Preserved behavior and reviewed corrections

**Data and text.** Dataset splitting preserves last-equals parsing, percentage/count/rest rules, rounding and clamping, sorted stratification groups, invalid/missing-JSON fallback groups, greedy allocation and native file output. UTF-8 and source line endings are checked. Independent review caught and fixed V's extra acceptance of underscores in percentages. The exact source random shuffle remains a typed sibling adapter. Prediction diff handling preserves single-file restrictions, inline cursor extraction, context resolution, anchors, project refresh/create/delete/rename operations and edit dispatch; the exact sub-line differ remains an explicit dependency.

**UI and editor logic.** Runnable capture/range traversal, anchored layout and Vim marks preserve source-local ordering and calculations. Fallback themes preserve all 144 theme-color assignments, 42 status assignments, 43 ordered syntax entries, seven accent colors, eight player palettes and refinement alpha behavior. Icon selection, mouse context menus, subagent cards, workspace tasks and application menus retain their filtering, actions, state transitions, scheduling and rendering descriptions. Multi-file diff views preserve load order, path traversal, excerpt sorting and editor forwarding. Distinct retained HighlightedText/Font/ProjectPath wrappers preserve complete native values; breadcrumbs retain both Option levels, and save options retain all source booleans/defaults.

**Services and resources.** Fetch tasks preserve input/authorization ordering, redirect limits and reauthorization, URL/header/error handling, conversion selection and cancellation. API-key state preserves environment/keychain distinctions, read gating, cached/in-flight completion and URL changes. Connection stores preserve shared in-flight receipts, restart/version/loading state and native cleanup. ACP updates preserve request/session staging and delivery. Language-model initialization registers all seventeen built-ins in order, including Mistral's global constructor, compatible-provider collision/replacement policy and extension synchronization. Native views retain focus/bounds/draw/cleanup behavior through a typed platform boundary. SQLite uses real native SQL for prepare/tail parsing, binding, stepping, reset/finalization, column types, cardinality and errors.

## Integration boundaries and licensing

Typed adapters represent missing sibling services and native APIs with explicit inputs and ownership transfers. Hosts still need to connect GPUI rendering/scheduling, project/editor operations, platform paths, credentials, HTTP/parser/HTML conversion, exact random shuffling and the text-diff engine. Opaque native wrappers preserve values the source forwards without inspecting. These checks establish translated module behavior and ownership boundaries; a complete native Zed application still needs that integration.

Source license manifests and their pinned Git blobs are recorded in the selection: **two GPUI sources use Apache-2.0**, and **eighteen sources use GPL-3.0-or-later**. Reused dependencies retain their existing licenses.

## Reproduction and publication

Refresh the latest unmodified upstream V compiler with `bash scripts/update_v.sh`, then build its explicit ownership driver before fresh validation:

```sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership -gc none -prealloc \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch8.py /path/to/zed \
  --sanitizers --output build/top800_after400_batch8_fresh.json
```

`record_top800_after400_batch8.py` records completed module gates. `finalize_top800_after400_batch8.py` verifies frozen receipts and freshly executes the combined example. Changed module/dependency bytes or a different compiler require new receipts.

Completed ports and reviewed corrections were pushed incrementally to `main` using non-forced expected-head updates, preserving concurrent work. The [publication proof](top800_after400_batch8_publication.json) checks complete committed module/dependency file sets and all validation-input hashes against an immutable published tree. Its source commit identifies the exact validated snapshot.

Publication identity passed for source snapshot `e794f239c48c7da19412e5435bc8dc60f633a57d`: **209 source and validation files**, with exact file-set checks across **25 module/dependency directories**. The final documentation commit adds this proof and the coverage snapshot; validated source and receipt bytes remain unchanged.

The [committed coverage snapshot](top800_after400_batch8_top800_coverage.json) recognizes **all 20 sources in this batch** and records **537/800 completed ranked sources (67.125%)** overall. Coverage within ranks 1–400 remains 399/400; this batch selected only ranks 401–800.
