// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module hangdetector

import modules.gpui.gpuijournal as journal
import json2

const ms = u64(1_000_000)
const second = u64(1_000_000_000)

fn fixture_work_start(frame &journal.FrameTiming) ?u64 {
	if !frame.signal_at.present { return none }
	return if frame.dirty_at.present {
		later(frame.signal_at.nanos, frame.dirty_at.nanos)
	} else {
		frame.signal_at.nanos
	}
}

fn fixture_late(frame &journal.FrameTiming, submitted u64) ?bool {
	start := fixture_work_start(frame) or { return none }
	return elapsed(submitted, start) > frame.refresh_interval.nanos
}

fn fixture_dirty(frame &journal.FrameTiming) ?u64 {
	if !frame.dirty_at.present { return none }
	return elapsed(frame.draw_end, frame.dirty_at.nanos)
}

fn clock_zero() u64 { return 0 }

fn host() TimingHost {
	return TimingHost{ now: clock_zero, work_start: fixture_work_start, is_late: fixture_late, dirty_to_draw_duration: fixture_dirty }
}

fn action(name string, start u64, end u64) journal.ForegroundEvent {
	return journal.ForegroundEvent{ kind: .action, action: journal.ActionTiming{ name: name, start: start, end: end } }
}

fn input(kind string, start u64, end u64) journal.ForegroundJournalEntry {
	return journal.ForegroundJournalEntry{ kind: .event, event: journal.ForegroundEvent{ kind: .input, input: journal.InputTiming{ kind: kind, start: start, end: end } } }
}

fn test_active_time_ignores_passive_input_caps_and_suspension() {
	mut activity := ActiveUse{}
	assert activity.take(100 * second, 10 * second) == 0
	passive := input('mouse_move', 101 * second, 102 * second)
	activity.observe(&passive)
	assert !activity.was_active_during(101 * second, 103 * second)
	deliberate := input('key_down', 102 * second, 103 * second)
	activity.observe(&deliberate)
	assert activity.take(105 * second, 5 * second) == 3 * second
	assert activity.was_active_during(160 * second, 161 * second)
	assert activity.take(170 * second, 10 * second) == 10 * second
	suspend := journal.ForegroundJournalEntry{ kind: .boundary, boundary: journal.IntervalBoundary{ kind: .power_transition, ended_at: 180 * second } }
	activity.observe(&suspend)
	assert activity.take(181 * second, 100 * second) == 0
	assert activity.take(190 * second, 10 * second) == 0
	_ := activity.take(1000 * second, second)
	assert activity.recent_inputs.len == 0
}

fn test_threshold_wins_across_gaps_and_duration_order_is_stable() {
	dependencies := host()
	snapshot := journal.FrameSnapshot{ interval_start: 0, boundary: journal.IntervalBoundary{ kind: .idle, ended_at: 100 * ms }, journal_discontinuous: true, events: [
		action('first', 0, 40 * ms),
		action('second', 20 * ms, 60 * ms),
		action('short', 60 * ms, 65 * ms),
	] }
	incident := detect(snapshot, 30 * ms, 10 * ms, &dependencies) or { panic('missing threshold') }
	assert incident.trigger == .threshold
	assert incident.contributors.len == 2
	assert incident.contributors[0].action.name == 'first'
	assert incident.contributors[1].action.name == 'second'
}

fn frame_snapshot(discontinuous bool) journal.FrameSnapshot {
	frame := journal.FrameTiming{ dirty_at: journal.some_timestamp(10 * ms), signal_at: journal.some_timestamp(10 * ms), refresh_interval: journal.some_timestamp(16 * ms) }
	return journal.FrameSnapshot{ boundary: journal.IntervalBoundary{ kind: .presented, presented: journal.PresentedFrame{ frame: frame, presentation: journal.PresentTiming{ present_start: 40 * ms, present_end: 45 * ms } } }, journal_discontinuous: discontinuous, events: [
		action('before', 0, 10 * ms),
		action('inside', 10 * ms, 20 * ms),
		action('overlap', 35 * ms, 41 * ms),
		action('after', 40 * ms, 45 * ms),
	] }
}

