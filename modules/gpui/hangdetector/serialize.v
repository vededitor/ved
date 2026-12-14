// SPDX-License-Identifier: Apache-2.0
module hangdetector

import modules.gpui.gpuijournal
import math
import json2

// Milliseconds at microsecond precision, rather than binary floating tail noise.
pub fn as_millis(duration u64) f64 { return f64(duration / 1000) / 1000.0 }

pub fn convert_incident(startup u64, incident &HangIncident, max_contributors int, first_present_at ?u64, host &TimingHost) SerializedHangIncident {
	if max_contributors < 0 { panic('max_contributors must be non-negative') }
	snapshot := &incident.snapshot
	start, end := incident.active_window()
	active := elapsed(end, start)
	busy_fraction := if active == 0 {
		1.0
	} else {
		math.min(f64(snapshot.occupancy_within(start, end)) / f64(active), 1.0)
	}
	phase := if first := first_present_at {
		if start >= first { 'steady' } else { 'startup' }
	} else {
		'startup'
	}
	mut dirty_to_present := ?f64(none)
	if snapshot.boundary.kind == .presented {
		if duration := snapshot.boundary.presented.dirty_to_present_duration() {
			dirty_to_present = as_millis(duration)
		}
	}
	sealed_by := match snapshot.boundary.kind {
		.presented { 'present' }
		.frame_skipped { 'frame_skipped' }
		.idle { 'idle' }
		.power_transition { 'power_transition' }
	}
	kept_count := if incident.contributors.len < max_contributors {
		incident.contributors.len
	} else {
		max_contributors
	}
	mut indices := []int{len: kept_count, init: index}
	for i in 1 .. indices.len {
		index := indices[i]
		mut j := i
		for j > 0 && incident.contributors[indices[j - 1]].start_time() > incident.contributors[index].start_time() {
			indices[j] = indices[j - 1]
			j--
		}
		indices[j] = index
	}
	mut contributors := []SerializedHangContributor{cap: kept_count}
	for index in indices {
		event := &incident.contributors[index]
		contributors << convert_contributor(startup, event, nesting_depth(event, &snapshot.events), host)
	}
	summary := snapshot.small_poll_summary()
	return SerializedHangIncident{
		measurement_version:   measurement_version
		phase:                 phase
		trigger:               incident.trigger
		during_active_use:     incident.during_active_use
		start_ms:              as_millis(elapsed(start, startup))
		active_ms:             as_millis(active)
		stall_ms:              if incident.contributors.len > 0 {
			as_millis(incident.contributors[0].duration())
		} else {
			0.0
		}
		dirty_to_present_ms:   dirty_to_present
		sealed_by:             sealed_by
		busy_fraction:         math.round(busy_fraction * 1000.0) / 1000.0
		event_count:           snapshot.events.len
		small_poll_count:      summary.count
		small_poll_total_ms:   as_millis(summary.total)
		dropped_events:        snapshot.dropped_events
		journal_discontinuous: snapshot.journal_discontinuous
		contributors:          contributors
		contributors_elided:   incident.contributors.len - kept_count
	}
}

// Identical spans do not contain each other; nesting uses strict containment.
pub fn nesting_depth(event &gpuijournal.ForegroundEvent, events &[]gpuijournal.ForegroundEvent) int {
	start, end := event.start_time(), event.end_time()
	mut depth := 0
	for other in events {
		other_start, other_end := other.start_time(), other.end_time()
		if other_start <= start && end <= other_end && (other_start < start || end < other_end) {
			depth++
		}
	}
	return depth
}

