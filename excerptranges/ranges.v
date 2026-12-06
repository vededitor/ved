// SPDX-License-Identifier: GPL-3.0-or-later
module excerptranges

// Rust Range<usize> is Clone but not Copy. Moving it consumes the source;
// offsets refer to bytes, not Unicode characters.
pub struct ByteRange implements Owned, IClone {
pub:
	start int
	end   int
}

/// Pre-computed byte offset ranges within `cursor_excerpt` for different
/// editable and context token budgets. Allows the server to select the
/// appropriate ranges for whichever model it uses.
pub struct ExcerptRanges implements Owned, IClone {
pub:
	/// Editable region computed with a 150-token budget.
	editable_150 ByteRange
	/// Editable region computed with a 180-token budget.
	editable_180 ByteRange
	/// Editable region computed with a 350-token budget.
	editable_350 ByteRange
	/// Editable region computed with a 350-token budget.
	editable_512 ?ByteRange
	/// Context boundary when using editable_150 with 350 tokens of additional context.
	editable_150_context_350 ByteRange
	/// Context boundary when using editable_180 with 350 tokens of additional context.
	editable_180_context_350 ByteRange
	/// Context boundary when using editable_350 with 150 tokens of additional context.
	editable_350_context_150  ByteRange
	editable_350_context_512  ?ByteRange
	editable_350_context_1024 ?ByteRange
	context_4096              ?ByteRange
	context_8192              ?ByteRange
}

/// Builds an `ExcerptRanges` by computing editable and context ranges for each
/// budget combination, using the syntax-aware logic in
/// `compute_editable_and_context_ranges`.
pub fn compute_legacy_excerpt_ranges(cursor_excerpt &string, cursor_offset int, syntax_ranges &[]ByteRange) ExcerptRanges {
	e150, c350a := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 150, 350)
	e180, c350b := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 180, 350)
	e350, c150 := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 350, 150)
	e512, _ := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 512, 0)
	_, c512 := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 350, 512)
	_, c1024 := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 350, 1024)
	_, c4096 := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 350, 4096)
	_, c8192 := compute_editable_and_context_ranges(cursor_excerpt, cursor_offset, syntax_ranges, 350, 8192)
	return ExcerptRanges{
		editable_150:              e150
		editable_180:              e180
		editable_350:              e350
		editable_512:              e512
		editable_150_context_350:  c350a
		editable_180_context_350:  c350b
		editable_350_context_150:  c150
		editable_350_context_512:  c512
		editable_350_context_1024: c1024
		context_4096:              c4096
		context_8192:              c8192
	}
}

/// Given the cursor excerpt text, cursor offset, and the syntax node ranges
/// containing the cursor (innermost to outermost), compute the editable range
/// and context range as byte offset ranges within `cursor_excerpt`.
///
/// This is the server-side equivalent of `compute_excerpt_ranges` in
/// `edit_prediction::cursor_excerpt`, but operates on plain text with
/// pre-computed syntax boundaries instead of a `BufferSnapshot`.
pub fn compute_editable_and_context_ranges(cursor_excerpt &string, cursor_offset int, syntax_ranges &[]ByteRange, editable_token_limit int, context_token_limit int) (ByteRange, ByteRange) {
	assert cursor_offset >= 0 && editable_token_limit >= 0 && context_token_limit >= 0
	line_starts := compute_line_starts(cursor_excerpt)
	cursor_row := offset_to_row(&line_starts, cursor_offset)
	max_row := line_starts.len - 1
	editable_range := compute_editable_range_from_text(cursor_excerpt, &line_starts, cursor_row, max_row, syntax_ranges, editable_token_limit)
	context_range := expand_context_from_text(cursor_excerpt, &line_starts, max_row, &editable_range, syntax_ranges, context_token_limit)
	return editable_range, context_range
}

fn compute_line_starts(text &string) []int {
	mut starts := [0]
	for index in 0 .. text.len {
		if (*text)[index] == `\n` { starts << index + 1 }
	}
	return starts
}

