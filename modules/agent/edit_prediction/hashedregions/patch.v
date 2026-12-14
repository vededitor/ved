// SPDX-License-Identifier: GPL-3.0-or-later
module hashedregions

import modules.agent.edit_prediction.multiregion
import modules.agent.edit_prediction.reorderpatch
import strconv
import modules.agent.edit_prediction.unifieddiff
import modules.agent.edit_prediction.zetaprompt

// Pair tags in encounter order, ignoring an unpaired trailing tag. Blocks have
// no Markdown fences; only one framing newline is removed from each payload.
pub fn parse_output_as_patch(input &zetaprompt.Zeta2PromptInput, output &string, cursor_marker &string) !string {
	end := if output.ends_with(v0615_end_marker) { output.len-v0615_end_marker.len } else { output.len }
	body := text_slice(output, 0, end)
	if trim_rust_space(&body, false) == no_edits { return ''.to_owned() }
	spans := pair_marker_spans(&body)!
	result := build_patch_from_spans(input, &spans, cursor_marker)!
	return string(result.patch).to_owned()
}

fn pair_marker_spans(output &string) ![]MarkerSpan {
	tags := find_all_marker_tags(output)
	if tags.len < 2 { return error('output does not contain a marker-bounded span') }
	mut spans := []MarkerSpan{}
	mut i := 0
	for i+1 < tags.len {
		mut start := tags[i].end
		if start < tags[i+1].start && (*output)[start] == `\n` { start++ }
		content := text_slice(output, start, tags[i+1].start)
		spans << MarkerSpan{ start_id: tags[i].id.clone(), end_id: tags[i+1].id.clone(), content: multiregion.strip_marker_tags(&content) }
		i += 2
	}
	return spans
}

fn find_all_marker_tags(text &string) []FoundTag {
	mut tags := []FoundTag{}
	mut search := 0
	for search <= text.len {
		tail := text_slice(text, search, text.len)
		rel := tail.index(marker_tag_prefix) or { break }
		start := search+rel
		id_start := start+marker_tag_prefix.len
		id_tail := text_slice(text, id_start, text.len)
		suffix_rel := id_tail.index(marker_tag_suffix) or { break }
		id_end := id_start+suffix_rel
		end := id_end+marker_tag_suffix.len
		tags << FoundTag{ id: text_slice(text, id_start, id_end), start: start, end: end }
		search = end
	}
	return tags
}

// Both student and teacher formats resolve against the same full context table.
// Overlap handling is lenient; unknown, reversed, and disjoint-context markers
// are errors. Normalization preserves the original span's newline convention.
pub fn build_patch_from_spans(input &zetaprompt.Zeta2PromptInput, spans &[]MarkerSpan, cursor_marker &string) !PatchResult {
	parsed := merge_contiguous_snippets(input, build_marker_table(input))!
	return patch_with_owned_snippets(input, parsed, spans, cursor_marker)
}

fn patch_with_owned_snippets['a](input &zetaprompt.Zeta2PromptInput, parsed ParseSnippets['a], spans &[]MarkerSpan, cursor_marker &string) !PatchResult {
	defer { drop_owned(parsed) }
	return build_patch_using_snippets(input, &parsed.values, spans, cursor_marker)
}

fn build_patch_using_snippets['a](input &zetaprompt.Zeta2PromptInput, snippets &[]ParseSnippet['a], spans &[]MarkerSpan, cursor_marker &string) !PatchResult {
	mut marker_index := map[string]MarkerPosition{}
	for si in 0 .. snippets.len {
		for mi in 0 .. (*snippets)[si].markers.len {
			marker_index[(*snippets)[si].markers[mi].id.clone()] = MarkerPosition{ snippet_ix: si, offset: (*snippets)[si].markers[mi].offset }
		}
	}
	mut edits := []ParsedSpanEdit{}
	for i in 0 .. spans.len {
		span := &(*spans)[i]
		start := marker_index[span.start_id] or { return error('unknown start marker `${span.start_id}`') }
		end := marker_index[span.end_id] or { return error('unknown end marker `${span.end_id}`') }
		if start.snippet_ix != end.snippet_ix { return error('markers `${span.start_id}` and `${span.end_id}` belong to different context snippets that are not contiguous excerpts of the same file') }
		if start.offset > end.offset { return error('start marker `${span.start_id}` must come before end marker `${span.end_id}`') }
		old_text := (*snippets)[start.snippet_ix].text()
		old_span := text_slice(old_text, start.offset, end.offset)
		cursor_in_span := span.content.index(*cursor_marker)
		mut replacement := OwnedText{ text: span.content.replace(*cursor_marker, '') }
		if old_span.len == 0 {
			if replacement.text.len > 0 && !replacement.text.ends_with('\n') { replacement.text += '\n' }
		} else {
			if old_span.ends_with('\n') && !replacement.text.ends_with('\n') && replacement.text.len > 0 { replacement.text += '\n' }
			if !old_span.ends_with('\n') && replacement.text.ends_with('\n') { replacement.text = text_slice(&replacement.text, 0, replacement.text.len-1) }
		}
		if replacement.text.len > 0 {
			if dropped := detect_trailing_deletion(&old_span, &replacement.text) {
				return error('edit span `${span.start_id}`..`${span.end_id}` looks truncated: the replacement stops before the end marker, which would silently delete:\n${dropped}')
			}
		}
		// The cursor was found before newline normalization, which can remove
		// a byte. Clamp it to the finalized replacement before downstream slicing.
		cursor := if offset := cursor_in_span { ?int(min_int(offset, replacement.text.len)) } else { ?int(none) }
		edits << ParsedSpanEdit{ snippet_ix: start.snippet_ix, range: ByteRange{ start: start.offset, end: end.offset }, new_text: replacement.text.clone(), cursor_offset_in_new_text: cursor }
	}
	return assemble_patch_from_edits(input, snippets, edits)
}

