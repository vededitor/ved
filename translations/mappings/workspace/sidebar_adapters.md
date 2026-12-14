# Sidebar translation and host integration

This module translates `crates/sidebar/src/sidebar.rs`, rank 25 in `top 200.txt`, at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The pinned file has 340,717 bytes and 8,692 lines. All 204 production function entries, their source-local closures, and both `gpui::actions!` invocations are translated. The two `#[cfg(test)]` helpers on `ListEntry` are excluded. `sidebar_tests` is an external test module; it does not truncate the production scope. The final workspace-debug functions remain part of the translation.

The module compiles with V ownership checking. It exposes the native and sibling-crate boundaries as typed snapshots, effects, adapters, and pending continuations. Those boundaries require an application host to execute GPUI, database, filesystem, model, Git, and workspace operations. Creating this module does not open a native window, connect a remote host, generate a title, or remove a worktree.

## Provenance and coverage

| Record | Purpose |
| --- | --- |
| `sidebar_upstream.json` | Commit, path, byte and line counts, Git blob ID, SHA-256, license, and scope |
| `sidebar_source_inventory.json` | Exact production sections, functions, test-only helpers, and comments |
| `sidebar_translation_map.json` | Every function mapped to V declarations, including split callback/continuation bodies |
| `sidebar_comment_preservation.json` | All 260 source comments with original line numbers and exact text |
| `sidebar_constructor_fields.json` | Source fields for six state/data constructors mapped to V fields |
| `sidebar_action_audit.json` | All 25 root render actions and callback ordering contracts |

`source_comments.v` retains each original comment under a source-line marker. It includes documentation and the comments attached to excluded test helpers. `record_sidebar_translation.py` reproduces these records from the exact pinned source and verifies its hash first. Inventory and symbol checks establish traceable coverage; behavioral confidence comes from the implementation review and focused regressions.

The upstream crate declares `GPL-3.0-or-later`; the translated source has the same SPDX marker. Imported values verified against the same pinned commit are `THREADS_LIST_MIN_WIDTH = 200`, `THREADS_LIST_MAX_WIDTH = 800`, `agent_ui::DEFAULT_THREAD_TITLE = "New Agent Thread"`, and `agent::ZED_AGENT_ID = "Zed Agent"`. Native settings supply the configured default width and other current settings. Width limits represent the imported constants, not user preferences.

## Canonical state and ownership

`Sidebar implements Owned` and contains `Drop`-owning resources. The single instance owns `SidebarState`, the `World` input snapshots, effect/request queues, pending continuation captures, subscriptions, action bindings, render-frame registrations, and native resource leases. Moving the value transfers that ownership. Ordinary scope exit uses V's recursive aggregate destruction, which drops the lifetime Arc, cancellation leases, subscription and frame leases, entity leases, and all owned state. No manual shutdown call is needed for destruction.

The Rust `ListEntry::Thread(Arc<ThreadEntry>)` is represented by `ListEntry.thread_row: arc.Arc[ThreadEntry]`. Cloning a list entry shares the immutable row allocation and increments V's atomic strong count. `list_entry_from_thread` moves a finished row into `arc.new`. Rebuild code owns mutable row builders until publication, so an older snapshot retains its original data after a rebuild. `ThreadToArchive.entry` retains an optional `SharedThreadEntry`, a move-only wrapper around `arc.Arc[ThreadEntry]`, matching the source archive operation's shared capture. Its custom `Drop` releases the Arc after optional-result extraction as well as field destruction. Use `entry.thread()` or `entry.thread_row.get()` to borrow; the explicit `&'a ListEntry -> &'a ThreadEntry` lifetime prevents that borrow escaping its owner. Clone the Arc to retain the same row, or clone the borrowed payload when an independently editable row is required. `ThreadEntryWorkspace` holds a shared `arc.Arc[NativeLease]` for an open native workspace. Rebuild acquires that lease through `own_workspace` before publishing either a thread row or terminal row. A retained row, archive entry, or callback therefore keeps its workspace alive after the Sidebar itself drops. The final workspace-owner clone runs native release. `open: id` alone is an input descriptor; host-created rows should bind it with `own_workspace` before publishing them. Other data records use `IClone` for independent snapshots.

Use `snapshot`, `world_snapshot`, `workspace_snapshot`, `active_entry_snapshot`, `entry_snapshot`, `pending_snapshot`, and the corresponding typed getters to read state. These methods borrow the receiver immutably and explicitly clone owned payloads. The pinned compiler can transfer an optional field's payload when destructuring an owned or mutable receiver. Extracting an owned map value can likewise consume fields needed by later reads. The methods in `snapshots.v` preserve options and map entries across repeated rebuilds, previews, completions, and callbacks. Passing a cloned `World` to a loop is not by itself sufficient: further reads of its map entries must also borrow.

