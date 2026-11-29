# Validation

The final source was compiled on 2026-11-29 using **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`.

## Ownership compilation

Each of the following commands completed successfully (exit status 0):

```sh
v -ownership -enable-globals -check -shared acpthread
v -ownership -enable-globals -shared -o build/libacpthread.so acpthread
v -ownership -enable-globals -check -shared conversation
v -ownership -enable-globals -nocache -shared -o build/libconversation.so conversation
v -ownership -enable-globals -nocache -check -shared workspace
v -ownership -enable-globals -nocache -shared -o build/libworkspace.so workspace
v -ownership -enable-globals -nocache -check -shared gitpanel
v -ownership -enable-globals -nocache -shared -o build/libgitpanel.so gitpanel
v -ownership -enable-globals -nocache -o build/zed_acp_thread .
```

These are the commands in `scripts/build.sh`. The shared-library builds cover the modules, including entry points not called by the example executable. All four translated modules contain no `unsafe` blocks. The compiler emitted unused callback-parameter/helper notices; there were no build errors in the successful builds.

The first conversation shared-library attempt exposed a generated-C optional-type mismatch in the pinned compiler's imported-module cache. Rebuilding the conversation library and executable with the supported `-nocache` flag succeeded. Ownership checking remains enabled; no source logic or ownership checks were removed to resolve that compiler issue.

The combined build initially reported an ownership error against a nonexistent `responses` field on a local `SerializableItemDescriptor` in `workspace/registry.v`. Giving that local the distinct name `serialized_descriptor` resolved the diagnostic without changing its type, clone, or control flow. This is consistent with local-name metadata being confused in the pinned compiler; the compiler's internal cause has not been established.

## Example execution

`./build/zed_acp_thread` completed successfully (exit status 0), producing:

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
Git panel: 1 changed file(s); layout: column; suggested commit: Update main.v
Pending Git panel host operations: 14
```

The conversation example retains an editor selection while a connection is pending and produces the loading-state element tree. The workspace example creates one center pane, formats its project/app title, and produces its layout tree. The Git panel example projects a modified file into the change list, computes a suggested commit message, and produces its declarative UI tree. Pending host operations are records; the example does not execute network or GUI actions.

## Source coverage

`python3 scripts/check_translation.py` completed successfully and reported:

```text
acpthread: 431 production function mappings present; 4 test helpers excluded.
conversation: 140 production function mappings present; 3 test helpers excluded.
workspace: 393 production function mappings and 30 interface declarations present; 5 test helpers excluded.
gitpanel: 329 production function mappings present; 4 test helpers excluded.
gitpanel: all 280 production-prefix comments preserved.
```

The checker requires every source-inventory function to appear exactly once in its translation map, then verifies the corresponding V symbols. This verifies declaration coverage, not behavioral equivalence.

- [ACP translation map](translation_map.json): 431 production functions; [comment record](comment_preservation.json): 301 source comment lines accounted for.
- [Conversation translation map](conversation_translation_map.json): 140 production functions; [comment record](conversation_comment_preservation.json): all 65 production comment lines retained. Two additional comment lines document an excluded visual-test helper.
- [Workspace translation map](workspace_translation_map.json): 393 production function bodies and 30 interface declarations; [comment record](workspace_comment_preservation.json): all 544 production-prefix comment entries retained. Five test-only helpers are excluded.
- [Git panel translation map](gitpanel_translation_map.json): 329 production function entries; [comment record](gitpanel_comment_preservation.json): all 280 production-prefix comments retained. Four test-only helpers are excluded. The two conditional `potential_co_authors` definitions share one feature-aware V implementation.
- [Source ranking](../top50.txt): eligible Rust files sorted by byte size, now extended to 100 entries; a reproducible generator is included with a `--limit` option. The fifth entry remains `crates/git_ui/src/git_panel.rs`.

