// vtest vflags: -ownership
module fuzzypaths

import sync.arc

fn test_distance_preserves_source_iterator_behavior() {
	empty := ''
	a := 'a'
	ab := 'a/b'
	abc := 'a/b/c'
	ad := 'a/d'
	xyz := 'x/y/z'
	assert distance_between_paths(&empty, &empty) == 1
	assert distance_between_paths(&ab, &ab) == 1
	assert distance_between_paths(&abc, &ad) == 2
	assert distance_between_paths(&abc, &xyz) == 5
	assert distance_between_paths(&a, &abc) == 2
}

fn test_fixed_set_prefix_positions_sort_and_limit() {
	paths := [candidate('src/main.rs'.to_owned(), false), candidate('src/lib.rs'.to_owned(), false), candidate('docs'.to_owned(), true)]
	query := 'main'.to_owned()
	matches := match_fixed_path_set(paths, 3, arc.new('project'.to_owned()), &query, false, 1, .unix)
	assert matches.len == 1
	assert *matches[0].path.get() == 'src/main.rs'
	assert *matches[0].path_prefix.get() == 'project'
	assert matches[0].positions == [12, 13, 14, 15]
	assert matches[0].distance_to_relative_ancestor == unknown_distance
	assert query == 'main'
}

fn test_segmented_sets_windows_normalization_and_cancellation() {
	sets := [CandidateSet{worktree_id: 1, root: arc.new('one'.to_owned()), style: .windows,
		entries: [candidate('src/main.rs'.to_owned(), false), candidate('src/lib.rs'.to_owned(), false)]},
		CandidateSet{worktree_id: 2, root: arc.new('two'.to_owned()), style: .windows,
		entries: [candidate('src/main.rs'.to_owned(), false)]}]
	query := 'src\\main'.to_owned()
	relative := arc.new('src/lib.rs'.to_owned())
	cancel := arc.new_atomic(false)
	result := match_path_sets[CandidateSet](&sets, &query, &relative, false, 10, &cancel, Ui2BackgroundExecutor{num_cpus: 3})
	assert result.len == 2
	assert result[0].worktree_id == 2
	assert result[0].distance_to_relative_ancestor == 1
	assert sets[0].len() == 2 && !sets[0].is_empty()
	cancel.store(true)
	cancelled := match_path_sets[CandidateSet](&sets, &query, &relative, false, 10, &cancel, Ui2BackgroundExecutor{})
	assert cancelled.len == 0
}

fn test_match_order_uses_distance_then_reverse_lexical_tie() {
	a := PathMatch{score: 2, positions: [], worktree_id: 1, path: arc.new('a'.to_owned()), path_prefix: arc.new(''.to_owned()), distance_to_relative_ancestor: 1}
	b := PathMatch{score: 2, positions: [], worktree_id: 1, path: arc.new('z'.to_owned()), path_prefix: arc.new(''.to_owned()), distance_to_relative_ancestor: 2}
	assert a.cmp(&b) == 1 && !a.eq(&b)
	assert a.partial_cmp(&b)? == 1
}

fn test_path_component_order_ranks_separator_before_punctuation() {
	a := PathMatch{score: 2, worktree_id: 1, path: arc.new('a/b'.to_owned()), path_prefix: arc.new(''.to_owned()), distance_to_relative_ancestor: 1}
	b := PathMatch{score: 2, worktree_id: 1, path: arc.new('a-b'.to_owned()), path_prefix: arc.new(''.to_owned()), distance_to_relative_ancestor: 1}
	assert a.cmp(&b) == -1 && b.cmp(&a) == 1
	unicode_path := 'é/a'
	unicode_name := 'é-a'
	assert relative_path_cmp(&unicode_path, &unicode_name) == -1
	short := 'a'
	long := 'a/b'
	assert relative_path_cmp(&short, &long) == -1
}
