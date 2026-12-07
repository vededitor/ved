// vtest vflags: -ownership
module perfrunner

import math
import json2

fn checked_iterations(value u64) Iterations { return iterations(value) or { panic(err) } }

fn timing(mean u64) Timings { return Timings{ mean: milliseconds(mean), stddev: milliseconds(2) } }

fn test_nonzero_counts_and_integral_millisecond_rate() {
	iterations(0) or {
		assert err.msg().contains('nonzero')
		assert checked_iterations(10).get() == 10
		assert timing(250).iters_per_sec(checked_iterations(10)) == 40
		sub_millisecond := Timings{ mean: Duration{ nanoseconds: 999999 } }
		assert math.is_inf(sub_millisecond.iters_per_sec(checked_iterations(1)), 1)
		fractional := Timings{ mean: Duration{ nanoseconds: 1999999 } }
		assert fractional.iters_per_sec(checked_iterations(1)) == 1000
		return
	}
	assert false
}

fn test_success_failure_metadata_and_actual_sort_comparator() {
	mut output := blank()
	assert output.is_empty()
	critical := 'critical'
	average := 'average'
	missing_b := 'β'
	missing_a := 'a'
	output.success(&critical, TestMdata{ importance: .critical }, checked_iterations(4), timing(250))
	output.failure(&average, TestMdata{}, checked_iterations(2), .profile)
	output.failure(&missing_b, none, none, .bad_metadata)
	output.failure(&missing_a, none, none, .skipped)
	output.sort()
	assert (*output.rows())[0].name == 'a'
	assert (*output.rows())[1].name == 'β'
	assert (*output.rows())[2].name == 'average'
	assert (*output.rows())[3].name == 'critical'
	assert (*output.rows())[3].metadata or { panic('metadata') }.iterations or { panic('count') }.get() == 4
	first := TestResult{ name: 'z', metadata: TestMdata{ weight: 12 } }
	second := TestResult{ name: 'a', metadata: TestMdata{ weight: 12 } }
	assert compare_results(&first, &second) == 0
	assert (*output.rows())[2].metadata or { panic('metadata') }.iterations or { panic('count') }.get() == 2
}

fn test_consuming_merge_preserves_existing_names_and_unicode_prefix() {
	mut output := blank()
	mut other := blank()
	first := 'original'
	second := 'two'
	output.failure(&first, none, none, .skipped)
	other.success(&second, TestMdata{}, checked_iterations(1), timing(50))
	output.merge(other, '包')
	assert (*output.rows())[0].name == 'original'
	assert (*output.rows())[1].name == 'crates/包::two'
	mut third := blank()
	third.failure(&second, none, none, .triage)
	output.merge(third, none)
	assert (*output.rows())[2].name == 'two'
}

fn test_comparison_uses_latest_duplicate_current_weights_and_matching_categories() {
	mut current := blank()
	mut previous := blank()
	a := 'a'
	b := 'b'
	missing := 'missing'
	zero := 'zero'
	current.success(&a, TestMdata{ weight: 10 }, checked_iterations(10), timing(250))
	current.success(&a, TestMdata{ weight: 30 }, checked_iterations(10), timing(500))
	current.success(&b, TestMdata{ weight: 10 }, checked_iterations(10), timing(125))
	current.success(&missing, TestMdata{ importance: .critical }, checked_iterations(2), timing(300))
	current.success(&zero, TestMdata{ importance: .fluff, weight: 0 }, checked_iterations(1), timing(250))
	previous.success(&a, TestMdata{ weight: 1 }, checked_iterations(10), timing(250))
	previous.success(&b, TestMdata{ weight: 100 }, checked_iterations(10), timing(250))
	previous.success(&zero, TestMdata{ importance: .fluff }, checked_iterations(1), timing(100))
	report := current.compare_perf(previous)
	assert report.deltas.len == 1
	assert report.deltas[0].importance == .average
	assert report.deltas[0].delta.max == 1
	assert report.deltas[0].delta.min == -0.5
	assert report.deltas[0].delta.mean == 0.625
	assert report.str().ends_with('| average | ↑ 100.0% | ↑ 62.5% | ↓ 50.0% |')
	assert !report.str().ends_with('\n')
	assert blank().compare_perf(blank()).str() == '(no matching tests)'
}

fn test_markdown_output_noise_boundary_failures_and_delta_thresholds() {
	assert blank().str() == ''
	mut output := blank()
	tiny := 'tiny'
	precise := 'precise'
	failed := 'failed'
	unknown := 'unknown'
	output.success(&tiny, TestMdata{}, checked_iterations(2), timing(10))
	output.success(&precise, TestMdata{}, checked_iterations(1), Timings{ mean: Duration{ nanoseconds: 31250000 } })
	output.failure(&failed, TestMdata{}, none, .triage)
	output.failure(&unknown, none, none, .version_mismatch)
	text := output.str()
	assert text.contains('| tiny | 200.00 | 10.00 (unreliable) | 2.00 | 2 | average (50) |')
	assert text.contains('| precise | 32.26 | 31.25 | 0.00 | 1 | average (50) |')
	assert text.contains('| (errored in triage) failed | N/A | N/A | N/A | N/A | average (50) |')
	assert text.contains('| (test version mismatch) unknown | N/A | N/A | N/A | N/A | N/A |')
	assert text.ends_with('\n')
	assert prettify(0.05) == '±↑ 5.0%'
	assert prettify(0) == '±↓ 0.0%'
	assert prettify(-0.05) == '↓ 5.0%'
}

fn test_serde_wire_shape_and_borrowed_output_preservation() {
	mut output := blank()
	name := 'quoted "name"'.to_owned()
	output.success(&name, TestMdata{ importance: .important, weight: 8 }, checked_iterations(3), timing(250))
	wire := output.encode()
	actual := json2.decode[json2.Any](wire) or { panic(err) }
	expected := json2.decode[json2.Any](r'{"tests":[["quoted \"name\"",{"version":0,"iterations":3,"importance":"Important","weight":8},{"Ok":{"mean":{"secs":0,"nanos":250000000},"stddev":{"secs":0,"nanos":2000000}}}]]}') or { panic(err) }
	assert actual == expected
	assert name == 'quoted "name"'
	assert (*output.rows())[0].name == name
}
