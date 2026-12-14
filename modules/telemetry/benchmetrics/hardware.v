// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import sync.arc

pub enum HardwareEvent {
	instructions
	cycles
	branch_misses
	cache_misses
	cache_references
}

pub fn (event HardwareEvent) unit() string {
	return match event {
		.instructions { 'instructions' }
		.cycles { 'cycles' }
		.branch_misses { 'branch misses' }
		.cache_misses { 'cache misses' }
		.cache_references { 'cache references' }
	}
}

pub fn (event HardwareEvent) name() string {
	return match event {
		.instructions { 'instructions' }
		.cycles { 'cpu-cycles' }
		.branch_misses { 'branch-misses' }
		.cache_misses { 'cache-misses' }
		.cache_references { 'cache-references' }
	}
}

pub struct CounterState implements Copy {
pub:
	count        u64
	time_enabled u64
	time_running u64
}

pub struct Snapshot implements Owned, IClone, Drop {
pub:
	states []CounterState
	counts [2]u64
	value  u64
	native []NativeHandle
}

@[markused]
pub fn (mut snapshot Snapshot) drop() {
	snapshot.native.clear()
	unsafe {
		snapshot.native.free()
		snapshot.states.free()
	}
}

pub struct PerfCounter implements Owned, IClone, Drop {
pub:
	device                 NativeHandle
	scale_for_multiplexing bool
}

@[markused]
pub fn (mut counter PerfCounter) drop() { counter.device.drop() }

struct PerfBatch implements Owned, Drop {
mut:
	values []PerfCounter
}

@[markused]
fn (mut batch PerfBatch) drop() {
	batch.values.clear()
	unsafe { batch.values.free() }
}

pub struct CounterTarget implements Copy {
pub:
	descendants bool
	thread_id   int
}

pub fn (target CounterTarget) configure(mut attributes PerfAttributes) {
	attributes.pid = if target.descendants { target.thread_id } else { 0 }
	attributes.inherit = target.descendants
	attributes.total_time_enabled = true
	attributes.total_time_running = true
}

pub fn (target CounterTarget) str() string {
	return if target.descendants { 'thread ${target.thread_id}' } else { 'the calling thread' }
}

pub struct PmuEvent implements Copy {
pub:
	type_id u32
	config  u64
}

pub struct BackendCounter implements Owned, Drop {
pub:
	event HardwareEvent
	scope MetricScope
	host  arc.Arc[Host]
pub mut:
	counters              []PerfCounter
	multiplexing_reported bool
}

@[markused]
pub fn (mut counter BackendCounter) drop() {
	counter.counters.clear()
	unsafe { counter.counters.free() }
	counter.host.drop()
}

pub fn generic_event(event HardwareEvent) u64 {
	return match event {
		.instructions { 1 }
		.cycles { 0 }
		.branch_misses { 5 }
		.cache_misses { 3 }
		.cache_references { 2 }
	}
}

pub fn open_error(event HardwareEvent, target CounterTarget, failure &string) string {
	return 'failed to open Linux ${event.name()} counter for ${target}: ${*failure}. Grant this benchmark CAP_PERFMON or adjust /proc/sys/kernel/perf_event_paranoid according to your CI security policy'
}

pub fn operation_error(event HardwareEvent, operation &string, failure &string) string {
	return 'Linux ${event.name()} counter ${*operation} failed: ${*failure}'
}

pub fn perf_open(event HardwareEvent, scope MetricScope, host &arc.Arc[Host]) !BackendCounter {
	events := hybrid_pmu_events(event, host.get())!
	mut batch := PerfBatch{}
	defer { batch.drop() }
	if scope == .calling_thread {
		open_target(event, CounterTarget{}, &events, mut batch, host.get())!
	} else {
		for id in process_thread_ids(host.get())! {
			open_target(event, CounterTarget{ descendants: true, thread_id: id }, &events, mut batch, host.get())!
		}
	}
	if batch.values.len == 0 {
		return error('no Linux ${event.name()} counter could be opened for ${scope.label()}: the CPU does not expose this event')
	}
	for counter in batch.values {
		host.get().perf_enable(host.get().resource.resource(), &counter.device) or {
			operation := 'enable'
			failure := err.msg().clone()
			return error(operation_error(event, &operation, &failure))
		}
	}
	return BackendCounter{ event: event, scope: scope, host: host.clone(), counters: batch.values.clone() }
}

struct OpenResult implements Owned, Drop {
	devices []NativeHandle
	failure string
	code    int
	scale   bool
}

@[markused]
fn (mut result OpenResult) drop() {
	result.devices.clear()
	unsafe {
		result.devices.free()
		result.failure.free()
	}
}

struct OpenResults implements Owned, Drop {
mut:
	values []OpenResult
}

@[markused]
fn (mut batch OpenResults) drop() {
	batch.values.clear()
	unsafe { batch.values.free() }
}

