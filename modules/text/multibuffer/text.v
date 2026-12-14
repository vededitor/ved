// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

import encoding.utf8
import strings

pub fn (a Point) add(b Point) Point {
	return Point{
		row:    a.row + b.row
		column: if b.row == 0 {
			a.column + b.column
		} else {
			b.column
		}
	}
}

pub fn (a Point) sub(b Point) Point {
	return Point{
		row:    a.row - b.row
		column: if a.row == b.row {
			a.column - b.column
		} else {
			a.column
		}
	}
}

pub fn (a Point) cmp(b Point) int {
	if a.row != b.row { return compare_int(a.row, b.row) }
	return compare_int(a.column, b.column)
}

pub fn (a Point) lt(b Point) bool { return a.cmp(b) < 0 }

pub fn (a Point) le(b Point) bool { return a.cmp(b) <= 0 }

pub fn (a Point) min(b Point) Point { return if a.lt(b) { a } else { b } }

pub fn (a Point) max(b Point) Point { return if a.lt(b) { b } else { a } }

pub fn (a PointUtf16) point() Point { return Point{ row: a.row, column: a.column } }

pub fn (a OffsetRange) is_empty() bool { return a.start >= a.end }

pub fn (a OffsetRange) contains(n int) bool { return n >= a.start && n < a.end }

pub fn (a PointRange) is_empty() bool { return !a.start.lt(a.end) }

