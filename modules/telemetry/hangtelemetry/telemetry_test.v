// vtest vflags: -ownership
module hangtelemetry

import modules.gpui.gpuijournal
import modules.gpui.hangdetector
import json2
import math
import sync.arc

const ms = u64(1_000_000)
const second = u64(1_000_000_000)

fn action(name string, duration u64) gpuijournal.ForegroundEvent {
	return gpuijournal.ForegroundEvent{ kind: .action, action: gpuijournal.ActionTiming{ name: name, start: 10 * ms, end: 10 * ms + duration } }
}
fn incident(contributors &[]gpuijournal.ForegroundEvent) hangdetector.HangIncident {
	return hangdetector.HangIncident{ snapshot: gpuijournal.FrameSnapshot{ boundary: gpuijournal.IntervalBoundary{ kind: .idle, ended_at: 200 * ms }, events: contributors.clone() }, contributors: contributors.clone() }
}
fn serialized(stall f64, trigger hangdetector.HangTrigger, active bool, name string) hangdetector.SerializedHangIncident {
	return hangdetector.SerializedHangIncident{ measurement_version: 3, phase: name, trigger: trigger, during_active_use: active, start_ms: 10, active_ms: stall, stall_ms: stall, sealed_by: 'idle', busy_fraction: 1, event_count: 1 }
}
fn test_threshold_configuration_and_all_contributor_names() {
	$if debug {
		$if windows { assert hang_threshold() == 30 * second } $else { assert hang_threshold() == 5 * second }
		assert frame_budget() == 100 * ms
	} $else { assert hang_threshold() == 100 * ms; assert frame_budget() == 16_666_667 }
	assert monitor_config().interval == second
	assert contributor_name(&gpuijournal.ForegroundEvent{ kind: .task_poll, task: gpuijournal.TaskTiming{ location: gpuijournal.SourceLocation{ file: 'a:b.v', line: 12 } } }) == 'task:a:b.v:12'
	assert contributor_name(&gpuijournal.ForegroundEvent{ kind: .input, input: gpuijournal.InputTiming{ kind: 'key_down' } }) == 'input:key_down'
	assert contributor_name(&gpuijournal.ForegroundEvent{ kind: .draw }) == 'draw'
	assert contributor_name(&gpuijournal.ForegroundEvent{ kind: .present }) == 'present'
	assert contributor_name(&gpuijournal.ForegroundEvent{ kind: .small_polls }) == 'small_polls'
}
fn test_contributor_duplicate_incidents_self_time_rounding_and_reset() {
	mut reporter := new_reporter(0)
	for i in 0 .. 30 {
		mut contributors := [action('paste', 40 * ms), gpuijournal.ForegroundEvent{ kind: .input, input: gpuijournal.InputTiming{ kind: 'key', end: 41 * ms } }]
		if i == 0 { contributors << action('paste', 10 * ms) }
		add_sources(mut reporter, contributors)
	}
	view := gpuijournal.ForegroundEvent{ kind: .view, view: gpuijournal.ViewTiming{ name: 'Preview', phase: .prepaint, start: 0, end: 12 * ms, self_duration: 9_123_567 } }
	add_sources(mut reporter, [view])
	event := reporter.take_event(60 * second)
	assert event.contributor_totals[0].name == 'input:key'
	assert event.contributor_totals[0].incidents == 30 && event.contributor_totals[0].total_ms == 1230
	assert event.contributor_totals[1].incidents == 30 && event.contributor_totals[1].total_ms == 1210
	assert event.contributor_totals[2].name == 'view:Preview:prepaint'
	assert event.contributor_totals[2].total_ms == 9.124
	assert reporter.take_event(61 * second).contributor_totals.len == 0
}
fn test_contributor_tracking_cap_retains_known_names_and_counts_each_untracked_occurrence() {
	mut reporter := new_reporter(0)
	for i in 0 .. max_tracked_contributors { add_sources(mut reporter, [action('task${i}', u64(i + 1) * ms)]) }
	add_sources(mut reporter, [action('extra', ms), action('extra', ms), action('task0', 1000 * ms)])
	event := reporter.take_event(1)
	assert event.contributor_totals.len == 20
	assert event.contributor_totals_elided == 494
	assert event.contributor_totals[0].name == 'action:task0'
	assert event.contributor_totals[0].incidents == 2 && event.contributor_totals[0].total_ms == 1001
}
fn test_largest_incidents_stable_ties_histogram_and_trigger_counts() {
	mut reporter := new_reporter(0)
	for i in 0 .. 12 { reporter.add(serialized(f64(i), if i % 2 == 0 { .late_frame } else { .threshold }, i % 3 == 0, '${i}')) }
	event := reporter.take_event(2 * second)
	assert event.incidents.len == 10 && event.incidents[0].stall_ms == 11 && event.incidents[9].stall_ms == 2
	assert event.incident_counts[.threshold].count == 6 && event.incident_counts[.late_frame].count == 6
	assert event.stall_buckets[0] == 12 && event.stall_max_ms == 11
	for i in 0 .. 12 { reporter.add(serialized(10, .blocking_work, true, '${i}')) }
	ties := reporter.take_event(3 * second)
	assert ties.incidents[0].phase == '0' && ties.incidents[9].phase == '9'
	assert ties.incident_counts[.blocking_work].active_count == 12
	assert reporter.take_event(4 * second).incident_counts.len == 0
}
fn test_stall_bucket_boundaries_saturating_float_cast_and_total_order() {
	mut reporter := new_reporter(0)
	for stall in [-1.0, 0.0, 50.0, 50.01, 100.0, 10000.01, math.inf(1), math.nan()] { reporter.add(serialized(stall, .threshold, false, 'steady')) }
	event := reporter.take_event(0)
	assert event.stall_buckets[0] == 4 && event.stall_buckets[1] == 2 && event.stall_buckets[8] == 2
	assert event.stall_max_ms == u64(18446744073709551615)
	assert math.is_nan(event.incidents[0].stall_ms)
	assert math.is_inf(event.incidents[1].stall_ms, 1)
	assert total_cmp(-0.0, 0.0) == -1
}

