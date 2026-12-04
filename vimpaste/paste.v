// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/vim/src/normal/paste.rs.
module vimpaste

// Pastes text from the specified register at the cursor position.
pub struct Paste {
pub:
	before             bool
	preserve_clipboard bool
}

pub enum Mode {
	normal
	helix_normal
	visual
	visual_line
	visual_block
}

pub enum Bias {
	left
	right
}

pub struct Point {
pub:
	row    int
	column int
}

pub struct Selection {
pub:
	start Point
	end   Point
}

pub struct ClipboardSelection {
pub:
	len               int
	is_entire_line    bool
	first_line_indent int
}

pub struct Register implements IClone {
pub:
	text                 string
	clipboard_selections []ClipboardSelection
}

pub struct TextEdit implements IClone {
pub:
	start int
	end   int
	text  string
}

pub struct Anchor {
pub:
	offset int
	bias   Bias
}

struct CursorTarget {
	anchor       Anchor
	line_mode    bool
	is_multiline bool
}

struct SelectionTarget {
	selection Selection
	preserve  bool
}

// The native display-map boundary is represented by an owned flat snapshot.
// UTF-8 byte columns match Point, but folded/wrapped display mapping must be
// supplied by the editor integration described in the translation record.
pub struct Snapshot {
pub:
	text string
}

// Native object/motion expansion is outside paste.rs. The typed hooks default
// to an explicit missing-adapter error rather than silently changing a range.
pub type ObjectExpansion = fn (snapshot &Snapshot, selection Selection, around bool) Selection
pub type MotionExpansion = fn (snapshot &Snapshot, selection Selection, times ?int, forced bool) Selection

// These synchronous boundaries replace VimGlobals.read_register and
// Vim.copy_selections_content. The reader sees the editor at the source call
// site; the copy adapter sees the original text and selections before editing.
// Returned registers are owned snapshots, so a subsequent visual copy may
// replace the source register without changing the text being pasted.
pub type RegisterReader = fn (vim &Vim, selected ?rune, mut editor Editor) ?Register
pub type SelectionCopier = fn (mut vim Vim, mut editor Editor, mode Mode)

pub struct Object {
pub:
	expand_selection ObjectExpansion = missing_object_expansion
}

pub struct Motion {
pub:
	expand_selection MotionExpansion = missing_motion_expansion
}

fn missing_object_expansion(snapshot &Snapshot, selection Selection, around bool) Selection {
	panic('vimpaste: install the sibling Object.expand_selection adapter')
}

fn missing_motion_expansion(snapshot &Snapshot, selection Selection, times ?int, forced bool) Selection {
	panic('vimpaste: install the sibling Motion.expand_selection adapter')
}

// Editor boundary with executable flat-buffer editing. Native transaction and
// block-indentation calls are retained as typed requests. Clipboard effects are
// executed synchronously through SelectionCopier before the buffer is changed.
pub struct Editor {
pub mut:
	text                    string
	selections              []Selection
	read_only               bool
	clip_at_line_ends       bool = true
	auto_indent_on_paste    bool
	block_indent_requested  bool
	original_indent_columns []?int
	applied_edits           []TextEdit
	transactions            int
	no_scroll_changes       int
}

pub struct Vim {
pub mut:
	mode               Mode = .normal
	temp_mode          bool
	helix_mode         bool
	selected_register  ?rune
	count              ?int
	forced_motion      bool
	registers          map[rune]Register
	register_reader    RegisterReader  = read_memory_register
	selection_copier   SelectionCopier = missing_selection_copier
	status_label       string
	start_marks        []Anchor
	end_marks          []Anchor
	recorded_actions   int
	visual_mark_stores int
	recording_stopped  bool
	mode_switches      int
}

// Mutable receivers preserve Rust's exclusive &mut borrows. Register copies
// are independent owners; all snapshots and emitted edit arrays own their data.
pub fn (mut self Vim) paste(action &Paste, mut editor Editor) {
	self.recorded_actions++
	self.visual_mark_stores++
	count := self.count or { 1 }
	self.count = none
	self.forced_motion = false
	self.paste_in_editor(action, count, mut editor)
	self.mode = if self.helix_mode { Mode.helix_normal } else { Mode.normal }
	self.mode_switches++
}

