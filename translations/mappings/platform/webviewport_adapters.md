# Browser viewport adapters

Rank 918 translates the complete viewport, safe-area, keyboard-hold and cleanup
logic in `crates/gpui_web/src/viewport.rs`. `DomApi` is the typed boundary for
DOM construction, CSSOM properties, document attachment, ResizeObserver,
geometry, browser clock, logging and canvas height. Missing DOM operations
return explicit errors or panic; they do not fabricate browser geometry.

`Snapshot` represents one synchronous browser sample. `update` samples again
after a canvas style mutation so it observes the updated rectangle. A backend
must sample the current root, canvas, visual viewport, safe-area probes and
`Date.now()` consistently. Its sampling error represents a missing document or
root. Cached `visible_bounds` and `insets` contain no live DOM references.

The viewport consumes an `arc.Arc[DomApi]`. That owner keeps the native browser
identity and callback environment alive through probe removal. The final Arc
owner invokes `release`; backends using process-lifetime DOM handles may use the
default no-op release. Callback functions must not capture borrowed stack data.
`Drop` removes all four probes and is idempotent; construction failures also
remove every probe already created. `HeldLayout` owns its CSS restoration
string. Geometry getters borrow the viewport, and height setters clone borrowed
strings to retain independent storage. Browser and CSS access remains external;
the translated state machine and coordinate arithmetic are local executable V.

Focused checks cover clipping and safe areas, pinch scale, hold/retake/release,
rotation, closing timeout, probe removal and partial construction failure.
