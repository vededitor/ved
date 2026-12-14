// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

pub struct VariableEdit implements IClone {
pub:
	range ByteRange
	text  string
}

// Prefix/suffix context locates the variable editable range at line boundaries.
pub fn apply_variable_edit(context &string, output &string) !VariableEdit {
	mut middle_len := fim_middle.len + 1
	middle := output.index('${fim_middle}\n') or {
		middle_len = fim_middle.len
		output.index(fim_middle) or { return error('missing <|fim_middle|> in model output') }
	}
	prefix := &output[..middle]
	rest := &output[middle + middle_len..]
	mut suffix_len := fim_suffix.len + 1
	mut has_suffix := true
	suffix_at := rest.index('${fim_suffix}\n') or {
		suffix_len = fim_suffix.len
		rest.index(fim_suffix) or {
			has_suffix = false
			rest.len
		}
	}
	new_text := &rest[..suffix_at]
	mut suffix_start := if has_suffix { suffix_at + suffix_len } else { rest.len }
	if prefix.len == 0 && suffix_start < rest.len && (*rest)[suffix_start] == `\n` {
		suffix_start++
	}
	suffix := &rest[suffix_start..]
	prefix_offset := (find_substring_at_line_boundary(context, prefix) or { return error('could not locate prefix lines') }) + prefix.len
	suffix_offset := if suffix.len == 0 {
		context.len
	} else {
		(find_substring_at_line_boundary(&context[prefix_offset..], suffix) or { return error('could not locate suffix lines') }) + prefix_offset
	}
	return VariableEdit{ range: ByteRange{prefix_offset, suffix_offset}, text: new_text.clone() }
}

pub fn find_substring_at_line_boundary(haystack &string, needle &string) ?int {
	if needle.len == 0 { return 0 }
	mut search := 0
	for search <= haystack.len {
		found := haystack[search..].index(*needle) or { return none }
		offset := search + found
		if offset == 0 || (*haystack)[offset - 1] == `\n` { return offset }
		// Rust match_indices advances by the complete non-overlapping match.
		search = offset + needle.len
	}
	return none
}

pub struct ParsedEdit implements IClone {
pub mut:
	range ByteRange
	text  string
}

pub struct ParsedHunk implements IClone {
pub mut:
	old_context string
	edits       []ParsedEdit
}

// Old context interleaves unchanged and deleted lines. Replacement ranges are
// byte coordinates in that original context, so edits apply in reverse order.
pub fn parse_hunks(patch &string) []ParsedHunk {
	mut hunks := []ParsedHunk{}
	mut active := false
	mut current := ParsedHunk{}
	for line in rust_lines(patch) {
		if line.starts_with('@@') {
			if active && (current.old_context.len > 0 || current.edits.len > 0) {
				hunks << current.clone()
			}
			current = ParsedHunk{}
			active = true
		} else if line.starts_with('---') || line.starts_with('+++') {
			continue
		} else if active {
			if line.starts_with('+') {
				added := line[1..]
				pos := current.old_context.len
				last := current.edits.len - 1
				if last >= 0 && current.edits[last].range.end == pos {
					current.edits[last].text += added + '\n'
					continue
				}
				current.edits << ParsedEdit{ range: ByteRange{pos, pos}, text: added + '\n' }
			} else if line.starts_with('-') {
				start := current.old_context.len
				current.old_context += line[1..] + '\n'
				end := current.old_context.len
				last := current.edits.len - 1
				if last >= 0 && current.edits[last].range.end == start {
					current.edits[last].range = ByteRange{current.edits[last].range.start, end}
					continue
				}
				current.edits << ParsedEdit{ range: ByteRange{start, end}, text: '' }
			} else {
				context := if line.starts_with(' ') { line[1..] } else { line.clone() }
				current.old_context += context + '\n'
			}
		}
	}
	if active && (current.old_context.len > 0 || current.edits.len > 0) { hunks << current.clone() }
	return hunks
}

pub fn count_line_pattern_matches(range ByteRange, lines &[]string) int {
	length := range.end - range.start
	mut count := 0
	for offset in 0 .. lines.len - length + 1 {
		mut matches := true
		for i in 0 .. length {
			if lines[offset + i] != lines[range.start + i] {
				matches = false
				break
			}
		}
		if matches { count++ }
	}
	return count
}

// Resolve the diff by matching its old context instead of trusting line numbers,
// then choose a uniquely identifying two-line (or expanded) surrounding context.
pub fn patch_to_variable_edit_output(old_text &string, patch &string, cursor_offset ?int) !string {
	hunks := parse_hunks(patch)
	if hunks.len == 0 { return '' }
	mut new_text := old_text.clone()
	mut search_from := 0
	mut first_hunk_pos := ?int(none)
	for hunk in hunks {
		pos := search_from + (new_text[search_from..].index(hunk.old_context) or { return error('could not locate hunk context in text') })
		if first_hunk_pos == none { first_hunk_pos = pos }
		// Reverse edits keep original byte positions valid.
		for i := hunk.edits.len - 1; i >= 0; i-- {
			edit := &hunk.edits[i]
			start := pos + edit.range.start
			end := pos + edit.range.end
			new_text = new_text[..start] + edit.text + new_text[end..]
		}
		mut region_len := hunk.old_context.len
		for edit in hunk.edits { region_len += edit.text.len - (edit.range.end - edit.range.start) }
		search_from = pos + region_len
	}
	old_lines := rust_lines(old_text)
	new_lines := rust_lines(&new_text)
	mut first_changed := 0
	for first_changed < min_int(old_lines.len, new_lines.len) && old_lines[first_changed] == new_lines[first_changed] {
		first_changed++
	}
	max_suffix := min_int(old_lines.len, new_lines.len) - first_changed
	mut common_suffix := 0
	for common_suffix < max_suffix && old_lines[old_lines.len - 1 - common_suffix] == new_lines[new_lines.len - 1 - common_suffix] {
		common_suffix++
	}
	old_end := old_lines.len - common_suffix
	new_end := new_lines.len - common_suffix
	if first_changed == old_end && first_changed == new_end { return '' }
	mut merged := ''
	for i in first_changed .. new_end { merged += new_lines[i] + '\n' }
	// Cursor offset is relative to the first hunk's NEW content. Rebase it into
	// the changed line span, excluding unchanged context outside that span.
	if hunk_offset := cursor_offset {
		absolute := (first_hunk_pos or { 0 }) + hunk_offset
		mut merged_start := 0
		for i in 0 .. first_changed { merged_start += new_lines[i].len + 1 }
		if absolute >= merged_start {
			relative := absolute - merged_start
			if relative <= merged.len {
				merged = merged[..relative] + cursor_marker + merged[relative..]
			}
		}
	}
	mut prefix_start := sat_sub(first_changed, 2)
	mut suffix_end := min_int(old_end + 2, old_lines.len)
	// Expand prefix and suffix until each uniquely identifies its location.
	for prefix_start > 0 {
		if count_line_pattern_matches(ByteRange{prefix_start, first_changed}, &old_lines) > 1 {
			prefix_start--
		} else {
			break
		}
	}
	for suffix_end < old_lines.len {
		if count_line_pattern_matches(ByteRange{old_end, suffix_end}, &old_lines) > 1 {
			suffix_end++
		} else {
			break
		}
	}
	mut output := ''
	for i in prefix_start .. first_changed { output += old_lines[i] + '\n' }
	output += '${fim_middle}\n'
	output += merged
	output += '${fim_suffix}\n'
	for i in old_end .. suffix_end { output += old_lines[i] + '\n' }
	return output
}
