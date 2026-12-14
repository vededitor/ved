# Settings UI translation and native interfaces

`settingsui` translates rank 28, `crates/settings_ui/src/settings_ui.rs`, at Zed
commit `1ee5d079e0c70319134f3579db345be210b808bb`. It covers all 137 production
function bodies and the seven `AnySettingField` trait declarations. Both test
modules are excluded. The blank production separator at line 7796 is retained
in the inventory; there is no executable production suffix after the tests.

## Module boundaries

| Area | Implementation | Native or existing-module inputs |
| --- | --- | --- |
| Catalog, setting lenses and language pages | `settingspage` imported one way | Existing `SettingsPage`, `SettingItem`, `Value`, dynamic pickers, field writers, page-action callbacks |
| File selection, scope changes and inheritance | `state.v`, `fields.v`, `host.v` | Ordered settings-file/content snapshots and workspace/project/worktree snapshots |
| Search | `search.v` | Native `fuzzy::match_strings` scores; Unicode tokenization and prefix matching execute locally using the existing `devcontainer` Unicode implementation |
| Navigation, keyboard actions and scrolling | `state.v`, `events.v` | Focus ancestry/order, actual list bounds, current viewport and native frame delivery |
| Rows, controls, warnings and complete page layout | `render_items.v`, `render.v`, `fields.v` | Native GPUI/UI primitives and sibling page renderers; native enum labels/values and number-type minimums |
| Opening settings and skill pages | `open.v`, `state.v` | Native window creation, workspaces, WSL path conversion, worktree/filesystem operations and external skill creator |
| Settings writes | `persistence.v` | SettingsStore parsing/migration/JSONC rewriting, native buffer open/reload/edit/save and user-file transaction services |

All source-local decisions remain in V: exact and JSON-path matches, fuzzy-score
cutoff and merge order, filter/header propagation, best-page selection, file-scope
preservation, breadcrumb filtering, dynamic discriminants, reset-value selection,
organization overrides, queue sequencing, error handling, frame-delayed focus,
provider authentication conditions, skill-creator navigation and every source
UI event branch.

The source's 133 renderer installations are reproduced in their original order,
including duplicate insertions. `FieldType.name` uses the exact Rust type spelling
recorded in `settings_ui_renderer_inventory.json`. The existing catalog preserves
lens behavior but does not carry every external Rust type identity. A live host
therefore supplies `Host.field_types` for those fields, including exact enum
variants/labels and `NumberFieldType::min_value`. An absent renderer follows the
source warning path. Native catalog/type metadata is never guessed from a display
label.

## Settings and project snapshots

`SettingsStore.files` is the ordered result of the native store's `get_all_files`,
including default/global entries. `contents` maps `SettingsUiFile.key()` to an
owned settings tree. `value_chain` implements the upstream ordered lookup,
current-file exclusion, worktree restriction and ancestor-path restriction;
optional `chains` and `up_to_chains` accept already-resolved authoritative chains.
No settings values or native default replies are manufactured. Default-content
absence prevents reset construction; an attempted reset without that mandatory
snapshot reports an adapter error.

`Host.page_context` is the same logical context used by existing catalog pick and
write callbacks. Its organization, language names, feature flags and appearance
are native snapshots. `active_language`, `set_active_language`, `new_sub_page`
and `SubPage.drop` preserve the source's single active-language selection and the
conditional clear-on-drop behavior. The host executes UI transitions serially,
as GPUI's App does; independently cloned `SettingsWindow` values are transactional
snapshots for updating the owning `Host.windows` registry.

Project/worktree IDs preserve source identity independently of native object IDs.
`WorktreeSnapshot.entity` is the native worktree entity used for weak upgrades;
`WorktreeSnapshot.id` is its worktree ID. Native objects must be registered with
`register_external` before a continuation retains or upgrades them. `alive` state
and workspace readability must be refreshed when native entities/windows close.

The additional-window default size is the pinned GPUI constant (900 by 750),
scaled by `ui_font_size / 16`. The native host supplies app identity, decorations,
active display and appearance. An actual successful window-creation reply is
required before a new settings window and its opening callback are installed.
`bind_native_window` connects the local root entity to the returned native window
handle; later window requests are routed through that mapping.

## Ownership and callback lifetimes

Build with `-ownership -enable-globals`. Catalog trees, search indexes, strings,
optional values, bindings and asynchronous captured data are owned `IClone`
snapshots. The renderer registry has one authoritative instance in `Host`, so
source-local temporary registry clones are represented by scoped access to that
shared instance.

Native object ownership is explicit:

- `register_external` records a real host-provided object. It does not create or
  report success for an external object.
- `local_object` allocates an actual local entity/handle record and emits its
  native creation request. Native rendering still requires the host to execute
  that request.
- `retain`, `release`, `upgrade`, `attach`, `detach` and `drop_object` issue ordered
  native retain/release operations and track unique lease tokens. A bare integer
  ID never creates a native retain obligation.
- Window-owned focus handles and cached buffers retain their dependencies.
  Rebuilding navigation or switching the file set releases replaced handles.
- GPUI listener captures use `WeakEntity`; `dispatch_ui` upgrades the owner for
  the event, invokes the V callback, then releases it. File and scope menu
  callbacks retain their source strong window captures. Captured focus/popover
  handles also retain leases until their element is discarded.
- Call `release_element` when discarding a rendered tree. It releases each
  callback's leases exactly once and removes the registered callback. A copied
  tree is a snapshot of those callback identities, not a second independent
  owner of the same lease tokens.
