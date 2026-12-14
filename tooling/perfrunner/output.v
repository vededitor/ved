// SPDX-License-Identifier: Apache-2.0
// Pinned source: tooling/perf/src/implementation.rs, 1ee5d079e0c70319134f3579db345be210b808bb.
module perfrunner

import math
import json2

//! The implementation of the this crate is kept in a separate module
//! so that it is easy to publish this crate as part of GPUI's dependencies

pub const suf_normal = '__ZED_PERF_FN'
pub const suf_mdata = '__ZED_PERF_MDATA'
pub const iter_env_var = 'ZED_PERF_ITER'
pub const mdata_line_pref = 'ZED_MDATA_'
pub const mdata_ver = u32(0)
pub const weight_default = u8(50)
pub const noise_cutoff_millis = f64(250)
pub const iter_count_line_name = 'iter_count'
pub const weight_line_name = 'weight'
pub const importance_line_name = 'importance'
pub const version_line_name = 'version'
pub const runs_dir = '.perf-runs'

/// How relevant a benchmark is.
pub enum Importance {
	fluff     = 0
	iffy      = 1
	average   = 2
	important = 3
	critical  = 4
}

pub fn (importance Importance) str() string {
	return match importance {
		.critical { 'critical' }
		.important { 'important' }
		.average { 'average' }
		.iffy { 'iffy' }
		.fluff { 'fluff' }
	}
}

/// Why or when did this test fail?
pub enum FailKind {
	triage
	profile
	version_mismatch
	bad_metadata
	skipped
}

pub fn (failure FailKind) str() string {
	return match failure {
		.triage { 'errored in triage' }
		.profile { 'errored while profiling' }
		.version_mismatch { 'test version mismatch' }
		.bad_metadata { 'bad test metadata' }
		.skipped { 'skipped' }
	}
}

pub struct Iterations {
	value u64 = 1
}

pub fn iterations(value u64) !Iterations {
	if value == 0 { return error('iteration count must be nonzero') }
	return Iterations{value}
}

pub fn (count Iterations) get() u64 { return count.value }

/// Information about a given perf test.
pub struct TestMdata {
pub:
	version    u32
	iterations ?Iterations
	importance Importance = .average
	weight     u8         = weight_default
}

// Duration retains Rust's integral seconds/nanoseconds representation. The
// millisecond denominator is truncated, while formatted durations retain nanos.
pub struct Duration {
pub:
	seconds     u64
	nanoseconds u32
}

pub fn milliseconds(value u64) Duration {
	return Duration{value / 1000, u32(value % 1000) * 1000000}
}

fn (duration Duration) whole_milliseconds() f64 {
	return f64(duration.seconds) * 1000 + f64(duration.nanoseconds / 1000000)
}

fn (duration Duration) precise_milliseconds() f64 {
	return (f64(duration.seconds) + f64(duration.nanoseconds) / 1000000000) * 1000
}

/// The actual timings of a test, as measured by Hyperfine.
pub struct Timings {
pub:
	mean   Duration
	stddev Duration
}

/// How many iterations does this test seem to do per second?
pub fn (timings Timings) iters_per_sec(total_iters Iterations) f64 {
	return (1000.0 / timings.mean.whole_milliseconds()) * f64(total_iters.value)
}

pub struct TestResult implements IClone {
pub:
	name     string
	metadata ?TestMdata
	timings  ?Timings
	failure  FailKind
}

/// Aggregate output of all tests run by this handler.
pub struct Output implements IClone {
mut:
	tests []TestResult
}

/// Instantiates an empty "output". Useful for merging.
pub fn blank() Output { return Output{} }

pub fn (output &'a Output) rows['a]() &'a []TestResult { return &output.tests }

/// Reports a success and adds it to this run's `Output`.
pub fn (mut output Output) success(name &string, metadata TestMdata, iters Iterations, timings Timings) {
	output.tests << TestResult{
		name:     name.clone()
		metadata: TestMdata{ ...metadata, iterations: iters }
		timings:  timings
	}
}

/// Reports a failure and adds it to this run's `Output`. If this test was tried
/// with some number of iterations (i.e. this was not a version mismatch or skipped
/// test), it should be reported also.
pub fn (mut output Output) failure(name &string, metadata ?TestMdata, attempted_iters ?Iterations, kind FailKind) {
	updated := if data := metadata {
		?TestMdata(TestMdata{ ...data, iterations: attempted_iters })
	} else {
		?TestMdata(none)
	}
	output.tests << TestResult{ name: name.clone(), metadata: updated, failure: kind }
}

