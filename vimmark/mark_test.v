module vimmark

import sync.arc

struct TestDisplay {}
fn (display TestDisplay) anchor_to_display(anchor Anchor) Point { return Point{anchor.offset / 10, anchor.offset % 10} }
fn (display TestDisplay) point_to_display(point Point) Point { return point }
fn (display TestDisplay) display_to_point(point Point) Point { return point }
fn (display TestDisplay) display_to_offset(point Point) int { return point.row * 10 + point.column }
fn (display TestDisplay) anchor_before(offset int) Anchor { return Anchor{offset} }
fn (display TestDisplay) first_non_whitespace(point Point) Point { return Point{point.row, 2} }
fn (display TestDisplay) saturating_left(point Point) Point { return Point{point.row, if point.column > 0 { point.column - 1 } else { 0 }} }
fn (display TestDisplay) start_of_paragraph(point Point, count int) Point { return Point{point.row - count, 0} }
fn (display TestDisplay) end_of_paragraph(point Point, count int) Point { return Point{point.row + count, 0} }
fn (display TestDisplay) sentence_backwards(point Point, count int) Point { return Point{point.row, point.column - count} }
fn (display TestDisplay) sentence_forwards(point Point, count int) Point { return Point{point.row, point.column + count} }

struct TestHost {
mut:
	present bool = true
	active bool = true
	marks_present bool = true
	operator bool
	marks map[string][]Anchor
	selected []AnchorRange
	points []PointRange
	motions []Anchor
	events []string
	path_error bool
}
fn (mut host TestHost) workspace() ?int { if !host.present { return none }; return 1 }
fn (mut host TestHost) active_editor() ?int { if !host.active { return none }; return 10 }
fn (mut host TestHost) buffer_id(editor int) int { return editor + 100 }
fn (mut host TestHost) head_anchors(editor int) []Anchor { return [Anchor{13}, Anchor{25}] }
fn (mut host TestHost) selections(editor int) []Selection { return [Selection{Point{1, 3}, Point{2, 5}, false}, Selection{Point{3, 1}, Point{3, 4}, true}] }
fn (mut host TestHost) snapshot(editor int) DisplaySnapshot { return TestDisplay{} }
fn (mut host TestHost) has_marks(workspace int) bool { return host.marks_present }
fn (mut host TestHost) set_mark(workspace int, buffer int, name string, anchors []Anchor) { host.marks[name] = anchors }
fn (mut host TestHost) get_mark(workspace int, buffer int, name &string) ?Mark {
	if *name == 'B' { return BufferMark{entity_id: 200, anchors: [Anchor{13}, Anchor{13}, Anchor{28}]} }
	if *name == 'P' { return PathMark{path: arc.new('/file'.to_owned()), points: [Point{2, 8}, Point{2, 8}]} }
	if anchors := host.marks[*name] { return LocalMark{anchors.clone()} }
	return none
}
fn (mut host TestHost) delete_mark(workspace int, buffer int, name string) { host.marks.delete(name) }
fn (mut host TestHost) find_editor(workspace int, buffer int) ?int { if buffer == 200 { return 20 }; return none }
fn (mut host TestHost) pane_for(editor int) ?int { return 2 }
fn (mut host TestHost) index_for(pane int, editor int) ?int { return 3 }
fn (mut host TestHost) activate_item(pane int, index int, local bool, focus bool) { host.events << 'activate ${pane} ${index} ${local} ${focus}' }
fn (mut host TestHost) open_abs_path(workspace int, path string, visible_all bool, focus bool) !OpenedItem {
	if host.path_error { return error('open failed') }
	host.events << 'open ${path} ${visible_all} ${focus}'
	return OpenedItem{editor: 20}
}
fn (mut host TestHost) select_anchors(editor int, ranges []AnchorRange) { host.selected = ranges }
fn (mut host TestHost) select_points(editor int, ranges []PointRange) { host.points = ranges }
fn (mut host TestHost) create_nav_history(editor int) { host.events << 'history ${editor}' }
fn (mut host TestHost) pop_operator() { host.operator = false; host.events << 'pop' }
fn (mut host TestHost) clear_operator() { host.operator = false; host.events << 'clear' }
fn (mut host TestHost) has_active_operator() bool { return host.operator }
fn (mut host TestHost) motion(anchor Anchor, line bool) { host.motions << anchor; host.events << 'motion ${line}' }
fn (mut host TestHost) log_error(message &string) { host.events << 'error ${*message}' }

fn test_creation_alias_invalid_names_visual_marks_and_delete_guards() {
	mut vim := Vim{mode: .visual_block}
	mut host := TestHost{operator: true}
	vim.create_mark(arc.new('`'.to_owned()), mut host)
	assert host.marks["'"] == [Anchor{13}, Anchor{25}]
	assert host.events == ['clear']
	vim.set_mark('-', [Anchor{1}], 110, mut host)
	assert '-' !in host.marks
	vim.store_visual_marks(mut host)
	assert host.marks['<'] == [Anchor{13}, Anchor{31}]
	assert host.marks['>'] == [Anchor{24}, Anchor{33}]
	stored := vim.stored_visual_mode?
	assert stored.mode == .visual_block
	assert stored.reversed == [false, true]
	vim.delete_mark("'", 10, mut host)
	assert "'" in host.marks
	vim.delete_mark('<', 10, mut host)
	assert '<' !in host.marks
}

fn test_local_jumps_deduplicate_operator_and_visual_motion() {
	mut vim := Vim{}
	mut host := TestHost{marks: {'a': [Anchor{13}, Anchor{15}, Anchor{28}]}}
	vim.jump(arc.new('a'), true, false, mut host)
	assert host.selected == [AnchorRange{Anchor{12}, Anchor{12}}, AnchorRange{Anchor{22}, Anchor{22}}]
	assert host.events == ['history 10']
	host.operator = true
	vim.jump(arc.new('a'), false, false, mut host)
	assert host.motions == [Anchor{28}]
	vim.mode = .visual
	vim.jump(arc.new('a'), true, true, mut host)
	assert host.motions == [Anchor{28}, Anchor{28}]
	assert host.events.contains('pop')
}

fn test_buffer_path_open_selection_and_error_logging() {
	mut vim := Vim{}
	mut host := TestHost{}
	vim.jump(arc.new('B'), true, false, mut host)
	assert host.events[0] == 'activate 2 3 true true'
	assert host.selected.len == 2
	vim.jump(arc.new('P'), true, false, mut host)
	assert host.points == [PointRange{Point{2, 2}, Point{2, 2}}, PointRange{Point{2, 2}, Point{2, 2}}]
	assert host.events[1] == 'open /file true true'
	host.path_error = true
	vim.jump(arc.new('P'), false, false, mut host)
	assert host.events.last() == 'error open failed'
}

fn test_dynamic_motion_marks_and_absent_workspace() {
	mut vim := Vim{}
	mut host := TestHost{}
	for name, expected in {'{': Anchor{10}, '}': Anchor{30}, '(': Anchor{24}, ')': Anchor{26}} {
		mark := vim.get_mark(&name, 10, mut host)?
		match mark { LocalMark { assert mark.anchors[0] == expected } else { assert false } }
	}
	display := DisplaySnapshot(TestDisplay{})
	point, goal := jump_motion(&display, Anchor{28}, true)
	assert point == Point{2, 2}
	assert goal == .none
	host.present = false
	vim.set_mark('a', [Anchor{1}], 110, mut host)
	assert host.marks.len == 0
	host.active = false
	vim.create_mark(arc.new('x'), mut host)
	assert host.events.last() == 'clear'
}
