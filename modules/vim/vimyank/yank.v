// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/vim/src/normal/yank.rs.
module vimyank

import modules.editor.editorclipboard
import json2
import strings
import modules.vim.vimchange as vc
import modules.vim.vimstate

pub struct Vim implements Owned {
pub mut:
	mode vc.Mode
	selected_register ?rune
	highlight_duration_ms u64
}

// The editor projects adjusted selections to byte offsets in the supplied
// buffer snapshot. It owns the display map, live anchors and UI timer.
pub interface Editor {
mut:
	available() bool
	text_layout_details() vc.TextLayoutDetails
	begin_transaction()
	end_transaction()
	set_clip_at_line_ends(enabled bool)
	selections() []vc.Selection
	change_selections(selections []vc.Selection, effects vc.SelectionEffects)
	expand_motion(motion &vc.Motion, mut selection vc.Selection, times ?u64, details &vc.TextLayoutDetails, forced bool) ?vc.MotionKind
	expand_object(object &vc.Object, mut selection vc.Selection, around bool, times ?u64)
	target_visual_mode(object &vc.Object, mode vc.Mode, around bool) vc.Mode
	adjusted_ranges() []editorclipboard.Range
	anchor(offset int, bias vc.Bias) vimstate.Anchor
	set_mark(name string, anchors []vimstate.Anchor)
	register_host() vimstate.Host
	highlight_yank(ranges []vimstate.AnchorRange)
	clear_yank_after(duration_ms u64)
	exit_temporary_normal()
}

struct Position implements IClone {
	point vc.DisplayPoint
	goal vc.SelectionGoal
}

fn restore(positions &map[u64]Position, mut editor Editor) {
	mut selections := editor.selections()
	for mut selection in selections {
		position := positions[selection.id] or { panic('unknown selection after yank') }
		selection.collapse_to(position.point, position.goal.clone())
	}
	editor.change_selections(selections, .no_scroll)
}

pub fn (mut vim Vim) yank_motion(motion vc.Motion, times ?u64, forced bool, buffer &editorclipboard.Editor, mut globals vimstate.VimGlobals, mut editor Editor) {
	defer { editor.exit_temporary_normal() }
	if !editor.available() { return }
	details := editor.text_layout_details()
	editor.begin_transaction()
	defer { editor.end_transaction() }
	editor.set_clip_at_line_ends(false)
	mut positions := map[u64]Position{}
	mut kind := ?vc.MotionKind(none)
	mut selections := editor.selections()
	for mut selection in selections {
		original := Position{selection.head(), selection.goal.clone()}
		kind = editor.expand_motion(&motion, mut selection, times, &details, forced)
		if kind == ?vc.MotionKind(.exclusive) {
			positions[selection.id] = Position{selection.start, selection.goal.clone()}
		} else {
			positions[selection.id] = original
		}
	}
	editor.change_selections(selections, .no_scroll)
	if kind == none { return }
	vim.yank_selections_content(kind, buffer, mut globals, mut editor)
	restore(&positions, mut editor)
}

pub fn (mut vim Vim) yank_object(object vc.Object, around bool, times ?u64, buffer &editorclipboard.Editor, mut globals vimstate.VimGlobals, mut editor Editor) {
	defer { editor.exit_temporary_normal() }
	if !editor.available() { return }
	editor.begin_transaction()
	defer { editor.end_transaction() }
	editor.set_clip_at_line_ends(false)
	mut positions := map[u64]Position{}
	mut selections := editor.selections()
	for mut selection in selections {
		editor.expand_object(&object, mut selection, around, times)
		positions[selection.id] = Position{selection.start, selection.goal.clone()}
	}
	editor.change_selections(selections, .no_scroll)
	mut kind := vc.MotionKind.exclusive
	if editor.target_visual_mode(&object, vim.mode, around) == .visual_line {
		kind = .linewise
	}
	vim.yank_selections_content(kind, buffer, mut globals, mut editor)
	restore(&positions, mut editor)
}

pub fn (mut vim Vim) yank_selections_content(kind vc.MotionKind, buffer &editorclipboard.Editor, mut globals vimstate.VimGlobals, mut editor Editor) {
	ranges := editor.adjusted_ranges()
	vim.copy_ranges(kind, true, &ranges, buffer, mut globals, mut editor)
}

pub fn (mut vim Vim) copy_selections_content(kind vc.MotionKind, buffer &editorclipboard.Editor, mut globals vimstate.VimGlobals, mut editor Editor) {
	ranges := editor.adjusted_ranges()
	vim.copy_ranges(kind, false, &ranges, buffer, mut globals, mut editor)
}

pub fn (mut vim Vim) copy_ranges(kind vc.MotionKind, is_yank bool, ranges &[]editorclipboard.Range, buffer &editorclipboard.Editor, mut globals vimstate.VimGlobals, mut editor Editor) {
	mut starts := []vimstate.Anchor{cap: ranges.len}
	mut ends := []vimstate.Anchor{cap: ranges.len}
	for span in ranges {
		starts << editor.anchor(span.start, .left)
		ends << editor.anchor(span.end, .right)
	}
	editor.set_mark('[', starts)
	editor.set_mark(']', ends)

	mut text := strings.new_builder(0)
	mut metadata := []vimstate.ClipboardSelection{cap: ranges.len}
	mut highlights := []vimstate.AnchorRange{cap: ranges.len}
	for i, span in ranges {
		if i > 0 { text.write_u8(`\n`) }
		before := text.len
		highlights << vimstate.AnchorRange{editor.anchor(span.start, .right), editor.anchor(span.end, .left)}
		text.write_string(buffer.text[span.start..span.end])
		if kind == .linewise { text.write_u8(`\n`) }
		entry := editorclipboard.for_buffer(text.len - before, false, *span, buffer)
		metadata << vimstate.ClipboardSelection{ encoded_json: json2.encode(entry) }
	}
	selected := vim.selected_register
	vim.selected_register = none
	host := editor.register_host()
	globals.write_registers(vimstate.Register{
		text: vimstate.text_owner(text.str())
		clipboard_selections: vimstate.ClipboardMetadata{ present: true, selections: metadata }
	}, selected, is_yank, vimstate.MotionKind{ linewise: kind == .linewise }, &host)
	if !is_yank || vim.highlight_duration_ms == 0 { return }
	editor.highlight_yank(highlights)
	editor.clear_yank_after(vim.highlight_duration_ms)
}