fn (mut self Vim) paste_in_editor(action &Paste, count int, mut editor Editor) {
	if editor.read_only { return }
	editor.transactions++
	editor.clip_at_line_ends = false
	selected_register := self.selected_register
	self.selected_register = none
	register := self.read_register(selected_register, mut editor) or { return }
	mut clipboard_selections := []ClipboardSelection{}
	if register.clipboard_selections.len > 1 && self.mode != .visual_line {
		clipboard_selections = register.clipboard_selections.clone()
	}
	if !action.preserve_clipboard && is_visual(self.mode) {
		copy_selections := self.selection_copier
		mode := self.mode
		copy_selections(mut self, mut editor, mode)
	}
	snapshot := Snapshot{ text: editor.text.clone() }
	current_selections := editor.selections.clone()
	if current_selections.len == 0 { return }
	// Vim block-register pastes extend onto subsequent rows even without cursors.
	mut selections_to_process := []SelectionTarget{}
	for selection in current_selections {
		selections_to_process << SelectionTarget{ selection: selection, preserve: true }
	}
	if clipboard_selections.len > 0 {
		mut left := current_selections[0].start.column
		for selection in current_selections {
			left = min_int(left, min_int(selection.start.column, selection.end.column))
		}
		mut row := current_selections[current_selections.len - 1].end.row + 1
		for selections_to_process.len < clipboard_selections.len {
			cursor := snapshot.clip_point(Point{ row: row, column: left })
			selections_to_process << SelectionTarget{ selection: Selection{ start: cursor, end: cursor } }
			row++
		}
	}
	first_selection_indent_column := if clipboard_selections.len > 0 {
		?int(clipboard_selections[0].first_line_indent)
	} else {
		?int(none)
	}
	before := action.before || self.mode == .visual_line
	mut edits := []TextEdit{}
	mut new_selections := []CursorTarget{}
	mut original_indent_columns := []?int{}
	mut start_offset := 0
	mut mark_start_adjustments := []int{}
	for index in 0 .. selections_to_process.len {
		target := selections_to_process[index]
		selection := target.selection
		mut to_insert := ''.to_owned()
		mut original_indent_column := first_selection_indent_column
		if clipboard_selections.len > 0 {
			if index < clipboard_selections.len {
				clipboard_selection := clipboard_selections[index]
				end_offset := start_offset + clipboard_selection.len
				to_insert = register.text[start_offset..end_offset]
				start_offset = if clipboard_selection.is_entire_line {
					end_offset
				} else {
					end_offset + 1
				}
				original_indent_column = clipboard_selection.first_line_indent
			}
		} else {
			to_insert = register.text.clone()
		}
		to_insert = to_insert.replace('\r\n', '\n').replace('\r', '\n')
		line_mode := to_insert.ends_with('\n')
		is_multiline := to_insert.contains('\n')
		empty := selection.start == selection.end
		if line_mode && !before {
			if empty {
				to_insert = '\n' + to_insert[..to_insert.len - 1]
			} else {
				to_insert = '\n' + to_insert
			}
			mark_start_adjustments << 1
		} else if line_mode && self.mode == .visual_line {
			to_insert = to_insert[..to_insert.len - 1]
			mark_start_adjustments << 0
		} else {
			mark_start_adjustments << 0
		}
		mut display_start := selection.start
		mut display_end := selection.end
		if !empty {
			// A VISUAL LINE selection ending at column zero includes the newline.
			// Move left so replacing it does not join the following line.
			if self.mode == .visual_line && selection.end.column == 0 {
				display_end = snapshot.left(selection.end)
			}
		} else {
			if line_mode {
				display_start = if before {
					Point{ row: selection.start.row }
				} else {
					Point{ row: selection.start.row, column: snapshot.line_len(selection.start.row) }
				}
			} else if !before {
				display_start = snapshot.saturating_right(selection.start)
			}
			display_end = display_start
		}
		start := snapshot.point_to_offset(display_start)
		end := snapshot.point_to_offset(display_end)
		anchor := if is_multiline || self.mode == .visual_line {
			Anchor{ offset: start, bias: .left }
		} else {
			Anchor{ offset: end, bias: .right }
		}
		if target.preserve {
			new_selections << CursorTarget{ anchor: anchor, line_mode: line_mode, is_multiline: is_multiline }
		}
		edits << TextEdit{ start: start, end: end, text: to_insert.repeat(count) }
		original_indent_columns << original_indent_column
	}
	// anchor_before(start) remains before inserted text for the '[' mark.
	mut mark_start_anchors := []Anchor{}
	mut paste_text_last_character_offsets := []int{}
	for edit in edits {
		mark_start_anchors << Anchor{ offset: edit.start, bias: .left }
		mut end := edit.text.len
		if end > 0 && edit.text[end - 1] == u8(10) { end-- }
		paste_text_last_character_offsets << if end == 0 {
			0
		} else {
			previous_boundary(&edit.text, end)
		}
	}
	editor.apply_edits(edits, original_indent_columns, editor.auto_indent_on_paste)
	// Set '[' and ']' marks to the pasted range after resolving old anchors.
	mut start_marks := []Anchor{}
	mut end_marks := []Anchor{}
	for index, anchor in mark_start_anchors {
		start := editor.resolve_anchor(anchor)
		start_marks << Anchor{ offset: start + mark_start_adjustments[index], bias: .left }
		end_marks << Anchor{ offset: start + paste_text_last_character_offsets[index], bias: .right }
	}
	self.start_marks = start_marks
	self.end_marks = end_marks
	// Linewise pastes land at the first nonblank on the inserted line.
	// Characterwise pastes land on the last character, or the first for multiline.
	after := Snapshot{ text: editor.text.clone() }
	mut cursors := []Selection{}
	for target in new_selections {
		mut cursor := after.offset_to_point(editor.resolve_anchor(target.anchor))
		if target.line_mode {
			if !before {
				cursor = after.clip_point(Point{ row: cursor.row + 1, column: cursor.column })
			}
			cursor = after.indented_line_beginning(cursor)
		} else if !target.is_multiline && !self.temp_mode {
			cursor = after.saturating_left(cursor)
		}
		cursors << Selection{ start: cursor, end: cursor }
		if self.mode == .visual_block { break }
	}
	editor.selections = cursors
}

