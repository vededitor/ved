module tserrorcountbench

import sync.arc

// GPUI, language registry and tree-sitter are external dependencies. Native
// handles are shared exactly as Arc snapshots are; final destruction releases
// the native allocation. No parser result is invented by this adapter.
pub struct Native implements Drop {
pub:
	id u64
	release fn (u64) = no_resource
	count fn (u64) int = missing_error_counter
}

fn no_resource(_ u64) {}
fn missing_error_counter(_ u64) int { panic('count_tree_sitter_errors adapter is not installed') }
pub fn (mut native Native) drop() { native.release(native.id) }

pub struct Language {
pub:
	name string
	native arc.Arc[Native]
}

pub struct Buffer {
pub:
	native arc.Arc[Native]
}

pub struct BufferSnapshot {
pub:
	bytes int
	native arc.Arc[Native]
}

pub fn (snapshot &BufferSnapshot) count_errors() int {
	native := snapshot.native.get()
	return native.count(native.id)
}

pub struct LanguageTask {
pub:
	native arc.Arc[Native]
	is_ready fn (&Native) bool @[required]
	complete fn (&Native) !Language @[required]
}

pub fn (task &LanguageTask) ready() bool { return task.is_ready(task.native.get()) }

pub fn (task LanguageTask) wait() !Language {
	defer { drop_owned(task) }
	return task.complete(task.native.get())
}

pub struct ParsedCase {
pub:
	label string
	bytes int
	error_count int
	snapshot BufferSnapshot
}

pub fn (case &'a ParsedCase) buffer_snapshot['a]() &'a BufferSnapshot { return &case.snapshot }

pub struct RuntimeConfig {
pub:
	single_context bool = true
	test_settings_store bool = true
	fake_filesystem bool = true
	unavailable_node_runtime bool = true
}

// The criterion callback must run iteration once per measurement and consume
// its returned integer as the benchmark result, matching Criterion::iter.
pub interface Host {
mut:
	initialize(config RuntimeConfig) !
	language_for_name(name &string) !LanguageTask
	run_until_parked()
	new_buffer(source string, language Language) !Buffer
	is_parsing(buffer &Buffer) bool
	snapshot(buffer &Buffer) !BufferSnapshot
	begin_group(name &string) !
	bench_with_input(case &ParsedCase, iteration fn (&ParsedCase) int) !
	finish_group() !
}

pub struct MissingHost {}
pub fn (mut _ MissingHost) initialize(_ RuntimeConfig) ! { return error('GPUI TestAppContext and languages::init adapters are not installed') }
pub fn (mut _ MissingHost) language_for_name(_ &string) !LanguageTask { return error('LanguageRegistry adapter is not installed') }
pub fn (mut _ MissingHost) run_until_parked() { panic('GPUI executor adapter is not installed') }
pub fn (mut _ MissingHost) new_buffer(_ string, _ Language) !Buffer { return error('Buffer::local adapter is not installed') }
pub fn (mut _ MissingHost) is_parsing(_ &Buffer) bool { panic('Buffer::is_parsing adapter is not installed') }
pub fn (mut _ MissingHost) snapshot(_ &Buffer) !BufferSnapshot { return error('Buffer::snapshot adapter is not installed') }
pub fn (mut _ MissingHost) begin_group(_ &string) ! { return error('Criterion adapter is not installed') }
pub fn (mut _ MissingHost) bench_with_input(_ &ParsedCase, _ fn (&ParsedCase) int) ! { return error('Criterion adapter is not installed') }
pub fn (mut _ MissingHost) finish_group() ! { return error('Criterion adapter is not installed') }

pub fn build_case(mut context Host, language_name &string, variant_name &string, source string, expect_errors bool) !ParsedCase {
	language_task := context.language_for_name(language_name)!
	for !language_task.ready() { context.run_until_parked() }
	language := language_task.wait() or { return error('failed to load ${*language_name}: ${err.msg()}') }
	buffer := context.new_buffer(source, language)!
	defer { drop_owned(buffer) }
	context.run_until_parked()
	for context.is_parsing(&buffer) { context.run_until_parked() }
	snapshot := context.snapshot(&buffer)!
	error_count := snapshot.count_errors()
	if expect_errors {
		assert error_count > 0, 'expected tree-sitter errors for ${*language_name}/${*variant_name}'
	} else {
		assert error_count == 0, 'expected no tree-sitter errors for ${*language_name}/${*variant_name}'
	}
	return ParsedCase{
		label: '${language_name.to_lower()}/${*variant_name}_${snapshot.bytes / 1024}kb_${error_count}e'
		bytes: snapshot.bytes
		error_count: error_count
		snapshot: snapshot
	}
}

pub fn parsed_cases(mut context Host) ![]ParsedCase {
	context.initialize(RuntimeConfig{})!
	rust := 'Rust'
python := 'Python'
go_language := 'Go'
typescript := 'TypeScript'
tsx := 'TSX'
json := 'JSON'
yaml := 'YAML'
css := 'CSS'
valid := 'valid'
error_heavy := 'error_heavy'
	mut cases := []ParsedCase{}
	cases << build_case(mut context, &rust, &valid, rust_source(900), false)!
	cases << build_case(mut context, &rust, &error_heavy, rust_source_with_errors(900), true)!
	cases << build_case(mut context, &python, &valid, python_source(1100), false)!
	cases << build_case(mut context, &python, &error_heavy, python_source_with_errors(1100), true)!
	cases << build_case(mut context, &go_language, &valid, go_source(1000), false)!
	cases << build_case(mut context, &go_language, &error_heavy, go_source_with_errors(1000), true)!
	cases << build_case(mut context, &typescript, &valid, typescript_source(1000), false)!
	cases << build_case(mut context, &typescript, &error_heavy, typescript_source_with_errors(1000), true)!
	cases << build_case(mut context, &tsx, &valid, tsx_source(350), false)!
	cases << build_case(mut context, &tsx, &error_heavy, tsx_source_with_errors(350), true)!
	cases << build_case(mut context, &json, &valid, json_source(2200), false)!
	cases << build_case(mut context, &json, &error_heavy, json_source_with_errors(2200), true)!
	cases << build_case(mut context, &yaml, &valid, yaml_source(2200), false)!
	cases << build_case(mut context, &yaml, &error_heavy, yaml_source_with_errors(2200), true)!
	cases << build_case(mut context, &css, &valid, css_source(2400), false)!
	cases << build_case(mut context, &css, &error_heavy, css_source_with_errors(2400), true)!
	return cases
}

#include "@VMODROOT/modules/agent/edit_prediction/tserrorcountbench/ownership_checks/black_box.h"
fn C.tsec_black_box(int) int

pub fn benchmark_iteration(case &ParsedCase) int {
	C.tsec_black_box(case.bytes)
	C.tsec_black_box(case.error_count)
	return C.tsec_black_box(case.snapshot.count_errors())
}

pub fn ts_error_count_benchmark(mut context Host) ! {
	cases := parsed_cases(mut context)!
	defer { drop_owned(cases) }
	group_name := 'ts_error_count/full_file'
	context.begin_group(&group_name)!
	for case in &cases { context.bench_with_input(case, benchmark_iteration)! }
	context.finish_group()!
}
