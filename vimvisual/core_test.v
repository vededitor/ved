// vtest vflags: -ownership
module vimvisual

import sync.arc

fn fixture_to_point(_ &Snapshot, point DisplayPoint) Point { return Point{row: point.row, column: point.column} }
fn fixture_to_display(_ &Snapshot, point Point) DisplayPoint { return DisplayPoint{row: point.row, column: point.column} }
fn fixture_line_len(_ &Snapshot, _ u32) u32 { return 12 }
fn fixture_max(_ &Snapshot) Point { return Point{row: 1, column: 12} }
fn fixture_movement(_ &Snapshot, movement Movement, point DisplayPoint) DisplayPoint {
	mut result := point
	match movement {
		.left {
			if result.column > 0 { result.column-- }
			else if result.row > 0 { result.row--; result.column = 12 }
		}
		.right {
			if result.column < 12 { result.column++ }
			else { result.row++; result.column = 0 }
		}
		.saturating_left { if result.column > 0 { result.column-- } }
		.saturating_right { if result.column < 12 { result.column++ } }
		.next_line_end { result.column = 12 }
		.first_non_whitespace { result.column = 2 }
		.start_of_line { result.column = 0 }
	}
	return result
}
fn fixture_motion(_ &Snapshot, motion Motion, point DisplayPoint, goal SelectionGoal, _ ?int, _ &TextLayoutDetails) ?MoveResult {
	return MoveResult{point: DisplayPoint{row: point.row, column: u32(motion.id)}, goal: goal}
}
fn fixture_x(_ &Snapshot, point DisplayPoint, _ &TextLayoutDetails) f32 { return f32(point.column) }
fn fixture_layout(_ &Snapshot, _ u32, _ &TextLayoutDetails) LaidOutLine { return LaidOutLine{width: 12} }
fn fixture_closest(_ &LaidOutLine, x f32) u32 { return u32(if x > 12 { f32(12) } else { x }) }
fn fixture_relative(_ &Snapshot, point DisplayPoint, direction int) DisplayPoint {
	start := point.row - point.row % 2
	row := if direction < 0 { if start >= 2 { start - 2 } else { u32(0) } }
	else if direction > 0 { start + 2 }
	else { start }
	return DisplayPoint{row: row}
}
fn fixture_block_move(_ &Snapshot, _ DisplayPoint, goal SelectionGoal, _ Motion, _ ?int, _ &TextLayoutDetails, _ &Host) ?MoveResult {
	return MoveResult{point: DisplayPoint{row: 5, column: 4}, goal: goal}
}
fn fixture_switch(mut vim Vim, mode Mode, _ bool) { vim.mode = mode }
fn fixture_vim_noop(mut _ Vim) {}
fn fixture_begin(mut _ Editor) {}
fn fixture_end(mut _ Editor) ?u64 { return u64(42) }
fn fixture_prev_boundary(_ &Snapshot, point Point) DisplayPoint { return DisplayPoint{row: point.row} }
fn fixture_next_boundary(_ &Snapshot, point Point) DisplayPoint { return DisplayPoint{row: point.row, column: 12} }
fn fixture_clip(_ &Snapshot, point DisplayPoint, _ Bias) DisplayPoint {
	return DisplayPoint{row: point.row, column: if point.column > 12 { u32(12) } else { point.column }}
}
fn basic_host() Host {
	return Host{
		select: fixture_select
		newest_selection: fixture_newest
		oldest_selection: fixture_oldest
		first_selection: fixture_first
		reverse_selections: fixture_reverse_selections
		to_point: fixture_to_point
		to_display: fixture_to_display
		movement: fixture_movement
		motion_move: fixture_motion
		x_for_point: fixture_x
		line_len: fixture_line_len
		buffer_line_len: fixture_line_len
		buffer_max_point: fixture_max
		layout_row: fixture_layout
		closest_index: fixture_closest
		relative_buffer_row: fixture_relative
		switch_mode: fixture_switch
		store_visual_marks: fixture_vim_noop
		stop_recording: fixture_vim_noop
		begin_transaction: fixture_begin
		end_transaction: fixture_end
		prev_line_boundary: fixture_prev_boundary
		next_line_boundary: fixture_next_boundary
		clip_point: fixture_clip
	}
}

