# Performance profiler (#482)

The port preserves source selection, foreground/all-thread collection, per-thread incremental accumulation, a ten-second visible tail capped at 10,000 rows per thread, one-millisecond/self-timing filtering, stable k-way merge, 128-bit nanosecond arithmetic, remote clock extrapolation, 500ms polling, pause/resume cancellation, source-change reset, rendering fractions and labels, automatic scrolling, and JSON export shape. Location colors use Rust's zero-key SipHash-1-3 stream (string terminator followed by little-endian line/column u32 values).

`App` represents external settings/command-palette/window hooks. A UI host creates or activates the singleton profiler using `open_performance_profiler`/`activate_existing`; it draws `RenderedProfiler`, feeds monotonic clock values and completed timing snapshots, submits `RemoteRequest`s and delivers responses. Native dialogs and background file writes consume `export_data`'s owned JSON at the adapter boundary. Font/theme lookup and drawing are supplied by the host.

Display snapshots use actual `sync.arc.Arc[TimingList]`, so render closures can retain immutable snapshots. Poll jobs own atomic cancellation state; request copies share that state, and a dropped/replaced task invalidates outstanding responses. Source data and deltas are owned; queries borrow. No compiler modifications are used.
