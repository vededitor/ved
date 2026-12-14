// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/fuzzy_nucleo/benches/match_benchmark.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module fuzzybenchmark

import sync.arc
import modules.search.fuzzymatcher
import modules.search.fuzzynucleostrings

pub const dirs = ['src', 'crates/gpui/src', 'crates/editor/src', 'crates/fuzzy_nucleo/src',
	'crates/workspace/src', 'crates/project/src', 'crates/language/src', 'crates/terminal/src',
	'crates/assistant/src', 'crates/theme/src', 'tests/integration', 'tests/unit',
	'docs/architecture', 'scripts', 'assets/icons', 'assets/fonts', 'crates/git/src',
	'crates/rpc/src', 'crates/settings/src', 'crates/diagnostics/src', 'crates/search/src',
	'crates/collab/src', 'crates/db/src', 'crates/lsp/src']
pub const filenames = ['parser.rs', 'main.rs', 'executor.rs', 'editor.rs', 'strings.rs',
	'workspace.rs', 'project.rs', 'buffer.rs', 'colors.rs', 'panel.rs', 'renderer.rs',
	'dispatcher.rs', 'matcher.rs', 'paths.rs', 'context.rs', 'toolbar.rs', 'statusbar.rs',
	'keymap.rs', 'config.rs', 'settings.rs', 'diagnostics.rs', 'completion.rs', 'hover.rs',
	'references.rs', 'inlay_hints.rs', 'git_blame.rs', 'terminal.rs', 'search.rs', 'replace.rs',
	'outline.rs', 'breadcrumbs.rs', 'tab_bar.rs', 'Cargo.toml', 'README.md', 'build.sh',
	'LICENSE', 'overview.md', 'string_helpers.rs', 'test_helpers.rs', 'fixtures.json', 'schema.sql']
pub const query_words = ['par', 'edi', 'buf', 'set', 'mat', 'con', 'ren', 'dis', 'sea', 'ter',
	'col', 'hov', 'out', 'rep', 'key', 'too', 'pan', 'str', 'dia', 'com', 'executor',
	'workspace', 'settings', 'terminal', 'breadcrumbs', 'git_blame', 'fixtures', 'schema',
	'config', 'toolbar']

pub struct QuerySets { pub: one []string two []string four []string }
struct Lcg { mut: state u64 = 0xdeadbeef }
fn (mut generator Lcg) next() u64 {
	// LCG: simple, fast, deterministic
	// Unsigned arithmetic has the source's wrapping u64 semantics.
	generator.state = generator.state * u64(6364136223846793005) + 1
	return generator.state >> 33
}
fn (mut generator Lcg) words(arity int, count int) []string {
	mut queries := []string{cap: count}
	for _ in 0 .. count {
		mut words := []string{cap: arity}
		for _ in 0 .. arity { words << query_words[int(generator.next() % u64(query_words.len))] }
		queries << words.join(' ')
	}
	return queries
}
// Deterministic query generation from QUERY_WORDS using a simple LCG.
// Returns `count` queries of each arity: 1, 2, and 4 space-separated words.
pub fn generate_queries(count int) QuerySets {
	assert count >= 0
	mut generator := Lcg{}
	one := generator.words(1, count)
	two := generator.words(2, count)
	four := generator.words(4, count)
	return QuerySets{one: one, two: two, four: four}
}
pub fn generate_candidates(count int) []fuzzynucleostrings.StringMatchCandidate {
	assert count >= 0
	mut candidates := []fuzzynucleostrings.StringMatchCandidate{cap: count}
	for id in 0 .. count {
		directory := dirs[id % dirs.len]
		file := filenames[(id / dirs.len) % filenames.len]
		candidates << fuzzynucleostrings.new(id, '${directory}/${file}')
	}
	return candidates
}
pub fn to_fuzzy_candidates(candidates &[]fuzzynucleostrings.StringMatchCandidate) []fuzzymatcher.StringCandidate {
	mut converted := []fuzzymatcher.StringCandidate{cap: candidates.len}
	for index in 0 .. candidates.len {
		converted << fuzzymatcher.string_candidate(candidates[index].id, candidates[index].string.get().clone())
	}
	return converted
}

struct Paths { values []string }
pub struct PathCorpus { owner arc.Arc[Paths] }
pub fn (corpus &PathCorpus) clone() PathCorpus { return PathCorpus{owner: corpus.owner.clone()} }
pub fn (corpus &PathCorpus) len() int { return corpus.owner.get().values.len }
pub fn (corpus &'a PathCorpus) path['a](index int) &'a string { return &corpus.owner.get().values[index] }

