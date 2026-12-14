// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import encoding.utf8
import modules.text.textbuffer as tb

struct AutoBracketPair {
	open_marker  tb.Range[tb.Anchor]
	close_marker tb.Range[tb.Anchor]
}

fn closing_bracket(open u8) u8 {
	return match open {
		`(` { `)` }
		`[` { `]` }
		`{` { `}` }
		else { 0 }
	}
}

// Find the horizontal whitespace between a matched pair on one line.
fn (d &Document) bracket_whitespace_range(row int, selection SelectionRange) ?SelectionRange {
	text := &d.buffer.snapshot_value.visible_text
	line_start := d.line_start(row)
	line_end := d.line_end(row)
	if selection.end > line_end { return none }
	mut start := selection.start
	for start > line_start && (*text)[start - 1] in [` `, `\t`] { start-- }
	if start == line_start { return none }
	closer := closing_bracket((*text)[start - 1])
	if closer == 0 { return none }
	mut end := selection.start
	for end < line_end && (*text)[end] in [` `, `\t`] { end++ }
	if end == line_end || selection.end > end || (*text)[end] != closer { return none }
	return SelectionRange{ start: start, end: end }
}

// The marker anchors point inside the characters they track. A deleted
// character collapses its marker instead of claiming new text at that offset.
fn (d &Document) bracket_marker_offset(marker &tb.Range[tb.Anchor]) ?int {
	start := d.buffer.snapshot_value.offset_for_anchor(&marker.start)
	end := d.buffer.snapshot_value.offset_for_anchor(&marker.end)
	if end == start + 1 { return start }
	return none
}

fn (d &Document) active_bracket_range(pair &AutoBracketPair, selection SelectionRange) ?SelectionRange {
	open := d.bracket_marker_offset(&pair.open_marker) or { return none }
	close := d.bracket_marker_offset(&pair.close_marker) or { return none }
	if selection.start <= open || selection.end > close { return none }
	return SelectionRange{ start: open, end: close }
}

fn (mut d Document) prune_bracket_pairs() {
	if d.bracket_pairs.len == 0 { return }
	selection := d.selection_range()
	for d.bracket_pairs.len > 0 {
		last := d.bracket_pairs.len - 1
		if _ := d.active_bracket_range(&d.bracket_pairs[last], selection) { return }
		d.bracket_pairs.delete(last)
	}
}

fn (mut d Document) bracket_at_caret() ?SelectionRange {
	if d.has_selection() { return none }
	d.prune_bracket_pairs()
	if d.bracket_pairs.len == 0 { return none }
	pair := d.active_bracket_range(&d.bracket_pairs[d.bracket_pairs.len - 1], d.selection_range()) or { return none }
	return if pair.end == d.cursor { pair } else { none }
}

// Process direct typing through the same buffer transactions as other edits.
// Clipboard text and input method commits use the literal insertion path.
pub fn (mut d Document) type_text(text string) ! {
	if text.len == 1 && d.type_delimiter(text[0])! { return }
	d.insert(text)!
}

fn is_quote_delimiter(key u8) bool { return key in [`'`, `"`, `\``] }

fn (mut d Document) type_delimiter(key u8) !bool {
	if d.read_only { return error('The document is read-only.') }
	if key in [`)`, `]`, `}`] {
		if pair := d.bracket_at_caret() {
			if d.buffer.snapshot_value.visible_text[pair.end] == key {
				d.set_cursor(pair.end + 1, false)
				return true
			}
		}
		return false
	}
	has_selection := d.has_selection()
	closer := if has_selection && is_quote_delimiter(key) { key } else { closing_bracket(key) }
	if closer == 0 { return false }
	d.prune_bracket_pairs()
	selection := d.selection_range()
	if has_selection {
		edits := [
			tb.TextEdit{ range: tb.Range[int]{ selection.start, selection.start }, text: key.ascii_str() },
			tb.TextEdit{ range: tb.Range[int]{ selection.end, selection.end }, text: closer.ascii_str() },
		]
		d.apply_separate_edits(edits, SelectionState{ cursor: d.cursor + 1, anchor: d.anchor + 1 })
		return true
	}
	offset := d.cursor
	if offset < d.len() {
		following, _ := utf8.decode_rune_at(d.buffer.snapshot_value.visible_text, offset)
		if following !in [`)`, `]`, `}`, `>`, `,`, `;`, `:`] && !utf8.is_space(following) { return false }
	}
	edits := [tb.TextEdit{ range: tb.Range[int]{ offset, offset }, text: key.ascii_str() + closer.ascii_str() }]
	caret := offset + 1
	d.apply_separate_edits(edits, SelectionState{ cursor: caret, anchor: caret })
	d.bracket_pairs << AutoBracketPair{
		open_marker: d.buffer.snapshot_value.anchor_range_inside(tb.Range[int]{ offset, caret })
		close_marker: d.buffer.snapshot_value.anchor_range_inside(tb.Range[int]{ caret, caret + 1 })
	}
	return true
}

pub fn (mut d Document) delete_empty_bracket_pair() !bool {
	pair := d.bracket_at_caret() or { return false }
	if pair.start + 1 != pair.end { return false }
	if d.read_only { return error('The document is read-only.') }
	edits := [tb.TextEdit{ range: tb.Range[int]{ pair.start, pair.end + 1 }, text: ''.to_owned() }]
	d.apply_separate_edits(edits, SelectionState{ cursor: pair.start, anchor: pair.start })
	return true
}
