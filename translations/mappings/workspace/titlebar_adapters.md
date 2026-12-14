# Title bar translation

This module translates rank 188, `crates/title_bar/src/title_bar.rs`, pinned at
`1ee5d079e0c70319134f3579db345be210b808bb`. Production lines 1–1471 contain 25
functions and 16 comment tokens. The source ledger and adjacent manifest
preserve every real source comment, including action macro documentation.
Trailing inline Rust tests are excluded from the production translation.

## Local implementation

The module implements initialization and observation routing, title-bar
visibility, native macOS visibility, layout action filtering and changes,
workspace action routing, title-bar construction, subscription replacement,
project sharing, sign-in continuation, and error notification/logging.

Repository logic remains local: prefer the visible worktree under the active
repository, select the longest matching repository path, count visible roots,
resolve delta clone identity with a lifetime-bound borrowed source path,
choose linked-worktree labels, strip `.git` from display names, and append the
relative visible-root path only when there is exactly one visible root.
Branch status icons retain the original conflict/modified/added/deleted
priority. Detached HEAD labels use the first eight Unicode scalar values.

The render functions produce owning typed element trees, including both
platform menu layouts, accessible-mode exceptions, project/branch visibility,
remote states and their icon/indicator colors, restricted mode, follow-host
controls, creation/loading labels, update/sign-in status, animated signing-in
labels, user avatars, organization/plan rows, and panel-layout submenus.
`MenuFactory.open` implements each source deferred menu closure. User/menu
snapshots are captured at render time, while AI enablement and layout are read
when the menu opens, matching the Rust closure boundary. `Action.execute`
contains all action bodies, including the fresh updater-status check on click.

`Element` is an explicit renderer boundary: a native UI adapter materializes
its hierarchy, styles, labels, icons, tooltip/action metadata, keyboard tab
indices, animation specification, selected/disabled/loading state, and menu
factories. A branch factory retains the workspace strongly, exactly as the
Rust closure does; other project factories retain its Weak handle. Imported
collaboration render methods are separate source files and are declared as
typed host operations instead of being reimplemented here.

## Ownership

Rust entities and `Arc<Client>` use actual `sync.arc.Arc[titlebar.Resource]`;
weak entities use `sync.arc.Weak[titlebar.Resource]`. All generic type arguments
are self-qualified. `Resource` owns a native token and releases it through
`Drop`; the token is never treated as a lifetime substitute. Owned model
snapshots carry their Arc handles, strings, and arrays. Rust borrows become
`&`/`mut` parameters. `DeltaIdentity['a].source_path` is an explicit `&'a string`
borrow tied to the provided `WorktreePaths`; its worktree name is separately
owned. No owning `shared` fields are used.

The title bar owns subscriptions and native widgets. Replacing its diagnostic
subscription releases the prior subscription. Render plans own only the Arc
and Weak capture clones needed for their callbacks. Successful temporary
Weak upgrades are explicitly released. Asynchronous jobs consume captures:
`SignInJob` owns its client Arc and workspace Weak; `NativeJob` owns the native
future plus the notification workspace when required. The host scheduler
owns each job through completion/cancellation, borrows it for `run`/`finish`,
and then destroys it. Native subscriptions route into borrowed live V state;
they must not retain temporary `&TitleBar`, `&Resource`, or snapshot pointers.

## Imported boundaries

`Host` exposes typed adapters for the GPUI event loop, entity lookup and update,
subscription/observation registration, native widgets/platform titlebar,
workspace/project/user/client snapshots, filesystem/settings tasks, path
semantics, imported git/delta name helpers, organization changes, collaboration,
URLs, notifications, and telemetry-independent action dispatch. Every absent
adapter panics with the named imported operation. No adapter fabricates a
successful result.

`observe` routes global settings to `update_layout_action_filter`, new workspace
events to `on_workspace_created`, visibility/bounds observations to
`apply_title_bar_visibility`, and the constructor observations to `on_observed`.
Native `update_titlebar_action` performs only the imported Entity update;
it calls local `on_registered_action`. Native `set_titlebar` takes ownership
of the fully constructed V `TitleBar`. The platform constructor applies the
source's `without_system_window_tabs` and optional multi-workspace settings.
The native application-menu operation receives the action, including the
original `OpenApplicationMenu` action payload when routed by the host.

Snapshot adapters preserve visible-worktree and repository enumeration order,
path style, native `OsStr` path length, repository branch/status values, current
user/organization ordering and plan values, remote connection state, and
native project-group identity strings. Paths are encoded losslessly and all
platform-specific component checks remain typed native operations. Plan labels
are opaque canonical identifiers rendered by the imported `PlanChip` widget.
The layout enum records Editor/Agent/Custom category; this file creates only
Editor(None) and Agent(None), and category matching ignores custom payloads.

Validation is recorded with the actual unmodified ownership compiler revision
in `titlebar_translation.json`. Focused fixtures exercise the algorithms,
render branches, deferred actions, and capture release without claiming a
complete native Zed UI backend.
