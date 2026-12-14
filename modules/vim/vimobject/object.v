// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub fn (object Object) is_multiline() bool {
	return object.kind !in [.word, .subword, .quotes, .back_quotes, .any_quotes, .mini_quotes, .vertical_bars, .double_quotes]
}

pub fn (object Object) always_expands_both_ways() bool {
	return object.kind !in [.word, .subword, .sentence, .paragraph, .argument, .indent_obj]
}

pub fn (object Object) target_visual_mode(current vimmotion.Mode, around bool) vimmotion.Mode {
	return match object.kind {
		.word, .subword, .sentence, .quotes, .any_quotes, .mini_quotes, .back_quotes, .double_quotes {
			if current == .visual_block { vimmotion.Mode.visual_block } else { vimmotion.Mode.visual }
		}
		.method, .class { if around { vimmotion.Mode.visual_line } else { vimmotion.Mode.visual } }
		.paragraph, .entire_file { vimmotion.Mode.visual_line }
		else { vimmotion.Mode.visual }
	}
}

fn find_any_pair(snapshot &Snapshot, relative_to vimmotion.Point, around bool, multiline bool, pairs []SurroundPair) ?Range {
	cursor := snapshot.to_offset(relative_to, .left)
	mut innermost := ?Range(none)
	mut size := 2147483647
	// Find the innermost range directly, without retaining all possible ranges.
	for pair in pairs {
		if range := surrounding_markers(snapshot, relative_to, around, multiline, pair.open, pair.close) {
			start := snapshot.to_offset(range.start, .left)
			end := snapshot.to_offset(range.end, .right)
			if cursor >= start && cursor <= end && end - start < size {
				size = end - start
				innermost = range
			}
		}
	}
	if found := innermost { return found }
	// If no pair encloses the cursor, choose the nearest pair with source order
	// breaking ties. Quotes and brackets share this exact source-local algorithm.
	mut nearest := ?Range(none)
	mut distance := 2147483647
	for pair in pairs {
		if range := surrounding_markers(snapshot, relative_to, around, multiline, pair.open, pair.close) {
			start := snapshot.to_offset(range.start, .left)
			end := snapshot.to_offset(range.end, .right)
			value := if cursor < start { start - cursor } else if cursor > end { cursor - end } else { 0 }
			if value < distance { nearest = range; distance = value }
		}
	}
	return nearest
}

fn movement_right(snapshot &Snapshot, from vimmotion.Point) vimmotion.Point {
	mut point := from
	if point.column < snapshot.display.line_len(point.row) { point.column++ }
	else if point.row < snapshot.max_point().row { point.row++; point.column = 0 }
	return snapshot.display.clip(point, .right)
}

pub fn (object Object) range(snapshot &Snapshot, selection Selection, around bool, times ?int) ?Range {
	relative_to := selection.head()
	match object.kind {
		.word {
			count := times or { 1 }
			if around { return around_word(snapshot, relative_to, object.ignore_punctuation, count) }
			value := in_word(snapshot, relative_to, object.ignore_punctuation, count)?
			// For iw with count > 1, Vim includes trailing whitespace.
			if count > 1 { return expand_to_include_whitespace(snapshot, value, value.start.row == value.end.row) }
			return value
		}
		.subword {
			return if around { around_subword(snapshot, relative_to, object.ignore_punctuation) }
				else { in_subword(snapshot, relative_to, object.ignore_punctuation) }
		}
		.sentence { return sentence(snapshot, relative_to, around) }
		.paragraph { return paragraph(snapshot, relative_to, around, times or { 1 }) }
		.quotes { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `'`, `'`) }
		.back_quotes { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), rune(96), rune(96)) }
		.any_quotes { return find_any_pair(snapshot, relative_to, around, object.is_multiline(), quote_pairs()) }
		.mini_quotes { return find_mini_quotes(snapshot, relative_to, around) }
		.double_quotes { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `"`, `"`) }
		.vertical_bars { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `|`, `|`) }
		.parentheses { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `(`, `)`) }
		.tag { return surrounding_html_tag(snapshot, selection.head(), Range{start: selection.start, end: selection.end}, around) }
		.any_brackets { return find_any_pair(snapshot, relative_to, around, object.is_multiline(), bracket_pairs()) }
		.mini_brackets { return find_mini_brackets(snapshot, relative_to, around) }
		.any_pair {
			pair := innermost_surrounding_pair(snapshot, Range{start: relative_to, end: movement_right(snapshot, relative_to)})?
			return pair.to_display_range(snapshot, around)
		}
		.square_brackets { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `[`, `]`) }
		.curly_brackets { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `{`, `}`) }
		.angle_brackets { return surrounding_markers(snapshot, relative_to, around, object.is_multiline(), `<`, `>`) }
		.method { return text_object(snapshot, relative_to, if around { .around_function } else { .inside_function }) }
		.comment { return text_object(snapshot, relative_to, if around { .around_comment } else { .inside_comment }) }
		.class { return text_object(snapshot, relative_to, if around { .around_class } else { .inside_class }) }
		.argument { return argument(snapshot, relative_to, around) }
		.indent_obj { return indent(snapshot, relative_to, around, object.include_below) }
		.entire_file { return entire_file(snapshot) }
	}
}

pub fn (object Object) expand_selection(snapshot &Snapshot, mut selection Selection, around bool, times ?int) bool {
	if range := object.range(snapshot, selection, around, times) {
		selection.start = range.start
		selection.end = range.end
		return true
	}
	return false
}

pub fn example_summary() string {
	snapshot := new_snapshot('alpha café omega'.to_owned(), SnapshotOptions{display: vimmotion.SnapshotOptions{clip_at_line_ends: false}})
	object := Object{kind: .word}
	point := snapshot.from_offset(7)
	range := object.range(&snapshot, Selection{start: point, end: point}, false, none) or { return 'vimobject: range unavailable' }
	start := snapshot.to_offset(range.start, .left)
	end := snapshot.to_offset(range.end, .right)
	return 'vimobject: ${snapshot.display.text[start..end]} (UTF-8 bytes ${start}..${end})'
}
