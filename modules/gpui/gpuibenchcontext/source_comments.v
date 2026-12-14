// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

// Rust source line 28
/// Returns a benchmark platform backed by this thread's shared dispatcher.
// Rust source line 29
///
// Rust source line 30
/// The platform uses this thread's shared multithreaded [`ThreadedDispatcher`], so
// Rust source line 31
/// background work runs with production concurrency in real time. The dispatcher
// Rust source line 32
/// is cached per thread and reused across benchmark invocations so worker and
// Rust source line 33
/// timer threads persist for the whole process instead of being recreated for
// Rust source line 34
/// every Criterion calibration pass.
// Rust source line 35
///
// Rust source line 36
/// Text is shaped with the provided platform text system. Benchmarks generated
// Rust source line 37
/// by `#[gpui::bench]` use the current platform's text system, so text-heavy
// Rust source line 38
/// benchmark measurements include production shaping and glyph rasterization.
// Rust source line 39
///
// Rust source line 40
/// `headless_renderer_factory` supplies a renderer for benchmark windows, e.g.
// Rust source line 41
/// `gpui_platform::current_headless_renderer`. When present, scenes drawn by
// Rust source line 42
/// benchmarks are rasterized through the real sprite atlas and submitted to
// Rust source line 43
/// the GPU on present, so quad/sprite regressions show up in measurements.
// Rust source line 44
/// When `None`, presenting discards the scene. Currently only macOS provides
// Rust source line 45
/// a headless renderer (Metal), so GPU submission is excluded from benchmark
// Rust source line 46
/// measurements on other platforms.
// Rust source line 70
/// Default target frame rate when a benchmark doesn't specify `fps = N`.
// Rust source line 75
/// Aggregate statistics for total foreground executor work observed during a
// Rust source line 76
/// measured interval, returned by [`BenchReport::foreground_work`].
// Rust source line 79
/// Number of foreground work items recorded: task polls, action
// Rust source line 80
/// handlers, input dispatches, and folded sub-floor poll flushes.
// Rust source line 82
/// Sum of every recorded item's duration.
// Rust source line 84
/// The longest single recorded item.
// Rust source line 86
/// 50th percentile duration.
// Rust source line 88
/// 90th percentile duration.
// Rust source line 90
/// 95th percentile duration.
// Rust source line 92
/// 99th percentile duration.
// Rust source line 94
/// How many whole frame budgets (at the report's configured FPS) were
// Rust source line 95
/// exceeded in total, summed across every recorded item.
// Rust source line 97
/// How many whole frame budgets the longest recorded item exceeded.
// Rust source line 101
/// A small report produced by GPUI benchmarks.
// Rust source line 116
/// Creates a report whose per-frame budget is one frame at `fps` when
// Rust source line 117
/// counting frame budget overruns.
// Rust source line 123
/// Creates a report that treats `frame_budget_nanos` as the per-frame budget
// Rust source line 124
/// when counting frame budget overruns.
// Rust source line 137
/// Returns the per-iteration secondary metrics (retired instructions,
// Rust source line 138
/// cycles, context switches, ...) recorded alongside Criterion's primary
// Rust source line 139
/// measurement.
// Rust source line 146
// `.ok()` on `record`: this operation is infallible (the histograms auto-resize).
// Rust source line 179
/// Records total foreground executor work observed during a measured
// Rust source line 180
/// interval: task polls, action handlers, and input dispatches, whether
// Rust source line 181
/// or not they produced a window draw. Draws and presents are excluded
// Rust source line 182
/// here since [`Self::record_frame_timings`] already accounts for them.
// Rust source line 188
// A flush's span (used by `ForegroundEvent::duration`) is not
// Rust source line 189
// the time spent polling; its summary total is.
// Rust source line 207
/// Returns how many whole frame budgets `foreground_time` exceeded the
// Rust source line 208
/// per frame budget by. This is a synthetic proxy for missed frames: the
// Rust source line 209
/// benchmark harness has no vsync, so it counts how many frame deadlines
// Rust source line 210
/// would have elapsed while the foreground thread was busy.
// Rust source line 221
/// Returns aggregate statistics for total foreground executor work
// Rust source line 222
/// observed during the measured interval: every task poll, action
// Rust source line 223
/// handler, and input dispatch on the foreground thread, whether or not
// Rust source line 224
/// it produced a window draw. This is captured through GPUI's foreground
// Rust source line 225
/// journal, so it requires no window and surfaces a slow or stalled task
// Rust source line 226
/// even when nothing was drawn while it ran.
// Rust source line 227
///
// Rust source line 228
/// Returns `None` when no foreground work was recorded, e.g. a
// Rust source line 229
/// [`BenchAppContext::bench_iter`] measurement that does no async work.
// Rust source line 251
/// Prints this report to stderr.
// Rust source line 359
/// A duration histogram paired with an exact running total, since the
// Rust source line 360
/// histogram's bucketed values (3 significant digits) approximate a sum less
// Rust source line 361
/// precisely than tracking it directly.
// Rust source line 377
// Infallible: the histogram auto-resizes.
// Rust source line 387
/// Enables profiler tracing for a measurement and collects its frame events
// Rust source line 388
/// and foreground journal entries.
// Rust source line 389
///
// Rust source line 390
/// The previous tracing state is restored on drop, so a panicking measurement
// Rust source line 391
/// doesn't leave tracing enabled for unrelated code such as a later benchmark
// Rust source line 392
/// in the same process.
// Rust source line 393
///
// Rust source line 394
/// The foreground journal collector is created at the same point, so
// Rust source line 395
/// foreground work recorded before the scope starts (e.g. per-iteration
// Rust source line 396
/// setup) is excluded from what [`Self::finish`] returns: a collector only
// Rust source line 397
/// observes entries recorded after its creation.
// Rust source line 422
/// Events observed during one [`TraceScope`].
// Rust source line 429
/// Foreground journal entries that describe completed work (task polls,
// Rust source line 430
/// action handlers, input dispatches, draws, presents, and folded
// Rust source line 431
/// sub-floor polls), excluding interval boundaries and metadata.
// Rust source line 489
/// A GPUI app context for Criterion benchmarks.
// Rust source line 490
///
// Rust source line 491
/// `BenchAppContext` is intentionally separate from `TestAppContext`: it owns a
// Rust source line 492
/// benchmark app instance and exposes only the app/window operations needed by
// Rust source line 493
/// benchmark setup. Criterion remains responsible for the measured loop via its
// Rust source line 494
/// `Bencher` API.
// Rust source line 506
/// Creates a new benchmark app context backed by the provided platform.
// Rust source line 507
///
// Rust source line 508
/// The platform's executors must be backed by a [`ThreadedDispatcher`]
// Rust source line 509
/// (see [`bench_platform`]) so the context can drain foreground work via
// Rust source line 510
/// [`Self::run_until_idle`]; panics otherwise.
// Rust source line 519
/// Creates a new benchmark app context backed by the provided platform.
// Rust source line 520
///
// Rust source line 521
/// The platform's executors must be backed by a [`ThreadedDispatcher`]
// Rust source line 522
/// (see [`bench_platform`]) so the context can drain foreground work via
// Rust source line 523
/// [`Self::run_until_idle`]; panics otherwise.
// Rust source line 541
// Validate up front so misconfiguration fails at construction with a
// Rust source line 542
// clear message instead of deep inside `run_until_idle`.
// Rust source line 550
// Benchmark setup must not make accidental network requests. The
// Rust source line 551
// production `BlockedHttpClient` reports them without enabling a
// Rust source line 552
// configurable test double through `test-support`.
// Rust source line 567
/// The benchmark function name that created this context.
// Rust source line 572
/// Returns the background executor used by this benchmark app.
// Rust source line 577
/// Returns the foreground executor used by this benchmark app.
// Rust source line 582
/// Updates the app and flushes synchronous GPUI effects afterward.
// Rust source line 588
/// Reads app state.
// Rust source line 594
/// Runs queued foreground tasks on this thread and waits for in flight
// Rust source line 595
/// background work to finish. Timers that aren't due yet are not waited
// Rust source line 596
/// for (see [`ThreadedDispatcher::run_until_idle`]). Scheduled frames are
// Rust source line 597
/// delivered after each task poll and when there are no ready tasks, but
// Rust source line 598
/// animations alone do not keep this method running.
// Rust source line 619
/// Alternates draining queued work with GPUI update cycles until neither
// Rust source line 620
/// makes progress, so state dropped by benchmark code is fully released.
// Rust source line 621
///
// Rust source line 622
/// Dropped entities are released only inside an update's effect flush, and
// Rust source line 623
/// releases cascade: one flush drops the entities whose handles are gone,
// Rust source line 624
/// their drops release further handles and can queue foreground work, and
// Rust source line 625
/// a later flush collects those. Executor pumping alone never runs a
// Rust source line 626
/// flush, so without this dropped state would linger in the entity map
// Rust source line 627
/// until some woken task happened to run an update. Production gets this
// Rust source line 628
/// cadence for free from frames and input events.
// Rust source line 644
/// Runs main-thread tasks until `ready` returns a value.
// Rust source line 645
///
// Rust source line 646
/// While incomplete, scheduled frames run after each task poll and while
// Rust source line 647
/// waiting for work. Readiness is checked before frame delivery, so completion
// Rust source line 648
/// does not wait for a final presentation; renderer sessions do that explicitly.
// Rust source line 657
/// Creates a collector observing foreground journal entries recorded
// Rust source line 658
/// from this point on, for use by a new [`TraceScope`].
// Rust source line 663
/// Measures a generic benchmark workload using Criterion's iteration loop.
// Rust source line 664
///
// Rust source line 665
/// The closure is invoked once per Criterion iteration with this
// Rust source line 666
/// benchmark app context so it can update GPUI state. Each iteration then
// Rust source line 667
/// delivers the scheduled frame batch, without draining foreground tasks.
// Rust source line 668
///
// Rust source line 669
/// Any window draws triggered by the workload are recorded into the
// Rust source line 670
/// benchmark's frame report through the GPUI frame profiler.
// Rust source line 691
/// Measures a GPUI task to completion using Criterion's iteration loop.
// Rust source line 692
///
// Rust source line 693
/// The closure is invoked once per Criterion iteration. The returned task
// Rust source line 694
/// may depend on foreground work, background work, timers, or external
// Rust source line 695
/// workers that wake GPUI tasks. Its output is dropped after the timed
// Rust source line 696
/// interval.
// Rust source line 697
///
// Rust source line 698
/// Any window draws triggered by the task are recorded into the benchmark's
// Rust source line 699
/// frame report through the GPUI frame profiler.
// Rust source line 707
/// Measures a GPUI task with per-iteration setup outside the timed interval.
// Rust source line 708
///
// Rust source line 709
/// `setup` runs before timing starts. The returned input is passed by mutable
// Rust source line 710
/// reference to `benchmark`, which returns the task whose completion is
// Rust source line 711
/// measured. Both the setup input and task output are dropped after timing
// Rust source line 712
/// stops.
// Rust source line 713
///
// Rust source line 714
/// Each iteration is kept in its own Criterion batch so profiler tracing and
// Rust source line 715
/// destruction cannot overlap adjacent measurements.
// Rust source line 744
// The previous iteration's input and output were just
// Rust source line 745
// dropped; settling here releases their entities before the
// Rust source line 746
// next setup, so per-iteration state cannot accumulate
// Rust source line 747
// across a measurement.
// Rust source line 783
/// Measures unpaced update and rendering work for an entity in its current window.
// Rust source line 784
///
// Rust source line 785
/// Each iteration runs `update` against the entity in its current window. In
// Rust source line 786
/// renderer measurements, effects flush without drawing until the platform
// Rust source line 787
/// frame callback. The entity should be part of the window's render tree, such as the
// Rust source line 788
/// root view or a child of it.
// Rust source line 789
///
// Rust source line 790
/// Each iteration first pumps at most the initial ready task count, delivering
// Rust source line 791
/// pending frames after every poll. It then runs `update` and delivers pending
// Rust source line 792
/// frames again. Nested actions and effects finish before frame delivery.
// Rust source line 793
/// This measures work and rendering cost, not display latency: there is no
// Rust source line 794
/// pacing, and the report's frame budget does not control execution.
// Rust source line 795
///
// Rust source line 796
/// Frame events are collected through the GPUI frame profiler
// Rust source line 797
/// ([`crate::profiler::record_frame_event`]), which is enabled for the
// Rust source line 798
/// duration of the measurement.
// Rust source line 839
/// Measures finite rendering sessions with fresh, untimed setup for each iteration.
// Rust source line 840
///
// Rust source line 841
/// `setup` returns session state, its window, and a shared stop flag.
// Rust source line 842
/// Loop turns pump at most the initial ready foreground task count, then call
// Rust source line 843
/// `input` with a zero-based turn number unless stopped. Pending frames are
// Rust source line 844
/// delivered after each task poll and input callback. Between polls, the stop
// Rust source line 845
/// flag and session deadline are checked. The ready batch snapshots a count,
// Rust source line 846
/// not task identities; rendering after a poll does not inject another input.
// Rust source line 847
/// This is an unpaced work-and-render policy, not OS event-loop emulation.
// Rust source line 848
/// Once stopped, only scheduled platform frame callbacks run until the window
// Rust source line 849
/// is clean and its final changes have been submitted for presentation.
// Rust source line 850
/// Pending animation callbacks alone do not delay completion.
// Rust source line 851
/// Turns run without pacing or explicit OS-thread yields. A clean turn need not draw.
// Rust source line 852
///
// Rust source line 853
/// Store `true` with release ordering to stop. Stopping does not imply success:
// Rust source line 854
/// validate the workload in `Input::drop` or retained fixture state afterward.
// Rust source line 855
/// Setup, session state destruction, and report aggregation are outside both
// Rust source line 856
/// timing and tracing. Own outstanding tasks in `Input` so dropping it cancels
// Rust source line 857
/// them; do not detach session work that could leak into subsequent iterations.
// Rust source line 858
///
// Rust source line 859
/// # Panics
// Rust source line 860
///
// Rust source line 861
/// Panics if the window is removed or stopping and final presentation exceed `timeout`.
// Rust source line 862
/// The deadline is checked between polls and frames and cannot preempt a blocking task
// Rust source line 863
/// poll, input callback, draw, or present.
// Rust source line 911
// Animation callbacks alone must not keep a stopped session alive.
// Rust source line 988
// An earlier callback may have closed another window in the batch.
// Rust source line 1003
/// Adds an active window with an empty root view for benchmark setup.
// Rust source line 1004
///
// Rust source line 1005
/// Activation is settled before returning so renderer measurements exercise
// Rust source line 1006
/// foreground animation rather than the inactive-window frame throttle.
// Rust source line 1024
// An active renderer workload must not inherit the platform
// Rust source line 1025
// callback's inactive-window animation throttle.
// Rust source line 1055
/// Runs GPUI benchmark teardown.
// Rust source line 1056
///
// Rust source line 1057
/// Cancels any timers still armed on the shared dispatcher and drains the
// Rust source line 1058
/// work that cancellation unblocks so they can't fire during a later
// Rust source line 1059
/// benchmark; assumes no other `BenchAppContext` is live on this thread.
// Rust source line 1177
/// A window-specific context for GPUI benchmarks.
// Rust source line 1178
///
// Rust source line 1179
/// This is separate from `VisualTestContext`; it provides access to a benchmark
// Rust source line 1180
/// window without exposing test-only helpers such as input simulation.
// Rust source line 1188
/// Returns the underlying benchmark app context.
// Rust source line 1193
/// Returns the window associated with this context.
// Rust source line 1198
/// Runs queued foreground tasks on this thread and waits for in-flight
// Rust source line 1199
/// background work to finish. Pending timers are not waited for.
// Rust source line 1204
/// Updates the benchmark window.
// Rust source line 1211
/// Resizes the window's content area as the platform does when the user drags its
// Rust source line 1212
/// edge, through the window's resize callback. The next frame redraws at the new size.
// Rust source line 1213
///
// Rust source line 1214
/// Must not be called from inside [`Self::update`]: the callback updates the window.
