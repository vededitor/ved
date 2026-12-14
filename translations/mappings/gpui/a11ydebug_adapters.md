# Accessibility tree debugging

Translates rank 894, `crates/gpui/src/window/a11y/debug.rs`, at revision `1ee5d079e0c70319134f3579db345be210b808bb`. All five production functions and 35 original comment tokens are mapped and preserved.

`capture` clones the full supplied tree, records both focus IDs, increments the frame counter, and snapshots title, node count, tab stops, viewport, scale, and the capture timestamp. Repeated dumps do not refresh the timestamp or counter. `capture_node_info` snapshots provenance in non-production builds. JSON generation preserves all selected-file fields, omits absent optional properties, omits false synthetic provenance, uses decimal fallbacks for unknown child IDs, leaves unknown root/focus IDs null, probes actions in discriminant order until the first absent variant, and generates bijective base-26 ephemeral names. Duplicate IDs preserve the source's last-map-write behavior. Nonfinite numbers become JSON null as in Serde JSON values.

## External contracts

`Node` is a complete typed snapshot of every AccessKit property read by this source. The AccessKit adapter supplies the exact debug names for role, toggled, and orientation enum values. `ActionCatalog.action_name` corresponds to `Action::n` plus its debug formatting; `ActionNames` provides an ordered catalog implementation without hard-coding a version-dependent action list. Unknown supported-action discriminants are ignored after the catalog ends, matching the source loop.

`Clock.now_rfc3339_millis` supplies the native local wall-clock timestamp with millisecond precision and a numeric UTC offset. `CallbackClock` accepts a mandatory provider rather than silently substituting a different timezone or clock. The native host calls capture once per transmitted accessibility frame. The previously translated `windowa11y` module can bridge its tree into these richer snapshots; it is not imported because its narrow existing node type lacks several properties this source reads.

The module uses V `json2` for valid JSON values and two-space pretty output. The source's serialization error fallback is unreachable for this constructed string-keyed JSON value tree; V's encoder is nonfallible. The JSON shape, omissions, scalar values, and snapshot semantics are local implementation, not delegated formatting placeholders.

## Ownership and tests

Capture borrows the caller's tree and optional title and makes independent snapshots. Serialization borrows snapshots, ID maps, provenance, and the action catalog, returning an independently owned string. Static Rust provenance strings become owned V snapshot strings. Tests cover all 26 node-property groups, ordered action probing, unknown references, absent/default fields, frame advancement, source mutation after capture, debug provenance retention, nonfinite numbers, and base-26 boundaries. Positive and moved-owner fixtures exercise imported ownership contracts; the batch validator records normal and sanitizer results with the exact compiler revision.
