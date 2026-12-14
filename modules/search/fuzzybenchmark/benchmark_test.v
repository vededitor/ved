// vtest vflags: -ownership
module fuzzybenchmark

import sync.arc
import modules.search.fuzzymatcher
import modules.search.fuzzynucleostrings

__global (
	executor_release_count int
)

fn count_executor_release(_ u64) { executor_release_count++ }
fn inspect_executor_clone(pair &arc.Arc[ExecutorPair]) {
	clone := pair.clone()
	assert clone.get().background.id() == 2 && clone.get().foreground.id() == 3
}
fn executor_owners_scope() {
	dispatcher := native_handle(1, count_executor_release)
	pair := arc.new(ExecutorPair{background: native_handle(2, count_executor_release),
		foreground: native_handle(3, count_executor_release)})
	inspect_executor_clone(&pair)
	assert dispatcher.id() == 1 && executor_release_count == 0
}
fn test_native_executor_handles_release_original_fields_once() {
	executor_release_count = 0
	executor_owners_scope()
	assert executor_release_count == 3
}

struct FixtureMatcher {
mut:
	executor_events []string
	string_calls int
	path_calls int
	smart_path_calls int
	queries []string
}
fn release_fixture(_ u64) {}
fn (mut matcher FixtureMatcher) new_dispatcher(seed u64) !NativeHandle {
	assert seed == 0
	matcher.executor_events << 'dispatcher'
	return native_handle(1, release_fixture)
}
fn (mut matcher FixtureMatcher) new_background(dispatcher NativeHandle) !NativeHandle {
	assert dispatcher.id() == 1
	matcher.executor_events << 'background'
	return native_handle(2, release_fixture)
}
fn (mut matcher FixtureMatcher) new_foreground(dispatcher NativeHandle) !NativeHandle {
	assert dispatcher.id() == 1
	matcher.executor_events << 'foreground'
	return native_handle(3, release_fixture)
}
fn (mut matcher FixtureMatcher) nucleo_strings(candidates &[]fuzzynucleostrings.StringMatchCandidate, query &string, options NucleoStringOptions, cancel &arc.Atomic[bool], foreground &NativeHandle, background NativeHandle) !MatchOutput {
	assert candidates.len in [100, 1000, 10000]
	assert candidates[0].id == 0 && *candidates[0].string.get() == 'src/parser.rs'
	assert options.case_mode == .ignore && options.max_results == 0 && options.length_penalty
	assert !cancel.load() && foreground.id() == 3 && background.id() == 2
	matcher.string_calls++
	matcher.queries << query.clone()
	return MatchOutput{}
}
fn (mut matcher FixtureMatcher) fuzzy_strings(candidates &[]fuzzymatcher.StringCandidate, query &string, options FuzzyStringOptions, cancel &arc.Atomic[bool], foreground &NativeHandle, background NativeHandle) !MatchOutput {
	assert candidates.len in [100, 1000, 10000]
	assert candidates[0].id == 0 && candidates[0].text == 'src/parser.rs'
	assert !options.smart_case && options.penalize_length && options.max_results == candidates.len
	assert !cancel.load() && foreground.id() == 3 && background.id() == 2
	matcher.string_calls++
	matcher.queries << query.clone()
	return MatchOutput{}
}
fn (mut matcher FixtureMatcher) nucleo_paths(input NucleoPathInput, worktree_id u32, root ?string, options NucleoPathOptions, style PathStyle) !MatchOutput {
	assert worktree_id == 0 && root == none && style == .unix
	assert input.candidates.entries.len in [100, 1000, 10000]
	assert !input.candidates.entries[0].is_dir && input.candidates.prefix == none
	assert *input.candidates.path(0) == 'src/parser.rs'
	assert options.max_results == 0
	if options.case_mode == .smart { matcher.smart_path_calls++ }
	matcher.path_calls++
	matcher.queries << input.query.text().clone()
	return MatchOutput{}
}
fn (mut matcher FixtureMatcher) fuzzy_paths(input FuzzyPathInput, worktree_id u32, root ?string, options FuzzyPathOptions, style PathStyle) !MatchOutput {
	assert worktree_id == 0 && root == none && style == .unix
	assert !options.smart_case && options.max_results == input.candidates.entries.len
	assert *input.candidates.path(0) == 'src/parser.rs'
	chars := 'src/parser.rs'.runes()
	assert input.candidates.entries[0].char_bag.bits == fuzzymatcher.char_bag(&chars).bits
	matcher.path_calls++
	matcher.queries << input.query.text().clone()
	return MatchOutput{}
}

// This host validates orchestration only. It deliberately records no durations
// or throughput and supplies no fake claim about native matcher performance.
struct FixtureCriterion {
mut:
	groups []string
	finished int
	string_cases int
	path_cases int
	phases []string
}
fn (mut criterion FixtureCriterion) begin_group(label &string) ! { criterion.groups << label.clone() }
fn (mut criterion FixtureCriterion) bench_string(id &BenchmarkId, batch BatchSize, mut benchmark StringBenchmark, mut matcher MatcherHost) ! {
	assert batch == .small_input
	assert id.size == benchmark.size && id.engine == benchmark.engine.str()
	assert benchmark.query_index == 0
	for _ in 0 .. 2 {
		criterion.phases << 'setup'
		input := benchmark.setup()
		criterion.phases << 'timed'
		output := benchmark.run(input, mut matcher)!
		assert output.matches.len == 0
	}
	assert benchmark.query_index == 2
	criterion.string_cases++
}
fn (mut criterion FixtureCriterion) bench_path(id &BenchmarkId, batch BatchSize, mut benchmark PathBenchmark, mut matcher MatcherHost) ! {
	assert batch == .small_input
	assert id.size == benchmark.size && id.engine == benchmark.engine.str()
	assert benchmark.query_index == 0
	criterion.phases << 'setup'
	input := benchmark.setup()
	match input {
		NucleoPathInput { assert input.candidates.entries.len == id.size }
		FuzzyPathInput { assert input.candidates.entries.len == id.size }
	}
	criterion.phases << 'timed'
	output := benchmark.run(input, mut matcher)!
	assert output.matches.len == 0
	assert benchmark.query_index == 1
	criterion.path_cases++
}
fn (mut criterion FixtureCriterion) finish_group() ! { criterion.finished++ }

