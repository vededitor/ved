// SPDX-License-Identifier: Apache-2.0
// Copyright Zed Industries, Inc. Exact source comments retained for audit.
module gpuijournal

// journal.rs:L1:C001
// //! A journal of foreground work and the semantic boundaries between activity intervals.

// journal.rs:L2:C002
// //!

// journal.rs:L3:C003
// //! The foreground thread records task polls, action handlers, input dispatches,

// journal.rs:L4:C004
// //! draws, and presentations as [`ForegroundEvent`]s in a bounded journal ring.

// journal.rs:L5:C005
// //! Task polls shorter than [`TASK_POLL_FLOOR`] are folded into summaries, which

// journal.rs:L6:C006
// //! bound the stream by the number of slow polls while preserving their exact

// journal.rs:L7:C007
// //! count and total duration.

// journal.rs:L8:C008
// //!

// journal.rs:L9:C009
// //! Presentation, completed frame skips, and foreground idle are explicit

// journal.rs:L10:C010
// //! [`IntervalBoundary`] entries in the same stream. Independent [`ForegroundJournalCollector`]s

// journal.rs:L11:C011
// //! feed entries to [`IntervalSealer`], a pure state machine that groups all work

// journal.rs:L12:C012
// //! preceding each boundary into a [`FrameSnapshot`]. The sealer does not infer

// journal.rs:L13:C013
// //! boundaries from elapsed time or from incidental event kinds such as draws.

// journal.rs:L36:C014
// /// Task polls shorter than this are folded into a [`PollSummary`] instead of

// journal.rs:L37:C015
// /// being recorded individually. This keeps the stream bounded by the number

// journal.rs:L38:C016
// /// of *slow* polls while preserving their exact count and total duration.

// journal.rs:L41:C017
// /// A dirty frame that has not been presented by this deadline stops blocking

// journal.rs:L42:C018
// /// foreground-idle boundaries, so a window that never presents (hidden or

// journal.rs:L43:C019
// /// occluded windows receive no frame callbacks) cannot suppress boundaries

// journal.rs:L44:C020
// /// indefinitely. Expiry only unblocks: the open interval still seals at a

// journal.rs:L45:C021
// /// presentation, completed frame skip, or idle boundary, keeping a starving

// journal.rs:L46:C022
// /// hang and the callback it starved in one interval.

// journal.rs:L49:C023
// /// Growth in [`system_suspended_time`] below this is attributed to reading

// journal.rs:L50:C024
// /// its two clocks separately (on Windows both advance only on the system

// journal.rs:L51:C025
// /// tick, up to 15.6 ms), not to a suspend. A real suspend, including freezing

// journal.rs:L52:C026
// /// and thawing processes around it, takes far longer.

// journal.rs:L55:C027
// // Backstop against pathological event storms within a single interval. At the

// journal.rs:L56:C028
// // 100us floor, a fully hung second can produce at most ~10k recordable polls,

// journal.rs:L57:C029
// // so this bound is only reachable when something is already deeply wrong.

// journal.rs:L60:C030
// // Allow 4MiB for the fixed ring allocation, including each slot's atomic

// journal.rs:L61:C031
// // metadata. The poll floor and frame cadence bound the event rate to roughly

// journal.rs:L62:C032
// // 10k per second in the worst case, so this holds several seconds of

// journal.rs:L63:C033
// // worst-case traffic between consumer drains.

// journal.rs:L66:C034
// // Absorbs brief collisions with a collector reading the exact slot being

// journal.rs:L67:C035
// // wrapped. The foreground never waits for a reader; queued entries are retried

// journal.rs:L68:C036
// // in order on the next publication.

// journal.rs:L71:C037
// /// One entry in the foreground stream.

// journal.rs:L72:C038
// ///

// journal.rs:L73:C039
// /// Events are recorded in completion order (ordered by their end time). An

// journal.rs:L74:C040
// /// event that was in progress across a frame boundary (e.g. the task poll

// journal.rs:L75:C041
// /// enclosing a draw) is recorded when it *ends*, with timestamps that may

// journal.rs:L76:C042
// /// precede events recorded before it.

