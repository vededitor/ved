// vtest vflags: -ownership
module cursorexcerpt

fn test_excerpt_byte_offsets_and_empty_last_line() {
	snapshot := new_snapshot('αβ\nx\n'.to_owned(), []SyntaxNode{})
	assert snapshot.line_len(0) == 4
	assert snapshot.point(5) == Point{1, 0}
	excerpt := compute_cursor_excerpt(&snapshot, 6)
	assert excerpt.points == PointRange{Point{0, 0}, Point{2, 0}}
	assert excerpt.offsets == OffsetRange{0, 7}
	assert excerpt.cursor_offset == 6
	assert guess_token_count(8) == 2
	assert line_token_count(&snapshot, 2) == 1
}

fn test_fixed_window_clamps_to_available_rows() {
	snapshot := new_snapshot('one\ntwo\nthree'.to_owned(), []SyntaxNode{})
	assert fixed_line_window_around_cursor(&snapshot, Point{1, 1}, 4, 8) == PointRange{Point{0, 0}, Point{2, 5}}
	assert fixed_line_window_around_cursor(&snapshot, Point{1, 1}, 0, 0) == PointRange{Point{1, 0}, Point{1, 3}}
}

fn test_symmetric_budget_prefers_down_and_stops_on_unaffordable_row() {
	snapshot := new_snapshot('a\nb\nc\nd'.to_owned(), []SyntaxNode{})
	start, end, remaining := expand_symmetric_from_cursor(&snapshot, 1, 2)
	assert start == 1 && end == 2 && remaining == 0
	blocked := new_snapshot('a\nb\n123456789\nd'.to_owned(), []SyntaxNode{})
	s, e, r := expand_symmetric_from_cursor(&blocked, 1, 3)
	assert s == 1 && e == 1 && r == 2
	_, _, exhausted := expand_symmetric_from_cursor(&blocked, 2, 1)
	assert exhausted == 0
}

fn test_syntax_ranges_deduplicate_and_clip_to_excerpt() {
	snapshot := new_snapshot('one\ntwo\nthree'.to_owned(), [SyntaxNode{4, 7, 1}, SyntaxNode{4, 7, 2},
		SyntaxNode{0, 13, -1}])
	ranges := compute_syntax_ranges(&snapshot, 5, &OffsetRange{3, 10})
	assert ranges == [OffsetRange{1, 4}, OffsetRange{0, 7}]
}

fn test_syntax_expansion_uses_largest_affordable_ancestor_only() {
	snapshot := new_snapshot('a\nb\nc\nd\ne'.to_owned(), [SyntaxNode{2, 5, 1}, SyntaxNode{0, 9, -1}])
	result := expand_context_syntactically_then_linewise(&snapshot, PointRange{Point{1, 0}, Point{1, 1}}, 2)
	assert result == PointRange{Point{1, 0}, Point{2, 1}}
	all := expand_context_syntactically_then_linewise(&snapshot, PointRange{Point{1, 0}, Point{1, 1}}, 4)
	assert all == PointRange{Point{0, 0}, Point{4, 1}}
}

fn test_linewise_fallback_tries_other_direction_when_preferred_does_not_fit() {
	snapshot := new_snapshot('123456789\nb\nc\nd'.to_owned(), []SyntaxNode{})
	start, end, remaining := expand_linewise_biased(&snapshot, 1, 1, 2, true)
	assert start == 1 && end == 3 && remaining == 0
	result := expand_context_syntactically_then_linewise(&snapshot, PointRange{Point{1, 0}, Point{1, 1}}, 2)
	assert result == PointRange{Point{1, 0}, Point{3, 1}}
}

fn test_syntax_boundary_rows_skip_equal_and_duplicate_nodes() {
	snapshot := new_snapshot('a\nb\nc'.to_owned(), [SyntaxNode{2, 3, 1}, SyntaxNode{0, 5, 2},
		SyntaxNode{0, 5, -1}])
	assert containing_syntax_boundaries(&snapshot, 1, 1) == [OffsetRange{0, 2}]
	assert estimate_tokens_for_rows(&snapshot, 0, 3) == 3
}
