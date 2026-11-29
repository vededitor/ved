// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

import sync.arc

// Mirrors native Path::components on POSIX. Paths supplied by a host use the
// native lossy UTF-8 display form; a leading root is its own '/' component.
fn path_components(path &string) []string {
	mut result := []string{}
	if path.starts_with('/') { result << '/' }
	for i, component in path.split('/') {
		if component.len == 0 { continue }
		if component == '.' && (i > 0 || path.starts_with('/')) { continue }
		result << component.clone()
	}
	return result
}

fn paths_equal(left &string, right &string) bool {
	return path_components(left) == path_components(right)
}

fn path_eq(left &SharedText, right &SharedText) bool {
	return paths_equal(left.get(), right.get())
}

pub fn write_path_as_unix_str(mut prompt TextBuffer, path &string) {
	for component in path_components(path) {
		prompt.text += '/'
		prompt.text += component
	}
}

pub fn write_event(mut prompt TextBuffer, event &Event) {
	if event.predicted { prompt.text += '// User accepted prediction:\n' }
	prompt.text += '--- a'
	write_path_as_unix_str(mut prompt, event.old_path.get())
	prompt.text += '\n+++ b'
	write_path_as_unix_str(mut prompt, event.path.get())
	prompt.text += '\n'
	prompt.text += event.diff
}

pub fn format_edit_history_within_budget(events &[]arc.Arc[Event], file_marker &string, name &string, max_tokens int, max_events int) string {
	header := '${*file_marker}${*name}\n'
	mut total := estimate_tokens(header.len)
	if total >= max_tokens { return '' }
	mut event_strings := []string{}
	mut i := events.len - 1
	for i >= 0 && event_strings.len < max_events {
		mut rendered := TextBuffer{ text: '' }
		write_event(mut rendered, events[i].get())
		cost := estimate_tokens(rendered.text.len)
		if total + cost > max_tokens { break }
		total += cost
		event_strings << rendered.text
		i--
	}
	if event_strings.len == 0 { return '' }
	mut result := TextBuffer{ text: header.clone() }
	for j := event_strings.len - 1; j >= 0; j-- { result.text += event_strings[j] }
	return result.text
}

pub fn excerpt_rendered_tokens(excerpt &RelatedExcerpt, max_row u32) int {
	text := excerpt.text.get()
	return estimate_tokens(text.len + (if text.ends_with('\n') { 0 } else { 1 }) + (if excerpt.row_range.end < max_row {
		4
	} else {
		0
	}))
}

struct ExcerptCandidate {
	file_ix    int
	excerpt_ix int
	order      int
}

fn compare_candidate_priority(a &ExcerptCandidate, b &ExcerptCandidate) int {
	if a.order != b.order { return if a.order < b.order { -1 } else { 1 } }
	return compare_candidate_location(a, b)
}

fn compare_candidate_location(a &ExcerptCandidate, b &ExcerptCandidate) int {
	if a.file_ix != b.file_ix { return if a.file_ix < b.file_ix { -1 } else { 1 } }
	return if a.excerpt_ix < b.excerpt_ix {
		-1
	} else if a.excerpt_ix > b.excerpt_ix {
		1
	} else {
		0
	}
}

