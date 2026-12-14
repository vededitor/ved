// SPDX-License-Identifier: GPL-3.0-or-later
module blockmap

import modules.text.multibuffer

// An explicit identity adapter for a supplied buffer without inlays, folds,
// tab expansion, soft wraps or highlights. Native display maps supply their
// own projections instead of silently falling back to this adapter.
pub fn unwrapped_snapshot(buffer multibuffer.MultiBufferSnapshot) WrapSnapshot {
	mut rows := buffer.row_infos(0)
	mut lines := []WrapLine{}
	for text in buffer.text().split('\n') {
		lines << WrapLine{ text: text.clone(), info: rows.next() or { multibuffer.RowInfo{} } }
	}
	return WrapSnapshot{
		buffer:            buffer
		lines:             lines
		make_wrap:         unwrapped_make
		to_buffer:         unwrapped_inverse
		previous_boundary: unwrapped_previous
		next_boundary:     unwrapped_next
		fold_intersection: unwrapped_fold
		styled_chunks:     unwrapped_chunks
	}
}

fn unwrapped_make(snapshot &WrapSnapshot, point multibuffer.Point, bias multibuffer.Bias) WrapPoint {
	p := snapshot.buffer.clip_point(point, bias)
	return WrapPoint{ row: p.row, column: p.column }
}

fn unwrapped_inverse(snapshot &WrapSnapshot, point WrapPoint, bias multibuffer.Bias) multibuffer.Point {
	return snapshot.buffer.clip_point(multibuffer.Point{ row: point.row, column: point.column }, bias)
}

fn unwrapped_previous(_ &WrapSnapshot, point WrapPoint) int { return point.row }

fn unwrapped_next(snapshot &WrapSnapshot, point WrapPoint) ?int {
	if point.row < snapshot.max_point().row { return point.row + 1 }
	return none
}

fn unwrapped_fold(_ &WrapSnapshot, _ multibuffer.Point) bool { return false }

fn unwrapped_chunks(snapshot &WrapSnapshot, range RowRange, styling multibuffer.LanguageAwareStyling, highlights &Highlights) []multibuffer.Chunk {
	assert highlights.values.len == 0, 'unwrapped adapter does not synthesize native highlights'
	if range.start >= range.end { return []multibuffer.Chunk{} }
	start := snapshot.buffer.point_to_offset(multibuffer.Point{ row: range.start })
	end := if range.end > snapshot.buffer.max_point().row {
		snapshot.buffer.len()
	} else {
		snapshot.buffer.point_to_offset(multibuffer.Point{ row: range.end })
	}
	mut chunks := snapshot.buffer.chunks(multibuffer.OffsetRange{ start: start, end: end }, styling)
	mut result := []multibuffer.Chunk{}
	for {
		chunk := chunks.next() or { break }
		result << chunk
	}
	return result
}

pub fn example_summary() string {
	buffer := multibuffer.MultiBufferSnapshot{ singleton: true }
	block_map := new_block_map(unwrapped_snapshot(buffer), 2, 1)
	snapshot := block_map.snapshot()
	return 'Block map: ${snapshot.max_point().row + 1} display row, ownership-checked transforms'
}
