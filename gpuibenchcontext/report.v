// SPDX-License-Identifier: Apache-2.0
module gpuibenchcontext

import sync.arc

pub const default_fps = u64(120)
pub const nanos_per_second = u64(1_000_000_000)

pub struct ForegroundWorkSummary {
pub:
	count                       u64
	total                       Nanos
	max                         Nanos
	p50                         Nanos
	p90                         Nanos
	p95                         Nanos
	p99                         Nanos
	frame_budget_overruns_total u64
	frame_budget_overruns_max   u64
}

struct DurationHistogram {
mut:
	histogram   Histogram @[required]
	total_nanos u64
}

fn new_duration_histogram(api &HistogramApi) DurationHistogram {
	return DurationHistogram{ histogram: histogram(api) }
}

fn (mut value DurationHistogram) record(duration Nanos) {
	// Infallible: the histogram auto-resizes.
	n := duration.lo
	value.histogram.record(n)
	value.total_nanos += n
}

struct WindowFrameSnapshot {
mut:
	dirty_to_draw           Histogram         @[required]
	draw                    Histogram         @[required]
	present_interval        Histogram         @[required]
	invalidations_per_frame Histogram         @[required]
	foreground_work         DurationHistogram @[required]
}

fn new_window_frame_snapshot(api &HistogramApi) WindowFrameSnapshot {
	return WindowFrameSnapshot{ dirty_to_draw: histogram(api), draw: histogram(api), present_interval: histogram(api), invalidations_per_frame: histogram(api), foreground_work: new_duration_histogram(api) }
}

fn (snapshot &WindowFrameSnapshot) is_empty() bool {
	return snapshot.dirty_to_draw.len() == 0 && snapshot.draw.len() == 0 && snapshot.present_interval.len() == 0 && snapshot.foreground_work.histogram.len() == 0
}

struct SnapshotCell implements Drop {
	borrowed arc.Atomic[i64]
	state    shared WindowFrameSnapshot
}

@[markused]
fn (mut cell SnapshotCell) drop() {
	lock cell.state {
		cell.state.dirty_to_draw.drop()
		cell.state.draw.drop()
		cell.state.present_interval.drop()
		cell.state.invalidations_per_frame.drop()
		cell.state.foreground_work.histogram.drop()
	}
	cell.borrowed.drop()
}

pub struct BenchReport implements Owned, IClone, Drop {
	frame_snapshot     arc.Arc[SnapshotCell] @[required]
	metrics_value      MetricReport          @[required]
	frame_budget_nanos Nanos
}

pub fn default_bench_report(histograms &HistogramApi, metrics &MetricsApi) BenchReport {
	return bench_report_with_fps(default_fps, histograms, metrics)
}

pub fn bench_report_with_fps(fps u64, histograms &HistogramApi, metrics &MetricsApi) BenchReport {
	assert fps > 0, 'frame rate must be greater than zero'
	return bench_report_with_frame_budget_nanos(nanos(nanos_per_second / fps), histograms, metrics)
}

pub fn bench_report_with_frame_budget_nanos(budget Nanos, histograms &HistogramApi, metrics &MetricsApi) BenchReport {
	assert !budget.is_zero(), 'frame budget must be at least one nanosecond'
	return BenchReport{ frame_snapshot: arc.new(SnapshotCell{ borrowed: arc.new_atomic(i64(0)), state: new_window_frame_snapshot(histograms) }), metrics_value: metric_report(metrics), frame_budget_nanos: budget }
}

pub fn (report &BenchReport) clone() BenchReport {
	return BenchReport{ frame_snapshot: report.frame_snapshot.clone(), metrics_value: report.metrics_value.clone(), frame_budget_nanos: report.frame_budget_nanos }
}

@[markused]
pub fn (mut report BenchReport) drop() {
	report.frame_snapshot.drop()
	report.metrics_value.drop()
}

pub fn (report &'a BenchReport) metrics['a]() &'a MetricReport { return &report.metrics_value }

fn (report &BenchReport) enter_read() {
	flag := &report.frame_snapshot.get().borrowed
	for {
		count := flag.load()
		assert count >= 0, 'benchmark snapshot is mutably borrowed'
		if flag.compare_and_swap(count, count + 1) { return }
	}
}

fn (report &BenchReport) leave_read() { report.frame_snapshot.get().borrowed.sub(1) }

fn (report &BenchReport) enter_write() {
	assert report.frame_snapshot.get().borrowed.compare_and_swap(0, -1), 'benchmark snapshot is already borrowed'
}

fn (report &BenchReport) leave_write() { report.frame_snapshot.get().borrowed.store(0) }

pub fn (report &BenchReport) record_frame_timings(events &[]FrameEvent) {
	report.enter_write()
	defer { report.leave_write() }
	cell := report.frame_snapshot.get()
	lock cell.state {
		// `.ok()` on `record`: this operation is infallible (the histograms auto-resize).
		for event in events {
			match event.kind {
				.draw {
					cell.state.draw.record(event.draw_duration.lo)
					if duration := event.dirty_to_draw {
						cell.state.dirty_to_draw.record(duration.lo)
					}
					if event.invalidations > 0 {
						cell.state.invalidations_per_frame.record(event.invalidations)
					}
				}
				.present {
					if interval := event.animation_interval {
						cell.state.present_interval.record(interval.lo)
					}
				}
			}
		}
	}
}