fn test_late_frame_overlap_requires_a_continuous_journal() {
	dependencies := host()
	incident := detect(frame_snapshot(false), 100 * ms, 16 * ms, &dependencies) or { panic('missing late frame') }
	assert incident.trigger == .late_frame
	assert incident.contributors.len == 2
	assert incident.contributors[0].action.name == 'inside'
	assert incident.contributors[1].action.name == 'overlap'
	assert detect(frame_snapshot(true), 100 * ms, 16 * ms, &dependencies) == none
	blocking := journal.FrameSnapshot{ boundary: journal.IntervalBoundary{ kind: .idle, ended_at: 20 * ms }, events: [action('work', 0, 16 * ms)] }
	assert (detect(blocking, 100 * ms, 16 * ms, &dependencies) or { panic('missing blocking work') }).trigger == .blocking_work
}

fn test_serialization_caps_longest_contributors_but_orders_by_start() {
	dependencies := host()
	task := journal.ForegroundEvent{ kind: .task_poll, task: journal.TaskTiming{ location: journal.SourceLocation{ file: 'worker.v', line: 10 }, start: 110 * ms, end: 160 * ms } }
	input_event := journal.ForegroundEvent{ kind: .input, input: journal.InputTiming{ kind: 'key_down', start: 50 * ms, end: 120 * ms, caused_invalidation: true } }
	snapshot := journal.FrameSnapshot{ boundary: journal.IntervalBoundary{ kind: .idle, ended_at: 250 * ms }, events: [
		action('outer', 100 * ms, 200 * ms),
		input_event,
		task.clone(),
	] }
	incident := detect(snapshot, 40 * ms, 16 * ms, &dependencies) or { panic('incident') }
	assert nesting_depth(&task, &incident.snapshot.events) == 1
	serialized := convert_incident(0, &incident, 2, 100 * ms, &dependencies)
	assert serialized.phase == 'startup'
	assert serialized.measurement_version == 3
	assert serialized.start_ms == 50 && serialized.active_ms == 200
	assert serialized.stall_ms == 100
	assert serialized.busy_fraction == 0.75
	assert serialized.contributors.len == 2 && serialized.contributors_elided == 1
	assert serialized.contributors[0].kind == .input
	assert serialized.contributors[1].kind == .action
	assert serialized.event_count == 3
	text := serialized.to_json()
	_ := json2.decode[json2.Any](text.clone()) or { panic(err) }
	assert text.contains('"measurement_version":3')
	assert text.contains('"input_kind":"key_down"')
	assert !text.contains('"location"')
	assert as_millis(1_234_567) == 1.234
}

fn test_presented_empty_window_and_defensive_small_poll_serialization() {
	dependencies := host()
	incident := HangIncident{ snapshot: journal.FrameSnapshot{ interval_start: 7, boundary: journal.IntervalBoundary{ kind: .idle, ended_at: 7 } }, trigger: .late_frame }
	zero := convert_incident(0, &incident, 0, 7, &dependencies)
	assert zero.busy_fraction == 1 && zero.phase == 'steady'
	assert zero.contributors.len == 0 && zero.stall_ms == 0
	event := journal.ForegroundEvent{ kind: .small_polls, flush: journal.SmallPollFlush{ since: 2 * ms, until: 4 * ms } }
	serialized := convert_contributor(0, &event, 0, &dependencies)
	assert serialized.kind == .task_poll
	assert serialized.location.file == '<small poll summary>'
	assert serialized.duration_ms == 2
	frame_incident := detect(frame_snapshot(false), 100 * ms, 16 * ms, &dependencies) or { panic('late') }
	frame_serialized := convert_incident(0, &frame_incident, 5, none, &dependencies)
	assert frame_serialized.dirty_to_present_ms or { 0.0 } == 35
	assert frame_serialized.sealed_by == 'present'
}

fn test_detector_polls_real_journal_without_replaying_entries() {
	stream, mut publisher := journal.new_foreground_journal(32, 8)
	mut detector := new_detector(stream, 30 * ms, 16 * ms, host())
	assert detector.first_present_at() == none
	publisher.publish([input('key_down', 0, 40 * ms),
		journal.ForegroundJournalEntry{ kind: .boundary, boundary: journal.IntervalBoundary{ kind: .idle, ended_at: 50 * ms } }])
	incidents := detector.poll()
	assert incidents.len == 1
	assert incidents[0].during_active_use
	assert incidents[0].contributors[0].input.kind == 'key_down'
	assert detector.poll().len == 0
	publisher.publish([journal.ForegroundJournalEntry{ kind: .boundary, boundary: journal.IntervalBoundary{ kind: .presented, presented: journal.PresentedFrame{ presentation: journal.PresentTiming{ present_start: 60 * ms, present_end: 70 * ms } } } }])
	assert detector.poll().len == 0
	assert detector.first_present_at() or { 0 } == 70 * ms
}
