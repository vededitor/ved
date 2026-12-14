// SPDX-License-Identifier: GPL-3.0-or-later
module editormovement

import modules.vim.vimmotion as unicode

struct TestRow implements Copy {
	buffer_row u32
	start      u32
	end        u32
}

struct TestClip implements Copy {
	from DisplayPoint
	bias Bias
	to   DisplayPoint
}

struct MovementFixture {
mut:
	text          string
	lines         []string
	starts        []u64
	rows          []TestRow
	clips         []TestClip
	hyphen_word   bool
	brackets      []BracketPair
	scopes        map[u32]string
	excerpts      []ExcerptRange
	hidden_anchor ?u64
	column_for_x  ?u32
}

struct MovementCounters {
mut:
	buffers     int
	displays    int
	classifiers int
	natives     int
	x_requests  int
	last_x      f32
}

__global (
	movement_fixture MovementFixture
	movement_counts  MovementCounters
)

fn fixture(text string) MovementFixture {
	lines := text.split('\n')
	mut rows := []TestRow{}
	mut starts := []u64{}
	mut offset := u64(0)
	for i, line in &lines {
		starts << offset
		offset += u64(line.len + 1)
		rows << TestRow{u32(i), 0, u32(line.len)}
	}
	return MovementFixture{ text: text, lines: lines, starts: starts, rows: rows }
}

fn make_display(config MovementFixture) DisplaySnapshot {
	text := config.text.clone()
	movement_fixture = config
	buffer := buffer_snapshot(text, TestBuffer{}) or { panic(err) }
	return display_snapshot(buffer, TestDisplay{})
}

fn dp(row u32, column u32) DisplayPoint { return DisplayPoint{ row: row, column: column } }

struct TestBuffer implements Owned, Drop {}

fn (_ &TestBuffer) point_to_offset(point Point) u64 {
	row := int(u32_min(point.row, u32(movement_fixture.lines.len - 1)))
	return movement_fixture.starts[row] + u64(u32_min(point.column, u32(movement_fixture.lines[row].len)))
}

fn (_ &TestBuffer) offset_to_point(offset u64) Point {
	end := u64_min(offset, u64(movement_fixture.text.len))
	mut row := 0
	for i, start in movement_fixture.starts { if start <= end { row = i } }
	return Point{ row: u32(row), column: u32(end - movement_fixture.starts[row]) }
}

fn (_ &TestBuffer) max_row() u32 { return u32(movement_fixture.lines.len - 1) }

fn (_ &TestBuffer) line_len(row u32) u32 { return u32(movement_fixture.lines[int(row)].len) }

fn (_ &TestBuffer) indent_size(row u32) u32 {
	mut count := u32(0)
	for ch in movement_fixture.lines[int(row)].runes() {
		if !unicode.unicode_whitespace(ch) { break }
		count += u32(ch.str().len)
	}
	return count
}

fn (_ &TestBuffer) is_line_blank(row u32) bool {
	for ch in movement_fixture.lines[int(row)].runes() {
		if !unicode.unicode_whitespace(ch) { return false }
	}
	return true
}

fn (_ &TestBuffer) char_classifier_at(_ Point) CharClassifier {
	return char_classifier(TestClassifier{ hyphen_word: movement_fixture.hyphen_word })
}

fn (_ &TestBuffer) scope_override(point Point) ?string {
	if point.row in movement_fixture.scopes { return movement_fixture.scopes[point.row].clone() }
	return none
}

fn (_ &TestBuffer) bracket_ranges(_ ByteRange) []BracketPair {
	return movement_fixture.brackets.clone()
}

fn (value &TestBuffer) excerpt_containing(range PointRange) ?ExcerptRange {
	offset := value.point_to_offset(range.start)
	for excerpt in movement_fixture.excerpts {
		if excerpt.start.offset <= offset && offset <= excerpt.end.offset { return excerpt }
	}
	return none
}

fn (_ &TestBuffer) excerpt_before(anchor Anchor) ?ExcerptRange {
	for i, excerpt in movement_fixture.excerpts {
		if excerpt.start.excerpt_id == anchor.excerpt_id && i > 0 {
			return movement_fixture.excerpts[i - 1]
		}
	}
	return none
}

fn (mut _ TestBuffer) drop() { movement_counts.buffers++ }

struct TestClassifier implements Owned, Drop {
	hyphen_word bool
}

fn (value &TestClassifier) kind(ch rune) CharKind {
	if value.is_whitespace(ch) { return .whitespace }
	if value.is_word(ch) { return .word }
	return .punctuation
}

fn (_ &TestClassifier) is_whitespace(ch rune) bool { return unicode.unicode_whitespace(ch) }

