module remoteserverfilter

import math
import sync.arc

struct TestExecutor implements Drop {
	releases arc.Atomic[int] @[required]
}
fn (_ &TestExecutor) identity() u64 { return 7 }
fn (mut executor TestExecutor) drop() { executor.releases.add(1) }

struct TestMatcher {
	matches []StringMatch
	cancel_after_await bool
}
fn (matcher &TestMatcher) match_strings(candidates &[]StringMatchCandidate, query &string, options &MatchOptions) []StringMatch {
	assert candidates.len > 0
	assert query.len >= 0
	assert options.max_results_all && options.case_mode == .smart && options.length_penalty == .off
	return matcher.matches.clone()
}
fn (matcher &TestMatcher) match_strings_async(request MatchRequest) MatchTask {
	return match_task(TestOperation{request: request, matches: matcher.matches.clone(), cancel_after: matcher.cancel_after_await})
}
struct TestOperation {
	request MatchRequest
	matches []StringMatch
	cancel_after bool
}
fn (mut operation TestOperation) await_matches() []StringMatch {
	assert operation.request.executor.identity() == 7
	assert operation.request.options.length_penalty == .off
	assert operation.request.candidates.len > 0
	if operation.cancel_after { operation.request.cancel.store(true) }
	return operation.matches.clone()
}

fn example_servers() []RemoteEntry {
	return [RemoteEntry{kind: .project, display_host: 'dev', host_alias: 'real', projects: [
		ProjectEntry{paths: ['/one', '/two']}, ProjectEntry{paths: ['/three']}
	]}, RemoteEntry{kind: .project, display_host: 'empty'}, RemoteEntry{kind: .ssh_config, display_host: 'ssh', host_alias: 'alias'}]
}

fn test_build_aliases_paths_empty_servers_and_candidate_ids() {
	servers := example_servers()
	data := build(&servers)
	assert data.server_count == 3 && data.candidates.len == 4
	assert data.candidates.map(it.id) == [0, 1, 2, 3]
	assert data.candidates.map(it.text) == ['dev real /one, /two', 'dev real /three', 'empty', 'ssh alias']
	assert data.meta[0].project_index or { -1 } == 0
	assert data.meta[1].project_index or { -1 } == 1
	assert data.meta[2].project_index == none
	assert data.meta[3].project_index == none
	assert data.meta[0].display_host_byte_len == 3 && data.meta[0].match_host_byte_len == 8
}

fn test_grouping_preserves_fuzzy_project_order_filters_alias_and_unions_host() {
	servers := example_servers()
	data := build(&servers)
	matches := [StringMatch{candidate_id: 1, score: 25, positions: [2, 0, 5, 9, 12]},
		StringMatch{candidate_id: 0, score: 10, positions: [2, 1, 7, 10]},
		StringMatch{candidate_id: 3, score: 20, positions: [0, 2, 4, 7]}]
	results := build_filter_results(matches, &data)
	assert results.len == 2
	assert results[0].server_index == 0 && results[0].score == 25
	assert results[0].host_positions == [0, 1, 2]
	assert results[0].project_matches.map(it.project_index) == [1, 0]
	assert results[0].project_matches[0].path_positions == [0, 3]
	assert results[0].project_matches[1].path_positions == [1]
	assert results[1].server_index == 2 && results[1].host_positions == [0, 2]
}

fn test_invalid_match_indices_are_ignored_and_no_matches_yields_empty() {
	data := FilterData{server_count: 1, meta: [CandidateMeta{server_index: 10}]}
	assert build_filter_results([StringMatch{candidate_id: -1}, StringMatch{candidate_id: 0}, StringMatch{candidate_id: 8}], &data).len == 0
	assert build_filter_results([]StringMatch{}, &data).len == 0
	servers := []RemoteEntry{}
	assert build(&servers).server_count == 0
}

fn test_sync_descending_scores_and_stable_ties() {
	servers := example_servers()
	data := build(&servers)
	query := 'dev'.to_owned()
	matcher := Matcher(TestMatcher{matches: [StringMatch{candidate_id: 3, score: 9}, StringMatch{candidate_id: 2, score: 9}, StringMatch{candidate_id: 0, score: 1}]})
	results := run_sync(&data, &query, &matcher)
	assert results.map(it.server_index) == [1, 2, 0]
	mut specials := [FilteredServer{server_index: 1, score: -0.0}, FilteredServer{server_index: 0, score: 0.0}, FilteredServer{server_index: 3, score: math.inf(-1)}, FilteredServer{server_index: 2, score: math.inf(1)}]
	specials.sort_with_compare(compare_servers)
	assert specials.map(it.server_index) == [2, 0, 1, 3]
	assert source_max(math.inf(-1), math.nan()) == math.inf(-1)
}

fn async_scope(cancel_after bool, initially_cancelled bool, releases &arc.Atomic[int]) bool {
	servers := example_servers()
	data := build(&servers)
	query := ''.to_owned()
	cancel := arc.new_atomic(initially_cancelled)
	matcher := arc.new(Matcher(TestMatcher{matches: [StringMatch{candidate_id: 2, score: 4}], cancel_after_await: cancel_after}))
	task := run_async(&data, &query, &cancel, TestExecutor{releases: releases.clone()}, &matcher)
	assert task.candidate_count() == 4
	if results := run(task) {
		assert results.len == 1 && results[0].server_index == 1
		assert !cancel.load()
		return true
	}
	assert cancel.load()
	return false
}

fn test_async_rechecks_cancellation_after_await_and_releases_executor_once() {
	releases := arc.new_atomic(0)
	assert async_scope(false, false, &releases)
	assert releases.load() == 1
	assert !async_scope(true, false, &releases)
	assert releases.load() == 2
	assert !async_scope(false, true, &releases)
	assert releases.load() == 3
}

fn unstarted_scope(releases &arc.Atomic[int]) {
	servers := example_servers()
	data := build(&servers)
	query := 'pending'.to_owned()
	cancel := arc.new_atomic(false)
	matcher := arc.new(Matcher(TestMatcher{}))
	task := run_async(&data, &query, &cancel, TestExecutor{releases: releases.clone()}, &matcher)
	assert task.candidate_count() == 4
	assert releases.load() == 0
}

fn test_unstarted_future_is_lazy_and_drops_owned_executor() {
	releases := arc.new_atomic(0)
	unstarted_scope(&releases)
	assert releases.load() == 1
}