/// True if no tests executed this run.
pub fn (output &Output) is_empty() bool { return output.tests.len == 0 }

fn compare_results(first &TestResult, second &TestResult) int {
	// Tests where we got no metadata go at the end.
	// Preserve the actual pinned comparator: None precedes Some, despite this
	// source comment. Equally ranked metadata is not tie-broken by test name.
	if a := first.metadata {
		if b := second.metadata {
			// Then sort by importance, then weight.
			if int(a.importance) != int(b.importance) {
				return int(a.importance) - int(b.importance)
			}
			return int(a.weight) - int(b.weight)
		}
		return 1
	}
	if second.metadata != none { return -1 }
	// Lastly by name.
	return if first.name < second.name {
		-1
	} else if first.name > second.name {
		1
	} else {
		0
	}
}

/// Sorts the runs in the output in the order that we want them printed.
pub fn (mut output Output) sort() { output.tests.sort_with_compare(compare_results) }

/// Merges the output of two runs, appending a prefix to the results of the new run.
pub fn (mut output Output) merge(other Output, prefix ?string) {
	pref := if value := prefix { 'crates/${value}::' } else { '' }
	for test in other.tests {
		output.tests << TestResult{ ...test, name: pref + test.name }
	}
}

struct CategoryEntry {
	importance Importance
	name       string
	timings    Timings
	iterations Iterations
	weight     u8
}

/// Collapses the `PerfReport` into a `HashMap` over `Importance`, with
/// each importance category having its tests contained.
// Flat entries implement the same (category, name) key and last-write-wins
// behavior without nesting owning V arrays behind mutable indexed projections.
fn (output &Output) collapse() []CategoryEntry {
	mut entries := []CategoryEntry{}
	// Visiting successful rows backwards selects exactly the final value for
	// each (category, name) key, as HashMap::insert does in the source.
	for index := output.tests.len - 1; index >= 0; index-- {
		test := &output.tests[index]
		metadata := test.metadata or { continue }
		timings := test.timings or { continue }
		count := metadata.iterations or { panic('successful benchmark lacks iterations') }
		mut duplicate := false
		for i in 0 .. entries.len {
			if entries[i].importance == metadata.importance && entries[i].name == test.name {
				duplicate = true
				break
			}
		}
		if duplicate { continue }
		entries << CategoryEntry{metadata.importance, test.name.clone(), timings, count, metadata.weight}
	}
	return entries
}

pub struct PerfDelta {
pub:
	max  f64
	mean f64
	min  f64
}

pub struct CategoryDelta {
pub:
	importance Importance
	delta      PerfDelta
}

/// Shim type for reporting all performance deltas across importance categories.
pub struct PerfReport {
pub:
	deltas []CategoryDelta
}

/// Evaluates the performance of `self` against `baseline`. The latter is taken
/// as the comparison point, i.e. a positive resulting `PerfReport` means that
/// `self` performed better.
pub fn (output Output) compare_perf(baseline Output) PerfReport {
	self_data := output.collapse()
	other_data := baseline.collapse()
	mut categories := []Importance{}
	mut deltas := []CategoryDelta{}
	for category_index in 0 .. self_data.len {
		category := self_data[category_index].importance
		if category in categories { continue }
		categories << category
		// Only compare categories where both           meow
		// runs have data.                              /
		mut found := false
		for i in 0 .. other_data.len {
			if other_data[i].importance == category { found = true; break }
		}
		if !found { continue }
		mut maximum := -1.7976931348623157e308
		mut minimum := 1.7976931348623157e308
		// Running totals for averaging out tests.
		mut numerator := f64(0)
		mut denominator := u32(0)
		// Yeah this is O(n^2), but realistically it'll hardly be a bottleneck.
		for i in 0 .. self_data.len {
			entry := &self_data[i]
			if entry.importance != category { continue }
			// Only use the new weights if they conflict.
			for j in 0 .. other_data.len {
				previous := &other_data[j]
				if previous.importance != category || previous.name != entry.name { continue }
				shift := previous.timings.iters_per_sec(previous.iterations) / entry.timings.iters_per_sec(entry.iterations) - 1
				if shift > maximum { maximum = shift }
				if shift < minimum { minimum = shift }
				numerator += shift * f64(entry.weight)
				denominator += u32(entry.weight)
				break
			}
		}
		// There were no runs here!
		if denominator == 0 { continue }
		// TODO: also aggregate standard deviation? That's harder to keep
		// meaningful, though, since we dk which tests are correlated.
		deltas << CategoryDelta{category, PerfDelta{maximum, numerator / f64(denominator), minimum}}
	}
	return PerfReport{deltas}
}

