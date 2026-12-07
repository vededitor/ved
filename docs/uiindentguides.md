# Indent guides translation

This module translates all 15 production functions and 35 production comments in `crates/ui/src/components/indent_guides.rs`, lines 1–495, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 616). Inline Rust tests are outside the production inventory. The exact function and comment inventory is in `uiindentguides_translation.json`; logic comments are also preserved beside their implementations.

## Behavior

`compute_indent_guides` preserves the stack algorithm, guide emission order, row offsets, empty input, skipped trailing row, and continuation detection. The uniform-list adapter requests one extra row only when more items exist; sticky decoration starts at row zero. Both retain the source's unused scroll-offset parameters.

Default rendering scales the guide coordinates by indentation and row height, applies the optional left offset, and translates them into the outer bounds. A custom renderer receives the source layouts and dimensions, owns its positioning, and has both drawing and optional hitbox bounds translated. The element preserves default layout, static versus interactive prepaint, native pixel snapping, active/hover/default color priority, pointer cursors, and registration order.

Mouse-down handlers execute only for a left-button bubble event. They choose the first hovered hitbox, invoke the callback, stop propagation, then prevent the default action. Mouse-move handlers notify only in capture phase when hover identity changes. As in the source, painting remembers the last hovered hitbox while event lookup chooses the first; overlapping hitboxes retain that behavior.

## Ownership and external adapters

Builders consume `IndentGuides`. Rust `Rc` ownership is represented by real V `sync.arc.Arc` owners for rendered guides, hitboxes, and click callbacks. The stronger atomic counter does not change the source's UI-thread execution contract. Generic entity callbacks retain the `Entity[T]` owner and execute against its state through a serialized application-thread adapter. Callbacks are owned V interfaces with concrete contexts, so their fields participate in recursive cleanup. Registered mouse handlers own the data they need after the render element and prepaint state leave scope. The `guides['a]` accessor returns a borrowed view tied to the element.

`WindowApi` is the explicit missing-GPUI boundary: layout allocation, hitbox insertion and live hit testing, current view, pixel snapping, painting, cursor selection, event registration, propagation/default control, and notification. A real host owns registered handlers until registration expires. `MissingWindowServices` supplies typed placeholders that fail clearly if invoked. Default geometry and the stack algorithm run without these native services; no placeholder replaces source-local branching or event behavior.

## Validation

Behavior tests cover exact layouts and ordering, trailing continuation, native call order, translation and custom hitboxes, generic entity mutation, active/hover color selection, event phases, overlapping hitboxes, callback order, native handler retention, and final shared-owner release. Imported fixtures include a use-after-move rejection on the intended builder line and a positive lifetime-bound guide view. The batch10 validator compiles all production functions with unmodified upstream V ownership mode and runs normal plus ASAN/UBSAN behavior and positive-control executables.

Source license: GPL-3.0-or-later, as declared by the source crate.