struct Record { mut: events []FlexibleEvent observations []int contributor_counts []int }
struct RecordCell { mut: value shared Record }
struct RecordingSink { records arc.Arc[RecordCell] }
fn (mut sink RecordingSink) send(event FlexibleEvent) { cell := sink.records.get(); lock cell.value { cell.value.events << event } }
struct RecordingObserver { records arc.Arc[RecordCell] }
fn (mut observer RecordingObserver) observe(incidents &[]hangdetector.SerializedHangIncident) {
	cell := observer.records.get()
	lock cell.value { cell.value.observations << incidents.len; cell.value.contributor_counts << incidents[0].contributors.len }
}
struct ManualClock { time arc.Atomic[u64] }
fn (clock &ManualClock) now() u64 { return clock.time.load() }
struct FixtureMonitor { mut: values []HangTelemetry config MonitorConfig }
fn (mut app FixtureMonitor) start_monitor(config MonitorConfig, telemetry HangTelemetry) ! { app.config = config; app.values << telemetry }
fn exercise_monitor(records arc.Arc[RecordCell], clock arc.Atomic[u64]) {
	initial := new_telemetry(0, RecordingSink{ records: records.clone() }, Dependencies{ clock: ManualClock{ time: clock.clone() } })
	telemetry := with_incident_observer(initial, RecordingObserver{ records: records.clone() })
	mut monitor := FixtureMonitor{}
	telemetry.start(mut monitor) or { panic(err) }
	assert monitor.config.interval == second
	clock.store(send_interval)
	monitor.values[0].handle_poll(MonitorPoll{ active_time: 1_999_999_999 })
	cell := records.get()
	rlock cell.value { assert cell.value.events.len == 0 && cell.value.observations.len == 0 }
	mut contributors := []gpuijournal.ForegroundEvent{}
	for i in 0 .. 12 { contributors << action('cause${i}', 100 * ms) }
	clock.store(send_interval + 1)
	monitor.values[0].handle_poll(MonitorPoll{ incidents: [incident(&contributors)], active_time: second, first_present_at: 5 * ms })
	monitor.values[0].handle_poll(MonitorPoll{ reason: .flush })
}
fn test_monitor_ownership_observer_cap_strict_interval_empty_flush_and_wire_shape() {
	records := arc.new(RecordCell{})
	clock := arc.new_atomic(u64(0))
	exercise_monitor(records.clone(), clock.clone())
	assert records.strong_count() == 1
	cell := records.get()
	rlock cell.value {
		assert cell.value.observations == [1] && cell.value.contributor_counts == [8]
		assert cell.value.events.len == 2
		assert cell.value.events[0].event_type == 'Hang Incidents'
		assert property_number(&cell.value.events[0], 'report_window_seconds') == 1800
		assert property_number(&cell.value.events[0], 'active_seconds') == 2
		assert property_number(&cell.value.events[0], 'measurement_version') == 3
		assert property_number(&cell.value.events[0], 'total_incidents') == 1
		assert property_number(&cell.value.events[0], 'stall_ms_le_100') == 1
		assert property_length(&cell.value.events[1], 'incidents') == 0
		assert property_number(&cell.value.events[1], 'total_incidents') == 0
		assert property_number(&cell.value.events[1], 'report_window_seconds') == 0
	}
}
fn fail_incidents(_ &[]hangdetector.SerializedHangIncident) !json2.Any { return error('incidents unavailable') }
fn fail_totals(_ &[]ContributorTotal) !json2.Any { return error('totals unavailable') }
fn quiet_log(_ &string) {}
fn test_serialization_failure_becomes_null_without_losing_counts() {
	mut reporter := new_reporter(0)
	reporter.add(serialized(125, .threshold, true, 'steady'))
	host := SerializationHost{ incidents: fail_incidents, contributors: fail_totals, log_error: quiet_log }
	event := reporter.take_event(second).into_flexible_event(&host)
	assert property_null(&event, 'incidents')
	assert property_null(&event, 'contributor_totals')
	assert property_number(&event, 'total_incidents') == 1
	assert property_number(&event, 'active_threshold_incidents') == 1
	assert property_number(&event, 'late_frame_incidents') == 0
}