fn (value &TestClassifier) is_punctuation(ch rune) bool { return value.kind(ch) == .punctuation }

fn (value &TestClassifier) is_word(ch rune) bool {
	return unicode.rust_is_alphanumeric(ch) || ch == `_` || (ch == `-` && value.hyphen_word)
}

fn (mut _ TestClassifier) drop() { movement_counts.classifiers++ }

struct TestDisplay implements Owned, Drop {}

fn (_ &TestDisplay) line_len(row u32) u32 {
	if int(row) >= movement_fixture.rows.len { return 0 }
	return movement_fixture.rows[int(row)].end - movement_fixture.rows[int(row)].start
}

fn (value &TestDisplay) max_point() DisplayPoint {
	row := u32(movement_fixture.rows.len - 1)
	return dp(row, value.line_len(row))
}

fn (value &TestDisplay) clip_point(point DisplayPoint, bias Bias) DisplayPoint {
	for override in movement_fixture.clips {
		if override.from == point && override.bias == bias { return override.to }
	}
	row := u32_min(point.row, u32(movement_fixture.rows.len - 1))
	mut column := u32_min(point.column, value.line_len(row))
	actual := movement_fixture.rows[int(row)]
	line := &movement_fixture.lines[int(actual.buffer_row)]
	for column > 0 && int(actual.start + column) < line.len && (*line)[int(actual.start + column)] & 0xc0 == 0x80 {
		if bias == .left { column-- } else { column++ }
	}
	return dp(row, column)
}

fn (_ &TestDisplay) display_point_to_fold_column(point DisplayPoint, _ Bias) u32 {
	return movement_fixture.rows[int(point.row)].start + point.column
}

fn (value &TestDisplay) to_point(point DisplayPoint) Point {
	return value.display_point_to_point(point, .left)
}

fn (_ &TestDisplay) display_point_to_point(point DisplayPoint, _ Bias) Point {
	row := movement_fixture.rows[int(u32_min(point.row, u32(movement_fixture.rows.len - 1)))]
	return Point{ row: row.buffer_row, column: u32_min(row.start + point.column, row.end) }
}

fn (value &TestDisplay) to_display_point(point Point) DisplayPoint {
	return value.point_to_display_point(point, .left)
}

fn (value &TestDisplay) point_to_display_point(point Point, bias Bias) DisplayPoint {
	for i, row in movement_fixture.rows {
		if row.buffer_row == point.row && row.start <= point.column && point.column <= row.end {
			if bias == .right && point.column == row.end && i + 1 < movement_fixture.rows.len && movement_fixture.rows[i + 1].buffer_row == point.row {
				continue
			}
			return dp(u32(i), point.column - row.start)
		}
	}
	return value.max_point()
}

fn (value &TestDisplay) prev_line_boundary(point Point) DisplayPoint {
	return value.point_to_display_point(Point{ row: point.row }, .left)
}

fn (value &TestDisplay) next_line_boundary(point Point) DisplayPoint {
	return value.point_to_display_point(Point{ row: point.row, column: u32(movement_fixture.lines[int(point.row)].len) }, .right)
}

fn (_ &TestDisplay) x_for_display_point(point DisplayPoint, details &TextLayoutDetails) f32 {
	assert details.text_system.identity() == 99
	movement_counts.x_requests++
	return f32(point.column) * 2.0
}

fn (_ &TestDisplay) display_column_for_x(_ u32, x f32, details &TextLayoutDetails) u32 {
	assert details.rem_size == 12
	movement_counts.last_x = x
	return movement_fixture.column_for_x or { u32(x / 2) }
}

fn (_ &TestDisplay) anchor_in_excerpt(anchor Anchor) ?Anchor {
	if hidden := movement_fixture.hidden_anchor {
		if hidden == anchor.offset { return none }
	}
	return anchor
}

fn (value &TestDisplay) anchor_to_display_point(anchor Anchor) DisplayPoint {
	return value.to_display_point(TestBuffer{}.offset_to_point(anchor.offset))
}

fn (mut _ TestDisplay) drop() { movement_counts.displays++ }

fn u32_min(a u32, b u32) u32 { return if a < b { a } else { b } }

fn u64_min(a u64, b u64) u64 { return if a < b { a } else { b } }

struct TestNative implements Owned, Drop {}

fn (_ &TestNative) identity() u64 { return 99 }

fn (mut _ TestNative) drop() { movement_counts.natives++ }

fn make_layout() TextLayoutDetails {
	value := native_owner(TestNative{})
	return TextLayoutDetails{ text_system: value.clone(), editor_style: value.clone(), rem_size: 12, scroll_anchor: value.clone(), vertical_scroll_margin: value }
}

