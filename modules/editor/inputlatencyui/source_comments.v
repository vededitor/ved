// SPDX-License-Identifier: GPL-3.0-or-later
module inputlatencyui

// Original production commentary retained verbatim from the pinned Rust source.
// Rust source line 15
/// Opens a buffer showing the input-to-frame latency histogram for the current window.

// Rust source line 20
/// The data needed to format an input-latency report, captured synchronously

// Rust source line 21
/// by [`snapshot_input_latency_report`]. Formatting via

// Rust source line 22
/// [`format_input_latency_report`] is pure computation and can happen on a

// Rust source line 23
/// background thread.

// Rust source line 29
/// The collab username of the user whose machine produced the data.

// Rust source line 30
/// Set when the report will be placed in a buffer visible to other

// Rust source line 31
/// collaborators, so it's clear whose latency was measured.

// Rust source line 35
/// Captures the input-to-frame latency histogram for the given window, along

// Rust source line 36
/// with the previous report's baseline (tracked via a global on the `App`) for

// Rust source line 37
/// delta computation. Advances the baseline to this snapshot.

// Rust source line 61
/// Generates a formatted text report from a previously captured

// Rust source line 62
/// [`InputLatencyReportData`]. If the capture included a previous snapshot,

// Rust source line 63
/// includes a delta section showing changes since that report.

// Rust source line 76
/// Per-window state used for telemetry delta computation. Kept separate from

// Rust source line 77
/// `ReporterState` so the user-facing dump and the background telemetry flush

// Rust source line 78
/// maintain independent baselines.

// Rust source line 81
/// Keyed by window id. Each entry holds the cumulative snapshot at the time

// Rust source line 82
/// of the last telemetry flush, plus the wall-clock time of that flush.

// Rust source line 88
/// Nanosecond boundaries for the time-range buckets used in telemetry.

// Rust source line 89
/// These match the display distribution in format_report so the two stay in sync.

// Rust source line 98
/// Minimum number of frames that must be present in the delta window for the

// Rust source line 99
/// telemetry report to be sent. Avoids sending noise for windows that are

// Rust source line 100
/// mostly idle.

// Rust source line 103
/// Computes and sends a `input_latency_report` telemetry event for the given

// Rust source line 104
/// window if enough frames have been recorded since the last report.

// Rust source line 105
///

// Rust source line 106
/// Call this periodically (e.g. every five minutes) from a spawned task. A

// Rust source line 107
/// separate baseline snapshot is kept per window so user-facing histogram dumps

// Rust source line 108
/// and telemetry never share state.

// Rust source line 133
// First report for this window: the full cumulative histogram is the

// Rust source line 134
// delta from the empty starting state. We don't know how long the

// Rust source line 135
// window has been open, so record 0 to signal that this is the

// Rust source line 136
// initial accumulation period rather than a fixed-width window.

// Rust source line 151
// Frames over 100 ms, or with 4+ events, are implied by total_frames.

// Rust source line 165
// Kept alongside its split so queries over earlier measurement

// Rust source line 166
// versions don't need a special case.

// Rust source line 181
/// Per-window, per-refresh-interval baselines for frame-duration telemetry.

// Rust source line 182
/// Kept separate from the input-latency baselines so the two reports never

// Rust source line 183
/// share state.

// Rust source line 191
/// Minimum number of draws at one refresh interval since its last report for

// Rust source line 192
/// a frame-duration report to be sent. Avoids sending noise for windows that

// Rust source line 193
/// are mostly idle.

// Rust source line 196
/// Sends a `Frame Duration Report` telemetry event for each refresh interval

// Rust source line 197
/// the given window drew enough frames at since its last report, so every

// Rust source line 198
/// report describes frames on displays with one refresh rate.

// Rust source line 199
///

// Rust source line 200
/// Each report contains frame pacing (frames on time and late, missed

// Rust source line 201
/// refreshes, and work per frame as a percentage of the refresh interval), the

// Rust source line 202
/// same for frames that responded to input, and bucketed draw durations.

// Rust source line 203
/// Buckets rather than percentiles, so reports can be summed.

// Rust source line 204
///

// Rust source line 205
/// Call this periodically from a spawned task.

// Rust source line 226
// First report for this window and refresh interval: we don't know

// Rust source line 227
// how long it has been accumulating, so record 0 to signal that

// Rust source line 228
// this isn't a fixed-width window.

// Rust source line 294
// Work buckets are relative to the refresh interval, so frames on

// Rust source line 295
// displays with an unknown interval have none.

// Rust source line 331
/// Inserts bucket counts as `{prefix}_le_{bound}` properties, plus

// Rust source line 332
/// `{prefix}_gt_{last bound}` for the final, unbounded bucket.

// Rust source line 455
// Delta section: compare against the previous report's snapshot.
