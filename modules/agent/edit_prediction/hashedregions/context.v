// SPDX-License-Identifier: GPL-3.0-or-later
module hashedregions

import modules.agent.edit_prediction.zetaprompt

fn path_equal(a &string, b &string) bool {
	return path_equal_for(a, b, native_path_flavor())
}

fn path_equal_for(a &string, b &string, flavor PathFlavor) bool {
	return path_starts_with_for(a, b, flavor) && path_starts_with_for(b, a, flavor)
}

pub fn related_file_patch_path(cursor_path &string, related_path &string) string {
	return related_file_patch_path_for(cursor_path, related_path, native_path_flavor())
}

fn related_file_patch_path_for(cursor_path &string, related_path &string, flavor PathFlavor) string {
	cursor := lexical_path(cursor_path, flavor)
	related := lexical_path(related_path, flavor)
	mut stripped := OwnedText{}
	for i in 1 .. related.parts.len {
		stripped.text = path_join_for(&stripped.text, &related.parts[i].value, flavor)
	}
	if path_equal_for(&stripped.text, cursor_path, flavor) { return string(stripped.text).to_owned() }
	mut equal_first := false
	if cursor.parts.len > 0 && related.parts.len > 0 {
		if cursor.parts[0].kind == related.parts[0].kind {
			equal_first = if related.parts[0].kind == .prefix {
				cursor.prefix == related.prefix && cursor.prefix_identity == related.prefix_identity
			} else { cursor.parts[0].value == related.parts[0].value }
		}
	}
	if related.parts.len > 1 && !equal_first { return string(stripped.text).to_owned() }
	return related_path.clone()
}

fn line_start_offset(text &string, row int) ?int {
	mut offset := 0
	for _ in 0 .. row {
		tail := text_slice(text, offset, text.len)
		offset += (tail.index('\n') or { return none }) + 1
	}
	return offset
}

pub fn locate_cursor_in_related_files(input &zetaprompt.Zeta2PromptInput) ?RelatedFileCursor {
	files := input.related_files or { return none }
	start_row := input.excerpt_start_row or { return none }
	cursor_offset := input.cursor_offset_in_excerpt
	cursor_text := input.cursor_excerpt.get()
	if cursor_offset < 0 || cursor_offset > cursor_text.len || !char_boundary(cursor_text, cursor_offset) { return none }
	prefix := text_slice(cursor_text, 0, cursor_offset)
	cursor_row := start_row + u32(count_newlines(&prefix))
	line_prefix := (prefix.last_index('\n') or { -1 }) + 1
	cursor_column := cursor_offset-line_prefix
	for file_ix in 0 .. files.len {
		file := &files[file_ix]
		path := related_file_patch_path(input.cursor_path.get(), file.path.get())
		if !path_equal(&path, input.cursor_path.get()) { continue }
		for excerpt_ix in 0 .. file.excerpts.len {
			excerpt := &file.excerpts[excerpt_ix]
			if cursor_row < excerpt.row_range.start || cursor_row > excerpt.row_range.end { continue }
			text := excerpt.text.get()
			// A malformed row range aborts this lookup, matching Rust's `?`.
			line_start := line_start_offset(text, int(cursor_row-excerpt.row_range.start)) or { return none }
			tail := text_slice(text, line_start, text.len)
			mut line_len := tail.index('\n') or { tail.len }
			if line_len < tail.len && line_len > 0 && tail[line_len-1] == `\r` { line_len-- }
			if cursor_column <= line_len { return RelatedFileCursor{ file_ix: file_ix, excerpt_ix: excerpt_ix, offset_in_excerpt: line_start+cursor_column } }
		}
	}
	return none
}

fn cursor_is_covered(input &zetaprompt.Zeta2PromptInput) bool {
	if _ := locate_cursor_in_related_files(input) { return true }
	return false
}

// The shared input DTO has immutable public fields. Rebuilding its outer value
// retains the source's Arc payloads and transfers the replacement excerpt vector.
fn input_with_related_files(input &zetaprompt.Zeta2PromptInput, files []zetaprompt.RelatedFile) zetaprompt.Zeta2PromptInput {
	return zetaprompt.Zeta2PromptInput{
		cursor_path: input.cursor_path.clone()
		cursor_excerpt: input.cursor_excerpt.clone()
		cursor_offset_in_excerpt: input.cursor_offset_in_excerpt
		excerpt_start_row: input.excerpt_start_row
		events: input.events.clone()
		related_files: files
		active_buffer_diagnostics: input.active_buffer_diagnostics.clone()
		excerpt_ranges: input.excerpt_ranges
		syntax_ranges: if ranges := input.syntax_ranges { ?[]zetaprompt.ByteRange(ranges.clone()) } else { ?[]zetaprompt.ByteRange(none) }
		in_open_source_repo: input.in_open_source_repo
		can_collect_data: input.can_collect_data
		repo_url: if url := input.repo_url { ?string(url.clone()) } else { ?string(none) }
	}
}

