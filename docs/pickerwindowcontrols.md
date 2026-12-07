# Picker window controls ownership translation

The complete 49-entry function/declaration inventory is implemented. Rust's six zero-sized Side implementations are represented by one copyable `Side` value with a side tag and preview layout; each arm retains that side's precise geometry, movement, clamp sequence and default-reset behavior. The trait defaults, DragPreview, ResizeDrag start capture, native mouse blocking and picker double-click/drag callbacks are covered. Source comments are preserved in `source_comments.v`, including the original resize guide.

`ShapeService` is the explicit boundary to the sibling shape module's viewport-relative coordinate conversion, clamping and reset policies. Missing methods return errors. It receives every original input and is invoked in the original sequence; local resize math stays in this module. `PickerRuntime` reads current picker snapshots and commits resize/notify changes.

`ResizeHandle` retains an actual Arc-owned native picker lease, with concrete release on Drop. Drag snapshots and side values preserve Rust Copy behavior. The renderer registers the stored mouse-down, drag and click operations and uses the retained picker identity for runtime updates; the methods are executable and tested independently of GPUI. The host must provide ShapeService and native event registration before attaching this port to the editor.
