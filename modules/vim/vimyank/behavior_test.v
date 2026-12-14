// vtest vflags: -ownership
module vimyank

import modules.editor.editorclipboard
import json2
import modules.vim.vimchange as vc
import modules.vim.vimstate

struct Fixture {
mut:
	missing bool
	kind ?vc.MotionKind
	items []vc.Selection
	ranges []editorclipboard.Range
	events []string
	starts []vimstate.Anchor
	ends []vimstate.Anchor
	highlights []vimstate.AnchorRange
	delay u64
}

fn (mut f Fixture) available() bool { return !f.missing }
fn (mut f Fixture) begin_transaction() { f.events << 'begin' }
fn (mut f Fixture) end_transaction() { f.events << 'end' }
fn (mut f Fixture) exit_temporary_normal() { f.events << 'exit' }
fn (mut f Fixture) set_clip_at_line_ends(enabled bool) { assert !enabled }
fn (mut f Fixture) text_layout_details() vc.TextLayoutDetails {
	f.events << 'layout'
	return vc.TextLayoutDetails{ native_payload: [u8(7)] }
}
fn (mut f Fixture) selections() []vc.Selection { return f.items.clone() }
fn (mut f Fixture) change_selections(items []vc.Selection, effects vc.SelectionEffects) {
	assert effects == .no_scroll
	f.events << 'change'
	f.items = items.reverse()
}
fn (mut f Fixture) expand_motion(_ &vc.Motion, mut item vc.Selection, times ?u64, details &vc.TextLayoutDetails, forced bool) ?vc.MotionKind {
	assert times == ?u64(2) && forced && details.native_payload == [u8(7)]
	item.start.column = 0
	item.end.column = 3
	item.goal = vc.SelectionGoal{kind: .horizontal, horizontal: 99}
	return f.kind
}
fn (mut _ Fixture) expand_object(_ &vc.Object, mut item vc.Selection, around bool, times ?u64) {
	assert around && times == ?u64(3)
	item.start.column = 1
	item.end.column = 3
	item.goal = vc.SelectionGoal{kind: .horizontal, horizontal: 5}
}
fn (mut _ Fixture) target_visual_mode(_ &vc.Object, mode vc.Mode, around bool) vc.Mode {
	assert mode == .normal && around
	return .visual_line
}
fn (mut f Fixture) adjusted_ranges() []editorclipboard.Range { return f.ranges.clone() }
fn (mut _ Fixture) anchor(offset int, bias vc.Bias) vimstate.Anchor {
	return vimstate.Anchor{token: u64(2 * offset + int(bias))}
}
fn (mut f Fixture) set_mark(name string, anchors []vimstate.Anchor) {
	if name == '[' {
		f.starts = anchors
	} else {
		assert name == ']'
		f.ends = anchors
	}
}
fn (mut _ Fixture) register_host() vimstate.Host {
	return vimstate.Host{
		lowercase_first: fn (name rune) rune { return name }
		clipboard_setting: fn () vimstate.UseSystemClipboard { return .never }
		read_clipboard: fn () []vimstate.ClipboardItem { return [] }
	}
}
fn (mut f Fixture) highlight_yank(ranges []vimstate.AnchorRange) { f.highlights = ranges }
fn (mut f Fixture) clear_yank_after(ms u64) { f.delay = ms }

