# Outline panel contents and generation adapters

The contents translation covers 29 production functions from the pinned
[`outline_panel.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/outline_panel/src/outline_panel.rs):
lines 3128–5136, `buffers_inside_directory`, and `GenerationState::clear`.
`outline_panel_contents_map.json` records each original function and its V
implementation, including the continuations split out from Rust async bodies.

## Ownership and execution

`ContentsRuntime` owns filesystem updates, cached-entry updates, outline fetches,
and entry-generation continuations. An operation keeps its input state until its
native request completes. Retained map values are read through immutable
projections and cloned explicitly before mutation. Owning records implement
`IClone`, and the production code is checked with V's `-ownership` mode.

`OutlinePanel.advance_contents` progresses these operations. The surrounding
panel runtime calls it when native replies become available. No timer, outline
provider, or fuzzy matcher succeeds merely because the runtime was polled.
`OutlineContext.complete(request_id, reply)` supplies an explicit completion;
`HostReply.failure` and `HostReply.cancelled` carry failure and cancellation.
Native work must also honor `task.cancel` effects. The context drops replies for
cancelled requests so an old task cannot publish into a replacement editor.

| Native request | Input | Successful reply |
| --- | --- | --- |
| `timer` | Milliseconds in `HostRequest.number` | An explicit completed reply; no payload is required. |
| `editor.buffer_outline_items` | Active editor and buffer IDs | JSON `NativeOutlineResult`, containing the native `Outline` items. |
| `fuzzy.match_strings` | JSON `FuzzyMatchInput` | JSON `NativeFuzzyResult`, containing native `StringMatch` results. |

Fuzzy input carries candidate IDs and strings, the original query, both
`smart_case = true` and `penalize_length = true`, and the source's unbounded result
limit. The parameter names and values follow the pinned
[`fuzzy::match_strings`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/fuzzy/src/strings.rs).
The matcher remains an external module. The panel itself builds the candidates,
applies the returned IDs, attaches each match, and retains the original row
order. It also preserves the source's pre-filter maximum-width index.
Each `StringMatch` carries the native `candidate_id`, `score`, byte `positions`,
and matched UTF-8 `string` (the V field is `text` with a JSON name annotation).
Its UTF-8-aware range coalescing helper executes locally in V.

`generate_cached_entries` returns `Pending[GeneratedEntries]`. When a query
requires fuzzy matching, retain its `request_id` and call
`finish_generated_entries` after supplying the native reply. The operation's
captured entries survive later panel mutations, and reading an already completed
generation again returns an owned snapshot of the same result. Normal cached
updates release their generation after publishing it.

## Snapshot requirements

The native host supplies editor, multi-buffer, buffer, worktree, item, project,
and repository snapshots through `OutlineContext`. The following contracts are
material to this translation:

- Anchor identity and ordering come from the native snapshot. `AnchorPosition`
  includes an ordering rank, byte offset, and text point. Equal native positions
  must compare equally even when their anchor identities differ.
- Buffer-to-multi-buffer projections, multi-buffer-to-buffer projections, and
  display points must refer to the captured snapshot. The contents code does not
  infer CRDT positions from IDs or text offsets.
- `BufferFile.is_project` identifies a native `project::File`; other native file
  implementations are displayed as external files. Deleted project files retain
  project paths even when their worktree entry is absent.
- `buffer_search_bar_id` and `buffer_search_query` describe the search bar reached
  through the source's active item and pane. A missing bar does not manufacture a
  query. Buffer search has precedence over project search, as in the source.
- Repository snapshots provide native work directories and path statuses. The
  shared context helper follows repository-root predecessor selection and path
  conversion before aggregating a directory's Git summary.
- `path_separator` represents the host's native join separator, while the
  project path style controls project-relative path display.

These are placeholders for dependencies outside `outline_panel.rs`. Filesystem
section grouping, unique directory counts, automatic folding, collapsed entry
state, excerpt and outline filtering, selection ranking, search overlap
filtering, fuzzy result application, and update coalescing remain implemented
inside the translated panel.

## Preserved scheduling and state details

Filesystem updates coalesce while their debounce is pending; an immediate
update cancels the older wait. Outline requests are unique per buffer and share
a batch flag so the first changed result refreshes immediately and later
results use the source's 50 ms debounce. Configured expansion depth is applied
once per buffer after nonempty outlines arrive and only to outlines that have
children. Invalidated selection is refreshed even when the resulting outline
array is otherwise unchanged.

Cached-entry updates preserve the priority of a full contents refresh over an
entry-only refresh. Updates arriving during an active generation are coalesced,
then run after the source's 50 ms wait. Replacing an editor or invalidating an
outline releases its pending native task. Replacing search state also cancels
the previous highlight request. Search cache IDs remain valid for cached or
selected entries that still retain them.

Repeated filesystem sections remain distinct for rendering and selection,
while directory metadata and child counts are deduplicated. Selection recovery
uses a directory section's first buffer ID. Singleton generation, folded
directory groups, overlapping excerpt ranges, and collapsed outline children
follow the source branches. Clearing a previous editor preserves fields that
the source intentionally does not clear, including the outline-children cache
and maximum-width index.

## Focused verification

`outlinepanel/contents_test.v` contains 15 ownership-mode regression tests. They
cover repeated filesystem sections and counts, deleted and foreign files,
native folding and new-buffer expansion, debounce cancellation, one-time
default outline depth, shared fetch batching, invalidation, captured fuzzy
generations, original width indices, singleton fallback, repeated-section
selection, cursor and search selection tie-breaking, hidden-symbol behavior,
search cache identity, folded directory queries, multi-excerpt projection,
collapsed outline children, and clearing subscriptions and futures.

The suite was compiled and executed successfully with the repository's pinned
ownership compiler:

```sh
v -ownership -enable-globals -nocache -no-parallel \
  -o outline_contents_tests outlinepanel/contents_test.v
./outline_contents_tests
```

The fixtures provide explicit native identities, projection tables, and request
replies. They exercise the translated panel logic without claiming to run Zed's
native editor, language services, fuzzy matcher, or GPUI event loop.
