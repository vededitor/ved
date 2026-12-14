// SPDX-License-Identifier: GPL-3.0-or-later
module tabmap

pub fn TabMap.new(fold FoldSnapshot, tab_size u32) (TabMap, TabSnapshot) {
	assert tab_size > 0
	snapshot := TabSnapshot{ fold_snapshot: fold, tab_size: min_u32(tab_size, max_tabs) }
	return TabMap{ snapshot: snapshot.clone() }, snapshot
}

pub fn (snapshot &TabSnapshot) deref() &FoldSnapshot { return &snapshot.fold_snapshot }

pub fn (snapshot &TabSnapshot) buffer_snapshot() &MultiBufferSnapshot {
	return &snapshot.fold_snapshot.storage.get().buffer
}

pub fn (snapshot &TabSnapshot) line_len(row u32) u32 {
	max := snapshot.max_point()
	if row < max.row() {
		return snapshot.fold_point_to_tab_point(Point{ row: row, column: snapshot.fold_snapshot.line_len(row) }).column()
	}
	return max.column()
}

pub fn (snapshot &TabSnapshot) max_point() TabPoint {
	return snapshot.fold_point_to_tab_point(snapshot.fold_snapshot.max_point())
}

pub fn (snapshot &TabSnapshot) clip_point(point TabPoint, bias Bias) TabPoint {
	collapsed := snapshot.tab_point_to_fold_point(point, bias)
	return snapshot.fold_point_to_tab_point(snapshot.fold_snapshot.clip_point(collapsed.point, bias))
}

pub fn (snapshot &TabSnapshot) fold_point_to_tab_point(input Point) TabPoint {
	mut cursor := TabStopCursor.new(snapshot.fold_snapshot.chunks_at(Point{ row: input.row }))
	mut counters := TabCounters{}
	expanded := snapshot.expand_tabs(mut cursor, mut counters, input.column)
	return TabPoint.new(input.row, expanded)
}

pub fn (snapshot &TabSnapshot) tab_point_cursor() TabPointCursor {
	return TabPointCursor{ snapshot: snapshot.clone() }
}

pub struct CollapsedPoint {
pub:
	point                Point
	expanded_char_column u32
	to_next_stop         u32
}

pub fn (snapshot &TabSnapshot) tab_point_to_fold_point(output TabPoint, bias Bias) CollapsedPoint {
	mut cursor := TabStopCursor.new(snapshot.fold_snapshot.chunks_at(Point{ row: output.row() }))
	result := snapshot.collapse_tabs(mut cursor, output.column(), bias)
	return CollapsedPoint{ point: Point{ row: output.row(), column: result.column }, expanded_char_column: result.expanded_chars, to_next_stop: result.to_next_stop }
}

pub fn (snapshot &TabSnapshot) point_to_tab_point(point Point, bias Bias) TabPoint {
	return snapshot.fold_point_to_tab_point(snapshot.fold_snapshot.convert(.buffer_to_fold, point, bias))
}

pub fn (snapshot &TabSnapshot) tab_point_to_point(point TabPoint, bias Bias) Point {
	collapsed := snapshot.tab_point_to_fold_point(point, bias)
	return snapshot.fold_snapshot.convert(.fold_to_buffer, collapsed.point, bias)
}

pub struct RowInfo {
pub:
	row        u32
	buffer_row u32
}

pub fn (snapshot &TabSnapshot) rows(row u32) []RowInfo {
	mut result := []RowInfo{}
	for current in row .. snapshot.fold_snapshot.max_point().row + 1 {
		buffer_point := snapshot.fold_snapshot.convert(.fold_to_buffer, Point{ row: current }, .left)
		result << RowInfo{ row: current, buffer_row: buffer_point.row }
	}
	return result
}

// Expands between cursor and column. Counters carry the tabs already passed
// on the row so that the same cursor advances to a later column.
pub struct TabCounters {
pub mut:
	tab_count        u32
	expanded_tab_len u32
}

pub fn (snapshot &TabSnapshot) expand_tabs(mut cursor TabStopCursor, mut counters TabCounters, column u32) u32 {
	// We act on a single row. Other layers use transform sum-trees; this layer
	// scans previous-layer chunks to understand hard tabs at the requested row.
	end := min_u32(column, snapshot.max_expansion_column)
	mut seek_target := end - cursor.byte_position
	for {
		stop := cursor.seek_forward(seek_target) or { break }
		expanded_chars_old := stop.char_offset + counters.expanded_tab_len - counters.tab_count
		tab_len := snapshot.tab_size - ((expanded_chars_old - 1) % snapshot.tab_size)
		counters.tab_count++
		counters.expanded_tab_len += tab_len
		seek_target = end - cursor.byte_position
	}
	left_over := if !cursor.is_char_boundary() {
		u32(cursor.bytes_until_next_char() or { 0 })
	} else {
		u32(0)
	}
	collapsed_bytes := cursor.byte_offset() + left_over
	expanded_bytes := cursor.byte_offset() + counters.expanded_tab_len - counters.tab_count + left_over
	return expanded_bytes + saturating_sub(column, collapsed_bytes)
}

pub struct CollapsedColumn {
pub:
	column         u32
	expanded_chars u32
	to_next_stop   u32
}

