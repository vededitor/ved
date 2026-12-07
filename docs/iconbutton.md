# Icon button ownership translation

The complete production source at rank 702 is implemented, including all fluent builders, accessibility delegates, selection/disabled/style color precedence, alpha and hover filtering, square sizing, indicator wrapping and all component preview groups.

The existing `buttonlike` module supplies event dispatch, right-click synthesis, accessibility, tooltip callbacks, focus retention and styling. `RenderedButton` holds that native-ready node plus the exact icon/indicator description and debug selector; a host renderer must insert the icon as its child. `Renderer` is the typed missing GPUI boundary and `MissingRenderer` reports its absence. `IconMetrics` supplies window-dependent square sizes; `FixedIconMetrics` is a deterministic sample adapter.

Builder receivers consume ownership. `id()` returns an explicit `&'a ElementId` borrowing the builder. Focus handles clone the same Arc allocation; callbacks and nodes retain and drop their native leases. The source function/comment inventory is recorded in `iconbutton_translation.json`.