// journal.rs:L79:C043
// /// A foreground task poll at least [`TASK_POLL_FLOOR`] long.

// journal.rs:L81:C044
// /// A completed action handler.

// journal.rs:L83:C045
// /// A dispatched platform input event.

// journal.rs:L85:C046
// /// A completed window draw.

// journal.rs:L87:C047
// /// One phase of drawing a view, recorded during the draw that contains it.

// journal.rs:L89:C048
// /// Work spent submitting a frame to the platform.

// journal.rs:L91:C049
// /// Aggregate of task polls below [`TASK_POLL_FLOOR`], flushed before the

// journal.rs:L92:C050
// /// next individually retained event or interval boundary.

// journal.rs:L97:C051
// /// When the work described by this event began. For draws this is the

// journal.rs:L98:C052
// /// start of the draw itself, not the frame's first invalidation.

// journal.rs:L111:C053
// /// When the work described by this event ended.

// journal.rs:L124:C054
// /// How long the work described by this event took. For

// journal.rs:L125:C055
// /// [`Self::SmallPolls`] this is the span the summary covers, not time

// journal.rs:L126:C056
// /// spent polling; use the summary's `total` for occupancy.

// journal.rs:L132:C057
// /// Timing of one platform input dispatch on a window.

// journal.rs:L135:C058
// /// The platform input variant dispatched (see

// journal.rs:L136:C059
// /// [`crate::PlatformInput::kind_name`]).

// journal.rs:L138:C060
// /// When the input dispatch started.

// journal.rs:L140:C061
// /// When the input dispatch finished.

// journal.rs:L142:C062
// /// Whether handling the input invalidated a window.

// journal.rs:L146:C063
// /// A frame callback entering the foreground, without implying foreground work.

// journal.rs:L149:C064
// /// The window receiving the callback.

// journal.rs:L151:C065
// /// When the platform requested the callback, if its clock is supported.

// journal.rs:L153:C066
// /// When foreground handling began.

// journal.rs:L155:C067
// /// Whether the callback came from the platform or local scheduling.

// journal.rs:L159:C068
// /// Why a completed frame request did not draw a new frame.

// journal.rs:L162:C069
// /// The callback completed without needing a new render.

// journal.rs:L164:C070
// /// An inactive window deferred drawing.

// journal.rs:L166:C071
// /// Thermal throttling deferred drawing.

// journal.rs:L168:C072
// /// Low power mode deferred drawing.

// journal.rs:L170:C073
// /// A scene animation's frame rate cap deferred presenting.

// journal.rs:L174:C074
// /// A completed frame request that returned without drawing a new frame.

// journal.rs:L177:C075
// /// The window whose callback returned.

// journal.rs:L179:C076
// /// When the foreground completed this callback.

// journal.rs:L181:C077
// /// Why no new frame was drawn.

// journal.rs:L185:C078
// /// Exact count and total duration of task polls below [`TASK_POLL_FLOOR`].

// journal.rs:L188:C079
// /// Number of polls below the floor.

// journal.rs:L190:C080
// /// Total duration of polls below the floor.

// journal.rs:L201:C081
// /// A flushed [`PollSummary`] and the tightest span containing its folded polls.

// journal.rs:L204:C082
// /// The folded polls.

// journal.rs:L206:C083
// /// When the first folded poll began.

// journal.rs:L208:C084
// /// When the last folded poll ended.

// journal.rs:L212:C085
// /// A newly drawn frame and the platform submission that completed its interval.

// journal.rs:L215:C086
// /// The draw whose rendered scene was submitted.

// journal.rs:L217:C087
// /// Work spent submitting that scene to the platform.

// journal.rs:L222:C088
// /// Time from the frame's first invalidation through platform submission.

// journal.rs:L230:C089
// /// The semantic event that completed a foreground activity interval.

// journal.rs:L233:C090
// /// A newly drawn frame was submitted to the platform.

// journal.rs:L235:C091
// /// A callback completed without drawing, excluding reentrant callbacks.

// journal.rs:L237:C092
// /// The foreground returned to an idle platform loop with no unexpired

// journal.rs:L238:C093
// /// frame pending.

// journal.rs:L240:C094
// /// When the foreground went idle.

