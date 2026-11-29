// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

import sync.arc

pub fn assemble_single_file_fim_prompt(context &string, editable ByteRange, cursor_prefix &string, events &[]arc.Arc[Event], max_tokens int) string {
	suffix := seed_build_suffix_section(context, editable)
	cost := estimate_tokens(suffix.len + seed_fim_prefix.len) + estimate_tokens(cursor_prefix.len + seed_fim_middle.len)
	history := format_edit_history_within_budget(events, &seed_file_marker, &edit_history_name, sat_sub(max_tokens, cost), max_edit_event_count_for_format(.v0327_single_file))
	mut prompt := suffix + seed_fim_prefix
	prompt += history
	if history.len > 0 { prompt += '\n' }
	prompt += *cursor_prefix
	prompt += seed_fim_middle
	return prompt
}

pub fn qwen_assemble_fim_prompt(context &string, editable ByteRange, cursor_prefix &string, events &[]arc.Arc[Event], files &[]RelatedFile, max_tokens int) string {
	suffix := qwen_build_suffix_section(context, editable)
	cost := estimate_tokens(cursor_prefix.len + fim_prefix.len) + estimate_tokens(suffix.len + fim_suffix.len + fim_middle.len)
	remaining := sat_sub(max_tokens, cost)
	history := format_edit_history_within_budget(events, &file_separator, &edit_history_name, remaining, max_edit_event_count_for_format(.v0608_qwen_multi_regions))
	related := format_related_files_within_budget(files, &file_separator, &empty_text, sat_sub(remaining, estimate_tokens(history.len + 1)))
	mut prompt := fim_prefix.to_owned()
	prompt += related
	if related.len > 0 { prompt += '\n' }
	prompt += history
	if history.len > 0 { prompt += '\n' }
	prompt += *cursor_prefix
	prompt += suffix
	prompt += fim_middle
	return prompt
}

pub fn seed_assemble_fim_prompt(context &string, editable ByteRange, cursor_prefix &string, events &[]arc.Arc[Event], files &[]RelatedFile, diagnostics &[]ActiveBufferDiagnostic, cursor_row ?u32, max_tokens int) string {
	suffix := seed_build_suffix_section(context, editable)
	cursor_cost := estimate_tokens(suffix.len + seed_fim_prefix.len) + estimate_tokens(cursor_prefix.len + seed_fim_middle.len)
	remaining := sat_sub(max_tokens, cursor_cost)
	history := format_edit_history_within_budget(events, &seed_file_marker, &edit_history_name, remaining, max_edit_event_count_for_format(.v0211_seed_coder))
	after_history := sat_sub(remaining, estimate_tokens(history.len + 1))
	diagnostic_section := format_active_buffer_diagnostics_with_budget(diagnostics, cursor_row, after_history)
	after_diagnostics := sat_sub(after_history, estimate_tokens(diagnostic_section.len + 1))
	related := format_related_files_within_budget(files, &seed_file_marker, &empty_text, after_diagnostics)
	mut prompt := suffix + seed_fim_prefix
	prompt += diagnostic_section
	if diagnostic_section.len > 0 { prompt += '\n' }
	prompt += related
	if related.len > 0 { prompt += '\n' }
	prompt += history
	if history.len > 0 { prompt += '\n' }
	prompt += *cursor_prefix
	prompt += seed_fim_middle
	return prompt
}

pub fn seed_format_prompt_with_budget(path &string, context &string, editable ByteRange, cursor int, events &[]arc.Arc[Event], files &[]RelatedFile, diagnostics &[]ActiveBufferDiagnostic, max_tokens int) string {
	prefix := seed_build_cursor_prefix_section(path, context, editable, cursor)
	return seed_assemble_fim_prompt(context, editable, &prefix, events, files, diagnostics, none, max_tokens)
}