Opaque entity IDs are routing metadata. Each retained native entity, subscription, and pending request is backed by a `NativeLease implements Owned, Drop`; the integer reference-count map observes runtime-held leases, not their destructor. Published rows keep their workspace leases directly, independently of that map. Removing a lease or destroying the Sidebar runs its native release/unsubscribe/cancel callback exactly once. Successful request completion disarms its cancellation lease before removing it. `finish_task` cancels still-pending native requests and drops captured entity leases.

Subscriptions and Sidebar-dependent action bindings own `arc.Weak[SidebarLifetime]` captures. The view owns the only canonical strong lifetime token. `release()` drops that token, and dispatch must upgrade the Weak before using the view; numeric owner/generation fields remain additional routing checks. Detached task captures record their retained native entity IDs in `held_entities`. Metadata, paths, and worktree details remain independent snapshots, while published thread rows preserve the source's Arc sharing.

Host entity handles use the lower half of the `u64` range. Sidebar-generated logical resource, action, subscription, request, and frame identities use the upper half. The host maps those logical identities to actual native resources; they are not GPUI addresses. This separation prevents an internal editor/focus handle from aliasing a repository or workspace handle supplied by the host. Route IDs together with the owning `Sidebar` instance; separate instances each have their own tables.

`release()` models releasing the Sidebar entity. It cancels view-owned initialization, update, archive-view restoration, and deferred archive-view work, removes subscriptions, drops ordinary view frames, releases active/row/editor/overlay handles, and invalidates weak Sidebar callbacks. Detached native work and metadata-store-owned worktree archives retain their captures and can still finish. A window-owned popup frame may also outlive the view.

`shutdown()` disposes the host runtime. It first performs entity release, then releases remaining popup frames and bindings, cancels remaining requests and continuations, and clears the world. It is an optional, idempotent early-disposal operation; ordinary scope exit destroys the same native leases through V's recursive ownership cleanup. The Sidebar value is also the continuation runtime: retain that value after `release()` while detached tasks or window-owned menus still need it, then let it drop when their host runtime closes. Dropping the entire runtime cancels outstanding work; detached tasks need their continuation runtime until their completion is delivered. `example_summary()` exercises creation, immutable snapshots, width reset, one pending native request, and shutdown without invoking a platform adapter.

A real native host must install `NativeAdapters.lifecycle`. It executes resource lifetime changes synchronously: `retain_entity`, `release_entity`, `subscribe`, `unsubscribe`, `release_frame`, and `cancel_request`. This is necessary for scope-exit cleanup, when a queued effect could no longer be drained. The default callback is only for headless use with no native resource registry. Corresponding entries in `effects` are observations of the callback, not commands to execute a second time. Request cancellation is delivered even if the host has not started the queued request yet; the host can ignore cancellation of a request it never started.

## Supplying native and sibling snapshots

Construct the module with `new_sidebar(world, adapters)`. Keep `World` current before delivering source events. The important input groups are:

- `workspace_order`, `workspaces`, `groups`, `active_workspace`, and `windows`: actual workspace/group/window identities, membership, ordering, and active selection. The flags distinguishing a live/enabled multi-workspace must reflect the host.
- Workspace/project snapshots: root paths, Git identity paths, effective worktree paths, remote options, root repositories, linked worktrees, branches, panes/items, docks, modal state, and menu labels.
- Panel/conversation snapshots: root-thread presence, session identity, live status, waiting/error state, background state, title generation, active thread/conversation/terminal, editor observations, terminal notifications, and model/server handles.
- Thread/terminal metadata snapshots: archived/draft state, source timestamps, session and agent IDs, title overrides, remote connection, and complete worktree path pairs. `DraftSnapshot` supplies the draft store's user-content and label/placeholder results for a workspace or a closed draft.
- Settings, clock, window/decorations/focus, native agent icon results, import-onboarding state, and feature-flag values.

Snapshots representing sibling functions must be real results. In particular, `archive_workspace_ids` is the result of `thread_worktree_archive::workspaces_for_archive`, and `root_plans` contains the results of the sibling root-plan builder, including opaque native plans and retained repository/project handles. Set `archive_plan_available` only when those results are available. An unavailable plan set raises an explicit adapter error rather than being interpreted as successful empty archival work.

`PathPair.legacy_main_path` is the supplied repository identity of a delta clone. It lets the V implementation execute the source's legacy group migration without inventing a filesystem/repository identity algorithm. The V code still performs the source-local path updates, matching, migration gates, collision handling, and replacement-group ordering.

