# Thread search bar

Rank 389 translates all 30 production functions and all 16 production comment
tokens of `crates/agent_ui/src/conversation_view/thread_search_bar.rs` from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. The four test-only accessors and the
upstream inline test module are excluded. The source map covers the whole
production region and the bodies of the source event, task, highlight and click
callbacks.

## Preserved local behavior

The port creates the query editor and its two subscriptions, focuses/selects the
query, handles edits immediately, and debounces active-thread and patch-buffer
edits by 150 milliseconds. Query construction passes the exact case, word and
regex options and the empty/default path filters to the imported search engine.
Empty and invalid queries clear results and patch subscriptions; errors remain
available to the error row. Target collection preserves entry order, old user
message editors, subagent-card exclusion, thought expansion, tool labels,
visible tool content, diff-patch editor hunks and expanded compaction summaries
and errors.

`ScanTask.run` executes the original background-scan body. It filters empty
results and calculates before/after anchors against the retained snapshot.
`apply_search_results` builds ordered matches and painted weak owners, preserves
a match by entry/entity/source-range key, falls back to a still-valid prior
index, and scrolls only when the prior key was not retained. Navigation wraps,
markdown active highlighting updates per entity, editor ranges are grouped by
entity, and `editor_highlight_color` implements the source per-range theme-color
callback. Editor selection requests preserve fit autoscroll and the search
selection flag. The activation callback is called only for scrolling changes.

Clearing, dismissal, release, toggles and action dispatch remain executable V.
The owned render tree contains the exact children, action registrations,
platform-aware key context, focus owners, dimensions, spacing, text styles,
error/syntax choice, counter, disabled navigation states and tooltip context.
`click_nav` focuses only when needed before dispatching the requested action.

## Imported/native boundaries

`Host` is the missing GPUI/app context, thread/view-state, editor, Markdown,
search-query compiler, executor, subscription and theme boundary. It is a typed
interface with no production fake success implementation. Native adapters must:

- create a single-line query editor with the supplied placeholder; bind native
  query/thread subscriptions to `query_event` and `thread_event`, and patch
  subscriptions to `patch_buffer_event` for the enclosing bar context;
- expose a stable borrowed entry/view-state snapshot from `entries`, including
  imported subagent-card/visibility/expansion predicates; keep that borrow valid
  throughout traversal and avoid mutation of its storage while it is in use;
- compile literal and regex queries using the request's complete options and
  return an owned native search-query handle; `ScanHost.search_str` implements
  the missing imported search engine, while all target traversal and delivery
  decisions execute in this module;
- retain snapshot native state and source text together; construct true
  multibuffer anchors with Min/Excerpt/Max, text timestamps, path index and
  optional diff-base anchor. The structural placeholder follows the pinned
  `multi_buffer::Anchor` and `text::Anchor` data rather than substituting offsets;
- consume `ScanTask`, run it on the background executor, deliver its result to
  `apply_delivery`, and cancel the job when its returned `NativeLease` drops;
  debounce jobs retain the supplied weak lifetime and call `debounce_fired`
  only while that owner still exists. `apply_delivery` additionally rejects
  expired, wrong-bar and superseded-generation results;
- realize editor highlights with the `BufferSearchHighlights` key and call
  `editor_highlight_color` for each range using search active/normal background
  colors; realize Markdown operations and selection flags as specified;
- realize `Node` styles and children using native components. Search-option
  nodes use the buffer-search action for their `search_option` and retained
  focus. Navigation tooltip construction uses its action and focus. The root
  dispatches its seven action variants through `ThreadSearchBar.dispatch`.

`Cleanup` and `ActivationCallback` use required function pointers and native
lease contexts. Their contracts are real native clearing/activation operations;
no silent no-op callback is installed by production code. The cleanup context
must remain valid until all recorded highlighted entities have been cleared.

## Ownership and validation

`Entity` is a real `sync.arc.Arc[EntityData]` whose payload owns a required native
release callback; `WeakEntity` uses `sync.arc.Weak`, including failed upgrade
when the last strong owner disappears. Tasks, source and scanned vectors,
snapshots, subscriptions, render trees and callback payloads move in V ownership
mode. Retained shared references clone the real Arc. `borrowed_resource['a]`
returns a borrow tied to its entity owner, and the negative fixture verifies
that it cannot escape.

Native task/subscription leases implement idempotent `Drop`, so explicit
release and later automatic cleanup cannot release one native lease twice. Replacing task handles or
clearing subscriptions releases the previous resource. `PaintedState` owns the
on-release highlight cleanup and drains weak owners before destroying its
native context. Async delivery retains a weak bar lifetime rather than a strong
cycle. A stale result cannot alter a replacement scan's results.

Validation used unmodified V 0.5.2 `f0cb403` (full revision
`f0cb403042fcf845468cbe6e5d2a9af3573db761`) with `-ownership -nocache -cc gcc
-gc none -no-parallel -W -no-skip-unused`; production additionally uses
`-shared`. This upstream compiler omits some cleanup for owning loop temporaries
passed through interfaces and mishandles a borrowed optional owning value in
some direct `if` guards. Indexed borrows, explicit owned option accessors,
draining transfers and scoped `Arc.drop()` calls avoid the demonstrated cases.
Named native cleanup calls clear the owner's Arc before later automatic cleanup;
no checker is disabled and the compiler is not patched. Snapshot and unused
scan-target native owners are explicitly released after their last use.

Ten behavior groups cover visibility, target order/anchors, navigation,
preserved/fallback matches, patch subscription reuse/removal, empty/invalid
queries and options, debounce/cancellation/stale delivery, full render/actions,
on-release cleanup, and native lifetime expiry. The lifecycle tests assert that
Markdown, editor, snapshot, patch-buffer and compiled-query strong owners expire
after executed and canceled scans; they do not rely only on allocator checks.
ASan/UBSan runs cover the same tests with leak detection disabled for the upstream
runtime. Two ownership fixtures reject consumed-entity reuse and an escaped
borrow; the imported positive fixture checks Arc retention and Weak expiry.

A native GPUI/search implementation is still required to display and search a
live Zed thread. The typed interfaces and render plan are integration boundaries,
not a claim that this isolated module supplies the missing application runtime.