fn test_visual_motion_keeps_anchor_character_when_direction_reverses() {
	mut vim := Vim{mode: .visual, editor: Editor{selections: [
		Selection{id: 1, start: DisplayPoint{column: 2}, end: DisplayPoint{column: 5}},
	]}}
	host := basic_host()
	vim.visual_motion(Motion{id: 1}, none, &host)
	assert vim.editor.selections[0].start.column == 1
	assert vim.editor.selections[0].end.column == 3
	assert vim.editor.selections[0].reversed
	vim.visual_motion(Motion{id: 6}, none, &host)
	assert vim.editor.selections[0].start.column == 2
	assert vim.editor.selections[0].end.column == 7
	assert !vim.editor.selections[0].reversed
}

fn test_block_motion_skips_wrapped_rows_and_uses_actual_head_row() {
	mut vim := Vim{mode: .visual_block, editor: Editor{next_selection_id: 2, selections: [
		Selection{id: 1, start: DisplayPoint{column: 1}, end: DisplayPoint{column: 3}},
	]}}
	host := basic_host()
	vim.visual_block_motion(false, Mover{callback: fixture_block_move}, &host)
	assert vim.editor.selections.len == 3
	assert vim.editor.selections[0].start.row == 0
	assert vim.editor.selections[1].start.row == 2
	assert vim.editor.selections[2].start.row == 5
	for selection in vim.editor.selections {
		assert selection.start.column == 1
		assert selection.end.column == 5
		assert selection.goal.kind == .horizontal_range
		assert selection.goal.start == 1
		assert selection.goal.end == 5
	}
}

fn test_row_aware_other_end_reverses_block_selection_order() {
	mut vim := Vim{mode: .visual_block, editor: Editor{next_selection_id: 3, selections: [
		Selection{id: 1, start: DisplayPoint{row: 0}, end: DisplayPoint{row: 0, column: 2}},
		Selection{id: 2, start: DisplayPoint{row: 1}, end: DisplayPoint{row: 1, column: 2}},
	]}}
	host := basic_host()
	vim.other_end_row_aware(&host)
	assert vim.editor.selections[0].id == 4
	assert vim.editor.selections[1].id == 3
	assert vim.editor.selections[0].reversed
	assert vim.editor.selections[1].reversed
}

fn expect_yank(mut vim Vim, kind MotionKind) {
	assert kind == .linewise
	assert vim.editor.line_mode
	assert vim.editor.selections[0].end == DisplayPoint{row: 0, column: 12}
}
fn test_line_yank_does_not_include_next_line_and_collapses_without_scroll() {
	mut vim := Vim{mode: .visual_line, editor: Editor{line_mode: true, selections: [
		Selection{id: 1, start: DisplayPoint{column: 2}, end: DisplayPoint{row: 1}},
	]}}
	base := basic_host()
	host := Host{...base, yank_selections: expect_yank}
	vim.visual_yank(false, &host)
	assert vim.mode == .normal
	assert vim.editor.no_scroll
	assert vim.editor.selections[0].start == DisplayPoint{}
	assert vim.editor.selections[0].end == DisplayPoint{}
}

fn expect_copy(mut vim Vim, kind MotionKind) {
	assert kind == .linewise
	assert vim.editor.selections[0].start == DisplayPoint{row: 1}
	assert vim.editor.selections[0].end == DisplayPoint{row: 1, column: 12}
}
fn delete_last_line(mut editor Editor) {
	assert editor.selections[0].start == DisplayPoint{column: 12}
	assert editor.selections[0].end == DisplayPoint{row: 1, column: 12}
	editor.selections = [Selection{id: 9, start: DisplayPoint{column: 12}, end: DisplayPoint{column: 12}}]
}
fn test_last_line_delete_consumes_preceding_newline_and_restores_column() {
	mut vim := Vim{mode: .visual_line, editor: Editor{line_mode: true, selections: [
		Selection{id: 9, start: DisplayPoint{row: 1, column: 3}, end: DisplayPoint{row: 1, column: 7}},
	]}}
	base := basic_host()
	host := Host{...base, copy_selections: expect_copy, delete_linked: delete_last_line}
	transaction := vim.visual_delete(false, &host) or { panic('transaction') }
	assert transaction == 42
	assert vim.mode == .normal
	assert vim.editor.clip_at_line_ends
	assert vim.editor.selections[0].start == DisplayPoint{column: 6}
	assert vim.editor.selections[0].end == DisplayPoint{column: 6}
}