fn assemble_patch_from_edits['a](input &zetaprompt.Zeta2PromptInput, snippets &[]ParseSnippet['a], edits []ParsedSpanEdit) !PatchResult {
	defer { drop_owned(edits) }
	mut order := []int{}.clone()
	for i in 0 .. edits.len {
		index := edit_snippet_index(&edits[i])
		if index !in order { order << index }
	}
	mut diff_output := OwnedText{}
	mut cursor := ?HashRegionCursor(none)
	mut has_cursor := false
	for snippet_ix in order {
		snippet := &(*snippets)[snippet_ix]
		mut sorted := []EditOrder{}.clone()
		for i in 0 .. edits.len { if edits[i].snippet_ix == snippet_ix { sorted << EditOrder{ index: i, start: edit_start(&edits[i]) } } }
		// Rust sort_by_key is stable. Original index breaks equal-start ties.
		sorted.sort_with_compare(fn (a &EditOrder, b &EditOrder) int {
			if a.start < b.start { return -1 }
			if a.start > b.start { return 1 }
			return if a.index < b.index { -1 } else if a.index > b.index { 1 } else { 0 }
		})
		// Keep edits in line order, dropping a range that begins before the
		// previous accepted range ends. Equal zero-length insertions survive.
		mut accepted := []int{}.clone()
		mut last_end := 0
		for item in sorted {
			edit := &edits[item.index]
			if accepted.len > 0 && edit.range.start < last_end { continue }
			last_end = edit.range.end
			accepted << item.index
		}
		old_text := snippet.text()
		location := snippet_path_and_start_row(input, snippet)!
		mut replacement := OwnedText{}
		mut position := 0
		mut cursor_in_new := ?int(none)
		for i in accepted {
			edit := &edits[i]
			replacement.text += text_slice(old_text, position, edit.range.start)
			if offset := edit.cursor_offset_in_new_text { cursor_in_new = replacement.text.len+offset }
			replacement.text += edit.new_text
			position = edit.range.end
		}
		replacement.text += text_slice(old_text, position, old_text.len)
		diff := OwnedText{ text: unifieddiff.unified_diff_with_context(old_text, &replacement.text, location.start_row, location.start_row, 3) }
		if diff.text.len > 0 {
			components := path_components(&location.path)
			path_string := components.join('/')
			diff_output.text += '--- a/${path_string}\n+++ b/${path_string}\n'
			diff_output.text += diff.text
			if !diff_output.text.ends_with('\n') { diff_output.text += '\n' }
		}
		// Each accepted cursor replaces the previous cursor in this snippet;
		// the first snippet containing any cursor supplies the overall result.
		if !has_cursor {
			if offset := cursor_in_new {
				cursor = HashRegionCursor{ path: location.path.clone(), cursor_offset_in_new_text: offset, new_text: replacement.text.clone(), old_text: old_text.clone(), start_row: location.start_row }
				has_cursor = true
			}
		}
	}
	return PatchResult{ patch: diff_output.text.clone(), cursor: cursor }
}

// More than three nonblank deleted tail lines suggest a truncated model output.
fn flag_if_large(deleted_tail &string) ?string {
	lines := reorderpatch.source_lines(deleted_tail)
	mut non_blank := 0
	for i in 0 .. lines.len { if trim_rust_space(&lines[i], false).len > 0 { non_blank++ } }
	if non_blank > 3 { return own_text(trim_rust_space(deleted_tail, true)) }
	return none
}

