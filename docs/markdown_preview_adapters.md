# Rank 47: Markdown preview

`markdownpreview` translates the production scope of
[`crates/markdown_preview/src/markdown_preview_view.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/markdown_preview/src/markdown_preview_view.rs):
**97 production function bodies, 38 comments and 17 macro invocations through
line 2357**. The inline Rust test module is excluded under `top 200.txt`'s scope.
The exact source bytes, hash, boundaries and license are recorded in
`markdown_preview_upstream.json`. The function map includes the helpers that
implement event callbacks and continuations. All original comments have indexed
V copies, with adapted explanations beside the executable logic.

## V implementation

| File | Responsibility |
| --- | --- |
| `types.v` | Owning state, native snapshots, requests, effects and render records |
| `ownership.v` | `sync.arc` strong/weak leases, native destruction and cancellation receivers |
| `core.v` | Construction, canonical-editor rebinding, editor events, debounce and parse completion, selection synchronization |
| `workspace.v` | Registration, automatic previews, pane actions, existing-preview lookup and deferred return-to-source |
| `view.v` | Scrolling, fonts, theme selection, rendering and captured event callbacks |
| `item.v` | Item/focus/tab/search/save/split/navigation contracts |
| `search.v` | Search snapshots, background work, exclusion filtering, highlights and directional navigation |
| `links.v` | URL routing, heading callbacks, target resolution and buffer-opening continuations |
| `paths.v` | URL decoding, fragment utilities and local/remote image path resolution |
| `persistence.v` | Exact database migration and query SQL, serialization/deserialization plans |
| `adapters.v` | Typed placeholders for missing sibling/native functions |

The library builds independently of native GPUI. Its placeholders are explicit
`Host` callback contracts. Missing callbacks report an error; the filesystem
existence placeholder returns false. They do not claim to create native editors,
parse Markdown, execute SQL or complete saves. Local production branching and
state changes execute in V.

## Ownership and lifetimes

Build with `-ownership -enable-globals -nocache -no-parallel`. Owning state and
requests move by value. Readers borrow `&MarkdownPreviewView`, `&EditorSnapshot`
and complete render/request owners; mutations use `mut` parameters. The public
API uses ordinary functions so ownership metadata and cleanup remain visible
when this module is imported on the validated compiler.

`new_native_handle(id, kind, release)` creates an actual `sync.arc.Arc` owner.
Its `clone()` retains the same allocation, `downgrade()` creates a weak owner,
and the final strong owner invokes the supplied native release callback once.
`WeakHandle.upgrade()` returns an owner only while the resource is alive.
IDs route native operations; IDs alone do not keep resources alive.

`MarkdownPreviewView` is the owning V state plus its native identity lease.
Native integration must keep that owner outside the resource released by its
own callback, avoiding an ownership cycle. The source's `self_handle` callbacks
use weak captures created from this identity. A standalone V value owns its
native preview identity until it leaves scope. Workspace and render callbacks
retain the strong or weak handles captured by the corresponding Rust closures.

Optional owning values use **zero-or-one arrays**: active editors,
subscriptions, native project paths, themes, pending tasks and native callback
targets. Scalar options retain `?T`. This avoids borrowed optional payload
aliasing in the recorded V compiler. Consuming extraction uses `pop()`;
independent retained snapshots use explicit clones. Returned context menus,
theme choices and drained batches use explicit `Owned` wrappers, so caller
cleanup does not depend on consuming an individual array element. The module adds no `unsafe`
blocks and does not change the compiler.

`workspace_updated(mut view, active_item_id, EditorInput{items: [...]})`
consumes an explicit `Owned` container holding zero or one editor snapshot. The
container transfers its payload through `pop()` and releases any unselected
editor on return. Callers must clone the input if they need to retain it. The
ownership gate reads `input.items[0].handle.id` after this public API call and
requires the compiler to reject that payload access as use of a moved value.

## Native snapshots and immediate operations

`EditorSnapshot`, `MarkdownSnapshot`, `ProjectSnapshot`, `Worktree` and
`WorkspaceState` carry the external facts read by this source. The host refreshes
them from the native objects before delivering events and drawing. In particular:

- Editor selection offsets and buffer remote IDs are the native display-map
  projection. `selected_source_index` rejects an offset projected into another
  buffer. `Host.source_index_from_position` implements the sibling buffer's
  external-position conversion; it is not guessed from UTF-8 bytes.
- Editor file paths carry the native worktree-relative path and the project or
  local absolute-path result. `local_path_style` describes the client platform.
  `tab_text_by_detail` and `description_by_detail` carry the native Item results
  for requested detail levels; scalar text/description fields are the host's
  fallback snapshot for other levels.
- `WorkspaceState.action_item` is the result of `item_for_action`. It can differ
  from the active item and pane. `OpenPreview` uses it and finds its containing
  pane. The side/following actions use the active item/pane instead.
- The workspace's `editors` collection is the current set of canonical editors
  in its panes. Rebinding matches buffer identity and prefers the already bound
  editor when it remains canonical.
- `Settings` contains the effective theme values and the native font clamp
  bounds. A settings observer should refresh it after a host-side change.

`Host.apply_effect` executes source-immediate native operations synchronously.
Effects include selection/focus, Markdown reset and scrolling, search highlights,
pane mutations, settings changes and event emission. A callback retaining a
borrowed effect must clone its data and leases. Effects are also recorded on the
state; `dispatched` distinguishes successful native calls from missing-adapter
work. `take_effects` and `take_workspace_effects` transfer those records in an owning
`EffectBatch.items` array; request drains return `RequestBatch.items`. Do not
perform already-dispatched effects a second time.

`Host.create_view` returns the actual preview, focus, Markdown, image-cache and
subscription owners. Its `CreateSpec` preserves all four enabled Markdown
options: HTML, Mermaid diagrams, heading slugs and metadata blocks.
`Host.subscribe_editor` supplies the subscription lease. Replacement drops the
old subscription; `attach_editor_subscription` rejects a stale editor ID.

## Debounce, parse and search

`schedule_markdown_update` returns an owned `CompletionReceiver` and queues an
owned request. The host starts it on the window executor, waiting 200 ms only
when `delay_ms` requests the source debounce. It reads the editor **after** the
timer, then calls `complete_markdown_update` with that current snapshot and the
native parser's current parsing state. A further debounced event leaves an
already scheduled task in place; an immediate update replaces and cancels it.

Request IDs and editor IDs prevent stale completion from overwriting a new
editor or clearing a replacement task. Cancellation, failure and dropping the
view close the pending sender; receivers distinguish pending, ready and
cancelled states. The queued request owns the editor lease needed to start its
native work, and carries a weak preview identity for completion routing.

`markdown_observed` accepts the actual native Markdown state. It updates the
active root block and emits match invalidation when a pending parse finishes.
`find_matches` captures the source, non-rendered ranges and shared query in an
owned `SearchWork`. Run `execute_search` on the background executor. The native
query adapter performs the search; V performs the source's binary-search
exclusion filter, preserves incoming match order and applies highlight and
directional-selection decisions. Replacement and select-all remain empty,
matching the source's intentionally unsupported methods.

## Rendering and captured callbacks

`render` and `render_markdown_element` return owned element descriptions with
native leases, theme/style choices, actions, scrollbar/layout flags, copy and
wrap-button policy, max-width centering, menus and link-preview placement.
The native renderer creates the GPUI elements from those descriptions.

For callbacks on an existing rendered element, use the captured forms:

- `source_clicked_from_render` selects the Editor retained by that rendered
  element, even if a following view has since rebound elsewhere.
- `checkbox_toggled_from_render` asks `Host.editor_snapshot` for that captured
  Editor's current contents, verifies the task marker, and applies the edit.
  It returns a weak refresh target. Upgrade it and call `refresh_render_preview`
  only if the view still exists and contains focus. The edit itself does not
  require the preview to remain alive.
- `handle_render_url_click` uses the captured base directory, project, workspace
  and weak preview. URL-hover callbacks route to `url_hovered` after upgrading
  the captured weak target.
- `context_menu` is called at right-click time with the current Markdown
  snapshot and current focused native handle. Its owning `ContextMenuModel`
  has `present = false` when all three content choices are absent. Menu entries
  own their clipboard text. Supply the borrowed focus array from a named owner.

The direct `source_clicked`, `checkbox_toggled` and `handle_url_click` helpers
operate on the currently bound editor; they are useful for immediate calls.

## Links, images and persistence

The URL router preserves relative fragments, percent decoding and the source's
distinction between `://` URLs and ambiguous colon-containing local paths.
`Host.parse_path_position` is the explicit placeholder for
`util::paths::PathWithPosition::parse_str`, including its native filename and
line/column formats. The Alt modifier bypasses Markdown-preview handling.
Position suffixes take precedence over line fragments, which take precedence
over heading fragments. Numeric fragment positions retain `u32` coordinates.

The host resolves a `markdown_link` request with `PathMatching::Exact` and calls
`complete_resolve_markdown_target`. Missing/non-file targets use the original
decoded fallback. Successful targets produce `open_link_buffer` work that first
finds/creates the worktree and then opens the buffer. Pass the resulting
`OpenedBuffer` to `complete_open_markdown_buffer`. It reuses the source view
first, then an existing independent preview. Only the new-view branch calls
`Host.create_editor`, preserving the source's construction order. Position links
complete via `complete_open_path_with_position` after `open_resolved_target`.

Image resolution preserves data-URI rejection, HTTP(S) resources, project-relative
worktree paths, remote image-store sources, local existence checks, client path
styles and the doubled-leading-separator guard. Remote image records hold weak
project leases and their owned project paths for the native image store.

`persistence.v` preserves the exact STRICT-table migration, foreign key cascade,
insert/replace statement and lookup query. The host registers `MarkdownPreviewDb`
with its `WorkspaceDb` dependency and executes those SQL statements with the
recorded parameter order. Cleanup requests call the sibling
`delete_unloaded_items` on `markdown_previews`. Deserialization loads the record,
finds/creates its worktree, opens the buffer, constructs an Editor and restores
the mode. Direct project-path opening always creates a fresh preview; action
opening performs existing-preview lookup. Save/save-as plans forward to the
source Editor; reload intentionally completes without discarding its changes.

## Validation

The module is checked and built with the unmodified ownership compiler recorded
for this batch. `scripts/test_markdownpreview.sh` runs nine focused groups covering
resource release/weak expiry, task replacement and scope cancellation, canonical
rebinding, search boundaries/navigation, scrolling/fonts/captured callbacks,
links/images, pane routing/reuse and persistence/save behavior. A single harness
runs those nine scenarios and requires every native resource acquired by each
scenario to be released after its scope, including queued effects, requests,
render captures and returned values. The final native run accounted for **115
acquisitions and 115 releases**, including a successfully resolved preview theme.
`scripts/check_markdownpreview_ownership.py` requires a positive borrowing/cloning
control and five rejection fixtures: moved native owner, moving a borrowed owner,
escaping an explicitly lifetime-bound local borrow, moved preview state, and
reusing an editor input consumed by the public workspace notification API.
Every rejected fixture must report its expected error at the intended file and
line; unrelated compiler errors do not satisfy a gate.

The independent batch audit verifies the source hashes, all function and macro
maps, every comment, and the SQL text. These checks validate the translated
module and its native contracts; they do not constitute a running native Zed GUI.
