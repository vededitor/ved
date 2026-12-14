# Vim core translation

## Source and completeness

This module translates `crates/vim/src/vim.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, source blob
`6fa6cdc86f79469486ce63a42ac2f76b161d6e8c` (rank 116).
The translation map covers all **58 production functions**, including the settings
conversion implementations at the end of the file. `source_comments.v` preserves
all **151 production comments**, with their Rust source lines. The files use the
source's GPL-3.0-or-later license.

The local implementation includes the 16 workspace action closures, 51 core editor
actions, four insert actions, 11 sibling registration calls, activation/deactivation and
settings observation, input and event handling, counts and recording, mode
transitions, transaction grouping and undo, selection adjustment, focus handling,
key contexts and editor configuration, and all four Helix jump behaviors. The
Vim/Helix mode and operator projections retain the sibling Rust type semantics.

## Insert actions

The rank 1031 port of `crates/vim/src/insert.rs` registers its four actions
directly on the editor. Hosts should no longer register a separate insert module.

For `buffer_character_at`, clip the requested buffer point to the left in
the supplied snapshot and return the next Unicode scalar in `PointReply.character`.
Return `none` at EOF. The insert handler skips newlines and sends the editor
one `insert_characters` request. Apply its insertions together as zero-width
edits at the original buffer points, preserving the snapshot coordinates.

On insert exit, `dismiss_menus_and_popups` carries the source's false flag.
A counted insert sends the sibling replay handler `repeat_insert` with the
consumed count and the from-insert flag set. Replay dispatches `NormalBefore`
with `dot_replaying` set so the final exit does not schedule another repeat.

## Ownership and entity lifetime

`Vim` and `Globals` are owned mutable state. `SharedVim` uses a real
`sync.arc.Arc[VimCell]`; callback bindings hold `WeakVim` and upgrade it only while
executing. `Vim` holds a weak editor handle. The editor addon retains its strong
Vim entity, while the entity owns its event and action subscriptions. Dropping
the entity releases the subscriptions even if the native editor keeps expired
weak action bindings. This represents Rust `Entity`, `WeakEntity`, release
subscriptions and detached observer captures without a synthetic ownership token.

GPUI serializes entity updates on its UI thread. The V bridge preserves that
contract with an explicit non-reentrant update guard. Its narrowly scoped unsafe
Arc mutation is private to the entity wrapper; applications must deliver native
callbacks on the UI thread and must not call back into the same entity while its
update is active. The public API does not export a mutable reference into the
shared entity.

`Handle`, `Snapshot`, `SharedText`, settings observers, addons and callback captures
have concrete owners and destructors. Native resource destruction calls the
provided release callback and then destroys its actual owned state. Arc and weak
fields are released directly with `.drop()`. Resolved settings and optional
settings content have concrete destructors for their actual digraph maps. The
optional-copy helper borrows `&?T` so copying a retained value does not also
create an unconsumed implicit caller-side clone. Requests passed to a native adapter
are owned for the duration of the call, while callbacks borrow them. A request
that reaches an expired editor still releases its captured action/resources.
Void editor/sibling calls bind and destroy their returned `Reply` explicitly,
including any native leases attached to the result; scalar-only queries also
drop their owning replies. The same rule releases ignored popped operators.
This avoids current V dropping a `Result` expression without destroying its
owned payload. A regression attaches a real owned native lease to every reply
and checks immediate 9-of-9 release for the settings-sync calls, plus exact
release across editor/sibling calls, scalar projections and early returns.
Borrowed snapshot data, native resources, text and addon projections use explicit
apostrophe lifetimes. `Result<Option<T>>` uses owned zero-or-one containers because
V does not support a combined `!?T` return type.

## Missing external modules and native services

The module compiles independently. It does not claim that the entire editor,
GPUI application, buffer model or sibling Vim subsystems are already ported.
These services are supplied through typed `Host` callbacks:

| Adapter | Required behavior |
| --- | --- |
| `editor` | GPUI registration, subscription ownership, editor settings and selection transactions, workspace/pane queries, font metrics, action dispatch, overlays, prediction/paste and deferred execution. |
| `snapshot` | An owned immutable snapshot with display selections, buffer-point selections, anchor selections and pending selections, including the source's newest/oldest/first ordering. |
| `point` | Native buffer/display conversion, anchor comparison and creation, clipping, movement and previous-line-boundary conversion. The local Vim functions select which primitive is required and compute the source's conditional changes. |
| `sibling` | Calls into other Vim source files: motion, replacement, digraph/literal input, surrounds, registers and marks, command cancellation, visual bookkeeping, change lists, replay and search submission. The request retains every locally selected payload; the callback may update the supplied Vim/global state. |
| `allocate_vim_id` | The native entity allocator; it must provide the entity identity used by focus and listener logic. |

Every required callback defaults to an explicit `adapter unavailable` error.
The injected `notify` callback is optional; the default error logger writes to
stderr. Default callbacks never pretend that a missing editor operation succeeded.
Native operations that were infallible in GPUI expose an error channel in this
standalone module so an unavailable dependency is visible to the caller.

`observe_new_editors` receives the local `register` callback through
`Request.editor_registration`; `observe_new_workspaces` receives
`register_workspace`. Workspace registration carries executable
`WorkspaceBinding` values. Editor registration carries executable weak
`ActionBinding` values. Deferred requests carry `DeferredBinding.run`; native
schedulers retain and invoke them after the current update. Settings observers
similarly retain and invoke `SettingsObserver.settings_changed`.

`ModeSettingsEdit.apply` implements the asynchronous settings-file closure
locally: it flips the chosen current global mode and clears the other setting
only when that file option exists. The native settings-file adapter supplies the
current document when it applies that edit. `open_bundled_keymap` asks the settings
module for its bundled Vim keymap and emits the requested title/language.

The native action boundary performs GPUI/Serde action decoding and schema
registration, including the source's action-specific unknown-field policy.
`Action` preserves the typed scalar/optional payloads and an optional native
owner for an external action. `ObjectTarget` and `SurroundTarget` retain encoded
payloads for the corresponding sibling types; the native sibling bridge decodes
them, and the selection-surround variant is identified as `selection`. The
navigation overlay bridge reserves `vim.helix_jump` as the identity corresponding
to Rust's private `HelixJumpNavigationOverlay` type.

## Validation

Validation uses the unmodified V 0.5.2 compiler at revision
`23293ee891d89a0355bf73c5c7255b38773e0be7`. The shared batch driver records the exact module
fingerprint, all-declaration native build, sanitizer behavior execution and marked
ownership diagnostics. The source audit compares the map and comment ledger to
the pinned Rust source independently of compilation.

**17 behavior groups** allocate an actual native fixture state behind an owned runtime
handle. They execute all local state transitions against an injected editor and
count the creation and final release of editor, workspace, pane, subscription,
command and replayer resources. They also assert Arc sharing for owned settings,
weak callback expiry, request capture destruction on missing-editor returns,
selection transaction completion on errors, count overflow and deferred ordering.
Sanitizer runs use AddressSanitizer and UndefinedBehaviorSanitizer; global leak
reporting is disabled because standard-library ownership mode does not reclaim
all standard-library allocations. Explicit native/Arc release assertions cover
the resource lifetimes translated by this module.

The negative ownership fixtures must reject a moved request and an escaped
snapshot-data reference at their marked statements. The positive fixture runs
natively with sanitizers, retaining and releasing cloned native handles, weak
handles, shared text and borrowed snapshot data.