fn try_open(host &Host, attributes PerfAttributes, scale bool) OpenResult {
	mut device := host.perf_open(host.resource.resource(), attributes) or { return OpenResult{ failure: err.msg().clone(), code: err.code(), scale: scale } }
	defer { device.drop() }
	return OpenResult{ devices: [device.clone()], scale: scale }
}

fn open_target(event HardwareEvent, target CounterTarget, events &[]PmuEvent, mut counters PerfBatch, host &Host) ! {
	// Rust collects all hybrid opens before examining their results.
	mut opened := OpenResults{}
	defer { opened.drop() }
	if events.len == 0 {
		mut attributes := PerfAttributes{ config: generic_event(event) }
		target.configure(mut attributes)
		opened.values << try_open(host, attributes, true)
	} else {
		for pmu in events {
			mut attributes := PerfAttributes{ type_id: pmu.type_id, config: pmu.config }
			target.configure(mut attributes)
			opened.values << try_open(host, attributes, false)
		}
	}
	append_opened(event, target, &opened, mut counters)!
}

fn append_opened(event HardwareEvent, target CounterTarget, opened &OpenResults, mut counters PerfBatch) ! {
	for index in 0 .. opened.values.len {
		result := &opened.values[index]
		if result.devices.len > 0 {
			counters.values << PerfCounter{ device: result.devices[0].clone(), scale_for_multiplexing: result.scale }
		} else if result.code == 2 {
			continue
		} else {
			return error(open_error(event, target, &result.failure))
		}
	}
}

pub fn (counter &BackendCounter) snapshot() Snapshot {
	if counter.host.get().platform == .linux {
		mut states := []CounterState{}
		for index in 0 .. counter.counters.len {
			device := &counter.counters[index]
			state := counter.host.get().perf_read(counter.host.get().resource.resource(), &device.device) or {
				operation := 'read'
				failure := err.msg().clone()
				panic(operation_error(counter.event, &operation, &failure))
			}
			states << state
		}
		return Snapshot{ states: states }
	}
	if counter.host.get().platform == .macos {
		return Snapshot{ counts: counter.darwin_read() or { panic(err) } }
	}
	return Snapshot{}
}

pub fn (counter &BackendCounter) advanced(before &Snapshot, after &Snapshot) bool {
	if counter.host.get().platform == .linux {
		for i in 0 .. min_int(before.states.len, after.states.len) {
			if after.states[i].time_running > before.states[i].time_running { return true }
		}
		return false
	}
	if counter.host.get().platform == .macos {
		return counter.darwin_value(after) > counter.darwin_value(before)
	}
	return false
}

pub fn (mut counter BackendCounter) delta(start &Snapshot, end &Snapshot) f64 {
	if counter.host.get().platform == .macos {
		return f64(sat_sub(counter.darwin_value(end), counter.darwin_value(start)))
	}
	if counter.host.get().platform != .linux { return 0 }
	mut total := f64(0)
	mut ran := false
	for i in 0 .. min_int(counter.counters.len, min_int(start.states.len, end.states.len)) {
		count := f64(sat_sub(end.states[i].count, start.states[i].count))
		enabled := sat_sub(end.states[i].time_enabled, start.states[i].time_enabled)
		running := sat_sub(end.states[i].time_running, start.states[i].time_running)
		if running == 0 { continue }
		ran = true
		if counter.counters[i].scale_for_multiplexing && running < enabled {
			if !counter.multiplexing_reported {
				counter.multiplexing_reported = true
				message := '${counter.event.name()} counters were multiplexed by the kernel; counts are scaled using time_enabled/time_running'
				counter.host.get().emit(counter.host.get().resource.resource(), &message)
			}
			total += count * f64(enabled) / f64(running)
		} else {
			total += count
		}
	}
	if !ran {
		panic('Linux ${counter.event.name()} counters did not run during the measured interval; ensure hardware performance counters are available to this machine or CI runner')
	}
	return total
}

pub fn process_thread_ids(host &Host) ![]int {
	path := '/proc/self/task'
	entries := host.read_dir(host.resource.resource(), &path) or { return error('failed to enumerate benchmark process threads: ${err.msg()}') }
	mut ids := []int{}
	for entry in entries {
		if entry.failure.len > 0 {
			return error('failed to enumerate a benchmark process thread: ${entry.failure}')
		}
		if id := parse_i32(&entry.name) { ids << id }
	}
	return ids
}

fn parse_i32(text &string) ?int {
	if text.len == 0 { return none }
	mut index := 0
	mut negative := false
	if (*text)[0] in [`+`, `-`] {
		negative = (*text)[0] == `-`
		index++
	}
	if index == text.len { return none }
	mut value := u64(0)
	for index < text.len {
		ch := (*text)[index]
		if ch < `0` || ch > `9` { return none }
		value = value * 10 + u64(ch - `0`)
		if value > u64(2147483647) + u64(negative) { return none }
		index++
	}
	return if negative { int(-i64(value)) } else { int(value) }
}
