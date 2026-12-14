# Mouse context menu adapters

Port of rank 717, pinned source `crates/editor/src/mouse_context_menu.rs`.

`menu.v` contains both menu positioning variants, the source's pinning offsets, focus restoration, selection-change dismissal, default menu order, every action gate/disabled flag and the complete deployment branch logic. Selection ranges include both disjoint and pending selections and use the source's half-open membership test. The cursor moves only outside the current selection, and the snapshot is refreshed after it moves.

`Runtime` is the missing editor/GPUI boundary. It supplies native display snapshots, stable source anchors and pixel positions, focus state, custom menus, context-menu rendering, subscriptions and cursor mutation. Snapshot booleans are results of the corresponding sibling capabilities/settings/language/repository queries; `reveal_label` is the platform file-manager action label. Action strings are typed command descriptors for the host dispatcher, including the exact ToggleCodeActions arguments. A host must interpret these descriptors as the corresponding native editor actions.

Every menu and subscription uses a real `sync.arc.Arc[Lease]` with a mandatory final release callback. `focus_menu_after_two_frames` consumes a retained menu owner and schedules the exact two-frame focus delay from the source. Subscription leases retain registrations until dismissed or dropped, and callbacks route through the supplied `dismiss` and `on_selection_changed` entry points. No callback captures a temporary editor pointer.

Absent/present owned menus and custom resources use zero-or-one element arrays. This keeps ownership explicit while avoiding a current V cleanup defect for nested optional owning aggregates. Escaping branch values are cloned at the native snapshot/retention boundary; clones retain the same native Arc owners, and ordinary inspection borrows. The adapter must return no more than one value. Context-menu contents are independent owned presentation snapshots for the native renderer.

Behavior tests cover exact pinning offsets and missing coordinates, deferred focus/subscriptions, local versus remote selection events, default action ordering/conditions, editor/project gates, half-open selection behavior, custom menus and focus restoration. Imported ownership fixtures reject reuse of moved native owners and accept an explicit retained clone. The module is a compilable local port; a live GPUI renderer and native editor implementation are still required for UI integration.
