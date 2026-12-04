// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

// Retained immutable owners replace Rust's borrowed cursor aggregates. Text in
// yielded chunks is owned; no pointer into a moved/released cursor escapes.
pub struct WrapChunks implements Owned {
	snapshot WrapSnapshot
	options  ChunkOptions
mut:
	input_chunks    []Chunk
	chunk_index     int
	input_chunk     []Chunk
	output_position Point
	max_output_row  u32
	transform_index int
}

pub fn (s &WrapSnapshot) chunks(rows RowRange, options ChunkOptions) !WrapChunks {
	mut result := WrapChunks{ snapshot: s.clone(), options: options }
	result.seek(rows)!
	return result
}

pub fn (mut chunks WrapChunks) seek(rows RowRange) ! {
	start := Point{ row: rows.start }
	end := WrapPoint.new(rows.end, 0)
	c := find_transform(&chunks.snapshot.transforms, start, false, .right)
	mut input_start := c.start.input.lines
	if c.index < chunks.snapshot.transforms.len && !chunks.snapshot.transforms[c.index].wrapped {
		input_start = input_start.add(start.sub(c.start.output.lines))
	}
	input_end := chunks.snapshot.to_tab_point(end)
	maximum := chunks.snapshot.tab_snapshot.max_point()
	chunks.input_chunks = chunks.snapshot.tab_snapshot.chunks(PointRange{ start: point_min(input_start, maximum), end: point_min(input_end, maximum) }, chunks.options.clone())!
	chunks.chunk_index = 0
	chunks.input_chunk = []Chunk{}
	chunks.output_position = start
	chunks.max_output_row = rows.end
	chunks.transform_index = c.index
}

pub fn (mut chunks WrapChunks) next() ?Chunk {
	if chunks.output_position.row >= chunks.max_output_row || chunks.transform_index >= chunks.snapshot.transforms.len {
		return none
	}
	c := cursor_at(&chunks.snapshot.transforms, chunks.transform_index)
	t := chunks.snapshot.transforms[chunks.transform_index]
	if t.wrapped {
		text := '\n' + ' '.repeat(int(t.indent))
		mut start := 0
		mut end := text.len
		mut summary := t.summary.output.lines
		if point_before(c.start.output.lines, chunks.output_position) {
			start = 1
			summary.row = 0
		} else if chunks.output_position.row + 1 >= chunks.max_output_row {
			end = 1
			summary.column = 0
		}
		chunks.output_position = chunks.output_position.add(summary)
		chunks.transform_index++
		// Source synthetic chunks have default (zero) masks and metadata.
		return Chunk{ text: text[start..end].clone() }
	}
	if chunks.input_chunk.len == 0 || chunks.input_chunk[0].text.len == 0 {
		if chunks.chunk_index >= chunks.input_chunks.len { return none }
		chunks.input_chunk = [chunks.input_chunks[chunks.chunk_index].clone()]
		chunks.chunk_index++
	}
	mut input_len := 0
	for ch in chunks.input_chunk[0].text.runes() {
		width := rune_width(ch)
		input_len += int(width)
		if ch == `\n` {
			chunks.output_position.row++
			chunks.output_position.column = 0
		} else {
			chunks.output_position.column += width
		}
		if !point_before(chunks.output_position, c.end.output.lines) {
			chunks.transform_index++
			break
		}
	}
	prefix := chunks.input_chunk[0].with_text(chunks.input_chunk[0].text[..input_len].clone(), 0, input_len)
	suffix := chunks.input_chunk[0].with_text(chunks.input_chunk[0].text[input_len..].clone(), input_len, chunks.input_chunk[0].text.len)
	chunks.input_chunk = [suffix]
	return prefix
}

pub struct WrapRows implements Owned, IClone {
	snapshot WrapSnapshot
mut:
	input_rows     []RowInfo
	row_index      int
	input_row      RowInfo
	output_row     u32
	soft_wrapped   bool
	max_output_row u32
}

pub fn (s &WrapSnapshot) row_infos(start u32) WrapRows {
	mut rows := WrapRows{ snapshot: s.clone(), max_output_row: s.max_point().row() }
	rows.seek(start)
	return rows
}

pub fn (mut rows WrapRows) seek(start u32) {
	c := find_transform(&rows.snapshot.transforms, Point{ row: start }, false, .left)
	mut input := c.start.input.lines.row
	if c.index < rows.snapshot.transforms.len && !rows.snapshot.transforms[c.index].wrapped {
		input += start - c.start.output.lines.row
	}
	rows.soft_wrapped = c.index < rows.snapshot.transforms.len && rows.snapshot.transforms[c.index].wrapped
	rows.input_rows = rows.snapshot.tab_snapshot.rows(input)
	assert rows.input_rows.len > 0
	rows.input_row = rows.input_rows[0]
	rows.row_index = 1
	rows.output_row = start
}

pub fn (mut rows WrapRows) next() ?RowInfo {
	if rows.output_row > rows.max_output_row { return none }
	row := rows.input_row
	wrapped := rows.soft_wrapped
	rows.output_row++
	c := find_transform(&rows.snapshot.transforms, Point{ row: rows.output_row }, false, .left)
	if c.index < rows.snapshot.transforms.len && !rows.snapshot.transforms[c.index].wrapped {
		assert rows.row_index < rows.input_rows.len
		rows.input_row = rows.input_rows[rows.row_index]
		rows.row_index++
		rows.soft_wrapped = false
	} else {
		rows.soft_wrapped = true
	}
	return if wrapped {
		RowInfo{ diff_status: row.diff_status, has_wrapped_buffer_row: row.has_buffer_row, wrapped_buffer_row: row.buffer_row }
	} else {
		row
	}
}
