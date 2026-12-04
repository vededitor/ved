// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

// Indexed production-comment ledger from the pinned Rust source.

// source-comment:1
//! Profiling utilities for task, frame, and thread performance tracking.

// source-comment:107
/// A task timing with a duration of zero. Any task will replace this in history.

// source-comment:140
/// Convert upgraded per-thread timings into their structured format.

// source-comment:153
// +1 for running task

// source-comment:228
/// Serializable variant of [`core::panic::Location`]

// source-comment:231
/// Name of the source file

// source-comment:233
/// Line in the source file

// source-comment:235
/// Column in the source file

// source-comment:249
/// Serializable variant of [`TaskTiming`]

// source-comment:252
/// Location of the timing

// source-comment:254
/// Time at which the measurement was reported in nanoseconds

// source-comment:256
/// Duration of the measurement in nanoseconds

// source-comment:261
/// Convert an array of [`TaskTiming`] into their serializable format

// source-comment:262
///

// source-comment:263
/// # Params

// source-comment:264
///

// source-comment:265
/// `anchor` - [`Instant`] that should be earlier than all timings to use as base anchor

// source-comment:283
/// `anchor` - [`Instant`] that should be earlier than all timings to use as base anchor

// source-comment:295
/// Serializable variant of [`ThreadTaskTimings`]

// source-comment:298
/// Thread name

// source-comment:300
/// Hash of the thread id

// source-comment:302
/// Timing records for this thread

// source-comment:307
/// Convert [`ThreadTaskTimings`] into their serializable format

// source-comment:308
///

// source-comment:309
/// # Params

// source-comment:310
///

// source-comment:311
/// `anchor` - [`Instant`] that should be earlier than all timings to use as base anchor

// source-comment:330
/// Hashed thread id

// source-comment:332
/// Thread name, if known

// source-comment:334
/// New timings since the last call. If the circular buffer wrapped around

// source-comment:335
/// since the previous poll, some entries may have been lost.

// source-comment:339
/// Tracks which timing events have already been seen so that callers can request only unseen events.

// source-comment:374
// Cursor fell behind the buffer — some entries were evicted.

// source-comment:375
// Return everything still in the buffer.

// source-comment:406
// Allow 16MiB of task timing entries.

// source-comment:407
// VecDeque grows by doubling its capacity when full, so keep this a power of 2 to avoid wasting

// source-comment:408
// memory.

// source-comment:460
// Do not track polls that are not problematic

// source-comment:461
// this keeps more calls on the fast path

// source-comment:475
// most tasks are not the worst, optimize for that

// source-comment:496
// most tasks are not the worst, optimize for that

// source-comment:518
/// Upgrades all live per-thread timing handles, holding the global registry

// source-comment:519
/// lock only for the duration of the upgrades.

// source-comment:520
///

// source-comment:521
/// The upgraded `Arc`s must never be dropped while `GLOBAL_THREAD_TIMINGS` is

// source-comment:522
/// locked: dropping the last strong reference runs [`ThreadTimings::drop`],

// source-comment:523
/// which locks `GLOBAL_THREAD_TIMINGS` again and would deadlock the

// source-comment:524
/// non-reentrant spinlock. A thread exiting concurrently can hand off its last

// source-comment:525
/// reference to us at any time, so callers of this function process (lock,

// source-comment:526
/// read, drop) the returned handles only after the global lock is released.

// source-comment:616
// optimize for when the profiling is off

// source-comment:628
// Running tasks are included in the reliability trace, which is written

// source-comment:629
// whenever the foreground executor makes no progress for > n seconds

// source-comment:702
/// Enables or disables profiler trace collection at runtime.

// source-comment:703
///

// source-comment:704
/// When transitioning from enabled to disabled, `add_task_timing` becomes

// source-comment:705
/// cheaper since only cheap statistics are gathered. The existing per-thread

// source-comment:706
/// task buffers and the frame-event buffer are cleared so stale data isn't

// source-comment:707
/// reported after a later re-enable. Active trace scopes keep collection enabled

// source-comment:708
/// until the last scope ends. Calls with the current setting are a no-op.