- Buffer-store and buffer leases are held across the project update transaction
  and released on completion or error. Queue entries themselves retain source
  weak window/project/worktree references, so enqueuing does not keep a closed
  project alive.

The owning window registry is updated by `dispatch_ui`. Embedders calling a
`SettingsWindow` method directly should write the resulting owned value back to
`Host.windows` at the same UI transaction boundary. Native sibling pages that
populate configuration views/forms must attach the supplied entities to the
window and detach replaced values, matching their native strong ownership.

## Request completion routing

`NativeRequest.operation` and the request's typed payload describe the required
external operation. `callback` names the continuation. Requests stay pending
until a matching `NativeReply` is delivered with its real result. Host callbacks
route as follows:

| Request/callback | Continuation and local work |
| --- | --- |
| `process_deferred_open` | `process_deferred_open`: computes scaled window options and issues window creation |
| `complete_open_window` | `complete_open_window`: handles errors, constructs the settings state, binds the actual handle and applies target/page/path/skill navigation |
| `search_edited` | `SettingsWindow.search_edited`: honors the opening-link guard, cancels replaced work and searches |
| `complete_search` | `SettingsWindow.complete_search`: merges local exact IDs with the supplied ordered fuzzy prefix whose scores are at least 0.5 |
| `search_telemetry` | `SettingsWindow.complete_search_timer`: emits search telemetry only after the actual one-second timer finishes; replacement cancels the timer |
| Settings/feature/skill observers | `settings_store_changed`, `feature_flags_changed`, `skill_index_changed`: refresh files, remeasure, rebuild or prune deleted-skill state |
| Project/workspace lifetime callbacks | `handle_project_event`, `project_created`, `workspace_created`, `complete_observer`: preserve deferred refresh and the settings-window deferral target |
| `advance_frame` | `advance_frames`: performs the source's successive frame notifications and deferred focus movement |
| `advance_open_file` / `open_user_local_workspace` | `advance_open_file`: sequences local-workspace selection, path conversion, worktree creation, open and activation |
| `advance_project_update` | `advance_project_update`: completes the single active project-settings transaction, then starts the next queued entry |
| `complete_user_update_read` | `complete_user_update_read`: applies the captured field writer exactly once to the real parsed content |
| `complete_user_update_write` | `complete_user_update_write`: records the actual SettingsStore write result |
| `skill_creator_created` | `SettingsWindow.skill_creator_created`: accepts the native name-editor focus handle and focuses it only for the source's non-URL opening branch |
| `skill_creator_event` | `SettingsWindow.skill_creator_event`: dismisses only the currently active creator page on Saved/Dismissed |
| `font_prefetch_completed`, registry notification | `complete_observer`: delivers the source notification after the real external operation/event |

`clear_search` requests the editor text update; the actual editor's Edited event
is routed through `search_edited`. No native event is synthesized to make the
request look complete. Focus traversal uses the supplied current focus order and
ancestry; the host must refresh those with the actual rendered element tree.

## Serialized project writes

The global queue deliberately processes one entry at a time. Each entry:

1. Reads the weak worktree and creates the file without initial content if absent.
2. Reads the weak project, retains its buffer store, and checks the settings
   window's cache if that weak window still exists.
3. Reloads a conflicting cached buffer, or opens and caches the actual buffer.
4. Requests SettingsStore parsing, applies the captured V field writer exactly
   once, and requests the native comment-preserving JSONC rewrite.
5. Replaces the whole buffer text only if rewriting succeeds, then saves the
   buffer. A parse/rewrite failure is logged and the unchanged buffer is still
   saved, matching the source.
6. Releases the transaction's leases and processes the next entry. Creation,
   reload, open and save failures preserve their distinct source error contexts.

This interface preserves comments/migrations in actual settings files by leaving
`new_text_for_update` with the native SettingsStore implementation. It does not
pretend a plain JSON serialization is equivalent to that dependency. Native user
settings updates use a separate real SettingsStore transaction. Server-file
editing remains explicitly unimplemented, as in the source; it is never reported
as successful.

## Rendering and input

`UiElement` is a recursive native render description with source control kinds,
IDs, focus targets, tab groups, accessibility metadata, styling, children and
registered `UiBinding` callbacks. `render_list_range` and `render_nav_range`
preserve the source virtual-list index arithmetic; native measurement calls
`measure_last_item` and updates `ListState.item_bounds` and `viewport`.
`dispatch_action` receives the bubbling region (`content` or the outer window)
so the source's sub-page Tab wrapping and outer search-to-navbar actions remain
distinct.

The Ollama model picker queues `fetch_ollama_models` only when opened. Run
`settingsui.fetch_ollama_models` on the HTTP worker with the host's Ollama
client. On the UI thread, deliver the reply with `Host.deliver` and call
`SettingsWindow.complete_ollama_models` on the requesting window. The picker
uses the current query when results arrive. Closing it cancels pending work
and reopening creates a new delegate with an empty query. Selection uses the
same settings update queue as the other controls.

Audio device controls, provider/MCP/custom-agent forms and
sibling page renderers remain explicit native component requests. Source-local
row decisions, copy links, reset callbacks, file/scope menus, organization and
migration warnings, trust action, picker accessibility expand/collapse, and
field-change callbacks execute in V.

`example_summary` reports the real translated catalog/search-index/renderer
state. It does not register fictitious workspaces, answer native requests or
claim successful disk writes.
