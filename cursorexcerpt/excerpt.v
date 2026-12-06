// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed's crates/edit_prediction/src/cursor_excerpt.rs.
module cursorexcerpt

pub const cursor_excerpt_token_budget = 8192
pub const bytes_per_token_guess = 3

fn min(a int, b int) int { return if a < b { a } else { b } }

fn max(a int, b int) int { return if a > b { a } else { b } }

pub struct Point {
pub:
	row    int
	column int
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct OffsetRange {
pub:
	start int
	end   int
}

// The parser adapter supplies byte spans and parent indexes from a syntax tree.
// A negative parent denotes the root; duplicate spans are retained here.
pub struct SyntaxNode {
pub:
	start  int
	end    int
	parent int = -1
}

pub struct Snapshot implements Drop {
	text         string
	line_offsets []int
	line_lengths []int
	nodes        []SyntaxNode
}

// Destruction binds returned views to the owner; the compiler releases the
// string and array fields after this hook, including on early-return paths.
fn (mut snapshot Snapshot) drop() {}

pub fn new_snapshot(text string, nodes []SyntaxNode) Snapshot {
	mut offsets := [0]
	mut lengths := []int{}
	mut start := 0
	for i, byte in text {
		if byte == `\n` {
			lengths << i - start
			start = i + 1
			offsets << start
		}
	}
	lengths << text.len - start
	return Snapshot{ text: text, line_offsets: offsets, line_lengths: lengths, nodes: nodes }
}

pub fn (snapshot &'a Snapshot) text_view['a]() &'a string {
	return &snapshot.text
}

pub fn (snapshot &Snapshot) max_row() int {
	return snapshot.line_lengths.len - 1
}

pub fn (snapshot &Snapshot) line_len(row int) int {
	return snapshot.line_lengths[row]
}

pub fn (snapshot &Snapshot) point(offset int) Point {
	assert offset >= 0 && offset <= snapshot.text.len
	mut row := 0
	for row + 1 < snapshot.line_offsets.len && snapshot.line_offsets[row + 1] <= offset {
		row++
	}
	return Point{row, offset - snapshot.line_offsets[row]}
}

pub fn (snapshot &Snapshot) offset(point Point) int {
	return snapshot.line_offsets[point.row] + point.column
}

fn (snapshot &Snapshot) syntax_ancestor(range OffsetRange) int {
	mut found := -1
	mut width := snapshot.text.len + 1
	for i, node in snapshot.nodes {
		if node.start <= range.start && node.end >= range.end && node.end - node.start < width {
			found = i
			width = node.end - node.start
		}
	}
	return found
}

pub struct Excerpt {
pub:
	points        PointRange
	offsets       OffsetRange
	cursor_offset int
}

pub fn compute_cursor_excerpt(snapshot &Snapshot, cursor_offset int) Excerpt {
	cursor := snapshot.point(cursor_offset)
	start, end, _ := expand_symmetric_from_cursor(snapshot, cursor.row, cursor_excerpt_token_budget)
	points := PointRange{Point{start, 0}, Point{end, snapshot.line_len(end)}}
	offsets := OffsetRange{snapshot.offset(points.start), snapshot.offset(points.end)}
	return Excerpt{points, offsets, cursor_offset - offsets.start}
}

pub fn fixed_line_window_around_cursor(snapshot &Snapshot, cursor Point, above int, below int) PointRange {
	start := max(cursor.row - above, 0)
	end := min(cursor.row + below, snapshot.max_row())
	return PointRange{Point{start, 0}, Point{end, snapshot.line_len(end)}}
}

pub fn expand_symmetric_from_cursor(snapshot &Snapshot, cursor_row int, budget int) (int, int, int) {
	mut start := cursor_row
	mut end := cursor_row
	mut remaining := max(budget - line_token_count(snapshot, cursor_row), 0)
	for {
		can_up := start > 0
		can_down := end < snapshot.max_row()
		if remaining == 0 || (!can_up && !can_down) { break }
		if can_down {
			tokens := line_token_count(snapshot, end + 1)
			if tokens > remaining { break }
			end++
			remaining = max(remaining - tokens, 0)
		}
		if can_up && remaining > 0 {
			tokens := line_token_count(snapshot, start - 1)
			if tokens > remaining { break }
			start--
			remaining = max(remaining - tokens, 0)
		}
	}
	return start, end, remaining
}

