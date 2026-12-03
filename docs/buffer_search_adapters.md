# Rank 44: buffer search

`buffersearch` translates the production scope of
[`crates/search/src/buffer_search.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/search/src/buffer_search.rs)
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The scope is
lines 1–1914: **71 production functions and 24 comment entries**, including
registration, rendering callbacks and asynchronous continuations. The inline
Rust test module is excluded under the repository's existing `top 200.txt` rule.
The pinned search crate declares GPL-3.0-or-later. The complete source hash,
license evidence and scope are recorded in [the provenance file](buffer_search_upstream.json).

The translated local behavior includes deployment and dismissal, query and
replacement editing, option and smartcase handling, selection filtering,
match-cache maintenance, asynchronous result application, cancellation,
navigation, replacement, history navigation, macOS find pasteboard handling,
toolbar location, focus cycling and responsive render construction. Missing
sibling services are explicit typed host boundaries; their default callbacks
report errors rather than inventing native work.

## Source and V layout

| File | Responsibility |
| --- | --- |
| `buffersearch/types.v` | Owned state, query/match records, external interfaces and settings |
| `buffersearch/ownership.v` | Real `sync.arc` strong/weak handles, final native release and completion guards |
| `buffersearch/core.v` | Construction, pane changes, deployment, focus, subscriptions and pasteboard completion |
| `buffersearch/matches.v` | Query creation/reuse, tasks, cache, navigation and replacement |
| `buffersearch/events.v` | Editor/search events, options, smartcase, focus cycling and history |
| `buffersearch/actions.v` | Workspace initialization, 19 registrations and action dispatch |
| `buffersearch/render.v` | Owned render tree, responsive conditions and callback dispatch |
| `buffersearch/adapters.v` | Explicit missing-sibling callback defaults |
| `buffersearch/unicode_uppercase.v` | Unicode uppercase data reused from the repository's existing `projectsearch` table; its MIT OR Apache-2.0 notice is retained |
| `buffersearch/source_comments.v` | All 24 exact source comments, with stable source-line markers |

[The function map](buffer_search_translation_map.json) names the V implementation
of every production Rust function and the helpers containing its continuations.
[The comment ledger](buffer_search_comment_preservation.json) maps every source
comment to its preserved V marker. Adapted explanations also accompany the
executable V code.

## Public ownership boundaries

Build with `-ownership -enable-globals -nocache -no-parallel`. A
`BufferSearchBar` is an owning value. Its operations are ordinary functions
with explicit parameters: for example, `show(mut bar)`, `query(&bar)`,
`search(mut bar, &text, options, add_to_history)` and
`render(mut bar, &viewport)`. The source's read-only receiver becomes
`&BufferSearchBar`; the mutable receiver becomes `mut bar BufferSearchBar`.
Returned query and replacement strings are independent owned snapshots.

This syntax is deliberate. The pinned V compiler loses some ownership cleanup
for imported-module methods and some owning method returns. The module uses
supported ordinary-function lowering, documented with reproductions in
[the compiler note](buffer_search_compiler_limitations.md). No `unsafe` block
or compiler modification is used.

`new_buffer_search_bar` consumes a bar identity, query-editor and
replacement-editor `NativeHandle`, settings, host callbacks and a collection
of language-registry handles. Each handle must represent an actual native
owner. `new_native_handle(id, kind, release)` creates its shared control block;
`clone()` retains it, `downgrade()` creates a weak handle, and the registered
`release` callback runs once when the final strong owner is released. The
host must preserve identity uniqueness across live native objects.

`set_active_pane_item(mut bar, items)` consumes a **zero-or-one**
`[]SearchableItem`; it asserts the cardinality. An empty array represents
`None`. Each item snapshot owns its searchable handle and any split-editor
handle. Its scalar facts describe the current native item. Supply a fresh
snapshot when the active pane changes. `split_editor_observed(mut bar)`
handles the source subscription's notification; the host must refresh any
native snapshot facts that changed before rendering them.

Optional owning state uses zero-or-one arrays where the pinned compiler's
optional-payload extraction is unsafe. This covers retained query owners,
pending searches, active items, languages and render callbacks. Array snapshots
explicitly clone their descendants; consuming extraction uses `pop()`. Small
scalar options retain ordinary V `?T` representation. These arrays are an
ownership lowering of Rust `Option`, not a change to allowed cardinality.

## Synchronous host functions

`Host` carries the following callbacks. They borrow their inputs. A callback
must clone any data or native lease that it retains after returning.

| Callback | External source responsibility |
| --- | --- |
| `apply_effect(&Effect) !` | Immediate GPUI/editor/pasteboard operation, including mutation and subscriptions |
| `compile_query(&QuerySpec) !NativeHandle` | `project::search::SearchQuery` compilation and regex errors |
| `query_suggestion(item_id, setting) !string` | `SearchableItemHandle::query_suggestion` |
| `active_match_index(&MatchNavigation) !IndexReply` | Native active selection versus opaque matches |
| `match_index_for_direction(&MatchNavigation) !int` | Native directional match lookup |
| `history(&HistoryRequest) !HistoryReply` | `project::search_history::SearchHistory` state transition |
| `should_navigate_history(editor_id, direction) !bool` | `search_bar::should_navigate_history` selection/caret decision |
| `input_width(rem_size) !f32` | `ui::utils::SearchInputWidth::calc_width` |

The buffer-query spec preserves the source's empty include/exclude path
matchers and does not apply the include-ignored flag to a single-buffer query.
Search option bits preserve the source order, including the otherwise external
include-ignored and one-match-per-line flags. macOS metadata accepts only valid
six-bit option values. Smartcase uses the retained Unicode uppercase table;
suggested literal query text is escaped when regex mode requires it.

`SearchMatch.payload` is an owned opaque payload. The host gives each result
the representation expected by its searchable item and preserves the
`SearchToken` as `token`. Match navigation and replacement send those same
matches and token back to the external operation. This module does not guess
the representation of sibling `AnyVec` match types.

## Effects, ordering and native lifetime

Every immediate operation calls `Host.apply_effect` **synchronously** before
the next local statement. This preserves ordering such as performing a
replacement before asking the native item for the next match. An adapter must
perform that operation before returning. It may not queue a source-immediate
mutation and claim success while a later query still observes old state.

Effects are also retained in `bar.effects` for the host and diagnostics.
`Effect.dispatched` records whether the synchronous callback succeeded. The
host must not execute a successfully dispatched effect a second time.
`take_effects(mut bar)` returns an owning collection and clears the bar's
retained records. Assign or consume the returned collection; release it after
processing. Missing callbacks are recorded in `bar.errors`, and their effects
remain explicitly undispatched.

An effect's `owner` retains the native item/editor/bar required by its numeric
target. Numeric IDs alone do not establish a lifetime. The owner is held
through synchronous dispatch and as long as the recorded effect remains
owned. `query` and match arrays likewise own any data an operation needs.

Subscription effects ask the host to install the corresponding native event
handler. The actual returned subscription owner is transferred back with
`attach_item_subscription` or `attach_split_subscription`. Those functions
reject stale item IDs and release the consumed stale subscription. Query and
replacement events route to `on_query_editor_event` and
`on_replacement_editor_event`; searchable events route to
`on_active_searchable_item_event`. Native focus changes route to
`active_item_focused`, and the deferred macOS pasteboard read completes via
`complete_find_pasteboard`.

## Asynchronous requests and completion

`take_requests(mut bar)` transfers an owning batch of `Request` records. The
host consumes each request and starts the specified native task:

- `find_matches` retains the shared compiled query and a strong `start_item`
  lease. The source constructs its native future while the item is strong,
  before downgrading the completion capture. The adapter must create that
  future while this lease is held, then let the future keep whatever native
  ownership its implementation requires. It must not drop the request and
  later look up the raw ID to create the future.
- `load_regex_language` retains the language registry until the host starts
  or completes the lookup. Its completion supplies the actual language owner
  to `complete_regex_language`, or an error to `fail_regex_language`.

Requests carry a weak bar identity and a request ID. A host callback upgrades
the weak identity before routing to a live bar. Search completion calls
`complete_search(mut bar, id, matches, token)`; errors call `fail_search`.
The implementation checks the current request ID and the weak searchable
item. A stale completion cannot install matches, add history or wake a
cancelled receiver. A failed item upgrade closes the pending receiver.

`search` and `update_matches` return an owned `SearchReceiver`. Its status is
`pending`, `ready` or `cancelled`. Replacing a search closes the previous
receiver and emits native cancellation. Abandoning the bar drops its pending
sender and closes the receiver. A missing active item or compilation error
also closes it. An empty query clears active matches and completes **ready**.
Suggested and edited queries keep their source activation and pasteboard
continuations, including the deployment check after an awaited search.

## Render integration

`render` produces an owned `RenderModel`: layout nodes, styles, editor/focus
handles, tooltips, conditional buttons, action registrations and narrow-mode
decisions. The native renderer must implement those element/style contracts,
including native diff controls. Rendered editor and focus dependencies retain
strong leases; callbacks carry weak bar identities.

Route an element click through `activate_element(mut bar, &element)`. It checks
disabled state, weak identity and liveness before dispatching the translated
action. Use `dispatch_registered` for workspace actions and `dispatch_action`
for render/key actions. The V example exercises local production behavior;
these contracts are the remaining integration work required for a native Zed
window, editor and project services.

See [validation](buffer_search_validation.md) for the executed behavior,
ownership and sanitizer checks.
