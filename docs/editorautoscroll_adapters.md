# Editor autoscroll adapters

The strategies, navigation setting selection, anchor overrides, next-strategy cycle, viewport changes, margins and sticky-header accounting, horizontal selection fitting, large-selection cursor fallback, request locality, and notifications are translated directly.

The absent display-map and selection modules supply already-converted display points, sorted disjoint selections with their generation identifiers, pending selections, outline ranges containing the target, and per-column layout positions. Native scroll-manager calls are represented by recorded `ScrollEvent` values and the updated position. This boundary exposes the exact requested offsets and locality to a future GPUI integration; it does not fabricate platform scrolling. Source invariant: at least one selection exists when vertical autoscroll targets selections, and line/em heights are positive.

Owning editor buffers and layout arrays move. Read-only methods and layout slices borrow; scalar points, requests, strategies, and anchors remain copyable as in Rust.
