module fuzzynucleopaths

import sync.arc
import math

fn fixture_prepare(text &string, case_mode Case) !PreparedQuery {
	if text.len == 0 { return PreparedQuery{} }
	return PreparedQuery{value: Query{pattern: text.clone(), char_bag: char_bag(text), query_chars: text.runes(), charge_case_penalty: case_mode == .smart}}
}
fn fixture_acquire() !u64 { return 7 }
fn fixture_release(id u64) { assert id == 7 }
fn fixture_indices(id u64, query &Query, text &string) !MatchIndices {
	assert id == 7
	mut indices := []u32{}
	chars := text.runes()
	mut next := 0
	for c in query.pattern.runes() {
		mut found := false
		for i in next .. chars.len {
			if ascii_lower(c) == ascii_lower(chars[i]) { indices << u32(i); next = i + 1; found = true; break }
		}
		if !found { return MatchIndices{} }
	}
	return MatchIndices{matched: true, score: 100, indices: indices}
}
fn fixture_scores(id u64, _ &Query, filename &string) ![]u16 { assert id == 7; assert filename.len > 0; return [u16(20), 30] }
fn factory() MatcherFactory { return MatcherFactory{prepare: fixture_prepare, acquire: fixture_acquire, release: fixture_release, indices: fixture_indices, filename_scores: fixture_scores} }
fn candidates(paths []string) []PathMatchCandidate {
	mut out := []PathMatchCandidate{}
	for path in paths { out << new_candidate(arc.new(path.clone()), false, none) }
	return out
}
fn test_prefix_bag_and_path_distance() {
	prefix := arc.new('Tree'.to_owned())
	candidate := new_candidate(arc.new('src/main.rs'.to_owned()), false, prefix.clone())
	query := 'tree main'
	assert candidate.char_bag.is_superset(char_bag(&query))
	a := 'a/b'; b := 'a/c'; c := 'x/y'; empty := ''
	assert distance_between_paths(&a, &b) == 1
	assert distance_between_paths(&a, &c) == 3
	assert distance_between_paths(&a, &a) == 1
	assert distance_between_paths(&empty, &empty) == 1
}
fn test_fixed_set_scores_positions_limit_and_cancellation() {
	query := 'main'
	engine := factory()
	results := match_fixed_path_set(candidates(['src/main.rs', 'src/lib.rs']), 4, none, &query, default_options(), .unix, &engine) or { panic(err) }
	assert results.len == 1
	assert *results[0].path.get() == 'src/main.rs'
	assert results[0].positions == [4, 5, 6, 7]
	assert results[0].score > 100
	flag := new_cancellation(true)
	cancelled := match_fixed_path_set(candidates(['src/main.rs']), 0, none, &query, PathMatchOptions{cancel_flag: flag.clone()}, .unix, &engine) or { panic(err) }
	assert cancelled.len == 0
	limited := match_fixed_path_set(candidates(['main-long.rs', 'main.rs']), 0, none, &query, PathMatchOptions{max_results: 1}, .unix, &engine) or { panic(err) }
	assert limited.len == 1
	assert *limited[0].path.get() == 'main.rs'
}
fn test_root_file_and_unicode_byte_offsets() {
	engine := factory()
	query := 'main'
	root := arc.new('main.rs'.to_owned())
	results := match_fixed_path_set(candidates(['']), 0, root.clone(), &query, default_options(), .unix, &engine) or { panic(err) }
	assert results.len == 0 // The empty candidate omitted the required prefix bag.
	proper := [new_candidate(arc.new(''), false, root.clone())]
	matched := match_fixed_path_set(proper, 0, root.clone(), &query, default_options(), .unix, &engine) or { panic(err) }
	assert matched.len == 1
	assert arc.ptr_eq(&root, &matched[0].path)
	assert matched[0].path_prefix.get().len == 0
	unicode_query := 'éx'
	unicode := match_fixed_path_set(candidates(['préx.rs']), 0, none, &unicode_query, default_options(), .unix, &engine) or { panic(err) }
	assert unicode[0].positions == [2, 4]
}
fn test_segmented_sets_windows_queries_and_relative_distance() {
	engine := factory()
	sets := [new_candidate_set(3, arc.new('Tree'), candidates(['src/main.rs', 'lib.rs']), false, .windows), new_candidate_set(5, arc.new(''), candidates(['src/main.rs']), false, .windows)]
	query := 'src\\main'
	results := match_path_sets(&sets, &query, arc.new('src/other.rs'), default_options(), BackgroundExecutor{num_cpus: 2}, &engine) or { panic(err) }
	assert results.len == 2
	assert results[0].distance_to_relative_ancestor == 1
	assert results[1].distance_to_relative_ancestor == 1
	assert sets[0].id() == 3
	assert sets[0].candidates(1).len == 1
	assert !sets[0].is_empty()
	flag := new_cancellation(true)
	assert (match_path_sets(&sets, &query, none, PathMatchOptions{cancel_flag: flag}, BackgroundExecutor{}, &engine) or { panic(err) }).len == 0
}
fn test_ordering_tail_bonus_and_case_penalty() {
	assert total_cmp(-0.0, 0.0) < 0
	assert total_cmp(math.nan(), 1.0) > 0
	indices := [u32(9)]
	assert get_tail_proximity_bonus(&indices, 10) == 1.5
	engine := factory()
	query := 'Main'
	ignore := match_fixed_path_set(candidates(['main.rs']), 0, none, &query, default_options(), .unix, &engine) or { panic(err) }
	smart := match_fixed_path_set(candidates(['main.rs']), 0, none, &query, PathMatchOptions{case_mode: .smart}, .unix, &engine) or { panic(err) }
	assert smart[0].score < ignore[0].score
	assert ignore[0].eq(&ignore[0])
	assert (ignore[0].partial_cmp(&smart[0]) or { panic('ordering') }) > 0
}
fn path_after_results_drop() arc.Weak[string] {
	path := arc.new('main.rs'.to_owned())
	weak := path.downgrade()
	query := 'main'
	engine := factory()
	results := match_fixed_path_set([new_candidate(path, false, none)], 0, none, &query, default_options(), .unix, &engine) or { panic(err) }
	assert results.len == 1
	return weak
}
fn test_result_and_candidate_final_owner_cleanup_and_missing_engine() {
	weak := path_after_results_drop()
	assert weak.upgrade() == none
	text := 'x'
	engine := MatcherFactory{}
	if _ := match_fixed_path_set(candidates(['x']), 0, none, &text, default_options(), .unix, &engine) { assert false } else { assert err.msg().contains('not connected') }
}