fn test_linewise_register_metadata_marks_and_highlight() {
	mut buffer := editorclipboard.new_editor('  é\nxyz'.to_owned(), [])
	buffer.project_available = true
	buffer.file_path = '/example.v'
	mut f := Fixture{ ranges: [editorclipboard.Range{2, 4}, editorclipboard.Range{5, 8}] }
	mut globals := vimstate.VimGlobals{}
	mut vim := Vim{ selected_register: `x`, highlight_duration_ms: 150 }
	vim.yank_selections_content(.linewise, &buffer, mut globals, mut f)
	assert vim.selected_register == none
	assert globals.registers[1].name == `x`
	reg := &globals.registers[1].value
	assert reg.text.get().value == 'é\n\nxyz\n'
	assert reg.clipboard_selections.present && reg.clipboard_selections.selections.len == 2
	first := json2.decode[editorclipboard.ClipboardSelection](reg.clipboard_selections.selections[0].encoded_json)!
	second := json2.decode[editorclipboard.ClipboardSelection](reg.clipboard_selections.selections[1].encoded_json)!
	assert first.len == 3 && second.len == 4
	assert !first.is_entire_line && first.first_line_indent == 2
	assert first.file_path? == '/example.v'
	assert f.starts[0].token == 4 && f.ends[1].token == 17
	assert f.highlights[0].start.token == 5 && f.highlights[1].end.token == 16
	assert f.delay == 150
}

fn test_copy_does_not_yank_or_highlight() {
	buffer := editorclipboard.new_editor('abc'.to_owned(), [])
	mut f := Fixture{ ranges: [editorclipboard.Range{0, 2}] }
	mut globals := vimstate.VimGlobals{}
	mut vim := Vim{highlight_duration_ms: 200}
	vim.copy_selections_content(.exclusive, &buffer, mut globals, mut f)
	assert globals.registers[1].name == `-`
	assert globals.registers[1].value.text.get().value == 'ab'
	assert f.highlights.len == 0 && f.delay == 0
}

fn test_motion_restores_by_id_after_reordering() {
	buffer := editorclipboard.new_editor('abc'.to_owned(), [])
	for kind in [vc.MotionKind.exclusive, .inclusive, .linewise] {
		mut f := Fixture{
			kind: kind
			items: [
				vc.Selection{ id: 9, start: vc.DisplayPoint{0, 1}, end: vc.DisplayPoint{0, 2}, reversed: true, goal: vc.SelectionGoal{ horizontal: 7 } },
				vc.Selection{ id: 4, end: vc.DisplayPoint{0, 2}, goal: vc.SelectionGoal{ horizontal: 8 } },
			]
			ranges: [editorclipboard.Range{0, 3}]
		}
		mut globals := vimstate.VimGlobals{}
		mut vim := Vim{}
		vim.yank_motion(vc.Motion{}, u64(2), true, &buffer, mut globals, mut f)
		assert f.events == ['layout', 'begin', 'change', 'change', 'end', 'exit']
		for i, item in f.items {
			assert !item.reversed && item.start == item.end
			assert item.start.column == if kind == .exclusive { 0 } else { i + 1 }
			assert item.goal.horizontal == if kind == .exclusive { 99 } else { i + 7 }
		}
		assert globals.registers[1].name == `0`
		assert f.highlights.len == 0
	}
}

fn test_object_collapses_to_expanded_start() {
	buffer := editorclipboard.new_editor('abc'.to_owned(), [])
	mut f := Fixture{ items: [vc.Selection{}], ranges: [editorclipboard.Range{1, 3}] }
	mut globals := vimstate.VimGlobals{}
	mut vim := Vim{}
	vim.yank_object(vc.Object{}, true, u64(3), &buffer, mut globals, mut f)
	assert f.events == ['begin', 'change', 'change', 'end', 'exit']
	assert f.items[0].head().column == 1 && f.items[0].goal.horizontal == 5
	assert globals.registers[1].value.text.get().value == 'bc\n'
}

fn test_failed_motion_and_missing_editor_leave_temporary_normal() {
	buffer := editorclipboard.new_editor('abc'.to_owned(), [])
	mut f := Fixture{ items: [vc.Selection{}] }
	mut globals := vimstate.VimGlobals{}
	mut vim := Vim{selected_register: `x`}
	vim.yank_motion(vc.Motion{}, u64(2), true, &buffer, mut globals, mut f)
	assert f.events == ['layout', 'begin', 'change', 'end', 'exit']
	f.missing = true
	vim.yank_object(vc.Object{}, false, none, &buffer, mut globals, mut f)
	assert f.events.len == 6 && f.events.last() == 'exit'
	assert globals.registers.len == 0 && vim.selected_register? == `x`
}