fn test_deterministic_lcg_candidates_and_conversion() {
	queries := generate_queries(3)
	assert queries.one == ['ren', 'sea', 'buf']
	assert queries.two == ['workspace mat', 'set rep', 'ter col']
	assert queries.four == ['par workspace ter executor', 'key edi sea ter', 'dia str col out']
	zero := generate_queries(0)
	assert zero.one.len == 0 && zero.two.len == 0 && zero.four.len == 0
	candidates := generate_candidates(985)
	assert candidates[0].id == 0 && *candidates[0].string.get() == 'src/parser.rs'
	assert *candidates[23].string.get() == 'crates/lsp/src/parser.rs'
	assert *candidates[24].string.get() == 'src/main.rs'
	assert *candidates[984].string.get() == 'src/parser.rs'
	fuzzy := to_fuzzy_candidates(&candidates)
	assert fuzzy.len == candidates.len && fuzzy[24].id == 24 && fuzzy[24].text == 'src/main.rs'
}

fn retained_paths() FuzzyPathCandidates {
	corpus := generate_path_strings(2)
	return generate_fuzzy_path_candidates(&corpus)
}
fn test_owned_path_corpus_retention_and_ascii_capitalization() {
	retained := retained_paths()
	assert *retained.path(1) == 'crates/gpui/src/parser.rs'
	corpus := generate_path_strings(25)
	nucleo := generate_nucleo_path_candidates(&corpus)
	assert nucleo.entries.len == 25 && *nucleo.path(24) == 'src/main.rs'
	assert nucleo.prefix == none && !nucleo.entries[0].is_dir
	input := '\u2003alpha\tβeta   zED\n'
	assert capitalize_each_word(&input) == 'Alpha βeta ZED'
	empty := '\u2003\n'
	assert capitalize_each_word(&empty) == ''
}

fn test_query_setup_cycles_without_consuming_retained_input() {
	mut benchmark := PathBenchmark{corpus: generate_path_strings(1), queries: arc.new(QueryList{values: ['first', 'second']}), engine: .nucleo, size: 1}
	first := benchmark.setup()
	second := benchmark.setup()
	third := benchmark.setup()
	match first { NucleoPathInput { assert *first.query.text() == 'first' } else { assert false } }
	match second { NucleoPathInput { assert *second.query.text() == 'second' } else { assert false } }
	match third { NucleoPathInput { assert *third.query.text() == 'first' } else { assert false } }
	assert benchmark.query_index == 3
}

fn test_timed_string_query_owner_is_released_on_success_and_error() {
	queries := arc.new(QueryList{values: ['par']})
	nucleo := generate_candidates(100)
	fuzzy := to_fuzzy_candidates(&nucleo)
	mut benchmark := StringBenchmark{queries: queries.clone(),
		candidates: arc.new(StringCandidates{nucleo: nucleo, fuzzy: fuzzy}),
		executors: arc.new(ExecutorPair{background: native_handle(2, release_fixture),
			foreground: native_handle(3, release_fixture)}),
		cancel: arc.new_atomic(false), engine: .nucleo, size: 100}
	mut matcher := FixtureMatcher{}
	input := benchmark.setup()
	assert queries.strong_count() == 3
	output := benchmark.run(input, mut matcher) or { panic(err) }
	assert output.matches.len == 0
	assert queries.strong_count() == 2
	next := benchmark.setup()
	assert queries.strong_count() == 3
	mut missing := MissingMatcherHost{}
	benchmark.run(next, mut missing) or {
		assert err.msg().contains('not connected')
		assert queries.strong_count() == 2
		return
	}
	assert false
}

fn test_all_benchmark_groups_options_and_setup_timed_separation() {
	mut criterion := FixtureCriterion{}
	mut matcher := FixtureMatcher{}
	run_benchmarks(mut criterion, mut matcher) or { panic(err) }
	assert matcher.executor_events == ['dispatcher', 'background', 'foreground']
	assert criterion.groups == ['1-word', '2-word', '4-word', 'path/1-word', 'path/2-word', 'path/4-word', 'path_smart/1-word', 'path_smart/2-word', 'path_smart/4-word']
	assert criterion.finished == 9 && criterion.string_cases == 18 && criterion.path_cases == 36
	assert matcher.string_calls == 36 && matcher.path_calls == 36 && matcher.smart_path_calls == 9
	for index, phase in criterion.phases { assert phase == if index % 2 == 0 { 'setup' } else { 'timed' } }
	assert matcher.queries[0..4] == ['ren', 'sea', 'ren', 'sea']
}

fn test_missing_native_adapters_fail_explicitly() {
	mut criterion := MissingCriterionHost{}
	mut matcher := MissingMatcherHost{}
	run_benchmarks(mut criterion, mut matcher) or { assert err.msg().contains('not connected'); return }
	assert false
}