pub fn (snapshot &TabSnapshot) collapse_tabs(mut cursor TabStopCursor, column u32, bias Bias) CollapsedColumn {
	mut collapsed_column := column
	mut seek_target := min_u32(column, snapshot.max_expansion_column)
	mut tab_count := u32(0)
	mut expanded_tab_len := u32(0)
	for {
		stop := cursor.seek_forward(seek_target) or { break }
		// Calculate expansion into spaces, then count tabs and replacement bytes.
		expanded_chars_old := stop.char_offset + expanded_tab_len - tab_count
		tab_len := snapshot.tab_size - ((expanded_chars_old - 1) % snapshot.tab_size)
		tab_count++
		expanded_tab_len += tab_len
		// Bytes after this tab, accounting for all previous expansions.
		expanded_bytes := stop.byte_offset + expanded_tab_len - tab_count
		if expanded_bytes > column {
			// The search target is inside this tab; account for its partial expansion.
			expanded_chars := stop.char_offset + expanded_tab_len - tab_count - (expanded_bytes - column)
			if bias == .left {
				return CollapsedColumn{ column: cursor.byte_offset() - 1, expanded_chars: expanded_chars, to_next_stop: expanded_bytes - column }
			}
			return CollapsedColumn{ column: cursor.byte_offset(), expanded_chars: expanded_chars }
		}
		// Otherwise advance the collapsed search position.
		collapsed_column = collapsed_column - tab_len + 1
		seek_target = min_u32(collapsed_column - cursor.byte_position, snapshot.max_expansion_column - cursor.byte_position)
	}
	collapsed_bytes := cursor.byte_offset()
	expanded_bytes := cursor.byte_offset() + expanded_tab_len - tab_count
	expanded_chars := cursor.char_offset() + expanded_tab_len - tab_count
	return CollapsedColumn{ column: collapsed_bytes + saturating_sub(column, expanded_bytes), expanded_chars: expanded_chars }
}

pub fn TextSummary.from(text &string) TextSummary {
	mut result := TextSummary{}
	mut row := u32(0)
	mut chars := u32(0)
	mut bytes := u32(0)
	for c in text.runes() {
		if c == `\n` {
			if row == 0 { result.first_line_chars = chars }
			if chars > result.longest_row_chars {
				result.longest_row = row
				result.longest_row_chars = chars
			}
			row++
			chars = 0
			bytes = 0
		} else {
			chars++
			bytes += u32(c.str().len)
		}
	}
	if row == 0 { result.first_line_chars = chars }
	if chars > result.longest_row_chars {
		result.longest_row = row
		result.longest_row_chars = chars
	}
	result.last_line_chars = chars
	result.lines = Point{ row: row, column: bytes }
	return result
}

pub fn (mut summary TextSummary) add_assign(other &TextSummary) {
	joined := summary.last_line_chars + other.first_line_chars
	if joined > summary.longest_row_chars {
		summary.longest_row = summary.lines.row
		summary.longest_row_chars = joined
	}
	if other.longest_row_chars > summary.longest_row_chars {
		summary.longest_row = summary.lines.row + other.longest_row
		summary.longest_row_chars = other.longest_row_chars
	}
	if summary.lines.row == 0 { summary.first_line_chars += other.first_line_chars }
	if other.lines.row == 0 {
		summary.last_line_chars += other.first_line_chars
	} else {
		summary.last_line_chars = other.last_line_chars
	}
	summary.lines = summary.lines.add(other.lines)
}

pub fn (snapshot &TabSnapshot) text_summary() TextSummary {
	return snapshot.text_summary_for_range(TabRange{ start: TabPoint.zero(), end: snapshot.max_point() })
}

pub fn (snapshot &TabSnapshot) text_summary_for_range(range TabRange) TextSummary {
	start := snapshot.tab_point_to_fold_point(range.start, .left).point
	end := snapshot.tab_point_to_fold_point(range.end, .right).point
	text := &snapshot.fold_snapshot.storage.get().text
	first := snapshot.fold_snapshot.to_offset(start)
	last := snapshot.fold_snapshot.to_offset(end)
	input := TextSummary.from(&(*text)[first..last])
	line_end := if range.start.row() == range.end.row() { range.end } else { snapshot.max_point() }
	mut chunks := snapshot.chunks(TabRange{ start: range.start, end: line_end },
		language_aware: LanguageAwareStyling{}
	)
	mut first_line_chars := u32(0)
	mut stopped := false
	for {
		chunk := chunks.next() or { break }
		for c in chunk.text.runes() {
			if c == `\n` {
				stopped = true
				break
			}
			first_line_chars++
		}
		if stopped { break }
	}
	mut last_line_chars := first_line_chars
	if range.start.row() != range.end.row() {
		last_line_chars = 0
		mut last_chunks := snapshot.chunks(TabRange{ start: TabPoint.new(range.end.row(), 0), end: range.end },
			language_aware: LanguageAwareStyling{}
		)
		for {
			chunk := last_chunks.next() or { break }
			last_line_chars += u32(chunk.text.runes().len)
		}
	}
	return TextSummary{ lines: range.end.point.subtract(range.start.point), first_line_chars: first_line_chars, last_line_chars: last_line_chars, longest_row: input.longest_row, longest_row_chars: input.longest_row_chars }
}
