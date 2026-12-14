// SPDX-License-Identifier: GPL-3.0-or-later
module vimhelix

import modules.vim.vimmotion as motion

// An explicit unfolded, unwrapped editor adapter is useful without GPUI. Native
// hosts supply their own projection, anchor, transaction and grapheme adapters.
pub fn new_editor(text string, selections []Selection, options motion.SnapshotOptions) Editor {
	$if !ownership ? {
		$compile_error('vimhelix requires V -ownership')
	}
	mut retained := selections.clone()
	if retained.len == 0 { retained << Selection{} }
	mut newest_id := u64(0)
	for selection in retained { if selection.id > newest_id { newest_id = selection.id } }
	return Editor{
		snapshot:          motion.new_snapshot(text, options)
		selections:        retained
		newest_id:         newest_id
		next_selection_id: newest_id + 1
		adapters:          EditorAdapters{ edit: plain_edit }
	}
}

fn missing_edit(_ u64, _ &motion.DisplaySnapshot, _ []TextEdit, _ []motion.Anchor) !EditOutcome {
	return error('missing Editor transaction adapter')
}

fn missing_grapheme_count(_ u64, _ &motion.DisplaySnapshot, _ motion.OffsetRange) !int {
	return error('missing MultiBufferSnapshot grapheme-count adapter')
}

fn plain_anchor(_ u64, _ &motion.DisplaySnapshot, offset int, _ motion.Bias) motion.Anchor {
	return motion.Anchor{ offset: offset }
}

fn make_anchor(editor &Editor, offset int, bias motion.Bias) motion.Anchor {
	return editor.adapters.anchor(editor.adapters.context_id, &editor.snapshot, offset, bias)
}

fn selection_anchor_ranges(editor &Editor, oriented bool) []motion.AnchorRange {
	if !editor.available { return []motion.AnchorRange{} }
	mut result := []motion.AnchorRange{cap: editor.selections.len}
	for selection in editor.selections {
		start := if oriented { selection_tail(&selection) } else { selection.start }
		end := if oriented { selection_head(&selection) } else { selection.end }
		result << motion.AnchorRange{
			start: make_anchor(editor, editor.snapshot.to_offset(start, .left), .left)
			end:   make_anchor(editor, editor.snapshot.to_offset(end, .right), .right)
		}
	}
	return result
}

fn selections_from_anchors(snapshot &motion.DisplaySnapshot, ranges &[]motion.AnchorRange) []Selection {
	mut result := []Selection{cap: ranges.len}
	for index, range in ranges {
		mut selection := Selection{ id: u64(index) }
		set_head_tail(mut selection, snapshot.anchor_point(range.end), snapshot.anchor_point(range.start), motion.SelectionGoal{})
		result << selection
	}
	return result
}

fn snapshot_options(snapshot &motion.DisplaySnapshot, clip_at_line_ends bool) motion.SnapshotOptions {
	return motion.SnapshotOptions{
		singleton:         snapshot.singleton
		clip_at_line_ends: clip_at_line_ends
		word_characters:   snapshot.word_characters.clone()
		classifiers:       snapshot.classifiers.clone()
		objects:           snapshot.objects.clone()
		brackets:          snapshot.brackets.clone()
		html_tags:         snapshot.html_tags.clone()
		excerpts:          snapshot.excerpts.clone()
		projection:        snapshot.projection
	}
}

fn set_clip_at_line_ends(mut editor Editor, clip bool) {
	if editor.snapshot.clip_at_line_ends == clip { return }
	editor.snapshot = motion.new_snapshot(editor.snapshot.text.clone(), snapshot_options(&editor.snapshot, clip))
}

fn commit_edits(mut editor Editor, edits []TextEdit, anchors []motion.Anchor) ![]int {
	outcome := editor.adapters.edit(editor.adapters.context_id, &editor.snapshot, edits, anchors)!
	editor.snapshot = outcome.snapshot.clone()
	return outcome.anchor_offsets.clone()
}

