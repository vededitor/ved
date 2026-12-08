# Tab switcher adapters and ownership

Rank 459 translates all 31 production functions from
`crates/tab_switcher/src/tab_switcher.rs` at revision
`1ee5d079e0c70319134f3579db345be210b808bb`, with the complete source comment inventory.

## State ownership and native entities

`TabSwitcher` owns a real `Arc[Core]` containing shared delegate and picker state.
A deferred all-pane query retains this core, so it can safely run after the
original caller releases its handle. Workspace observers and native picker
callbacks use `Weak[Core]`; original pane handles and boxed item handles retain
strong Arcs, while each tab's pane link stays weak. Core Drop clears its owned
state under the lock, explicitly releasing the delegate, item, pane and picker
owners. Native identity payloads have release callbacks for the final owner.

`Host.create_picker` receives the weak core, searchability flag and 28-rem width.
The native adapter invokes the translated picker delegate entry points, including
initial query update. It must preserve GPUI's deferred event model and avoid
reentrant state mutation while a core lock is held. Native workspace/item/project
snapshots preserve entity IDs, pane order and current item properties.
`toggle_modal` consumes an owning switcher. Settings parsing retains the source's
required-option assumptions.

## Local algorithms

The translation chooses the focused dock pane, captures all original active item
indices, handles modifier release, and implements local/global match construction.
Local matches use reverse activation-history indices with the source's overwrite
behavior. Global empty queries sort by descending optional recent-activation time,
then original item order; nonempty queries call the missing fuzzy matcher with
limit 10,000. Path deduplication occurs only for open-in-active-pane mode and keeps
the first sorted match; pathless items are retained.

Selection preserves the previous item or clamps the previous index, and initial
selection skips the active first item unless select-last is requested. Preview,
original-item restoration, close-all-by-single-file-path, current-pane membership
fallback, clone-on-split and move-item decisions are local. Clone completion keeps
a weak target pane and logs a dropped-pane error instead of retaining it.
Workspace item-removal events resynchronize selection with the active item, with
the same deferred global-query ordering as the source.

## External UI and sibling helpers

The native host supplies item tab details/content, fuzzy scoring, project entries,
git status summaries, diagnostic/icon helpers, picker focus, native item activation,
save-intent close, clone-on-split and item moving. The translated code computes
minimum diagnostic severity, error-only triangle filtering, selected/background
knockout color, and icon offsets. Tab content parameters preserve preview/detail,
full title length, selected styling and middle truncation.

`Node` trees describe row layout, sparse/inset selection, start icons, item indicators,
selected and hover close slots, tooltip context and mouse handlers. A close wrapper
uses right **mouse-up** plus stop-propagation to preserve the macOS control-click
behavior. Both close handlers dispatch through `activate_close` with the row index.
`render`'s metadata supplies TabSwitcher key context, modifier handling and the
CloseSelectedItem action. Native visual rendering and event wiring remain external.

## Verification

Eight behavior groups cover dock selection, registration/cycling, local history and
preview, deferred global sorting/deduplication, modifiers, confirm/cancel restoration,
clone/move/close choices, workspace events, icon rendering and retained-core release.
The final release test checks actual pane/item reference counts as well as weak
observer expiration. Imported positive and moved-match negative fixtures exercise
explicit clones and consumption. The full batch gate runs normal and ASAN/UBSAN
executables with current upstream `-ownership`; `detect_leaks=0` is supplemented by
these targeted ownership checks.