fn detect_trailing_deletion(old_span &string, new_span &string) ?string {
	// A byte-level prefix check also catches a model stopping mid-line.
	if old_span.starts_with(*new_span) {
		tail := text_slice(old_span, new_span.len, old_span.len)
		return flag_if_large(&tail)
	}
	// Zero-context hunks emit deletions before insertions. A final deletion
	// run directly following its hunk header is a deletion-only group.
	diff := OwnedText{ text: unifieddiff.unified_diff_with_context(old_span, new_span, 0, 0, 0) }
	lines := reorderpatch.source_lines(&diff.text)
	mut deletion_start := lines.len
	for deletion_start > 0 && lines[deletion_start-1].starts_with('-') { deletion_start-- }
	if deletion_start == lines.len || deletion_start == 0 { return none }
	mut deleted := []string{}
	for i in deletion_start .. lines.len { deleted << text_slice(&lines[i], 1, lines[i].len) }
	header := &lines[deletion_start-1]
	if !header.starts_with('@@ -') { return none }
	header_range := text_slice(header, 4, header.len)
	fields := header_range.split(',')
	if fields.len == 0 || fields[0].len == 0 { return none }
	for i in 0 .. fields[0].len {
		byte := fields[0][i]
		if (byte < `0` || byte > `9`) && !(i == 0 && byte == `+` && fields[0].len > 1) { return none }
	}
	old_range_start := strconv.parse_uint(fields[0], 10, 64) or { return none }
	old_lines := reorderpatch.source_lines(old_span)
	// Only deletions that reach the span's last line are suspicious. A middle
	// deletion followed by reproduced context shows the model continued writing.
	if old_range_start+u64(deleted.len)-1 != u64(old_lines.len) { return none }
	joined := deleted.join('\n')
	return flag_if_large(&joined)
}

fn identity_line(row int) u32 { return u32(row) }

// A noncapturing callback avoids raw closure storage. Mapping the candidates to
// their line numbers before calling the sibling disambiguator is equivalent to
// its source callback; the first candidate on the selected row is retained.
fn resolve_hunk_offset(old_text &string, candidates &[]int, start_row u32, expected ?u32) ?int {
	mut rows := []int{}.clone()
	for offset in *candidates {
		prefix := text_slice(old_text, 0, offset)
		rows << int(start_row+u32(count_newlines(&prefix)))
	}
	selected := unifieddiff.disambiguate_by_line_number(&rows, expected, identity_line) or { return none }
	for i in 0 .. rows.len { if rows[i] == selected { return (*candidates)[i] } }
	return none
}

// Emit one block per reachable diff hunk in patch order. Missing files and
// unresolved contexts are skipped independently, preserving partial edits.
pub fn encode_patch_as_output(input &zetaprompt.Zeta2PromptInput, patch &string, cursor_offset ?int, cursor_marker &string) !string {
	lines := reorderpatch.source_lines(patch)
	if lines.len <= 3 { return own_text(no_edits+v0615_end_marker) }
	parsed := merge_contiguous_snippets(input, build_marker_table(input))!
	return encode_with_owned_snippets(input, parsed, patch, cursor_offset, cursor_marker)
}

fn encode_with_owned_snippets['a](input &zetaprompt.Zeta2PromptInput, parsed ParseSnippets['a], patch &string, cursor_offset ?int, cursor_marker &string) !string {
	defer { drop_owned(parsed) }
	return encode_using_snippets(input, &parsed.values, patch, cursor_offset, cursor_marker)
}

fn encode_using_snippets['a](input &zetaprompt.Zeta2PromptInput, snippets &[]ParseSnippet['a], patch &string, cursor_offset ?int, cursor_marker &string) !string {
	mut parser := unifieddiff.new_diff_parser(patch)
	mut blocks := []string{}
	for {
		step := parser.next() or { return error('failed to parse expected patch: ${err.msg()}') }
		event := step.event or { break }
		if event.kind != .hunk { continue }
		mut selected := -1
		mut start_row := u32(0)
		for si in 0 .. snippets.len {
			location := snippet_path_and_start_row(input, &(*snippets)[si]) or { continue }
			if path_equal(&location.path, &event.path) { selected = si; start_row = location.start_row; break }
		}
		if selected < 0 { continue }
		snippet := &(*snippets)[selected]
		old_text := snippet.text()
		mut hunk := event.hunk.clone()
		candidates := unifieddiff.find_context_candidates(old_text, mut hunk)
		hunk_offset := resolve_hunk_offset(old_text, &candidates, start_row, hunk.start_line) or { continue }
		mut replacement := OwnedText{ text: old_text.clone() }
		for ei := hunk.edits.len-1; ei >= 0; ei-- {
			edit := &hunk.edits[ei]
			start := hunk_offset+edit.range.start
			end := hunk_offset+edit.range.end
			prefix := text_slice(&replacement.text, 0, start)
			suffix := text_slice(&replacement.text, end, replacement.text.len)
			replacement.text = prefix+edit.text+suffix
		}
		// The supplied offset is hunk-relative. Map it through each hunk, clamp
		// to its replacement, then let the block encoder check span containment.
		cursor_in_new := if offset := cursor_offset { ?int(min_int(hunk_offset+offset, replacement.text.len)) } else { ?int(none) }
		blocks << encode_from_old_and_new(old_text, &replacement.text, &snippet.markers, cursor_in_new, cursor_marker)!
	}
	if blocks.len == 0 { return own_text(no_edits+v0615_end_marker) }
	return own_text(blocks.join('\n')+v0615_end_marker)
}

fn edit_snippet_index(edit &ParsedSpanEdit) int { return edit.snippet_ix }

fn edit_start(edit &ParsedSpanEdit) int { return edit.range.start }
