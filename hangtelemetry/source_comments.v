module hangtelemetry

// Original source comment inventory. Logic comments are also colocated.
// Rust line 1
//! Turns GPUI foreground hang incidents into batched "Hang Incidents" telemetry.
// Rust line 2
//!
// Rust line 3
//! [`HangTelemetry`] consumes the polls of GPUI's hang monitor
// Rust line 4
//! ([`gpui::App::start_hang_monitor`]), serializes each incident, and batches
// Rust line 5
//! incidents into periodic telemetry events. Applications own delivery by
// Rust line 6
//! supplying a sink for the resulting [`FlexibleEvent`]s, so every GPUI app
// Rust line 7
//! that uses this crate reports hangs with the same thresholds and wire
// Rust line 8
//! schema.
// Rust line 27
/// Cap on incidents per telemetry event. When more accrue between sends, the
// Rust line 28
/// ones with the largest stalls are kept and the incident counts still cover
// Rust line 29
/// them all.
// Rust line 32
/// Cap on the contributors summed across every incident in an event, kept by
// Rust line 33
/// total duration, so frequent causes show up even when no single incident
// Rust line 34
/// they're in is among the largest.
// Rust line 37
/// Cap on the distinct contributors tracked between sends, bounding memory
// Rust line 38
/// for sessions with many distinct slow tasks.
// Rust line 41
// A long interval keeps hang telemetry a small fraction of event volume even
// Rust line 42
// for pathologically hang-prone sessions; the on-quit flush covers short ones.
// Rust line 47
/// Upper bounds, in milliseconds, of the stall buckets each event reports.
// Rust line 48
/// Each bucket counts stalls up to and including its bound; a final bucket
// Rust line 49
/// counts longer ones.
// Rust line 52
/// Counts per [`STALL_BUCKETS_MS`] bucket, plus the final unbounded one.
// Rust line 55
/// Duration at which a single piece of foreground work counts as a hang.
// Rust line 59
// Windows debug builds are especially slow.
// Rust line 65
// Will be lowered over time or turned into a setting.
// Rust line 70
/// Duration at which a single piece of foreground work counts as blocking
// Rust line 71
/// work when no frame's work was measured (see [`HangTrigger::BlockingWork`]).
// Rust line 74
// Unoptimized builds routinely spend more than a release frame budget
// Rust line 75
// on ordinary work; keep dev builds from reporting constantly.
// Rust line 78
// Long enough to delay a frame even at 60 Hz.
// Rust line 83
/// The monitor configuration every app using this crate reports with.
// Rust line 92
/// Serializes and batches hang incidents into "Hang Incidents" events.
// Rust line 93
///
// Rust line 94
/// Every 30 minutes, and when the app quits, the current batch is passed to
// Rust line 95
/// the event sink, including empty batches, whose `report_window_seconds`
// Rust line 96
/// still counts toward observed time.
// Rust line 105
/// Creates telemetry that reports incident timestamps relative to
// Rust line 106
/// `startup` and delivers events through `send_event`, which is called on
// Rust line 107
/// the monitor thread and must not block.
// Rust line 117
/// Also passes each poll's serialized incidents to `observer` on the
// Rust line 118
/// monitor thread, e.g. to attach recent hangs to feedback reports.
// Rust line 127
/// Starts `cx`'s hang monitor with [`monitor_config`], reporting its
// Rust line 128
/// polls through this telemetry.
// Rust line 129
///
// Rust line 130
/// # Errors
// Rust line 131
///
// Rust line 132
/// See [`App::start_hang_monitor`].
// Rust line 177
/// Every incident's stall, bucketed by [`STALL_BUCKETS_MS`]; `pending`
// Rust line 178
/// keeps only the largest incidents.
// Rust line 181
/// See [`gpui::profiler::hang::HangDetector::take_active_time`].
// Rust line 187
/// Incidents and those during active use, by trigger.
// Rust line 190
/// One contributor's share of every incident since the last send.
// Rust line 193
/// See [`contributor_name`].
// Rust line 195
/// Incidents it contributed to.
// Rust line 197
/// Its total duration across those incidents, in milliseconds. Nested
// Rust line 198
/// work, such as a draw inside an input dispatch, counts toward both,
// Rust line 199
/// except that views count only their own work, excluding nested views.
// Rust line 203
/// What a contributor was, without timing: the action's name, where the task
// Rust line 204
/// was spawned, or the kind of input or frame work.
// Rust line 316
/// Reported as `total_incidents`, `{trigger}_incidents`, and
// Rust line 317
/// `active_{trigger}_incidents` (those during active use).
// Rust line 322
/// Of `report_window_seconds`, how long the user was actively using the
// Rust line 323
/// app (within a minute of a key press, click, or scroll), for rates such
// Rust line 324
/// as hangs per active hour.
// Rust line 326
/// Contributors summed across every incident, not only the reported ones,
// Rust line 327
/// longest total first.
// Rust line 329
/// Contributors left out of `contributor_totals` by its cap, or untracked.
// Rust line 371
// Predates the split by trigger; existing queries key on it.
