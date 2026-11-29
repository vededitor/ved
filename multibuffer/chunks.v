// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

import strings

fn default_buffer_chunks(buffer &BufferSnapshot, range OffsetRange, styling LanguageAwareStyling) []Chunk {
	if styling.tree_sitter || styling.diagnostics {
		panic('native language-aware BufferChunks adapter is required')
	}
	if range.is_empty() { return []Chunk{} }
	return [chunk_from_text(buffer.text_for_range(range))]
}

fn missing_grapheme_counter(_ string) int {
	panic('native UnicodeSegmentation grapheme counter is required')
}

pub fn (buffer &BufferSnapshot) chunks(range OffsetRange, styling LanguageAwareStyling) []Chunk {
	return buffer.chunk_provider(buffer, range, styling)
}

pub fn (snapshot &^a MultiBufferSnapshot) chunks[^a](range OffsetRange, styling LanguageAwareStyling) MultiBufferChunks[^a] {
	mut result := MultiBufferChunks[^a]{ snapshot: snapshot, cursor: snapshot.cursor(), language_aware: styling }
	result.seek(range)
	return result
}

pub fn (mut chunks MultiBufferChunks[^a]) seek[^a](range OffsetRange) {
	assert range.start >= 0 && range.end >= range.start && range.end <= chunks.snapshot.len()
	end_index := chunks.snapshot.transform_seek(DimensionValue{ offset: range.end }, .right, false)
	end_prefix := chunks.snapshot.transform_prefix(end_index)
	mut excerpt_end := end_prefix.input.len
	if end_index < chunks.snapshot.diff_transforms.len && chunks.snapshot.diff_transforms[end_index].kind == .buffer_content {
		excerpt_end += range.end - end_prefix.output.len
	}
	start_index := chunks.snapshot.transform_seek(DimensionValue{ offset: range.start }, .right, false)
	start_prefix := chunks.snapshot.transform_prefix(start_index)
	mut excerpt_start := start_prefix.input.len
	if start_index < chunks.snapshot.diff_transforms.len && chunks.snapshot.diff_transforms[start_index].kind == .buffer_content {
		excerpt_start += range.start - start_prefix.output.len
	}
	chunks.seek_to_excerpt_offset_range(OffsetRange{ start: excerpt_start, end: excerpt_end })
	chunks.range = range
	chunks.cursor.seek(range.start)
}

pub fn (chunks &MultiBufferChunks[^a]) offset[^a]() int { return chunks.range.start }

fn (mut chunks MultiBufferChunks[^a]) seek_to_excerpt_offset_range[^a](range OffsetRange) {
	chunks.excerpt_offset_range = range
}

fn slice_chunk(chunk &Chunk, start int, end int) Chunk {
	return Chunk{
		text:          chunk.text[start..end].clone()
		chars:         if chunk.chars.len >= end {
			chunk.chars[start..end].clone()
		} else {
			[]bool{}
		}
		tabs:          if chunk.tabs.len >= end { chunk.tabs[start..end].clone() } else { []bool{} }
		newlines:      if chunk.newlines.len >= end {
			chunk.newlines[start..end].clone()
		} else {
			[]bool{}
		}
		style_id:      chunk.style_id
		diagnostic_id: chunk.diagnostic_id
	}
}

fn (mut chunks MultiBufferChunks[^a]) next_excerpt_chunk[^a]() ?Chunk {
	if chunks.excerpt_offset_range.is_empty() { return none }
	index := chunks.snapshot.excerpt_seek(DimensionValue{ offset: chunks.excerpt_offset_range.start }, .right)
	if index >= chunks.snapshot.excerpts.len { return none }
	excerpt := &chunks.snapshot.excerpts[index]
	start := chunks.snapshot.excerpt_prefix(index).len
	mut excerpt_chunks := excerpt.chunks_in_range(OffsetRange{ start: chunks.excerpt_offset_range.start - start, end: chunks.excerpt_offset_range.end - start }, chunks.language_aware, chunks.snapshot)
	chunk := excerpt_chunks.next()?
	chunks.excerpt_offset_range.start += chunk.text.len
	return chunk
}