// The source intentionally Box::leak's the corpus for 'static candidates. One
// Arc owner instead keeps the immutable storage alive for every candidate batch
// and releases it after the final batch, without copying strings per iteration.
pub fn generate_path_strings(count int) PathCorpus {
	assert count >= 0
	mut paths := []string{cap: count}
	for id in 0 .. count {
		directory := dirs[id % dirs.len]
		file := filenames[(id / dirs.len) % filenames.len]
		paths << '${directory}/${file}'
	}
	return PathCorpus{owner: arc.new(Paths{values: paths})}
}
pub struct PathEntry { pub: index int is_dir bool char_bag fuzzymatcher.CharBag }
pub struct NucleoPathCandidates {
	corpus PathCorpus
pub:
	entries []PathEntry
	prefix ?string
}
pub struct FuzzyPathCandidates {
	corpus PathCorpus
pub:
	entries []PathEntry
}
pub fn (candidates &'a NucleoPathCandidates) path['a](index int) &'a string { return candidates.corpus.path(candidates.entries[index].index) }
pub fn (candidates &'a FuzzyPathCandidates) path['a](index int) &'a string { return candidates.corpus.path(candidates.entries[index].index) }
pub fn generate_nucleo_path_candidates(paths &PathCorpus) NucleoPathCandidates {
	mut entries := []PathEntry{cap: paths.len()}
	for index in 0 .. paths.len() {
		chars := paths.path(index).runes()
		entries << PathEntry{index: index, is_dir: false, char_bag: fuzzymatcher.char_bag(&chars)}
	}
	return NucleoPathCandidates{corpus: paths.clone(), entries: entries, prefix: none}
}
pub fn generate_fuzzy_path_candidates(paths &PathCorpus) FuzzyPathCandidates {
	mut entries := []PathEntry{cap: paths.len()}
	for index in 0 .. paths.len() {
		chars := paths.path(index).runes()
		entries << PathEntry{index: index, is_dir: false, char_bag: fuzzymatcher.char_bag(&chars)}
	}
	return FuzzyPathCandidates{corpus: paths.clone(), entries: entries}
}

