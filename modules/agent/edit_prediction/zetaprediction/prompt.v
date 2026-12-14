// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprediction

import sync.arc

pub const active_buffer_diagnostic_additional_context_token_count = 100
pub const max_active_buffer_diagnostics_to_collect = 20
pub const max_active_buffer_diagnostic_message_tokens_to_collect = 512
pub const max_active_buffer_diagnostic_snippet_tokens_to_collect = 512

// These methods are imported from language, cursor_excerpt, and zeta_prompt.
// Native implementations must preserve the pinned library's tokenizer and ranges.
pub interface PromptHost {
mut:
	diagnostics_in_range(snapshot &Snapshot, range PointRange, inclusive bool) []DiagnosticEntry
	expand_context(snapshot &Snapshot, range PointRange, additional_tokens int) PointRange
	clamp_text(text &string, max_tokens int) string
	compute_cursor_excerpt(snapshot &Snapshot, cursor_offset int) CursorExcerpt
	compute_syntax_ranges(snapshot &Snapshot, cursor_offset int, range ByteRange) SyntaxRanges
	compute_legacy_excerpt_ranges(text &string, cursor_offset int, syntax &SyntaxRanges) ExcerptRanges
}

pub fn (snapshot &Snapshot) len() int { return snapshot.text.len }

pub fn (snapshot &Snapshot) offset_to_point(offset int) Point {
	assert offset >= 0 && offset <= snapshot.text.len
	mut row := u32(0)
	mut column := u32(0)
	for byte in snapshot.text[..offset] {
		if byte == `\n` {
			row++
			column = 0
		} else {
			column++
		}
	}
	return Point{ row: row, column: column }
}

pub fn (snapshot &Snapshot) max_point() Point { return snapshot.offset_to_point(snapshot.len()) }

pub fn (snapshot &Snapshot) point_to_offset(point Point) int {
	mut row := u32(0)
	mut start := 0
	for index, byte in snapshot.text {
		if row == point.row { break }
		if byte == `\n` {
			row++
			start = index + 1
		}
	}
	assert row == point.row
	return snapshot.clip_offset(start + int(point.column), .right)
}

pub fn (snapshot &Snapshot) clip_offset(offset int, bias Bias) int {
	mut clipped := max(0, min(offset, snapshot.len()))
	for clipped > 0 && clipped < snapshot.len() && snapshot.text[clipped] & 0xc0 == 0x80 {
		if bias == .right { clipped++ } else { clipped-- }
	}
	return clipped
}

pub fn (snapshot &Snapshot) anchor_after(offset int) Anchor {
	return Anchor{ snapshot_id: snapshot.id, offset: offset, bias: .right }
}

pub fn (snapshot &Snapshot) anchor_before(offset int) Anchor {
	return Anchor{ snapshot_id: snapshot.id, offset: offset, bias: .left }
}

pub fn (snapshot &Snapshot) anchor_range_inside(range ByteRange) AnchorRange {
	return AnchorRange{ start: snapshot.anchor_after(range.start), end: snapshot.anchor_before(range.end) }
}

pub fn (snapshot &Snapshot) text_for_points(range PointRange) string {
	return snapshot.text[snapshot.point_to_offset(range.start)..snapshot.point_to_offset(range.end)]
}

fn diagnostic_distance(entry &DiagnosticEntry, cursor_row u32) u64 {
	return u64(if cursor_row > entry.range.start.row {
		cursor_row - entry.range.start.row
	} else {
		entry.range.start.row - cursor_row
	}) +
		u64(if cursor_row > entry.range.end.row {
			cursor_row - entry.range.end.row
		} else {
			entry.range.end.row - cursor_row
		})
}