pub fn (mut chunks MultiBufferChunks[^a]) next[^a]() ?Chunk {
	if chunks.range.start >= chunks.range.end { return none }
	for {
		region := chunks.cursor.region() or { return none }
		if chunks.range.start < region.range.end { break }
		chunks.cursor.next()
	}
	region := chunks.cursor.region()?
	buffer := chunks.snapshot.region_buffer(region)
	start := region.buffer_range.start + chunks.range.start - region.range.start
	end := int_min(region.buffer_range.start + chunks.range.end - region.range.start, region.buffer_range.end)
	if start < end {
		values := buffer.chunks(OffsetRange{ start: start, end: end }, chunks.language_aware)
		if values.len == 0 { panic('native BufferChunks returned no text for a nonempty range') }
		chunk := &values[0]
		if chunk.text.len == 0 { panic('native BufferChunks yielded an empty chunk') }
		limit := int_min(chunks.range.end, region.range.end) - chunks.range.start
		mut split := int_min(limit, chunk.text.len)
		for split < chunk.text.len && chunk.text[split] & 0xc0 == 0x80 { split++ }
		out := slice_chunk(chunk, 0, split)
		chunks.range.start += split
		if region.is_main_buffer { chunks.excerpt_offset_range.start += split }
		return out
	}
	if region.has_trailing_newline && chunks.range.start < region.range.end {
		chunks.range.start++
		if region.is_main_buffer { chunks.excerpt_offset_range.start++ }
		return chunk_from_text('\n')
	}
	chunks.cursor.next()
	return chunks.next()
}

pub fn (excerpt &Excerpt) chunks_in_range(range OffsetRange, styling LanguageAwareStyling, snapshot &MultiBufferSnapshot) ExcerptChunks {
	buffer := excerpt.buffer_snapshot(snapshot)
	content_start := excerpt.range.context.start.to_offset(buffer)
	chunks_start := content_start + int_min(range.start, excerpt.text_summary.len)
	chunks_end := content_start + int_min(range.end, excerpt.text_summary.len)
	return ExcerptChunks{ chunks: buffer.chunks(OffsetRange{ start: chunks_start, end: chunks_end }, styling), end: excerpt.end_anchor(), has_footer: excerpt.has_trailing_newline && range.start <= excerpt.text_summary.len && range.end > excerpt.text_summary.len }
}

pub fn (excerpt &Excerpt) seek_chunks(mut chunks ExcerptChunks, range OffsetRange, snapshot &MultiBufferSnapshot) {
	replacement := excerpt.chunks_in_range(range, LanguageAwareStyling{}, snapshot)
	chunks.chunks = replacement.chunks.clone()
	chunks.index = 0
	chunks.has_footer = replacement.has_footer
}

pub fn (mut chunks ExcerptChunks) next() ?Chunk {
	if chunks.index < chunks.chunks.len {
		chunk := chunks.chunks[chunks.index].clone()
		chunks.index++
		return chunk
	}
	if chunks.has_footer {
		chunks.has_footer = false
		return chunk_from_text('\n')
	}
	return none
}

pub fn (snapshot &MultiBufferSnapshot) text() string {
	mut builder := strings.new_builder(snapshot.len())
	mut chunks := snapshot.chunks(OffsetRange{ end: snapshot.len() }, LanguageAwareStyling{})
	for {
		chunk := chunks.next() or { break }
		builder.write_string(chunk.text)
	}
	return builder.str()
}

pub fn (snapshot &MultiBufferSnapshot) text_for_range(range OffsetRange) []string {
	mut out := []string{}
	mut chunks := snapshot.chunks(range, LanguageAwareStyling{})
	for {
		chunk := chunks.next() or { break }
		out << chunk.text.clone()
	}
	return out
}

pub fn (snapshot &MultiBufferSnapshot) chars_at(offset int) []rune {
	mut out := []rune{}
	for chunk in snapshot.text_for_range(OffsetRange{ start: offset, end: snapshot.len() }) {
		out << chunk.runes()
	}
	return out
}

pub fn (snapshot &^a MultiBufferSnapshot) reversed_chunks_in_range[^a](range OffsetRange) ReversedMultiBufferChunks[^a] {
	mut cursor := snapshot.cursor()
	cursor.seek(range.end)
	return ReversedMultiBufferChunks[^a]{ snapshot: snapshot, cursor: cursor, start: range.start, offset: range.end }
}

pub fn (mut chunks ReversedMultiBufferChunks[^a]) next[^a]() ?string {
	if chunks.offset <= chunks.start { return none }
	mut region := chunks.cursor.region()?
	if chunks.offset == region.range.start {
		chunks.cursor.prev()
		region = chunks.cursor.region()?
	}
	if chunks.offset == region.range.end && region.has_trailing_newline {
		chunks.offset--
		return '\n'
	}
	buffer := chunks.snapshot.region_buffer(region)
	start := region.buffer_range.start + sat_sub(chunks.start, region.range.start)
	end := int_min(region.buffer_range.start + chunks.offset - region.range.start, region.buffer_range.end)
	if end <= start { return none }
	chunk := buffer.text_for_range(OffsetRange{ start: start, end: end })
	chunks.offset -= chunk.len
	return chunk
}

