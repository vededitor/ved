// SPDX-License-Identifier: GPL-3.0-or-later
module emmetext

pub fn apply_related_actions(mut editor Editor) {
	if !editor.project.available || 'emmet-language-server' !in editor.project.server_names { return }
	for index in 0 .. editor.project.buffers.len {
		language := Language{name: editor.project.buffers[index].language.clone()}
		if language_supports_wrap(&language, &editor.project) {
			editor.action_registered = true
			return
		}
	}
}

pub fn wrap_with_abbreviation(mut editor Editor, app &App) {
	if editor.read_only { return }
	mut offset_ranges := []Range{}
	for selection in editor.selections {
		mut range := selection
		if range.start == range.end {
			range = enclosing_element_range(range.start, &editor.snapshot) or {
				point := editor.snapshot.offset_to_point(range.start)
				start := editor.snapshot.line_start(point.row)
				Range{start: start, end: start + editor.snapshot.line_len(point.row)}
			}
		} else {
			range = expand_over_partial_tags(range, &editor.snapshot)
		}
		offset_ranges << trim_whitespace(range, &editor.snapshot)
	}
	offset_ranges.sort_with_compare(fn (a &Range, b &Range) int {
		if a.start != b.start { return if a.start < b.start { -1 } else { 1 } }
		return if a.end < b.end { -1 } else if a.end > b.end { 1 } else { 0 }
	})
	mut ranges := []Range{}
	for range in offset_ranges {
		if ranges.len > 0 && (range.start < ranges[ranges.len - 1].end || range.start == ranges[ranges.len - 1].start) {
			last := ranges[ranges.len - 1]
			ranges[ranges.len - 1] = Range{start: last.start, end: max_int(last.end, range.end)}
		} else { ranges << range }
	}
	if ranges.len == 0 { return }
	mut available := false
	for range in ranges {
		if _ := build_wrap_target(&editor, range, WrapFilters{}, &editor.snapshot) {
			available = true
			break
		}
	}
	if !available { log_unavailable(mut editor); return }
	editor.selections = ranges.clone()
	newest := ranges[ranges.len - 1]
	start_column := editor.snapshot.offset_to_point(newest.start).column
	end_row := editor.snapshot.offset_to_point(newest.end).row
	position := editor.snapshot.line_start(end_row) + min_int(start_column, editor.snapshot.line_len(end_row))
	editor.inline_input = InlineInput{
		prompt: 'Emmet abbreviation, e.g. ul>li*'
		position: position
		preview_language: editor.snapshot.language_at(position)
		history: app.history.clone()
		confirm_ranges: ranges.clone()
		preview_ranges: ranges
	}
}

pub fn language_supports_wrap(language &Language, project &Project) bool {
	for index in 0 .. project.adapters.len {
		adapter := &project.adapters[index]
		if adapter.name == language.name {
			return adapter.language_id !in stylesheet_language_ids
		}
	}
	return false
}

pub fn build_wrap_target(editor &Editor, range Range, filters WrapFilters, snapshot &Snapshot) ?WrapTarget {
	if !editor.project.available { return none }
	start_index := editor.project.buffer_at(range.start) or { return none }
	end_index := editor.project.buffer_at(range.end) or { return none }
	start_buffer := &editor.project.buffers[start_index]
	end_buffer := &editor.project.buffers[end_index]
	if start_buffer.buffer.get().id != end_buffer.buffer.get().id { return none }
	server_id := start_buffer.server_id or { return none }
	language_name := snapshot.language_at(range.start) or { start_buffer.language.clone() }
	if language_name.len == 0 || !start_buffer.adapter_available { return none }
	mut language_id := start_buffer.language_id.clone()
	for index in 0 .. editor.project.adapters.len {
		adapter := &editor.project.adapters[index]
		if adapter.name == language_name { language_id = adapter.language_id.clone(); break }
	}
	if language_id in stylesheet_language_ids { return none }
	text := snapshot.text[range.start..range.end]
	indent := if start_buffer.hard_tabs { '\t'.to_owned() } else { ' '.repeat(start_buffer.tab_size) }
	base_indent := base_indent_for(range.start, snapshot)
	lines := selection_lines(&text, &base_indent, filters.trim)
	return WrapTarget{
		range: range
		text: lines
		buffer: start_buffer.buffer.clone()
		server_id: server_id
		language: language_id
		indent: indent
		base_indent: base_indent
	}
}

pub fn selection_lines(text &string, base_indent &string, trim_markers bool) ?[]string {
	if text.len == 0 { return none }
	raw_lines := text.split('\n')
	mut lines := []string{}
	for index in 0 .. raw_lines.len {
		mut line := trim_end_space(&raw_lines[index])
		if index > 0 && line.starts_with(*base_indent) { line = line[base_indent.len..] }
		if trim_markers { line = trim_list_marker(&line) }
		lines << line.replace('\\', '\\\\').replace('\$', '\\\$')
	}
	return lines
}