fn fixture_adjusted(editor &Editor, _ &Snapshot) []Selection { return editor.selections.clone() }
fn fixture_anchors(_ &Editor) []AnchorRange { return [AnchorRange{start: Anchor{id: 11}, end: Anchor{id: 25}}] }
fn fixture_bias(_ &Snapshot, anchor Anchor) Anchor { return Anchor{id: anchor.id - 1} }
fn fixture_split_display(_ &Snapshot, range DisplayRange) []DisplayRange { return [range] }
fn fixture_offset(_ &Snapshot, point DisplayPoint, bias Bias) u64 { assert bias == .right; return u64(point.column) }
fn fixture_graphemes(_ &Snapshot, range OffsetRange) int {
	assert range == OffsetRange{start: 0, end: 14}
	return 2
}
fn expect_grapheme_edits(mut editor Editor, edits []TextEdit) {
	assert edits.len == 1
	assert edits[0].range == OffsetRange{start: 0, end: 14}
	assert edits[0].text == 'xx'
	editor.next_selection_id = 77
}
fn expect_stable_anchors(mut editor Editor, anchors []AnchorRange, no_scroll bool) {
	assert anchors == [AnchorRange{start: Anchor{id: 10}, end: Anchor{id: 10}}]
	assert no_scroll
	assert editor.next_selection_id == 77
	editor.no_scroll = no_scroll
}
fn test_replace_repeats_by_graphemes_and_restores_left_biased_anchors() {
	mut vim := Vim{mode: .visual, editor: Editor{selections: [
		Selection{id: 1, start: DisplayPoint{}, end: DisplayPoint{column: 14}},
	]}}
	base := basic_host()
	host := Host{
		...base
		adjusted_selections: fixture_adjusted
		disjoint_anchor_ranges: fixture_anchors
		bias_left: fixture_bias
		split_display_lines: fixture_split_display
		offset: fixture_offset
		grapheme_count: fixture_graphemes
		edit: expect_grapheme_edits
		select_anchor_ranges: expect_stable_anchors
	}
	text := arc.new('x'.to_owned())
	vim.visual_replace(text.clone(), &host)
	assert text.strong_count() == 1
	assert vim.mode == .normal
	assert vim.editor.no_scroll
}

fn count_occurrence(mut editor Editor, _ Direction) ! { editor.next_selection_id++ }
fn test_occurrence_counts_and_clip_policy_differ_between_directions() {
	mut vim := Vim{mode: .normal, forced_motion: Motion{}, editor: Editor{next_selection_id: 10}}
	host := Host{select_occurrence: count_occurrence}
	vim.select_next(&host)
	assert vim.forced_motion == none
	assert vim.editor.next_selection_id == 12
	assert !vim.editor.clip_at_line_ends
	vim.mode = .visual
	vim.editor.clip_at_line_ends = true
	vim.select_previous(&host)
	assert vim.editor.next_selection_id == 13
	assert vim.editor.clip_at_line_ends
	vim.count = 3
	vim.select_previous(&host)
	assert vim.count == none
	assert vim.editor.next_selection_id == 16
}

fn fixture_reverse_selections(mut editor Editor) {
	mut selections := editor.selections.clone()
	selections.sort(a.id > b.id)
	for mut selection in selections { selection.id = editor.new_selection_id() }
	selections.sort(a.start.row < b.start.row)
	editor.selections = selections
}

fn fixture_select(mut editor Editor, selections []Selection, no_scroll bool) {
	mut ordered := selections
	ordered.sort(a.start.row < b.start.row || (a.start.row == b.start.row && a.start.column < b.start.column))
	editor.selections = ordered
	editor.no_scroll = no_scroll
}
fn fixture_newest(editor &Editor) ?Selection { return editor.newest() }
fn fixture_oldest(editor &Editor) ?Selection { return editor.oldest() }
fn fixture_first(_ &Editor, selections &[]Selection) ?Selection {
	if selections.len == 0 { return none }
	mut first := selections[0]
	for selection in selections {
		if display_lt(selection.start, first.start) { first = selection }
	}
	return first
}