pub fn convert_contributor(startup u64, event &gpuijournal.ForegroundEvent, depth int, host &TimingHost) SerializedHangContributor {
	start := as_millis(elapsed(event.start_time(), startup))
	duration := as_millis(event.duration())
	match event.kind {
		.task_poll {
			return SerializedHangContributor{ kind: .task_poll, location: event.task.location.clone(), start_ms: start, duration_ms: duration, depth: depth }
		}
		.action {
			return SerializedHangContributor{ kind: .action, name: event.action.name.clone(), start_ms: start, duration_ms: duration, depth: depth }
		}
		.input {
			return SerializedHangContributor{ kind: .input, input_kind: event.input.kind.clone(), start_ms: start, duration_ms: duration, depth: depth, caused_invalidation: event.input.caused_invalidation }
		}
		.draw {
			mut dirty := ?f64(none)
			if d := host.dirty_to_draw_duration(&event.frame) { dirty = as_millis(d) }
			return SerializedHangContributor{ kind: .draw, window_id: event.frame.window_id, start_ms: start, duration_ms: duration, depth: depth, dirty_to_draw_ms: dirty, invalidations: event.frame.invalidations, request_layout_ms: as_millis(event.frame.phases.request_layout), prepaint_ms: as_millis(event.frame.phases.prepaint), paint_ms: as_millis(event.frame.phases.paint) }
		}
		.view {
			return SerializedHangContributor{ kind: .view, name: event.view.name.clone(), phase: event.view.phase.str(), start_ms: start, duration_ms: duration, depth: depth, self_ms: as_millis(event.view.self_duration) }
		}
		.present {
			return SerializedHangContributor{ kind: .present, window_id: event.presentation.window_id, start_ms: start, duration_ms: duration, depth: depth }
		}
		.small_polls {
			// The sealer normally folds these away. Serialize defensively as an
			// unnamed poll spanning the flush, instead of panicking.
			return SerializedHangContributor{ kind: .task_poll, location: gpuijournal.SourceLocation{ file: '<small poll summary>' }, start_ms: start, duration_ms: duration, depth: depth }
		}
	}
}

pub fn (value &SerializedHangContributor) to_json() string {
	mut fields := {
		'kind':        json2.encode(value.kind.str())
		'start_ms':    json2.encode(value.start_ms)
		'duration_ms': json2.encode(value.duration_ms)
		'depth':       value.depth.str()
	}
	match value.kind {
		.task_poll { fields['location'] = json2.encode(value.location.clone()) }
		.action { fields['name'] = json2.encode(value.name.clone()) }
		.input {
			fields['input_kind'] = json2.encode(value.input_kind.clone())
			fields['caused_invalidation'] = value.caused_invalidation.str()
		}
		.draw {
			fields['window_id'] = value.window_id.str()
			fields['dirty_to_draw_ms'] = json2.encode(value.dirty_to_draw_ms)
			fields['invalidations'] = value.invalidations.str()
			fields['request_layout_ms'] = json2.encode(value.request_layout_ms)
			fields['prepaint_ms'] = json2.encode(value.prepaint_ms)
			fields['paint_ms'] = json2.encode(value.paint_ms)
		}
		.view {
			fields['name'] = json2.encode(value.name.clone())
			fields['phase'] = json2.encode(value.phase.clone())
			fields['self_ms'] = json2.encode(value.self_ms)
		}
		.present { fields['window_id'] = value.window_id.str() }
	}
	return object_json(&fields)
}

pub fn (value &SerializedHangIncident) to_json() string {
	mut contributors := []string{}
	for contributor in value.contributors { contributors << contributor.to_json() }
	fields := {
		'measurement_version':   value.measurement_version.str()
		'phase':                 json2.encode(value.phase.clone())
		'trigger':               json2.encode(value.trigger.as_str())
		'during_active_use':     value.during_active_use.str()
		'start_ms':              json2.encode(value.start_ms)
		'active_ms':             json2.encode(value.active_ms)
		'stall_ms':              json2.encode(value.stall_ms)
		'dirty_to_present_ms':   json2.encode(value.dirty_to_present_ms)
		'sealed_by':             json2.encode(value.sealed_by.clone())
		'busy_fraction':         json2.encode(value.busy_fraction)
		'event_count':           value.event_count.str()
		'small_poll_count':      value.small_poll_count.str()
		'small_poll_total_ms':   json2.encode(value.small_poll_total_ms)
		'dropped_events':        value.dropped_events.str()
		'journal_discontinuous': value.journal_discontinuous.str()
		'contributors':          '[' + contributors.join(',') + ']'
		'contributors_elided':   value.contributors_elided.str()
	}
	return object_json(&fields)
}

fn object_json(fields &map[string]string) string {
	mut keys := fields.keys()
	keys.sort()
	mut parts := []string{}
	for key in keys { parts << json2.encode(key.clone()) + ':' + fields[key] }
	return '{' + parts.join(',') + '}'
}
