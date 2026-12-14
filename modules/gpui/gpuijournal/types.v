// SPDX-License-Identifier: Apache-2.0
// Modified translation of Zed gpui/src/profiler/journal.rs at 1ee5d079.
module gpuijournal

// Timestamps and durations use unsigned monotonic nanoseconds. Native timing
// payloads retain their source metadata; names are owned copies of Rust's
// static names, so journal snapshots remain independent of adapter lifetimes.
pub const task_poll_floor = u64(100_000)
pub const frame_deadline = u64(1_000_000_000)
pub const min_detected_suspend = u64(50_000_000)
pub const max_interval_events = 16 * 1024
pub const max_pending_journal_entries = 64
pub const journal_allocation_budget = 4 * 1024 * 1024

pub enum PowerState {
	awake
	suspended
}

pub enum WindowVisibility {
	visible
	hidden
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
}

// BEGIN journal adapted comments
// journal translated L159
// Why a completed frame request did not draw a new frame.
// journal translated L162
// The callback completed without needing a new render.
// journal translated L164
// An inactive window deferred drawing.
// journal translated L166
// Thermal throttling deferred drawing.
// journal translated L168
// Low power mode deferred drawing.
// journal translated L170
// A scene animation's frame rate cap deferred presenting.
// END journal adapted comments
pub enum FrameSkipReason {
	no_render_needed
	inactive_frame_rate_limit
	thermal_frame_rate_limit
	low_power_frame_rate_limit
	animation_frame_rate_limit
}

pub enum ViewPhase {
	request_layout
	prepaint
	paint
}

pub struct Timestamp implements Copy {
pub:
	present bool
	nanos   u64
}

pub fn some_timestamp(nanos u64) Timestamp { return Timestamp{ present: true, nanos: nanos } }

pub struct SourceLocation implements IClone {
pub:
	file   string
	line   u32
	column u32
}

pub struct TaskTiming implements IClone {
pub:
	location SourceLocation
	spawned  u64
	start    u64
	end      u64
}

pub fn (timing &TaskTiming) poll_duration() u64 { return elapsed(timing.end, timing.start) }

pub struct ActionTiming implements IClone {
pub:
	name  string
	start u64
	end   u64
}

// BEGIN journal adapted comments
// journal translated L132
// Timing of one platform input dispatch on a window.
// journal translated L135
// The platform input variant dispatched (see
// journal translated L136
// `crate.PlatformInput.kind_name`).
// journal translated L138
// When the input dispatch started.
// journal translated L140
// When the input dispatch finished.
// journal translated L142
// Whether handling the input invalidated a window.
// END journal adapted comments
pub struct InputTiming implements IClone {
pub:
	kind                string
	start               u64
	end                 u64
	caused_invalidation bool
}

pub struct ViewTiming implements IClone {
pub:
	name          string
	phase         ViewPhase
	start         u64
	end           u64
	self_duration u64
}

pub struct DrawPhases implements Copy {
pub:
	request_layout u64
	prepaint       u64
	paint          u64
}

pub struct FrameTiming implements Copy {
pub:
	window_id        u64
	dirty_at         Timestamp
	invalidations    u64
	draw_start       u64
	draw_end         u64
	refresh_interval Timestamp
	signal_at        Timestamp
	phases           DrawPhases
}

pub struct PresentTiming implements Copy {
pub:
	window_id          u64
	present_start      u64
	present_end        u64
	animation_interval Timestamp
}

// BEGIN journal adapted comments
// journal translated L146
// A frame callback entering the foreground, without implying foreground work.
// journal translated L149
// The window receiving the callback.
// journal translated L151
// When the platform requested the callback, if its clock is supported.
// journal translated L153
// When foreground handling began.
// journal translated L155
// Whether the callback came from the platform or local scheduling.
// END journal adapted comments
pub struct PlatformSignal implements Copy {
pub:
	window_id  u64
	signal_at  Timestamp
	handled_at u64
	source     FrameRequestSource
}

