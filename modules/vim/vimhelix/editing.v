// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import modules.vim.vimmotion as motion

pub fn helix_yank(mut vim Vim) ! {
	if vim.editor.available { yank_editor_selections(mut vim)! }
	// Yanking returns to Helix normal mode even when the editor is absent.
	switch_mode(mut vim, .helix_normal, true)
}

fn yank_editor_selections(mut vim Vim) ! {
	mut has_selection := false
	for selection in vim.editor.selections {
		if selection.start != selection.end {
			has_selection = true
			break
		}
	}
	if !has_selection {
		// With cursors only, temporarily include the current character.
		mut expanded := []Selection{cap: vim.editor.selections.len}
		for original in vim.editor.selections {
			mut selection := original
			head := selection_head(&selection)
			set_head_tail(mut selection, saturating_right(&vim.editor.snapshot, head), head, motion.SelectionGoal{})
			expanded << selection
		}
		replace_selections(mut vim.editor, expanded, false)
	}
	discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{ kind: .yank, selections: vim.editor.selections.clone(), motion_kind: .exclusive })!)
	if !has_selection {
		mut collapsed := []Selection{cap: vim.editor.selections.len}
		for original in vim.editor.selections {
			mut selection := original
			collapse_to(mut selection, selection.start, motion.SelectionGoal{})
			collapsed << selection
		}
		replace_selections(mut vim.editor, collapsed, false)
	}
}

pub fn helix_insert(mut vim Vim) {
	vim.recording = true
	if vim.editor.available {
		mut collapsed := []Selection{cap: vim.editor.selections.len}
		for original in vim.editor.selections {
			mut selection := original
			// Empty cursors retain their original goal; ranges collapse to start.
			if selection.start != selection.end {
				collapse_to(mut selection, selection.start, motion.SelectionGoal{})
			}
			collapsed << selection
		}
		replace_selections(mut vim.editor, collapsed, false)
	}
	switch_mode(mut vim, .insert, false)
}

pub fn helix_append(mut vim Vim) {
	vim.recording = true
	switch_mode(mut vim, .insert, false)
	if !vim.editor.available { return }
	before := selection_anchor_ranges(&vim.editor, true)
	mut collapsed := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		point := if selection.start == selection.end {
			motion.right(&vim.editor.snapshot, selection_head(&selection), 1)
		} else {
			selection.end
		}
		collapse_to(mut selection, point, motion.SelectionGoal{})
		collapsed << selection
	}
	replace_selections(mut vim.editor, collapsed, false)
	after := selection_anchor_ranges(&vim.editor, false)
	vim.append_state = [HelixAppendState{ selections_before_append: before, cursors_after_append: after }]
}

// Selecting a whole line ends at column zero of the following row. Move left
// before finding its line end so shift-A inserts on the selected cursor line.
pub fn helix_insert_end_of_line(mut vim Vim) {
	vim.recording = true
	switch_mode(mut vim, .insert, false)
	if !vim.editor.available { return }
	mut collapsed := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		cursor := cursor_start(&vim.editor.snapshot, &selection)
		collapse_to(mut selection, motion.next_line_end(&vim.editor.snapshot, cursor, 1), motion.SelectionGoal{})
		collapsed << selection
	}
	replace_selections(mut vim.editor, collapsed, false)
}

pub fn helix_replace_with_yanked(mut vim Vim) ! {
	vim.recorded_actions++
	if vim.editor.available { replace_with_register(mut vim)! }
	switch_mode(mut vim, .helix_normal, true)
}