fn synthesized_related_files(input &zetaprompt.Zeta2PromptInput, start_row u32) []zetaprompt.RelatedFile {
	cursor_text := input.cursor_excerpt.get()
	end_row := start_row + u32(count_newlines(cursor_text))
	synthesized := zetaprompt.RelatedExcerpt{
		row_range: zetaprompt.RowRange{ start: start_row, end: end_row }
		text: input.cursor_excerpt.clone()
		order: 0
		context_source: .current_file
	}
	old := input.related_files or { []zetaprompt.RelatedFile{} }
	mut matching := -1
	for i in 0 .. old.len {
		path := related_file_patch_path(input.cursor_path.get(), old[i].path.get())
		if path_equal(&path, input.cursor_path.get()) { matching = i; break }
	}
	mut files := []zetaprompt.RelatedFile{}
	if matching < 0 {
		files << zetaprompt.RelatedFile{ path: input.cursor_path.clone(), max_row: end_row, excerpts: [synthesized.clone()], in_open_source_repo: input.in_open_source_repo }
	}
	for i in 0 .. old.len {
		if i == matching {
			files << zetaprompt.RelatedFile{
				path: old[i].path.clone()
				max_row: if old[i].max_row > end_row { old[i].max_row } else { end_row }
				excerpts: [synthesized.clone()]
				in_open_source_repo: old[i].in_open_source_repo
			}
		} else { files << old[i].clone() }
	}
	return files.clone()
}

// Synthesize cursor coverage only when it is missing. Existing cursor-file
// excerpts are replaced, preventing overlapping windows with conflicting tags.
pub fn ensure_cursor_file_excerpt(mut input zetaprompt.Zeta2PromptInput) bool {
	if cursor_is_covered(&input) { return true }
	start_row := input.excerpt_start_row or { return false }
	if input.cursor_excerpt.get().len == 0 { return false }
	files := synthesized_related_files(&input, start_row)
	replacement := input_with_related_files(&input, files)
	unsafe { *(&input) = replacement }
	// Confirm coverage after synthesis, including the invalid-offset case.
	return cursor_is_covered(&input)
}

fn take_snippet(mut table []SnippetMarkers) SnippetMarkers { return table.pop_left() }
fn take_marker(mut markers []Marker) Marker { return markers.pop_left() }

// Marker tables are consumed. Untouched snippets retain their input loan and
// shared text; only adjacency (file, excerpt index, and row) creates owned text.
pub fn merge_contiguous_snippets['a](input &'a zetaprompt.Zeta2PromptInput, marker_table []SnippetMarkers) !ParseSnippets['a] {
	values := merge_owned_marker_table(input, MarkerTableOwner{ values: marker_table })!
	return ParseSnippets['a]{ input: prompt_reference(input), values: values }
}

fn merge_owned_marker_table['a](input &'a zetaprompt.Zeta2PromptInput, marker_table MarkerTableOwner) ![]ParseSnippet['a] {
	files := input.related_files or { return error('prompt inputs are missing related files') }
	mut table := marker_table
	defer { drop_owned(table) }
	mut snippets := []ParseSnippet['a]{}
	for table.values.len > 0 {
		mut source := take_snippet(mut table.values)
		if source.file_ix < 0 || source.file_ix >= files.len { return error('related file index out of range') }
		file := &files[source.file_ix]
		if source.excerpt_ix < 0 || source.excerpt_ix >= file.excerpts.len { return error('related excerpt index out of range') }
		excerpt := &file.excerpts[source.excerpt_ix]
		last := snippets.len-1
		if last >= 0 && snippets[last].file_ix == source.file_ix && snippets[last].last_excerpt_ix+1 == source.excerpt_ix && snippets[last].end_row == excerpt.row_range.start {
			if snippets[last].is_borrowed {
				snippets[last].owned_text = snippets[last].borrowed_text.get().clone()
				snippets[last].is_borrowed = false
			}
			if snippets[last].owned_text.len > 0 && !snippets[last].owned_text.ends_with('\n') { snippets[last].owned_text += '\n' }
			base := snippets[last].owned_text.len
			snippets[last].owned_text += *excerpt.text.get()
			for source.markers.len > 0 {
				mut marker := take_marker(mut source.markers)
				marker.offset += base
				snippets[last].markers << marker
			}
			snippets[last].last_excerpt_ix = source.excerpt_ix
			snippets[last].end_row = excerpt.row_range.end
		} else {
			mut markers := []Marker{}
			for source.markers.len > 0 { markers << take_marker(mut source.markers) }
			snippets << ParseSnippet['a]{
				input: prompt_reference(input), borrowed_text: excerpt.text.clone()
				file_ix: source.file_ix, first_excerpt_ix: source.excerpt_ix, last_excerpt_ix: source.excerpt_ix, end_row: excerpt.row_range.end
				is_borrowed: true, markers: markers
			}
		}
	}
	return snippets
}

fn snippet_path_and_start_row['a](input &zetaprompt.Zeta2PromptInput, snippet &ParseSnippet['a]) !PathAndRow {
	files := input.related_files or { return error('prompt inputs are missing related files') }
	if snippet.file_ix < 0 || snippet.file_ix >= files.len { return error('related file index out of range') }
	file := &files[snippet.file_ix]
	if snippet.first_excerpt_ix < 0 || snippet.first_excerpt_ix >= file.excerpts.len { return error('related excerpt index out of range') }
	return PathAndRow{ path: related_file_patch_path(input.cursor_path.get(), file.path.get()), start_row: file.excerpts[snippet.first_excerpt_ix].row_range.start }
}

fn prompt_reference['a](input &'a zetaprompt.Zeta2PromptInput) &'a zetaprompt.Zeta2PromptInput { return input }
