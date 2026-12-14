// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer

pub fn (snapshot &'a BlockSnapshot) chunks['a](rows RowRange, language_aware multibuffer.LanguageAwareStyling, masked bool, highlights &'a Highlights) BlockChunks['a] {
	location := locate(&snapshot.transforms, rows.start, false, .right)
	mut input_start := location.input
	mut input_end := location.input
	if location.index < snapshot.transforms.len && snapshot.transforms[location.index].block == none {
		input_start += rows.start - location.output
		input_end += min(rows.end - location.output, snapshot.transforms[location.index].summary_data.input_rows)
	}
	return BlockChunks['a]{
		snapshot:       snapshot
		index:          location.index
		input_start:    location.input
		output_start:   location.output
		output_row:     rows.start
		max_output_row: min(rows.end, transform_summary(&snapshot.transforms).output_rows)
		masked:         masked
		language_aware: language_aware
		highlights:     highlights
		input_chunks:   snapshot.wrap_snapshot.styled_chunks(&snapshot.wrap_snapshot, RowRange{ start: input_start, end: input_end }, language_aware, highlights)
	}
}

// Go to the next transform, skipping zero-height blocks.
fn (mut chunks BlockChunks['a]) advance['a]() {
	chunks.input_chunk = multibuffer.Chunk{}
	chunks.index++
	for chunks.index < chunks.snapshot.transforms.len {
		if block := chunks.snapshot.transforms[chunks.index].block_copy() {
			if block.height() == 0 {
				chunks.index++
				continue
			}
		}
		break
	}
	if chunks.index >= chunks.snapshot.transforms.len { return }
	location := location_at(&chunks.snapshot.transforms, chunks.index)
	chunks.input_start = location.input
	chunks.output_start = location.output
	if chunks.snapshot.transforms[chunks.index].block == none && location.output < chunks.max_output_row {
		end := min(location.input_end, location.input + chunks.max_output_row - location.output)
		chunks.input_chunks = chunks.snapshot.wrap_snapshot.styled_chunks(&chunks.snapshot.wrap_snapshot,
			RowRange{ start: location.input, end: end }, chunks.language_aware, chunks.highlights)
		chunks.chunk_index = 0
	}
}

fn newline_chunk(lines int) multibuffer.Chunk {
	return multibuffer.Chunk{ text: '\n'.repeat(lines), chars: []bool{len: lines, init: true} }
}

fn shift_mask(mask &[]bool, offset int) []bool {
	if offset >= mask.len { return []bool{} }
	return (*mask)[offset..].clone()
}

pub fn (mut chunks BlockChunks['a]) next['a]() ?multibuffer.Chunk {
	if chunks.output_row >= chunks.max_output_row { return none }
	if chunks.line_count_overflow > 0 {
		lines := min(chunks.line_count_overflow, 128)
		chunks.line_count_overflow -= lines
		chunks.output_row += lines
		return newline_chunk(lines)
	}
	if chunks.index >= chunks.snapshot.transforms.len { return none }
	location := location_at(&chunks.snapshot.transforms, chunks.index)
	if chunks.snapshot.transforms[chunks.index].block != none {
		mut end := location.output_end
		chunks.advance()
		if chunks.index == chunks.snapshot.transforms.len { end-- }
		count := max(0, min(chunks.max_output_row, end) - chunks.output_row)
		lines := min(count, 128)
		chunks.line_count_overflow = count - lines
		chunks.output_row += lines
		return newline_chunk(lines)
	}
	if chunks.input_chunk.text.len == 0 {
		if chunks.chunk_index < chunks.input_chunks.len {
			chunks.input_chunk = chunks.input_chunks[chunks.chunk_index].clone()
			chunks.chunk_index++
		} else {
			if chunks.output_row < chunks.max_output_row {
				chunks.output_row++
				chunks.advance()
				if chunks.index < chunks.snapshot.transforms.len { return newline_chunk(1) }
			}
			return none
		}
	}
	prefix_rows, prefix_bytes := offset_for_row(&chunks.input_chunk.text, location.output_end - chunks.output_row)
	chunks.output_row += prefix_rows
	mut prefix := chunks.input_chunk.text[..prefix_bytes].clone()
	chunks.input_chunk.text = chunks.input_chunk.text[prefix_bytes..].clone()
	shift := max(0, prefix_bytes - 1)
	chunks.input_chunk.tabs = shift_mask(&chunks.input_chunk.tabs, shift)
	chunks.input_chunk.chars = shift_mask(&chunks.input_chunk.chars, shift)
	chunks.input_chunk.newlines = shift_mask(&chunks.input_chunk.newlines, shift)
	mut tabs := chunks.input_chunk.tabs.clone()
	mut chars := chunks.input_chunk.chars.clone()
	mut newlines := chunks.input_chunk.newlines.clone()
	if chunks.masked {
		// Keep one bullet per Unicode scalar, including multibyte input, so
		// source/output character counts agree for cursor calculations.
		length := prefix.runes().len
		prefix = '*'.repeat(length)
		chars = []bool{len: length, init: true}
		tabs = []bool{}
		newlines = []bool{}
	}
	result := multibuffer.Chunk{
		text:          prefix
		tabs:          tabs
		chars:         chars
		newlines:      newlines
		style_id:      chunks.input_chunk.style_id
		diagnostic_id: chunks.input_chunk.diagnostic_id
	}
	if chunks.output_row == location.output_end { chunks.advance() }
	return result
}
