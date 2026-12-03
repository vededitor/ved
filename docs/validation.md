# Validation

These records describe their original batches. The current ranking is [top 200.txt](<../top 200.txt>); references below to `top50.txt` and its former 100-entry size are historical. See the [current README](../README.md) for translation progress.

## Fourteenth source: native agent

The rank-14 translation adds `nativeagent`, covering **143 production function bodies**, **two trait declarations**, and all **342 production comments**. Both production sections around the inline test module are included. One test-only helper and the test modules are excluded. The whole-module native shared library and the combined twelve-module executable compile with `-ownership`; the combined example runs with exit status **0**. All thirteen source inventories and their applicable comment checks pass. **No tests were written, ported, or run for rank 14.**

The [fourteenth-source validation record](native_agent_validation.md) records source and compiler identities, compilation commands, source-review corrections, and adapter limits. The concurrent rank-11 outline-panel commit was preserved. This checkout covers ranks **1–12 and 14**, and `top50.txt` retains its existing 100 entries unchanged. Earlier records below describe their original work and do not represent new test runs.

## Eleventh source: outline panel

The rank-11 translation adds `outlinepanel`, covering all **143 production function entries**, the **18-action registration macro**, and all **31 production comments**. The trailing inline Rust test module is excluded according to `top50.txt`. All twelve source inventories and their applicable comment checks pass. The outline module passes its whole-module ownership check and native shared-library build with no diagnostics. The combined eleven-module executable builds and runs successfully with `-ownership`, with no compiler errors or warnings. **All 52 focused outline-panel tests pass across five directly compiled suites.**

The [eleventh-source validation record](outline_panel_validation.md) records the exact source identities, compiler, build outcomes, test coverage, ownership corrections and native adapter contracts. The concurrently published rank-12 editor core was incorporated and retained. The repository now covers ranks **1–12 in eleven V modules**; earlier records below retain their historical scope.

## Twelfth source: editor core

The rank-12 translation adds `editorcore`, covering **491 production function bodies**, **26 trait declarations**, **208 constructor fields**, and all **349 source comments**. Six test-only helpers and inline tooltip test instrumentation are excluded. The new whole-module shared library and the combined ten-module executable compile with `-ownership`, and the combined example runs successfully. **No tests were written, ported, or run for rank 12.**

The [twelfth-source validation record](editor_validation.md) records the exact source and compiler identities, build commands, source-review corrections, and adapter limits. The independently published rank-9 Git store work was preserved. The repository now covers ranks 1–10 and 12; the earlier records below retain their original scope.

## Ninth source: Git store

The rank-9 translation adds `gitstore`, covering all **386 production function entries**, **58 RPC registrations**, and **304 source comments**. Production code after the inline Rust test module is included; six test/test-support helpers and the inline tests are excluded. All ten source coverage checks pass. The GitStore shared library and combined nine-module executable compile with `-ownership`, and the combined example runs successfully. **All 82 focused GitStore tests pass across five directly compiled suites.**

The [ninth-source validation record](git_store_validation.md) contains source boundaries, compiler and allocator-patch identities, test coverage, native adapter limits, and build results. The independently completed tenth translation and its earlier record below were preserved. The repository now covers ranks 1–10; historical records retain their original scope.

## Tenth source: settings pages

The rank-10 translation adds `settingspage`, covering all 15 pages, 124 named functions, 481 settings, 14 dynamic groups, 1,178 anonymous closures, and 24 source comments. The complete source/item/comment audits passed. The settings shared library and the combined executable compiled with `-ownership`, and the combined example ran successfully. **No tests were written, ported, or run for this work.**

The [tenth-source validation record](page_data_validation.md) contains the exact source boundaries, build results, example output, and the minimal pinned-compiler allocator patch needed by the enlarged combined build. The [eighth-source record](agent_panel_validation.md) covers the earlier AgentPanel work. Historical results below retain their original scope and do not represent new test runs.

## Seventh source: editor element

