# Manage profiles modal

Rank 317 translates all 18 production functions of
`crates/agent_ui/src/agent_configuration/manage_profiles_modal.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All five source comment tokens remain
beside their translated logic.

The port preserves built-in/custom classification and name sorting, all modal
modes and focus transitions, settings observation, creation and forking,
protected built-in deletion and default-profile reset, model resolution and
selection, favorite toggling, provider/feature filtering of built-in tools,
telemetry ordering, picker dismissal, and complete render plans for every mode.
`SettingsEdit.apply` implements the original settings-file closures locally,
including absent-agent/profiles handling and ordered removal.

`Host.settings` borrows the app-owned settings view, matching the Rust global
settings getter; native implementations must keep it live for the call and must
not mutate its storage while a returned borrow is in use. Source traversals use
indexed borrows, and rendering retrieves only cloned names when that is all it
needs. This also avoids demonstrated upstream cleanup omissions for copied
snapshot/loop aggregates. A lifecycle regression checks that profile owners
expire after each of eight construction/rendering stages.

`Host` specifies missing GPUI, settings, native workspace, editor, registry,
telemetry, FS and picker operations. Implementations must retain model callbacks
inside the native picker, subscribe to the indicated events and route them to
the live modal, and apply consumed `SettingsEdit` values to the actual settings
file. `ToolDescription.supported_providers` and `feature_enabled` must reflect
the pinned imported tool-support predicates. A missing native service has no
fabricated success implementation.

`Node` is an owned UI plan with exact child order, focus/navigation owners,
labels/icons, sparse inset rows, selected/disabled state, key bindings, spacing,
header boundaries, 34-rem modal width, elevation and actions. The native bridge
realizes this tree; each node action invokes `ManageProfilesModal.dispatch`.
Root mouse events invoke `mouse_down` and `mouse_down_outside`. The disabled
built-in delete row still has a keyboard action; the local deletion guard
preserves the original behavior. The missing header component remains a typed
header node rather than being approximated internally.

`ProfileId` uses a real `Arc[string]`; native FS, entities, registry and focus
handles use real shared native leases with a required final release callback.
Settings/picker subscriptions are unique `Drop` owners. Replacing a mode drops
its subscription and picker owners. Render plans retain cloned entity/focus
owners. Model-picker callbacks retain their own FS and profile owners and can
outlive the modal when the native picker is retained. `borrowed_text` carries an
explicit lifetime and cannot escape its ID owner.

Eight behavior groups cover settings and navigation, creation and cancellation,
provider/feature filters, model settings, absent sections and protected/default
profile deletion, action registration, and exact-once resource release. Two
ownership fixtures reject moved-ID reuse and a borrowed text escaping its owner;
the positive fixture exercises independent shared owners. Validation uses the
current unmodified upstream V compiler selected by the batch validator.
