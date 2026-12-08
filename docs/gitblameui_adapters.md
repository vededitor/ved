# Git blame UI translation adapters

Rank 441 translates all 17 production functions in
`crates/git_ui/src/blame_ui.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source contains no production
comment tokens. Status-bar text comparison, gutter/inline/popover rendering,
context-menu target ordering, historical-buffer opening and editor deduplication
are implemented locally.

## Native and sibling services

The typed `Host` boundary represents missing GPUI/editor/workspace/project,
repository, Markdown and commit-tooltip services. Read adapters provide the
current settings, timestamp formatting, Unicode display width, the upstream
relative timestamp bound and short SHA length, avatar sizing/rendering, path
validation/display, and existing blame revision-target helpers. The translation
preserves the decisions around these services rather than inventing substitutes
for unrelated source modules. Native identities must use unique IDs for their
entity lifetime, and editor snapshots must preserve pane/item iteration order.

`Node` describes the complete layout, fonts, line heights, sizes, colors, selected
state, Markdown link refinement, scroll handles, context menus and event commands.
Native renderers interpret these descriptions. A `hover` context creates the
upstream `CommitTooltip::blame_entry` with its retained entry/details/tags and
repository/workspace handles; it is absent while a mouse context menu is open.
The popover's original commit-summary data remains in its node metadata, including
Unicode-trimmed first-line subject, timestamp, author and `has_parent = false`.
The native ContextMenu adapter supplies the source's no-op on-blur subscription.
Status item observation must invoke `update` when the observed editor changes.

## Historical revision opening

`open_buffer_blame_at_revision` schedules an owning `OpenRequest`. The native task
adapter executes `run_open` in the source's asynchronous window context and reports
errors through the captured weak workspace, as `detach_and_notify_err` does.
`prepare_open` resolves the weak workspace, language registry and worktree, builds
the display name, then attempts activation before any repository I/O. Missing
worktrees return the original `project has no worktrees` error.

Repository blame loading and language-buffer building are awaitable native-service
boundaries. The adapter must preserve their ordering and return their actual
errors. `complete_open` checks for an existing editor a second time, accounting for
another request that finishes while I/O is pending. A new editor uses a singleton
multi-buffer, read-only/non-serializable settings, static blame at the requested
revision, and activation in the current pane. Editor matching locally checks the
highlighted revision, singleton buffer, repository identity, GitBlob type and exact
repository path.

## Ownership and checks

Each rendered callback retains an explicit Arc context. Repository/editor handles
remain strong and workspace handles remain weak, matching the source. Status
subscriptions release through Drop; shared callback resource counts and final weak
expiration are tested. Historical-open requests have explicit cloning/moving APIs.
The native task adapter is responsible for marshalling window operations to the UI
context and retaining request owners while awaiting service results.

Tests cover status notification suppression, observation release, settings and
width calculations, avatar normalization, menu targets, popover timestamp/message
fallbacks, Unicode subject trimming, callbacks, both deduplication points, missing
worktrees and read-only editor creation. Imported positive and moved-request
negative fixtures test ownership. The batch gate runs normal and ASAN/UBSAN tests
with `detect_leaks=0`; explicit Arc/Weak assertions cover translated callback and
subscription lifetimes.
