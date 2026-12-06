// vtest vflags: -ownership
module excerptranges

fn test_line_offsets_and_utf8_are_byte_based() {
	text := 'α\nβγ\n'.to_owned()
	starts := compute_line_starts(&text)
	assert starts == [0, 3, 8]
	assert offset_to_row(&starts, 0) == 0
	assert offset_to_row(&starts, 2) == 0
	assert offset_to_row(&starts, 3) == 1
	assert offset_to_row(&starts, 99) == 2
	assert row_end_offset(&text, &starts, 0) == 2
	assert row_end_offset(&text, &starts, 1) == 7
	assert row_end_offset(&text, &starts, 2) == 8
	assert row_start_offset(&starts, 99) == 0
}

fn test_zero_budget_keeps_cursor_line_and_borrows_inputs() {
	text := 'aaa\nbbb\nccc'.to_owned()
	syntax := []ByteRange{}
	editable, context := compute_editable_and_context_ranges(&text, 5, &syntax, 0, 0)
	assert editable == ByteRange{4, 7}
	assert context == editable
	assert text == 'aaa\nbbb\nccc'
	assert syntax.len == 0
}

fn test_symmetric_expansion_spends_downward_first() {
	text := 'aaa\nbbb\nccc\nddd\neee'.to_owned()
	starts := compute_line_starts(&text)
	start, end, remaining := expand_symmetric(&text, &starts, 2, 4, 2)
	assert start == 2 && end == 3 && remaining == 0
	start2, end2, remaining2 := expand_symmetric(&text, &starts, 2, 4, 3)
	assert start2 == 1 && end2 == 3 && remaining2 == 0
}

fn test_symmetric_stops_at_unaffordable_first_direction() {
	text := 'a\nb\nxxxxxxxxxxxxxxxxxxxxxxxx'.to_owned()
	starts := compute_line_starts(&text)
	start, end, remaining := expand_symmetric(&text, &starts, 1, 2, 3)
	assert start == 1 && end == 1 && remaining == 2
	up, down, left := expand_linewise(&text, &starts, 1, 1, 2, 2, false)
	assert up == 0 && down == 1 && left == 1
}

fn test_syntax_boundaries_preserve_order_and_remove_adjacent_duplicates() {
	text := 'a\nb\nc\nd\ne'.to_owned()
	starts := compute_line_starts(&text)
	syntax := [ByteRange{4, 4}, ByteRange{2, 6}, ByteRange{3, 7}, ByteRange{0, 8}]
	boundaries := containing_syntax_boundaries_from_ranges(&starts, &syntax, 2, 2)
	assert boundaries == [RowRange{1, 3}, RowRange{0, 4}]
}

fn test_context_stops_linewise_after_successful_syntax_expansion() {
	text := 'aaa\nbbb\nccc\nddd\neee'.to_owned()
	starts := compute_line_starts(&text)
	syntax := [ByteRange{4, 15}]
	range := expand_context_from_text(&text, &starts, 4, &ByteRange{8, 11}, &syntax, 100)
	assert range == ByteRange{4, 15}
	without_syntax := []ByteRange{}
	fallback := expand_context_from_text(&text, &starts, 4, &ByteRange{8, 11}, &without_syntax, 100)
	assert fallback == ByteRange{0, text.len}
}

fn test_unaffordable_boundary_breaks_before_later_smaller_boundary() {
	text := 'aaa\nbbb\nccc\nddd\neee'.to_owned()
	starts := compute_line_starts(&text)
	syntax := [ByteRange{0, 19}, ByteRange{4, 15}]
	range := expand_context_from_text(&text, &starts, 4, &ByteRange{8, 11}, &syntax, 2)
	assert range == ByteRange{4, 15}
}

fn test_legacy_all_budgets_and_empty_trailing_lines() {
	text := 'tiny\n'.to_owned()
	syntax := []ByteRange{}
	ranges := compute_legacy_excerpt_ranges(&text, 0, &syntax)
	assert ranges.editable_150 == ByteRange{0, 5}
	assert ranges.editable_180 == ranges.editable_350
	assert ranges.editable_512? == ByteRange{0, 5}
	assert ranges.editable_350_context_512? == ByteRange{0, 5}
	assert ranges.editable_350_context_1024? == ByteRange{0, 5}
	assert ranges.context_4096? == ranges.context_8192?
	empty := ''.to_owned()
	e, c := compute_editable_and_context_ranges(&empty, 0, &syntax, 0, 0)
	assert e == ByteRange{} && c == ByteRange{}
}