pub fn format_related_files_within_budget(files &[]RelatedFile, prefix &string, suffix &string, max_tokens int) string {
	mut candidates := []ExcerptCandidate{}
	// Precompute file headers and costs before priority selection.
	mut headers := []string{}
	for fi, file in files {
		headers << '${*prefix}${*file.path.get()}\n'
		for ei, excerpt in file.excerpts { candidates << ExcerptCandidate{fi, ei, excerpt.order} }
	}
	candidates.sort_with_compare(compare_candidate_priority)
	mut total := 0
	mut count := 0
	mut included := []bool{len: files.len}
	for candidate in candidates {
		file := &(*files)[candidate.file_ix]
		excerpt := &file.excerpts[candidate.excerpt_ix]
		header_cost := if included[candidate.file_ix] {
			0
		} else {
			estimate_tokens(headers[candidate.file_ix].len + suffix.len)
		}
		cost := excerpt_rendered_tokens(excerpt, file.max_row)
		// Preserve source priority: stop at the first excerpt that cannot fit.
		if total + header_cost + cost > max_tokens { break }
		total += header_cost + cost
		included[candidate.file_ix] = true
		count++
	}
	candidates.trim(count)
	candidates.sort_with_compare(compare_candidate_location)
	// Render chosen excerpts in original file order, independent of priority.
	mut result := TextBuffer{}
	mut last_file := -1
	for ci, candidate in candidates {
		if last_file != candidate.file_ix {
			if last_file >= 0 { result.text += *suffix }
			result.text += headers[candidate.file_ix]
			last_file = candidate.file_ix
		}
		file := &(*files)[candidate.file_ix]
		excerpt := &file.excerpts[candidate.excerpt_ix]
		result.text += *excerpt.text.get()
		ensure_newline(mut result)
		mut next_start := ?u32(none)
		if ci + 1 < candidates.len && candidates[ci + 1].file_ix == candidate.file_ix {
			next_start = u32(file.excerpts[candidates[ci + 1].excerpt_ix].row_range.start)
		}
		if rows_omitted_after_excerpt(excerpt, next_start, file.max_row) { result.text += '...\n' }
	}
	return result.text
}

// Omitted rows before the next selected excerpt (or EOF) require an ellipsis.
pub fn rows_omitted_after_excerpt(excerpt &RelatedExcerpt, next ?u32, max_row u32) bool {
	return excerpt.row_range.end < (next or { max_row })
}

pub fn write_related_files(mut prompt TextBuffer, files &[]RelatedFile) []ByteRange {
	mut ranges := []ByteRange{}
	for file in files {
		start := prompt.text.len
		prompt.text += '${file_separator}${*file.path.get()}\n'
		for ei, excerpt in file.excerpts {
			prompt.text += *excerpt.text.get()
			ensure_newline(mut prompt)
			mut next := ?u32(none)
			if ei + 1 < file.excerpts.len { next = file.excerpts[ei + 1].row_range.start }
			if rows_omitted_after_excerpt(&excerpt, next, file.max_row) { prompt.text += '...\n' }
		}
		ranges << ByteRange{start, prompt.text.len}
	}
	return ranges
}

struct DiagnosticCandidate {
	index    int
	distance u64
}

fn compare_diagnostic(a &DiagnosticCandidate, b &DiagnosticCandidate) int {
	return if a.distance < b.distance {
		-1
	} else if a.distance > b.distance {
		1
	} else {
		a.index - b.index
	}
}

fn row_distance(a u32, b u32) u64 { return if a > b { u64(a - b) } else { u64(b - a) } }

pub fn format_active_buffer_diagnostics_with_budget(diagnostics &[]ActiveBufferDiagnostic, cursor_row ?u32, budget int) string {
	if diagnostics.len == 0 || budget == 0 { return '' }
	mut indices := []DiagnosticCandidate{}
	for i, d in diagnostics {
		mut distance := u64(0)
		if row := cursor_row {
			distance = row_distance(row, d.snippet_buffer_row_range.start) + row_distance(row, d.snippet_buffer_row_range.end)
		}
		indices << DiagnosticCandidate{i, distance}
	}
	// Only the ten closest diagnostics are rendered. Sorting small scalar keys
	// is equivalent to source partial selection followed by prefix sorting.
	if cursor_row != none { indices.sort_with_compare(compare_diagnostic) }
	if indices.len > 10 { indices.trim(10) }
	mut output := '${seed_file_marker}diagnostics\n'
	mut used := estimate_tokens(output.len)
	if used > budget { return '' }
	mut included := 0
	for candidate in indices {
		d := &(*diagnostics)[candidate.index]
		snippet := clamp_text_to_token_count(&d.snippet, 256)
		section := if snippet.len == 0 {
			'*${d.message}*\n'
		} else {
			'*${d.message}*:\n```\n${*snippet}${if snippet.len < d.snippet.len { '...' } else { '' }}\n```\n'
		}
		cost := estimate_tokens(section.len)
		if used + cost > budget { break }
		output += section
		used += cost
		included++
	}
	return if included == 0 { '' } else { output }
}
