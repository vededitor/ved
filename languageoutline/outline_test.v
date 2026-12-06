module languageoutline

import sync.arc

fn fixture_outline() Outline[int] {
	return new_outline([new_item[int](0, 'Module'), new_item[int](1, 'Container'), new_item[int](2, 'drop'), new_item[int](2, 'keep'), new_item[int](0, 'other')])
}

fn matcher_single(candidates &[]StringMatchCandidate, query &string, limit int) ![]StringMatch {
	assert candidates.len == 5
	assert *query == 'drop'
	assert limit == 100
	return [StringMatch{candidate_id: 3, score: 3, positions: [0], text: arc.new('context')}, StringMatch{candidate_id: 2, score: 7, positions: [17, 18, 19, 20], text: arc.new('matched')}]
}

fn matcher_multi(_ &[]StringMatchCandidate, query &string, _ int) ![]StringMatch {
	assert *query == 'Module drop'
	return [StringMatch{candidate_id: 3, score: 2, positions: [0], text: arc.new('context')}, StringMatch{candidate_id: 2, score: 7, positions: [0, 17], text: arc.new('matched')}]
}

fn test_paths_leaf_offsets_and_similarity() {
	outline := fixture_outline()
	assert outline.candidates[2].text == 'Module Container drop'
	assert outline.leaf_offsets[2] == 17
	query := 'Module Container drop'
	found := outline.find_most_similar(&query) or { panic('similar symbol') }
	assert *found.item.get().text.get() == 'drop'
	assert *found.path.get() == query
	unrelated := 'zzzzzzzzzzzzzzzzzzzzzzzzzz'
	assert outline.find_most_similar(&unrelated) == none
	accented := 'é'
	ascii := 'e'
	assert normalized_levenshtein(&accented, &ascii) == 0.0
}

fn test_single_atom_excludes_ancestor_only_matches() {
	outline := fixture_outline()
	query := '  drop'
	matcher := FuzzyMatcher{match_strings: matcher_single}
	entries := outline.search(&query, &matcher) or { panic(err) }
	assert entries.len == 3
	assert entries[0].candidate_id() == 0
	assert entries[0].as_match() == none
	assert entries[1].candidate_id() == 1
	matched := entries[2].as_match() or { panic('match') }
	assert matched.get().positions == [0, 1, 2, 3]
	assert *matched.get().text.get() == 'drop'
	assert matched.get().score == 7
}

fn test_multi_atom_retains_zero_score_context_and_owned_task() {
	outline := fixture_outline()
	matcher := FuzzyMatcher{match_strings: matcher_multi}
	task := outline.search_task('Module drop'.to_owned(), matcher)
	entries := run_search_task(task) or { panic(err) }
	assert entries.len == 4
	assert entries[3].candidate_id() == 3
	context := entries[3].as_match() or { panic('context') }
	assert context.get().positions.len == 0
	assert context.get().score == 0
}

fn test_empty_queries_and_missing_matcher() {
	outline := fixture_outline()
	matcher := FuzzyMatcher{}
	empty := '\u2002\t '
	assert (outline.search(&empty, &matcher) or { panic(err) }).len == 0
	query := 'item'
	if _ := outline.search(&query, &matcher) { assert false } else { assert err.msg().contains('not connected') }
	entry := OutlineSearchEntry(Ancestor{candidate_id: 4})
	assert into_match(entry) == none
}

fn identity_point(point &Point, _ &BufferSnapshot) Point { return *point }

fn test_explicit_body_and_leaf_node_stop() {
	item := OutlineItem[Point]{range: Range[Point]{Point{0, 1}, Point{0, 2}}, text: arc.new('inside leaf')}
	snapshot := BufferSnapshot{ancestors: [SyntaxNode{range: Range[Point]{Point{0, 0}, Point{0, 4}}}]}
	assert item.body_range(&snapshot, identity_point) == none
	explicit := OutlineItem[Point]{range: Range[Point]{Point{0, 0}, Point{4, 0}}, body: Range[Point]{Point{1, 0}, Point{3, 0}}, text: arc.new('explicit')}
	assert (explicit.body_range(&snapshot, identity_point) or { panic('body') }).end.row == 3
	converted := explicit.to_point(&snapshot, identity_point)
	assert arc.ptr_eq(&explicit.text, &converted.text)
}

