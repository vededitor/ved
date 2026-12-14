// SPDX-License-Identifier: GPL-3.0-or-later
module editorinput

import encoding.utf8

pub const ordered_list_max_marker_len = 16

// BEGIN TRANSLATED INPUT COMMENTS NewlineConfig.has_extra_line
// input.rs:L2368 — translated comment
// Insert newline with optional additional indent and optional extra blank line
// input.rs:L2374 — translated comment
// Clear the current line
// input.rs:L2376 — translated comment
// Unindent the current line and add continuation
// END TRANSLATED INPUT COMMENTS NewlineConfig.has_extra_line
pub fn (config &NewlineConfig) has_extra_line() bool {
	return config.kind == .newline && config.extra_line_additional_indent != none
}

pub fn insert_extra_newline_brackets(buffer &Snapshot, range Range, language &Language) bool {
	mut start := range.start
	mut end := range.end
	for start > 0 {
		c := buffer.previous_char(start) or { break }
		if !utf8.is_space(c) || c == `\n` { break }
		start -= c.str().len
	}
	for end < buffer.text.len {
		c := buffer.char_at(end) or { break }
		if !utf8.is_space(c) || c == `\n` { break }
		end += c.str().len
	}
	for pair in language.brackets {
		opening := trim_end_ws(&pair.start)
		closing := trim_start_ws(&pair.end)
		if pair.enabled && pair.newline && buffer.contains_at(end, &closing)
			&& buffer.contains_at(max(0, start - opening.len), &opening) {
			return true
		}
	}
	return false
}

pub fn insert_extra_newline_tree_sitter(buffer &Snapshot, range Range) bool {
	// Syntax matching is valid only when the whole selection maps to one buffer.
	_ := buffer.buffer_range(range) or { return false }
	mut found := false
	mut result := SyntaxPair{}
	for pair in buffer.syntax_pairs {
		if pair.open.start > range.start || pair.close.end < range.end { continue }
		if found && pair.close.end - pair.open.start > result.close.end - result.open.start {
			continue
		}
		result = pair
		found = true
	}
	if !found || !result.newline_only || result.open.end > range.start || result.close.start < range.end {
		return false
	}
	left := buffer.slice(Range{result.open.end, range.start})
	right := buffer.slice(Range{range.end, result.close.start})
	return all_whitespace(&left, false) && all_whitespace(&right, false)
}

pub fn comment_delimiter_for_newline(point Point, buffer &Snapshot, language &Language) ?string {
	if language.line_comments.len == 0 { return none }
	_ := buffer.span_at(buffer.offset(point)) or { return none }
	line := buffer.line(point.row)
	spaces := whitespace_prefix_chars(&line)
	mut max_len := 0
	for delimiter in language.line_comments { max_len = max(max_len, delimiter.len) }
	candidate := chars_slice(&line, spaces, max_len + 2)
	mut index := -1
	mut trimmed_len := -1
	mut repl := false
	for i, delimiter in language.line_comments {
		prefix := trim_end_ws(&delimiter)
		if candidate.starts_with(prefix) && prefix.len >= trimmed_len {
			index = i
			trimmed_len = prefix.len
			repl = candidate[prefix.len..].starts_with(' %%')
		}
	}
	if index < 0 { return none }
	delimiter := language.line_comments[index].clone()
	if block := language.block_comment {
		start := trim_end_ws(&block.start)
		if start.starts_with(trim_end_ws(&delimiter)) {
			content := chars_slice(&line, spaces, start.len)
			if content.starts_with(start) { return none }
		}
	}
	if spaces + trimmed_len > point.column { return none }
	if repl {
		after := chars_slice(&line, point.column, line.runes().len)
		if all_whitespace(&after, true) { return none }
	}
	return delimiter.clone()
}