All four translations use the upstream revision `1ee5d079e0c70319134f3579db345be210b808bb`. Dedicated test files and fixtures were excluded from ranking. Inline test modules count toward physical file size but are excluded from translation. All sixteen test-only helpers across the four production prefixes are omitted. No upstream test suite was ported or run.

The conversation code also received a manual source review of event ownership, deferred startup, authentication preflight, cancellation, subagent handling, restored scroll position, notification suppression, and completion delivery. Issues found during that review were corrected before the successful final builds.

The workspace source map and comment ledgers were checked against the pinned source. The inventory distinguishes bodyless traits from implementations and ignores semicolons inside array return types. Regenerating the original 50-entry ranking produced an exact match during the workspace translation. The updated inventory parser also reproduced the first two ports' existing function/comment records without changes.

Manual source review corrected protocol panel identifiers, follower-update ordering, resumed file-open state, source-local registry/open calls, pane item transfer bookkeeping, dock resizing and fixed/flexible clamping, and shutdown write sequencing. New-file opening retains separate create/save completion stages and does not open the file before those writes finish. Unknown metadata remains pending until the host supplies every result needed for fallback workspace selection. Inherited restriction decisions retain their captured roots; deferred window callbacks resolve the active workspace when they execute. These were source reviews and compilation checks, not test runs.

## Git panel regression tests

Run the new translation regressions with:

```sh
V_COMPILER=/absolute/path/to/v ./scripts/test_gitpanel.sh
```

The script compiles each `gitpanel/*_test.v` file directly with `-ownership -enable-globals -nocache`, then executes the resulting binary. All **41 tests across four files** passed:

| Suite | Tests | Behaviors covered |
| --- | ---: | --- |
| `model_test.v` | 15 | Tree compaction and borrowed mutation, section-aware marks, shrinking shift selections, pending-stage projection, draft/template joins and restoration, delayed serialization, repeated ownership-sensitive reads |
| `ui_test.v` | 16 | Unicode title limits, button precedence, menu grouping, editor collapse, history focus and captured callbacks, read-only actions, generation cancellation, panel focus completion, repeated rendering |
| `operations_test.v` | 8 | Index-preserving discard, stage-before-commit sequencing, failure retention, whitespace messages, checkout joins, post-checkout dirty-state changes, UTF-8 patch compression, remote locking, load failure and released workspace handling |
| `generation_test.v` | 2 | Diff/history/authentication joins, ordered prompt inputs, canceled stream rejection, remote-picker cancellation and transport-error cleanup |

The pinned compiler's bundled `v test` driver fails its own ownership checks before running the module's tests. The direct runner avoids compiling that driver and retains ownership checking on every translated module and regression executable. No ownership check is disabled.

Runtime regressions also caught valid but unintended moves that compilation alone cannot reject: matching an owned optional field through a mutable receiver can consume its value. Immutable snapshot helpers now borrow the containing state and clone values retained by callbacks. Repeat-operation tests verify that repository, editor draft, template, room, context-menu and history state survive those reads.

Source review covered staging and discard intent, partially staged row identity, HEAD/index checkout join order, rewrap and commit continuations, remote-operation locking, draft/template races, stale completion rejection, source-local callback routing, and ownership of captured row/repository/commit identities. External dependencies remain the explicit contracts documented in [the adapter guide](gitpanel_adapters.md); these regression tests exercise supplied snapshots and completions rather than real Git, GPUI, filesystem or language-model services.

The four-file runner passed the initial 40 regressions. A final source review identified the post-checkout dirty-state timing case; the updated eight-test operations executable was then recompiled with the same ownership flags and passed. The Git panel shared library and combined example were rebuilt after that correction.

## Integration limits

Asynchronous host calls, GUI operations, Markdown rendering, protocol transport, project persistence, message-queue/editor internals, terminal processes, Git repository commands and language-model services require external adapters. The support files declare these boundaries explicitly. The successful builds, focused regressions and example execution do not establish full equivalence to Zed's runtime.
