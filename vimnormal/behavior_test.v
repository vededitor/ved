module vimnormal

import math
import sync.arc

// This injected editor records the local policy's commands. It is deliberately
// a test fixture, not the production editor/GPUI placeholder implementation.
struct FixtureState {
mut:
	snapshots    []SnapshotData
	current      int
	commands     []Command
	operators    []Operator
	count        ?u64
	forced       bool
	helix        bool
	fail_indent  bool
	location     BufferLocation
	texts        [][]string
	undo_index   int
	brackets     []Anchor
	mark         []Anchor
	original     []AnchorSelection
	motion_valid bool = true
}

fn release_fixture(id u64) {
	mut state := unsafe { &FixtureState(voidptr(id)) }
	unsafe {
		state.snapshots.free()
		state.commands.free()
		state.operators.free()
		state.location.absolute_path.free()
		state.location.full_path.free()
		state.location.display_path.free()
		state.texts.free()
		state.brackets.free()
		state.mark.free()
		state.original.free()
		free(state)
	}
}

struct Harness {
mut:
	vim      Vim
	resource arc.Arc[NativeResource]
}

fn fixture_snapshot(resource &NativeResource) !Snapshot {
	state := unsafe { &FixtureState(voidptr(resource.id)) }
	return new_snapshot(state.snapshots[state.current].clone())
}

fn fixture_anchor(point Point) Anchor {
	return Anchor{ id: u64(point.row) * 1000000 + u64(point.column) + 1 }
}

fn fixture_anchor_point(anchor Anchor) Point {
	return Point{ row: u32((anchor.id - 1) / 1000000), column: u32((anchor.id - 1) % 1000000) }
}

fn fixture_point(resource &NativeResource, snapshot &Snapshot, query &PointQuery) !PointReply {
	state := unsafe { &FixtureState(voidptr(resource.id)) }
	mut point := query.point
	match query.operation {
		.move_right, .saturating_right {
			point = Point{ row: point.row, column: math.min(point.column + 1, snapshot.line(point.row).length) }
		}
		.move_left, .saturating_left {
			point = Point{ row: point.row, column: if point.column > 0 {
				point.column - 1
			} else {
				u32(0)
			} }
		}
		.start_of_line { point = Point{ row: point.row } }
		.first_non_whitespace { point = Point{ row: point.row, column: 2 } }
		.next_line_end, .end_of_line {
			point = Point{ row: point.row, column: snapshot.line(point.row).length }
		}
		.relative_buffer_row {
			point = Point{ row: u32(math.max(0, int(point.row) + query.row_delta)), column: point.column }
		}
		.anchor_before, .anchor_after, .display_point_to_anchor {
			return PointReply{ anchor: fixture_anchor(point) }
		}
		.anchor_to_display, .anchor_to_buffer { point = fixture_anchor_point(query.anchor) }
		.display_to_offset { return PointReply{ offset: u64(point.row) * 1000 + u64(point.column) } }
		.motion { point = Point{ row: point.row, column: snapshot.line(point.row).length } }
		.display_to_buffer, .buffer_to_display {}
	}
	return PointReply{ point: point, goal: query.goal, valid: query.operation != .motion || state.motion_valid }
}

fn fixture_command(resource &NativeResource, mut vim VimState, command &Command) !Reply {
	mut state := unsafe { &FixtureState(voidptr(resource.id)) }
	state.commands << command.clone()
	match command.kind {
		.take_count {
			value := state.count
			state.count = none
			return Reply{ count: value }
		}
		.take_forced_motion {
			value := state.forced
			state.forced = false
			return Reply{ flag: value }
		}
		.switch_mode {
			vim.mode = command.mode
			vim.temp_mode = false
		}
		.set_clip {
			old := state.snapshots[state.current].clone()
			state.snapshots[state.current] = fixture_updated_snapshot(&old, old.display_selections.clone(), command.flag)
		}
		.select_display {
			old := state.snapshots[state.current].clone()
			state.snapshots[state.current] = fixture_updated_snapshot(&old, command.selections.clone(), old.clip_at_line_ends)
		}
		.helix_enabled { return Reply{ flag: state.helix } }
		.indent_selection {
			if state.fail_indent { return error('indent failed') }
			if state.current + 1 < state.snapshots.len { state.current++ }
		}
		.edit {
			if state.current + 1 < state.snapshots.len { state.current++ }
		}
		.maybe_pop_operator {
			if state.operators.len > 0 {
				operator := state.operators.pop()
				return Reply{ operator: operator }
			}
		}
		.prepare_bracket_pair { return Reply{ anchors: state.brackets.clone() } }
		.get_mark { return Reply{ mark_kind: .local, anchors: state.mark.clone() } }
		.original_selection_anchors { return Reply{ anchor_selections: state.original.clone() } }
		.visual_delete { return Reply{ transaction: u64(8) } }
		.modify_undo_selection { return Reply{ flag: true } }
		.begin_transaction, .end_transaction { return Reply{ transaction: u64(10) } }
		.buffer_location { return Reply{ location: state.location.clone() } }
		.text_for_anchor_ranges { return Reply{ texts: state.texts[state.undo_index].clone() } }
		.buffer_undo {
			if state.undo_index + 1 < state.texts.len { state.undo_index++ }
			return Reply{ transaction: u64(100 + state.undo_index) }
		}
		.buffer_redo {
			if state.undo_index > 0 { state.undo_index-- }
		}
		else {}
	}
	return Reply{}
}

