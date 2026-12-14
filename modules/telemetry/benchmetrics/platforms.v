// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import sync.arc

pub fn hybrid_pmu_events(event HardwareEvent, host &Host) ![]PmuEvent {
	mut events := []PmuEvent{}
	for pmu in ['cpu_core', 'cpu_atom'] {
		path := '/sys/bus/event_source/devices/${pmu}'
		if !host.exists(host.resource.resource(), &path) { continue }
		type_path := '${path}/type'
		text := host.read_text(host.resource.resource(), &type_path) or { return error('failed to read Linux ${pmu} performance-counter type: ${err.msg()}') }
		trimmed := rust_trim(&text)
		type_id := parse_unsigned(&trimmed, 10, u64(0xffffffff)) or { return error('invalid Linux ${pmu} performance-counter type: ${err.msg()}') }
		event_path := '${path}/events/${event.name()}'
		encoding := host.read_text(host.resource.resource(), &event_path) or { return error('failed to read Linux ${pmu} ${event.name()} event: ${err.msg()}') }
		mut config := u64(0)
		for term in rust_trim(&encoding).split(',') {
			equals := term.index('=') or { -1 }
			name := if equals >= 0 { term[..equals] } else { term.clone() }
			raw := if equals >= 0 { term[equals + 1..] } else { '1'.to_owned() }
			digits := if raw.starts_with('0x') { raw[2..] } else { raw.clone() }
			radix := if raw.starts_with('0x') { 16 } else { 10 }
			value := parse_unsigned(&digits, radix, ~u64(0)) or { return error('invalid Linux ${pmu} ${event.name()} event term ${debug_string(&term)}: ${err.msg()}') }
			layout_path := '${path}/format/${name}'
			layout := host.read_text(host.resource.resource(), &layout_path) or { return error('failed to read Linux ${pmu} format for ${debug_string(&name)}: ${err.msg()}') }
			clean := rust_trim(&layout)
			if !clean.starts_with('config:') {
				return error('unsupported Linux ${pmu} format ${debug_string(&clean)} for ${debug_string(&name)}')
			}
			bits := clean[7..]
			hyphen := bits.index('-') or { -1 }
			low_text := if hyphen >= 0 { bits[..hyphen] } else { bits.clone() }
			high_text := if hyphen >= 0 { bits[hyphen + 1..] } else { bits.clone() }
			low := parse_unsigned(&low_text, 10, u64(0xffffffff))!
			high := parse_unsigned(&high_text, 10, u64(0xffffffff))!
			// Rust debug arithmetic/shift checks reject nonsensical sysfs layouts.
			if high < low || low >= 64 {
				return error('invalid Linux ${pmu} performance-counter bit range')
			}
			width := high - low + 1
			mask := if width >= 64 { ~u64(0) } else { (u64(1) << width) - 1 }
			config |= (value & mask) << low
		}
		events << PmuEvent{ type_id: u32(type_id), config: config }
	}
	return events
}

fn parse_unsigned(text &string, radix int, limit u64) !u64 {
	mut start := 0
	if text.len > 0 && (*text)[0] == `+` { start = 1 }
	if start == text.len { return error('cannot parse integer from empty string') }
	mut result := u64(0)
	for i in start .. text.len {
		ch := (*text)[i]
		digit := if ch >= `0` && ch <= `9` {
			int(ch - `0`)
		} else if ch >= `a` && ch <= `f` {
			int(ch - `a`) + 10
		} else if ch >= `A` && ch <= `F` {
			int(ch - `A`) + 10
		} else {
			-1
		}
		if digit < 0 || digit >= radix { return error('invalid digit found in string') }
		if u64(digit) > limit || result > (limit - u64(digit)) / u64(radix) {
			return error('number too large to fit in target type')
		}
		result = result * u64(radix) + u64(digit)
	}
	return result
}

pub fn darwin_open(event HardwareEvent, scope MetricScope, host &arc.Arc[Host]) !BackendCounter {
	if event !in [.instructions, .cycles] {
		return error('macOS exposes only instructions and cycles without root; ${event.name()} needs kperf')
	}
	mut result := BackendCounter{ event: event, scope: scope, host: host.clone() }
	defer { result.drop() }
	result.darwin_read() or { return error('${err.msg()}; hardware counters are unavailable for ${scope.label()} on this Mac (Intel Macs and macOS virtual machines such as CI runners do not expose them)') }
	return BackendCounter{ event: event, scope: scope, host: host.clone() }
}

pub fn (counter &BackendCounter) darwin_read() ![2]u64 {
	return if counter.scope == .process {
		counter.host.get().darwin_process(counter.host.get().resource.resource())!
	} else {
		counter.host.get().darwin_thread(counter.host.get().resource.resource())!
	}
}