// journal.rs:L243:C095
// /// A system suspend interrupted the measurement interval, observed either

// journal.rs:L244:C096
// /// through a power notification or through the suspend clock.

// journal.rs:L246:C097
// /// When the foreground noticed the suspend, through a notification or

// journal.rs:L247:C098
// /// the suspend clock.

// journal.rs:L253:C099
// /// When the interval ended.

// journal.rs:L262:C100
// /// The first invalidation of the frame satisfied by this boundary, if any.

// journal.rs:L271:C101
// /// A control-plane change to one window's pending-frame state.

// journal.rs:L274:C102
// /// The window has a frame waiting to be presented.

// journal.rs:L276:C103
// /// The window waiting for presentation.

// journal.rs:L278:C104
// /// When this frame generation first became dirty.

// journal.rs:L281:C105
// /// The window closed, so any pending frame no longer blocks idle

// journal.rs:L282:C106
// /// boundaries.

// journal.rs:L284:C107
// /// The window that closed.

// journal.rs:L286:C108
// /// When the window closed.

// journal.rs:L291:C109
// /// One item retained in the foreground journal.

// journal.rs:L294:C110
// /// A completed piece of foreground work.

// journal.rs:L296:C111
// /// A semantic interval boundary.

// journal.rs:L298:C112
// /// A change to pending-frame state. This is metadata, not foreground work.

// journal.rs:L300:C113
// /// A callback entering the foreground; not work or an interval boundary.

// journal.rs:L302:C114
// /// A nested frame request deferred while an enclosing draw was still running.

// journal.rs:L304:C115
// /// The window whose nested frame request was deferred.

// journal.rs:L306:C116
// /// When the nested frame request was deferred.

// journal.rs:L309:C117
// /// One or more logical entries were unavailable at this point in the

// journal.rs:L310:C118
// /// stream. Consumers must not infer interval boundaries across this gap.

// journal.rs:L312:C119
// /// Number of unavailable logical entries.

// journal.rs:L317:C120
// /// An immutable view of one sealed foreground interval, produced by

// journal.rs:L318:C121
// /// [`IntervalSealer`].

// journal.rs:L321:C122
// /// When the interval started (the previous seal, or the end of the idle

// journal.rs:L322:C123
// /// stretch preceding the interval's first event).

// journal.rs:L324:C124
// /// The semantic event that completed the interval, including its metadata.

// journal.rs:L326:C125
// /// Foreground work recorded during the interval, in completion order.

// journal.rs:L327:C126
// /// [`ForegroundEvent::SmallPolls`] entries are collected into

// journal.rs:L328:C127
// /// `small_polls` instead of appearing here.

// journal.rs:L330:C128
// /// Span-tagged aggregates of task polls below [`TASK_POLL_FLOOR`]. Spans

// journal.rs:L331:C129
// /// are retained so occupancy can apportion folded poll time to reporting

// journal.rs:L332:C130
// /// windows narrower than the interval.

// journal.rs:L334:C131
// /// Events lost to the interval's event cap, plus ring losses reported

// journal.rs:L335:C132
// /// via [`IntervalSealer::note_lost`].

// journal.rs:L337:C133
// /// Whether the journal had an unobserved gap during this interval.

// journal.rs:L342:C134
// /// When the interval ended.

// journal.rs:L347:C135
// /// The combined count and total of all folded sub-floor polls in the

// journal.rs:L348:C136
// /// interval.

// journal.rs:L357:C137
// /// Total foreground time occupied within the interval: the union of the

// journal.rs:L358:C138
// /// recorded events' spans (clamped to the interval, so nested work like an

// journal.rs:L359:C139
// /// action inside an input dispatch is not double counted) plus the folded

// journal.rs:L360:C140
// /// small polls. Folded polls cannot be unioned with nested individually

// journal.rs:L361:C141
// /// timed work, so this remains a close approximation.

// journal.rs:L366:C142
// /// Like [`Self::occupancy`], but measured against an arbitrary window

// journal.rs:L367:C143
// /// (e.g. a reporting window anchored at a frame's first invalidation).

// journal.rs:L368:C144
// /// Event spans are clamped to the window. Folded polls carry no

