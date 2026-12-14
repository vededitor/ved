module vimmark

import sync.arc

pub struct Anchor { pub: offset int }
pub struct Point { pub: row int column int }
pub struct AnchorRange { pub: start Anchor end Anchor }
pub struct PointRange { pub: start Point end Point }
pub struct Selection { pub: start Point end Point reversed bool }
fn (selection Selection) head() Point { return if selection.reversed { selection.start } else { selection.end } }
pub enum Mode { normal insert visual visual_line visual_block }
pub fn (mode Mode) is_visual() bool { return mode in [.visual, .visual_line, .visual_block] }
pub enum SelectionGoal { none }
pub struct StoredVisualMode { pub: mode Mode reversed []bool }
pub struct LocalMark { pub: anchors []Anchor }
pub struct BufferMark { pub: entity_id int anchors []Anchor }
pub struct PathMark { pub: path arc.Arc[string] points []Point }
pub type Mark = BufferMark | LocalMark | PathMark

// The display display and movement algorithms are external sibling operations.
pub interface DisplaySnapshot {
	anchor_to_display(anchor Anchor) Point
	point_to_display(point Point) Point
	display_to_point(point Point) Point
	display_to_offset(point Point) int
	anchor_before(offset int) Anchor
	first_non_whitespace(point Point) Point
	saturating_left(point Point) Point
	start_of_paragraph(point Point, count int) Point
	end_of_paragraph(point Point, count int) Point
	sentence_backwards(point Point, count int) Point
	sentence_forwards(point Point, count int) Point
}
pub struct OpenedItem { pub: editor ?int }

// GPUI entities, workspaces, mark state, editor selections and async path opens
// are typed callbacks supplied by the embedding editor. IDs remain copyable.
pub interface Host {
mut:
	workspace() ?int
	active_editor() ?int
	buffer_id(editor int) int
	head_anchors(editor int) []Anchor
	selections(editor int) []Selection
	snapshot(editor int) DisplaySnapshot
	has_marks(workspace int) bool
	set_mark(workspace int, buffer int, name string, anchors []Anchor)
	get_mark(workspace int, buffer int, name &string) ?Mark
	delete_mark(workspace int, buffer int, name string)
	find_editor(workspace int, buffer int) ?int
	pane_for(editor int) ?int
	index_for(pane int, editor int) ?int
	activate_item(pane int, index int, local bool, focus bool)
	open_abs_path(workspace int, path string, visible_all bool, focus bool) !OpenedItem
	select_anchors(editor int, ranges []AnchorRange)
	select_points(editor int, ranges []PointRange)
	create_nav_history(editor int)
	pop_operator()
	clear_operator()
	has_active_operator() bool
	motion(anchor Anchor, line bool)
	log_error(message &string)
}

pub struct Vim {
pub mut:
	mode Mode
	stored_visual_mode ?StoredVisualMode
}

pub fn (mut vim Vim) create_mark(text arc.Arc[string], mut host Host) {
	if editor := host.active_editor() {
		anchors := host.head_anchors(editor)
		buffer := host.buffer_id(editor)
		vim.set_mark(text.get().clone(), anchors, buffer, mut host)
	}
	host.clear_operator()
}
pub fn (mut vim Vim) store_visual_marks(mut host Host) {
	if vim.mode.is_visual() { vim.create_visual_marks(vim.mode, mut host) }
}
pub fn (mut vim Vim) create_visual_marks(mode Mode, mut host Host) {
	mut starts := []Anchor{}
	mut ends := []Anchor{}
	mut reversed := []bool{}
	if editor := host.active_editor() {
		display := host.snapshot(editor)
		selections := host.selections(editor)
		for selection in selections {
			end := display.saturating_left(selection.end)
			ends << display.anchor_before(display.display_to_offset(end))
			starts << display.anchor_before(display.display_to_offset(selection.start))
			reversed << selection.reversed
		}
		buffer := host.buffer_id(editor)
		vim.set_mark('<', starts, buffer, mut host)
		vim.set_mark('>', ends, buffer, mut host)
	}
	vim.stored_visual_mode = StoredVisualMode{mode, reversed}
}