struct TestBoundary {
	target rune
mut:
	calls []string
}

fn (mut value TestBoundary) matches(left rune, right rune) bool {
	value.calls << '${left}:${right}'
	return right == value.target
}

struct SpaceBoundary {}

fn (mut _ SpaceBoundary) matches(left rune, right rune) bool {
	return unicode.unicode_whitespace(left) != unicode.unicode_whitespace(right)
}

fn test_utf8_iterator_sharing_and_exact_drop() {
	before := movement_counts
	mut display := make_display(fixture('é界\nx'))
	mut shared := display.clone()
	assert display.buffer_snapshot().strong_count() == 2
	mut forward := chars_after(&display, 0)
	first := forward.next() or { panic('first') }
	assert first.ch == `é` && first.range == ByteRange{0, 2}
	second := forward.next() or { panic('second') }
	assert second.ch == `界` && second.range == ByteRange{2, 5}
	assert (forward.next() or { panic('newline') }).range == ByteRange{5, 6}
	mut reverse := chars_before(&display, 5)
	assert (reverse.next() or { panic('second') }).ch == `界`
	assert (reverse.next() or { panic('first') }).range == ByteRange{0, 2}
	assert reverse.next() == none
	shared.drop()
	assert display.buffer_snapshot().strong_count() == 1
	display.drop()
	assert movement_counts.buffers == before.buffers + 1
	assert movement_counts.displays == before.displays + 1
	invalid := [u8(0xff)].bytestr()
	if _ := buffer_snapshot(invalid, TestBuffer{}) {
		assert false
	}
	assert movement_counts.buffers == before.buffers + 2
}

fn test_horizontal_utf8_wrap_and_saturation() {
	mut display := make_display(fixture('éx\ny'))
	assert right(&display, dp(0, 0)) == dp(0, 2)
	assert left(&display, dp(0, 2)) == dp(0, 0)
	assert right(&display, dp(0, 3)) == dp(1, 0)
	assert left(&display, dp(1, 0)) == dp(0, 3)
	assert saturating_left(&display, dp(1, 0)) == dp(1, 0)
	assert saturating_right(&display, dp(0, 3)) == dp(0, 3)
	display.drop()
	mut config := fixture('abcdef')
	config.rows = [TestRow{0, 0, 3}, TestRow{0, 3, 6}]
	mut wrapped := make_display(config)
	assert saturating_left(&wrapped, dp(1, 0)) == dp(0, 3)
	wrapped.drop()
}

fn test_vertical_goals_preservation_clipping_and_layout_drop() {
	before := movement_counts
	mut display := make_display(fixture('abcd\nxyz\n12345'))
	mut details := make_layout()
	point, goal := up(&display, dp(2, 3), SelectionGoal{}, false, &details)
	assert point == dp(1, 3) && goal.kind == .horizontal_position && goal.x == 6
	assert movement_counts.x_requests == before.x_requests + 1
	point2, goal2 := down(&display, dp(1, 1), SelectionGoal{ kind: .horizontal_range, range_start: 0, range_end: 8 }, false, &details)
	assert point2 == dp(2, 4) && goal2.x == 8
	assert movement_counts.x_requests == before.x_requests + 1
	original := SelectionGoal{ kind: .wrapped_horizontal_position, x: 4, wrapped_row: 10 }
	point3, goal3 := up_by_rows(&display, dp(0, 2), 99, original, true, &details)
	assert point3 == dp(0, 2) && goal3 == original
	point4, _ := up(&display, dp(0, 2), original, false, &details)
	assert point4 == dp(0, 0)
	point5, goal5 := down_by_rows(&display, dp(2, 2), 7, original, true, &details)
	assert point5 == dp(2, 2) && goal5 == original
	point6, _ := down(&display, dp(2, 2), original, false, &details)
	assert point6 == dp(2, 5)
	movement_fixture.clips = [TestClip{dp(1, 2), .left, dp(0, 4)}]
	point7, _ := up(&display, dp(2, 2), original, false, &details)
	assert point7 == dp(1, 2)
	movement_fixture.clips = [TestClip{dp(1, 2), .right, dp(2, 0)}]
	point8, _ := down(&display, dp(0, 2), original, false, &details)
	assert point8 == dp(1, 2)
	display.drop()
	drop_owned(details)
	assert movement_counts.natives == before.natives + 1
}