// BEGIN TRANSLATED INPUT COMMENTS documentation_delimiter_for_newline
// input.rs:L2560 — translated comment
// It is safe to use a column from MultiBufferPoint in context of a single buffer ranges, because we're only ever looking at a single line at a time.
// END TRANSLATED INPUT COMMENTS documentation_delimiter_for_newline
pub fn documentation_delimiter_for_newline(point Point, buffer &Snapshot, language &Language, mut config NewlineConfig) ?string {
	doc := language.documentation_comment or { return none }
	scope := buffer.language_at(buffer.offset(point)) or { return none }
	if !scope.comment_scope { return none }
	_ := buffer.span_at(buffer.offset(point)) or { return none }
	line := buffer.line(point.row)
	spaces := whitespace_prefix_chars(&line)
	// A multi-buffer column is valid within the one underlying line examined here.
	start_candidate := chars_slice(&line, spaces, doc.start.len)
	after_start := start_candidate.starts_with(doc.start) && spaces + doc.start.len <= point.column
	trimmed := trim_end_ws(&doc.prefix)
	prefix_candidate := chars_slice(&line, spaces, trimmed.len)
	after_delimiter := prefix_candidate.starts_with(trimmed) && spaces + trimmed.len <= point.column
	mut needs_extra := false
	mut extra_indent := Indent{}
	mut before_end := true
	if byte_pos := line.index(doc.end) {
		end_offset := line[..byte_pos].runes().len
		before_end = point.column <= end_offset
		if after_start {
			needs_extra = before_end
			if point.column == end_offset { extra_indent.len = doc.tab_size }
		}
	}
	if !(after_start || after_delimiter) || !before_end { return none }
	config = NewlineConfig{
		additional_indent:            Indent{ len: if after_start { doc.tab_size } else { 0 } }
		extra_line_additional_indent: if needs_extra { ?Indent(extra_indent) } else { none }
		prevent_auto_indent:          true
	}
	return doc.prefix.clone()
}

// Keep existing indentation unless the caret follows a multi-line block-comment
// closer. Partial first excerpt lines intentionally decline this lookup.
// BEGIN TRANSLATED INPUT COMMENTS logical_indent_for_newline
// input.rs:L2647 — translated comment
// The indentation a line inserted at `start_point` should start at, which is
// input.rs:L2648 — translated comment
// `existing_indent` unless the cursor sits after the closing delimiter of a
// input.rs:L2649 — translated comment
// multi-line block comment. See [`Snapshot.closing_indents`].
// input.rs:L2659 — translated comment
// Columns agree between the multi-buffer and the underlying buffer for a line
// input.rs:L2660 — translated comment
// an excerpt shows in full, which is the case we care about. For a partial
// input.rs:L2661 — translated comment
// first line the column comes out too small and the lookup below declines,
// input.rs:L2662 — translated comment
// leaving the indent alone.
// END TRANSLATED INPUT COMMENTS logical_indent_for_newline
pub fn logical_indent_for_newline(point Point, buffer &Snapshot, existing Indent) Indent {
	position := buffer.offset(point)
	_ := buffer.span_at(position) or { return existing }
	for item in buffer.closing_indents { if item.position == position { return item.indent } }
	return existing
}

struct ListEntry implements IClone {
	prefix       string
	continuation string
}

fn list_entries(language &Language) []ListEntry {
	mut result := []ListEntry{}
	for config in language.task_lists {
		for prefix in config.prefixes {
			result << ListEntry{prefix.clone(), config.continuation.clone()}
		}
	}
	for marker in language.unordered_lists { result << ListEntry{marker.clone(), marker.clone()} }
	return result
}

pub fn is_list_prefix_row(row int, buffer &Snapshot, language &Language, host &Host) bool {
	_ := buffer.span_at(buffer.line_start(row)) or { return false }
	line := buffer.line(row)
	spaces := whitespace_prefix_chars(&line)
	entries := list_entries(language)
	mut max_len := 0
	for entry in entries { max_len = max(max_len, entry.prefix.len) }
	if max_len > 0 {
		candidate := chars_slice(&line, spaces, max_len)
		for entry in entries { if candidate.starts_with(entry.prefix) { return true } }
	}
	candidate := chars_slice(&line, spaces, ordered_list_max_marker_len)
	core := host.core.get()
	for config in language.ordered_lists {
		if _ := core.api.ordered_capture(core.id, &config, &candidate) { return true }
	}
	return false
}