fn fixture_updated_snapshot(old &SnapshotData, selections []Selection, clip bool) SnapshotData {
	return SnapshotData{ id: old.id, buffer_selections: old.buffer_selections.clone(), display_selections: selections, lines: old.lines.clone(), clip_at_line_ends: clip, newest_head: old.newest_head, last_change: old.last_change.clone() }
}

fn harness(state FixtureState) Harness {
	allocated := &FixtureState{ ...state }
	resource := arc.new(NativeResource{ id: unsafe { u64(voidptr(allocated)) }, release: release_fixture })
	editor := EditorAdapter{ resource: resource.clone(), snapshot: fixture_snapshot, point: fixture_point, command: fixture_command }
	return Harness{ vim: new_vim(editor), resource: resource }
}

fn (harness &'a Harness) fixture['a]() &'a FixtureState {
	return unsafe { &FixtureState(voidptr(harness.resource.get().id)) }
}

fn fixture_data(selections []Selection, lines []LineInfo) SnapshotData {
	return SnapshotData{ buffer_selections: selections.clone(), display_selections: selections, lines: lines, clip_at_line_ends: true }
}

fn (harness &Harness) commands(kind CommandKind) []Command {
	mut result := []Command{}
	for command in harness.fixture().commands {
		if command.kind == kind { result << command.clone() }
	}
	return result
}

fn test_registration_and_operator_dispatch() {
	mut h := harness(FixtureState{ snapshots: [SnapshotData{}] })
	register(mut h.vim) or { panic(err) }
	registered := h.commands(.register_actions)
	assert registered[0].actions.len == 33
	assert registered[1].actions == [Action.indent, .outdent, .auto_indent]
	assert Action.go_to_tab !in registered[0].actions
	modules := h.commands(.register_module)
	assert modules.map(it.text) == ['repeat', 'scroll', 'search', 'substitute', 'increment']
	for kind in [OperatorKind.change, .delete, .yank, .indent, .outdent, .auto_indent, .rewrap,
		.shell_command, .lowercase, .uppercase, .opposite_case, .rot13, .rot47, .toggle_comments,
		.toggle_block_comments, .replace_with_register, .exchange] {
		h.vim.normal_motion(Motion{ kind: .right }, Operator{ kind: kind }, u64(3), true) or { panic(err) }
	}
	commands := h.commands(.motion_operator)
	assert commands.len == 14
	assert h.commands(.indent_selection).map(it.indent) == [IndentDirection.inward, .outward, .auto]
	assert h.commands(.expand_indent_motion).all(it.count == ?u64(3) && it.forced_motion && it.effects.no_scroll)
	assert commands[8].convert == .rot13
	assert commands.all(it.count == ?u64(3) && it.forced_motion)
}

