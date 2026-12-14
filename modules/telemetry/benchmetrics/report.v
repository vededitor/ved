// SPDX-License-Identifier: Apache-2.0
module benchmetrics

import sync.arc

pub struct MetricSamples implements Owned, Drop {
pub mut:
	name      string
	formatter []arc.Arc[SecondaryMetric]
	values    []f64
}

@[markused]
pub fn (mut samples MetricSamples) drop() {
	samples.formatter.clear()
	unsafe {
		samples.formatter.free()
		samples.values.free()
		samples.name.free()
	}
}

struct ReportCell implements Owned, Drop {
mut:
	samples []MetricSamples
}

@[markused]
fn (mut report ReportCell) drop() {
	report.samples.clear()
	unsafe { report.samples.free() }
}

pub struct MetricReport implements Owned, IClone, Drop {
	inner arc.Arc[ReportCell]
}

pub fn metric_report() MetricReport { return MetricReport{ inner: arc.new(ReportCell{}) } }

pub fn (report &MetricReport) clone() MetricReport {
	return MetricReport{ inner: report.inner.clone() }
}

@[markused]
pub fn (mut report MetricReport) drop() { report.inner.drop() }

pub fn (report &MetricReport) is_empty() bool { return report.inner.get().samples.len == 0 }

pub fn (report &MetricReport) values(name &string) ?[]f64 {
	for index in 0 .. report.inner.get().samples.len {
		sample := &report.inner.get().samples[index]
		if sample.name == *name { return sample.values.clone() }
	}
	return none
}

pub fn (report &MetricReport) record_sample(iterations u64) {
	mut active := active_secondaries()
	defer { active.drop() }
	if active.values.len == 0 { return }
	mut secondaries := unsafe { active.values[0].get() }
	mut totals := secondaries.take_totals()
	defer { totals.drop() }
	mut primary := secondaries.take_primary_total()
	defer { primary.drop() }
	if iterations == 0 { return }
	mut output := unsafe { report.inner.get() }
	for index in 0 .. totals.values.len {
		total := &totals.values[index]
		push_sample(mut output.samples, &total.metric.get().name, MetricRefs{ values: [total.metric.clone()] }, total.total / f64(iterations))
	}
	for ratio in secondaries.ratios {
		if numerator := total_named(&ratio.numerator, &primary, &totals) {
			if denominator := total_named(&ratio.denominator, &primary, &totals) {
				if denominator > 0 {
					push_sample(mut output.samples, &ratio.name, MetricRefs{}, numerator / denominator)
				}
			}
		}
	}
}

fn total_named(name &string, primary &PrimaryTotal, totals &Totals) ?f64 {
	if *name == primary.name { return primary.total }
	for index in 0 .. totals.values.len {
		total := &totals.values[index]
		if total.metric.get().name == *name { return total.total }
	}
	return none
}

struct MetricRefs implements Owned, Drop {
mut:
	values []arc.Arc[SecondaryMetric]
}

@[markused]
fn (mut refs MetricRefs) drop() {
	refs.values.clear()
	unsafe { refs.values.free() }
}

fn push_sample(mut samples []MetricSamples, name &string, metric MetricRefs, value f64) {
	mut owned := metric
	defer { owned.drop() }
	for i in 0 .. samples.len {
		if samples[i].name == *name {
			samples[i].values << value
			return
		}
	}
	samples << MetricSamples{ name: name.clone(), formatter: owned.values.clone(), values: [value] }
}

pub fn (report &MetricReport) discard_pending() {
	mut active := active_secondaries()
	defer { active.drop() }
	if active.values.len == 0 { return }
	mut values := unsafe { active.values[0].get() }
	mut totals := values.take_totals()
	defer { totals.drop() }
	mut primary := values.take_primary_total()
	defer { primary.drop() }
}

fn total_cmp(a &f64, b &f64) int {
	a_bits := C.bm_float_bits(*a)
	b_bits := C.bm_float_bits(*b)
	a_key := if a_bits & (u64(1) << 63) != 0 { ~a_bits } else { a_bits | (u64(1) << 63) }
	b_key := if b_bits & (u64(1) << 63) != 0 { ~b_bits } else { b_bits | (u64(1) << 63) }
	return if a_key < b_key {
		-1
	} else if a_key > b_key {
		1
	} else {
		0
	}
}

pub fn (report &MetricReport) lines(indent &string) []string {
	mut result := []string{}
	for index in 0 .. report.inner.get().samples.len {
		sample := &report.inner.get().samples[index]
		mut sorted := sample.values.clone()
		sorted.sort_with_compare(total_cmp)
		if sorted.len == 0 { continue }
		minimum := sorted[0]
		maximum := sorted.last()
		median := sorted[sorted.len / 2]
		if sample.formatter.len > 0 {
			mut formatter := sample.formatter[0].get().measurement.formatter()
			defer { formatter.drop() }
			mut scaled := [median, minimum, maximum]
			unit := formatter.scale_values(median, mut scaled)
			result << '${*indent}${sample.name} per iteration: median ${format_report_number(scaled[0])} ${unit} (min ${format_report_number(scaled[1])}, max ${format_report_number(scaled[2])}, samples ${sorted.len})'
		} else {
			result << '${*indent}${sample.name}: median ${format_report_number(median)} (min ${format_report_number(minimum)}, max ${format_report_number(maximum)}, samples ${sorted.len})'
		}
	}
	return result
}

pub fn (report &MetricReport) print(indent &string) {
	for line in report.lines(indent) { eprintln(line) }
}

pub struct RoutineOutput implements Owned, Drop {
pub mut:
	native []NativeHandle
}

@[markused]
pub fn (mut output RoutineOutput) drop() {
	output.native.clear()
	unsafe { output.native.free() }
}

pub struct Routine implements Owned, Drop {
pub:
	resource NativeHandle
	call     fn (&NativeResource) RoutineOutput = unavailable_routine
}

@[markused]
pub fn (mut routine Routine) drop() { routine.resource.drop() }

fn unavailable_routine(_ &NativeResource) RoutineOutput {
	panic('benchmark routine adapter unavailable')
}

struct IterationCell implements Owned, Drop {
mut:
	routine    Routine
	iterations u64
}

@[markused]
fn (mut cell IterationCell) drop() { cell.routine.drop() }

pub struct Iteration implements Owned, IClone, Drop {
	inner arc.Arc[IterationCell]
}

pub fn (iteration &Iteration) clone() Iteration {
	return Iteration{ inner: iteration.inner.clone() }
}

@[markused]
pub fn (mut iteration Iteration) drop() { iteration.inner.drop() }

pub fn (iteration &Iteration) run() RoutineOutput {
	mut cell := unsafe { iteration.inner.get() }
	cell.iterations++
	return cell.routine.call(cell.routine.resource.resource())
}

pub struct Bencher implements Owned, Drop {
pub:
	resource NativeHandle
	run      fn (&NativeResource, &BenchMeasurement, &Iteration) ! = unavailable_bencher
}

@[markused]
pub fn (mut bencher Bencher) drop() { bencher.resource.drop() }

fn unavailable_bencher(_ &NativeResource, _ &BenchMeasurement, _ &Iteration) ! {
	return error('Criterion Bencher.iter adapter unavailable')
}

pub fn (report &MetricReport) iter(bencher &Bencher, measurement &BenchMeasurement, routine Routine) ! {
	report.discard_pending()
	mut iteration := Iteration{ inner: arc.new(IterationCell{ routine: routine }) }
	defer { iteration.drop() }
	bencher.run(bencher.resource.resource(), measurement, &iteration)!
	report.record_sample(iteration.inner.get().iterations)
}
