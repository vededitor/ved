// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import sync.arc

pub struct BenchMeasurement implements Owned, Drop {
pub:
	primary     ErasedMeasurement
	secondaries arc.Arc[SecondaryMeasurements]
}

pub fn bench_measurement(primary Measurement) BenchMeasurement {
	return BenchMeasurement{ primary: erased_measurement(primary), secondaries: arc.new(SecondaryMeasurements{}) }
}

@[markused]
pub fn (mut measurement BenchMeasurement) drop() {
	measurement.primary.drop()
	measurement.secondaries.drop()
}

fn (mut measurement BenchMeasurement) secondaries_mut() &SecondaryMeasurements {
	assert measurement.secondaries.strong_count() == 1, 'secondaries are only shared once measurement starts'
	return measurement.secondaries.get()
}

pub fn (mut measurement BenchMeasurement) named(name string) {
	mut state := unsafe { measurement.secondaries_mut() }
	state.primary_name = name
}

pub fn (mut measurement BenchMeasurement) with_secondary(name string, value Measurement) {
	mut state := unsafe { measurement.secondaries_mut() }
	state.metrics << arc.new(SecondaryMetric{ name: name, measurement: erased_measurement(value) })
}

pub fn (mut measurement BenchMeasurement) with_ratio(name string, numerator string, denominator string) {
	mut state := unsafe { measurement.secondaries_mut() }
	state.ratios << RatioMetric{ name: name, numerator: numerator, denominator: denominator }
}

pub enum PrimaryKind {
	wall_time
	instructions
	allocations
}

pub struct Primary implements Copy {
pub:
	kind  PrimaryKind
	scope MetricScope
}

pub fn allocations_name(scope MetricScope) string {
	return if scope == .process { 'allocations' } else { 'foreground allocations' }
}

pub fn from_env() !BenchMeasurement {
	mut platform := host(Host{})
	defer { platform.drop() }
	return from_env_with_host(&platform)!
}

pub fn from_env_with_host(platform &arc.Arc[Host]) !BenchMeasurement {
	name := bench_measurement_env_var
	values := platform.get().env(platform.get().resource.resource(), &name) or { return error('${bench_measurement_env_var} is not valid Unicode: ${err.msg()}') }
	if values.len == 0 {
		mut result := bench_measurement(wall_time(platform))
		result.with_default_secondaries(Primary{}, platform)
		return result
	}
	return match values[0] {
		'wall-time' { bench_measurement(wall_time(platform)) }
		'instructions' { with_instructions_primary(.process, platform)! }
		'foreground-instructions' { with_instructions_primary(.calling_thread, platform)! }
		'allocations' { with_allocations_primary(.process, platform)! }
		'foreground-allocations' { with_allocations_primary(.calling_thread, platform)! }
		else {
			return error('unsupported ${bench_measurement_env_var} value ${debug_string(&values[0])}; expected "wall-time", "instructions", "foreground-instructions", "allocations", or "foreground-allocations"')
		}
	}
}

pub fn from_env_or_exit() BenchMeasurement {
	return from_env() or {
		eprintln('failed to select benchmark measurement: ${err.msg()}')
		exit(2)
	}
}

pub fn with_instructions_primary(scope MetricScope, platform &arc.Arc[Host]) !BenchMeasurement {
	mut result := bench_measurement(hardware_measurement(hardware_counter(.instructions, scope, platform)!))
	result.named(if scope == .process { 'instructions' } else { 'foreground instructions' })
	result.with_default_secondaries(Primary{ kind: .instructions, scope: scope }, platform)
	result.with_secondary('wall time', wall_time(platform))
	return result
}

pub fn with_allocations_primary(scope MetricScope, platform &arc.Arc[Host]) !BenchMeasurement {
	mut result := bench_measurement(allocation_measurement(allocation_counter(.allocations, scope)!))
	result.named(allocations_name(scope))
	result.with_default_secondaries(Primary{ kind: .allocations, scope: scope }, platform)
	result.with_secondary('wall time', wall_time(platform))
	return result
}