fn anchor_ranges(anchors &[]Anchor, line bool, display &DisplaySnapshot) []AnchorRange {
	mut ranges := []AnchorRange{}
	for original in anchors {
		anchor := if line {
			point := display.first_non_whitespace(display.anchor_to_display(original))
			display.anchor_before(display.display_to_offset(point))
		} else { *original }
		range := AnchorRange{anchor, anchor}
		if ranges.len == 0 || ranges.last() != range { ranges << range }
	}
	return ranges
}
pub fn (mut vim Vim) open_buffer_mark(line bool, entity_id int, anchors []Anchor, mut host Host) {
	workspace := host.workspace() or { return }
	editor := host.find_editor(workspace, entity_id) or { return }
	if pane := host.pane_for(editor) {
		if index := host.index_for(pane, editor) { host.activate_item(pane, index, true, true) }
	}
	display := host.snapshot(editor)
	ranges := anchor_ranges(&anchors, line, &display)
	host.select_anchors(editor, ranges)
}
pub fn (mut vim Vim) open_path_mark(line bool, path arc.Arc[string], points []Point, mut host Host) {
	workspace := host.workspace() or { return }
	item := host.open_abs_path(workspace, path.get().clone(), true, true) or {
		message := err.str()
		host.log_error(&message)
		return
	}
	editor := item.editor or { return }
	display := host.snapshot(editor)
	mut ranges := []PointRange{}
	for original in points {
		point := if line { display.display_to_point(display.first_non_whitespace(display.point_to_display(original))) } else { original }
		ranges << PointRange{point, point}
	}
	host.select_points(editor, ranges)
}

pub fn (mut vim Vim) jump(text arc.Arc[string], line bool, should_pop_operator bool, mut host Host) {
	if should_pop_operator { host.pop_operator() }
	editor := host.active_editor() or { return }
	mark := vim.get_mark(text.get(), editor, mut host) or { return }
	match mark {
		BufferMark { vim.open_buffer_mark(line, mark.entity_id, mark.anchors, mut host); return }
		PathMark { vim.open_path_mark(line, mark.path, mark.points, mut host); return }
		LocalMark {
			host.create_nav_history(editor)
			if host.has_active_operator() {
				if mark.anchors.len > 0 { host.motion(mark.anchors.last(), line) }
			} else {
				last := if mark.anchors.len > 0 { ?Anchor(mark.anchors.last()) } else { ?Anchor(none) }
				should_jump := vim.mode.is_visual()
				display := host.snapshot(editor)
				ranges := anchor_ranges(&mark.anchors, line, &display)
				if !should_jump && ranges.len > 0 { host.select_anchors(editor, ranges) }
				if should_jump { if anchor := last { host.motion(anchor, line) } }
			}
		}
	}
}

pub fn (mut vim Vim) set_mark(name string, anchors []Anchor, buffer int, mut host Host) {
	workspace := host.workspace() or { return }
	normalized := if name == '`' { "'" } else { name }
	if normalized == '-' || normalized == ' ' { return }
	if !host.has_marks(workspace) { return }
	host.set_mark(workspace, buffer, normalized, anchors)
}

pub fn (vim &Vim) get_mark(name &string, editor int, mut host Host) ?Mark {
	normalized := if *name == '`' { "'" } else { name.clone() }
	if normalized in ['{', '}', '(', ')'] {
		display := host.snapshot(editor)
		selections := host.selections(editor)
		mut anchors := []Anchor{}
		for selection in selections {
			point := match normalized {
				'{' { display.start_of_paragraph(selection.head(), 1) }
				'}' { display.end_of_paragraph(selection.head(), 1) }
				'(' { display.sentence_backwards(selection.head(), 1) }
				')' { display.sentence_forwards(selection.head(), 1) }
				else { panic('unreachable mark') }
			}
			anchors << display.anchor_before(display.display_to_offset(point))
		}
		return LocalMark{anchors}
	}
	workspace := host.workspace() or { return none }
	if !host.has_marks(workspace) { return none }
	buffer := host.buffer_id(editor)
	return host.get_mark(workspace, buffer, &normalized)
}
pub fn (vim &Vim) delete_mark(name string, editor int, mut host Host) {
	workspace := host.workspace() or { return }
	if name == '`' || name == "'" { return }
	if !host.has_marks(workspace) { return }
	buffer := host.buffer_id(editor)
	host.delete_mark(workspace, buffer, name)
}
pub fn jump_motion(display &DisplaySnapshot, anchor Anchor, line bool) (Point, SelectionGoal) {
	mut point := display.anchor_to_display(anchor)
	if line { point = display.first_non_whitespace(point) }
	return point, .none
}
