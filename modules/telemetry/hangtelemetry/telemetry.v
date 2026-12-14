// SPDX-License-Identifier: GPL-3.0-or-later
module hangtelemetry

import modules.gpui.gpuijournal
import modules.gpui.hangdetector
import json2
import math
import time

// Turns GPUI foreground hang incidents into batched "Hang Incidents" telemetry.
// The application owns event delivery through the sink, while thresholds and
// the wire schema remain common to every application using this module.
pub const event_type = 'Hang Incidents'
pub const max_serialized_contributors = 8
// Cap on incidents per telemetry event. When more accrue between sends, the
// ones with the largest stalls are kept and the incident counts still cover
// them all.
pub const max_reported_incidents = 10
// Cap on the contributors summed across every incident in an event, kept by
// total duration, so frequent causes show up even when no single incident
// they're in is among the largest.
pub const max_reported_contributor_totals = 20
// Cap on the distinct contributors tracked between sends, bounding memory
// for sessions with many distinct slow tasks.
pub const max_tracked_contributors = 512
// A long interval keeps hang telemetry a small fraction of event volume even
// for pathologically hang-prone sessions; the on-quit flush covers short ones.
pub const send_interval = u64(1800_000_000_000)
pub const monitor_interval = u64(1_000_000_000)
// Upper bounds, in milliseconds, of the stall buckets each event reports.
// Each bucket counts stalls up to and including its bound; a final bucket
// counts longer ones.
pub const stall_buckets_ms = [u64(50), 100, 250, 500, 1000, 2000, 5000, 10000]!
// Counts per STALL_BUCKETS_MS bucket, plus the final unbounded one.
pub type StallBuckets = [9]u64

// Duration at which a single piece of foreground work counts as a hang.
pub fn hang_threshold() u64 {
	$if debug {
		$if windows {
			// Windows debug builds are especially slow.
			return 30_000_000_000
		} $else { return 5_000_000_000 }
	} $else {
		// Will be lowered over time or turned into a setting.
		return 100_000_000
	}
}
// Duration at which a single piece of foreground work counts as blocking
// work when no frame's work was measured (HangTrigger::BlockingWork).
pub fn frame_budget() u64 {
	$if debug {
		// Unoptimized builds routinely spend more than a release frame budget
		// on ordinary work; keep dev builds from reporting constantly.
		return 100_000_000
	} $else {
		// Long enough to delay a frame even at 60 Hz.
		return 16_666_667
	}
}
// The monitor configuration every app using this crate reports with.
pub fn monitor_config() MonitorConfig {
	return MonitorConfig{ threshold: hang_threshold(), frame_budget: frame_budget(), interval: monitor_interval }
}

// Serializes and batches hang incidents into "Hang Incidents" events.
// Every 30 minutes, and when the app quits, the current batch is passed to
// the event sink, including empty batches, whose report_window_seconds
// still counts toward observed time.
pub struct HangTelemetry {
	startup u64
	dependencies Dependencies
mut:
	reporter Reporter
	sink EventSink
	observers []IncidentObserver

}
// Creates telemetry that reports incident timestamps relative to startup and
// delivers events through the sink on the monitor thread; the sink must not block.
pub fn new_telemetry(startup u64, sink EventSink, dependencies Dependencies) HangTelemetry {
	now := dependencies.clock.now()
	return HangTelemetry{ startup: startup, reporter: new_reporter(now), sink: sink, dependencies: dependencies }
}
// Also passes each poll's serialized incidents to the observer on the monitor
// thread, e.g. to attach recent hangs to feedback reports. This builder consumes
// its original telemetry, matching Rust's by-value `mut self`.
pub fn with_incident_observer(telemetry HangTelemetry, observer IncidentObserver) HangTelemetry {
	mut result := telemetry
	for result.observers.len > 0 { previous := result.observers.pop(); drop_owned(previous) }
	result.observers << observer
	return result
}
// Starts the application's hang monitor with monitor_config, reporting its
// polls through this telemetry. Errors are supplied by App::start_hang_monitor.
pub fn (telemetry HangTelemetry) start(mut app MonitorHost) ! {
	app.start_monitor(monitor_config(), telemetry)!
}
pub fn (mut telemetry HangTelemetry) handle_poll(poll MonitorPoll) {
	flush := poll.reason == .flush
	active_time := poll.active_time
	for incident in poll.incidents { telemetry.reporter.add_contributors(&incident) }
	incidents := serialize_incidents(telemetry.startup, poll, &telemetry.dependencies.timing)
	if incidents.len > 0 && telemetry.observers.len > 0 { telemetry.observers[0].observe(&incidents) }
	for incident in incidents { telemetry.reporter.add(incident) }
	telemetry.reporter.active_time += active_time
	if flush || elapsed(telemetry.dependencies.clock.now(), telemetry.reporter.last_send) > send_interval {
		event := telemetry.reporter.take_event(telemetry.dependencies.clock.now())
		telemetry.sink.send(event.into_flexible_event(&telemetry.dependencies.serialization))
	}
}
pub fn serialize_incidents(startup u64, poll MonitorPoll, timing &hangdetector.TimingHost) []hangdetector.SerializedHangIncident {
	mut result := []hangdetector.SerializedHangIncident{cap: poll.incidents.len}
	for incident in poll.incidents {
		result << hangdetector.convert_incident(startup, &incident, max_serialized_contributors, poll.first_present_at, timing)
	}
	return result
}

