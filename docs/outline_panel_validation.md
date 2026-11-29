# Eleventh source validation

Validated on **2026-11-29**. The eleventh entry in `top50.txt` is
`crates/outline_panel/src/outline_panel.rs`, pinned at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Source and coverage

The complete source contains **517,342 bytes and 13,497 lines**. Its Git blob is
`9f352310de7d1de4bc37a51b8b40f9e7cd515fae`, and its SHA-256 is
`8c3b2c4734671ae3fb52d7fa927896d340a272b3ad18fd824b0aaef50c303bd0`.
Both identities were independently computed from the fetched pinned source.

The production prefix is lines **1–5,985**, occupying **244,134 bytes**. The
inline Rust test module at lines **5,986–13,497** is outside the translation
scope defined by `top50.txt`. There are no separately excluded production-prefix
test helpers. The original Rust tests were neither translated nor run.

The new `outlinepanel` module contains **27 production V files** and **five
regression files**. Its source inventory and combined map cover all **143
production function entries**, the **18-action registration macro**, and all
**31 production comments**. Original comments are preserved exactly in the
indexed V ledger, with implementation comments explaining adapted control flow
and ownership. All four partition maps agree with the combined map, and every
referenced V function is declared. Regenerating the source inventory produced
the recorded inventory exactly.

These checks establish source declaration/comment coverage; they are not a proof
of behavioral equivalence. See the [source provenance](outline_panel_upstream.json),
[inventory](outline_panel_source_inventory.json), [function map](outline_panel_translation_map.json),
and [comment manifest](outline_panel_comment_preservation.json).

## Ownership compiler and module build

The compiler is **V 0.5.2**, revision
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, using the repository's existing
map metadata allocator patch. The compiler binary SHA-256 is
`fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd`.
No compiler changes were made for this translation. See [toolchain metadata](toolchain.json)
and the README's bootstrap instructions. The existing allocator patch changes
compiler runtime allocation and does not disable ownership analysis.

The whole-module ownership check and native shared-library build both completed
with **exit status 0 and no diagnostics**:

```sh
v_ownership_gitstore -ownership -enable-globals -nocache \
  -check -shared outlinepanel

v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/liboutlinepanel.so outlinepanel
```

The module has no `unsafe` blocks. `OutlinePanel.new` rejects compilation without
`-ownership`. Owned model and continuation records implement `IClone`; readonly
accessors borrow retained maps and explicitly clone independent values. Repeated
read regressions verify that a successful first lookup does not consume saved
loads, outline state, generated entries, search caches, or native icon results.

## Focused regression results

**All 52 tests passed across five suites.** The final committed runner compiled
each suite directly with `-ownership -enable-globals -nocache -no-parallel` and
executed it successfully. It returned exit status 0, printed all five suite names
and its success line, and produced no compiler diagnostics or failing assertions.

| Suite | Tests | Behaviors exercised |
| --- | ---: | --- |
| `actions_test.v` | 11 | Action registration, repeatable loads, exact persisted JSON, cancellation, selection order, activation sequencing, current header state, stale navigation, excerpt follow-ups, folded-directory keys, invalidated outlines, path actions, menu release and panel lifetime |
| `contents_test.v` | 15 | Repeated filesystem sections, deleted/foreign files, auto folding, debouncing, outline batching/default depth, captured fuzzy generations, original width indices, selection recovery, search priority, excerpt overlap, collapsed descendants and canceled work |
| `events_test.v` | 3 | Expansion-depth changes, theme/document-symbol sequencing, fetch cancellation and fold-selection precedence |
| `models_test.v` | 12 | Equality/hash identity, invalidated outlines, nested/overlapping collection, segment-tree comparison against an independent interval scan, Unicode search context, exact native anchor bias, shared once-initialized caches, snapshot generations and UTF-8 fuzzy ranges |
| `render_test.v` | 11 | Native icon completion/absence/invalidation, captured row callbacks, labels and deletion styling, lazy-list snapshots, search metadata, indent geometry, UTF-8 width estimates, source action gates, deferred settings mutation and activation boundaries |