pub fn (report &BenchReport) record_foreground_events(events &[]ForegroundEvent) {
	report.enter_write()
	defer { report.leave_write() }
	cell := report.frame_snapshot.get()
	lock cell.state {
		for event in events {
			if event.kind in [.draw, .present] { continue }
			// A flush's span (used by `ForegroundEvent::duration`) is not
			// the time spent polling; its summary total is.
			duration := if event.kind == .small_polls {
				event.small_polls_total
			} else {
				event.duration
			}
			cell.state.foreground_work.record(duration)
		}
	}
}

fn (report &BenchReport) total_budget_overruns(histogram &Histogram) u64 {
	mut total := u64(0)
	for value in histogram.recorded() {
		total += report.budget_overruns(nanos(value.upper)) * value.count
	}
	return total
}

pub fn (report &BenchReport) budget_overruns(duration Nanos) u64 {
	if duration.cmp(report.frame_budget_nanos) <= 0 { return 0 }
	over := duration.sub(report.frame_budget_nanos)
	whole, remainder := over.quo_rem(report.frame_budget_nanos)
	return (if remainder.is_zero() { whole } else { whole.add_64(1) }).lo
}

pub fn (report &BenchReport) foreground_work() ?ForegroundWorkSummary {
	report.enter_read()
	defer { report.leave_read() }
	cell := report.frame_snapshot.get()
	rlock cell.state {
		work := &cell.state.foreground_work
		if work.histogram.len() == 0 { return none }
		maximum := nanos(work.histogram.max())
		return ForegroundWorkSummary{ count: work.histogram.len(), total: nanos(work.total_nanos), max: maximum, p50: nanos(work.histogram.quantile(0.5)), p90: nanos(work.histogram.quantile(0.9)), p95: nanos(work.histogram.quantile(0.95)), p99: nanos(work.histogram.quantile(0.99)), frame_budget_overruns_total: report.total_budget_overruns(&work.histogram), frame_budget_overruns_max: report.budget_overruns(maximum) }
	}
}

pub fn format_duration(duration Nanos) string {
	millis := (f64(duration.hi) * 18446744073709551616.0 + f64(duration.lo)) / 1_000_000.0
	return '${millis:.3f}ms'
}

pub fn (report &BenchReport) print(benchmark_name &string) {
	for line in report.lines(benchmark_name) { eprintln(line) }
}

pub fn (report &BenchReport) lines(benchmark_name &string) []string {
	report.enter_read()
	defer { report.leave_read() }
	cell := report.frame_snapshot.get()
	mut lines := []string{}
	rlock cell.state {
		if cell.state.is_empty() && report.metrics_value.is_empty() { return lines }
		lines << 'GPUI bench report (all observed iterations): ${*benchmark_name}'
		lines << '  note: includes Criterion warmup/calibration'
		indent := '  '
		lines << report.metrics_value.lines(&indent)
		report.print_histogram('window dirty-to-draw', &cell.state.dirty_to_draw, mut lines)
		report.print_histogram('window draw', &cell.state.draw, mut lines)
		report.print_histogram('window present interval', &cell.state.present_interval, mut lines)
		if cell.state.invalidations_per_frame.len() > 0 {
			lines << '  invalidations per frame: mean ${cell.state.invalidations_per_frame.mean():.2f}, max ${cell.state.invalidations_per_frame.max()}'
		}
		report.print_foreground_work(&cell.state.foreground_work, mut lines)
	}
	return lines
}

fn (report &BenchReport) print_histogram(name string, histogram &Histogram, mut lines []string) {
	if histogram.len() == 0 { return }
	lines << '  ${name}:'
	report.print_histogram_body(histogram, mut lines)
}

fn (report &BenchReport) print_foreground_work(work &DurationHistogram, mut lines []string) {
	if work.histogram.len() == 0 { return }
	lines << '  foreground executor work (task polls, actions, input dispatch):'
	lines << '    note: excludes window draw/present, reported separately above'
	lines << '    total: ' + format_duration(nanos(work.total_nanos))
	report.print_histogram_body(&work.histogram, mut lines)
}

fn (report &BenchReport) print_histogram_body(histogram &Histogram, mut lines []string) {
	maximum := nanos(histogram.max())
	lines << '    samples: ${histogram.len()}'
	lines << '    mean: ' + format_duration(nanos(u64(histogram.mean())))
	lines << '    p50: ' + format_duration(nanos(histogram.quantile(0.50)))
	lines << '    p90: ' + format_duration(nanos(histogram.quantile(0.90)))
	lines << '    p95: ' + format_duration(nanos(histogram.quantile(0.95)))
	lines << '    p99: ' + format_duration(nanos(histogram.quantile(0.99)))
	lines << '    max: ' + format_duration(maximum)
	lines << '    frame budget overruns total: ${report.total_budget_overruns(histogram)}'
	lines << '    frame budget overruns max: ${report.budget_overruns(maximum)}'
}