Validated on **2026-11-29** with **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`. The seventh entry in `top50.txt` is `crates/editor/src/element.rs`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The complete source has **586,974 bytes and 14,365 lines**; the translated production prefix has **473,022 bytes and 11,440 lines**. Its inventory contains **168 production function entries and 262 comment entries**. The trailing inline Rust test module remains outside the ranking's translation scope.

Before publishing, the working tree was fast-forwarded to the independently completed sixth-port commit [`7510d32435040b72b3df71ccb09387a5896e6282`](https://github.com/vlang/zed.v/commit/7510d32435040b72b3df71ccb09387a5896e6282). That ThreadView implementation and its existing changes were retained. The repository now covers seven ranked source files in six V modules; ThreadView shares `conversation` with the second port. The sections below this seventh-port record preserve earlier validation results in their original scope.

### Ownership compilation and combined execution

Ownership checks and shared-library builds passed for all six modules: `acpthread`, `conversation`, `workspace`, `lspstore`, `gitpanel`, and `editorelement`. The five existing modules were checked and built after incorporating the sixth-port commit. After the final editor corrections, these commands completed with exit status 0:

```sh
v -ownership -enable-globals -nocache -check -shared editorelement
v -ownership -enable-globals -nocache -shared -o build/libeditorelement.so editorelement
v -ownership -enable-globals -nocache -o build/zed_acp_thread .
./build/zed_acp_thread
```

The editor check and shared-library build produced no diagnostics. The combined executable build emitted existing `conversation`/`workspace` notices about immutable references and unused parameters/helpers, with no errors. The new module contains no `unsafe` blocks, and its constructor rejects compilation without ownership checking. `scripts/build.sh` includes all six module checks and shared-library builds, followed by the combined executable.

One ownership diagnostic attributed the optional `bars` parameter's move in minimap layout to an unrelated, already-unwrapped local in scrollbar painting. Giving that paint snapshot the distinct name `painted_scrollbars` resolved the diagnostic without changing its clones, consumption or control flow. No ownership checks were disabled; the compiler's internal cause was not established.

The final combined example retained the ACP transcript and earlier views and produced these integration lines:

```text
Conversation view: Loading…; layout: v_flex; queued selection: true
Pending host operations: 7
Thread view: local-example; entries: 2; layout: v_flex
Pending thread host operations: 13
Workspace title: zed.v — Zed; layout: column; panes: 1
Pending workspace host operations: 10
LSP store: local; buffers: 1; formatting pending: true
Pending LSP host requests: 2
Git panel: 1 changed file(s); layout: column; suggested commit: Update main.v
Pending Git panel host operations: 14
Editor element: ready=true; visible rows: 0..1; paint commands: 8
Pending editor host operations: 311
```

The editor example supplies explicit fixture font metrics and tab/space shapes for an empty editor. It executes the translated prepaint/paint lifecycle and emits a complete candidate frame. The effect count includes action/listener registrations and calls to external modules; the example does not run a native GUI or execute those host operations.

### Editor regression results

The final `scripts/test_editorelement.sh` run passed **all 62 tests across five files**. Every test executable was compiled directly with `-ownership -enable-globals -nocache`, then executed successfully. Direct compilation avoids the pinned compiler's bundled test driver's own ownership errors and retains ownership checking for the translated module and each regression executable.

| Suite | Tests | Behaviors covered |
| --- | ---: | --- |
| `core_test.v` | 12 | Wrapping and auto-height updates, action gates and continuations, modifier callbacks, parent clipping, complete/pending frames, listener replacement, bounded reflow guards and retained placeholders |
| `debug_test.v` | 3 | Excerpt/range ordering, buffer filtering, anchor intersection, native projection results, missing versus known-None conversions and retained inputs |
| `geometry_test.v` | 11 | Scrollbar/minimap geometry and events, position mapping, markers, cursor/highlight paths and subpixel precision |
| `layout_test.v` | 19 | Selection and cursor layout, gutters, blocks and measurement retries, inline controls, blame, popovers, boundaries and owned snapshots |
| `text_test.v` | 17 | UTF-8 byte positions, text/replacement layout, whitespace markers, diagnostic ranges and underlines, native measurement contracts, retained samples and partial native paint failure |

The text failure regression supplies the callbacks actually invoked before a native glyph-paint error. It verifies replay/callback order, error logging, absence of uninvoked underline spans and continued point-diagnostic painting. Native drawing is recorded once and replayed in segments; it is not independently rasterized again. Missing callback results keep the candidate frame pending.

Frame regressions verify that missing native measurements do not replace the last complete prepaint geometry, that failed candidate draws are discarded, and that switching to minimap mode clears the previous action and key listeners. Ownership-sensitive tests repeat reads and rendering so valid but unintended moves cannot silently consume retained state.

These are focused V translation regressions. No upstream Rust test suite was ported or run. The existing Git panel regression suite was not rerun during this seventh-port work; its earlier results remain recorded below.

### Coverage, source review and adapter scope

`python3 scripts/check_translation.py` passed all seven source inventories and the LSP, Git panel, ThreadView and editor comment-ledger checks. The editor results were:

```text
editorelement: 168 production function mappings present; 0 test helpers excluded.
editorelement: all 262 production-prefix comments preserved.
```

The checker requires every inventory entry exactly once and verifies each mapped V declaration. Every original editor comment is preserved in `editorelement/source_comments.v` under a source-line/sequence marker; adapted comments also explain the implementation. The staged diff passed `git diff --check`.

Source review covered the 305 action registrations and their conditional gates, prepaint ordering, five-level reflow guard, parent clipping, native font and display-map boundaries, selection ownership, sticky headers, block sizing, scroll and pixel conversion order, line-number success/error continuations, point diagnostics, native underline callbacks, marker jobs and per-frame listener lifetimes. Coverage checks establish declaration/comment completeness; the regressions exercise the supplied snapshots and completions rather than proving full Zed runtime equivalence.

The [editor adapter guide](editor_element_adapters.md) documents the remaining external GPUI, font system, editor/display-map, theme, task, and sibling-module contracts. Typed requests retain missing results as pending. The host must execute or supply these operations and publish only a completed frame, including its deferred drawing priorities and retained listeners. See [provenance](editor_element_upstream.json), [the complete translation map](editor_element_translation_map.json), and [the comment record](editor_element_comment_preservation.json).

## Sixth source: ThreadView

The sixth translation extends the existing `conversation` module with `crates/agent_ui/src/conversation_view/thread_view.rs` from the depth-one Zed checkout at `1ee5d079e0c70319134f3579db345be210b808bb`. The file contains **666,096 bytes and 16,230 lines**; its prefix through line 14,888 contains **613,498 bytes**. The inventory records **315 production function entries**, **seven excluded test-only entries**, and **376 source-prefix comments**. The embedded test module at lines 578–680, the trailing test module at lines 14,889–16,230, and a separate test-only helper are excluded from the translated logic.

The build continues to produce five libraries because `ThreadView` and `ConversationView` share a module. `scripts/build.sh` checks the whole `conversation` module with `-ownership -enable-globals -nocache`, builds its shared library with the same ownership flags, and compiles the combined example. `main.v` constructs a `ThreadView` from a populated ACP thread and renders its typed element tree alongside the earlier examples.

```sh
python3 scripts/check_translation.py
V_COMPILER=/absolute/path/to/v ./scripts/build.sh
```

The checker verifies all six function inventories and compares every ThreadView comment to its indexed V ledger. This is a source-coverage and comment-preservation audit. The compiler remains **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`; ownership checks remain enabled throughout.

