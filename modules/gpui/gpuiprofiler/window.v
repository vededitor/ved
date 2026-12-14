// SPDX-License-Identifier: Apache-2.0
module gpuiprofiler

import log

pub struct InputLatencySnapshot implements IClone {
pub:
	latency_histogram          Histogram
	events_per_frame_histogram Histogram
	mid_draw_events_dropped    u64
}

enum ActivityKind {
	input
	draw
}

struct WindowActivity implements IClone {
	kind       ActivityKind
	started_at Instant
	input_kind string
}

struct ActiveAction implements IClone {
	name  string
	start Instant
}

pub struct WindowProfiler implements Drop {
	window_id u64
mut:
	runtime                    Profiler
	actions                    ActionService
	active_activities          []WindowActivity
	active_actions             []ActiveAction
	dirty_to_present_histogram Histogram
	draw_duration_histogram    Histogram
	present_interval_histogram Histogram
	first_input_at             ?Instant
	pending_input_count        u64
	input_latency_histogram    Histogram
	events_per_frame_histogram Histogram
	mid_draw_events_dropped    u64
	last_present_at            ?Instant
	animating_at_last_present  bool
	throttled_since_present    bool
	pending_frame              ?FrameTiming
	refresh_interval           ?Duration
	frame_signal_at            ?Instant
	by_refresh_interval        []RefreshIntervalFrames
	empty_histogram            Histogram
	draw_phases                DrawPhases
	nested_view_time           []Duration
}

pub fn new_window_profiler(window_id u64, runtime Profiler, factory &HistogramFactory, actions ActionService) !WindowProfiler {
	if !runtime.inner.get().enabled {
		return error('gpuiprofiler: WindowProfiler requires the profiler feature')
	}
	dirty := new_histogram(factory, 3) or { return error('Failed to create dirty-to-present histogram: ${err}') }
	draw := new_histogram(factory, 3) or { return error('Failed to create draw duration histogram: ${err}') }
	interval := new_histogram(factory, 3) or { return error('Failed to create present interval histogram: ${err}') }
	input := new_histogram(factory, 3) or { return error('Failed to create input latency histogram: ${err}') }
	input_events := new_histogram(factory, 3) or { return error('Failed to create events per frame histogram: ${err}') }
	empty := new_histogram(factory, 3) or { return error('Failed to create frame histogram: ${err}') }
	profiler := WindowProfiler{ window_id: window_id, runtime: runtime, actions: actions, dirty_to_present_histogram: dirty, draw_duration_histogram: draw, present_interval_histogram: interval, input_latency_histogram: input, events_per_frame_histogram: input_events, empty_histogram: empty }
	inner := profiler.runtime.inner.get()
	inner.journal.emit(JournalEntry{ kind: .frame_pending, window_id: window_id, start: inner.clock.instant() })!
	return profiler
}

pub fn (mut window WindowProfiler) begin_input(kind string) ! {
	inner := window.runtime.inner.get()
	inner.journal.emit(JournalEntry{ kind: .begin_foreground })!
	window.active_activities << WindowActivity{ kind: .input, started_at: inner.clock.instant(), input_kind: kind }
}

pub fn (mut window WindowProfiler) end_input(caused_invalidation bool) ! {
	inner := window.runtime.inner.get()
	if window.active_activities.len == 0 {
		assert false, 'input activity must be the current window activity'
		inner.journal.emit(JournalEntry{ kind: .end_foreground })!
		return
	}
	activity := window.active_activities.pop()
	if activity.kind != .input {
		assert false, 'input activity must be the current window activity'
		inner.journal.emit(JournalEntry{ kind: .end_foreground })!
		return
	}
	if !inner.journal.power_interrupted_since(activity.started_at)! {
		inner.journal.emit(JournalEntry{ kind: .input, name: activity.input_kind.clone(), start: activity.started_at, end: inner.clock.instant(), caused_invalidation: caused_invalidation })!
	}
	inner.journal.emit(JournalEntry{ kind: .end_foreground })!
	if !caused_invalidation || !inner.journal.frame_sample_is_valid(window.window_id, activity.started_at)! {
		return
	}
	if first := window.first_input_at {
		if !inner.journal.frame_sample_is_valid(window.window_id, first)! {
			window.first_input_at = none
			window.pending_input_count = 0
		}
	}
	mut during_draw := false
	for index in 0 .. window.active_activities.len {
		if window.active_activities[index].kind == .draw {
			during_draw = true
			break
		}
	}
	if during_draw {
		window.mid_draw_events_dropped++
	} else {
		if window.first_input_at == none { window.first_input_at = activity.started_at }
		window.pending_input_count++
	}
}