fn offset_to_row(line_starts &[]int, offset int) int {
	mut lo := 0
	mut hi := line_starts.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if (*line_starts)[mid] <= offset { lo = mid + 1 } else { hi = mid }
	}
	return saturating_sub(lo, 1)
}

fn row_start_offset(line_starts &[]int, row int) int {
	if row >= 0 && row < line_starts.len { return (*line_starts)[row] }
	return 0
}

fn row_end_offset(text &string, line_starts &[]int, row int) int {
	if row + 1 >= 0 && row + 1 < line_starts.len {
		// End before the newline of this row.
		return min_int(saturating_sub((*line_starts)[row + 1], 1), text.len)
	}
	return text.len
}

fn row_range_to_byte_range(text &string, line_starts &[]int, start_row int, end_row int) ByteRange {
	return ByteRange{row_start_offset(line_starts, start_row), row_end_offset(text, line_starts, end_row)}
}

fn estimate_tokens_for_row_range(text &string, line_starts &[]int, start_row int, end_row int) int {
	mut tokens := 0
	for row in start_row .. end_row {
		row_len := saturating_sub(row_end_offset(text, line_starts, row), row_start_offset(line_starts, row))
		tokens += max_int(estimate_tokens(row_len), 1)
	}
	return tokens
}

fn line_token_count_from_text(text &string, line_starts &[]int, row int) int {
	row_len := saturating_sub(row_end_offset(text, line_starts, row), row_start_offset(line_starts, row))
	return max_int(estimate_tokens(row_len), 1)
}

struct RowRange {
	start int
	end   int
}

/// Returns syntax boundaries (as row ranges) that contain the given row range
/// and extend beyond it, ordered from smallest to largest.
fn containing_syntax_boundaries_from_ranges(line_starts &[]int, syntax_ranges &[]ByteRange, start_row int, end_row int) []RowRange {
	mut boundaries := []RowRange{}
	mut last := ?RowRange(none)
	// syntax_ranges is innermost to outermost, so iterate in order.
	for range in syntax_ranges {
		node_start_row := offset_to_row(line_starts, range.start)
		node_end_row := offset_to_row(line_starts, range.end)
		// Skip nodes that don't extend beyond the current range.
		if node_start_row >= start_row && node_end_row <= end_row { continue }
		rows := RowRange{node_start_row, node_end_row}
		if previous := last {
			if previous == rows { continue }
		}
		last = rows
		boundaries << rows
	}
	return boundaries
}

fn compute_editable_range_from_text(text &string, line_starts &[]int, cursor_row int, max_row int, syntax_ranges &[]ByteRange, token_limit int) ByteRange {
	// Phase 1: Expand symmetrically from cursor using 75% of budget.
	initial_budget := (token_limit * 3) / 4
	mut start_row, mut end_row, mut remaining_tokens := expand_symmetric(text, line_starts, cursor_row, max_row, initial_budget)
	remaining_tokens += saturating_sub(token_limit, initial_budget)
	original_start := start_row
	original_end := end_row
	// Phase 2: Expand to syntax boundaries that fit within budget.
	boundaries := containing_syntax_boundaries_from_ranges(line_starts, syntax_ranges, start_row, end_row)
	for boundary in boundaries {
		tokens_for_start := if boundary.start < start_row {
			estimate_tokens_for_row_range(text, line_starts, boundary.start, start_row)
		} else {
			0
		}
		tokens_for_end := if boundary.end > end_row {
			estimate_tokens_for_row_range(text, line_starts, end_row + 1, boundary.end + 1)
		} else {
			0
		}
		total_needed := tokens_for_start + tokens_for_end
		if total_needed > remaining_tokens { break }
		if boundary.start < start_row { start_row = boundary.start }
		if boundary.end > end_row { end_row = boundary.end }
		remaining_tokens = saturating_sub(remaining_tokens, total_needed)
	}
	// Phase 3: Continue line-wise in the direction we expanded least.
	expanded_up := saturating_sub(original_start, start_row)
	expanded_down := saturating_sub(end_row, original_end)
	prefer_up := expanded_up <= expanded_down
	start_row, end_row, _ = expand_linewise(text, line_starts, start_row, end_row, max_row, remaining_tokens, prefer_up)
	return row_range_to_byte_range(text, line_starts, start_row, end_row)
}