The host should refresh snapshots after completing native operations, or supply the exact typed snapshot in `NativeReply` where the continuation requires one. A successful open-workspace completion requires `workspace`; loading a previously missing panel requires `panel`. Absent required snapshots are errors. An explicit `ok: false`, cancellation result, missing value, and successful empty result are distinct states.

## Synchronous adapters and ordered effects

`NativeAdapters.call` executes native operations whose result is synchronously observed by this file, including window activation, terminal renaming, creating an archive view or switcher, opening a live thread as Markdown, and asking an existing panel to regenerate a title. `invoke` records the call and evaluates the actual adapter result; its default returns an unavailable error. A missing adapter never becomes a successful boolean or native entity.

Other adapter fields represent imported helpers: terminal title-prefix recognition, Unicode grapheme segmentation, fuzzy match positions, project-group display names, thread worktree labels, timestamps, compact paths, remote-branch parsing, worktree creation targets, and empty-draft placeholders. The translation performs the original local control flow around these results. For example, decorative terminal icons strip the original prefix and adjust highlights in UTF-8 byte offsets; the adapter supplies the grapheme boundary rather than approximating it with a rune.

Consume `effects` in their recorded order. Lifecycle effects described above are observations of synchronous ownership callbacks. Native-call effects represent source calls whose result is not locally awaited. Focus, scroll, notify, subscriptions, serialization requests, telemetry, propagation suppression, and default prevention are also explicit effects. They are commands for the host, not claims that those actions have already happened. For calls executed through `invoke`, the effect is an observation/audit of that already-invoked operation; do not execute it a second time. A host can distinguish synchronous calls by observing its adapter invocation while draining effects.

## Pending operations and completion

`requests` contains `AdapterRequest` records. Each request belongs to a `Continuation` in `pending`. The host starts the named external future with its exact `NativeCall` arguments, then invokes `complete_request(request_id, reply)` once with the real result. A request remains pending until completion or cancellation. Unknown, canceled, and duplicate completion IDs fail validation.

| Workflow | Continuation and observable ordering |
| --- | --- |
| Open group/thread/terminal | Begin `find_or_create_workspace` with captured paths, remote options, provisional group key, active modal workspace, and open mode; dismiss the connection modal before success/failure handling; clear only a matching pending thread activation on failure |
| Create after open | Await the workspace, then run the captured new-entry/terminal branch through the live Sidebar |
| Missing panel | Await panel load, re-read the workspace, add a still-missing panel, load the captured thread or terminal, then focus/reveal it |
| Closed native thread Markdown | Await database load, preserve the captured title, request Markdown opening, then finish |
| Title regeneration | Try the existing panel first; otherwise capture model and temperature, load the database thread, stream the generated title, reload the database thread, save the merged record, then update metadata/loading state |
| Default Git branch | Record a pending cache entry, request `default_branch(true)`, parse the returned remote branch, and store known absence or the result; entity release prevents a late view-cache update |
| Archive a closed workspace | Open in `Add` mode, dismiss the connection modal, wait for worktree scans and every repository barrier, then execute the captured archive/remove operation if the Sidebar still exists |
| Remove workspaces/items | Item-close tasks start when the source starts them; await workspace removal permission first, then each already-started close result, then run the captured finish closure |
| Restore archived worktrees | Query archived records, restore matched roots sequentially, clean up restored records, apply path replacements, unarchive metadata, and activate using current available workspaces |
| Debug workspace dump | Create a native buffer, set the captured diagnostic text, then open a nonserializing read-only editor |
| Menu project operations | Native detached requests retain their captured values and report actual asynchronous failures without being misinterpreted as an open-workspace result |

`run_deferred()` advances one native event turn. It takes the tasks present at the start of that turn, so tasks scheduled by a callback wait for the next call. The worktree-switch menu intentionally has two turns: the first dismisses the menu, and the second opens the picker. Initialization subscribes to existing workspaces on its deferred turn, then schedules an update. Replacing an update task with a select-first update cancels the previous task and preserves the source's selection timing.

### Worktree archive rollback

Archival runs as explicit persist, remove, and rollback awaits. Cancellation is checked at the source boundaries. Every successful persistence result is recorded; cancellation or removal failure rolls those records back in reverse order. An archive failure unarchives thread metadata only after rollback completes. The final successful removal follows the source's success path even if cancellation arrives after its last cancellation check.

Root tasks owned by the metadata store survive Sidebar entity release. Their repository/project captures stay retained until completion. Removing a workspace is separate from deleting terminal/draft metadata and archiving roots: a declined removal does not perform those later actions. Empty draft cleanup, path/reference blockers, mixed-pane item closure, and neighboring thread/terminal selection remain source-local V logic.

