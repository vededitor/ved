// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/vim/src/helix/paste.rs.
module vimhelixpaste

pub struct HelixPaste {
pub:
	before bool
}

pub struct ClipboardSelection {
pub:
	len            int
	is_entire_line bool
}

pub struct Register {
pub:
	text                 string
	clipboard_selections []ClipboardSelection
}

pub struct Selection {
pub:
	start int
	end   int
}

pub struct Editor {
pub mut:
	text              string
	selections        []Selection
	read_only         bool
	clip_at_line_ends bool = true
	transactions      int
}

pub enum Mode {
	other
	helix_normal
}

pub struct Vim {
pub mut:
	editor              Editor
	selected_register   ?rune
	count               ?int
	mode                Mode
	recorded_actions    int
	stored_visual_marks int
}

// Missing Vim globals are isolated here. Returning a Register transfers its
// owned bytes and clipboard entries to the paste transaction.
pub interface RegisterProvider {
mut:
	read_register(name ?rune) ?Register
}

pub struct UnavailableRegisters {}

pub fn (mut registers UnavailableRegisters) read_register(name ?rune) ?Register {
	return none
}

pub fn replacement_texts(register Register, selection_count int) []string {
	mut replacements := []string{cap: selection_count}
	mut start := 0
	for index in 0 .. selection_count {
		if index < register.clipboard_selections.len {
			selection := register.clipboard_selections[index]
			end := start + selection.len
			assert start >= 0 && end <= register.text.len
			replacements << register.text[start..end]
			start = if selection.is_entire_line { end } else { end + 1 }
		} else if replacements.len > 0 {
			replacements << replacements[replacements.len - 1].clone()
		} else {
			replacements << register.text.clone()
		}
	}
	return replacements
}

struct Edit {
	point int
	order int
	text  string
}

fn right(text &string, offset int) int {
	if offset >= text.len { return text.len }
	mut next := offset + 1
	for next < text.len && ((*text)[next] & 0xc0) == 0x80 { next++ }
	return next
}

fn line_beginning(text &string, offset int) int {
	mut result := offset
	for result > 0 && (*text)[result - 1] != `\n` { result-- }
	return result
}

fn line_end(text &string, offset int) int {
	mut result := offset
	for result < text.len && (*text)[result] != `\n` { result++ }
	return result
}

fn anchor_offset(edits &[]Edit, point int, after bool) int {
	mut offset := point
	for i in 0 .. edits.len {
		if edits[i].point < point || (after && edits[i].point == point) {
			offset += edits[i].text.len
		}
	}
	return offset
}

fn apply_edits(mut editor Editor, mut edits []Edit) {
	edits.sort_with_compare(fn (a &Edit, b &Edit) int {
		if a.point != b.point { return a.point - b.point }
		return a.order - b.order
	})
	mut result := ''.to_owned()
	mut previous := 0
	for i in 0 .. edits.len {
		result += editor.text[previous..edits[i].point]
		result += edits[i].text
		previous = edits[i].point
	}
	result += editor.text[previous..]
	editor.text = result
}

pub fn (mut vim Vim) helix_paste(action &HelixPaste, mut registers RegisterProvider) {
	vim.recorded_actions++
	vim.stored_visual_marks++
	count := vim.count or { 1 }
	vim.count = none
	// TODO: vim paste calls take_forced_motion here, but I don't know what that does
	// (none of the other helix_ methods call it)
	if !vim.editor.read_only {
		vim.editor.transactions++
		vim.editor.clip_at_line_ends = false
		name := vim.selected_register
		vim.selected_register = none
		if register := registers.read_register(name) {
			if register.text.len > 0 {
				replacements := replacement_texts(register, vim.editor.selections.len)
				mut line_mode := false
				for text in replacements { if text.ends_with('\n') { line_mode = true } }
				mut edits := []Edit{}
				mut points := []int{}
				// Clipboard entries zip with selections; the last entry repeats.
				for i in 0 .. vim.editor.selections.len {
					selection := vim.editor.selections[i]
					mut point := selection.end
					// Helix doesn't care about the head/tail of the selection.
					// Pasting before means pasting before the whole selection.
					if line_mode {
						if action.before {
							point = line_beginning(&vim.editor.text, selection.start)
						} else if selection.start == selection.end {
							point = right(&vim.editor.text, line_end(&vim.editor.text, selection.end))
						}
					} else if action.before {
						point = selection.start
					} else if selection.start == selection.end {
						// A cursor on an empty line stays there; other cursors move
						// over the UTF-8 character (or newline) beneath the cursor.
						next := right(&vim.editor.text, selection.end)
						empty_line := selection.end == line_beginning(&vim.editor.text, selection.end) && selection.end < vim.editor.text.len && vim.editor.text[selection.end] == `\n`
						point = if empty_line { selection.end } else { next }
					}
					points << point
					edits << Edit{ point: point, order: i, text: replacements[i].repeat(count) }
				}
				mut selections := []Selection{}
				for point in points {
					selections << Selection{anchor_offset(&edits, point, false), anchor_offset(&edits, point, true)}
				}
				apply_edits(mut vim.editor, mut edits)
				vim.editor.selections = selections
			}
		}
	}
	vim.mode = .helix_normal
}
