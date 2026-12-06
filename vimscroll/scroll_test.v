// vtest vflags: -ownership
module vimscroll

struct TestScroll {
	next  Point
	hover bool
mut:
	screen_calls int
	block_calls  int
	amount       ScrollAmount
}

fn (mut service TestScroll) scroll_hover(amount ScrollAmount) bool { return service.hover }

fn (mut service TestScroll) scroll_screen(amount ScrollAmount, old Point) !Point {
	service.screen_calls++
	service.amount = amount
	return service.next
}

fn (mut service TestScroll) visual_block_motion(selections []Selection) ![]Selection {
	service.block_calls++
	return selections
}

fn editor() Editor {
	return Editor{ line_lengths: []int{len: 30, init: 20}, selections: [Selection{Point{10, 5}, Point{10, 5}, 5}], top: Point{8, 0}, visible_lines: 10.0, visible_columns: 8.0, vertical_scroll_margin: 2 }
}

fn test_register_action_mapping_and_count_consumption() {
	assert register().len == 10
	mut vim := Vim{ editor: editor(), count: 3, forced_motion: true, temporary_normal: true }
	mut service := TestScroll{ next: Point{8, 0} }
	vim.scroll(.scroll_down, mut service) or { panic(err) }
	assert service.amount == ScrollAmount{.line, 3}
	assert vim.count == none && !vim.forced_motion && !vim.temporary_normal
	assert vim.temporary_normal_exits == 1
}

fn test_full_page_up_adjusts_distance_and_moves_cursor_to_page_bottom() {
	mut vim := Vim{ editor: editor() }
	mut service := TestScroll{ next: Point{0, 0} }
	vim.scroll(.page_up, mut service) or { panic(err) }
	assert service.amount == ScrollAmount{.line, -8}
	assert vim.editor.selections[0].head == Point{7, 5}
}

fn test_hover_scroll_and_offscreen_selection_leave_cursor_alone() {
	mut vim := Vim{ editor: editor() }
	mut hover := TestScroll{ hover: true }
	vim.scroll(.page_down, mut hover) or { panic(err) }
	assert hover.screen_calls == 0 && vim.editor.top == Point{8, 0}
	vim.editor.newest_on_screen = false
	mut offscreen := TestScroll{ next: Point{15, 0} }
	vim.scroll(.line_down, mut offscreen) or { panic(err) }
	assert offscreen.screen_calls == 1
	assert vim.editor.selections[0].head == Point{10, 5}
}

fn test_preserve_position_with_clamped_screen_still_moves_cursor_by_amount() {
	mut vim := Vim{ editor: editor() }
	mut service := TestScroll{ next: Point{8, 0} }
	vim.scroll(.scroll_down, mut service) or { panic(err) }
	assert service.amount == ScrollAmount{.page, 0.5}
	assert vim.editor.selections[0].head == Point{15, 5}
}

fn test_horizontal_scroll_clears_goal_and_clips_columns() {
	mut vim := Vim{ editor: editor() }
	mut service := TestScroll{ next: Point{8, 12} }
	vim.scroll(.half_page_right, mut service) or { panic(err) }
	assert service.amount == ScrollAmount{.page_width, 0.5}
	assert vim.editor.selections[0].head == Point{10, 12}
	assert vim.editor.selections[0].goal == none
	assert !vim.editor.autoscroll && !vim.editor.navigation_history
}

fn test_visual_selection_preserves_tail_and_visual_block_dispatches() {
	mut vim := Vim{ editor: editor(), mode: .visual }
	vim.editor.selections = [Selection{Point{2, 1}, Point{10, 5}, 5}]
	mut service := TestScroll{ next: Point{15, 0} }
	vim.scroll(.line_down, mut service) or { panic(err) }
	assert vim.editor.selections[0].tail == Point{2, 1}
	assert vim.editor.selections[0].head == Point{17, 5}
	vim.mode = .visual_block
	vim.scroll(.line_down, mut service) or { panic(err) }
	assert service.block_calls == 1 && vim.editor.visual_block_motions == 1
}

fn test_missing_viewport_skips_cursor_and_short_line_clips_to_boundary() {
	mut vim := Vim{ editor: editor() }
	vim.editor.visible_columns = none
	mut service := TestScroll{ next: Point{20, 0} }
	vim.scroll(.line_down, mut service) or { panic(err) }
	assert vim.editor.selection_changes == 0
	vim.editor.visible_columns = 5.0
	vim.editor.line_lengths[22] = 3
	vim.editor.valid_columns = [][]int{len: 30}
	vim.editor.valid_columns[22] = [0, 2]
	vim.scroll(.line_down, mut service) or { panic(err) }
	assert vim.editor.selections[0].head == Point{22, 2}
}

fn test_scroll_amount_only_exact_single_page_has_anchor_line() {
	assert (ScrollAmount{.page, 1}).lines(10) == 9
	assert (ScrollAmount{.page, 2}).lines(10) == 20
	assert (ScrollAmount{.page, -0.5}).lines(9) == -4
	assert (ScrollAmount{.page_width, 0.5}).columns(9) == 4
}