pub fn trim_list_marker(line &string) string {
	mut start := 0
	for value in line.runes() {
		if value !in [rune(32), rune(9), rune(0xa0)] { break }
		start += value.str().len
	}
	trimmed := (*line)[start..]
	mut marker_len := 0
	for value in trimmed.runes() {
		if !(value >= rune(48) && value <= rune(57)) && value !in [rune(35), rune(45), rune(42), rune(0x2022)] { break }
		marker_len += value.str().len
	}
	if marker_len == 0 { return trim_space(line) }
	mut rest := trimmed[marker_len..]
	if rest.len > 0 && rest[0] in [u8(46), u8(41)] { rest = rest[1..] }
	return trim_space(&rest)
}

pub fn parse_abbreviation(input &string) ?ParsedAbbreviation {
	mut abbreviation := trim_space(input)
	mut filters := WrapFilters{}
	for {
		if abbreviation.ends_with('|t') {
			filters.trim = true
			prefix := abbreviation[..abbreviation.len - 2]
			abbreviation = trim_end_space(&prefix)
		} else if abbreviation.ends_with('|c') {
			filters.comment = true
			prefix := abbreviation[..abbreviation.len - 2]
			abbreviation = trim_end_space(&prefix)
		} else if abbreviation.ends_with('|bem') {
			filters.bem = true
			prefix := abbreviation[..abbreviation.len - 4]
			abbreviation = trim_end_space(&prefix)
		} else { break }
	}
	if abbreviation.len == 0 { return none }
	return ParsedAbbreviation{text: abbreviation, filters: filters}
}

pub fn wrap_targets_in_expanded_abbreviation(mut editor Editor, ranges &[]Range, text string) ?ConfirmTask {
	input := trim_space(&text)
	parsed := parse_abbreviation(&input) or { return none }
	if !editor.project.available { return none }
	mut requests := []ExpansionRequest{}
	for range in ranges {
		target := build_wrap_target(&editor, range, parsed.filters, &editor.snapshot) or { continue }
		requests << request_expansion(parsed.text.clone(), parsed.filters, target)
	}
	if requests.len == 0 {
		log_unavailable(mut editor)
		editor.inline_input = none
		return none
	}
	return ConfirmTask{input: input, abbreviation: parsed.text, requests: requests}
}

// Complete the source's join_all in request order. The host issues requests in
// parallel and invokes this once after collecting each success/absence/error.
pub fn (task ConfirmTask) complete(mut editor Editor, mut app App, results []ExpansionResult) {
	complete_confirm_owned(task, mut editor, mut app, results)
}

// A free-function ownership boundary makes every completion branch consume
// and release its captures, including early error returns.
fn complete_confirm_owned(task ConfirmTask, mut editor Editor, mut app App, results []ExpansionResult) {
	assert results.len == task.requests.len
	mut expansions := []TextEdit{}
	mut errors := []string{}
	for index in 0 .. results.len {
		result := &results[index]
		if failure := result.error {
			errors << failure.clone()
		} else if expansion := result.expansion {
			expansions << TextEdit{range: task.requests[index].range, text: expansion.clone()}
		}
	}
	for index in 0 .. errors.len { editor.logs << errors[index].clone() }
	if expansions.len == 0 {
		message := if errors.len > 0 { errors[0].clone() } else { no_expansion_message(&task.abbreviation) }
		editor.preview = Preview{kind: .error, message: message}
		return
	}
	remember_abbreviation(task.input, mut app)
	mut has_confirm_task := false
	if input_state := editor.inline_input { has_confirm_task = input_state.has_confirm_task }
	editor.inline_input = none
	if has_confirm_task { editor.confirm_task_detached = true }
	if expansions.len == 1 {
		if snippet := editor.parse_snippet(&expansions[0].text) {
			editor.snippet_inserted = true
			editor.inserted_tabstops = snippet.tabstops
			editor.apply_edits([TextEdit{range: expansions[0].range, text: snippet.text}], false)
			return
		}
	}
	mut edits := []TextEdit{}
	for expansion in expansions {
		edits << TextEdit{range: expansion.range, text: expansion_text(&expansion.text, editor.parse_snippet)}
	}
	editor.apply_edits(edits, true)
	editor.autoscroll_fit = true
}