fn add_hardware(mut measurement BenchMeasurement, name string, event HardwareEvent, scope MetricScope, platform &arc.Arc[Host]) {
	if counter := hardware_counter(event, scope, platform) {
		measurement.with_secondary(name.clone(), hardware_measurement(counter))
	} else {
		failure := err.msg().clone()
		note_unavailable(&name, &failure, platform.get())
	}
}

fn add_resource(mut measurement BenchMeasurement, name string, metric ResourceMetric, scope MetricScope, platform &arc.Arc[Host]) {
	if counter := resource_counter(metric, scope, platform) {
		measurement.with_secondary(name.clone(), resource_measurement(counter))
	} else {
		failure := err.msg().clone()
		note_unavailable(&name, &failure, platform.get())
	}
}

fn add_allocation(mut measurement BenchMeasurement, name string, metric AllocationMetric, scope MetricScope, platform &arc.Arc[Host]) {
	if counter := allocation_counter(metric, scope) {
		measurement.with_secondary(name.clone(), allocation_measurement(counter))
	} else {
		failure := err.msg().clone()
		label := 'heap allocations'
		note_unavailable(&label, &failure, platform.get())
	}
}

pub fn (mut measurement BenchMeasurement) with_default_secondaries(primary Primary, platform &arc.Arc[Host]) {
	mut hardware_available := true
	if primary.kind != .instructions {
		if counter := hardware_counter(.instructions, .process, platform) {
			measurement.with_secondary('instructions', hardware_measurement(counter))
		} else {
			hardware_available = false
			name := 'hardware counters'
			failure := err.msg().clone()
			note_unavailable(&name, &failure, platform.get())
		}
	}
	if hardware_available {
		other_scope := if primary.kind == .instructions && primary.scope == .calling_thread {
			MetricScope.process
		} else {
			MetricScope.calling_thread
		}
		other_name := if other_scope == .process {
			'instructions'
		} else {
			'foreground instructions'
		}
		add_hardware(mut measurement, other_name, .instructions, other_scope, platform)
		add_hardware(mut measurement, 'cycles', .cycles, .process, platform)
		add_hardware(mut measurement, 'branch misses', .branch_misses, .process, platform)
		add_hardware(mut measurement, 'cache misses', .cache_misses, .process, platform)
		measurement.with_ratio('IPC', 'instructions', 'cycles')
		measurement.with_ratio('foreground share of instructions', 'foreground instructions', 'instructions')
	}
	add_resource(mut measurement, 'foreground context switches', .voluntary_context_switches, .calling_thread, platform)
	add_resource(mut measurement, 'page faults', .minor_page_faults, .process, platform)
	for scope in [MetricScope.process, .calling_thread] {
		if primary.kind != .allocations || primary.scope != scope {
			add_allocation(mut measurement, allocations_name(scope), .allocations, scope, platform)
		}
	}
	add_allocation(mut measurement, 'allocated bytes', .allocated_bytes, .process, platform)
}

pub fn (measurement &BenchMeasurement) start() {
	set_active(&measurement.secondaries)
	for index in 0 .. measurement.secondaries.get().metrics.len {
		measurement.secondaries.get().metrics[index].get().measurement.start()
	}
	measurement.primary.start()
}

pub fn (measurement &BenchMeasurement) end() f64 {
	value := measurement.primary.end()
	mut state := unsafe { measurement.secondaries.get() }
	state.primary_total += value
	mut index := state.metrics.len
	for index > 0 {
		index--
		mut metric := unsafe { state.metrics[index].get() }
		metric.total += metric.measurement.end()
	}
	return value
}

pub fn (measurement &BenchMeasurement) formatter() CountFormatter {
	return measurement.primary.formatter()
}