pub fn (mut window WindowProfiler) begin_action_handler(action u64) ! {
	inner := window.runtime.inner.get()
	inner.journal.emit(JournalEntry{ kind: .begin_foreground })!
	name := window.actions.begin(window.actions.resource.get(), action)!
	window.active_actions << ActiveAction{ name: name, start: inner.clock.instant() }
}

pub fn (mut window WindowProfiler) end_action_handler() ! {
	window.actions.save(window.actions.resource.get())!
	inner := window.runtime.inner.get()
	if window.active_actions.len == 0 {
		assert false, 'action handler must be begun before it ends'
		inner.journal.emit(JournalEntry{ kind: .end_foreground })!
		return
	}
	action := window.active_actions.pop()
	if !inner.journal.power_interrupted_since(action.start)! {
		inner.journal.emit(JournalEntry{ kind: .action, name: action.name.clone(), start: action.start, end: inner.clock.instant() })!
	}
	inner.journal.emit(JournalEntry{ kind: .end_foreground })!
}

pub fn (mut window WindowProfiler) record_frame_throttled() {
	window.throttled_since_present = true
}

pub fn (mut window WindowProfiler) record_frame_signal(signal_at ?Instant) {
	window.frame_signal_at = signal_at
}

pub fn (mut window WindowProfiler) set_refresh_interval(interval ?Duration) {
	window.refresh_interval = interval
}

pub fn (mut window WindowProfiler) begin_draw() ! {
	inner := window.runtime.inner.get()
	inner.journal.emit(JournalEntry{ kind: .begin_foreground })!
	start := inner.clock.instant()
	inner.journal.emit(JournalEntry{ kind: .frame_pending, window_id: window.window_id, start: start })!
	window.active_activities << WindowActivity{ kind: .draw, started_at: start }
}

pub fn (mut window WindowProfiler) record_draw_phases(phases DrawPhases) {
	window.draw_phases = phases
}

pub fn (mut window WindowProfiler) begin_view() Instant {
	window.nested_view_time << Duration{}
	return window.runtime.inner.get().clock.instant()
}

pub fn (mut window WindowProfiler) end_view(start Instant, name string, phase ViewPhase) ! {
	inner := window.runtime.inner.get()
	end := inner.clock.instant()
	duration := end.saturating_duration_since(start)
	nested := if window.nested_view_time.len > 0 {
		window.nested_view_time.pop()
	} else {
		Duration{}
	}
	if window.nested_view_time.len > 0 {
		last := window.nested_view_time.len - 1
		window.nested_view_time[last] = window.nested_view_time[last].add(duration)
	}
	self_duration := duration.saturating_sub(nested)
	if self_duration.cmp(duration_from_micros(500)) >= 0 {
		inner.journal.emit(JournalEntry{ kind: .view, name: name, phase: phase, start: start, end: end, self_duration: self_duration })!
	}
}

pub fn (mut window WindowProfiler) end_draw(dirty_at ?Instant, invalidations u64) !Duration {
	inner := window.runtime.inner.get()
	if window.active_activities.len == 0 {
		assert false, 'draw activity must be the current window activity'
		inner.journal.emit(JournalEntry{ kind: .end_foreground })!
		return Duration{}
	}
	activity := window.active_activities.pop()
	if activity.kind != .draw {
		assert false, 'draw activity must be the current window activity'
		inner.journal.emit(JournalEntry{ kind: .end_foreground })!
		return Duration{}
	}
	draw_end := inner.clock.instant()
	signal_at := window.frame_signal_at
	window.frame_signal_at = none
	mut dirty := ?Instant(none)
	if at := dirty_at {
		if inner.journal.frame_sample_is_valid(window.window_id, at)! { dirty = at }
	}
	frame := FrameTiming{ window_id: window.window_id, dirty_at: dirty, invalidations: invalidations, draw_start: activity.started_at, draw_end: draw_end, refresh_interval: window.refresh_interval, signal_at: signal_at, phases: window.draw_phases }
	window.draw_phases = DrawPhases{}
	duration := frame.draw_duration()
	if !inner.journal.power_interrupted_since(activity.started_at)! {
		window.record_draw_timing(frame)!
	}
	inner.journal.emit(JournalEntry{ kind: .end_foreground })!
	return duration
}

pub fn (mut window WindowProfiler) record_present(start Instant, end Instant, active bool, next_scheduled bool, scene_animating bool) ! {
	window.record_present_at(start, end, active, next_scheduled, scene_animating)!
}

pub fn (window &WindowProfiler) input_latency_snapshot() InputLatencySnapshot {
	return InputLatencySnapshot{ latency_histogram: window.input_latency_histogram.clone(), events_per_frame_histogram: window.events_per_frame_histogram.clone(), mid_draw_events_dropped: window.mid_draw_events_dropped }
}