pub fn active_buffer_diagnostics(snapshot &Snapshot, diagnostic_search_range PointRange, cursor_row u32, additional_context_token_count int, mut host PromptHost) []ActiveBufferDiagnostic {
	diagnostics := host.diagnostics_in_range(snapshot, diagnostic_search_range, false)
	// Stable ordering matches Rust sort_by_key, including ties at the cursor.
	mut order := []int{cap: diagnostics.len}
	for index in 0 .. diagnostics.len {
		mut position := order.len
		for position > 0 && diagnostic_distance(&diagnostics[order[position - 1]], cursor_row) > diagnostic_distance(&diagnostics[index], cursor_row) {
			position--
		}
		order.insert(position, index)
	}
	mut result := []ActiveBufferDiagnostic{cap: min(order.len, max_active_buffer_diagnostics_to_collect)}
	for index in order[..min(order.len, max_active_buffer_diagnostics_to_collect)] {
		entry := &diagnostics[index]
		diagnostic_point_range := entry.range.copy()
		snippet_point_range := host.expand_context(snapshot, diagnostic_point_range, additional_context_token_count)
		severity := if entry.severity >= 1 && entry.severity <= 4 {
			?int(entry.severity)
		} else {
			?int(none)
		}
		message := host.clamp_text(&entry.message, max_active_buffer_diagnostic_message_tokens_to_collect)
		mut snippet := ''.to_owned()
		mut diagnostic_range := ByteRange{}
		if !(snippet_point_range.start == Point{} && snippet_point_range.end == snapshot.max_point()) {
			text := snapshot.text_for_points(snippet_point_range)
			snippet = host.clamp_text(&text, max_active_buffer_diagnostic_snippet_tokens_to_collect)
			start_offset := snapshot.point_to_offset(snippet_point_range.start)
			diagnostic_range = ByteRange{
				start: min(max(snapshot.point_to_offset(diagnostic_point_range.start) - start_offset, 0), snippet.len)
				end:   min(max(snapshot.point_to_offset(diagnostic_point_range.end) - start_offset, 0), snippet.len)
			}
		}
		result << ActiveBufferDiagnostic{
			severity:                    severity
			message:                     message
			snippet:                     snippet
			snippet_buffer_row_range:    ByteRange{ start: int(diagnostic_point_range.start.row), end: int(diagnostic_point_range.end.row) }
			diagnostic_range_in_snippet: diagnostic_range
		}
	}
	return result
}

pub fn zeta2_prompt_input(snapshot &Snapshot, related_files []RelatedFile, events []arc.Arc[Event], diagnostic_search_range PointRange, excerpt_path arc.Arc[string], cursor_offset int, is_open_source bool, can_collect_data bool, repo_url ?string, mut host PromptHost) (ByteRange, Zeta2PromptInput) {
	excerpt := host.compute_cursor_excerpt(snapshot, cursor_offset)
	text := snapshot.text_for_points(excerpt.points)
	syntax_ranges := host.compute_syntax_ranges(snapshot, cursor_offset, excerpt.offsets)
	excerpt_ranges := host.compute_legacy_excerpt_ranges(&text, excerpt.cursor_offset, &syntax_ranges)
	diagnostics := active_buffer_diagnostics(snapshot, diagnostic_search_range, snapshot.offset_to_point(cursor_offset).row, active_buffer_diagnostic_additional_context_token_count, mut host)
	mut owned := OwnedRelatedFiles{ values: related_files }
	mut lsp_files := []RelatedFile{cap: owned.values.len}
	for owned.values.len > 0 {
		mut lsp_file := owned.values.pop_left()
		for index in 0 .. lsp_file.excerpts.len { lsp_file.excerpts[index].context_source = .lsp }
		lsp_files << lsp_file
	}

	return excerpt.offsets, Zeta2PromptInput{
		cursor_path:               excerpt_path
		cursor_excerpt:            arc.new(text)
		cursor_offset_in_excerpt:  excerpt.cursor_offset
		excerpt_start_row:         excerpt.points.start.row
		events:                    events
		related_files:             lsp_files
		active_buffer_diagnostics: diagnostics
		excerpt_ranges:            excerpt_ranges
		syntax_ranges:             syntax_ranges
		in_open_source_repo:       is_open_source
		can_collect_data:          can_collect_data
		repo_url:                  repo_url
	}
}

struct OwnedRelatedFiles implements Drop {
mut:
	values []RelatedFile
}

fn (mut owned OwnedRelatedFiles) drop() {
	for owned.values.len > 0 {
		discarded_file := owned.values.pop()
		drop_owned(discarded_file)
	}
	unsafe { owned.values.free() }
}