pub fn update_expansion_preview(mut editor Editor, ranges &[]Range, text string, now_ms i64) ?PreviewTask {
	parsed := parse_abbreviation(&text) or { editor.preview = none; return none }
	if !editor.project.available { editor.preview = none; return none }
	for range in ranges {
		mut target := build_wrap_target(&editor, range, parsed.filters, &editor.snapshot) or { continue }
		target.base_indent = ''.to_owned()
		request := request_expansion(parsed.text.clone(), parsed.filters, target)
		return PreviewTask{abbreviation: parsed.text, request: request, deadline_ms: now_ms + preview_debounce_ms}
	}
	editor.preview = none
	return none
}

pub fn (task &PreviewTask) ready(now_ms i64) bool { return now_ms >= task.deadline_ms }

pub fn (task PreviewTask) complete(mut editor Editor, result ExpansionResult, now_ms i64) {
	complete_preview_owned(task, mut editor, result, now_ms)
}

fn complete_preview_owned(task PreviewTask, mut editor Editor, result ExpansionResult, now_ms i64) {
	assert now_ms >= task.deadline_ms
	if failure := result.error {
		editor.preview = Preview{kind: .error, message: failure.clone()}
	} else if expansion := result.expansion {
		editor.preview = Preview{kind: .text, message: expansion_text(&expansion, editor.parse_snippet)}
	} else {
		editor.preview = Preview{kind: .error, message: no_expansion_message(&task.abbreviation)}
	}
}

// Explicit capture copies retain shared owners across a consumed target.
// The original target then drops; Arc cloning preserves the same allocation.
pub fn request_expansion(abbreviation string, filters WrapFilters, target WrapTarget) ExpansionRequest {
	return ExpansionRequest{
		buffer: target.buffer.clone()
		abbreviation: abbreviation
		text: if lines := target.text { lines.clone() } else { ?[]string(none) }
		language: target.language.clone()
		server_id: target.server_id
		indent: target.indent.clone()
		base_indent: target.base_indent.clone()
		comment_filter: filters.comment
		bem_filter: filters.bem
		range: target.range
	}
}

pub fn expansion_text(expansion &string, parser SnippetParser) string {
	if snippet := parser(expansion) { return snippet.text }
	return expansion.clone()
}

pub fn no_expansion_message(abbreviation &string) string {
	return 'No Emmet expansion for ' + debug_quoted(abbreviation)
}

pub fn remember_abbreviation(abbreviation string, mut app App) {
	mut history := []string{}
	history << abbreviation.clone()
	for index in 0 .. app.history.len {
		if app.history[index] != abbreviation && history.len < max_history_entries {
			history << app.history[index].clone()
		}
	}
	app.history = history
}

pub fn log_unavailable(mut editor Editor) {
	editor.logs << 'Wrapping with an Emmet abbreviation is not available for the selected text'.to_owned()
}

pub fn base_indent_for(range_start int, snapshot &Snapshot) string {
	row := snapshot.offset_to_point(range_start).row
	start := snapshot.line_start(row)
	mut end := start
	for end < snapshot.text.len && snapshot.text[end] in [u8(32), u8(9)] { end++ }
	return snapshot.text[start..end]
}

pub fn enclosing_element_range(position int, snapshot &Snapshot) ?Range {
	mut range := Range{start: position, end: position}
	for {
		index := snapshot.syntax_ancestor(range) or { return none }
		node := &snapshot.nodes[index]
		if node.kind in element_node_kinds { return Range{start: node.range.start, end: node.range.end} }
		if node.range == range { return none }
		range = Range{start: node.range.start, end: node.range.end}
	}
	return none
}

pub fn expand_over_partial_tags(range Range, snapshot &Snapshot) Range {
	mut start := range.start
	mut end := range.end
	for position in [range.start, range.end] {
		if element := element_range_for_partial_tag(position, snapshot) {
			start = min_int(start, element.start)
			end = max_int(end, element.end)
		}
	}
	return Range{start: start, end: end}
}

pub fn element_range_for_partial_tag(position int, snapshot &Snapshot) ?Range {
	mut range := Range{start: position, end: position}
	mut in_tag := false
	for {
		index := snapshot.syntax_ancestor(range) or { return none }
		node := &snapshot.nodes[index]
		if node.kind in tag_node_kinds {
			if node.range.start < position && position < node.range.end { in_tag = true }
		} else if node.kind in element_node_kinds {
			if in_tag { return Range{start: node.range.start, end: node.range.end} }
			return none
		}
		if node.range == range { return none }
		range = Range{start: node.range.start, end: node.range.end}
	}
	return none
}

pub fn trim_whitespace(range Range, snapshot &Snapshot) Range {
	section := snapshot.text[range.start..range.end]
	chars := section.runes()
	mut start := range.start
	mut end := range.end
	for value in chars {
		if start == end || !is_space(value) { break }
		start += value.str().len
	}
	for index := chars.len - 1; index >= 0; index-- {
		if end == start || !is_space(chars[index]) { break }
		end -= chars[index].str().len
	}
	return Range{start: start, end: end}
}