fn expand_context_from_text(text &string, line_starts &[]int, max_row int, editable_range &ByteRange, syntax_ranges &[]ByteRange, context_token_limit int) ByteRange {
	mut start_row := offset_to_row(line_starts, editable_range.start)
	mut end_row := offset_to_row(line_starts, editable_range.end)
	mut remaining_tokens := context_token_limit
	mut did_syntax_expand := false
	boundaries := containing_syntax_boundaries_from_ranges(line_starts, syntax_ranges, start_row, end_row)
	for boundary in boundaries {
		tokens_for_start := if boundary.start < start_row {
			estimate_tokens_for_row_range(text, line_starts, boundary.start, start_row)
		} else {
			0
		}
		tokens_for_end := if boundary.end > end_row {
			estimate_tokens_for_row_range(text, line_starts, end_row + 1, boundary.end + 1)
		} else {
			0
		}
		total_needed := tokens_for_start + tokens_for_end
		if total_needed > remaining_tokens { break }
		if boundary.start < start_row { start_row = boundary.start }
		if boundary.end > end_row { end_row = boundary.end }
		remaining_tokens = saturating_sub(remaining_tokens, total_needed)
		did_syntax_expand = true
	}
	// Only expand line-wise if no syntax expansion occurred.
	if !did_syntax_expand {
		start_row, end_row, _ = expand_linewise(text, line_starts, start_row, end_row, max_row, remaining_tokens, true)
	}
	return row_range_to_byte_range(text, line_starts, start_row, end_row)
}

fn expand_symmetric(text &string, line_starts &[]int, cursor_row int, max_row int, budget int) (int, int, int) {
	mut start_row := cursor_row
	mut end_row := cursor_row
	mut token_budget := saturating_sub(budget, line_token_count_from_text(text, line_starts, cursor_row))
	for {
		can_expand_up := start_row > 0
		can_expand_down := end_row < max_row
		if token_budget == 0 || (!can_expand_up && !can_expand_down) { break }
		if can_expand_down {
			next_row := end_row + 1
			line_tokens := line_token_count_from_text(text, line_starts, next_row)
			if line_tokens > token_budget { break }
			end_row = next_row
			token_budget = saturating_sub(token_budget, line_tokens)
		}
		if can_expand_up && token_budget > 0 {
			next_row := start_row - 1
			line_tokens := line_token_count_from_text(text, line_starts, next_row)
			if line_tokens > token_budget { break }
			start_row = next_row
			token_budget = saturating_sub(token_budget, line_tokens)
		}
	}
	return start_row, end_row, token_budget
}

fn expand_linewise(text &string, line_starts &[]int, first_row int, last_row int, max_row int, budget int, prefer_up bool) (int, int, int) {
	mut start_row := first_row
	mut end_row := last_row
	mut remaining_tokens := budget
	for {
		can_expand_up := start_row > 0
		can_expand_down := end_row < max_row
		if remaining_tokens == 0 || (!can_expand_up && !can_expand_down) { break }
		mut expanded := false
		// The two directions are attempted in the original order. An unaffordable
		// line in one direction does not prevent trying the other direction.
		for direction in 0 .. 2 {
			up := if prefer_up { direction == 0 } else { direction == 1 }
			if up && can_expand_up && remaining_tokens > 0 {
				next_row := start_row - 1
				line_tokens := line_token_count_from_text(text, line_starts, next_row)
				if line_tokens <= remaining_tokens {
					start_row = next_row
					remaining_tokens = saturating_sub(remaining_tokens, line_tokens)
					expanded = true
				}
			}
			if !up && can_expand_down && remaining_tokens > 0 {
				next_row := end_row + 1
				line_tokens := line_token_count_from_text(text, line_starts, next_row)
				if line_tokens <= remaining_tokens {
					end_row = next_row
					remaining_tokens = saturating_sub(remaining_tokens, line_tokens)
					expanded = true
				}
			}
		}
		if !expanded { break }
	}
	return start_row, end_row, remaining_tokens
}