pub struct IncidentCount { pub mut: count u64 active_count u64 }
// Incidents and those during active use, by trigger.
pub type IncidentCounts = map[hangdetector.HangTrigger]IncidentCount
// One contributor's share of every incident since the last send.
pub struct ContributorTotal implements IClone {
pub:
	// What it was, without timing; see contributor_name.
	name string
	// Incidents it contributed to.
	incidents u64
	// Its total duration across those incidents, in milliseconds. Nested work
	// counts toward both, except views count their own work, excluding nested views.
pub mut:
	total_ms f64
}
struct ContributorAccum { mut: incidents u64 total_ms f64 }
pub struct Reporter {
mut:
	last_send u64
	pending []hangdetector.SerializedHangIncident
	incident_counts IncidentCounts
	// Every incident's stall, bucketed; pending keeps only the largest incidents.
	stall_buckets StallBuckets
	stall_max_ms u64
	// Time returned by HangDetector::take_active_time.
	active_time u64
	contributor_totals map[string]ContributorAccum
	contributors_untracked u64
}
// What a contributor was, without timing: the action's name, where the task
// was spawned, or the kind of input or frame work.
pub fn contributor_name(event &gpuijournal.ForegroundEvent) string {
	return match event.kind {
		.task_poll { 'task:${event.task.location.file}:${event.task.location.line}' }
		.action { 'action:${event.action.name}' }
		.input { 'input:${event.input.kind}' }
		.draw { 'draw' }
		.view { 'view:${event.view.name}:${event.view.phase.str()}' }
		.present { 'present' }
		.small_polls { 'small_polls' }
	}
}
pub fn new_reporter(now u64) Reporter { return Reporter{ last_send: now } }
pub fn (mut reporter Reporter) add_contributors(incident &hangdetector.HangIncident) {
	mut counted := map[string]bool{}
	for event in incident.contributors {
		name := contributor_name(&event)
		if name !in reporter.contributor_totals && reporter.contributor_totals.len >= max_tracked_contributors {
			reporter.contributors_untracked++
			continue
		}
		mut total := reporter.contributor_totals[name] or { ContributorAccum{} }
		duration := if event.kind == .view { event.view.self_duration } else { event.duration() }
		total.total_ms += (f64(duration / 1_000_000_000) + f64(duration % 1_000_000_000) / 1_000_000_000.0) * 1000.0
		if name !in counted { total.incidents++; counted[name] = true }
		reporter.contributor_totals[name] = total
	}
}
fn total_cmp(a f64, b f64) int {
	mut left := i64(math.f64_bits(a))
	mut right := i64(math.f64_bits(b))
	left = left ^ i64(u64(left >> 63) >> 1)
	right = right ^ i64(u64(right >> 63) >> 1)
	return if left < right { -1 } else if left > right { 1 } else { 0 }
}
fn compare_incidents(first &hangdetector.SerializedHangIncident, second &hangdetector.SerializedHangIncident) int { return total_cmp(second.stall_ms, first.stall_ms) }
fn compare_contributors(first &ContributorTotal, second &ContributorTotal) int { return total_cmp(second.total_ms, first.total_ms) }
fn stall_ceiling(stall f64) u64 {
	if math.is_nan(stall) || stall <= 0.0 { return 0 }
	value := math.ceil(stall)
	if value >= f64(u64(18446744073709551615)) { return u64(18446744073709551615) }
	return u64(value)
}
pub fn (mut reporter Reporter) add(incident hangdetector.SerializedHangIncident) {
	mut count := reporter.incident_counts[incident.trigger] or { IncidentCount{} }
	count.count++
	if incident.during_active_use { count.active_count++ }
	reporter.incident_counts[incident.trigger] = count
	stall_ms := stall_ceiling(incident.stall_ms)
	mut bucket := stall_buckets_ms.len
	for index, bound in stall_buckets_ms { if stall_ms <= bound { bucket = index; break } }
	reporter.stall_buckets[bucket]++
	if stall_ms > reporter.stall_max_ms { reporter.stall_max_ms = stall_ms }
	reporter.pending << incident
	if reporter.pending.len > max_reported_incidents {
		reporter.pending.sort_with_compare(compare_incidents)
		// Each add exceeds the cap by at most one incident.
		discard_shortest(mut reporter.pending)
	}
}
fn discard_shortest(mut sorted []hangdetector.SerializedHangIncident) {
	drop_owned(sorted.pop())
}
pub fn (mut reporter Reporter) take_event(now u64) HangIncidentsEvent {
	report_window_seconds := elapsed(now, reporter.last_send) / 1_000_000_000
	reporter.last_send = now
	mut incidents := []hangdetector.SerializedHangIncident{}
	for reporter.pending.len > 0 { incidents << reporter.pending.pop_left() }
	incidents.sort_with_compare(compare_incidents)
	mut totals := []ContributorTotal{}
	for name, total in reporter.contributor_totals { totals << ContributorTotal{ name: name.clone(), incidents: total.incidents, total_ms: total.total_ms } }
	reporter.contributor_totals.clear()
	totals.sort_with_compare(compare_contributors)
	elided := u64(if totals.len > max_reported_contributor_totals { totals.len - max_reported_contributor_totals } else { 0 }) + reporter.contributors_untracked
	reporter.contributors_untracked = 0
	for mut total in totals { total.total_ms = math.round(total.total_ms * 1000.0) / 1000.0 }
	truncate_totals(mut totals, max_reported_contributor_totals)
	mut counts := IncidentCounts{}
	for trigger, count in reporter.incident_counts { counts[trigger] = count }
	reporter.incident_counts.clear()
	event := HangIncidentsEvent{ incidents: incidents, incident_counts: counts,
		stall_buckets: reporter.stall_buckets, stall_max_ms: reporter.stall_max_ms,
		report_window_seconds: report_window_seconds, active_seconds: reporter.active_time / 1_000_000_000,
		contributor_totals: totals, contributor_totals_elided: elided }
	reporter.stall_buckets = StallBuckets{}
	reporter.stall_max_ms = 0
	reporter.active_time = 0
	return event
}
fn elapsed(now u64, since u64) u64 { return if now >= since { now - since } else { 0 } }