fn whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, rune(0xb), rune(0xc), `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}
pub fn capitalize_each_word(query &string) string {
	characters := query.runes()
	mut words := []string{}
	mut start := 0
	for index := 0; index <= characters.len; index++ {
		if index == characters.len || whitespace(characters[index]) {
			if index > start {
				mut word := characters[start..index].clone()
				first := word[0]
				if first >= `a` && first <= `z` { word[0] = first - (`a` - `A`) }
				words << word.string()
			}
			start = index + 1
		}
	}
	return words.join(' ')
}

pub enum Engine { nucleo fuzzy }
pub enum Case { ignore smart }
pub enum PathStyle { unix }
pub enum BatchSize { small_input }
pub struct BenchmarkId { pub: engine string size int }
pub struct MatchRecord { pub: candidate_id int score f64 positions []int path string }
pub struct MatchOutput { pub: matches []MatchRecord }

pub struct NativeResource implements Drop { pub: id u64 release fn (u64) @[required] }
@[markused]
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct NativeHandle { owner arc.Arc[NativeResource] }
pub fn native_handle(id u64, release fn (u64)) NativeHandle { return NativeHandle{owner: arc.new(NativeResource{id: id, release: release})} }
pub fn (handle &NativeHandle) clone() NativeHandle { return NativeHandle{owner: handle.owner.clone()} }
pub fn (handle &NativeHandle) id() u64 { return handle.owner.get().id }
struct ExecutorPair { background NativeHandle foreground NativeHandle }
struct QueryList { values []string }
pub struct QueryInput { queries arc.Arc[QueryList] index int }
pub fn (input &'a QueryInput) text['a]() &'a string { return &input.queries.get().values[input.index] }
struct StringCandidates { nucleo []fuzzynucleostrings.StringMatchCandidate fuzzy []fuzzymatcher.StringCandidate }
pub struct StringBenchmark {
	queries arc.Arc[QueryList]
	candidates arc.Arc[StringCandidates]
	executors arc.Arc[ExecutorPair]
	cancel arc.Atomic[bool]
mut:
	query_index u64
pub:
	engine Engine
	size int
}
pub fn (mut benchmark StringBenchmark) setup() QueryInput {
	count := benchmark.queries.get().values.len
	assert count > 0
	index := int(benchmark.query_index % u64(count))
	benchmark.query_index++
	return QueryInput{queries: benchmark.queries.clone(), index: index}
}
pub struct NucleoStringOptions { pub: case_mode Case = .ignore max_results int length_penalty bool = true }
pub struct FuzzyStringOptions { pub: smart_case bool penalize_length bool = true max_results int }

pub fn (benchmark &StringBenchmark) run(input QueryInput, mut matcher MatcherHost) !MatchOutput {
	// The timed call consumes setup's retained query owner on both success and
	// error. Explicitly drop this local after its final borrowed matcher call.
	defer { drop_owned(input) }
	query := input.text()
	executors := benchmark.executors.get()
	return match benchmark.engine {
		.nucleo { matcher.nucleo_strings(&benchmark.candidates.get().nucleo, query, NucleoStringOptions{},
			&benchmark.cancel, &executors.foreground, executors.background.clone())! }
		.fuzzy { matcher.fuzzy_strings(&benchmark.candidates.get().fuzzy, query, FuzzyStringOptions{max_results: benchmark.size},
			&benchmark.cancel, &executors.foreground, executors.background.clone())! }
	}
}

pub struct NucleoPathInput { pub: candidates NucleoPathCandidates query QueryInput }
pub struct FuzzyPathInput { pub: candidates FuzzyPathCandidates query QueryInput }
pub type PathInput = FuzzyPathInput | NucleoPathInput
pub struct PathBenchmark {
	corpus PathCorpus
	queries arc.Arc[QueryList]
mut:
	query_index u64
pub:
	engine Engine
	size int
	case_mode Case
}
pub fn (mut benchmark PathBenchmark) setup() PathInput {
	count := benchmark.queries.get().values.len
	assert count > 0
	index := int(benchmark.query_index % u64(count))
	benchmark.query_index++
	query := QueryInput{queries: benchmark.queries.clone(), index: index}
	return match benchmark.engine {
		.nucleo { PathInput(NucleoPathInput{candidates: generate_nucleo_path_candidates(&benchmark.corpus), query: query}) }
		.fuzzy { PathInput(FuzzyPathInput{candidates: generate_fuzzy_path_candidates(&benchmark.corpus), query: query}) }
	}
}
pub struct NucleoPathOptions { pub: case_mode Case max_results int }
pub struct FuzzyPathOptions { pub: smart_case bool max_results int }
pub fn (benchmark &PathBenchmark) run(input PathInput, mut matcher MatcherHost) !MatchOutput {
	return match input {
		NucleoPathInput {
			assert benchmark.engine == .nucleo
			matcher.nucleo_paths(input, 0, none, NucleoPathOptions{case_mode: benchmark.case_mode}, .unix)!
		}
		FuzzyPathInput {
			assert benchmark.engine == .fuzzy
			matcher.fuzzy_paths(input, 0, none, FuzzyPathOptions{smart_case: false, max_results: benchmark.size}, .unix)!
		}
	}
}

// Criterion owns the measurement loop. It calls setup outside timing, run
// inside timing, and black-boxes/drops the owned output; it must never include
// candidate generation or query selection in the timed closure.
pub interface CriterionHost {
mut:
	begin_group(label &string) !
	bench_string(id &BenchmarkId, batch_size BatchSize, mut benchmark StringBenchmark, mut matcher MatcherHost) !
	bench_path(id &BenchmarkId, batch_size BatchSize, mut benchmark PathBenchmark, mut matcher MatcherHost) !
	finish_group() !
}
pub interface MatcherHost {
mut:
	new_dispatcher(seed u64) !NativeHandle
	new_background(dispatcher NativeHandle) !NativeHandle
	new_foreground(dispatcher NativeHandle) !NativeHandle
	nucleo_strings(candidates &[]fuzzynucleostrings.StringMatchCandidate, query &string, options NucleoStringOptions, cancel &arc.Atomic[bool], foreground &NativeHandle, background NativeHandle) !MatchOutput
	fuzzy_strings(candidates &[]fuzzymatcher.StringCandidate, query &string, options FuzzyStringOptions, cancel &arc.Atomic[bool], foreground &NativeHandle, background NativeHandle) !MatchOutput
	nucleo_paths(input NucleoPathInput, worktree_id u32, root_name ?string, options NucleoPathOptions, style PathStyle) !MatchOutput
	fuzzy_paths(input FuzzyPathInput, worktree_id u32, root_name ?string, options FuzzyPathOptions, style PathStyle) !MatchOutput
}

pub fn bench_string_matching(mut criterion CriterionHost, mut matcher MatcherHost) ! {
	cancel := arc.new_atomic(false)
	dispatcher := matcher.new_dispatcher(0)!
	background := matcher.new_background(dispatcher.clone())!
	foreground := matcher.new_foreground(dispatcher)!
	executors := arc.new(ExecutorPair{background: background, foreground: foreground})
	queries := generate_queries(200)
	lists := [arc.new(QueryList{values: queries.one.clone()}), arc.new(QueryList{values: queries.two.clone()}), arc.new(QueryList{values: queries.four.clone()})]
	labels := ['1-word', '2-word', '4-word']
	for index, label in labels {
		criterion.begin_group(&label)!
		for size in [100, 1000, 10000] {
			candidates := generate_candidates(size)
			fuzzy := to_fuzzy_candidates(&candidates)
			shared := arc.new(StringCandidates{nucleo: candidates, fuzzy: fuzzy})
			for engine in [Engine.nucleo, .fuzzy] {
				mut benchmark := StringBenchmark{queries: lists[index].clone(), candidates: shared.clone(),
					executors: executors.clone(), cancel: cancel.clone(), engine: engine, size: size}
				id := BenchmarkId{engine: engine.str(), size: size}
				criterion.bench_string(&id, .small_input, mut benchmark, mut matcher)!
			}
		}
		criterion.finish_group()!
	}
}

fn uppercase_queries(queries &[]string) []string {
	mut result := []string{cap: queries.len}
	for query in queries { result << capitalize_each_word(query) }
	return result
}
pub fn bench_path_matching(mut criterion CriterionHost, mut matcher MatcherHost) ! {
	sizes := [100, 1000, 10000]
	mut corpora := []PathCorpus{}
	for size in sizes { corpora << generate_path_strings(size) }
	queries := generate_queries(200)
	lists := [arc.new(QueryList{values: queries.one.clone()}), arc.new(QueryList{values: queries.two.clone()}),
		arc.new(QueryList{values: queries.four.clone()}), arc.new(QueryList{values: uppercase_queries(&queries.one)}),
		arc.new(QueryList{values: uppercase_queries(&queries.two)}), arc.new(QueryList{values: uppercase_queries(&queries.four)})]
	labels := ['path/1-word', 'path/2-word', 'path/4-word', 'path_smart/1-word', 'path_smart/2-word', 'path_smart/4-word']
	for index, label in labels {
		criterion.begin_group(&label)!
		for size_index, size in sizes {
			for engine in [Engine.nucleo, .fuzzy] {
				mut benchmark := PathBenchmark{corpus: corpora[size_index].clone(), queries: lists[index].clone(),
					engine: engine, size: size, case_mode: if index < 3 { Case.ignore } else { Case.smart }}
				id := BenchmarkId{engine: engine.str(), size: size}
				criterion.bench_path(&id, .small_input, mut benchmark, mut matcher)!
			}
		}
		criterion.finish_group()!
	}
}
pub fn run_benchmarks(mut criterion CriterionHost, mut matcher MatcherHost) ! {
	bench_string_matching(mut criterion, mut matcher)!
	bench_path_matching(mut criterion, mut matcher)!
}

pub struct MissingCriterionHost {}
pub fn (_ MissingCriterionHost) begin_group(_ &string) ! { return error('Criterion measurement host is not connected') }
pub fn (_ MissingCriterionHost) bench_string(_ &BenchmarkId, _ BatchSize, mut _ StringBenchmark, mut _ MatcherHost) ! { return error('Criterion measurement host is not connected') }
pub fn (_ MissingCriterionHost) bench_path(_ &BenchmarkId, _ BatchSize, mut _ PathBenchmark, mut _ MatcherHost) ! { return error('Criterion measurement host is not connected') }
pub fn (_ MissingCriterionHost) finish_group() ! { return error('Criterion measurement host is not connected') }
pub struct MissingMatcherHost {}
pub fn (_ MissingMatcherHost) new_dispatcher(_ u64) !NativeHandle { return error('GPUI TestDispatcher adapter is not connected') }
pub fn (_ MissingMatcherHost) new_background(_ NativeHandle) !NativeHandle { return error('GPUI BackgroundExecutor adapter is not connected') }
pub fn (_ MissingMatcherHost) new_foreground(_ NativeHandle) !NativeHandle { return error('GPUI ForegroundExecutor adapter is not connected') }
pub fn (_ MissingMatcherHost) nucleo_strings(_ &[]fuzzynucleostrings.StringMatchCandidate, _ &string, _ NucleoStringOptions, _ &arc.Atomic[bool], _ &NativeHandle, _ NativeHandle) !MatchOutput { return error('Nucleo async string matcher adapter is not connected') }
pub fn (_ MissingMatcherHost) fuzzy_strings(_ &[]fuzzymatcher.StringCandidate, _ &string, _ FuzzyStringOptions, _ &arc.Atomic[bool], _ &NativeHandle, _ NativeHandle) !MatchOutput { return error('fuzzy async string matcher adapter is not connected') }
pub fn (_ MissingMatcherHost) nucleo_paths(_ NucleoPathInput, _ u32, _ ?string, _ NucleoPathOptions, _ PathStyle) !MatchOutput { return error('Nucleo fixed-path matcher adapter is not connected') }
pub fn (_ MissingMatcherHost) fuzzy_paths(_ FuzzyPathInput, _ u32, _ ?string, _ FuzzyPathOptions, _ PathStyle) !MatchOutput { return error('fuzzy fixed-path matcher adapter is not connected') }
