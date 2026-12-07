# Picker rendering translation

This module translates all seven production functions and eleven comments in `crates/picker/src/render.rs`, lines 1–453, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 691). The exact function owners, source lines, and comment inventory are in `pickerrender_translation.json`. Logic comments also remain alongside the corresponding branches.

## Rendering and callbacks

Rendering produces a typed owned element tree that records every source-local container, child order, style, key context, scrollbar configuration, tooltip, resize control, and callback. Style tokens such as `h_9`, `px_2p5`, and `max_w_96` retain their GPUI names for the native renderer to apply. External editor, preview, header, footer, and list elements retain typed native payloads.

The outer container applies elevation only when the picker draws its own container. Clipping depends on whether a preview object exists, including a hidden preview. Results select the correct editor position, retain both empty-head placements, render headers only for positive match counts, render optional disabled empty-state text, and attach the exact twenty actions in source order. The multi-select toggle uses the picker's selection mode, owns its focus handle for tooltip rendering, and dispatches the window action through an executable weak-picker callback.

The documentation aside uses the pinned `ui::rems_from_px` conversion (`800 / 16` rems). Wide windows place it beside the selected item's measured bounds; it is absent until both picker and item bounds exist. Narrow windows render the aside above the results. Side, padding, elevation, font rem size, occlusion, maximum width, and clipping are preserved. The fixed base-rem helper was verified against `crates/ui/src/styles/units.rs` at the same source revision (blob `e5e22c4a4921c4299cd8d014911d88191d451e71`).

A right preview can render below when the geometry service reports clamping. Its backend still receives its stored preview layout, matching `Preview::render`. Preview borders, clipping differences, pane sizes, middle divider, and five outer resize handles follow the original branches. When dragging ends, the port computes a centered shape, persists it under the delegate name and requested layout, updates the shape, and then asks the preview to adjust. Active dragging and an already centered shape leave that sequence inactive.

## Ownership and adapter boundaries

`Element` owns a real Arc tree; its lifetime-bound `read['a]` view cannot outlive it. Child elements, native payloads, tooltip focus handles, and scrollbar list handles participate in recursive cleanup. Native handle resources call their release adapter exactly once. Action and click handlers hold weak picker owners. Canvas callbacks retain only the shared bounds cell, matching the source's shared cell capture. Delegate, editor, preview, aside, and host contexts are owned interfaces, avoiding untracked function-capture storage.

`PickerDelegate` supplies the source's external delegate methods. `RenderHost` supplies sibling shape calculations, rendered-layout decisions, existing picker action methods, native window/theme queries, external element rendering, tooltip construction, resize controls, and persistence. Optional custom editor/aside results use explicit presence-tagged owning records to preserve cleanup of their contexts. These adapters do not replace source-local branching or callback behavior. `MissingServices` provides compileable typed placeholders that report the missing service when invoked.

`Shape`, `Centered`, `PositionAndShape`, and `SizeBounds` preserve the field representations used by the pinned sibling shape module (blob `098e1de3d0b7d0356b93d54cda036bce1e725cb9`). Geometry formulas remain that sibling module's responsibility rather than being approximated here.

## Validation

Tests execute action, click, tooltip, canvas, preview-adjustment, and persistence callbacks. They verify editor and child ordering, custom and empty heads, positive/zero match branches, list and uniform-list scrollbars, documentation-aside placement and exact threshold, forced and hidden preview layouts, borders and clip rules, resize handle ordering, weak callback expiry, native release counts, and release of interface contexts after repeated frames. Imported controls include an intended-line use-after-move rejection and a positive cloned element with a borrowed view. The batch10 validator compiles every production function with unmodified V ownership mode and runs normal and ASAN/UBSAN tests and controls.

Source license: GPL-3.0-or-later.