pub struct HangIncidentsEvent {
pub:
	incidents []hangdetector.SerializedHangIncident
	// Reported as total_incidents, {trigger}_incidents, and active_{trigger}_incidents.
	incident_counts IncidentCounts
	stall_buckets StallBuckets
	stall_max_ms u64
	report_window_seconds u64
	// Of report_window_seconds, how long the user was actively using the app
	// (within a minute of a key press, click, or scroll), for rates per active hour.
	active_seconds u64
	// Contributors summed across every incident, not only reported ones,
	// longest total first.
	contributor_totals []ContributorTotal
	// Contributors left out by the cap, or untracked.
	contributor_totals_elided u64
}
pub struct FlexibleEvent {
pub:
	event_type string
	event_properties map[string]json2.Any
}
pub fn (event HangIncidentsEvent) into_flexible_event(host &SerializationHost) FlexibleEvent {
	mut properties := map[string]json2.Any{}
	properties['incidents'] = to_value(&event.incidents, host)
	properties['stall_max_ms'] = json2.Any(event.stall_max_ms)
	properties['report_window_seconds'] = json2.Any(event.report_window_seconds)
	properties['active_seconds'] = json2.Any(event.active_seconds)
	properties['contributor_totals'] = host.contributors(&event.contributor_totals) or {
		message := 'failed to serialize contributor totals: ${err.msg()}'
		host.log_error(&message)
		json2.Any(json2.Null{})
	}
	properties['contributor_totals_elided'] = json2.Any(event.contributor_totals_elided)
	properties['measurement_version'] = json2.Any(hangdetector.measurement_version)
	mut total_incidents := u64(0)
	for trigger in hangdetector.all_triggers {
		count := event.incident_counts[trigger] or { IncidentCount{} }
		total_incidents += count.count
		name := trigger.as_str()
		properties['${name}_incidents'] = json2.Any(count.count)
		properties['active_${name}_incidents'] = json2.Any(count.active_count)
	}
	// Predates the split by trigger; existing queries key on it.
	properties['total_incidents'] = json2.Any(total_incidents)
	for index, count in event.stall_buckets {
		name := if index < stall_buckets_ms.len { 'stall_ms_le_${stall_buckets_ms[index]}' } else { 'stall_ms_gt_${stall_buckets_ms[stall_buckets_ms.len - 1]}' }
		properties[name] = json2.Any(count)
	}
	return FlexibleEvent{ event_type: event_type, event_properties: properties }
}
pub fn to_value(incidents &[]hangdetector.SerializedHangIncident, host &SerializationHost) json2.Any {
	return host.incidents(incidents) or {
		message := 'failed to serialize hang incidents: ${err.msg()}'
		host.log_error(&message)
		json2.Any(json2.Null{})
	}
}

