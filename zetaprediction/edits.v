// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

pub interface TextDiffHost {
mut:
	text_diff(old_text &string, new_text &string) []RawEdit
}

pub fn compute_edits(old_text string, new_text &string, offset int, snapshot &Snapshot, mut host TextDiffHost) []Edit {
	edits, _ := compute_edits_and_cursor_position(old_text, new_text, offset, none, snapshot, mut host)
	return edits
}

pub fn compute_edits_and_cursor_position(old_text string, new_text &string, offset int, cursor_offset_in_new_text ?int, snapshot &Snapshot, mut host TextDiffHost) ([]Edit, ?PredictedCursorPosition) {
	diffs := host.text_diff(&old_text, new_text)
	// Delta represents the cumulative change in byte count from all preceding edits.
	// new_offset = old_offset + delta, so old_offset = new_offset - delta
	mut delta := 0
	mut cursor_position := ?PredictedCursorPosition(none)
	buffer_len := snapshot.len()
	mut edits := []Edit{cap: diffs.len}
	for diff in diffs {
		// Compute cursor position if it falls within or before this edit.
		if cursor_offset := cursor_offset_in_new_text {
			if cursor_position == none {
				edit_start_in_new := diff.range.start + delta
				edit_end_in_new := edit_start_in_new + diff.text.len
				if cursor_offset < edit_start_in_new {
					cursor_in_old := cursor_offset - delta
					buffer_offset := min(offset + cursor_in_old, buffer_len)
					cursor_position = PredictedCursorPosition{ anchor: snapshot.anchor_after(buffer_offset) }
				} else if cursor_offset < edit_end_in_new {
					buffer_offset := min(offset + diff.range.start, buffer_len)
					cursor_position = PredictedCursorPosition{ anchor: snapshot.anchor_before(buffer_offset), offset_within_insertion: cursor_offset - edit_start_in_new }
				}
				delta += diff.text.len - (diff.range.end - diff.range.start)
			}
		}
		// Compute the edit with prefix/suffix trimming.
		old_slice := old_text[diff.range.start..diff.range.end]
		prefix_len := common_prefix(old_slice.runes(), diff.text.runes())
		suffix_len := common_prefix(old_slice[prefix_len..].runes().reverse(), diff.text[prefix_len..].runes().reverse())
		start := min(diff.range.start + offset + prefix_len, buffer_len)
		end := min(diff.range.end + offset - suffix_len, buffer_len)
		text := diff.text[prefix_len..diff.text.len - suffix_len]
		range := if start == end {
			anchor := snapshot.anchor_after(start)
			AnchorRange{ start: anchor, end: anchor }
		} else {
			AnchorRange{ start: snapshot.anchor_after(start), end: snapshot.anchor_before(end) }
		}
		edits << Edit{ range: range, text: arc.new(text) }
	}
	if cursor_offset := cursor_offset_in_new_text {
		if cursor_position == none {
			cursor_in_old := cursor_offset - delta
			buffer_offset := snapshot.clip_offset(offset + cursor_in_old, .right)
			cursor_position = PredictedCursorPosition{ anchor: snapshot.anchor_after(buffer_offset) }
		}
	}
	drop_owned(old_text)
	return edits, cursor_position
}

fn common_prefix(a []rune, b []rune) int {
	mut bytes := 0
	for index in 0 .. min(a.len, b.len) {
		if a[index] != b[index] { break }
		value := u32(a[index])
		bytes += if value <= 0x7f {
			1
		} else if value <= 0x7ff {
			2
		} else if value <= 0xffff {
			3
		} else {
			4
		}
	}
	return bytes
}