fn add_sources(mut reporter Reporter, contributors []gpuijournal.ForegroundEvent) { raw := incident(&contributors); reporter.add_contributors(&raw) }
fn property_number(event &FlexibleEvent, key string) u64 { value := event.event_properties[key] or { panic('missing property') }; return value.u64() }
fn property_null(event &FlexibleEvent, key string) bool { value := event.event_properties[key] or { panic('missing property') }; return value is json2.Null }
fn property_length(event &FlexibleEvent, key string) int { value := event.event_properties[key] or { panic('missing property') }; if value is []json2.Any { return value.len }; panic('not an array') }

fn test_contributor_wire_preserves_unsigned_counts_and_nonfinite_durations() {
	totals := [
		ContributorTotal{ name: 'action:"paste"', incidents: max_u64, total_ms: 12.345 },
		ContributorTotal{ name: 'draw', incidents: 2, total_ms: math.inf(1) },
		ContributorTotal{ name: 'present', incidents: 3, total_ms: math.nan() },
	]
	encoded := serialize_contributor_values(&totals)!
	values := encoded.as_array()
	assert values.len == 3
	first := values[0].as_map()
	assert first['name']!.str() == 'action:"paste"'
	assert json2.encode(first['incidents']!) == '18446744073709551615'
	assert first['total_ms']!.f64() == 12.345
	for i in 1 .. 3 {
		fields := values[i].as_map()
		duration := fields['total_ms']!
		assert duration is json2.Null
		assert fields['incidents']!.u64() == u64(i + 1)
	}
}