No tests were written, ported, or run for the sixth source. The existing Git panel test files and runner are unchanged. The records below describe earlier fourth/fifth-port validation and are retained as historical results, not sixth-port test runs.

Manual sixth-source review covered queue FIFO identity and cancellation absorption, protected-draft restoration, idle/config-option precedence, captured permission and tool-call identifiers, compaction expansion, source-local callback dispatch, model speed and thinking controls, sandbox refresh identity, exact issue-dismissal matching, and error retry sequencing. Retention consent retries only after settings persistence and the in-memory update finish; model fallback retries only after model selection succeeds. Source comments and mapped declarations are cross-referenced in [the ThreadView translation map](thread_view_translation_map.json) and [comment manifest](thread_view_comment_preservation.json).

### Final sixth-source build results

The following final commands both completed with **exit status 0** on 2026-11-29:

```sh
v -ownership -enable-globals -nocache -message-limit 1000 -shared -o build/libconversation.so conversation
v -ownership -enable-globals -nocache -message-limit 1000 -o build/zed_acp_thread .
```

The final builds emitted immutable-entity/interior-mutation and unused-parameter/helper notices, with no errors or warnings. No ownership flags were disabled and no unsafe blocks were introduced. The shared library includes the sixth source's entry points; the executable imports all five modules.

