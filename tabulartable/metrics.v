// Modified V translation of crates/tabular_data_preview/src/table_view.rs.
module tabulartable

import time

pub interface MonotonicClock {
	now_ns() u64
}

pub struct SystemClock {}

pub fn (clock &SystemClock) now_ns() u64 { return time.sys_mono_now() }

pub interface TimedOperation[T] {
mut:
	run() T
}

pub struct Timing implements Copy {
pub:
	duration_ns    u64
	measured_at_ns u64
}

pub struct PerformanceMetrics {
pub mut:
	/// Map of timing metrics with their duration and measurement time.
	timings map[string]Timing
	/// List of display indices that were rendered in the current frame.
	rendered_indices []u64
}

pub fn (mut metrics PerformanceMetrics) record[T](name string, mut operation TimedOperation[T], clock &MonotonicClock) T {
	start_time := clock.now_ns()
	result := operation.run()
	duration := saturating_sub(clock.now_ns(), start_time)
	metrics.timings[name] = Timing{duration, clock.now_ns()}
	return result
}

/// Displays all metrics sorted A-Z in format: `{name}: {took}ms {ago}s ago`
pub fn (metrics &PerformanceMetrics) display(clock &MonotonicClock) string {
	mut names := metrics.timings.keys()
	names.sort()
	mut formatted := []string{cap: names.len}
	for name in names {
		metric := metrics.timings[name]
		seconds := f32(metric.duration_ns / 1_000_000_000) + f32(metric.duration_ns % 1_000_000_000) / f32(1_000_000_000)
		took := seconds * f32(1000)
		ago := saturating_sub(clock.now_ns(), metric.measured_at_ns) / 1_000_000_000
		formatted << '${name}: ${took:.3f}ms ${ago}s ago'
	}
	return formatted.join('\n')
}