pub fn (snapshot &MultiBufferSnapshot) reversed_chars_at(offset int) []rune {
	mut out := []rune{}
	mut chunks := snapshot.reversed_chunks_in_range(OffsetRange{ end: offset })
	for {
		chunk := chunks.next() or { break }
		mut chars := chunk.runes()
		chars.reverse_in_place()
		out << chars
	}
	return out
}

pub fn (snapshot &MultiBufferSnapshot) is_line_blank(row int) bool {
	start := snapshot.point_to_offset(Point{ row: row })
	end := snapshot.point_to_offset(Point{ row: row, column: snapshot.line_len(row) })
	for chunk in snapshot.text_for_range(OffsetRange{ start: start, end: end }) {
		for ch in chunk.runes() { if !unicode_whitespace(ch) { return false } }
	}
	return true
}

pub fn (snapshot &MultiBufferSnapshot) contains_str_at(offset int, needle string) bool {
	if offset != snapshot.clip_offset(offset, .left) { return false }
	mut bytes := snapshot.bytes_in_range(OffsetRange{ start: offset, end: snapshot.len() })
	mut matched := 0
	for {
		chunk := bytes.next() or { break }
		for byte in chunk {
			if matched == needle.len { return true }
			if byte != needle[matched] { return false }
			matched++
		}
	}
	return matched == needle.len
}

pub fn (snapshot &^a MultiBufferSnapshot) bytes_in_range[^a](range OffsetRange) MultiBufferBytes[^a] {
	mut chunks := snapshot.chunks(range, LanguageAwareStyling{})
	first := if chunk := chunks.next() { chunk.text.bytes() } else { []u8{} }
	return MultiBufferBytes[^a]{ range: range, chunks: chunks, chunk: first }
}

pub fn (mut bytes MultiBufferBytes[^a]) consume[^a](length int) {
	bytes.range.start += length
	bytes.chunk = bytes.chunk[length..].clone()
	if !bytes.range.is_empty() && bytes.chunk.len == 0 {
		if chunk := bytes.chunks.next() { bytes.chunk = chunk.text.bytes() }
	}
}

pub fn (mut bytes MultiBufferBytes[^a]) next[^a]() ?[]u8 {
	if bytes.chunk.len == 0 { return none }
	out := bytes.chunk.clone()
	bytes.consume(out.len)
	return out
}

pub fn (mut bytes MultiBufferBytes[^a]) read[^a](mut destination []u8) int {
	length := int_min(destination.len, bytes.chunk.len)
	for i in 0 .. length { destination[i] = bytes.chunk[i] }
	if length > 0 { bytes.consume(length) }
	return length
}

pub fn (snapshot &^a MultiBufferSnapshot) reversed_bytes_in_range[^a](range OffsetRange) ReversedMultiBufferBytes[^a] {
	mut chunks := snapshot.reversed_chunks_in_range(range)
	chunk := if first := chunks.next() { first.bytes() } else { []u8{} }
	return ReversedMultiBufferBytes[^a]{ range: range, chunks: chunks, chunk: chunk }
}

pub fn (mut bytes ReversedMultiBufferBytes[^a]) read[^a](mut destination []u8) int {
	length := int_min(destination.len, bytes.chunk.len)
	for i in 0 .. length { destination[i] = bytes.chunk[length - 1 - i] }
	if length > 0 {
		bytes.range.end -= length
		bytes.chunk = bytes.chunk[..bytes.chunk.len - length].clone()
		if !bytes.range.is_empty() && bytes.chunk.len == 0 {
			if chunk := bytes.chunks.next() { bytes.chunk = chunk.bytes() }
		}
	}
	return length
}

pub fn (snapshot &^a MultiBufferSnapshot) row_infos[^a](start_row int) MultiBufferRows[^a] {
	mut cursor := snapshot.cursor()
	cursor.seek_point(Point{ row: start_row })
	mut result := MultiBufferRows[^a]{ snapshot: snapshot, is_empty: snapshot.excerpts.len == 0, is_singleton: snapshot.singleton, cursor: cursor }
	result.seek(start_row)
	return result
}

pub fn (mut rows MultiBufferRows[^a]) seek[^a](row int) {
	rows.point = Point{ row: row }
	rows.cursor.seek_point(rows.point)
}

fn expansion(up bool, down bool, start Anchor) ?ExpandInfo {
	if !up && !down { return none }
	return ExpandInfo{
		direction:    if up && down {
			.up_and_down
		} else if up {
			.up
		} else {
			.down
		}
		start_anchor: start
	}
}