The combined build exercised additional render call paths and exposed retained session/focus strings that needed explicit clones. Its generated C also exposed two pinned-compiler representation problems: a nested optional tuple in the existing ACP session-link helper, and a sum-type smartcast clone in thread error handling. A named payload preserves the two optional session-link fields, and a concrete borrowed helper clones the actual ThreadError payload. The final builds above include both fixes.

`python3 scripts/check_translation.py` completed with exit status 0. It reports **315 production mappings, seven excluded test helpers and all 376 source-prefix comments** for ThreadView; all five prior inventories also pass. The pinned source hash/size/line count were verified, and regenerating `top50.txt` with `--limit 100` produced an identical file. Existing test files were unchanged and no tests were run.

The combined example completed with **exit status 0** and produced:

```text
## User

Show the translated thread model.

## Assistant

The transcript, streaming text, metadata, plans, permissions and tool-call state are V code.


External GUI, protocol transport, project persistence and terminal backends require adapters.
Conversation view: Loading…; layout: v_flex; queued selection: true
Pending host operations: 7
Thread view: local-example; entries: 2; layout: v_flex
Pending thread host operations: 13
Workspace title: zed.v — Zed; layout: column; panes: 1
Pending workspace host operations: 10
LSP store: local; buffers: 1; formatting pending: true
Pending LSP host requests: 2
Git panel: 1 changed file(s); layout: column; suggested commit: Update main.v
Pending Git panel host operations: 14
```

The ThreadView example constructs the translated view over a two-entry ACP transcript and builds its layout tree. Its host-operation records remain pending for external services; running the example performs no GUI, agent-network or project-write operations.

## Prior fourth/fifth-port validation

This document preserves the completed validation records for the fourth LSP port and the concurrent fifth Git panel port, using **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, on 2026-11-29. The final LSP shared library and merged five-module executable both built successfully, and the combined example completed with exit status 0.