pub fn list_delimiter_for_newline(point Point, buffer &Snapshot, language &Language, host &Host, mut config NewlineConfig) ?string {
	_ := buffer.span_at(buffer.offset(point)) or { return none }
	line := buffer.line(point.row)
	spaces := whitespace_prefix_chars(&line)
	entries := list_entries(language)
	mut max_len := 0
	for entry in entries { max_len = max(max_len, entry.prefix.len) }
	if max_len > 0 {
		candidate := chars_slice(&line, spaces, max_len)
		mut selected := -1
		for i, entry in entries {
			if candidate.starts_with(entry.prefix) && (selected < 0 || entry.prefix.len >= entries[selected].prefix.len) {
				selected = i
			}
		}
		if selected >= 0 {
			entry := &entries[selected]
			end_prefix := spaces + entry.prefix.len
			after := chars_slice(&line, end_prefix, line.runes().len)
			if !all_whitespace(&after, true) && end_prefix <= point.column {
				return entry.continuation.clone()
			}
			if point.column == end_prefix {
				config = if spaces == 0 {
					NewlineConfig{ kind: .clear_current_line }
				} else {
					NewlineConfig{ kind: .unindent_current_line, continuation: entry.continuation.clone() }
				}
			}
			return none
		}
	}
	candidate := chars_slice(&line, spaces, ordered_list_max_marker_len)
	core := host.core.get()
	for ordered in language.ordered_lists {
		capture := core.api.ordered_capture(core.id, &ordered, &candidate) or { continue }
		end_prefix := spaces + capture.full_match_len
		after := chars_slice(&line, end_prefix, line.runes().len)
		if !all_whitespace(&after, true) && end_prefix <= point.column {
			number := capture.number or { return none }
			return ordered.format.replace('{1}', (number + 1).str())
		}
		if point.column == end_prefix {
			config = if spaces == 0 {
				NewlineConfig{ kind: .clear_current_line }
			} else {
				NewlineConfig{ kind: .unindent_current_line, continuation: ordered.format.replace('{1}', '1') }
			}
		}
		return none
	}
	return none
}

struct NewlineEdit implements IClone {
	edit               Edit
	prevent_autoindent bool
	extra              bool
	selection          Selection
	anchor             Anchor
}

// BEGIN TRANSLATED INPUT COMMENTS Editor.newline
// input.rs:L722 — translated comment
// Extend the edit to the beginning of the line
// input.rs:L723 — translated comment
// to clear auto-indent whitespace that would
// input.rs:L724 — translated comment
// otherwise remain as trailing whitespace. This
// input.rs:L725 — translated comment
// applies to blank lines and lines where only
// input.rs:L726 — translated comment
// indentation remains before the cursor.
// END TRANSLATED INPUT COMMENTS Editor.newline
pub fn (mut e Editor) newline() ! {
	if e.snapshot.read_only { return }
	e.begin()!
	defer { e.end() }
	mut changes := []NewlineEdit{}
	for selection in e.selections {
		point := e.snapshot.point(selection.start)
		mut indent := e.snapshot.indent(point.row)
		full_indent := indent.len
		indent.len = min(indent.len, point.column)
		indent = logical_indent_for_newline(point, &e.snapshot, indent)
		mut config := NewlineConfig{}
		mut delimiter := ''
		mut auto_indent := LanguageAutoindent.syntax_aware
		mut tab_size := 4
		if language := e.snapshot.language_at(selection.start) {
			auto_indent = language.auto_indent
			tab_size = language.tab_size
			if insert_extra_newline_brackets(&e.snapshot, selection.range(), &language) || insert_extra_newline_tree_sitter(&e.snapshot, selection.range()) {
				config.extra_line_additional_indent = Indent{}
			}
			mut found := false
			if selection.is_empty() && e.extend_comment_on_newline {
				if marker := comment_delimiter_for_newline(point, &e.snapshot, &language) {
					delimiter = marker.clone()
					config.extra_line_additional_indent = none
					found = true
				} else if marker := documentation_delimiter_for_newline(point, &e.snapshot, &language, mut config) {
					delimiter = marker.clone()
					found = true
				}
			}
			if !found && selection.is_empty() && e.extend_list_on_newline {
				if marker := list_delimiter_for_newline(point, &e.snapshot, &language, &e.host, mut config) {
					delimiter = marker.clone()
				}
			}
		}
		mut start := selection.start
		mut new_text := ''
		mut prevent := false
		match config.kind {
			.clear_current_line { start = e.snapshot.line_start(point.row) }
			.unindent_current_line {
				start = e.snapshot.line_start(point.row)
				indent.len = max(0, indent.len - indent.outdent_len(tab_size))
				new_text = indent.chars() + config.continuation
				prevent = true
			}
			.newline {
				preserve := auto_indent != .disabled
				new_text = '\n' + if preserve { indent.chars() } else { '' }
				new_text += config.additional_indent.chars() + delimiter
				if extra := config.extra_line_additional_indent {
					new_text += '\n' + if preserve { indent.chars() } else { '' }
					new_text += extra.chars()
				}
				// Remove old indentation when it would become trailing whitespace.
				if selection.is_empty() && preserve && full_indent > 0 && point.column == full_indent {
					start = e.snapshot.line_start(point.row)
				}
				prevent = config.prevent_auto_indent || auto_indent != .syntax_aware
			}
		}
		changes << NewlineEdit{
			edit:               Edit{ range: Range{start, selection.end}, text: text(new_text) }
			prevent_autoindent: prevent
			extra:              config.has_extra_line()
			selection:          selection
			anchor:             Anchor{selection.end, .right}
		}
	}
	mut plain := []Edit{}
	mut automatic := []Edit{}
	mut anchors := []Anchor{}
	for change in changes {
		anchors << change.anchor
		if change.prevent_autoindent {
			plain << change.edit.clone()
		} else {
			automatic << change.edit.clone()
		}
	}
	for edit in automatic {
		anchors << Anchor{edit.range.start, .left}
		anchors << Anchor{edit.range.end, .right}
	}
	mut resolved := []int{}
	if plain.len > 0 {
		resolved = e.apply(plain, anchors, .disabled, false)!
	} else {
		for anchor in anchors { resolved << anchor.offset }
	}
	if automatic.len > 0 {
		mut updated := []Edit{}
		for i, edit in automatic {
			updated << Edit{ range: Range{resolved[changes.len + 2 * i], resolved[changes.len + 2 * i + 1]}, text: edit.text.clone() }
		}
		mut selection_anchors := []Anchor{}
		for i in 0 .. changes.len { selection_anchors << Anchor{resolved[i], .right} }
		resolved = e.apply(updated, selection_anchors, e.autoindent_mode, false)!
	}
	mut selected := []Selection{}
	for i, change in changes {
		mut cursor := resolved[i]
		if change.extra { cursor = e.snapshot.line_end(max(0, e.snapshot.point(cursor).row - 1)) }
		selected << Selection{ id: change.selection.id, start: cursor, end: cursor, reversed: change.selection.reversed }
	}
	e.select(selected, true, true)!
	e.notice(Notice{ kind: .refresh_edit_prediction, flag: true })!
	newline_text := '\n'
	e.format(&newline_text)!
}