pub fn (window &WindowProfiler) frame_duration_snapshot() FrameDurationSnapshot {
	return FrameDurationSnapshot{ dirty_to_present_histogram: window.dirty_to_present_histogram.clone(), draw_duration_histogram: window.draw_duration_histogram.clone(), present_interval_histogram: window.present_interval_histogram.clone(), by_refresh_interval: window.by_refresh_interval.clone() }
}

fn (mut window WindowProfiler) frames_for(interval ?Duration) int {
	for index in 0 .. window.by_refresh_interval.len {
		if window.by_refresh_interval[index].refresh_interval == interval { return index }
	}
	window.by_refresh_interval << new_refresh_interval_frames(interval, &window.empty_histogram)
	return window.by_refresh_interval.len - 1
}

fn (mut window WindowProfiler) record_present_at(start Instant, end Instant, active bool, next_scheduled bool, scene_animating bool) ! {
	inner := window.runtime.inner.get()
	throttled := window.throttled_since_present
	window.throttled_since_present = false
	mut responded_to_input := false
	first_input := window.first_input_at
	window.first_input_at = none
	if first := first_input {
		if !throttled && inner.journal.frame_sample_is_valid(window.window_id, first)! {
			responded_to_input = true
			window.input_latency_histogram.record(end.duration_since(first).as_nanos_u64_wrapping()) or {}
			if window.pending_input_count > 0 {
				window.events_per_frame_histogram.record(window.pending_input_count) or {}
			}
		}
	}
	window.pending_input_count = 0
	mut frame := FrameTiming{ window_id: window.window_id }
	mut has_frame := false
	if saved := window.pending_frame {
		if inner.journal.frame_sample_is_valid(window.window_id, saved.draw_start)! {
			mut dirty := ?Instant(none)
			if at := saved.dirty_at {
				if !throttled && inner.journal.frame_sample_is_valid(window.window_id, at)! {
					dirty = at
				}
			}
			frame = FrameTiming{ window_id: saved.window_id, dirty_at: dirty, invalidations: saved.invalidations, draw_start: saved.draw_start, draw_end: saved.draw_end, refresh_interval: saved.refresh_interval, signal_at: saved.signal_at, phases: saved.phases }
			has_frame = true
		}
	}
	window.pending_frame = none
	is_animation := has_frame || scene_animating
	mut animation_interval := ?Duration(none)
	if is_animation && window.animating_at_last_present && active {
		if last := window.last_present_at {
			if inner.journal.frame_sample_is_valid(window.window_id, last)! {
				animation_interval = end.duration_since(last)
			}
		}
	}
	present := PresentTiming{ window_id: window.window_id, present_start: start, present_end: end, animation_interval: animation_interval }
	inner.journal.emit(JournalEntry{
		kind:    .present
		present: present
		frame:   if has_frame {
			?FrameTiming(frame)
		} else {
			?FrameTiming(none)
		}
	})!
	if is_animation {
		if interval := animation_interval {
			window.present_interval_histogram.record(interval.as_nanos_u64_wrapping()) or {}
		}
		window.last_present_at = end
		window.animating_at_last_present = next_scheduled && active
	}
	if !has_frame { return }
	index := window.frames_for(frame.refresh_interval)
	window.by_refresh_interval[index].record_presented_frame(&frame, &present, responded_to_input)
	if dirty := frame.dirty_at {
		window.dirty_to_present_histogram.record(end.duration_since(dirty).as_nanos_u64_wrapping()) or { log.error('failed to record dirty-to-present frame timing: ${err}') }
	}
	window.runtime.record_frame_event(FrameEvent(present))
}

fn (mut window WindowProfiler) record_draw_timing(timing FrameTiming) ! {
	window.record_draw_duration(timing.draw_duration())
	index := window.frames_for(timing.refresh_interval)
	window.by_refresh_interval[index].frames_drawn++
	record_duration(mut window.by_refresh_interval[index].draw_duration, timing.draw_duration())
	window.pending_frame = timing
	window.runtime.record_frame_event(FrameEvent(timing))
	window.runtime.inner.get().journal.emit(JournalEntry{ kind: .draw, frame: timing })!
}

fn (mut window WindowProfiler) record_draw_duration(duration Duration) {
	window.draw_duration_histogram.record(duration.as_nanos_u64_wrapping()) or {}
}

fn (mut window WindowProfiler) drop() {
	window.runtime.inner.get().journal.emit(JournalEntry{ kind: .window_closed, window_id: window.window_id }) or { log.error(err.msg()) }
	unsafe {
		window.active_activities.free()
		window.active_actions.free()
		window.by_refresh_interval.free()
		window.nested_view_time.free()
	}
	window.dirty_to_present_histogram.drop()
	window.draw_duration_histogram.drop()
	window.present_interval_histogram.drop()
	window.input_latency_histogram.drop()
	window.events_per_frame_histogram.drop()
	window.empty_histogram.drop()
	window.actions.resource.drop()
	window.runtime.inner.drop()
}
