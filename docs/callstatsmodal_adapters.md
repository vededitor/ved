# Call diagnostics modal

The twenty source functions are translated, including subscription rewiring,
room event handling, dismissal/focus, report construction and serialization,
clipboard/save routing, quality/metric thresholds, saturating audio counters,
duration formatting, stable issue sorting, history summaries and row rendering.
Reports include the complete sibling diagnostics DTO schema and omit participant
names, matching its serde skip attribute. JSON encoding uses current upstream
V's `json2` module. Native duration adapters supply elapsed/input-lag integer
milliseconds; their transport representation is `u64`.

`Services` is the missing GPUI action/focus/subscription, clipboard and filesystem
boundary. All owners have a required release callback; subscription replacement
releases its retained `Arc`. `Context` and history use real shared owners, and
read methods borrow them. Rendered text and exported report snapshots own their
strings and arrays. Save/serialization task values own captured reports so the
native executor and file dialog can finish after the render turn. Native code
connects the save prompt response to `SaveTask.complete`; cancellation performs
no write. The missing adapter fails explicitly and does not claim native UI or
network diagnostics collection is implemented here.