No tests were written, ported, or run for the fourth LSP port or this integration. The Git panel regression section preserves prior results from the separate fifth-port implementation at [commit `3208a2488f11d4a0e7714613d8e586555ae77f4c`](https://github.com/vlang/zed.v/commit/3208a2488f11d4a0e7714613d8e586555ae77f4c); those tests were not rerun for the fourth port or the merge.

## Ownership compilation

The separate port records report successful module checks and shared-library builds (exit status 0) for the following commands:

```sh
v -ownership -enable-globals -check -shared acpthread
v -ownership -enable-globals -shared -o build/libacpthread.so acpthread
v -ownership -enable-globals -check -shared conversation
v -ownership -enable-globals -nocache -shared -o build/libconversation.so conversation
v -ownership -enable-globals -nocache -check -shared workspace
v -ownership -enable-globals -nocache -shared -o build/libworkspace.so workspace
v -ownership -enable-globals -nocache -check -shared lspstore
v -ownership -enable-globals -nocache -shared -o build/liblspstore.so lspstore
v -ownership -enable-globals -nocache -check -shared gitpanel
v -ownership -enable-globals -nocache -shared -o build/libgitpanel.so gitpanel
```

The merged `scripts/build.sh` includes all five modules. The shared-library builds cover entry points not called by the example executable. All five translated modules contain no `unsafe` blocks. The prior successful builds emitted unused callback-parameter/helper notices but no build errors.

Each separate four-module example was also built with `v -ownership -enable-globals -nocache -o build/zed_acp_thread .`. The fourth-port example included `lspstore`; the concurrent fifth-port example included `gitpanel`. After merging both ports and completing the capability/SSH JSON fixes, these final builds both completed with exit status 0:

```sh
v -ownership -enable-globals -nocache -message-limit 1000 -shared -o build/liblspstore.so lspstore
v -ownership -enable-globals -nocache -message-limit 1000 -o build/zed_acp_thread .
```

The final LSP build produced no diagnostics. The final combined build emitted only the existing unused parameter/helper notices in `workspace/open.v` and `workspace/items_lifecycle.v`.

The first conversation shared-library attempt exposed a generated-C optional-type mismatch in the pinned compiler's imported-module cache. Rebuilding the conversation library and executable with the supported `-nocache` flag succeeded. Ownership checking remains enabled; no source logic or ownership checks were removed to resolve that compiler issue.

The combined build initially reported an ownership error against a nonexistent `responses` field on a local `SerializableItemDescriptor` in `workspace/registry.v`. Giving that local the distinct name `serialized_descriptor` resolved the diagnostic without changing its type, clone, or control flow. This is consistent with local-name metadata being confused in the pinned compiler; the compiler's internal cause has not been established.

## Combined example execution

The final five-module `./build/zed_acp_thread` completed successfully (exit status 0) and produced:

```text
## User

Show the translated thread model.

## Assistant

The transcript, streaming text, metadata, plans, permissions and tool-call state are V code.


External GUI, protocol transport, project persistence and terminal backends require adapters.
Conversation view: Loading…; layout: v_flex; queued selection: true
Pending host operations: 7
Workspace title: zed.v — Zed; layout: column; panes: 1
Pending workspace host operations: 10
LSP store: local; buffers: 1; formatting pending: true
Pending LSP host requests: 2
Git panel: 1 changed file(s); layout: column; suggested commit: Update main.v
Pending Git panel host operations: 14
```

The conversation example retains an editor selection while a connection is pending and produces the loading-state element tree. The workspace example creates one center pane, formats its project/app title, and produces its layout tree. The LSP example constructs a local store, supplies one buffer snapshot, and starts a formatting operation that remains pending on its external environment request. The Git panel example projects a modified file into the change list, computes a suggested commit message, and produces its declarative UI tree. Pending host operations are records that require adapter completions; these examples do not execute network or GUI actions.

## Source coverage

`python3 scripts/check_translation.py` completed successfully and reported:

```text
acpthread: 431 production function mappings present; 4 test helpers excluded.
conversation: 140 production function mappings present; 3 test helpers excluded.
workspace: 393 production function mappings and 30 interface declarations present; 5 test helpers excluded.
lspstore: 383 production function mappings present; 8 test helpers excluded.
lspstore: all 421 production-prefix comments preserved.
gitpanel: 329 production function mappings present; 4 test helpers excluded.
gitpanel: all 280 production-prefix comments preserved.
```

The checker requires every source-inventory function to appear exactly once in its translation map, then verifies the corresponding V symbols. This verifies declaration coverage, not behavioral equivalence.

- [ACP translation map](translation_map.json): 431 production functions; [comment record](comment_preservation.json): 301 source comment lines accounted for.
- [Conversation translation map](conversation_translation_map.json): 140 production functions; [comment record](conversation_comment_preservation.json): all 65 production comment lines retained. Two additional comment lines document an excluded visual-test helper.
- [Workspace translation map](workspace_translation_map.json): 393 production function bodies and 30 interface declarations; [comment record](workspace_comment_preservation.json): all 544 production-prefix comment entries retained. Five test-only helpers are excluded.
- [LSP store translation map](lsp_store_translation_map.json): 383 production function bodies; [comment record](lsp_store_comment_preservation.json): all 421 production-prefix comment entries retained. Eight test/test-support helpers are excluded.
- [Git panel translation map](gitpanel_translation_map.json): 329 production function entries; [comment record](gitpanel_comment_preservation.json): all 280 production-prefix comments retained. Four test-only helpers are excluded. The two conditional `potential_co_authors` definitions share one feature-aware V implementation.
- [Source ranking](<../top 200.txt>): the existing list remains extended to 100 eligible Rust files, sorted by byte size, with a reproducible `--limit 100` generator. The fourth-ranked source is `crates/project/src/lsp_store.rs`; the fifth is `crates/git_ui/src/git_panel.rs`. The 100-entry expansion is preserved from the concurrent repository changes.

All five translations use the depth-one upstream checkout at `1ee5d079e0c70319134f3579db345be210b808bb`. Dedicated test files and fixtures were excluded from ranking. Inline test modules count toward physical file size but are excluded from translation. All twenty-four test/test-support helpers across the five production prefixes are omitted. No upstream test suite was ported or run. The fourth LSP port and the current integration added and ran no tests; the separate fifth-port regression records are identified below.

The conversation code also received a manual source review of event ownership, deferred startup, authentication preflight, cancellation, subagent handling, restored scroll position, notification suppression, and completion delivery. Issues found during that review were corrected before the successful final builds.

The workspace source map and comment ledgers were checked against the pinned source. The inventory distinguishes bodyless traits from implementations and ignores semicolons inside array return types. Regenerating the original 50-entry ranking produced an exact match during the workspace translation. The updated inventory parser also reproduced the first two ports' existing function/comment records without changes.

Manual source review corrected protocol panel identifiers, follower-update ordering, resumed file-open state, source-local registry/open calls, pane item transfer bookkeeping, dock resizing and fixed/flexible clamping, and shutdown write sequencing. New-file opening retains separate create/save completion stages and does not open the file before those writes finish. Unknown metadata remains pending until the host supplies every result needed for fallback workspace selection. Inherited restriction decisions retain their captured roots; deferred window callbacks resolve the active workspace when they execute. These were source reviews and compilation checks, not test runs.

## LSP store review

The fourth source contains 18,864 physical lines, of which the 17,600-line prefix precedes its test module. The inventory parser now recognizes standalone `#[cfg(feature = "test-support")]` helpers as well as `test` and combined test configurations. Regenerating the first three inventories reproduced their existing function and comment records without changes.

Before the merge, the LSP translation was compiled as a whole shared library and as an import in its four-module executable. The imported build exposed an additional ownership transfer in buffer-file snapshot insertion; it was corrected with an explicit borrowed snapshot and clone. Neither ownership checking nor source behavior was disabled to satisfy the compiler. Shared formatting row selections are borrowed through a containing record so whitespace and final-newline stages observe the same optional range set.

Manual review covered asynchronous request/result distinctions, server handles retained across awaits, startup and shutdown staging, diagnostic cancellation defaults, causal version waits, buffer coordinate rebasing, dynamic capabilities, selector precedence, completion labels, RPC completion delivery, and filesystem watcher matching. Snapshot- and registration-specific cache invalidation retains semantic-token history for delta requests. Absent SSH initialization options complete with serialized JSON null rather than leaving an unresolvable pending result.

Capability sharing serializes the original document-filter arrays, including string and relative LSP glob patterns, and never transmits compiled matchers. Guest insertion calls the translated selector deserializer and recompiles filters, dropping invalid patterns while preserving the server's other capabilities and logging the failures. Legacy normalized adapter envelopes also rebuild their matchers from original filters. Capability objects retain canonical LSP field names, nested provider options, unknown extensions and original numeric tokens across serialization; the synchronized envelope uses the same representation.

Formatting review corrected duplicate buffer inputs, fatal transaction-start cleanup, selection rebasing before whitespace handling and across environment waits, persisted terminal errors, empty-result branches, zero-as-disabled timeouts, full-buffer range fallback, and snapshot timing for text diffs. Per-buffer locks are released on completion or cancellation. File and watcher review corrected captured worktree roots, completed scans, ASCII case matching, and the different wildcard semantics of document selectors and filesystem globs.

The source/comment inventories are declaration and preservation checks. The example is a small integration program. No tests were written, ported, or run for this fourth-port work, and its checks do not prove full runtime equivalence.

## Prior Git panel regression tests

The separate fifth-port implementation recorded the regression results below before this merge. The existing runner remains available as:

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_gitpanel.sh
```

The script compiles each `gitpanel/*_test.v` file directly with `-ownership -enable-globals -nocache`, then executes the resulting binary. The prior fifth-port record reports that all **41 tests across four files** passed. These results are preserved here; no tests were rerun during the fourth-port work or this integration:

| Suite | Tests | Behaviors covered |
| --- | ---: | --- |
| `model_test.v` | 15 | Tree compaction and borrowed mutation, section-aware marks, shrinking shift selections, pending-stage projection, draft/template joins and restoration, delayed serialization, repeated ownership-sensitive reads |
| `ui_test.v` | 16 | Unicode title limits, button precedence, menu grouping, editor collapse, history focus and captured callbacks, read-only actions, generation cancellation, panel focus completion, repeated rendering |
| `operations_test.v` | 8 | Index-preserving discard, stage-before-commit sequencing, failure retention, whitespace messages, checkout joins, post-checkout dirty-state changes, UTF-8 patch compression, remote locking, load failure and released workspace handling |
| `generation_test.v` | 2 | Diff/history/authentication joins, ordered prompt inputs, canceled stream rejection, remote-picker cancellation and transport-error cleanup |

The pinned compiler's bundled `v test` driver fails its own ownership checks before running the module's tests. The direct runner avoids compiling that driver and retains ownership checking on every translated module and regression executable. No ownership check is disabled.

Runtime regressions also caught valid but unintended moves that compilation alone cannot reject: matching an owned optional field through a mutable receiver can consume its value. Immutable snapshot helpers now borrow the containing state and clone values retained by callbacks. Repeat-operation tests verify that repository, editor draft, template, room, context-menu and history state survive those reads.

Source review covered staging and discard intent, partially staged row identity, HEAD/index checkout join order, rewrap and commit continuations, remote-operation locking, draft/template races, stale completion rejection, source-local callback routing, and ownership of captured row/repository/commit identities. External dependencies remain the explicit contracts documented in [the adapter guide](gitpanel_adapters.md); these regression tests exercise supplied snapshots and completions rather than real Git, GPUI, filesystem or language-model services.

In that prior fifth-port validation, the four-file runner passed the initial 40 regressions. A final source review identified the post-checkout dirty-state timing case; the updated eight-test operations executable was then recompiled with the same ownership flags and passed. The Git panel shared library and combined example were rebuilt after that correction.

## Integration limits

Asynchronous host calls, GUI operations, Markdown rendering, protocol transport, project persistence, message-queue/editor internals, language-adapter services, filesystem watches, formatting processes, Prettier, terminal processes, Git repository commands, and language-model services require external adapters. The support files, [LSP integration guide](lsp_store_adapters.md), and [Git panel adapter guide](gitpanel_adapters.md) declare these boundaries explicitly. The successful builds, example executions, and separately recorded prior Git panel regressions do not establish full equivalence to Zed's runtime.

## Eighth source: AgentPanel

The eighth-ranked source, `crates/agent_ui/src/agent_panel.rs`, is translated in `agentpanel`. Its 238 production function mappings and all 233 source-prefix comment entries pass the inventory checks; 14 test-only helpers and the trailing test module are excluded. The complete shared library and eight-source combined example compile with `-ownership -enable-globals -nocache`. The combined example runs successfully and produces the agent-panel element tree and pending host operations.

The new build-script commands also use `-no-parallel` to avoid a crash observed in the pinned compiler's parallel ownership-helper preparation. Ownership checking is retained. See [the eighth-source validation record](agent_panel_validation.md) for commands, review details, compiler notes, and limits, and [the integration guide](agent_panel_adapters.md) for host contracts.

No tests were added or run for this port. The concurrent seventh source and its existing records were preserved, as was the 100-entry ranking in `top50.txt`.