// BEGIN journal adapted comments
// journal translated L174
// A completed frame request that returned without drawing a new frame.
// journal translated L177
// The window whose callback returned.
// journal translated L179
// When the foreground completed this callback.
// journal translated L181
// Why no new frame was drawn.
// END journal adapted comments
pub struct FrameSkipped implements Copy {
pub:
	window_id u64
	at        u64
	reason    FrameSkipReason
}

// BEGIN journal adapted comments
// journal translated L185
// Exact count and total duration of task polls below `task_poll_floor`.
// journal translated L188
// Number of polls below the floor.
// journal translated L190
// Total duration of polls below the floor.
// END journal adapted comments
pub struct PollSummary implements Copy {
pub mut:
	count u64
	total u64
}

// journal.rs:L195
pub fn (mut summary PollSummary) add(other PollSummary) {
	summary.count += other.count
	summary.total += other.total
}

// BEGIN journal adapted comments
// journal translated L201
// A flushed `PollSummary` and the tightest span containing its folded polls.
// journal translated L204
// The folded polls.
// journal translated L206
// When the first folded poll began.
// journal translated L208
// When the last folded poll ended.
// END journal adapted comments
pub struct SmallPollFlush implements Copy {
pub mut:
	summary PollSummary
	since   u64
	until   u64
}

// BEGIN journal adapted comments
// journal translated L212
// A newly drawn frame and the platform submission that completed its interval.
// journal translated L215
// The draw whose rendered scene was submitted.
// journal translated L217
// Work spent submitting that scene to the platform.
// END journal adapted comments
pub struct PresentedFrame implements Copy {
pub:
	frame        FrameTiming
	presentation PresentTiming
}

// BEGIN journal adapted comments
// journal translated L222
// Time from the frame's first invalidation through platform submission.
// END journal adapted comments
// journal.rs:L222
pub fn (presented &PresentedFrame) dirty_to_present_duration() ?u64 {
	if !presented.frame.dirty_at.present { return none }
	return elapsed(presented.presentation.present_end, presented.frame.dirty_at.nanos)
}

pub enum EventKind {
	task_poll
	action
	input
	draw
	view
	present
	small_polls
}

// BEGIN journal adapted comments
// journal translated L71
// One entry in the foreground stream.
// journal translated L72
// Documentation paragraph break.
// journal translated L73
// Events are recorded in completion order (ordered by their end time). An
// journal translated L74
// event that was in progress across a frame boundary (e.g. the task poll
// journal translated L75
// enclosing a draw) is recorded when it *ends*, with timestamps that may
// journal translated L76
// precede events recorded before it.
// journal translated L79
// A foreground task poll at least `task_poll_floor` long.
// journal translated L81
// A completed action handler.
// journal translated L83
// A dispatched platform input event.
// journal translated L85
// A completed window draw.
// journal translated L87
// One phase of drawing a view, recorded during the draw that contains it.
// journal translated L89
// Work spent submitting a frame to the platform.
// journal translated L91
// Aggregate of task polls below `task_poll_floor`, flushed before the
// journal translated L92
// next individually retained event or interval boundary.
// END journal adapted comments
pub struct ForegroundEvent implements IClone {
pub:
	kind         EventKind
	task         TaskTiming
	action       ActionTiming
	input        InputTiming
	frame        FrameTiming
	view         ViewTiming
	presentation PresentTiming
	flush        SmallPollFlush
}