fn compare_int(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn compare_u64(a u64, b u64) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn sat_sub(a int, b int) int { return if a > b { a - b } else { 0 } }

fn clamp_int(n int, a int, b int) int { return int_min(int_max(n, a), b) }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

pub fn point_max() Point { return Point{ row: 2147483647, column: 2147483647 } }

pub fn text_summary(text string) MBTextSummary {
	mut result := MBTextSummary{ len: text.len }
	mut line_chars := 0
	mut column_utf16 := 0
	for ch in text.runes() {
		width := if ch > 0xffff { 2 } else { 1 }
		result.chars++
		result.len_utf16 += width
		if ch == `\n` {
			if result.lines.row == 0 { result.first_line_chars = line_chars }
			if line_chars > result.longest_row_chars {
				result.longest_row = result.lines.row
				result.longest_row_chars = line_chars
			}
			result.lines.row++
			result.lines.column = 0
			line_chars = 0
			column_utf16 = 0
		} else {
			result.lines.column += ch.str().len
			line_chars++
			column_utf16 += width
		}
	}
	if result.lines.row == 0 { result.first_line_chars = line_chars }
	if line_chars > result.longest_row_chars {
		result.longest_row = result.lines.row
		result.longest_row_chars = line_chars
	}
	result.last_line_chars = line_chars
	result.last_line_len_utf16 = column_utf16
	return result
}

pub fn (mut summary MBTextSummary) add_assign(other MBTextSummary) {
	joined_chars := summary.last_line_chars + other.first_line_chars
	if joined_chars > summary.longest_row_chars {
		summary.longest_row = summary.lines.row
		summary.longest_row_chars = joined_chars
	}
	if other.longest_row_chars > summary.longest_row_chars {
		summary.longest_row = summary.lines.row + other.longest_row
		summary.longest_row_chars = other.longest_row_chars
	}
	if summary.lines.row == 0 { summary.first_line_chars += other.first_line_chars }
	if other.lines.row == 0 {
		summary.last_line_chars += other.first_line_chars
		summary.last_line_len_utf16 += other.last_line_len_utf16
	} else {
		summary.last_line_chars = other.last_line_chars
		summary.last_line_len_utf16 = other.last_line_len_utf16
	}
	summary.chars += other.chars
	summary.len += other.len
	summary.len_utf16 += other.len_utf16
	summary.lines = summary.lines.add(other.lines)
}

pub fn (summary MBTextSummary) lines_utf16() PointUtf16 {
	return PointUtf16{ row: summary.lines.row, column: summary.last_line_len_utf16 }
}

pub fn (summary MBTextSummary) add(other MBTextSummary) MBTextSummary {
	mut out := summary
	out.add_assign(other)
	return out
}

pub fn (buffer &BufferSnapshot) len() int { return buffer.text.len }

pub fn (buffer &BufferSnapshot) remote_id() u64 { return buffer.id }

pub fn (buffer &BufferSnapshot) max_point() Point { return text_summary(buffer.text).lines }

pub fn (buffer &BufferSnapshot) chars() []rune { return buffer.text.runes() }

pub fn (buffer &BufferSnapshot) text_for_range(range OffsetRange) string {
	return buffer.text[clamp_int(range.start, 0, buffer.len())..clamp_int(range.end, 0, buffer.len())].clone()
}

pub fn (buffer &BufferSnapshot) text_summary_for_range(range OffsetRange) MBTextSummary {
	return text_summary(buffer.text_for_range(range))
}

pub fn (buffer &BufferSnapshot) clip_offset(offset int, bias Bias) int {
	mut result := clamp_int(offset, 0, buffer.text.len)
	for result > 0 && result < buffer.text.len && buffer.text[result] & 0xc0 == 0x80 {
		result += if bias == .left { -1 } else { 1 }
	}
	return result
}

pub fn (buffer &BufferSnapshot) offset_to_point(offset int) Point {
	return text_summary(buffer.text_for_range(OffsetRange{ end: buffer.clip_offset(offset, .left) })).lines
}

pub fn (buffer &BufferSnapshot) offset_to_offset_utf16(offset int) int {
	return text_summary(buffer.text_for_range(OffsetRange{ end: buffer.clip_offset(offset, .left) })).len_utf16
}

pub fn (buffer &BufferSnapshot) offset_to_point_utf16(offset int) PointUtf16 {
	return text_summary(buffer.text_for_range(OffsetRange{ end: buffer.clip_offset(offset, .left) })).lines_utf16()
}

pub fn (buffer &BufferSnapshot) point_to_offset(point Point) int {
	mut row := 0
	mut start := 0
	for i, ch in buffer.text.bytes() {
		if row == point.row { break }
		if ch == `\n` {
			row++
			start = i + 1
		}
	}
	if row < point.row { return buffer.len() }
	mut end := start
	for end < buffer.len() && buffer.text[end] != `\n` { end++ }
	return clamp_int(start + point.column, start, end)
}

pub fn (buffer &BufferSnapshot) line_len(row int) int {
	start := buffer.point_to_offset(Point{ row: row })
	mut end := start
	for end < buffer.len() && buffer.text[end] != `\n` { end++ }
	return end - start
}

pub fn (buffer &BufferSnapshot) clip_point(point Point, bias Bias) Point {
	return buffer.offset_to_point(buffer.clip_offset(buffer.point_to_offset(point), bias))
}

pub fn (buffer &BufferSnapshot) offset_utf16_to_offset(offset int) int {
	mut units := 0
	mut bytes := 0
	for ch in buffer.text.runes() {
		if units >= offset { break }
		units += if ch > 0xffff { 2 } else { 1 }
		bytes += ch.str().len
	}
	return bytes
}

pub fn (buffer &BufferSnapshot) clip_offset_utf16(offset int, bias Bias) int {
	mut units := 0
	for ch in buffer.text.runes() {
		next := units + if ch > 0xffff { 2 } else { 1 }
		if offset < next {
			return if bias == .left {
				units
			} else if offset > units {
				next
			} else {
				units
			}
		}
		units = next
	}
	return units
}

pub fn (buffer &BufferSnapshot) point_utf16_to_offset(point PointUtf16) int {
	start := buffer.point_to_offset(Point{ row: point.row })
	line := buffer.text_for_range(OffsetRange{ start: start, end: start + buffer.line_len(point.row) })
	mut units := 0
	mut bytes := 0
	for ch in line.runes() {
		if units >= point.column { break }
		units += if ch > 0xffff { 2 } else { 1 }
		bytes += ch.str().len
	}
	return start + bytes
}

pub fn (buffer &BufferSnapshot) clip_point_utf16(point PointUtf16, bias Bias) PointUtf16 {
	start := buffer.point_to_offset(Point{ row: point.row })
	base := buffer.offset_to_offset_utf16(start)
	line_end := buffer.offset_to_offset_utf16(start + buffer.line_len(point.row))
	offset := buffer.clip_offset_utf16(int_min(base + point.column, line_end), bias)
	return buffer.offset_to_point_utf16(buffer.offset_utf16_to_offset(offset))
}

pub fn (buffer &BufferSnapshot) point_to_point_utf16(point Point) PointUtf16 {
	return buffer.offset_to_point_utf16(buffer.point_to_offset(point))
}

pub fn (buffer &BufferSnapshot) point_utf16_to_point(point PointUtf16) Point {
	return buffer.offset_to_point(buffer.point_utf16_to_offset(point))
}

pub fn (buffer &BufferSnapshot) point_to_offset_utf16(point Point) int {
	return buffer.offset_to_offset_utf16(buffer.point_to_offset(point))
}

pub fn (buffer &BufferSnapshot) point_utf16_to_offset_utf16(point PointUtf16) int {
	return buffer.offset_to_offset_utf16(buffer.point_utf16_to_offset(point))
}

pub fn (buffer &BufferSnapshot) anchor_at(offset int, bias Bias) TextAnchor {
	return TextAnchor{ buffer_id: buffer.id, offset: offset, version: buffer.version, bias: bias }
}

pub fn (buffer &BufferSnapshot) anchor_before(offset int) TextAnchor {
	return buffer.anchor_at(offset, .left)
}

pub fn (buffer &BufferSnapshot) anchor_after(offset int) TextAnchor {
	return buffer.anchor_at(offset, .right)
}

pub fn (anchor TextAnchor) to_offset(buffer &BufferSnapshot) int {
	assert anchor.buffer_id == buffer.id
	if anchor.kind == .min { return 0 }
	if anchor.kind == .max { return buffer.len() }
	mut offset := anchor.offset
	for revision in buffer.revisions {
		if revision.version <= anchor.version { continue }
		mut delta := 0
		for edit in revision.edits {
			if offset < edit.old.start || (offset == edit.old.start && anchor.bias == .left) {
				break
			}
			if offset < edit.old.end || (offset == edit.old.end && anchor.bias == .left) {
				offset = if anchor.bias == .left { edit.new.start } else { edit.new.end }
				delta = 0
				break
			}
			delta = edit.new.end - edit.old.end
		}
		offset += delta
	}
	return clamp_int(offset, 0, buffer.len())
}

pub fn (anchor TextAnchor) to_point(buffer &BufferSnapshot) Point {
	return buffer.offset_to_point(anchor.to_offset(buffer))
}

pub fn (anchor TextAnchor) cmp(other TextAnchor, buffer &BufferSnapshot) int {
	comparison := compare_int(anchor.to_offset(buffer), other.to_offset(buffer))
	if comparison != 0 { return comparison }
	return compare_int(int(anchor.bias), int(other.bias))
}

pub fn (anchor TextAnchor) is_valid(buffer &BufferSnapshot) bool {
	return anchor.buffer_id == buffer.id && anchor.version <= buffer.version
}

pub fn (anchor TextAnchor) is_min() bool { return anchor.kind == .min }

pub fn (anchor TextAnchor) is_max() bool { return anchor.kind == .max }

pub fn (range TextAnchorRange) to_offset(buffer &BufferSnapshot) OffsetRange {
	return OffsetRange{ start: range.start.to_offset(buffer), end: range.end.to_offset(buffer) }
}

pub fn (range TextAnchorRange) to_point(buffer &BufferSnapshot) PointRange {
	return PointRange{ start: range.start.to_point(buffer), end: range.end.to_point(buffer) }
}

pub fn (range ExcerptRange) contains(anchor TextAnchor, buffer &BufferSnapshot) bool {
	return range.context.start.cmp(anchor, buffer) <= 0 && range.context.end.cmp(anchor, buffer) >= 0
}

pub fn excerpt_range(context TextAnchorRange) ExcerptRange {
	return ExcerptRange{ context: context, primary: context }
}

pub fn (path &PathKey) cmp(other &PathKey) int {
	if path.minimum != other.minimum { return if path.minimum { -1 } else { 1 } }
	if path.sort_key < other.sort_key { return -1 }
	if path.sort_key > other.sort_key { return 1 }
	return compare_u64(path.order, other.order)
}

pub fn path_key_min() PathKey { return PathKey{ minimum: true } }

pub fn path_key_sorted(order u64) PathKey { return PathKey{ order: order } }

pub fn (mut status BufferStatusCounts) add(value BufferStatus) {
	status.dirty += int(value.is_dirty)
	status.deleted_file += int(value.has_deleted_file)
	status.conflict += int(value.has_conflict)
}

pub fn (mut status BufferStatusCounts) remove(value BufferStatus) {
	status.dirty -= int(value.is_dirty)
	status.deleted_file -= int(value.has_deleted_file)
	status.conflict -= int(value.has_conflict)
}

pub fn (mut buffers BufferStateSnapshots) insert(id u64, value BufferStateSnapshot) {
	buffers.status_counts.add(value.status)
	if old := buffers.snapshots[id] { buffers.status_counts.remove(old.status) }
	buffers.snapshots[id] = value.clone()
}

pub fn (mut buffers BufferStateSnapshots) remove(id u64) {
	if old := buffers.snapshots[id] {
		buffers.status_counts.remove(old.status)
		buffers.snapshots.delete(id)
	}
}

pub fn (info DiffTransformHunkInfo) equals(other DiffTransformHunkInfo) bool {
	return info.buffer_id == other.buffer_id && info.hunk_start_anchor == other.hunk_start_anchor
}

pub fn (info DiffTransformHunkInfo) hash_key() string {
	return '${info.buffer_id}:${info.hunk_start_anchor.offset}:${info.hunk_start_anchor.version}:${int(info.hunk_start_anchor.bias)}:${int(info.hunk_start_anchor.kind)}'
}

pub fn (hunk &MultiBufferDiffHunk) status() DiffHunkStatus { return hunk.status }

pub fn (hunk &MultiBufferDiffHunk) is_created_file() bool {
	return hunk.diff_base_byte_range == OffsetRange{} && hunk.buffer_range.start.is_min() && hunk.buffer_range.end.is_max()
}

pub fn (hunk &DiffHunk) is_created_file() bool {
	return hunk.diff_base_byte_range == OffsetRange{} && hunk.buffer_range.start.is_min() && hunk.buffer_range.end.is_max()
}

pub fn (status DiffHunkStatus) is_deleted() bool { return status.kind == .deleted }

pub fn (status DiffHunkStatus) is_added() bool { return status.kind == .added }

pub fn (transform DiffTransform) hunk_info() ?DiffTransformHunkInfo {
	if transform.kind == .deleted_hunk { return transform.deleted_hunk_info }
	return transform.inserted_hunk_info
}

pub fn (transform DiffTransform) summary() DiffTransformSummary {
	return DiffTransformSummary{
		input:  if transform.kind == .buffer_content {
			transform.text_summary
		} else {
			MBTextSummary{}
		}
		output: transform.text_summary
	}
}

pub fn (summary DiffTransformSummary) excerpt_len() int { return summary.input.len }

pub fn (mut summary DiffTransformSummary) add_summary(other DiffTransformSummary) {
	summary.input.add_assign(other.input)
	summary.output.add_assign(other.output)
}

pub fn (state &DiffStateSnapshot) summary() DiffStateSummary {
	return DiffStateSummary{ max_buffer_id: state.buffer_id, added_rows: state.diff.added_rows, removed_rows: state.diff.removed_rows }
}

pub fn (state &DiffStateSnapshot) key() ?u64 { return state.buffer_id }

pub fn (mut summary DiffStateSummary) add_summary(other DiffStateSummary) {
	if id := other.max_buffer_id {
		if current := summary.max_buffer_id {
			summary.max_buffer_id = if id > current { id } else { current }
		} else {
			summary.max_buffer_id = id
		}
	}
	summary.added_rows += other.added_rows
	summary.removed_rows += other.removed_rows
}

pub fn find_diff_state(diffs []DiffStateSnapshot, id u64) ?int {
	for i, diff in diffs {
		if diff.buffer_id == id { return i }
		if diff.buffer_id > id { break }
	}
	return none
}

pub fn remove_diff_state(mut diffs []DiffStateSnapshot, id u64) {
	if index := find_diff_state(diffs, id) { diffs.delete(index) }
}

fn insert_diff_state(mut diffs []DiffStateSnapshot, state DiffStateSnapshot) {
	if index := find_diff_state(diffs, state.buffer_id) {
		diffs[index] = state.clone()
		return
	}
	mut index := 0
	for index < diffs.len && diffs[index].buffer_id < state.buffer_id { index++ }
	diffs.insert(index, state.clone())
}

pub fn new_excerpt(path PathKey, index u64, buffer &BufferSnapshot, range ExcerptRange, trailing bool) Excerpt {
	return Excerpt{ path_key: path.clone(), path_key_index: index, buffer_id: buffer.id, range: range, max_buffer_row: range.context.end.to_point(buffer).row, text_summary: buffer.text_summary_for_range(range.context.to_offset(buffer)), has_trailing_newline: trailing }
}

pub fn (excerpt &Excerpt) buffer_snapshot(snapshot &MultiBufferSnapshot) &BufferSnapshot {
	return snapshot.buffer_for_id(excerpt.buffer_id) or { panic('buffer snapshot not found for excerpt ${excerpt.buffer_id}') }
}

pub fn (excerpt &Excerpt) start_anchor() Anchor {
	return anchor_in_buffer(excerpt.path_key_index, excerpt.range.context.start)
}

pub fn (excerpt &Excerpt) end_anchor() Anchor {
	return anchor_in_buffer(excerpt.path_key_index, excerpt.range.context.end)
}

pub fn (excerpt &Excerpt) equals(other &Excerpt) bool {
	return excerpt.path_key_index == other.path_key_index && excerpt.buffer_id == other.buffer_id && excerpt.range.context == other.range.context
}

pub fn (excerpt &Excerpt) clip_anchor(anchor TextAnchor, snapshot &MultiBufferSnapshot) TextAnchor {
	buffer := excerpt.buffer_snapshot(snapshot)
	if anchor.cmp(excerpt.range.context.start, buffer) < 0 { return excerpt.range.context.start }
	if anchor.cmp(excerpt.range.context.end, buffer) > 0 { return excerpt.range.context.end }
	return anchor
}

pub fn (excerpt &Excerpt) contains(anchor Anchor, snapshot &MultiBufferSnapshot) bool {
	return excerpt.path_key_index == anchor.path && excerpt.buffer_id == anchor.text_anchor.buffer_id && excerpt.range.contains(anchor.text_anchor, excerpt.buffer_snapshot(snapshot))
}

pub fn (excerpt &Excerpt) summary() ExcerptSummary {
	mut text := excerpt.text_summary
	if excerpt.has_trailing_newline { text.add_assign(text_summary('\n')) }
	return ExcerptSummary{ path_key: excerpt.path_key.clone(), path_key_index: excerpt.path_key_index, max_anchor: excerpt.range.context.end, widest_line_number: excerpt.max_buffer_row, text: text, count: 1 }
}

pub fn excerpt_summary_min() ExcerptSummary { return ExcerptSummary{ path_key: path_key_min() } }

pub fn (summary &ExcerptSummary) len() int { return summary.text.len }

pub fn (mut summary ExcerptSummary) add_summary(other ExcerptSummary) {
	assert other.path_key.cmp(summary.path_key) >= 0
	summary.path_key = other.path_key.clone()
	summary.path_key_index = other.path_key_index
	summary.max_anchor = other.max_anchor
	summary.text.add_assign(other.text)
	summary.widest_line_number = int_max(summary.widest_line_number, other.widest_line_number)
	summary.count += other.count
}

pub fn (boundary ExcerptBoundaryInfo) start_text_anchor() TextAnchor {
	return boundary.range.context.start
}

pub fn (boundary ExcerptBoundaryInfo) buffer_id() u64 {
	return boundary.start_text_anchor().buffer_id
}

pub fn (boundary ExcerptBoundaryInfo) buffer(snapshot &MultiBufferSnapshot) &BufferSnapshot {
	return snapshot.buffer_for_id(boundary.buffer_id()) or { panic(boundary.missing_buffer_message(snapshot)) }
}

fn (boundary ExcerptBoundaryInfo) missing_buffer_message(snapshot &MultiBufferSnapshot) string {
	mut excerpt_buffer_ids := []string{}
	for excerpt in snapshot.excerpts {
		ids := '(${excerpt.buffer_id}, ${excerpt.range.context.start.buffer_id}, ${excerpt.path_key_index})'
		if excerpt_buffer_ids.len == 0 || excerpt_buffer_ids.last() != ids {
			excerpt_buffer_ids << ids
		}
	}
	mut buffer_ids := snapshot.buffers.snapshots.keys()
	buffer_ids.sort()
	mut present_buffer_ids := []string{}
	for id in buffer_ids {
		state := unsafe { &snapshot.buffers.snapshots[id] }
		present_buffer_ids << '(${id}, ${state.path_key_index})'
	}
	path := if boundary.start_anchor.kind == .normal {
		'Some(${boundary.start_anchor.path})'
	} else {
		'None'
	}
	return 'buffer snapshot not found for excerpt boundary: sought buffer ${boundary.buffer_id()} at path index ${path}; buffers present (id, path index): [${present_buffer_ids.join(', ')}]; excerpts present (buffer id, anchor buffer id, path index): [${excerpt_buffer_ids.join(', ')}]; singleton=${snapshot.singleton}, has_inverted_diff=${snapshot.has_inverted_diff}, trailing_excerpt_update_count=${snapshot.trailing_excerpt_update_count}'
}

pub fn (boundary ExcerptBoundaryInfo) equals(other ExcerptBoundaryInfo) bool {
	return boundary.start_anchor == other.start_anchor && boundary.range == other.range
}

pub fn (boundary ExcerptBoundary) starts_new_buffer() bool {
	if previous := boundary.prev { return previous.buffer_id() != boundary.next.buffer_id() }
	return true
}

pub fn build_excerpt_ranges(ranges []PointRange, context_lines int, buffer &BufferSnapshot) []ExcerptPointRange {
	mut result := []ExcerptPointRange{}
	for range in ranges {
		start := Point{ row: sat_sub(range.start.row, context_lines) }
		end_row := int_min(range.end.row + context_lines, buffer.max_point().row)
		result << ExcerptPointRange{ context: PointRange{ start: start, end: Point{ row: end_row, column: buffer.line_len(end_row) } }, primary: range }
	}
	return result
}

pub fn merge_excerpt_ranges(ranges []ExcerptPointRange) []ExcerptPointRange {
	mut sorted := ranges.clone()
	sorted.sort_with_compare(fn (a &ExcerptPointRange, b &ExcerptPointRange) int {
		return a.context.start.cmp(b.context.start)
	})
	mut result := []ExcerptPointRange{}
	for range in sorted {
		if result.len > 0 {
			last := result.last()
			if last.context.end.cmp(range.context.start) >= 0 || last.context.end.row + 1 == range.context.start.row {
				result[result.len - 1].context.end = range.context.end.max(last.context.end)
				continue
			}
		}
		result << range
	}
	return result
}

pub fn chunk_from_text(text string) Chunk {
	mut chars := []bool{len: text.len}
	mut tabs := []bool{len: text.len}
	mut newlines := []bool{len: text.len}
	for i, b in text.bytes() {
		chars[i] = b & 0xc0 != 0x80
		tabs[i] = b == `\t`
		newlines[i] = b == `\n`
	}
	return Chunk{ text: text.clone(), chars: chars, tabs: tabs, newlines: newlines }
}

fn unicode_whitespace(ch rune) bool {
	return ch in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)
}

pub fn buffer_content_title(buffer &BufferSnapshot) ?string {
	mut leading := true
	mut count := 0
	mut previous_space := false
	mut title := strings.new_builder(48)
	for ch in buffer.text.runes() {
		if leading && unicode_whitespace(ch) { continue }
		leading = false
		if ch == `\n` || count >= 40 { break }
		if unicode_whitespace(ch) {
			if !previous_space {
				title.write_u8(` `)
				count++
				previous_space = true
			}
		} else {
			title.write_string(ch.str())
			count++
			previous_space = false
		}
	}
	value := title.str().trim_right(' ')
	if value.len == 0 { return none }
	return value
}

pub fn validate_buffer_snapshot(buffer &BufferSnapshot) ! {
	if !utf8.validate_str(buffer.text) { return error('buffer ${buffer.id} has invalid UTF-8') }
}
