# Modal components

Translates rank 892, `crates/ui/src/components/modal.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 36 production functions and eight source comments are mapped; original comment tokens are retained in `source_comments.v`.

## Behavior and integration

The modal, header, row, footer, section, and section-header builders implement all selected-file layout decisions, child ordering, optional slots, dismissal action, default constructors, and string conversions. Modal sections remain owned, deferred values and use the theme supplied at final render. Headline insertion is unconditional when present, matching the implementation even if a caller supplied similar children. Empty footer slots still create their two wrapper elements, and sections retain their final flexible spacer.

`Node` is a complete owned rendering descriptor for the selected logic. Native GPUI rendering remains a typed `Renderer` boundary; `MissingRenderer` reports an error. Arbitrary external `AnyElement` values and scroll handles retain `Arc[NativeLease]` owners with mandatory final-release callbacks. A host drawing a native element consumes its descriptor, applies every style field, and tracks the retained scroll handle. The dismiss icon's `click` invokes the fallible `Host.dispatch_cancel` boundary. The host supplies density-dependent `DynamicSpacing` values through `Theme`; units are explicitly rems or pixels. Labels and icons retain their semantic color/size choices for native resolution.

## Ownership and validation

All six builders consume their receivers. Child arrays, optional slots, and strings move into the rendered tree. Native and scroll owners remain alive until the tree is released. Source `SharedString` conversions become independent owned V strings; no pointer into a temporary App or Window escapes. Tests exercise header insertion/dispatch, deferred section styling, scroll-owner retention and release, footer wrappers, section spacing, default constructors, and both string conversions. Imported fixtures provide a valid consuming build and an invalid second use of a moved modal. The batch validator records exact compiler identity and normal/sanitized gate results.