fn test_object_waiting_state_and_count_rules() {
	mut h := harness(FixtureState{ operators: [Operator{ kind: .add_surrounds },
		Operator{ kind: .object, around: true }] })
	h.vim.normal_object(Object{ id: 9 }, u64(4), false) or { panic(err) }
	pushed := h.commands(.push_operator)
	assert pushed.len == 1 && pushed[0].operator.has_target && pushed[0].operator.around
	assert pushed[0].operator.target.id == 9
	mut shell := harness(FixtureState{ operators: [Operator{ kind: .shell_command },
		Operator{ kind: .object }] })
	shell.vim.normal_object(Object{ id: 3 }, u64(5), false) or { panic(err) }
	assert shell.commands(.object_operator)[0].count == none
	mut surround := harness(FixtureState{ operators: [Operator{ kind: .change_surrounds }], brackets: [
		Anchor{ id: 1 },
		Anchor{ id: 4 },
	] })
	surround.vim.normal_object(Object{ id: 2 }, none, true) or { panic(err) }
	assert surround.commands(.push_operator)[0].operator.opening
	assert surround.commands(.push_operator)[0].operator.bracket_anchors.len == 2
}

fn test_insert_rows_autocomments_and_visual_boundary() {
	selections := [Selection{ id: 1, start: Point{ row: 1, column: 2 }, end: Point{ row: 2 } },
		Selection{ id: 2, start: Point{ row: 1, column: 1 }, end: Point{ row: 1, column: 3 } }]
	lines := [LineInfo{ length: 5 },
		LineInfo{ length: 7, auto_indent: .language, indent_and_comment: '  // ' }, LineInfo{ length: 3 }]
	mut h := harness(FixtureState{ snapshots: [fixture_data(selections.clone(), lines.clone())] })
	h.vim.insert_line_below() or { panic(err) }
	edits := h.commands(.edit)
	assert edits.len == 1 && edits[0].edits.len == 1
	assert edits[0].edit_mode == .with_autoindent
	assert edits[0].edits[0].start.point == Point{ row: 1, column: 7 }
	assert edits[0].edits[0].text == '\n  // '
	mut empty := harness(FixtureState{ count: u64(2), snapshots: [fixture_data(selections, lines)] })
	empty.vim.insert_empty_line_below() or { panic(err) }
	empty_edits := empty.commands(.edit)
	assert empty_edits[0].edits.len == 2
	assert empty_edits[0].edits[1].start.point.row == 2
	assert empty_edits[0].edits[1].text == '\n\n'
	assert empty.commands(.select_display)[0].effects.no_scroll
}

fn test_replace_unicode_counts_return_and_aborted_transaction() {
	data := fixture_data([Selection{ id: 1, start: Point{ column: 1 }, end: Point{ column: 1 } }], [LineInfo{ length: 8 }])
	mut h := harness(FixtureState{ snapshots: [data.clone()] })
	h.vim.normal_replace(arc.new('é🙂'.clone())) or { panic(err) }
	edits := h.commands(.edit)
	assert edits[0].edits[0].start.offset == 1 && edits[0].edits[0].end.offset == 3
	assert edits[0].edits[0].text == 'é🙂'
	mut repeated := harness(FixtureState{ count: u64(3), snapshots: [data.clone()] })
	repeated.vim.normal_replace(arc.new('é'.clone())) or { panic(err) }
	assert repeated.commands(.edit)[0].edits[0].text == 'ééé'
	mut newline := harness(FixtureState{ snapshots: [data] })
	newline.vim.normal_replace(arc.new('\r'.clone())) or { panic(err) }
	assert newline.commands(.edit)[0].edits[0].text == ''
	assert newline.commands(.newline).len == 1
	mut aborted := harness(FixtureState{ count: u64(2), snapshots: [fixture_data([Selection{ start: Point{ column: 7 }, end: Point{ column: 7 } }], [LineInfo{ length: 8 }])] })
	aborted.vim.normal_replace(arc.new('x'.clone())) or { panic(err) }
	assert aborted.commands(.edit).len == 0
	assert aborted.commands(.set_clip).len == 1 && !aborted.commands(.set_clip)[0].flag
	assert aborted.commands(.end_transaction).len == 1 && aborted.commands(.pop_operator).len == 1
}