fn test_logical_wrapped_and_indented_line_boundaries() {
	mut config := fixture('  abcdef\n  z')
	config.rows = [TestRow{0, 0, 4}, TestRow{0, 4, 8}, TestRow{1, 0, 3}]
	mut display := make_display(config)
	assert line_beginning(&display, dp(1, 2)) == dp(0, 0)
	assert indented_line_beginning(&display, dp(1, 2), true, true) == dp(1, 0)
	assert indented_line_beginning(&display, dp(1, 0), true, true) == dp(0, 2)
	assert indented_line_beginning(&display, dp(0, 2), true, true) == dp(0, 0)
	assert indented_line_beginning(&display, dp(0, 0), false, true) == dp(0, 2)
	assert indented_line_beginning(&display, dp(1, 1), false, false) == dp(0, 0)
	assert line_end(&display, dp(0, 2), true) == dp(0, 4)
	assert line_end(&display, dp(0, 4), true) == dp(1, 4)
	assert line_end(&display, dp(0, 2), false) == dp(1, 4)
	display.drop()
}

fn test_mutable_boundaries_inclusive_exclusive_and_single_line() {
	mut display := make_display(fixture('ab界 d\nef'))
	mut boundary := TestBoundary{ target: ` ` }
	assert find_boundary(&display, dp(0, 0), .multi_line, mut boundary) == dp(0, 5)
	assert boundary.calls == ['a:b', 'b:界', '界: ']
	mut exclusive := TestBoundary{ target: ` ` }
	assert find_boundary_exclusive(&display, dp(0, 0), .multi_line, mut exclusive) == dp(0, 2)
	mut never := TestBoundary{ target: `!` }
	assert find_boundary(&display, dp(0, 0), .single_line, mut never) == dp(0, 7)
	mut reverse := TestBoundary{ target: `界` }
	assert find_preceding_boundary_point(display.buffer_snapshot(), Point{ row: 0, column: 7 }, .multi_line, mut reverse) == Point{ row: 0, column: 2 }
	assert reverse.calls == [' :d', '界: ', 'b:界']
	mut line_stop := TestBoundary{ target: `!` }
	assert find_preceding_boundary_display_point(&display, dp(1, 2), .single_line, mut line_stop) == dp(1, 0)
	display.drop()
}

fn test_word_subword_unicode_and_punctuation_skip() {
	before := movement_counts.classifiers
	mut display := make_display(fixture('alpha! beta\n  gamma'))
	assert previous_word_start(&display, dp(0, 6), false) == dp(0, 5)
	assert previous_word_start(&display, dp(0, 6), true) == dp(0, 0)
	assert next_word_end(&display, dp(0, 5), false) == dp(0, 6)
	assert next_word_end(&display, dp(0, 5), true) == dp(0, 11)
	assert previous_word_start_or_newline(&display, dp(1, 2)) == dp(1, 0)
	assert next_word_end_or_newline(&display, dp(0, 11)) == dp(1, 2)
	display.drop()
	mut config := fixture('éA_foo-bar\n  nextWord')
	config.hyphen_word = true
	mut subwords := make_display(config)
	assert next_subword_end(&subwords, dp(0, 0)) == dp(0, 2)
	assert next_subword_end(&subwords, dp(0, 2)) == dp(0, 3)
	assert next_subword_end(&subwords, dp(0, 4)) == dp(0, 7)
	assert previous_subword_start(&subwords, dp(0, 11)) == dp(0, 8)
	assert previous_subword_start_or_newline(&subwords, dp(1, 2)) == dp(1, 0)
	assert next_subword_end_or_newline(&subwords, dp(0, 11)) == dp(1, 2)
	assert movement_counts.classifiers == before + 12
	subwords.drop()
}

fn test_boundary_trails_skip_newlines_and_keep_first_boundary() {
	mut display := make_display(fixture('ab cd\n\nef gh'))
	mut next_predicate := SpaceBoundary{}
	trail, head := find_boundary_trail(&display, dp(0, 2), mut next_predicate)
	assert trail or { panic('trail') } == dp(0, 2)
	assert head == dp(0, 3)
	mut previous_predicate := SpaceBoundary{}
	previous_trail, previous_head := find_preceding_boundary_trail(&display, dp(0, 3), mut previous_predicate)
	assert previous_trail or { panic('trail') } == dp(0, 3)
	assert previous_head == dp(0, 2)
	mut skip := SpaceBoundary{}
	skipped_trail, skipped_head := find_boundary_trail(&display, dp(0, 5), mut skip)
	assert skipped_trail or { panic('trail') } == dp(2, 0)
	assert skipped_head == dp(2, 2)
	mut back := SpaceBoundary{}
	back_trail, back_head := find_preceding_boundary_trail(&display, dp(2, 0), mut back)
	assert back_trail or { panic('trail') } == dp(0, 5)
	assert back_head == dp(0, 3)
	display.drop()
}

