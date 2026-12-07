// SPDX-License-Identifier: GPL-3.0-or-later
module languagetextdiff


pub struct LineChange {
pub:
	before Range
	after  Range
}

pub type LineDiffAdapter = fn (&[]string, &[]string) []LineChange

// Compute a unified diff with zero-based line offsets in hunk headers and a
// configurable number of context lines around each change.
pub fn unified_diff_with_context(old_text &string, new_text &string, old_start_line u32, new_start_line u32, context_lines u32) string {
	return unified_diff_with_context_using(old_text, new_text, old_start_line, new_start_line, context_lines, line_diff_adapter)
}

// Native imara_diff may be connected here without changing any builder behavior.
pub fn unified_diff_with_context_using(old_text &string, new_text &string, old_start_line u32, new_start_line u32, context_lines u32, compute LineDiffAdapter) string {
	// The builder appends line terminators, so tokenize without them.
	before := source_lines(old_text)
	after := source_lines(new_text)
	changes := compute(&before, &after)
	mut builder := new_offset_unified_diff_builder(&before, &after, old_start_line, new_start_line, context_lines)
	for change in changes { builder.process_change(change.before, change.after) }
	return builder.finish()
}

// A unified diff builder that applies line-number offsets to hunk headers.
pub struct OffsetUnifiedDiffBuilder['a] implements Owned {
	before          &'a []string
	after           &'a []string
	old_line_offset u32
	new_line_offset u32
	context_lines   int
mut:
	pos               int
	before_hunk_start int
	after_hunk_start  int
	before_hunk_len   int
	after_hunk_len    int
	buffer            string
	dst               string
}

pub fn new_offset_unified_diff_builder['a](before &'a []string, after &'a []string, old_offset u32, new_offset u32, context_lines u32) OffsetUnifiedDiffBuilder['a] {
	return OffsetUnifiedDiffBuilder['a]{ before: before, after: after, old_line_offset: old_offset, new_line_offset: new_offset, context_lines: int(context_lines) }
}

pub fn (mut builder OffsetUnifiedDiffBuilder['a]) print_tokens['a](tokens &[]string, prefix u8) {
	for token in *tokens { builder.buffer += '${prefix.ascii_str()}${token}\n' }
}

pub fn (mut builder OffsetUnifiedDiffBuilder['a]) flush['a]() {
	if builder.before_hunk_len == 0 && builder.after_hunk_len == 0 { return }
	end := int_min(builder.pos + builder.context_lines, builder.before.len)
	builder.update_pos(end, end)
	builder.dst += '@@ -${u32(builder.before_hunk_start + 1) + builder.old_line_offset},${builder.before_hunk_len} +${u32(builder.after_hunk_start + 1) + builder.new_line_offset},${builder.after_hunk_len} @@\n'
	builder.dst += builder.buffer
	builder.buffer = ''
	builder.before_hunk_len = 0
	builder.after_hunk_len = 0
}

pub fn (mut builder OffsetUnifiedDiffBuilder['a]) update_pos['a](print_to int, move_to int) {
	tokens := (*builder.before)[builder.pos..print_to].clone()
	builder.print_tokens(&tokens, ` `)
	length := print_to - builder.pos
	builder.before_hunk_len += length
	builder.after_hunk_len += length
	builder.pos = move_to
}

pub fn (mut builder OffsetUnifiedDiffBuilder['a]) process_change['a](before Range, after Range) {
	if before.start - builder.pos > builder.context_lines * 2 { builder.flush() }
	if builder.before_hunk_len == 0 && builder.after_hunk_len == 0 {
		builder.pos = int_max(0, before.start - builder.context_lines)
		builder.before_hunk_start = builder.pos
		builder.after_hunk_start = int_max(0, after.start - builder.context_lines)
	}
	builder.update_pos(before.start, before.end)
	builder.before_hunk_len += before.end - before.start
	builder.after_hunk_len += after.end - after.start
	old := (*builder.before)[before.start..before.end].clone()
	new := (*builder.after)[after.start..after.end].clone()
	builder.print_tokens(&old, `-`)
	builder.print_tokens(&new, `+`)
}

pub fn (builder OffsetUnifiedDiffBuilder['a]) finish['a]() string {
	mut owned := builder
	owned.flush()
	return owned.dst.clone()
}

// Compilable missing-library adapter. An exact LCS gives a valid minimal script;
// histogram tie selection is supplied through LineDiffAdapter when integrated.
pub fn line_diff_adapter(before &[]string, after &[]string) []LineChange {
	width := after.len + 1
	mut lcs := []int{len: (before.len + 1) * width}
	for i := before.len - 1; i >= 0; i-- {
		for j := after.len - 1; j >= 0; j-- {
			lcs[i * width + j] = if (*before)[i] == (*after)[j] {
				lcs[(i + 1) * width + j + 1] + 1
			} else {
				int_max(lcs[(i + 1) * width + j], lcs[i * width + j + 1])
			}
		}
	}
	mut changes := []LineChange{}
	mut i := 0
	mut j := 0
	for i < before.len || j < after.len {
		if i < before.len && j < after.len && (*before)[i] == (*after)[j] {
			i++
			j++
			continue
		}
		old_start := i
		new_start := j
		for i < before.len || j < after.len {
			if i < before.len && j < after.len && (*before)[i] == (*after)[j] { break }
			if i < before.len && (j == after.len || lcs[(i + 1) * width + j] >= lcs[i * width + j + 1]) {
				i++
			} else {
				j++
			}
		}
		changes << LineChange{ before: Range{ start: old_start, end: i }, after: Range{ start: new_start, end: j } }
	}
	return changes
}