fn replace_with_register(mut vim Vim) ! {
	if vim.editor.read_only { return }
	selected := vim.selected_register
	vim.selected_register = none
	reply := vim.host.command(vim.host.context_id, NativeCommand{ kind: .read_register, selected_register: selected })!
	mut registers := reply.registers.clone()
	if registers.len == 0 { return }
	clipboard := registers.pop()
	if clipboard.text.len == 0 { return }
	vim.editor.transaction_count++
	set_clip_at_line_ends(mut vim.editor, false)
	replacements := replacement_texts(clipboard, vim.editor.selections.len)!
	mut edits := []TextEdit{cap: vim.editor.selections.len}
	mut anchors := []motion.Anchor{cap: vim.editor.selections.len}
	mut lengths := []int{cap: vim.editor.selections.len}
	for index, selection in vim.editor.selections {
		if index >= replacements.len { break }
		text := normalize_line_endings(&replacements[index])
		start := vim.editor.snapshot.to_offset(selection.start, .left)
		end_point := if selection.start == selection.end {
			saturating_right(&vim.editor.snapshot, selection.end)
		} else {
			selection.end
		}
		end := vim.editor.snapshot.to_offset(end_point, .left)
		anchors << make_anchor(&vim.editor, start, .left)
		lengths << text.len
		edits << TextEdit{ range: motion.OffsetRange{ start: start, end: end }, text: text }
	}
	resolved := commit_edits(mut vim.editor, edits, anchors)!
	if resolved.len != lengths.len {
		return error('Editor adapter returned the wrong number of anchor resolutions')
	}
	mut selections := []Selection{cap: resolved.len}
	for index, start in resolved {
		selections << Selection{ id: u64(index), start: vim.editor.snapshot.from_offset(start), end: vim.editor.snapshot.from_offset(start + lengths[index]) }
	}
	replace_selection_ranges(mut vim.editor, selections, false)
}

struct ReplacementSelection {
	length   int
	empty    bool
	reversed bool
	id       u64
}

pub fn helix_replace(mut vim Vim, text &string) ! {
	if vim.editor.available { replace_characters(mut vim.editor, text)! }
	switch_mode(mut vim, .helix_normal, true)
}

fn replace_characters(mut editor Editor, text &string) ! {
	editor.transaction_count++
	mut edits := []TextEdit{}
	mut anchors := []motion.Anchor{}
	mut info := []ReplacementSelection{}
	for selection in editor.selections {
		empty := selection.start == selection.end
		end_point := if empty {
			saturating_right(&editor.snapshot, selection.start)
		} else {
			selection.end
		}
		range := motion.OffsetRange{ start: editor.snapshot.to_offset(selection.start, .left), end: editor.snapshot.to_offset(end_point, .left) }
		// The external snapshot owns Unicode grapheme segmentation. This is a
		// grapheme count, never a byte count or a scalar-character approximation.
		count := editor.adapters.grapheme_count(editor.adapters.context_id, &editor.snapshot, range)!
		anchors << make_anchor(&editor, range.start, .left)
		mut length := 0
		if range.start != range.end {
			repeated := text.repeat(count)
			normalized := normalize_line_endings(&repeated)
			length = normalized.len
			edits << TextEdit{ range: range, text: normalized }
		}
		info << ReplacementSelection{ length: length, empty: empty, reversed: selection.reversed, id: selection.id }
	}
	resolved := commit_edits(mut editor, edits, anchors)!
	if resolved.len != info.len {
		return error('Editor adapter returned the wrong number of anchor resolutions')
	}
	mut restored := []Selection{cap: info.len}
	// Restore direction for ranges; an originally empty cursor stays collapsed.
	for index, original in info {
		start := editor.snapshot.from_offset(resolved[index])
		end := if original.empty {
			start
		} else {
			editor.snapshot.from_offset(resolved[index] + original.length)
		}
		restored << Selection{ id: original.id, start: start, end: end, reversed: !original.empty && original.reversed }
	}
	replace_selection_ranges(mut editor, restored, true)
}

pub fn helix_goto_last_modification(mut vim Vim) ! {
	discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{ kind: .jump_mark, mark: '.', line: false, record_jump: false })!)
}

pub fn helix_goto_line(mut vim Vim) {
	if count := take_count(mut vim) {
		helix_move_cursor(mut vim, motion.Motion{ kind: .start_of_document }, count)
	}
}

pub fn helix_select_lines(mut vim Vim) {
	count := count_or_one(take_count(mut vim))
	if !vim.editor.available { return }
	maximum := vim.editor.snapshot.raw_max_point()
	mut result := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		start := vim.editor.snapshot.to_buffer(selection.start)
		end := vim.editor.snapshot.to_buffer(selection.end)
		line_start := vim.editor.snapshot.raw_offset(motion.Point{ row: start.row })
		first := vim.editor.snapshot.char_at(line_start)
		extra := if first == ?rune(`\n`) && selection.start == selection.end { 1 } else { 0 }
		end_row := end.row + count + extra
		selection.start = vim.editor.snapshot.from_buffer(motion.Point{ row: start.row })
		selection.end = vim.editor.snapshot.from_buffer(if end_row > maximum.row {
			maximum
		} else {
			motion.Point{ row: end_row }
		})
		selection.reversed = false
		result << selection
	}
	replace_selections(mut vim.editor, result, false)
}