fn test_join_undo_location_and_temporary_motion() {
	mut joins := harness(FixtureState{ count: u64(4) })
	joins.vim.join_lines_impl(false) or { panic(err) }
	assert joins.commands(.join_lines).len == 3
	mut visual := harness(FixtureState{ count: u64(4) })
	visual.vim.state.mode = .visual
	visual.vim.join_lines_impl(true) or { panic(err) }
	assert visual.commands(.join_lines).len == 1 && visual.vim.state.mode == .normal
	mut undo := harness(FixtureState{ count: u64(3), forced: true })
	undo.vim.dispatch_action(.undo) or { panic(err) }
	assert undo.commands(.undo).len == 3 && !undo.fixture().forced
	mut located := harness(FixtureState{ count: u64(1), snapshots: [SnapshotData{}], location: BufferLocation{ found: true, has_file: true, local: true, absolute_path: '/project/file', display_path: 'file', lines: 8, current_line: 3, dirty: true } })
	located.vim.show_location() or { panic(err) }
	assert located.commands(.set_status_label)[0].text == '/project/file [modified] 8 lines --38%--'
	mut motion := harness(FixtureState{ snapshots: [fixture_data([Selection{ start: Point{ column: 1 }, end: Point{ column: 1 } }], [LineInfo{ length: 7 }])] })
	motion.vim.state.temp_mode = true
	motion.vim.normal_motion(Motion{ kind: .end_of_line, push_to_jump_list: true }, Operator{}, none, false) or { panic(err) }
	clips := motion.commands(.set_clip)
	assert clips.len == 2 && !clips[0].flag && clips[1].flag
	assert motion.vim.state.mode == .insert
	assert motion.commands(.select_display)[0].effects.nav_history
}

fn test_comment_restore_and_helix_selection_rules() {
	selection := Selection{ id: 7, start: Point{ row: 1, column: 2 }, end: Point{ row: 2, column: 1 }, goal: SelectionGoal{ kind: .horizontal_position, start: 5 } }
	mut comment := harness(FixtureState{ snapshots: [fixture_data([selection], [LineInfo{ length: 5 },
		LineInfo{ length: 8 }, LineInfo{ length: 6 }])] })
	comment.vim.state.mode = .visual_line
	comment.vim.toggle_block_comments() or { panic(err) }
	moves := comment.commands(.select_display)
	assert moves.len == 2
	assert moves[0].selections[0].start == Point{ row: 1 }
	assert moves[0].selections[0].end == Point{ row: 2, column: 6 }
	assert moves[1].selections[0].head() == Point{ row: 1, column: 2 }
	assert comment.vim.state.mode == .normal
	mut helix := harness(FixtureState{ snapshots: [fixture_data([selection], [LineInfo{ length: 5 },
		LineInfo{ length: 8 }, LineInfo{ length: 6 }])] })
	helix.vim.dispatch_action(.helix_collapse_selection) or { panic(err) }
	assert helix.commands(.select_display)[0].selections[0].head() == Point{ row: 2 }
	assert helix.commands(.select_display)[0].selections[0].goal.start == 5
	mut deleted := harness(FixtureState{ snapshots: [fixture_data([Selection{ id: 9 }], [LineInfo{ length: 5 }])], original: [AnchorSelection{ id: 9, start: Anchor{ id: 1 }, end: Anchor{ id: 4 }, reversed: true, goal: SelectionGoal{ kind: .horizontal_position, start: 7 } }] })
	deleted.vim.dispatch_action(.helix_delete) or { panic(err) }
	undo_selections := deleted.commands(.modify_undo_selection)[0].undo_selections.clone()
	assert undo_selections[0].id == 9 && undo_selections[0].reversed
	assert undo_selections[0].start.id == 1 && undo_selections[0].end.id == 4 && undo_selections[0].goal.start == 7
}

fn test_undo_last_line_byte_offsets_fallbacks_and_redo_balance() {
	line := LineRange{ start: Point{ row: 3 }, end: Point{ row: 3, column: 8 } }
	old := 'éOLDz'
	new := 'éNEWz'
	edit := undo_line_edit(line, &old, &new) or { panic('missing edit') }
	assert edit.start.point.column == 2 && edit.end.point.column == 7 && edit.text == 'OLD'
	short := 'ab'
	long := 'abc'
	fallback := undo_line_edit(line, &short, &long) or { panic('missing edit') }
	assert fallback.start.point.column == 0 && fallback.text == 'ab'
	mut h := harness(FixtureState{ snapshots: [SnapshotData{ lines: [LineInfo{ length: 6 }], last_change: [
		Anchor{ id: 3 },
		Anchor{ id: 4 },
	] }], texts: [['abcdef'], ['abXdef'], ['abXdef']] })
	h.vim.dispatch_action(.undo_last_line) or { panic(err) }
	assert h.commands(.buffer_undo).len == 2 && h.commands(.buffer_redo).len == 2
	assert h.commands(.text_for_anchor_ranges)[0].anchor_ranges.len == 1
	assert h.commands(.edit)[0].edits[0].text == 'X'
	assert h.vim.state.undo_last_line_tx == ?u64(10)
}