pub fn format_resolved_prompt_with_budget(format ZetaFormat, path &string, context &string, editable ByteRange, cursor int, events &[]arc.Arc[Event], files &[]RelatedFile, diagnostics &[]ActiveBufferDiagnostic, cursor_row ?u32, max_tokens int, adapters &Adapters) !OptionalText {
	mut section := TextBuffer{ text: '' }
	write_cursor_excerpt_section_for_format(format, mut section, path, context, editable, cursor, adapters)!
	margin := apply_prompt_budget_margin(max_tokens)
	mut prompt := ''
	match format {
		.v0211_seed_coder, .v0331_seed_coder_model_py, .v0304_seed_no_edits,
		.v0306_seed_multi_regions, .v0316_seed_multi_regions, .v0318_seed_multi_regions,
		.v0317_seed_multi_regions, .v0420_diagnostics {
			if format == .v0420_diagnostics {
				prompt = seed_assemble_fim_prompt(context, editable, &section.text, events, files, diagnostics, cursor_row, margin)
			} else {
				empty := []ActiveBufferDiagnostic{}
				prompt = seed_assemble_fim_prompt(context, editable, &section.text, events, files, &empty, cursor_row, margin)
			}
		}
		.v0608_qwen_multi_regions {
			prompt = qwen_assemble_fim_prompt(context, editable, &section.text, events, files, margin)
		}
		.v0327_single_file {
			prompt = assemble_single_file_fim_prompt(context, editable, &section.text, events, margin)
		}
		else {
			remaining := sat_sub(margin, estimate_tokens(section.text.len))
			history := format_edit_history_within_budget(events, &file_separator, &legacy_edit_history_name, remaining, max_edit_event_count_for_format(format))
			related := format_related_files_within_budget(files, &file_separator, &empty_text, sat_sub(remaining, estimate_tokens(history.len)))
			prompt = related + history + section.text
		}
	}
	if estimate_tokens(prompt.len) > max_tokens { return OptionalText{} }
	return OptionalText{ value: prompt }
}

pub fn format_zeta_prompt(input &Zeta2PromptInput, format ZetaFormat, adapters &Adapters) !OptionalText {
	return format_prompt_with_budget_for_format(input, format, max_prompt_tokens_for_format(format), adapters)
}

pub fn format_prompt_with_budget_for_format(input &Zeta2PromptInput, format ZetaFormat, max_tokens int, adapters &Adapters) !OptionalText {
	if format == .v0615_hash_regions {
		return format_hash_regions_prompt_with_budget(input, apply_prompt_budget_margin(max_tokens), adapters)
	}
	region := resolve_cursor_region(input, format, adapters)!
	files := input.related_files or { []RelatedFile{} }
	mut selected := []RelatedFile{}
	if start_row := input.excerpt_start_row {
		relative := offset_range_to_row_range(input.cursor_excerpt.get(), region.context_range)
		selected = filter_redundant_excerpts(files.clone(), input.cursor_path.get(), RowRange{relative.start + start_row, relative.end + start_row})
	} else {
		selected = files.clone()
	}
	mut cursor_row := ?u32(none)
	if start := input.excerpt_start_row {
		text := input.cursor_excerpt.get()
		cursor_row = start + u32(newline_count(&text[..region.context_range.start + region.cursor_offset]))
	}
	return format_resolved_prompt_with_budget(format, input.cursor_path.get(), region.context, region.editable_range, region.cursor_offset, &input.events, &selected, &input.active_buffer_diagnostics, cursor_row, max_tokens, adapters)
}

pub fn format_zeta3_prompt(input &Zeta3PromptInput, format ZetaFormat, adapters &Adapters) !OptionalText {
	if format != .v0318_seed_multi_regions { return OptionalText{} }
	current := zeta3_current_file_excerpt(input) or { return OptionalText{} }
	region := resolve_zeta3_cursor_region(current.excerpt.text.get(), current.cursor_offset, &input.syntax_ranges, format, adapters)!
	relative := offset_range_to_row_range(current.excerpt.text.get(), region.context_range)
	rows := RowRange{current.excerpt.row_range.start + relative.start, current.excerpt.row_range.start + relative.end}
	files := filter_redundant_excerpts(zeta3_related_files(input, current.excerpt), input.cursor_path.get(), rows)
	return format_resolved_prompt_with_budget(format, input.cursor_path.get(), region.context, region.editable_range, region.cursor_offset, &input.events, &files, &input.active_buffer_diagnostics, input.cursor_position.row, max_prompt_tokens_for_format(format), adapters)
}

struct RenderedExcerpt implements IClone {
	file_ix    int
	excerpt_ix int
	order      int
	rendered   string
}