## Rendering, menus, and callbacks

`Node` describes native UI construction. Its `kind`, properties, ordered children, highlights, worktrees, event bindings, and optional native-call descriptor carry the original render branches. The host resolves symbolic theme values, icons, tooltips, spacing, window controls, and widget constructors through native UI APIs.

`render()` returns a `RenderFrame`. Lazy list rendering is described by `renderer: Sidebar.render_list_entry`; the host invokes that method for requested indices and places the result in a frame. List measurements remain in `ListState`, and the prefix/suffix splice algorithm preserves unchanged rows and header measurements. Sticky headers use the supplied native scroll offset and measured row bounds. The host supplies those measurements rather than the port guessing rendered text sizes.

Install the 25 root action registrations recorded in `sidebar_actions()`. Dispatch an event ID through `dispatch_binding(id, event)`. The binding captures the metadata, workspace/group, rename title, flags, and session values present when the Rust closure would have captured them. Clicking a stale-but-live row therefore does not silently target the row that later occupied its index.

Popover menu construction uses `open_menu(binding_id)`. New-thread menus retain the render-time workspace list. Project-header menus calculate workspace membership and reorder availability at menu-open time. Worktree submenus resolve their branch/target inputs when opened. Fallible rendering and menu construction release any newly allocated callbacks on error, including their retained entity captures.

`open_menu` returns a window-owned popup frame. For a right-click menu already described as a `ContextMenu` subtree, call `retain_native_menu(menu_subtree.clone())` when the native window deploys it. Frames reference-count shared bindings, so releasing a row frame does not invalidate a popup that is still open. Call `release_frame` when the corresponding native element/menu is dropped.

Weak Sidebar callbacks, such as rename, archive, new thread, and regeneration, become inert when the Sidebar is released. Standalone source callbacks for Markdown, worktree creation, and MultiWorkspace menu operations preserve their independent lifetime. The latter still test the weak MultiWorkspace's availability. Popup-held workspace handles are released when the final frame disappears. Deferred menu dismissal and opening the worktree picker retain their distinct event turns.

## Behavioral details retained in V

The rebuild follows source candidate precedence: group main paths, legacy folder paths, open workspaces, and linked worktrees, with global thread/terminal deduplication. It merges live conversations by session, retains completion notifications while headers are collapsed, clears an active foreground thread's notification, hides empty drafts during pending activation, and tracks empty-to-refilled draft interaction time without changing MRU access time. Filtering considers header labels, titles, and worktree labels with native fuzzy positions. Thread/terminal merging is stable for equal display times.

MRU selection excludes empty drafts and closed groups without an available workspace. Preview updates the displayed thread without recording access. Confirmation records access and retains the workspace; dismissal restores the captured original thread or terminal and workspace. The construction-time preview is replayed only after subscriptions and the overlay are installed.

Renaming preserves suppression of the first programmatic edit, focus checks, empty-thread-title rules, live-panel dispatch before metadata fallback, and terminal title-clearing behavior. Serialized state retains the legacy width-300 rule, explicit user-width bit, `History` spelling, and `Archive` alias. Unknown serialized variants fail decoding behavior instead of silently applying a partial state.

## Validation

`sidebar_test.v` contains 25 focused regressions, including Arc allocation identity and retention after the original owner drops, a row retaining its native workspace after the Sidebar drops, expired Weak references, exact-once scope-exit native resource cleanup, explicit-shutdown idempotence, and completed-request cancellation disarming, and optional archive-capture cleanup. They cover canonical snapshot isolation and repeated option reads; collapsed completion notifications; empty draft hiding/refill; list splices; neighbor selection; failure cleanup that preserves a newer pending activation; reverse archive rollback; removal-failure unarchive timing; declined removal; detached archive lifetime; title regeneration database reloads; MRU preview/restoration; repeated captured callbacks and frame cleanup; two-turn worktree-picker dispatch; Unicode byte-offset adjustment; missing-adapter failure; hovered remote rows; window-owned popup lifetime; active-thread archival; and current menu ordering plus allocation cleanup on rendering failure.

The fixtures explicitly supply native results. They do not substitute fixture success in production. Run the test file directly with the pinned compiler via:

```sh
V_COMPILER=/path/to/v_ownership_serial bash scripts/test_sidebar.sh
```

The script compiles each `_test.v` as an executable with `-ownership -enable-globals -nocache -no-parallel` and runs it; it does not use the `v test` driver. Set `TMPDIR` and `VMODULES` to the prepared compiler environment. The module also builds as a native shared library with those ownership flags and `-shared`. Full application integration still requires the native host contracts above; these headless regressions do not draw a GPUI window or exercise real remote, database, model, or worktree services.