fn plain_edit(_ u64, snapshot &motion.DisplaySnapshot, edits []TextEdit, anchors []motion.Anchor) !EditOutcome {
	return plain_edit_borrowed(snapshot, &edits, &anchors)
}

fn plain_edit_borrowed(snapshot &motion.DisplaySnapshot, edits &[]TextEdit, anchors &[]motion.Anchor) !EditOutcome {
	mut ordered := edits.clone()
	ordered.sort(a.range.start < b.range.start)
	mut cursor := 0
	mut text := ''
	for edit in ordered {
		if edit.range.start < cursor || edit.range.start > edit.range.end || edit.range.end > snapshot.text.len {
			return error('plain Editor adapter requires ordered non-overlapping valid edit ranges')
		}
		if snapshot.raw_offset(snapshot.raw_point(edit.range.start)) != edit.range.start || snapshot.raw_offset(snapshot.raw_point(edit.range.end)) != edit.range.end {
			return error('edit endpoints must be UTF-8 boundaries')
		}
		text += snapshot.text[cursor..edit.range.start]
		text += edit.text
		cursor = edit.range.end
	}
	text += snapshot.text[cursor..]
	mut resolved := []int{cap: anchors.len}
	for anchor in anchors { resolved << anchor_before_after_edits(anchor.offset, &ordered) }
	return EditOutcome{
		snapshot:       motion.new_snapshot(text, snapshot_options(snapshot, snapshot.clip_at_line_ends))
		anchor_offsets: resolved
	}
}

fn anchor_before_after_edits(offset int, edits &[]TextEdit) int {
	mut delta := 0
	for edit in edits {
		if offset <= edit.range.start { return offset + delta }
		if offset < edit.range.end { return edit.range.start + delta }
		delta += edit.text.len - (edit.range.end - edit.range.start)
	}
	return offset + delta
}

fn newest_selection(editor &Editor) Selection {
	for selection in editor.selections { if selection.id == editor.newest_id { return selection } }
	if editor.selections.len > 0 { return editor.selections[editor.selections.len - 1] }
	return Selection{}
}

fn replace_selections(mut editor Editor, selections []Selection, no_scroll bool) {
	// Native Editor merges overlapping selections. This explicit snapshot contract
	// preserves each source-produced range; hosts synchronize through the adapter.
	editor.selections = selections
	editor.last_no_scroll = no_scroll
}

fn replace_selection_ranges(mut editor Editor, ranges []Selection, no_scroll bool) {
	mut selections := []Selection{cap: ranges.len}
	for original in ranges {
		mut range := original
		range.id = editor.next_selection_id
		editor.next_selection_id++
		editor.newest_id = range.id
		selections << range
	}
	replace_selections(mut editor, selections, no_scroll)
}

fn normalize_line_endings(text &string) string {
	// text::LineEnding::normalize changes CRLF and isolated CR to LF.
	return text.replace('\r\n', '\n').replace('\r', '\n')
}

// Small sibling adapter from helix/paste.rs. The last clipboard selection is
// repeated when there are fewer clipboard entries than active selections.
fn replacement_texts(register Register, selection_count int) ![]string {
	return replacement_texts_borrowed(&register, selection_count)
}

fn replacement_texts_borrowed(register &Register, selection_count int) ![]string {
	mut result := []string{cap: selection_count}
	mut start := 0
	for index in 0 .. selection_count {
		if index < register.clipboard_selections.len {
			selection := register.clipboard_selections[index]
			end := start + selection.len
			if start < 0 || end < start || end > register.text.len {
				return error('clipboard selection extends beyond register text')
			}
			result << register.text[start..end]
			start = if selection.is_entire_line { end } else { end + 1 }
		} else if result.len > 0 {
			result << result[result.len - 1].clone()
		} else {
			result << register.text.clone()
		}
	}
	return result
}