pub fn guess_token_count(bytes int) int {
	return bytes / bytes_per_token_guess
}

pub fn line_token_count(snapshot &Snapshot, row int) int {
	return max(guess_token_count(snapshot.line_len(row)), 1)
}

pub fn compute_syntax_ranges(snapshot &Snapshot, cursor_offset int, excerpt &OffsetRange) []OffsetRange {
	mut current := snapshot.syntax_ancestor(OffsetRange{cursor_offset, cursor_offset})
	mut ranges := []OffsetRange{}
	mut last := OffsetRange{-1, -1}
	for current >= 0 {
		node := snapshot.nodes[current]
		current = node.parent
		key := OffsetRange{node.start, node.end}
		if last == key { continue }
		last = key
		ranges << OffsetRange{max(node.start - excerpt.start, 0), max(min(node.end, excerpt.end) - excerpt.start, 0)}
	}
	return ranges
}

pub fn expand_context_syntactically_then_linewise(snapshot &Snapshot, editable PointRange, limit int) PointRange {
	mut start := editable.start.row
	mut end := editable.end.row
	mut remaining := limit
	mut did_syntax_expand := false
	// Phase 1: Try to expand to containing syntax boundaries, picking the largest that fits.
	boundaries := containing_syntax_boundaries(snapshot, start, end)
	for boundary in boundaries {
		before := if boundary.start < start {
			estimate_tokens_for_rows(snapshot, boundary.start, start)
		} else {
			0
		}
		after := if boundary.end > end {
			estimate_tokens_for_rows(snapshot, end + 1, boundary.end + 1)
		} else {
			0
		}
		total := before + after
		if total > remaining { break }
		start = min(start, boundary.start)
		end = max(end, boundary.end)
		remaining = max(remaining - total, 0)
		did_syntax_expand = true
	}
	// Phase 2: Only expand line-wise if no syntax expansion occurred.
	if !did_syntax_expand {
		new_start, new_end, _ := expand_linewise_biased(snapshot, start, end, remaining, true)
		start = new_start
		end = new_end
	}
	return PointRange{Point{start, 0}, Point{end, snapshot.line_len(end)}}
}

pub fn containing_syntax_boundaries(snapshot &Snapshot, start_row int, end_row int) []OffsetRange {
	range := OffsetRange{snapshot.offset(Point{start_row, 0}), snapshot.offset(Point{end_row, snapshot.line_len(end_row)})}
	mut current := snapshot.syntax_ancestor(range)
	mut rows := []OffsetRange{}
	mut last := OffsetRange{-1, -1}
	for current >= 0 {
		node := snapshot.nodes[current]
		current = node.parent
		start := snapshot.point(node.start).row
		end := snapshot.point(node.end).row
		// Skip nodes that don't extend beyond our range.
		if start >= start_row && end <= end_row { continue }
		pair := OffsetRange{start, end}
		// Skip if same as last returned (some nodes have same span).
		if pair == last { continue }
		last = pair
		rows << pair
	}
	return rows
}

pub fn expand_linewise_biased(snapshot &Snapshot, start_row int, end_row int, budget int, prefer_up bool) (int, int, int) {
	mut start := start_row
	mut end := end_row
	mut remaining := budget
	for {
		can_up := start > 0
		can_down := end < snapshot.max_row()
		if remaining == 0 || (!can_up && !can_down) { break }
		mut expanded := false
		// Try preferred direction first.
		for direction in 0 .. 2 {
			up := if direction == 0 { prefer_up } else { !prefer_up }
			if remaining == 0 { break }
			if up && can_up {
				tokens := line_token_count(snapshot, start - 1)
				if tokens <= remaining {
					start--
					remaining -= tokens
					expanded = true
				}
			} else if !up && can_down {
				tokens := line_token_count(snapshot, end + 1)
				if tokens <= remaining {
					end++
					remaining -= tokens
					expanded = true
				}
			}
		}
		if !expanded { break }
	}
	return start, end, remaining
}

pub fn estimate_tokens_for_rows(snapshot &Snapshot, start int, end int) int {
	mut tokens := 0
	for row in start .. end { tokens += line_token_count(snapshot, row) }
	return tokens
}