pub fn format_hash_region_related_files_within_budget(input &Zeta2PromptInput, table &[]SnippetMarkers, cursor RelatedFileCursor, max_tokens int, adapters &Adapters) !OptionalText {
	files := input.related_files or { return OptionalText{} }
	mut candidate_build := []RenderedExcerpt{}
	mut required_ix := -1
	for fi, file in files {
		for ei, excerpt in file.excerpts {
			mut rendered := TextBuffer{ text: '' }
			if mi := marker_table_index(table, fi, ei) {
				mut cursor_offset := ?int(none)
				if fi == cursor.file_ix && ei == cursor.excerpt_ix {
					cursor_offset = cursor.offset_in_excerpt
				}
				rendered.text = adapters.render_hash_snippet(excerpt.text.get(), &table[mi].markers, cursor_offset, &cursor_marker)!
			} else {
				rendered.text = excerpt.text.get().clone()
			}
			ensure_newline(mut rendered)
			if fi == cursor.file_ix && ei == cursor.excerpt_ix { required_ix = candidate_build.len }
			candidate_build << RenderedExcerpt{fi, ei, excerpt.order, rendered.text}
		}
	}
	candidates := candidate_build
	if required_ix < 0 { return OptionalText{} }
	mut headers := []string{}
	for file in files {
		path := adapters.related_patch_path(input.cursor_path.get(), file.path.get())!
		headers << '${seed_file_marker}${path}\n'
	}
	mut included := []bool{len: candidates.len}
	mut file_included := []bool{len: files.len}
	required := &candidates[required_ix]
	mut total := estimate_tokens(headers[required.file_ix].len + required.rendered.len)
	if total > max_tokens { return OptionalText{} }
	included[required_ix] = true
	file_included[required.file_ix] = true
	mut priorities := []ExcerptCandidate{}
	for ci, c in candidates { priorities << ExcerptCandidate{c.file_ix, ci, c.order} }
	// Candidates are initially in file/excerpt order; sorting by file and the
	// original candidate index has the same tie order as file/excerpt indices.
	priorities.sort_with_compare(compare_candidate_priority)
	for priority in priorities {
		ci := priority.excerpt_ix
		if included[ci] { continue }
		candidate := &candidates[ci]
		header_cost := if file_included[candidate.file_ix] {
			0
		} else {
			estimate_tokens(headers[candidate.file_ix].len)
		}
		cost := estimate_tokens(candidate.rendered.len)
		// Hash regions skip oversized optional candidates, unlike regular context.
		if total + header_cost + cost > max_tokens { continue }
		total += header_cost + cost
		included[ci] = true
		file_included[candidate.file_ix] = true
	}
	mut result := ''
	mut last_file := -1
	for ci, candidate in candidates {
		if !included[ci] { continue }
		if last_file != candidate.file_ix {
			result += headers[candidate.file_ix]
			last_file = candidate.file_ix
		}
		result += candidate.rendered
		file := &files[candidate.file_ix]
		excerpt := &file.excerpts[candidate.excerpt_ix]
		mut next_start := ?u32(none)
		for ni in ci + 1 .. candidates.len {
			next := &candidates[ni]
			if included[ni] && next.file_ix == candidate.file_ix {
				next_start = u32(0) + file.excerpts[next.excerpt_ix].row_range.start
				break
			}
		}
		if rows_omitted_after_excerpt(excerpt, next_start, file.max_row) { result += '...\n' }
	}
	return OptionalText{ value: result }
}

pub fn format_hash_regions_prompt_with_budget(input &Zeta2PromptInput, max_tokens int, adapters &Adapters) !OptionalText {
	context := adapters.hash_context(input)!
	cursor := context.cursor or { return OptionalText{} }
	_ := marker_table_index(&context.marker_table, cursor.file_ix, cursor.excerpt_ix) or { return OptionalText{} }
	fixed := estimate_tokens(seed_fim_suffix.len + 1 + seed_fim_prefix.len + seed_fim_middle.len)
	rendered := format_hash_region_related_files_within_budget(input, &context.marker_table, cursor, sat_sub(max_tokens, fixed), adapters)!
	section := rendered.value or { return OptionalText{} }
	mut prompt := TextBuffer{ text: '${seed_fim_suffix}\n${seed_fim_prefix}' }
	prompt.text += section
	ensure_newline(mut prompt)
	prompt.text += seed_fim_middle
	return OptionalText{ value: prompt.text }
}