// Sibling/runtime boundaries. The existing hangdetector and gpuijournal ports
// supply actual incident conversion; application monitor startup and callbacks
// are supplied by a typed host and retain ownership of their callback object.
pub struct MonitorConfig { pub: threshold u64 frame_budget u64 interval u64 }
pub enum PollReason { interval flush }
pub struct MonitorPoll {
pub:
	incidents []hangdetector.HangIncident
	first_present_at ?u64
	active_time u64
	reason PollReason
}
pub interface Clock { now() u64 }
pub struct MonotonicClock {}
pub fn (_ &MonotonicClock) now() u64 { return u64(time.sys_mono_now()) }
pub interface EventSink { mut: send(event FlexibleEvent) }
pub interface IncidentObserver { mut: observe(incidents &[]hangdetector.SerializedHangIncident) }
pub interface MonitorHost { mut: start_monitor(config MonitorConfig, telemetry HangTelemetry) ! }
pub struct MissingMonitorHost {}
pub fn (mut _ MissingMonitorHost) start_monitor(_ MonitorConfig, telemetry HangTelemetry) ! {
	drop_owned(telemetry)
	return error('GPUI App.start_hang_monitor adapter unavailable')
}
pub struct DiscardSink {}
pub fn (mut _ DiscardSink) send(event FlexibleEvent) { drop_owned(event) }
pub struct Dependencies {
pub:
	clock Clock = MonotonicClock{}
	timing hangdetector.TimingHost
	serialization SerializationHost
}
pub struct SerializationHost {
pub:
	incidents fn (&[]hangdetector.SerializedHangIncident) !json2.Any = serialize_incident_values
	contributors fn (&[]ContributorTotal) !json2.Any = serialize_contributor_values
	log_error fn (&string) = print_error
}
fn print_error(message &string) { eprintln(*message) }
fn serialize_incident_values(incidents &[]hangdetector.SerializedHangIncident) !json2.Any {
	mut encoded := []string{}
	for incident in incidents { encoded << incident.to_json() }
	return json2.decode[json2.Any]('[' + encoded.join(',') + ']', strict: true)!
}
fn serialize_contributor_values(totals &[]ContributorTotal) !json2.Any {
	// Preserve u64 counts without a floating-point JSON round trip.
	mut values := []json2.Any{cap: totals.len}
	for total in totals {
		duration := if math.is_nan(total.total_ms) || math.is_inf(total.total_ms, 0) {
			json2.Any(json2.Null{})
		} else {
			json2.Any(total.total_ms)
		}
		values << json2.Any({
			'name':      json2.Any(total.name.clone())
			'incidents': json2.Any(total.incidents)
			'total_ms':  duration
		})
	}
	return json2.Any(values)
}


fn truncate_totals(mut values []ContributorTotal, count int) { for values.len > count { drop_owned(values.pop()) } }