pub fn (counter &BackendCounter) darwin_value(snapshot &Snapshot) u64 {
	return snapshot.counts[if counter.event == .instructions { 0 } else { 1 }]
}

pub fn unsupported_open(event HardwareEvent, scope MetricScope, _ &arc.Arc[Host]) !BackendCounter {
	return error('hardware counters (${event.name()} for ${scope.label()}) are unavailable on this platform')
}

pub fn backend_open(event HardwareEvent, scope MetricScope, host &arc.Arc[Host]) !BackendCounter {
	return match host.get().platform {
		.linux { perf_open(event, scope, host)! }
		.macos { darwin_open(event, scope, host)! }
		else { unsupported_open(event, scope, host)! }
	}
}

pub struct HardwareCounter implements Owned, Drop {
pub:
	event_kind    HardwareEvent
	counter_scope MetricScope
	format        CountFormatter
pub mut:
	backend BackendCounter
}

pub fn hardware_counter(event HardwareEvent, scope MetricScope, host &arc.Arc[Host]) !HardwareCounter {
	mut result := HardwareCounter{ event_kind: event, counter_scope: scope, format: count_formatter(event.unit()), backend: backend_open(event, scope, host)! }
	result.verify_counting() or {
		result.drop()
		return err
	}
	return result
}

@[markused]
pub fn (mut counter HardwareCounter) drop() {
	counter.backend.drop()
	counter.format.drop()
}

pub fn (counter &HardwareCounter) event() HardwareEvent { return counter.event_kind }

pub fn (counter &HardwareCounter) scope() MetricScope { return counter.counter_scope }

pub fn (counter &HardwareCounter) verify_counting() ! {
	mut before := counter.backend.snapshot()
	defer { before.drop() }
	counter.backend.host.get().verify_work(counter.backend.host.get().resource.resource())
	mut after := counter.backend.snapshot()
	defer { after.drop() }
	if !counter.backend.advanced(&before, &after) {
		return error('the ${counter.event_kind.name()} counter for ${counter.counter_scope.label()} opened but does not advance; hardware performance counters are unavailable to this machine or CI runner')
	}
}

pub fn (counter &HardwareCounter) start() Snapshot { return counter.backend.snapshot() }

pub fn (mut counter HardwareCounter) end(start Snapshot) f64 {
	mut initial := start
	defer { initial.drop() }
	mut final := counter.backend.snapshot()
	defer { final.drop() }
	return counter.backend.delta(&initial, &final)
}

pub fn (counter &'a HardwareCounter) formatter['a]() &'a CountFormatter { return &counter.format }

pub enum ResourceMetric {
	voluntary_context_switches
	minor_page_faults
}

pub fn (metric ResourceMetric) unit() string {
	return if metric == .voluntary_context_switches { 'context switches' } else { 'page faults' }
}

pub fn (metric ResourceMetric) read(usage ResourceUsage) u64 {
	value := if metric == .voluntary_context_switches {
		usage.voluntary_switches
	} else {
		usage.minor_faults
	}
	return if value > 0 { u64(value) } else { 0 }
}

pub struct ResourceCounter implements Owned, Drop {
pub:
	metric_kind   ResourceMetric
	counter_scope MetricScope
	format        CountFormatter
	host          arc.Arc[Host]
}

pub fn resource_counter(metric ResourceMetric, scope MetricScope, host &arc.Arc[Host]) !ResourceCounter {
	mut result := ResourceCounter{ metric_kind: metric, counter_scope: scope, format: count_formatter(metric.unit()), host: host.clone() }
	result.read() or {
		result.drop()
		return err
	}
	return result
}

@[markused]
pub fn (mut counter ResourceCounter) drop() {
	counter.format.drop()
	counter.host.drop()
}

pub fn (counter &ResourceCounter) metric() ResourceMetric { return counter.metric_kind }

pub fn (counter &ResourceCounter) scope() MetricScope { return counter.counter_scope }

pub fn (counter &ResourceCounter) read() !u64 {
	if counter.host.get().platform == .unsupported {
		return error('getrusage statistics for ${counter.counter_scope.label()} are unavailable on this platform')
	}
	if counter.counter_scope == .calling_thread && counter.host.get().platform != .linux {
		return error('getrusage statistics for ${counter.counter_scope.label()} need RUSAGE_THREAD, which only Linux provides')
	}
	return counter.metric_kind.read(counter.host.get().rusage(counter.host.get().resource.resource(), counter.counter_scope)!)
}

pub fn (counter &ResourceCounter) start() u64 { return counter.read() or { panic(err) } }

pub fn (counter &ResourceCounter) end(start u64) f64 {
	return f64(sat_sub(counter.read() or { panic(err) }, start))
}

pub fn (counter &'a ResourceCounter) formatter['a]() &'a CountFormatter { return &counter.format }