// source-comment:765
/// Returns whether profiler trace collection is enabled.

// source-comment:786
/// Timing for a single drawn window frame.

// source-comment:790
/// The window that was drawn.

// source-comment:792
/// When the frame first became dirty (its first invalidation). `None` if

// source-comment:793
/// profiler tracing was not yet enabled when the invalidation occurred.

// source-comment:795
/// Number of invalidations coalesced into this frame.

// source-comment:797
/// When `Window::draw` started.

// source-comment:799
/// When `Window::draw` finished.

// source-comment:801
/// The refresh interval of the window's display when the frame was drawn,

// source-comment:802
/// or `None` when the platform doesn't report it.

// source-comment:804
/// When the platform's frame signal for this frame fired, or `None` when

// source-comment:805
/// the platform doesn't report it. Coalesced signals report the first.

// source-comment:807
/// How long each phase of the draw took.

// source-comment:811
/// How long each phase of a window draw took.

// source-comment:815
/// Rendering views into elements and requesting their layout.

// source-comment:817
/// Computing layout and prepainting elements, including deferred draws,

// source-comment:818
/// prompts, drags, and tooltips.

// source-comment:820
/// Painting elements into the scene.

// source-comment:824
/// A phase of drawing a view.

// source-comment:828
/// Rendering the view and requesting its layout.

// source-comment:830
/// Prepainting the view's elements. Views whose cached elements are

// source-comment:831
/// stale also render and lay out here.

// source-comment:833
/// Painting the view's elements.

// source-comment:839
/// The phase's name, e.g. `"prepaint"`.

// source-comment:849
/// Views whose own work in one draw phase takes less than this aren't

// source-comment:850
/// recorded, keeping the journal's per-frame cost bounded while still naming

// source-comment:851
/// the views that make a frame late.

// source-comment:855
/// One phase of drawing one view, recorded when its own work took at least

// source-comment:856
/// [`VIEW_TIMING_FLOOR`].

// source-comment:860
/// The view's type name.

// source-comment:862
/// The draw phase.

// source-comment:864
/// When the view's phase began.

// source-comment:866
/// When the view's phase ended.

// source-comment:868
/// The phase's duration excluding views nested inside it, so a parent

// source-comment:869
/// view isn't blamed for its children's work.

// source-comment:873
/// The least work a frame can take before it counts as late: one refresh

// source-comment:874
/// at 120 Hz. Frames rarely fit a single refresh on faster displays yet, so

// source-comment:875
/// judging them by it would count nearly every frame as late and hide

// source-comment:876
/// regressions; missed refreshes still measure against the real interval.

// source-comment:880
/// The work a frame can take before it counts as late when its display's

// source-comment:881
/// refresh interval is unknown: one refresh at 60 Hz, the most common rate,

// source-comment:882
/// so frames on faster displays may be judged leniently but none too strictly.

// source-comment:888
/// When the frame's work began: the later of its signal and its first

// source-comment:889
/// invalidation, since waiting for the platform's frame signal isn't work,

// source-comment:890
/// however late it fires. `None` without a frame signal.

// source-comment:893
// A frame signal can fire while the main thread is busy and only be

// source-comment:894
// handled after the window became dirty; time before then isn't the

// source-comment:895
// frame's.

// source-comment:902
/// The main-thread time from [`FrameTiming::work_start`] until the frame

// source-comment:903
/// was submitted at `submitted_at`: the start of its submission, which may

// source-comment:904
/// consist mostly of waiting for the display to free a buffer.

// source-comment:909
/// Whether the frame's work, submitted at `submitted_at`, exceeded

// source-comment:910
/// [`FrameTiming::budget`], when its work is known.

// source-comment:915
/// The work a frame can take before it counts as late: one refresh

// source-comment:916
/// interval, but no less than [`FRAME_BUDGET_FLOOR`], or

// source-comment:917
/// [`UNKNOWN_REFRESH_FRAME_BUDGET`] when the interval is unknown.

// source-comment:925
/// How many refreshes the frame missed when submitted at `submitted_at`:

// source-comment:926
/// zero when its work fit within one refresh interval.

