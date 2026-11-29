// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

pub fn zeta3_current_file_excerpt[^a](input &^a Zeta3PromptInput) ?CurrentExcerpt[^a] {
	for fi in 0 .. input.editable_context.len {
		file := &input.editable_context[fi]
		if !path_eq(&file.path, &input.cursor_path) { continue }
		for ei in 0 .. file.excerpts.len {
			excerpt := &file.excerpts[ei]
			if excerpt.context_source != .current_file { continue }
			if offset := offset_for_position_in_excerpt(excerpt, input.cursor_position) {
				return CurrentExcerpt[^a]{ excerpt: excerpt, cursor_offset: offset }
			}
		}
	}
	return none
}

pub fn offset_for_position_in_excerpt(excerpt &RelatedExcerpt, position FilePosition) ?int {
	if position.row < excerpt.row_range.start { return none }
	relative_row := int(position.row - excerpt.row_range.start)
	text := excerpt.text.get()
	mut row_start := 0
	for row in 0 .. relative_row + 1 {
		if row == relative_row {
			row_end := row_start + (text[row_start..].index('\n') or { text.len - row_start })
			row_text := &text[row_start..row_end]
			return row_start + floor_char_boundary(row_text, min_int(int(position.column), row_text.len))
		}
		row_start += (text[row_start..].index('\n') or { return none }) + 1
	}
	return none
}

fn excerpts_equal(left &RelatedExcerpt, right &RelatedExcerpt) bool {
	return left.row_range == right.row_range && text_eq(&left.text, &right.text) && left.order == right.order && left.context_source == right.context_source
}

pub fn zeta3_related_files(input &Zeta3PromptInput, current &RelatedExcerpt) []RelatedFile {
	mut result := []RelatedFile{}
	for file in input.editable_context {
		mut excerpts := []RelatedExcerpt{}
		for excerpt in file.excerpts {
			if path_eq(&file.path, &input.cursor_path) && excerpts_equal(&excerpt, current) {
				continue
			}
			excerpts << excerpt.clone()
		}
		if excerpts.len > 0 {
			result << RelatedFile{ path: file.path.clone(), max_row: file.max_row, excerpts: excerpts, in_open_source_repo: file.in_open_source_repo }
		}
	}
	return result
}

pub fn resolve_zeta3_cursor_region[^a](text &^a string, cursor int, syntax &[]ByteRange, format ZetaFormat, adapters &Adapters) !ResolvedRegion[^a] {
	editable_tokens, context_tokens := token_limits_for_format(format)
	ranges := adapters.compute_ranges(text, cursor, syntax, editable_tokens, context_tokens)!
	return adjust_cursor_region(text, cursor, ranges.editable, ranges.context)
}

pub fn resolve_cursor_region[^a](input &^a Zeta2PromptInput, format ZetaFormat, adapters &Adapters) !ResolvedRegion[^a] {
	text := input.cursor_excerpt.get()
	mut editable := ByteRange{}
	mut context := ByteRange{}
	if format == .v0327_single_file {
		limit, _ := token_limits_for_format(format)
		context = ByteRange{0, text.len}
		editable = adapters.compute_single_file_range(text, input.cursor_offset_in_excerpt, limit)!
	} else if syntax := input.syntax_ranges {
		editable_tokens, context_tokens := token_limits_for_format(format)
		ranges := adapters.compute_ranges(text, input.cursor_offset_in_excerpt, &syntax, editable_tokens, context_tokens)!
		editable = ranges.editable
		context = ranges.context
	} else {
		editable, context = excerpt_range_for_format(format, &input.excerpt_ranges)
	}
	return adjust_cursor_region(text, input.cursor_offset_in_excerpt, editable, context)
}

pub fn adjust_cursor_region[^a](text &^a string, cursor int, editable ByteRange, context ByteRange) ResolvedRegion[^a] {
	assert context.start >= 0 && context.start <= editable.start && editable.end <= context.end && context.end <= text.len
	assert editable.start <= cursor && cursor <= editable.end
	return ResolvedRegion[^a]{
		context:        &text[context.start..context.end]
		editable_range: ByteRange{editable.start - context.start, editable.end - context.start}
		context_range:  context
		cursor_offset:  cursor - context.start
	}
}

pub fn offset_range_to_row_range(text &string, range ByteRange) RowRange {
	start := u32(newline_count(&text[..range.start]))
	mut end := start + u32(newline_count(&text[range.start..range.end]))
	if !text[..range.end].ends_with('\n') { end++ }
	return RowRange{start, end}
}

pub fn filter_redundant_excerpts(files []RelatedFile, cursor_path &string, cursor_rows RowRange) []RelatedFile {
	mut result := []RelatedFile{}
	for file in files {
		mut excerpts := []RelatedExcerpt{}
		for excerpt in file.excerpts {
			if !paths_equal(file.path.get(), cursor_path) || excerpt.row_range.start < cursor_rows.start || excerpt.row_range.end > cursor_rows.end {
				excerpts << excerpt.clone()
			}
		}
		if excerpts.len > 0 {
			result << RelatedFile{ path: file.path.clone(), max_row: file.max_row, excerpts: excerpts, in_open_source_repo: file.in_open_source_repo }
		}
	}
	return result
}

pub fn v0211_get_prefill(context &string, editable ByteRange) string {
	region := &context[editable.start..editable.end]
	limit := floor_char_boundary(region, int(f64(region.len) * prefill_ratio))
	prefix := &region[..limit]
	// Qwen2.5-Coder's newline ends a token; consecutive newlines form one
	// token. Include the newline and consume the entire run after it.
	if pos := prefix.last_index('\n') {
		mut end := pos + 1
		for end < region.len && (*region)[end] == `\n` { end++ }
		return region[..end]
	}
	// Without a newline, split before the last space (a word boundary).
	if pos := prefix.last_index(' ') { return prefix[..pos] }
	return prefix.clone()
}

pub fn get_prefill_for_format(format ZetaFormat, context &string, editable ByteRange) string {
	if format == .v0211_prefill { return v0211_get_prefill(context, editable) }
	return ''
}

pub fn get_prefill(input &Zeta2PromptInput, format ZetaFormat, adapters &Adapters) !string {
	region := resolve_cursor_region(input, format, adapters)!
	return get_prefill_for_format(format, region.context, region.editable_range)
}