pub fn helix_keep_newest_selection(mut vim Vim) {
	if !vim.editor.available { return }
	newest := newest_selection(&vim.editor)
	replace_selections(mut vim.editor, [newest], false)
}

pub fn helix_trim_selections(mut vim Vim) {
	_ = take_count(mut vim)
	vim.forced_motion = false
	if !vim.editor.available { return }
	mut trimmed := []Selection{}
	for original in vim.editor.selections {
		if original.start == original.end { continue }
		start := vim.editor.snapshot.to_offset(original.start, .left)
		end := vim.editor.snapshot.to_offset(original.end, .left)
		mut first := vim.editor.snapshot.char_index(start)
		last := vim.editor.snapshot.char_index(end)
		for first < last && motion.unicode_whitespace(vim.editor.snapshot.characters[first].value) {
			first++
		}
		if first == last { continue }
		mut final := last - 1
		for final >= first && motion.unicode_whitespace(vim.editor.snapshot.characters[final].value) {
			final--
		}
		mut selection := original
		selection.start = vim.editor.snapshot.from_offset(vim.editor.snapshot.characters[first].offset)
		selection.end = vim.editor.snapshot.from_offset(vim.editor.snapshot.characters[final].offset + vim.editor.snapshot.characters[final].len)
		trimmed << selection
	}
	if trimmed.len > 0 {
		replace_selections(mut vim.editor, trimmed, false)
		return
	}
	// All cursors/whitespace: collapse the newest selection at its Helix cursor.
	mut newest := newest_selection(&vim.editor)
	head := vim.editor.snapshot.to_offset(selection_head(&newest), .left)
	mut cursor := head
	if !newest.reversed && newest.start != newest.end {
		index := vim.editor.snapshot.char_index(head) - 1
		if index >= 0 { cursor -= vim.editor.snapshot.characters[index].len }
	}
	newest.start = vim.editor.snapshot.from_offset(cursor)
	newest.end = newest.start
	replace_selections(mut vim.editor, [newest], false)
}

pub fn do_helix_substitute(mut vim Vim, yank bool) ! {
	if vim.editor.available { substitute_editor(mut vim, yank)! }
	switch_mode(mut vim, .insert, true)
}

fn substitute_editor(mut vim Vim, yank bool) ! {
	set_clip_at_line_ends(mut vim.editor, false)
	vim.editor.transaction_count++
	mut adjusted := []Selection{cap: vim.editor.selections.len}
	for original in vim.editor.selections {
		mut selection := original
		if selection.start == selection.end {
			selection.end = movement_right(&vim.editor.snapshot, selection.end)
		}
		// For a selection bounded by newlines, preserve the final newline.
		if selection.start != selection.end && selection.start.column == 0 && selection.end.column == 0 {
			selection.end = movement_left(&vim.editor.snapshot, selection.end)
		}
		adjusted << selection
	}
	replace_selections(mut vim.editor, adjusted, true)
	if yank {
		discard_native_reply(vim.host.command(vim.host.context_id, NativeCommand{ kind: .copy, selections: vim.editor.selections.clone(), motion_kind: .exclusive })!)
	}
	mut edits := []TextEdit{cap: vim.editor.selections.len}
	mut anchors := []motion.Anchor{cap: vim.editor.selections.len}
	for selection in vim.editor.selections {
		start := vim.editor.snapshot.to_offset(selection.start, .left)
		end := vim.editor.snapshot.to_offset(selection.end, .left)
		edits << TextEdit{ range: motion.OffsetRange{ start: start, end: end } }
		anchors << make_anchor(&vim.editor, start, .left)
	}
	originals := vim.editor.selections.clone()
	resolved := commit_edits(mut vim.editor, edits, anchors)!
	mut collapsed := []Selection{cap: resolved.len}
	for index, offset in resolved {
		point := vim.editor.snapshot.from_offset(offset)
		mut selection := originals[index]
		selection.start = point
		selection.end = point
		collapsed << selection
	}
	replace_selections(mut vim.editor, collapsed, true)
}

pub fn helix_substitute(mut vim Vim) ! { do_helix_substitute(mut vim, true)! }

pub fn helix_substitute_no_yank(mut vim Vim) ! { do_helix_substitute(mut vim, false)! }