// source-comment:934
/// Time spent inside `Window::draw`.

// source-comment:939
/// Time from the frame's first invalidation to the end of its draw, if the

// source-comment:940
/// first invalidation was observed.

// source-comment:947
/// Work spent submitting a window frame to the platform.

// source-comment:951
/// The window whose frame was submitted.

// source-comment:953
/// When the platform submission began.

// source-comment:955
/// When the platform submission completed.

// source-comment:957
/// The interval since the previous animation frame was submitted, when

// source-comment:958
/// both belong to an active animation. Animation frames are newly drawn

// source-comment:959
/// frames and presents that only advance GPU scene animations.

// source-comment:965
/// Time spent submitting the frame to the platform.

// source-comment:971
/// A frame event observed by the profiler.

// source-comment:975
/// A window frame was drawn.

// source-comment:977
/// A newly drawn window frame was presented.

// source-comment:981
/// A point-in-time snapshot of the frame-duration histograms for a window,

// source-comment:982
/// suitable for external formatting.

// source-comment:986
/// Histogram of durations from the first invalidation through presentation, in nanoseconds.

// source-comment:988
/// Histogram of `Window::draw` durations, in nanoseconds.

// source-comment:990
/// Histogram of intervals between consecutively presented frames while the

// source-comment:991
/// window was animating, in nanoseconds.

// source-comment:993
/// The same frames, split by the refresh interval of the window's display

// source-comment:994
/// when they were drawn.

// source-comment:998
/// Upper bounds, in milliseconds, of the duration buckets in

// source-comment:999
/// [`RefreshIntervalFrames`]. Each bucket counts values up to and including its

// source-comment:1000
/// bound; a final bucket counts everything longer.

// source-comment:1004
/// Upper bounds, in percent of the display's real refresh interval, of the

// source-comment:1005
/// work-per-frame buckets in [`RefreshIntervalFrames`]. Each bucket counts

// source-comment:1006
/// values up to and including its bound; a final bucket counts everything

// source-comment:1007
/// more. Whether a frame was on time is judged by [`FrameTiming::budget`]

// source-comment:1008
/// instead, which never drops below [`FRAME_BUDGET_FLOOR`], so on displays

// source-comment:1009
/// faster than 120 Hz frames above 100% can still be on time.

// source-comment:1013
/// Counts `histogram`'s values above the previous bound and up to and

// source-comment:1014
/// including each of `upper_bounds`, plus a final count of the values above

// source-comment:1015
/// the last bound.

// source-comment:1025
// Cumulative counts, since adjacent bounds can share a histogram

// source-comment:1026
// bucket.

// source-comment:1037
/// Statistics for the frames a window drew and presented while its display had

// source-comment:1038
/// one refresh interval.

// source-comment:1039
///

// source-comment:1040
/// A frame is on time when its [`FrameTiming::work`] fit within

// source-comment:1041
/// [`FrameTiming::budget`].

// source-comment:1045
/// The display's refresh interval, or `None` when the platform doesn't

// source-comment:1046
/// report it. Frame pacing is only measured for known intervals.

// source-comment:1048
/// Frames drawn, whether or not they were presented.

// source-comment:1050
/// Draw durations, in nanoseconds.

// source-comment:1052
/// Presented frames whose work fit within [`FrameTiming::budget`].

// source-comment:1054
/// Presented frames whose work exceeded [`FrameTiming::budget`].

// source-comment:1056
/// Refreshes that on-time and late frames missed in total, when the

// source-comment:1057
/// refresh interval is known.

// source-comment:1059
/// Presented frames without a frame signal to measure their work from.

// source-comment:1061
/// Work of on-time and late frames, in nanoseconds.

// source-comment:1063
/// Of `frames_on_time`, the frames that responded to input.

// source-comment:1065
/// Of `frames_late`, the frames that responded to input.

// source-comment:1067
/// Work of on-time and late frames that responded to input, in

// source-comment:1068
/// nanoseconds.

// source-comment:1090
/// The frames recorded since `earlier`, a previous snapshot of the same

// source-comment:1091
/// statistics.