// journal.rs:L369:C145
// /// individual timestamps, so each flush's total is apportioned by how

// journal.rs:L370:C146
// /// much of its span overlaps the window — assuming the folded time is

// journal.rs:L371:C147
// /// spread uniformly across the span.

// journal.rs:L404:C148
// // A point-like flush lies either inside or outside the

// journal.rs:L405:C149
// // window.

// journal.rs:L422:C150
// /// The fraction of the interval the foreground spent working, in `0.0..=1.0`.

// journal.rs:L457:C151
// // Visibility and power changes clear `dirty_at`; `Window::refresh_visibility`

// journal.rs:L458:C152
// // re-records the frame from the window's actual dirty state afterwards.

// journal.rs:L508:C153
// // Idle boundaries require a retained event since the last boundary, not

// journal.rs:L509:C154
// // merely folded sub-floor polls. Sporadic wake-ups (timers, file

// journal.rs:L510:C155
// // watchers) leave the foreground idle after every tiny poll; a boundary

// journal.rs:L511:C156
// // for each would re-admit to the ring the very polls the fold keeps out

// journal.rs:L512:C157
// // of it, wrapping the ring within seconds. Folded-only work is discarded

// journal.rs:L513:C158
// // at true idle so unrelated wake-ups cannot accumulate toward a later

// journal.rs:L514:C159
// // frame budget. Polls remain folded while a frame or runnable is pending.

// journal.rs:L558:C160
// // A suspend that was notified after it happened must not be reported

// journal.rs:L559:C161
// // again by the suspend clock. A notification that precedes its

// journal.rs:L560:C162
// // suspend (macOS posts will-sleep up to 30 s early) leaves the clock

// journal.rs:L561:C163
// // to fire once more after wake, which only seals an empty interval.

// journal.rs:L566:C164
// /// Interrupts measurements, as a power notification would, if the system

// journal.rs:L567:C165
// /// suspended since the previous check. Measurements that end call this

// journal.rs:L568:C166
// /// before deciding whether to keep themselves, so a suspend during them

// journal.rs:L569:C167
// /// is detected even if its notification hasn't been handled yet.

// journal.rs:L570:C168
// //

// journal.rs:L571:C169
// // Power notifications arrive on the foreground thread, so work that was

// journal.rs:L572:C170
// // running when the system suspended finishes before its notification is

// journal.rs:L573:C171
// // handled (and on Windows the notification may never arrive).

// journal.rs:L586:C172
// /// Seals the open interval and invalidates all measurements in progress

// journal.rs:L587:C173
// /// at `at`, since they may span a suspend.

// journal.rs:L598:C174
// /// Whether work that started at `start` spans a sleep or a wake, and so

// journal.rs:L599:C175
// /// must not be measured as uninterrupted foreground work.

// journal.rs:L649:C176
// /// Publishes a point record that is neither work nor a boundary. Folded

// journal.rs:L650:C177
// /// polls stay folded: publishing them here would let them reach the

// journal.rs:L651:C178
// /// sealer even when [`Self::end_turn`] later discards folded-only work.

// journal.rs:L664:C179
// /// Seals retained work at a frame request that didn't draw. Like idle

// journal.rs:L665:C180
// /// boundaries, skips require a retained event since the last boundary:

// journal.rs:L666:C181
// /// platforms that request a frame every refresh would otherwise seal an

// journal.rs:L667:C182
// /// empty interval, and flush folded polls, on every idle refresh.

// journal.rs:L672:C183
// // Even a no-render callback can schedule or invalidate the next frame.

// journal.rs:L673:C184
// // Skipping does not establish that the window's pending demand is met.

// journal.rs:L737:C185
// /// Starts journaling on the calling thread. Called once by `App` construction

// journal.rs:L738:C186
// /// on the main thread; every other thread's recording calls are no-ops.

// journal.rs:L739:C187
// /// Idempotent so that multiple `App`s on one thread (tests) share one journal.

// journal.rs:L760:C188
// /// Restores the previous foreground journal on drop, so a test's writer

// journal.rs:L761:C189
// /// (turn depth, pending frames, retained-since-boundary state) never leaks