fn fixed(value f64, precision int) string {
	if math.is_nan(value) { return 'NaN' }
	if math.is_inf(value, 1) { return 'inf' }
	if math.is_inf(value, -1) { return '-inf' }
	return if precision == 1 { '${value:.1f}' } else { '${value:.2f}' }
}

pub fn (output &Output) str() string {
	// Don't print the header for an empty run.
	if output.tests.len == 0 { return '' }
	// We want to print important tests at the top, then alphabetical.
	mut sorted := output.clone()
	sorted.sort()
	// Markdown header for making a nice little table :>
	mut text := '| Command | Iter/sec | Mean [ms] | SD [ms] | Iterations | Importance (weight) |\n|:---|---:|---:|---:|---:|---:|\n'
	for test in sorted.tests {
		if metadata := test.metadata {
			if timings := test.timings {
				// Happy path.
				// If the test succeeded, then metadata.iterations is Some(_).
				count := metadata.iterations or { panic('successful benchmark lacks iterations') }
				// Very small mean runtimes will give inaccurate
				// results. Should probably also penalise weight.
				mean := timings.mean.precise_milliseconds()
				mean_text := fixed(mean, 2) + if mean < noise_cutoff_millis / 8 {
					' (unreliable)'
				} else {
					''
				}
				text += '| ${test.name} | ${fixed(timings.iters_per_sec(count), 2)} | ${mean_text} | ${fixed(timings.stddev.precise_milliseconds(), 2)} | ${count.value} | ${metadata.importance} (${metadata.weight}) |\n'
			} else {
				// We have (some) metadata, but the test errored.
				count := if value := metadata.iterations { value.value.str() } else { 'N/A' }
				text += '| (${test.failure}) ${test.name} | N/A | N/A | N/A | ${count} | ${metadata.importance} (${metadata.weight}) |\n'
			}
		} else {
			// No metadata, couldn't even parse the test output.
			if test.timings != none { panic('successful benchmark lacks metadata') }
			text += '| (${test.failure}) ${test.name} | N/A | N/A | N/A | N/A | N/A |\n'
		}
	}
	return text
}

fn prettify(value f64) string {
	sign := if value > 0.05 {
		'↑'
	} else if value > 0 {
		'±↑'
	} else if value > -0.05 {
		'±↓'
	} else {
		'↓'
	}
	return '${sign} ${fixed(math.abs(value) * 100, 1)}%'
}

pub fn (report &PerfReport) str() string {
	if report.deltas.len == 0 { return '(no matching tests)' }
	// We don't want to print too many newlines at the end, so handle newlines
	// a little jankily like this.
	mut text := '| Category | Max | Mean | Min |\n|:---|---:|---:|---:|'
	for i := report.deltas.len - 1; i >= 0; i-- {
		row := report.deltas[i]
		// Pretty-print these instead of just using the float display impl.
		text += '\n| ${row.importance} | ${prettify(row.delta.max)} | ${prettify(row.delta.mean)} | ${prettify(row.delta.min)} |'
	}
	return text
}

// These serializers preserve serde's enum spellings, tuple rows, Result tags,
// optional nonzero iteration counts, and std::time::Duration objects.
fn duration_json(duration Duration) string {
	return '{"secs":${duration.seconds},"nanos":${duration.nanoseconds}}'
}

fn importance_json(value Importance) string { return value.str().capitalize() }

fn failure_json(value FailKind) string {
	return match value {
		.triage { 'Triage' }
		.profile { 'Profile' }
		.version_mismatch { 'VersionMismatch' }
		.bad_metadata { 'BadMetadata' }
		.skipped { 'Skipped' }
	}
}

pub fn (output &Output) encode() string {
	mut rows := []string{}
	for test in output.tests {
		metadata := if data := test.metadata {
			count := if value := data.iterations { value.value.str() } else { 'null' }
			'{"version":${data.version},"iterations":${count},"importance":${json2.encode(importance_json(data.importance))},"weight":${data.weight}}'
		} else {
			'null'
		}
		result := if timing := test.timings {
			'{"Ok":{"mean":${duration_json(timing.mean)},"stddev":${duration_json(timing.stddev)}}}'
		} else {
			'{"Err":${json2.encode(failure_json(test.failure))}}'
		}
		rows << '[${json2.encode(test.name)},${metadata},${result}]'
	}
	return '{"tests":[${rows.join(',')}]}'
}
