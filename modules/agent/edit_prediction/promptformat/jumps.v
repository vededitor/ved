// SPDX-License-Identifier: GPL-3.0-or-later
module promptformat

pub fn jumps_format_prompt(host &Host, example &Example, budget int) !string {
	input := example.prompt_inputs or { return error('example is missing prompt inputs') }
	markers := host.build_marker_table(&input)
	cursor := host.locate_cursor(&input) or { return error('cursor position is not covered by any related-file excerpt of the cursor file; teacher-jumps requires current-file context retrieval (e.g. `ep context --type=current-file,...`)') }
	history := jumps_format_edit_history(host, &input)
	context := jumps_format_context(host, &input, &markers, budget, cursor.file_ix)
	excerpt := jumps_format_cursor_excerpt(host, example, &input, &markers, &cursor)!
	template_name := 'teacher_jumps.md'
	template := host.get_prompt(&template_name)
	return template.replace('{{context}}', context).replace('{{edit_history}}', history).replace('{{cursor_excerpt}}', excerpt)
}

pub fn jumps_parse(host &Host, example &Example, response &string) !ParseResult {
	if last := extract_last_codeblock(response) {
		if last.trim_space() == no_edits { return ParseResult{} }
	}
	if response.trim_space().ends_with(no_edits) { return ParseResult{} }
	input := example.prompt_inputs or { return error('example is missing prompt inputs') }
	codeblocks := extract_all_codeblocks(response)
	mut spans := []MarkerSpan{}
	for block in codeblocks {
		if block.contains(host.marker_tag_prefix) { spans << host.extract_marker_span(&block)! }
	}
	if spans.len == 0 { return error('no marker-bounded edit codeblocks found in model response') }
	marker := user_cursor_marker
	patch := host.build_patch_from_spans(&input, &spans, &marker)!
	mut actual_cursor := ?ActualCursor(none)
	if cursor := patch.cursor {
		actual_cursor = host.actual_cursor(&cursor.path, cursor.cursor_offset_in_new_text, &cursor.new_text, &cursor.old_text, 0, cursor.start_row)
	}
	return ParseResult{ patch: patch.patch, cursor: actual_cursor }
}

pub fn jumps_format_edit_history(host &Host, input &PromptInput) string {
	empty := ''
	return host.edit_history_within_budget(&input.events, &empty, &empty, max_history_tokens, host.max_edit_event_count(.v0327_single_file))
}

struct RenderedExcerpt implements Owned {
	file_ix    int
	excerpt_ix int
	order      int
	rendered   string
}

fn candidate_before(a &RenderedExcerpt, b &RenderedExcerpt) bool {
	if a.order != b.order { return a.order < b.order }
	if a.file_ix != b.file_ix { return a.file_ix < b.file_ix }
	return a.excerpt_ix < b.excerpt_ix
}

fn marker_index(table &[]SnippetMarkers, file_ix int, excerpt_ix int) ?int {
	for i, snippet in table {
		if snippet.file_ix == file_ix && snippet.excerpt_ix == excerpt_ix { return i }
	}
	return none
}

pub fn jumps_format_context(host &Host, input &PromptInput, table &[]SnippetMarkers, budget int, cursor_file_ix int) string {
	files := input.related_files or { return '(No context)'.to_owned() }
	if files.len == 0 { return '(No context)'.to_owned() }
	mut candidates := []RenderedExcerpt{}
	marker := user_cursor_marker
	for file_ix, file in files {
		if file_ix == cursor_file_ix { continue }
		for excerpt_ix, excerpt in file.excerpts {
			mut rendered := ''
			if index := marker_index(table, file_ix, excerpt_ix) {
				rendered += host.write_snippet(&excerpt.text, &table[index].markers, none, &marker)
			} else {
				rendered += excerpt.text
			}
			if !rendered.ends_with('\n') { rendered += '\n' }
			candidates << RenderedExcerpt{ file_ix: file_ix, excerpt_ix: excerpt_ix, order: excerpt.order, rendered: rendered }
		}
	}
	immutable_candidates := take_candidates(candidates)
	mut headers := []string{cap: files.len}
	for file in files { headers << '`````${file.path}\n' }
	suffix := '`````\n\n'
	mut order := []int{cap: immutable_candidates.len}
	for i in 0 .. immutable_candidates.len {
		mut position := order.len
		for position > 0 && candidate_before(&immutable_candidates[i], &immutable_candidates[order[position - 1]]) {
			position--
		}
		order.insert(position, i)
	}
	mut total := 0
	mut included := []bool{len: immutable_candidates.len}
	mut file_included := []bool{len: files.len}
	for index in order {
		candidate := &immutable_candidates[index]
		header_cost := if file_included[candidate.file_ix] {
			0
		} else {
			(headers[candidate.file_ix].len + suffix.len) / 3
		}
		excerpt_cost := candidate.rendered.len / 3
		if total + header_cost + excerpt_cost > budget { break }
		total += header_cost + excerpt_cost
		file_included[candidate.file_ix] = true
		included[index] = true
	}
	mut result := ''
	mut last_file_ix := ?int(none)
	for index, candidate in immutable_candidates {
		if !included[index] { continue }
		if last_file_ix != ?int(candidate.file_ix) {
			if last_file_ix != none { result += suffix }
			result += headers[candidate.file_ix]
			last_file_ix = candidate.file_ix
		}
		result += candidate.rendered
		file := &files[candidate.file_ix]
		excerpt := &file.excerpts[candidate.excerpt_ix]
		mut next_start := ?int(none)
		for next_ix in index + 1 .. immutable_candidates.len {
			next := &immutable_candidates[next_ix]
			if included[next_ix] && next.file_ix == candidate.file_ix {
				next_start = file.excerpts[next.excerpt_ix].row_range.start + 0
				break
			}
		}
		if host.rows_omitted_after_excerpt(excerpt, next_start, file.max_row) { result += '...\n' }
	}
	if last_file_ix != none { result += suffix }
	return if result.len == 0 { '(No context)'.to_owned() } else { result }
}

pub fn jumps_format_cursor_excerpt(host &Host, example &Example, input &PromptInput, table &[]SnippetMarkers, cursor &RelatedFileCursor) !string {
	files := input.related_files or { return error('prompt inputs are missing related files') }
	if cursor.file_ix < 0 || cursor.file_ix >= files.len {
		return error('cursor file index out of range')
	}
	file := &files[cursor.file_ix]
	mut result := '`````${example.spec.cursor_path}\n'
	marker := user_cursor_marker
	for excerpt_ix, excerpt in file.excerpts {
		index := marker_index(table, cursor.file_ix, excerpt_ix) or { return error('marker table is missing a cursor file snippet') }
		insertion := if excerpt_ix == cursor.excerpt_ix {
			?CursorInsertion(CursorInsertion{ offset: cursor.offset_in_excerpt })
		} else {
			?CursorInsertion(none)
		}
		result += host.write_snippet(&excerpt.text, &table[index].markers, insertion, &marker)
		if !result.ends_with('\n') { result += '\n' }
		if excerpt.row_range.end < file.max_row { result += '...\n' }
	}
	result += '`````'
	return result
}

fn take_candidates(candidates []RenderedExcerpt) []RenderedExcerpt { return candidates }