// journal.rs:L762:C190
// /// into a later test that happens to reuse the same test-harness thread.

// journal.rs:L778:C191
// /// Installs a fresh journal for the duration of a test, isolated from

// journal.rs:L779:C192
// /// whatever a previous test left on this thread. Used by tests outside this

// journal.rs:L780:C193
// /// module (e.g. `bench_context`) that need to observe journal entries

// journal.rs:L781:C194
// /// without interference from the shared per-thread journal.

// journal.rs:L813:C195
// /// Simulates the system spending `duration` suspended, as observed through

// journal.rs:L814:C196
// /// the suspend clock of journals using [`ForegroundJournalWriter::with_test_suspend_clock`].

// journal.rs:L822:C197
// /// Replaces the system suspend clock, so a real suspend during a test

// journal.rs:L823:C198
// /// can't interrupt its measurements.

// journal.rs:L845:C199
// // Visibility notifications delivered during sleep may have been missed.

// journal.rs:L862:C200
// /// Total time the system has spent suspended since boot, or `None` where no

// journal.rs:L863:C201
// /// clock provides it: the difference between a clock that counts suspended

// journal.rs:L864:C202
// /// time and one that doesn't. The suspend-excluding clock is read first so

// journal.rs:L865:C203
// /// read latency can't make the difference negative. Every read is served from

// journal.rs:L866:C204
// /// memory the kernel maps into the process, without a syscall.

// journal.rs:L869:C205
// // CLOCK_BOOTTIME is CLOCK_MONOTONIC plus time spent suspended:

// journal.rs:L870:C206
// // https://man7.org/linux/man-pages/man2/clock_gettime.2.html

// journal.rs:L880:C207
// // Declared here because libc deprecates its mach bindings, and these

// journal.rs:L881:C208
// // three functions don't justify a `mach2` dependency. `<mach/mach_time.h>`

// journal.rs:L882:C209
// // documents `mach_continuous_time` as "like mach_absolute_time, but

// journal.rs:L883:C210
// // advances during sleep", so both count the same ticks:

// journal.rs:L884:C211
// // https://github.com/apple-oss-distributions/xnu/blob/main/osfmk/mach/mach_time.h

// journal.rs:L899:C212
// // SAFETY: `info` is a valid, writable mach_timebase_info.

// journal.rs:L903:C213
// // SAFETY: neither function has preconditions.

// journal.rs:L905:C214
// // SAFETY: as above.

// journal.rs:L917:C215
// // SAFETY: `time` is a valid, writable timespec.

// journal.rs:L933:C216
// // SAFETY: `awake` is a valid, writable u64.

// journal.rs:L937:C217
// // SAFETY: no preconditions.

// journal.rs:L939:C218
// // Both count 100 ns units; unbiased interrupt time excludes sleep and

// journal.rs:L940:C219
// // hibernation:

// journal.rs:L941:C220
// // https://learn.microsoft.com/en-us/windows/win32/sysinfo/interrupt-time

// journal.rs:L961:C221
// /// Whether work that started at `start` spans a sleep or a wake. Such work

// journal.rs:L962:C222
// /// is dropped rather than measured.

// journal.rs:L976:C223
// /// Whether a frame sample that started at `start` was measured while the

// journal.rs:L977:C224
// /// window stayed visible and the system stayed awake.

// journal.rs:L991:C225
// // TODO(gpui-profiler): the turn brackets in the dispatchers and

// journal.rs:L992:C226
// // WindowProfiler are bare begin/end call pairs rather than uses of this

// journal.rs:L993:C227
// // guard. A caught unwind between a pair leaves `turn_depth` (and potentially

// journal.rs:L994:C228
// // the runnable counter) permanently unbalanced, which silently disables

// journal.rs:L995:C229
// // idle boundaries for the rest of the process. Zed aborts on panics so

// journal.rs:L996:C230
// // this is latent today, but gpui-as-a-library callers may catch unwinds;

// journal.rs:L997:C231
// // route all bracketing through this guard.

// journal.rs:L1012:C232
// // Observing before the turn's work takes its start time means a suspend

// journal.rs:L1013:C233
// // detected here never invalidates the work that follows it.