pub fn (mut rows MultiBufferRows[^a]) next[^a]() ?RowInfo {
	if rows.is_empty && rows.point.row == 0 {
		rows.point = rows.point.add(Point{ row: 1 })
		return RowInfo{ buffer_row: 0, multibuffer_row: 0 }
	}
	mut region := rows.cursor.region()?
	for rows.point.cmp(rows.snapshot.offset_to_point(region.range.end)) >= 0 {
		rows.cursor.next()
		if next := rows.cursor.region() {
			region = next
		} else if rows.point == rows.snapshot.max_point() {
			index := clamp_int(rows.cursor.excerpt_index, 0, rows.snapshot.excerpts.len - 1)
			excerpt := &rows.snapshot.excerpts[index]
			buffer := excerpt.buffer_snapshot(rows.snapshot)
			last_row := excerpt.range.context.end.to_point(buffer).row
			first_row := excerpt.range.context.start.to_point(buffer).row
			deleted := if status := region.diff_hunk_status { status.is_deleted() } else { false }
			expand := if rows.is_singleton {
				?ExpandInfo(none)
			} else {
				expansion(first_row == last_row && last_row > 0 && !deleted, last_row < buffer.max_point().row, excerpt.start_anchor())
			}
			row := rows.point.row
			rows.point = rows.point.add(Point{ row: 1 })
			return RowInfo{ buffer_id: excerpt.buffer_id, buffer_row: last_row, multibuffer_row: row, expand_info: expand }
		} else {
			return none
		}
	}
	buffer := rows.snapshot.region_buffer(region)
	excerpt := &rows.snapshot.excerpts[region.excerpt_index]
	start := rows.snapshot.offset_to_point(region.range.start)
	end := rows.snapshot.offset_to_point(region.range.end)
	point := buffer.offset_to_point(region.buffer_range.start).add(rows.point.sub(start))
	up := rows.point.row == start.row && rows.cursor.is_at_start_of_excerpt() && point.row > 0
	down := ((excerpt.has_trailing_newline && rows.point.row + 1 == end.row) || (!excerpt.has_trailing_newline && rows.point.row == end.row)) && rows.cursor.is_at_end_of_excerpt() && point.row < buffer.max_point().row
	expand := if rows.is_singleton {
		?ExpandInfo(none)
	} else {
		expansion(up, down, excerpt.start_anchor())
	}
	status := if rows.point.lt(end) { region.diff_hunk_status } else { ?DiffHunkStatus(none) }
	result := RowInfo{ buffer_id: buffer.id, buffer_row: point.row, multibuffer_row: rows.point.row, diff_status: status, expand_info: expand }
	rows.point = rows.point.add(Point{ row: 1 })
	return result
}

pub fn (snapshot &MultiBufferSnapshot) grapheme_count_for_range(range OffsetRange) int {
	mut text := strings.new_builder(range.end - range.start)
	for chunk in snapshot.text_for_range(range) { text.write_string(chunk) }
	return snapshot.grapheme_counter(text.str())
}

pub struct DebugAnnotation implements IClone {
pub:
	ranges []TextAnchorRange
	text   string
}

pub struct DebugRanges implements Owned {
pub mut:
	annotations map[string]DebugAnnotation
}

pub fn (snapshot &MultiBufferSnapshot) debug(ranges []OffsetRange, value string, callsite string, mut annotations DebugRanges) {
	snapshot.debug_with_key(callsite, ranges, value, mut annotations)
}

pub fn (snapshot &MultiBufferSnapshot) debug_with_key(key string, ranges []OffsetRange, value string, mut annotations DebugRanges) {
	mut out := []TextAnchorRange{}
	for range in ranges {
		for part in snapshot.range_to_buffer_ranges(range) {
			buffer := snapshot.buffer_for_id(part.buffer_id) or { continue }
			out << TextAnchorRange{ start: buffer.anchor_after(part.range.start), end: buffer.anchor_before(part.range.end) }
		}
	}
	annotations.annotations[key] = DebugAnnotation{ ranges: out, text: value.clone() }
}

pub fn to_multi_buffer_debug_ranges(offsets []int, snapshot &MultiBufferSnapshot) []OffsetRange {
	mut result := []OffsetRange{}
	for offset in offsets {
		assert offset <= snapshot.len()
		result << OffsetRange{ start: offset, end: offset }
	}
	return result
}

pub fn to_multi_buffer_debug_range(range OffsetRange, snapshot &MultiBufferSnapshot) []OffsetRange {
	assert range.start <= snapshot.len() && range.end <= snapshot.len()
	return [range]
}
