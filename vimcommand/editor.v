// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

import math

pub struct Mark implements Owned, IClone {
pub:
	local   bool
	anchors []Anchor
}

pub struct EditRecord {
pub:
	revision u64
	start    int
	end      int
	inserted int
}

pub struct ActiveRowResult {
pub:
	found bool
	row   u32
}

fn missing_active_row_mapping(_ u64, _ u32) !ActiveRowResult {
	return error('missing active-buffer point-to-anchor mapping adapter')
}

pub struct Editor implements Owned {
pub:
	mapping_context    u64
	mapping_owners     []Lease
	active_row_mapping fn (u64, u32) !ActiveRowResult = missing_active_row_mapping
pub mut:
	text                     string
	entity                   []Lease
	selections               []Selection
	marks                    map[string]Mark
	revision                 u64
	edits                    []EditRecord
	available                bool = true
	singleton                bool = true
	active_buffer            bool
	active_buffer_row_offset ?u32
	file_path                string
	file_present             bool
	local_path               string
	line_ending              string = '\n'
	encoding                 string = 'UTF-8'
	has_bom                  bool
	conflict                 bool
	wrap                     bool
	show_line_numbers        bool
	relative_line_numbers    ?bool
	selection_no_scroll      bool
	selection_nav_history    bool = true
	transactions             int
	transaction_open         bool
	last_transaction_id      ?u64
	undo_selections          []Selection
	redo_selections          []Selection
	highlighted              []AnchorRange
}

pub struct Vim implements Owned {
pub mut:
	editor          Editor
	mode            Mode = .normal
	count           ?u32
	forced_motion   bool
	recording       bool
	case_sensitive  bool
	gdefault        bool
	last_command    []string
	running_command []Lease
pub:
	entity            []Lease
	workspace         []Lease
	project           []Lease
	worktree          []Lease
	project_directory []string
	path_separator    string = '/'
	host              Host
}

pub fn new_vim(editor Editor, entity Lease, host Host) Vim {
	$if !ownership ? {
		$compile_error('vimcommand requires V -ownership')
	}
	return Vim{ editor: editor, entity: [entity], host: host }
}

pub fn max_row(editor &Editor) u32 { return u32(editor.text.count('\n')) }

pub fn line_start(editor &Editor, row u32) int {
	if row == 0 { return 0 }
	mut count := u32(0)
	for i, c in editor.text {
		if c == `\n` {
			count++
			if count == row { return i + 1 }
		}
	}
	return editor.text.len
}

pub fn line_len(editor &Editor, row u32) u32 {
	start := line_start(editor, row)
	mut end := start
	for end < editor.text.len && editor.text[end] != `\n` { end++ }
	return u32(end - start)
}

pub fn max_point(editor &Editor) Point {
	row := max_row(editor)
	return Point{ row: row, column: line_len(editor, row) }
}

pub fn clip_point(editor &Editor, point Point, bias Bias) Point {
	if point.row > max_row(editor) { return max_point(editor) }
	row := math.min(point.row, max_row(editor))
	mut col := math.min(point.column, line_len(editor, row))
	start := line_start(editor, row)
	for col > 0 && start + int(col) < editor.text.len && editor.text[start + int(col)] & 0xc0 == 0x80 {
		if bias == .left {
			col--
		} else {
			col++
			if col >= line_len(editor, row) { break }
		}
	}
	return Point{ row: row, column: col }
}

pub fn point_offset(editor &Editor, point Point) int {
	p := clip_point(editor, point, .left)
	return line_start(editor, p.row) + int(p.column)
}

pub fn offset_point(editor &Editor, offset int) Point {
	end := math.max(0, math.min(offset, editor.text.len))
	mut row := u32(0)
	mut start := 0
	for i in 0 .. end {
		if editor.text[i] == `\n` {
			row++
			start = i + 1
		}
	}
	return Point{ row: row, column: u32(end - start) }
}

pub fn anchor_at(editor &Editor, point Point, bias Bias) Anchor {
	return Anchor{ offset: point_offset(editor, point), revision: editor.revision, bias: bias }
}

pub fn resolve_anchor(editor &Editor, anchor Anchor) int {
	mut offset := anchor.offset
	for edit in editor.edits {
		if edit.revision <= anchor.revision { continue }
		if offset < edit.start { continue }
		if offset > edit.end {
			offset += edit.inserted - (edit.end - edit.start)
		} else {
			offset = edit.start + if anchor.bias == .right { edit.inserted } else { 0 }
		}
	}
	return math.max(0, math.min(offset, editor.text.len))
}