// BEGIN journal adapted comments
// journal translated L1
// A journal of foreground work and the semantic boundaries between activity intervals.
// journal translated L2
// Documentation paragraph break.
// journal translated L3
// The foreground thread records task polls, action handlers, input dispatches,
// journal translated L4
// draws, and presentations as `ForegroundEvent`s in a bounded journal ring.
// journal translated L5
// Task polls shorter than `task_poll_floor` are folded into summaries, which
// journal translated L6
// bound the stream by the number of slow polls while preserving their exact
// journal translated L7
// count and total duration.
// journal translated L8
// Documentation paragraph break.
// journal translated L9
// Presentation, completed frame skips, and foreground idle are explicit
// journal translated L10
// `IntervalBoundary` entries in the same stream. Independent `ForegroundJournalCollector`s
// journal translated L11
// feed entries to `IntervalSealer`, a pure state machine that groups all work
// journal translated L12
// preceding each boundary into a `FrameSnapshot`. The sealer does not infer
// journal translated L13
// boundaries from elapsed time or from incidental event kinds such as draws.
// journal translated L36
// Task polls shorter than this are folded into a `PollSummary` instead of
// journal translated L97
// When the work described by this event began. For draws this is the
// journal translated L98
// start of the draw itself, not the frame's first invalidation.
// END journal adapted comments
// journal.rs:L97
pub fn (event &ForegroundEvent) start_time() u64 {
	return match event.kind {
		.task_poll { event.task.start }
		.action { event.action.start }
		.input { event.input.start }
		.draw { event.frame.draw_start }
		.view { event.view.start }
		.present { event.presentation.present_start }
		.small_polls { event.flush.since }
	}
}

// BEGIN journal adapted comments
// journal translated L111
// When the work described by this event ended.
// END journal adapted comments
// journal.rs:L111
pub fn (event &ForegroundEvent) end_time() u64 {
	return match event.kind {
		.task_poll { event.task.end }
		.action { event.action.end }
		.input { event.input.end }
		.draw { event.frame.draw_end }
		.view { event.view.end }
		.present { event.presentation.present_end }
		.small_polls { event.flush.until }
	}
}

// BEGIN journal adapted comments
// journal translated L124
// How long the work described by this event took. For
// journal translated L125
// `SmallPolls` this is the span the summary covers, not time
// journal translated L126
// spent polling; use the summary's `total` for occupancy.
// END journal adapted comments
// journal.rs:L124
pub fn (event &ForegroundEvent) duration() u64 {
	return elapsed(event.end_time(), event.start_time())
}

pub enum BoundaryKind {
	presented
	frame_skipped
	idle
	power_transition
}

// BEGIN journal adapted comments
// journal translated L230
// The semantic event that completed a foreground activity interval.
// journal translated L233
// A newly drawn frame was submitted to the platform.
// journal translated L235
// A callback completed without drawing, excluding reentrant callbacks.
// journal translated L237
// The foreground returned to an idle platform loop with no unexpired
// journal translated L238
// frame pending.
// journal translated L240
// When the foreground went idle.
// journal translated L243
// A system suspend interrupted the measurement interval, observed either
// journal translated L244
// through a power notification or through the suspend clock.
// journal translated L246
// When the foreground noticed the suspend, through a notification or
// journal translated L247
// the suspend clock.
// END journal adapted comments
pub struct IntervalBoundary implements Copy {
pub:
	kind      BoundaryKind
	presented PresentedFrame
	skipped   FrameSkipped
	ended_at  u64
}

// BEGIN journal adapted comments
// journal translated L253
// When the interval ended.
// END journal adapted comments
// journal.rs:L253
pub fn (boundary &IntervalBoundary) end_time() u64 {
	return match boundary.kind {
		.presented { boundary.presented.presentation.present_end }
		.frame_skipped { boundary.skipped.at }
		.idle, .power_transition { boundary.ended_at }
	}
}

// BEGIN journal adapted comments
// journal translated L262
// The first invalidation of the frame satisfied by this boundary, if any.
// END journal adapted comments
// journal.rs:L262
pub fn (boundary &IntervalBoundary) dirty_at() ?u64 {
	if boundary.kind == .presented && boundary.presented.frame.dirty_at.present {
		return boundary.presented.frame.dirty_at.nanos
	}
	return none
}

pub enum FrameStateKind {
	pending
	closed
}

