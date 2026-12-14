# Hang telemetry translation

This module translates all fifteen production functions in `crates/hang_telemetry/src/hang_telemetry.rs` at the recorded source revision. Inline Rust tests are excluded; the production ranges and original comment inventory are recorded in the translation map. Logic comments also accompany the relevant V code.

## Preserved behavior

The monitor uses the source's release/debug/platform thresholds, 60 Hz fallback frame budget, one-second polling interval, and thirty-minute send interval. Telemetry flushes only after strictly more than thirty minutes or on an explicit flush, including empty observation windows. Each poll contributes raw foreground events to totals before serialization, passes nonempty serialized batches to its observer, then moves incidents into its reporter and accumulates active time.

The existing `hangdetector` and `gpuijournal` ports supply real incident conversion and foreground timing types. Conversion passes the startup anchor, first-presentation timestamp, and eight-contributor limit. Per-event storage keeps the ten largest incidents, but counts and histogram buckets include every incident. Floating-point stall values follow Rust's nonnegative maximum, ceiling, saturating u64 conversion, and total ordering, including NaNs and signed zero. V's stable `sort_with_compare` preserves equal-duration insertion order.

Contributor totals deduplicate incident counts per name while adding every contributing duration. Views use self time. The reporter tracks at most 512 distinct names, keeps the twenty largest totals, counts each untracked occurrence, and rounds retained totals to three decimal places. The retained totals are rounded before discarded records are removed because V ownership tracking does not permit a second traversal after an explicit move from that array; this produces identical returned values. All batch state resets after extraction. Serialization emits the original event name, all trigger counts, active counts, backward-compatible total count, all nine stall buckets, measurement version, and contributor fields. Contributor totals are built directly as JSON values to preserve the full unsigned incident count. Nonfinite durations become JSON null without discarding the contributor. Serialization failures log through the typed hook and produce JSON null without dropping other properties.

## Boundaries and ownership

Durations and monotonic timestamps use unsigned nanoseconds, matching the existing journal/detector ports. A `Clock` interface represents `Instant::now`; the default uses V's monotonic clock. `Reporter` accepts timestamps explicitly for deterministic testing. Build debug behavior maps to V's `-g`/debug compile setting. The fallback frame budget is the pinned GPUI constant, 16,666,667 ns.

`MonitorHost.start_monitor` is the missing `App.start_hang_monitor` boundary. It consumes the telemetry callback object. `MissingMonitorHost` releases that object and returns an explicit unavailable error. Event sinks and incident observers are owned interfaces; they may retain native resources through their own Drop implementations. The observer receives a borrowed incident slice, while the sink takes ownership of each event. The builder consumes its original telemetry and releases any replaced observer.

`SerializationHost` wraps the missing serde/log integration while its defaults perform actual JSON conversion. No network or telemetry delivery is performed by this module's tests. Tests use real Arc and Atomic owners to verify that monitor disposal releases the callback, sink, observer, and clock ownership. An exact-line negative fixture proves that adding an incident consumes it; an imported positive fixture proves repeated mutable reporter use remains valid.
