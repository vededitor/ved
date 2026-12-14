module tserrorcountbench

import sync.arc

#include "@VMODROOT/modules/agent/edit_prediction/tserrorcountbench/ownership_checks/counters.h"
fn C.tsec_reset()
fn C.tsec_set_ready(int)
fn C.tsec_is_ready() int
fn C.tsec_release(u64)
fn C.tsec_released(int) int

fn release_native(id u64) { C.tsec_release(id) }
fn count_native(id u64) int { return int((id - 1) % 2) }
fn language_ready(_ &Native) bool { return C.tsec_is_ready() != 0 }
fn finish_language(_ &Native) !Language {
	return Language{name: 'language', native: arc.new(Native{id: 220, release: release_native})}
}

struct FixtureHost {
mut:
	initialized bool
	cases int
	last_bytes int
	parse_polls int
	parks int
	languages []string
	labels []string
	group string
	finished bool
	load_failure bool
}

fn (mut host FixtureHost) initialize(config RuntimeConfig) ! {
	assert config.single_context && config.test_settings_store
	assert config.fake_filesystem && config.unavailable_node_runtime
	host.initialized = true
}
fn failing_language(_ &Native) !Language { return error('grammar unavailable') }
fn (mut host FixtureHost) language_for_name(name &string) !LanguageTask {
	host.languages << name.clone()
	C.tsec_set_ready(0)
	return LanguageTask{
		native: arc.new(Native{id: 200, release: release_native})
		is_ready: language_ready
		complete: if host.load_failure { failing_language } else { finish_language }
	}
}
fn (mut host FixtureHost) run_until_parked() { host.parks++; assert host.parks < 1000; C.tsec_set_ready(1) }
fn (mut host FixtureHost) new_buffer(source string, language Language) !Buffer {
	defer { drop_owned(language) }
	assert language.name == 'language'
	host.cases++
	host.last_bytes = source.len
	host.parse_polls = 0
	return Buffer{native: arc.new(Native{id: u64(host.cases), release: release_native, count: count_native})}
}
fn (mut host FixtureHost) is_parsing(_ &Buffer) bool { host.parse_polls++; return host.parse_polls == 1 }
fn (mut host FixtureHost) snapshot(buffer &Buffer) !BufferSnapshot {
	return BufferSnapshot{bytes: host.last_bytes, native: buffer.native.clone()}
}
fn (mut host FixtureHost) begin_group(name &string) ! { host.group = name.clone() }
fn (mut host FixtureHost) bench_with_input(case &ParsedCase, iteration fn (&ParsedCase) int) ! {
	assert iteration(case) == case.error_count
	assert iteration(case) == case.error_count
	host.labels << case.label.clone()
}
fn (mut host FixtureHost) finish_group() ! { host.finished = true }

fn test_replacements_are_nonoverlapping_and_capped_from_first_occurrence() {
	println('test_replacements_are_nonoverlapping_and_capped_from_first_occurrence')
	aa := 'aa'
	x := 'x'
	e := 'é'
	lambda := 'λ'
	changed := 'changed'
	mut text := 'aaaaa'.to_owned()
	text = replace_nth_occurrences(&text, &aa, &x, 2, 1)
	assert text == 'xaaa'
	mut unicode := 'é/é/é/é'.to_owned()
	unicode = replace_nth_occurrences(&unicode, &e, &lambda, 2, 2)
	assert unicode == 'λ/é/λ/é'
	mut untouched := 'unchanged'.to_owned()
	untouched = replace_nth_occurrences(&untouched, &changed, &x, 1, 0)
	assert untouched == 'unchanged'
}

fn test_source_templates_and_literal_javascript_interpolation() {
	println('test_source_templates_and_literal_javascript_interpolation')
	assert rust_source(0).ends_with('    }\n}\n\n')
	assert rust_source(2).contains('pub fn compute_value_1(input: usize)')
	assert python_source(2).contains('total += offset + 1\n')
	assert go_source(2).contains('func ComputeValue1(inputValue int) int {')
	assert typescript_source(2).contains('export function computeValue1(inputValue: number)')
	assert tsx_source(2).contains('label={`widget-1-\${value}`}')
	assert tsx_source(0).contains('label={`item-\${value}`}')
	assert json_source(0) == '{\n  "items": [\n  ]\n}\n'
	assert json_source(11).contains('"metrics": { "count": 31, "ratio": 1 }')
	assert json_source(2).contains('"metrics": { "count": 4, "ratio": 0.1 }')
	assert json_source(2).ends_with('    }\n  ]\n}\n')
	assert yaml_source(11).ends_with('    ratio: 1\n')
	assert css_source(2).contains('color: rgb(17, 31, 47);')
}

fn test_error_variants_preserve_upstream_frequencies_and_caps() {
	println('test_error_variants_preserve_upstream_frequencies_and_caps')
	assert rust_source_with_errors(900).count('    if total % 2 == 0 \n') == 48
	assert python_source_with_errors(1100).count('    if total % 2 == 0\n') == 48
	assert go_source_with_errors(1000).count('\tfor offset := 0; offset < 32; offset++ \n') == 48
	assert typescript_source_with_errors(1000).count('  return total % 2 === 0 ? total / 2 : ;\n') == 59
	assert tsx_source_with_errors(350).count('  const items = Array.from({ length: 16 }, (_, value) => ); // ') == 32
	assert json_source_with_errors(2200).count('      "enabled": ,\n') == 64
	assert yaml_source_with_errors(2200).count('    count ') == 64
	assert css_source_with_errors(2400).count('  gap 12px;\n') == 64
}

fn test_benchmark_runs_all_sixteen_cases_in_order_and_releases_snapshots() {
	println('test_benchmark_runs_all_sixteen_cases_in_order_and_releases_snapshots')
	C.tsec_reset()
	mut host := FixtureHost{}
	ts_error_count_benchmark(mut host) or { panic(err) }
	assert host.initialized && host.finished
	assert host.group == 'ts_error_count/full_file'
	assert host.cases == 16 && host.labels.len == 16
	assert host.languages == ['Rust', 'Rust', 'Python', 'Python', 'Go', 'Go', 'TypeScript', 'TypeScript', 'TSX', 'TSX', 'JSON', 'JSON', 'YAML', 'YAML', 'CSS', 'CSS']
	assert host.parks == 48
	for index, label in host.labels {
		assert label.ends_with(if index % 2 == 0 { 'kb_0e' } else { 'kb_1e' })
		assert C.tsec_released(index + 1) == 1
	}
	assert C.tsec_released(200) == 16
	assert C.tsec_released(220) == 16
}

fn test_language_load_error_keeps_context_and_drops_task() {
	println('test_language_load_error_keeps_context_and_drops_task')
	C.tsec_reset()
	rust := 'Rust'
	valid := 'valid'
	mut host := FixtureHost{load_failure: true}
	build_case(mut host, &rust, &valid, rust_source(1), false) or {
		assert err.msg() == 'failed to load Rust: grammar unavailable'
		assert C.tsec_released(200) == 1
		assert host.cases == 0
		return
	}
	assert false
}

fn test_missing_native_benchmark_is_explicit() {
	println('test_missing_native_benchmark_is_explicit')
	mut host := MissingHost{}
	ts_error_count_benchmark(mut host) or {
		assert err.msg().contains('TestAppContext')
		return
	}
	assert false
}