pub fn (mut e Editor) newline_above() ! { e.newline_neighbor(false)! }

pub fn (mut e Editor) newline_below() ! { e.newline_neighbor(true)! }

fn (mut e Editor) newline_neighbor(below bool) ! {
	if e.snapshot.read_only { return }
	mut edits := []Edit{}
	mut rows := []int{}
	mut inserted := 0
	adjusted := e.host.core.get().api.adjusted_selections(e.host.core.get().id, &e.snapshot, &e.selections)!
	for selection in adjusted {
		point := e.snapshot.point(selection.head())
		if below {
			line_target := e.host.core.get().api.buffer_line_target(e.host.core.get().id, &e.snapshot, point.row) or {
				rows << -1
				continue
			}
			// The underlying buffer, not an excerpt boundary, owns newline-below.
			target := min(line_target.buffer_len, line_target.next_row_offset)
			edits << Edit{ range: Range{target, target}, buffer_id: line_target.buffer_id, text: text('\n'), source_version: e.snapshot.version }
			inserted++
			rows << point.row + inserted
		} else {
			start := e.snapshot.line_start(point.row)
			edits << Edit{ range: Range{start, start}, text: text('\n') }
			rows << point.row + inserted
			inserted++
		}
	}
	e.begin()!
	defer { e.end() }
	_ := e.apply(edits, []Anchor{}, .disabled, false)!
	mut selected := e.selections.clone()
	for i, row in rows {
		if row < 0 { continue }
		cursor := e.host.core.get().api.next_line_boundary(e.host.core.get().id, &e.snapshot, row)!
		selected[i].start = cursor
		selected[i].end = cursor
		selected[i].horizontal_goal = none
	}
	e.select(selected, true, true)!
	mut indent_edits := []Edit{}
	for row in rows {
		if row < 0 { continue }
		for suggested in e.snapshot.suggested_indents {
			if suggested.row == row && suggested.indent.len > 0 {
				point := e.snapshot.line_start(row)
				indent_edits << Edit{ range: Range{point, point}, text: text(suggested.indent.chars()) }
			}
		}
	}
	_ := e.apply(indent_edits, []Anchor{}, .disabled, false)!
	newline_text := '\n'
	e.format(&newline_text)!
}
