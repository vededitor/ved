# Recent project picker: rank 78

This module translates the production portion of
`crates/recent_projects/src/recent_projects.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Production ends at line 2424;
the following inline test module is excluded under `top 200.txt`'s policy.
The source contains **49 functions, 43 comments, 18 macros, 180 closures and
three derives**. Rust async closures are counted among those closures; there
are no separate `async { ... }` blocks in this file.

The translation is split into `types.v`, `picker.v`, `actions.v`, `render.v`,
`registration.v` and `native.v`. `source_comments.v` preserves the exact
comments and the comment map connects each comment to an explanation beside
the corresponding V implementation.

## Implemented decisions

The V code builds and orders the Current Folders, This Window and Recent
Projects sections. It excludes current workspaces, matching window-group
identities and paths already open on the same remote identity. It trims only
leading Unicode whitespace, requests at most 100 fuzzy matches per category,
and preserves original source order for empty queries. Selection skips
headers. After deletion it preserves scroll offset and chooses the nearest
entry in the same section before considering other selectable entries.

Open-folder construction retains disambiguation, active-repository selection,
longest matching repository selection and stable case-insensitive ordering.
Highlight calculations use UTF-8 byte offsets, including the offset into the
concatenated compact paths, with filename and whole-path highlights.

Confirmation, secondary confirmation, local/remote opening, current-window
replacement, group activation/movement/removal, folder removal, additions,
DB deletion and history updates have their source ordering and continuations
implemented in V. Deferred group activation first checks for a loaded group;
its fallback captures the current modal workspace when the deferred job runs.
A failed last-active lookup is logged before entering that fallback.

Global action registration, repeated OpenRecent selection cycling,
remote/dev-container routing, Windows-only WSL registration and path handling,
WSL settings deduplication and worktree-based dev-container suggestions are
represented. Default-open settings are read only by the source actions that
need them and at the corresponding capture time.

## Ownership and lifetime contracts

Build with an unmodified compiler using `-ownership`. `Host` and `Entity`
contain actual `sync.arc.Arc` owners. Cloning shares the allocation, rather
than manufacturing a numeric handle. `WeakEntity` owns a native weak lease;
the bridge must attach an entity identity and generation to that lease,
reject upgrades after destruction, and never revive a reused ID.

`RecentProjects`, `RecentProjectsDelegate`, `Task`, `PendingJob`, `Deferred`,
`GlobalDeferred`, `WslFolderJob`, `WslSettingsUpdate`, `Registration`,
`Binding` and the render plans are owning values. Query/layout predicates and
native calls borrow their inputs. Independent path, connection and match
snapshots use explicit clones. Render callbacks carry their actual path/key
payloads, focus owners and weak-workspace references.

`Task.drop()` cancels an unfinished receiver, releases the task ticket once,
releases the operation's captured entities and drops its host reference.
`detach()` transfers an owning `DetachedTask` to the executor. Until that
transfer succeeds, the original task remains cancellable. A failed detach
releases the attempted capture copy. An accepted detached payload belongs to
the executor until its work is complete.

Application and workspace registrations transfer an owning `Registration` to
the host. The host disposes it when unregistering the action/observer or when
its weak workspace has expired. It must not substitute a bare callback token
for the retained Host/WeakEntity fields.

## External primitives that need native adapters

`NativeApi` contains capture-free function pointers. Their environment is the
owned `HostCore`. Defaults return an explicit missing-adapter error, or panic
for a missing infallible primitive/resource release; they do not report
successful filesystem, DB, GUI or connection operations.

| Boundary | Required behavior |
| --- | --- |
| Entity and weak leases | Retain/release the actual GPUI object; native weak upgrade returns an acquired strong reference and checks generation. |
| Snapshots | Provide current Workspace/MultiWorkspace state, including the particular window identified by a deferred handle. Never return a different active window's state for `window_for_handle`. |
| Paths and groups | Supply lossless native path bytes, native OsStr byte length, lossy display text, exact external `PathExt::compact()` text, and PathList's source ordering. Connection identity and encoded options must preserve the external type completely. |
| String/path primitives | Supply exact `Path::starts_with`, `project::path_suffix`, disambiguation, Rust Unicode lowercase and `fuzzy_nucleo::match_strings` behavior. These primitives are dependencies outside the translated file. |
| DB operations | Implement recent-workspace query and group deletion; return typed replies. Deletion-then-reload and HistoryManager updates remain in V. |
| Workspace operations | Implement open paths, open workspace, open remote project, find/create group, move/remove group, activation and repository selection. `prompt_paths` is prompt-only; `prompt_and_open` calls the external workspace prompt-and-open helper. |
| Settings | Serialize `WslSettingsUpdate.apply` through the settings-file update mechanism, initializing the optional WSL connection list when absent. |
| UI | Create the picker, subscriptions and external sibling modals; install the owned recent-project modal, query the actual menu-handle focus/deployment state and realize render plans. |
| Executor | Queue owning jobs; invoke the V continuation after the current mutable entity update, without synchronous reentry. |

All borrowed arguments must be copied into native-owned storage if needed
after a call. The host may not retain a V reference to a request, temporary
snapshot, render input or mutable delegate.

`Operation.kind` selects the named external primitive, with its complete
owning request fields. It is not a request for the host to reimplement the
picker. In particular `find_or_create_group` calls the external MultiWorkspace
method using the captured modal workspace for `connect_with_modal`;
`create_new_window`, `window`, `visible_all` and prompt flags retain the
source options. `DetachedTask.error_title` and `prompt_errors` distinguish
logging from the source's “Failed to open project” prompt.

## Async and callback entry points

- `NativeApi.enqueue_pending` consumes a `PendingJob`. Call `PendingJob.run`
  after scheduling it; this waits for the native operation, performs V's
  delete-then-refresh sequence if needed and returns an owning `Completion`.
  Upgrade its weak picker on the UI thread and invoke
  `RecentProjects.apply_completion`, supplying the live scroll-to-end state.
  Expired targets are ignored.
- `defer_job` and `defer_global` consume their concrete deferred values and
  invoke their `run` methods on the next serialized application turn.
- `enqueue_wsl_folder` consumes a `WslFolderJob`; its V `run` method performs
  WSL-path detection, conversion, invalid-path prompting and modal routing.
- Action registrations dispatch their owned `GlobalAction` through
  `Registration.dispatch`. Workspace observers call `workspace_created`;
  project entry notifications call `worktree_updated` with owned updates.
- Dismiss/focus subscriptions invoke `on_picker_dismiss` and `on_focus_out`.
  Modal dismissal queries `on_before_dismiss`, which reads the actual menu
  handle state through `NativeApi.menu_state`.
- Retained UI buttons invoke `dispatch_binding` with their owned `Binding`.
  It preserves propagation/default prevention, captured keys and paths,
  primary/secondary confirmation and dismissal decisions.

## Render-plan contract

The renderer realizes GPUI primitives from the plans and retains the plans
for the life of their callbacks. Match rows are inset, sparse list items;
headers have an inset subheader, a full-width vertical container and a
separator/top margin after the first section. Row content uses full width,
minimum width zero and a 2.5-unit gap. The folder name row has a 1-unit gap;
branch labels are muted/truncated and the active check is small/accent.
Modal paths are small/muted labels. Folder, group and recent-row tooltips
use the corresponding title/meta strings; empty titles represent simple
path tooltips. Secondary actions occupy hover-only end slots: folder gap 1,
group gap 0.5 and recent gap one pixel. Icon buttons use small icons.

Modal footer plans use a horizontal, end-justified layout, padding 1.5,
gap 1 and the theme's variant top border. The Actions popover is anchored
BottomRight with a -2-pixel vertical offset and an Accent tinted selected
trigger, with the ToggleActionsMenu key binding in the retained focus
context. Its optional add-folder menu item is followed by a separator.
Popover footer plans use a vertical layout; each ButtonLike row is
full-width, gap 1 and space-between, with the exact local/remote bindings
stored in the plan. Disabled/hidden sections and callbacks are decided in V.

## Validation

The recorded toolchain is V commit
`4309b14acf57bfd2acbff8e1329acf11a3ee33f0`. No compiler files were changed.
The module is compiled with `-no-skip-unused` so unused declarations and
platform paths remain checked. The integration remains a translation with
explicit missing native services; these tests do not claim that a complete
Zed application or a live remote session has run.

```sh
python3 scripts/record_recent_projects_translation.py /path/to/pinned/zed
python3 scripts/audit_ranks_75_78_79.py /path/to/pinned/zed --module recentprojects
V_COMPILER=/path/to/v_ownership bash scripts/build_ranks_75_78_79.sh recentprojects
V_COMPILER=/path/to/v_ownership python3 scripts/check_recent_projects_ownership.py
```

The ownership script runs a positive control, rejects delegate/task/host/
callback moves and moving a borrowed callback at the intended lines, and
compiles and executes the behavioral tests directly as a `_test.v` program.
The full-module scalar callback diagnostic noted in the translation map is
handled with an ordinary `retain_id := id` copy; unique owners are never
converted into copyable IDs to evade the checker.