fn test_greedy_deletion_brackets_unicode_whitespace_and_direction() {
	mut config := fixture('(abc)  de\t\tf')
	config.brackets = [BracketPair{ByteRange{0, 1}, ByteRange{4, 5}}]
	mut display := make_display(config)
	assert adjust_greedy_deletion(&display, dp(0, 0), dp(0, 12), false) == dp(0, 1)
	assert adjust_greedy_deletion(&display, dp(0, 12), dp(0, 0), false) == dp(0, 9)
	assert adjust_greedy_deletion(&display, dp(0, 0), dp(0, 12), true) == dp(0, 7)
	assert adjust_greedy_deletion(&display, dp(0, 12), dp(0, 0), true) == dp(0, 9)
	assert adjust_greedy_deletion(&display, dp(0, 3), dp(0, 3), false) == dp(0, 3)
	display.drop()
	mut unicode_spaces := make_display(fixture('a\u2003b\u2003\u2003c'))
	assert adjust_greedy_deletion(&unicode_spaces, dp(0, 0), dp(0, 12), true) == dp(0, 11)
	assert adjust_greedy_deletion(&unicode_spaces, dp(0, 12), dp(0, 0), true) == dp(0, 5)
	unicode_spaces.drop()
}

fn test_paragraph_counts_comment_scope_and_previous_paragraph_skip() {
	mut display := make_display(fixture('a\nb\n\n\nc\n\nd'))
	assert start_of_paragraph(&display, dp(4, 1), 1) == dp(3, 0)
	assert start_of_paragraph(&display, dp(4, 1), 2) == dp(0, 0)
	assert end_of_paragraph(&display, dp(0, 0), 1) == dp(2, 0)
	assert end_of_paragraph(&display, dp(0, 0), 2) == dp(5, 0)
	assert end_of_paragraph(&display, dp(6, 0), 1) == dp(6, 1)
	display.drop()
	mut config := fixture('// first\n// more\n// ---\n  // 界\n  // end\ncode\n  // last')
	config.scopes = {
		u32(0): 'comment'
		1:      'comment'
		2:      'comment'
		3:      'comment.inclusive'
		4:      'comment'
		6:      'comment'
	}
	mut comments := make_display(config)
	assert !is_comment_paragraph_line(comments.buffer_snapshot(), 2)
	assert is_comment_paragraph_line(comments.buffer_snapshot(), 3)
	assert !is_comment_paragraph_line(comments.buffer_snapshot(), 5)
	assert comment_paragraph(&comments, dp(0, 0), .next) == dp(3, 2)
	assert comment_paragraph(&comments, dp(3, 0), .next) == dp(3, 2)
	assert comment_paragraph(&comments, dp(4, 6), .prev) == dp(0, 0)
	assert comment_paragraph(&comments, dp(5, 0), .prev) == dp(3, 2)
	assert comment_paragraph(&comments, dp(0, 4), .prev) == dp(0, 4)
	comments.drop()
}

fn test_excerpt_navigation_missing_anchors_and_line_range_split() {
	mut config := fixture('aa\n\nbb\ncc\ndd')
	config.excerpts = [ExcerptRange{Anchor{1, 1, 0}, Anchor{1, 1, 2}},
		ExcerptRange{Anchor{1, 2, 4}, Anchor{1, 2, 9}}, ExcerptRange{Anchor{1, 3, 10}, Anchor{1, 3, 12}}]
	mut display := make_display(config)
	assert start_of_excerpt(&display, dp(3, 1), .prev) == dp(2, 0)
	assert start_of_excerpt(&display, dp(2, 0), .prev) == dp(0, 0)
	assert start_of_excerpt(&display, dp(2, 1), .next) == dp(4, 2)
	assert end_of_excerpt(&display, dp(2, 1), .prev) == dp(1, 0)
	assert end_of_excerpt(&display, dp(2, 1), .next) == dp(3, 0)
	assert end_of_excerpt(&display, dp(3, 0), .next) == dp(4, 0)
	movement_fixture.hidden_anchor = 4
	assert start_of_excerpt(&display, dp(2, 1), .prev) == dp(2, 1)
	assert start_of_excerpt(&display, dp(1, 0), .prev) == dp(1, 0)
	ranges := split_display_range_by_lines(&display, DisplayRange{dp(0, 1), dp(2, 0)})
	assert ranges == [DisplayRange{dp(0, 1), dp(0, 2)}, DisplayRange{dp(2, 0), dp(2, 0)}]
	display.drop()
}
