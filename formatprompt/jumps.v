// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

import strings

// Long-range teacher prompts annotate cursor and related-file excerpts with
// V0609HashedRegions markers. A response can contain several bounded edits.
pub fn jumps_format_prompt(example &Example, budget int, host &Host) !string {
	if !example.has_prompt_inputs { return error('example is missing prompt inputs') }
	input := &example.prompt_inputs
	table := host.build_marker_table(input)!
	cursor := host.locate_cursor(input) or {
		return error('cursor position is not covered by any related-file excerpt of the cursor file; teacher-jumps requires current-file context retrieval (e.g. `ep context --type=current-file,...`)')
	}
	history := jumps_format_edit_history(input, host)!
	context := jumps_format_context(input, &table, budget, cursor.file_ix, host)!
	excerpt := jumps_format_cursor_excerpt(example, input, &table, cursor, host)!
	name := 'teacher_jumps.md'
	template := host.get_prompt(&name)!
	return template.replace('{{context}}', context).replace('{{edit_history}}', history).replace('{{cursor_excerpt}}', excerpt)
}

pub fn jumps_parse(example &Example, response &string, host &Host) !ParseOutput {
	if block := extract_last_codeblock(response) {
		if rust_trim_space(&block) == no_edits { return ParseOutput{} }
	}
	if rust_trim_space(response).ends_with(no_edits) { return ParseOutput{} }
	if !example.has_prompt_inputs { return error('example is missing prompt inputs') }
	// Extract marker-bounded fences from reasoning text, then use the same
	// hash-region patch assembler as the student parser.
	mut spans := []MarkerSpan{}
	for block in extract_all_codeblocks(response) {
		if block.contains(marker_tag_prefix) { spans << host.extract_marker_span(&block)! }
	}
	if spans.len == 0 { return error('no marker-bounded edit codeblocks found in model response') }
	marker := user_cursor_marker
	patch := host.build_patch(&example.prompt_inputs, &spans, &marker)!
	if patch.has_cursor {
		cursor := &patch.cursor
		actual := host.actual_cursor(&cursor.path, cursor.cursor_offset_in_new_text, &cursor.new_text,
			&cursor.old_text, 0, int(cursor.start_row))!
		return ParseOutput{ patch: patch.patch.clone(), has_cursor: true, cursor: actual }
	}
	return ParseOutput{ patch: patch.patch.clone() }
}

pub fn jumps_format_edit_history(input &PromptInput, host &Host) !string {
	empty := ''
	max_events := host.max_edit_events(.v0327_single_file)!
	return host.format_history(&input.events, &empty, &empty, max_history_tokens, max_events)
}

struct RenderedExcerpt {
	file_ix    int
	excerpt_ix int
	order      int
	rendered   string
}

fn marker_index(table &[]SnippetMarkers, file_ix int, excerpt_ix int) ?int {
	for index, entry in *table {
		if entry.file_ix == file_ix && entry.excerpt_ix == excerpt_ix { return index }
	}
	return none
}

fn candidate_before(left &RenderedExcerpt, right &RenderedExcerpt) bool {
	if left.order != right.order { return left.order < right.order }
	if left.file_ix != right.file_ix { return left.file_ix < right.file_ix }
	return left.excerpt_ix < right.excerpt_ix
}

