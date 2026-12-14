# Data table example ownership translation

All seventeen source-local functions are translated, including random quote generation, exact field formatting, parity colors, the 24-column specification, 10,000-item generation, viewport row selection, scrollbar drag callbacks and desktop/WebAssembly entry flows. Every original production comment is retained in its implementation.

Rust Rc quote sharing becomes actual Arc sharing; rows retain the same Quote allocation, and row rendering consumes and releases its owner while copying display text into the rendering result. Explicit TableRow Drop ensures deterministic release across the rendering boundary. Scroll handles likewise retain an actual native owner across the table, render tree and scrollbar callbacks.

`ScrollHandle` and the owned TableView/RowView/Scrollbar descriptors are the typed GPUI integration boundaries. The host registers the source mouse-down/up/move operations against its live mutable DataTable entity. View snapshots retain the render-time bounds and content height, exactly as the captured Rust callbacks do. Application/AppContext adapters provide event-loop startup, fonts, native scroll creation, window creation and activation. MissingApplication and MissingScrollHandle make unavailable platform operations explicit.

The Random boundary permits deterministic behavior tests. SystemRandom uses V's standard random generator with the source ranges and probability. The source panic on invalid clamp ranges is retained; this port does not silently change the scrollbar algorithm for content shorter than its fixed thumb.