pub fn anchor_point(editor &Editor, anchor Anchor) Point {
	return offset_point(editor, resolve_anchor(editor, anchor))
}

pub fn newest_selection(editor &Editor) Selection {
	if editor.selections.len == 0 { return Selection{} }
	mut result := editor.selections[0]
	for selection in editor.selections { if selection.id >= result.id { result = selection } }
	return result
}

fn selection_head(selection Selection) Point {
	return if selection.reversed { selection.start } else { selection.end }
}

fn set_selection(mut editor Editor, point Point, no_scroll bool) {
	editor.selections = [Selection{ start: point, end: point }]
	editor.selection_no_scroll = no_scroll
}

pub fn replace_text(mut editor Editor, range AnchorRange, text &string) {
	start := resolve_anchor(editor, range.start)
	end := math.max(start, resolve_anchor(editor, range.end))
	editor.text = editor.text[..start] + *text + editor.text[end..]
	editor.revision++
	editor.edits << EditRecord{ revision: editor.revision, start: start, end: end, inserted: text.len }
	editor.transactions++
	editor.last_transaction_id = editor.revision
}

pub fn position_buffer_row(position Position, editor &Editor) !u32 {
	target := match position.kind {
		.line {
			mut mapped := ActiveRowResult{}
			if editor.active_buffer {
				mapped = editor.active_row_mapping(editor.mapping_context, if position.row > 0 {
					position.row - 1
				} else {
					u32(0)
				})!
			}
			if mapped.found {
				add_signed(mapped.row, position.offset)
			} else {
				add_signed(position.row, saturating_i32_add(position.offset, -1))
			}
		}
		.mark {
			name := position.name.str()
			if name !in editor.marks { return error('mark ${name} not set') }
			mark := editor.marks[name].clone()
			if !mark.local { return error('mark ${name} not set') }
			if mark.anchors.len == 0 { return error('mark ${name} contains empty anchors') }
			add_signed(anchor_point(editor, mark.anchors[mark.anchors.len - 1]).row, position.offset)
		}
		.last_line { add_signed(max_row(editor), position.offset) }
		.current_line { add_signed(selection_head(newest_selection(editor)).row, position.offset) }
	}
	return math.min(target, max_row(editor))
}

pub fn command_buffer_range(range CommandRange, editor &Editor) !RowRange {
	start := position_buffer_row(range.start, editor)!
	end := if point := range.end { position_buffer_row(point, editor)! } else { start }
	return RowRange{ start: math.min(start, end), end: math.max(start, end) }
}

fn notify_error(vim &Vim, message string) ! {
	if vim.workspace.len == 0 { return }
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .notify, target: vim.workspace[0].id, text: message })!)
}

fn log_error(host &Host, message string) ! {
	discard_reply(host.request(host.context_id, NativeRequest{ kind: .log, text: message, detail: 'error' })!)
}

fn prompt(host &Host, level string, message string, detail string, buttons []string) !NativeReply {
	return host.request(host.context_id, NativeRequest{ kind: .prompt, text: message, detail: detail, options: buttons, paths: [level] })
}

fn palette(vim &Vim, text string) ! {
	if vim.workspace.len == 0 { return }
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .palette, target: vim.workspace[0].id, text: text })!)
}

pub fn prepare_shell_command(mut vim Vim, command &string) string {
	mut out := []rune{}
	for c in command.runes() {
		if c != `%` && c != `!` {
			out << c
			continue
		}
		if out.len > 0 && out[out.len - 1] == `\\` {
			out.delete_last()
			out << c
			continue
		}
		if c == `%` {
			if vim.editor.available && vim.editor.active_buffer && vim.editor.local_path.len > 0 {
				out << vim.editor.local_path.runes()
			}
		} else if vim.last_command.len > 0 {
			out << vim.last_command[0].runes()
		}
	}
	result := out.string()
	vim.last_command = [result.clone()]
	return result
}

pub fn cancel_running_command(mut vim Vim) {
	if vim.running_command.len == 0 { return }
	vim.running_command.clear()
	if vim.editor.available {
		vim.editor.highlighted.clear()
		vim.editor.transactions++
	}
}