// Render related files with markers within the token budget. Skip the cursor
// file, which has its own section, so no excerpt appears twice.
pub fn jumps_format_context(input &PromptInput, table &[]SnippetMarkers, budget int, cursor_file_ix int, host &Host) !string {
	if !input.has_related_files || input.related_files.len == 0 { return '(No context)' }
	mut pending_candidates := []RenderedExcerpt{}
	for file_ix, file in input.related_files {
		if file_ix == cursor_file_ix { continue }
		for excerpt_ix, excerpt in file.excerpts {
			mut rendered := strings.new_builder(excerpt.text.len + 80)
			if index := marker_index(table, file_ix, excerpt_ix) {
				host.write_snippet(mut rendered, &excerpt.text, &(*table)[index].markers, ?CursorInjection(none))!
			} else {
				rendered.write_string(excerpt.text)
			}
			if rendered.len == 0 || rendered.last() != `\n` { rendered.write_u8(`\n`) }
			pending_candidates << RenderedExcerpt{ file_ix: file_ix, excerpt_ix: excerpt_ix, order: excerpt.order, rendered: rendered.str() }
		}
	}
	// Transfer the completed vector into an immutable owner before borrowing
	// individual candidates for sorting and selection.
	candidates := pending_candidates
	mut headers := []string{cap: input.related_files.len}
	for file in input.related_files { headers << '`````${file.path}\n' }
	suffix := '`````\n\n'
	mut order := []int{len: candidates.len, init: index}
	// Sort by the same (excerpt order, file index, excerpt index) tuple. Index
	// insertion sorting borrows candidates instead of moving them into a closure.
	for i in 1 .. order.len {
		value := order[i]
		mut j := i
		for j > 0 && candidate_before(&candidates[value], &candidates[order[j - 1]]) {
			order[j] = order[j - 1]
			j--
		}
		order[j] = value
	}
	mut total_tokens := 0
	mut included := []bool{len: candidates.len}
	mut file_included := []bool{len: input.related_files.len}
	for index in order {
		candidate := &candidates[index]
		header_cost := if file_included[candidate.file_ix] {
			0
		} else {
			(headers[candidate.file_ix].len + suffix.len) / 3
		}
		excerpt_cost := candidate.rendered.len / 3
		if total_tokens + header_cost + excerpt_cost > budget { break }
		total_tokens += header_cost + excerpt_cost
		file_included[candidate.file_ix] = true
		included[index] = true
	}
	mut result := strings.new_builder(total_tokens * 3 + 80)
	mut last_file := -1
	for index, candidate in candidates {
		if !included[index] { continue }
		if last_file != candidate.file_ix {
			if last_file >= 0 { result.write_string(suffix) }
			result.write_string(headers[candidate.file_ix])
			last_file = candidate.file_ix
		}
		result.write_string(candidate.rendered)
		file := &input.related_files[candidate.file_ix]
		excerpt := &file.excerpts[candidate.excerpt_ix]
		mut next_start := ?u32(none)
		for next_ix in index + 1 .. candidates.len {
			next := &candidates[next_ix]
			if included[next_ix] && next.file_ix == candidate.file_ix {
				// Materialize the scalar before storing it in the optional value.
				next_start = file.excerpts[next.excerpt_ix].row_range.start + u32(0)
				break
			}
		}
		if host.rows_omitted(excerpt, next_start, file.max_row)! { result.write_string('...\n') }
	}
	if last_file >= 0 { result.write_string(suffix) }
	if result.len == 0 { return '(No context)' }
	return result.str()
}

// The current file reuses the related-file snippets and markers, injecting
// the user cursor into its own excerpt and rendering each excerpt once.
pub fn jumps_format_cursor_excerpt(example &Example, input &PromptInput, table &[]SnippetMarkers, cursor RelatedFileCursor, host &Host) !string {
	if !input.has_related_files { return error('prompt inputs are missing related files') }
	if cursor.file_ix < 0 || cursor.file_ix >= input.related_files.len {
		return error('cursor file index out of range')
	}
	file := &input.related_files[cursor.file_ix]
	mut result := strings.new_builder(256)
	result.write_string('`````${example.spec.cursor_path}\n')
	for excerpt_ix, excerpt in file.excerpts {
		index := marker_index(table, cursor.file_ix, excerpt_ix) or { return error('marker table is missing a cursor file snippet') }
		injection := if excerpt_ix == cursor.excerpt_ix {
			?CursorInjection(CursorInjection{cursor.offset_in_excerpt, user_cursor_marker})
		} else {
			none
		}
		host.write_snippet(mut result, &excerpt.text, &(*table)[index].markers, injection)!
		if result.len == 0 || result.last() != `\n` { result.write_u8(`\n`) }
		if excerpt.row_range.end < file.max_row { result.write_string('...\n') }
	}
	result.write_string('`````')
	return result.str()
}
