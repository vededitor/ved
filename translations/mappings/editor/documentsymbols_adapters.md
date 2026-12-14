# Document symbols translation

This module translates rank 248, `crates/editor/src/document_symbols.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob `97c4019fcfe7c0864c8ed7c0580e3ca059cadc07`. Production lines 1–366 contain six functions and 17 comment tokens. The pinned editor Cargo manifest declares GPL-3.0-or-later. The exact comment ledger accompanies V comments at each translated algorithm.

## Preserved behavior

The translation selects cached LSP results or a background tree-sitter outline according to the buffer setting, awaits an existing refresh before reading cached symbols, and returns empty results when the buffer or weak editor is unavailable. Cursor lookup maps all required anchor ranges, maps optional body/annotation ranges independently, includes both range endpoints, and retains the source's precise previous-depth rule: even a removed symbol updates the comparison depth for the following symbol.

Refresh filters visible buffers for LSP relevance, an optional requested buffer, the document-symbol setting, and unique buffer IDs. It first removes stale or disabled cached results and refreshes breadcrumbs once if that cache changed. Each requested buffer then waits for the 50 ms debounce timer, obtains a request through a weak project update, awaits the request, and applies the resulting symbols under weak editor access. Combined buffer highlights take precedence over language-based text highlighting; absent language leaves the original highlights unchanged.

The highlighting algorithm preserves exact byte equality with the source range, contiguous visible-range length validation, hidden/excerpted tree-sitter chunk fallback, whole-line verbatim search, and word-boundary fallback. Chunk offsets include unstyled text. Word matching takes the first occurrence of each segment and translates its relative highlight offsets back into UTF-8 byte offsets in the outline label. An empty result remains `none`.

## Native boundaries

`EditorHost` supplies missing editor/GPUI settings, visibility, relevance, background execution, task registration, and breadcrumb refresh. Its task registration must consume the batch and preserve `spawn_lsp_data_tasks` replacement/cancellation semantics. A native integration must drop displaced tasks. `TaskRuntime` provides native timer and LSP futures, display/language snapshots, and the sibling language text highlighter. No default success or no-op implementations are supplied.

`BufferSnapshot`, `MultiBufferSnapshot`, and `DisplaySnapshot` are owning native interfaces. They preserve stable anchor identity, buffer/excerpt routing, visibility, line and byte mapping, syntax chunks, and combined semantic/tree-sitter highlights. Each implementation declares `Drop`, releases its captured native resources, and keeps backing storage alive for synchronous borrowed calls. `HighlightStyle` and `Language` are scalar descriptors for the corresponding native values; the host retains any registry they require. Syntax-theme data owns its style map.

`WordSegmenter.word_boundaries` supplies the exact `unicode_segmentation::split_word_bound_indices` result, including whitespace and punctuation. It returns byte ranges in the supplied string. There is no ASCII approximation. Tests inject predetermined Unicode boundaries to check the translated matching and offset algorithm independently of this missing library.

## Async ownership and cancellation

`OutlineTask` and `RefreshTask` are resumable, owning futures. A pending poll returns `none`; the executor requeues the task when the native operation becomes ready. `RefreshTask.is_done()` distinguishes completion without an editor update from a pending operation. There is no blocking wait or spinning substitute for either Rust await.

A refresh capture retains the buffer strongly and the editor/project weakly. Project upgrade is confined to request creation. The final `RefreshUpdate` is a one-shot owner passed to `apply_refresh` while the native host grants live editor access; identity is checked before applying it. If that access fails or the editor closes, dropping the update releases its symbols and captures. No reference to a mutable editor or project crosses a suspension point. Shared completions allow outline requests to await the existing refresh and become ready after either completion or cancellation.

Native request, timer, and background interfaces carry their captured fields as owners with `Drop`. Explicit cleanup drains the owning interface carriers. `@[markused]` preserves destructors called indirectly by generic Arc code in an importing executable. Tests check exact release counts and Weak expiry rather than only checking returned data.

The current unmodified compiler retained destruction of a partially moved `RefreshUpdate` field. A one-slot owning carrier and a mutable taking helper now transfer the same symbol allocation into the editor and leave an empty container for cleanup. No copy of the fetched symbol vector is added. AddressSanitizer verifies this handoff. A test-only self-replacing struct spread was also replaced with explicit independent field clones; successful Weak upgrades in tests are bound and destroyed explicitly because comparing a temporary upgrade with `none` did not release its strong owner on this compiler.

A separate toolchain smoke probe returning a reference to a local string compiled on this revision despite its explicit lifetime. That outcome is not counted as a passing negative check. This module's async APIs do not retain borrowed references, and its actual ownership fixtures require the compiler to reject reusing consumed editor and task owners.

## Validation

Use the managed unmodified compiler and the warmed helper cache:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch4.py --module documentsymbols
```

Validation uses V 0.5.2 `929a437`, full source revision `929a437f0278ec29a60348bfc04f629b09c28b30`, with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. Production adds `-no-skip-unused -shared`. The focused checks cover the exact source map/comment ledger, all declarations, 16 behavior groups, two rejected move controls, and one importing positive control that observes native capture lifetime and exact destruction. The behavior executable also passes AddressSanitizer and UndefinedBehaviorSanitizer with `ASAN_OPTIONS=detect_leaks=0`; native capture release and Weak expiry assertions remain active.

`documentsymbols.Anchor{}` is a public scalar value suitable for the combined link smoke test.

## Completion guard regression checks

The outline refresh branch explicitly releases its successful Weak-upgrade guard. Exact editor/project strong-count assertions exposed missing inferred cleanup at that branch and verify that the continuation retains no strong editor owner. The focused ownership gate passes with these assertions enabled.