// BEGIN journal adapted comments
// journal translated L271
// A control-plane change to one window's pending-frame state.
// journal translated L274
// The window has a frame waiting to be presented.
// journal translated L276
// The window waiting for presentation.
// journal translated L278
// When this frame generation first became dirty.
// journal translated L281
// The window closed, so any pending frame no longer blocks idle
// journal translated L282
// boundaries.
// journal translated L284
// The window that closed.
// journal translated L286
// When the window closed.
// END journal adapted comments
pub struct FrameStateChange implements Copy {
pub:
	kind      FrameStateKind
	window_id u64
	dirty_at  u64
	at        u64
}

pub enum EntryKind {
	event
	boundary
	frame_state
	platform_signal
	reentrant_frame_skipped
	discontinuity
}

// BEGIN journal adapted comments
// journal translated L291
// One item retained in the foreground journal.
// journal translated L294
// A completed piece of foreground work.
// journal translated L296
// A semantic interval boundary.
// journal translated L298
// A change to pending-frame state. This is metadata, not foreground work.
// journal translated L300
// A callback entering the foreground; not work or an interval boundary.
// journal translated L302
// A nested frame request deferred while an enclosing draw was still running.
// journal translated L304
// The window whose nested frame request was deferred.
// journal translated L306
// When the nested frame request was deferred.
// journal translated L309
// One or more logical entries were unavailable at this point in the
// journal translated L310
// stream. Consumers must not infer interval boundaries across this gap.
// journal translated L312
// Number of unavailable logical entries.
// END journal adapted comments
pub struct ForegroundJournalEntry implements IClone {
pub:
	kind        EntryKind
	event       ForegroundEvent
	boundary    IntervalBoundary
	frame_state FrameStateChange
	signal      PlatformSignal
	window_id   u64
	at          u64
pub mut:
	lost u64
}

// BEGIN journal adapted comments
// journal translated L317
// An immutable view of one sealed foreground interval, produced by
// journal translated L318
// `IntervalSealer`.
// journal translated L321
// When the interval started (the previous seal, or the end of the idle
// journal translated L322
// stretch preceding the interval's first event).
// journal translated L324
// The semantic event that completed the interval, including its metadata.
// journal translated L326
// Foreground work recorded during the interval, in completion order.
// journal translated L327
// `ForegroundEvent.SmallPolls` entries are collected into
// journal translated L328
// `small_polls` instead of appearing here.
// journal translated L330
// Span-tagged aggregates of task polls below `task_poll_floor`. Spans
// journal translated L331
// are retained so occupancy can apportion folded poll time to reporting
// journal translated L332
// windows narrower than the interval.
// journal translated L334
// Events lost to the interval's event cap, plus ring losses reported
// journal translated L335
// via `IntervalSealer.note_lost`.
// journal translated L337
// Whether the journal had an unobserved gap during this interval.
// END journal adapted comments
pub struct FrameSnapshot implements IClone {
pub:
	interval_start        u64
	boundary              IntervalBoundary
	events                []ForegroundEvent
	small_polls           []SmallPollFlush
	dropped_events        u64
	journal_discontinuous bool
}

// BEGIN journal adapted comments
// journal translated L1332
// Entries returned by one `ForegroundJournalCollector.collect_unseen` call.
// journal translated L1335
// Journal entries recorded since the previous drain, in recording order,
// journal translated L1336
// including synthetic `ForegroundJournalEntry.Discontinuity` markers at
// journal translated L1337
// unavailable logical positions.
// journal translated L1339
// Entries unavailable to this collector because they were overwritten or
// journal translated L1340
// could not be published after the fixed pending queue filled. This is the
// journal translated L1341
// aggregate of the discontinuity markers in `entries`.
// END journal adapted comments
pub struct DrainedEntries {
pub:
	entries []ForegroundJournalEntry
	lost    u64
}

fn elapsed(end u64, start u64) u64 { return if end >= start { end - start } else { u64(0) } }

fn later(a u64, b u64) u64 { return if a > b { a } else { b } }

fn earlier(a u64, b u64) u64 { return if a < b { a } else { b } }