fn test_body_uses_last_nonleaf_child_and_indent_trimming() {
	full := Range[Point]{Point{0, 0}, Point{5, 1}}
	item := OutlineItem[Point]{range: full.clone(), text: arc.new('function')}
	snapshot := BufferSnapshot{indents: {0: 0, 1: 0, 2: 4, 3: 4, 4: 0}, ancestors: [SyntaxNode{range: full.clone(), children: [SyntaxNode{range: Range[Point]{Point{1, 0}, Point{5, 0}}, children: [SyntaxNode{range: Range[Point]{Point{2, 0}, Point{4, 0}}}]}, SyntaxNode{range: Range[Point]{Point{5, 0}, Point{5, 1}}}]}]}
	body := item.body_range(&snapshot, identity_point) or { panic('body') }
	assert body.start.row == 2
	assert body.end.row == 4
}

fn highlight_fixture(_ &string, range Range[int]) ![]HighlightToken {
	assert range.end == 3
	return [HighlightToken{range: Range[int]{0, 1}, id: 1}, HighlightToken{range: Range[int]{1, 3}, id: 2}]
}

fn test_highlights_filter_missing_theme_ids() {
	text := 'let'
	language := arc.new(Language{highlight: highlight_fixture})
	theme := SyntaxTheme{styles: {1: HighlightStyle{color: 42}}}
	ranges := highlight_ranges_from_text(&text, &language, &theme) or { panic(err) }
	assert ranges.len == 1
	assert ranges[0].style.color == 42
}

fn retained_similarity() SimilarityMatch[int] {
	outline := fixture_outline()
	query := 'Module Container drop'
	return outline.find_most_similar(&query) or { panic('missing') }
}
fn retained_task() SearchTask {
	outline := fixture_outline()
	return outline.search_task('drop'.to_owned(), FuzzyMatcher{match_strings: matcher_single})
}
fn test_similarity_and_task_retain_items_after_outline_drop() {
	matched := retained_similarity()
	assert *matched.item.get().text.get() == 'drop'
	task := retained_task()
	assert (run_search_task(task) or { panic(err) }).len == 3
}

fn match_view_after_entry_drop() MatchView {
	entry := OutlineSearchEntry(StringMatch{candidate_id: 3, score: 7, positions: [1, 4], text: arc.new('retained match'.to_owned())})
	return entry.as_match() or { panic('missing match') }
}
fn match_view_text_after_scope() arc.Weak[string] {
	view := match_view_after_entry_drop()
	return view.get().text.downgrade()
}
fn test_match_view_retains_data_and_releases_last_owner() {
	view := match_view_after_entry_drop()
	assert view.get().candidate_id == 3
	assert view.get().score == 7
	assert view.get().positions == [1, 4]
	assert *view.get().text.get() == 'retained match'
	copy := view.clone()
	assert arc.ptr_eq(&view.inner, &copy.inner)
	weak := match_view_text_after_scope()
	assert weak.upgrade() == none
}

fn outline_text_after_scope() arc.Weak[string] {
	outline := new_outline([new_item[int](0, 'item'.to_owned())])
	return outline.items[0].get().text.downgrade()
}
fn similarity_text_after_scope() arc.Weak[string] {
	outline := new_outline([new_item[int](0, 'item'.to_owned())])
	query := 'item'
	matched := outline.find_most_similar(&query) or { panic('missing') }
	return matched.item.get().text.downgrade()
}
fn test_outline_and_similarity_release_last_shared_owner() {
	outline_weak := outline_text_after_scope()
	assert outline_weak.upgrade() == none
	similarity_weak := similarity_text_after_scope()
	assert similarity_weak.upgrade() == none
}