fn test_snapshot_and_native_owners_survive_clones_and_missing_host_errors() {
	mut retained := []Snapshot{}
	{
		original := new_snapshot(SnapshotData{ lines: [LineInfo{ indent_and_comment: '// owned' }] })
		retained << original.clone()
		assert original.data.strong_count() == 2
	}
	assert retained[0].data.strong_count() == 1
	assert retained[0].line(0).indent_and_comment == '// owned'
	mut vim := new_vim(placeholder_editor())
	vim.insert_after() or {
		assert err.msg().contains('connect')
		return
	}
	assert false
}

fn test_indent_visual_count_and_marks() {
	selection := Selection{ id: 7, start: Point{ column: 2 }, end: Point{ row: 1 } }
	mut h := harness(FixtureState{
		snapshots: [fixture_data([selection], [])]
		count: u64(3)
		forced: true
	})
	h.vim.state.mode = .visual_line
	h.vim.dispatch_action(.indent)!
	assert h.fixture().commands.map(it.kind) == [CommandKind.record_current_action, .take_count,
		.take_forced_motion, .store_visual_marks, .begin_transaction, .indent_selection,
		.indent_selection, .indent_selection, .helix_enabled, .select_display, .end_transaction, .switch_mode]
	assert h.commands(.indent_selection).all(it.indent == .inward)
	assert h.commands(.end_transaction)[0].transaction == ?u64(10)
	assert h.commands(.select_display)[0].selections[0].head() == selection.start
	assert h.vim.state.mode == .normal
	assert h.fixture().count == none && !h.fixture().forced
}

fn test_helix_preserves_range_except_autoindent() {
	selection := Selection{ id: 7, end: Point{ row: 1, column: 5 } }
	mut h := harness(FixtureState{ snapshots: [fixture_data([selection], [])], helix: true })
	h.vim.state.mode = .helix_normal
	h.vim.dispatch_action(.indent)!
	h.vim.dispatch_action(.outdent)!
	assert h.commands(.select_display).len == 0
	h.vim.dispatch_action(.auto_indent)!
	assert h.commands(.indent_selection).map(it.indent) == [IndentDirection.inward, .outward, .auto]
	assert h.commands(.select_display).len == 1
	assert h.commands(.select_display)[0].selections[0].is_empty()
	assert h.vim.state.mode == .helix_normal
}

fn test_indent_object_restores_heads_by_id_after_reordering() {
	a := Selection{ id: 3, start: Point{ row: 1 }, end: Point{ row: 2, column: 4 } }
	b := Selection{ id: 5, start: Point{ row: 4 }, end: Point{ row: 6 }, reversed: true }
	mut h := harness(FixtureState{
		snapshots: [fixture_data([a, b], []), fixture_data([b, a], [])]
		operators: [Operator{ kind: .auto_indent }, Operator{ kind: .object, around: true }]
	})
	h.vim.normal_object(Object{ id: 11 }, u64(2), false)!
	assert h.fixture().commands.map(it.kind) == [CommandKind.maybe_pop_operator, .maybe_pop_operator,
		.stop_recording, .begin_transaction, .expand_indent_object, .indent_selection,
		.select_display, .end_transaction, .clear_operator]
	expansions := h.commands(.expand_indent_object)
	assert expansions[0].object.id == 11 && expansions[0].around
	assert expansions[0].count == ?u64(2) && expansions[0].effects.no_scroll
	assert h.commands(.indent_selection)[0].indent == .auto
	restored := h.commands(.select_display)
	assert restored[0].effects.no_scroll
	assert restored[0].selections == [Selection{ id: 5, start: b.start, end: b.start },
		Selection{ id: 3, start: a.end, end: a.end }]
}

fn test_indent_failure_closes_transaction() {
	mut h := harness(FixtureState{ snapshots: [SnapshotData{}], fail_indent: true })
	h.vim.indent_motion(Motion{ kind: .current_line }, none, false, .outward) or {
		assert err.msg() == 'indent failed'
		assert h.commands(.end_transaction).len == 1
		assert h.commands(.select_display).len == 0
		return
	}
	assert false
}