// journal.rs:L1100:C234
// // `users` ensures the entry is only read while no writer owns the slot and is

// journal.rs:L1101:C235
// // only written while no readers own it.

// journal.rs:L1122:C236
// // SAFETY: setting SLOT_WRITER from zero gives this writer exclusive

// journal.rs:L1123:C237
// // access to the slot until the Release store below.

// journal.rs:L1138:C238
// // SAFETY: a matching sequence means the slot was initialized for this

// journal.rs:L1139:C239
// // logical entry, and `guard` prevents the writer from overwriting it

// journal.rs:L1140:C240
// // until after the Copy.

// journal.rs:L1300:C241
// /// A cloneable handle to one foreground journal stream.

// journal.rs:L1301:C242
// ///

// journal.rs:L1302:C243
// /// Each collector has an independent cursor. Collectors briefly pin one slot

// journal.rs:L1303:C244
// /// at a time and never block recording; entries they could not observe are

// journal.rs:L1304:C245
// /// reported as discontinuities. Apps on the same foreground thread share the

// journal.rs:L1305:C246
// /// stream.

// journal.rs:L1322:C247
// /// Creates an independent collector that observes entries offered after

// journal.rs:L1323:C248
// /// this call.

// journal.rs:L1332:C249
// /// Entries returned by one [`ForegroundJournalCollector::collect_unseen`] call.

// journal.rs:L1335:C250
// /// Journal entries recorded since the previous drain, in recording order,

// journal.rs:L1336:C251
// /// including synthetic [`ForegroundJournalEntry::Discontinuity`] markers at

// journal.rs:L1337:C252
// /// unavailable logical positions.

// journal.rs:L1339:C253
// /// Entries unavailable to this collector because they were overwritten or

// journal.rs:L1340:C254
// /// could not be published after the fixed pending queue filled. This is the

// journal.rs:L1341:C255
// /// aggregate of the discontinuity markers in `entries`.

// journal.rs:L1345:C256
// /// Reads the foreground stream, tracking a cursor so each call to

// journal.rs:L1346:C257
// /// [`Self::collect_unseen`] returns only entries recorded since the previous

// journal.rs:L1347:C258
// /// call. Independent collectors do not affect each other.

// journal.rs:L1354:C259
// /// Returns entries recorded since the previous call (or since the

// journal.rs:L1355:C260
// /// collector was created), reporting how many were unavailable before this

// journal.rs:L1356:C261
// /// drain observed them.

// journal.rs:L1387:C262
// /// A pure state machine that groups foreground journal entries into

// journal.rs:L1388:C263
// /// [`FrameSnapshot`]s.

// journal.rs:L1389:C264
// ///

// journal.rs:L1390:C265
// /// Feed it drained entries in recording order. Work is carried across calls

// journal.rs:L1391:C266
// /// until an explicit [`IntervalBoundary`] arrives. Idle time before an

// journal.rs:L1392:C267
// /// interval's first event is excluded without relying on an elapsed-time

// journal.rs:L1393:C268
// /// heuristic.

// journal.rs:L1404:C269
// /// Creates a sealer whose first interval starts at `start` (typically

// journal.rs:L1405:C270
// /// the moment the consumer's collector was created).

// journal.rs:L1416:C271
// /// Accounts for a loss supplied outside a collector drain. Collector losses

// journal.rs:L1417:C272
// /// are already represented by ordered discontinuity entries.

// journal.rs:L1423:C273
// /// Processes a batch of drained entries, returning the snapshots completed

// journal.rs:L1424:C274
// /// by explicit boundaries. Work without a following boundary is carried

// journal.rs:L1425:C275
// /// over to subsequent calls.

// journal.rs:L1457:C276
// // Pending-frame state gates boundaries on the writer side;

// journal.rs:L1458:C277
// // the entries remain in the stream for consumers that want

// journal.rs:L1459:C278
// // dirty timing, but the sealer has no use for them.

// journal.rs:L1488:C279
// // Degrade gracefully at the cap: widen the last flush's span

// journal.rs:L1489:C280
// // instead of dropping poll time, at the cost of coarser

// journal.rs:L1490:C281
// // apportioning.