The independent overlap regression compares the translated segment-tree path
with an interval scan across 48 generated cases. Native fixtures provide actual
snapshot identities, comparison ranks, byte projections, syntax chunks and
request completions; they do not infer native anchor identities from offsets.

The final action regressions include corrections found during source review:
inactive persistence explicitly emits `{"active":null}`; scrolling reads current
fold/header state after activation while retaining the pre-activation singleton
flag; superseded activations cannot restore obsolete selections; completed root
operations release their captures; and replacing, dismissing, canceling or
releasing a panel drops the corresponding native menu/subscription.

To reproduce:

```sh
V_COMPILER=/absolute/path/to/v_ownership_gitstore ./scripts/test_outlinepanel.sh
```

Direct compilation avoids the pinned compiler's bundled test driver's own
ownership errors. Ownership checks remain enabled for every regression
executable and its imported translated code. Existing modules' regression
suites were not rerun for this port; their historical results retain their
original scope.

## Integration and combined execution

The checkout was fast-forwarded to the concurrently published rank-12 commit
[`e3ec9f24574178f428f8726e7be876b2be5097b6`](https://github.com/vlang/zed.v/commit/e3ec9f24574178f428f8726e7be876b2be5097b6)
before publication. The complete `editorcore` implementation, its source maps,
example, build commands and validation history were preserved. Shared README,
build-script, example and coverage-checker changes were merged. `top50.txt` and
the compiler patch are unchanged. The repository now covers **ranks 1–12 in
eleven modules**, because ThreadView shares the `conversation` module.

`python3 scripts/check_translation.py` passed all **twelve** source inventories
and their applicable comment checks after integration. The new outline module
remained unchanged by the merge; only the comment ledger's extra EOF blank line
was removed. The staged `git diff --check` and shell syntax checks passed.

The final combined eleven-module executable built and ran with **exit status 0**:

```sh
v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -o build/zed_acp_thread .
./build/zed_acp_thread
```

The combined build had **zero errors and zero warnings**. It emitted 13 existing
notices in conversation, AgentPanel, workspace and editor-core code. The final
example included:

```text
Editor core: 3 lines; selections: 1; rendered editor: 1
Git store: repositories: 1; RPC handlers: 58; active repository: 1
Pending Git store host requests: 0
Outline panel: ready=true; entries: 0; actions: 26
Pending outline host requests: 0; effects: 11
```

The outline example constructs a panel and emits the source's empty-state UI,
workspace registrations and native object-creation effects. Its 26 installed
root actions include native editor/workspace actions as well as actions from the
source's 18-action macro. The example does not create a native GPUI window.
Earlier settings, transcript, conversation, ThreadView, workspace, LSP, Git-panel,
AgentPanel and editor-element examples also completed successfully.

## External contracts

Native GPUI/editor state, language outline providers, fuzzy matching, icons,
theme/layout helpers, persistence, settings, clipboard, filesystem reveal and
terminal/workspace operations remain typed adapter contracts. Source-local
decisions, algorithms, mutations and async continuations execute in V. Pending
native requests require explicit completions, and failures/cancellation do not
manufacture successful values.

Strong editor captures are explicit `HostRequest.retained_editor_ids` leases.
Source-synchronous native calls carry an event-barrier flag so the host completes
their continuation before dispatching another panel event. Captured native
anchor projections and syntax chunks must belong to the same snapshot; search
enrichment rejects a changed identity or text. Rendering distinguishes unknown
icons from completed native lookups returning no icon.

The [main adapter guide](outline_panel_adapters.md),
[model/event guide](outline_panel_models_adapters.md),
[contents guide](outline_panel_contents_adapters.md), and
[UI guide](outline_panel_ui_adapters.md) specify these contracts and reply types.
The verification establishes compilation and the documented fixture behavior;
it does not claim that a native Zed GUI or its external services are running.