// source-comment:1153
/// Records `duration` in nanoseconds, growing the histogram as needed.

// source-comment:1162
/// A point-in-time snapshot of the input-latency histograms for a window,

// source-comment:1163
/// suitable for external formatting.

// source-comment:1167
/// Histogram of input-to-frame latency samples, in nanoseconds.

// source-comment:1169
/// Histogram of input events coalesced per rendered frame.

// source-comment:1171
/// Count of input events that arrived mid-draw and were excluded from

// source-comment:1172
/// latency recording.

// source-comment:1187
/// Collects profiling information for one window.

// source-comment:1188
///

// source-comment:1189
/// Aggregate histograms are always populated when the `profiler` feature is

// source-comment:1190
/// compiled in. Individual draw and present events are added to the global

// source-comment:1191
/// profiler buffer only while tracing is enabled.

// source-comment:1212
/// Cloned for each new refresh interval's histograms, since creating one

// source-comment:1213
/// can fail.

// source-comment:1216
/// For each view phase in progress, the time spent in views nested

// source-comment:1217
/// inside it so far.

// source-comment:1223
/// Creates a profiler for a window.

// source-comment:1263
/// Records the beginning of an input dispatch. `kind` names the platform

// source-comment:1264
/// input variant being dispatched (see [`crate::PlatformInput::kind_name`]).

// source-comment:1273
/// Records the end of an input dispatch.

// source-comment:1314
/// Records the beginning of an action handler.

// source-comment:1321
/// Records the end of the current action handler.

// source-comment:1323
// Dual-write to the legacy aggregate store; its single global running

// source-comment:1324
// slot misbehaves when tests run actions concurrently, which is why

// source-comment:1325
// the journal entry is tracked here on the window instead.

// source-comment:1342
/// Records that frame pacing deferred the pending frame, so its latency

// source-comment:1343
/// measures the frame rate limit and isn't recorded when it presents.

// source-comment:1348
/// Records when the frame signal for the frame the next draw will produce

// source-comment:1349
/// fired. Coalesced signals report the first.

// source-comment:1354
/// Sets the refresh interval of the window's display, which frames drawn

// source-comment:1355
/// from now on are attributed to.

// source-comment:1360
/// Records the beginning of a window draw.

// source-comment:1369
/// Records the phases of the window draw in progress.

// source-comment:1374
/// Records the start of one phase of drawing a view, returning its start

// source-comment:1375
/// time to pass to [`WindowProfiler::end_view`].

// source-comment:1381
/// Records the end of a view phase begun at `start`, journaling it when

// source-comment:1382
/// its own work reached [`VIEW_TIMING_FLOOR`].

// source-comment:1402
/// Records the end of a window draw and returns the draw duration.

// source-comment:1414
// Taken even when the draw isn't recorded, so a later draw can't claim it.

// source-comment:1435
/// Records that a frame was presented.

// source-comment:1436
///

// source-comment:1437
/// `next_frame_scheduled` marks the animation state for the interval

// source-comment:1438
/// ending at the next animation frame's presentation. `scene_animating`

// source-comment:1439
/// marks a present that advances GPU scene animations, which is an

// source-comment:1440
/// animation frame even when nothing was newly drawn.

// source-comment:1458
/// Returns a snapshot of the current input-latency histograms.

// source-comment:1467
/// Returns a snapshot of the current frame-duration histograms.

// source-comment:1597
// Allow 16MiB of frame event entries.

// source-comment:1613
/// Records a frame event.

// source-comment:1614
///

// source-comment:1615
/// No-op unless profiler tracing is enabled via [`set_trace_enabled`].

// source-comment:1621
// optimize for when profiling is off

// source-comment:1631
/// Drains frame events recorded after this collector was created, tracking a

// source-comment:1632
/// cursor so each call to [`Self::collect_unseen`] returns only new entries.

// source-comment:1647
/// Creates a collector that only sees frame events recorded from this point on.

// source-comment:1654
/// Returns frame events recorded since the previous call (or since the

// source-comment:1655
/// collector was created). If the ring buffer wrapped around since the

// source-comment:1656
/// previous poll, the evicted entries are lost.