pub fn (mut self Vim) replace_with_register_object(object Object, around bool, mut editor Editor) {
	self.recording_stopped = true
	selected_register := self.selected_register
	self.selected_register = none
	editor.transactions++
	editor.clip_at_line_ends = false
	snapshot := Snapshot{ text: editor.text.clone() }
	mut expanded := []Selection{}
	for selection in editor.selections {
		expanded << object.expand_selection(&snapshot, selection, around)
	}
	editor.selections = expanded
	editor.no_scroll_changes++
	register := self.read_register(selected_register, mut editor) or { return }
	editor.insert(&register.text)
	editor.clip_at_line_ends = true
	editor.collapse_to_start()
}

pub fn (mut self Vim) replace_with_register_motion(motion Motion, times ?int, forced_motion bool, mut editor Editor) {
	self.recording_stopped = true
	selected_register := self.selected_register
	self.selected_register = none
	editor.transactions++
	editor.clip_at_line_ends = false
	snapshot := Snapshot{ text: editor.text.clone() }
	mut expanded := []Selection{}
	for selection in editor.selections {
		expanded << motion.expand_selection(&snapshot, selection, times, forced_motion)
	}
	editor.selections = expanded
	editor.no_scroll_changes++
	register := self.read_register(selected_register, mut editor) or { return }
	editor.insert(&register.text)
	editor.clip_at_line_ends = true
	editor.collapse_to_start()
}

fn (mut self Vim) read_register(selected ?rune, mut editor Editor) ?Register {
	read := self.register_reader
	if register := read(self, selected, mut editor) {
		if register.text.len > 0 { return register }
	}
	key := selected or { rune(34) }
	self.status_label = 'Nothing in register ' + key.str()
	return none
}

// The standalone adapter reads the explicitly supplied in-memory registers.
// Native integration installs RegisterReader for system/primary clipboards,
// filename registers and VimGlobals settings instead of precomputing them.
fn read_memory_register(vim &Vim, selected ?rune, mut editor Editor) ?Register {
	key := selected or { rune(34) }
	if register := vim.registers[key] { return register.clone() }
	return none
}

fn missing_selection_copier(mut vim Vim, mut editor Editor, mode Mode) {
	panic('vimpaste: install the sibling Vim.copy_selections_content adapter before visual paste')
}

fn is_visual(mode Mode) bool {
	return mode == .visual || mode == .visual_line || mode == .visual_block
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn previous_boundary(text &string, end int) int {
	mut offset := end - 1
	for offset > 0 && ((*text)[offset] & u8(0xc0)) == u8(0x80) { offset-- }
	return offset
}
