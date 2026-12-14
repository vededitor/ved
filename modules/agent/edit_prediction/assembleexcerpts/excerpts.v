// Zed crates/edit_prediction_context/src/assemble_excerpts.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module assembleexcerpts

pub const max_outline_item_body_size = 512

pub struct Point {
pub mut:
	row u32
	column u32
}
pub struct PointRange {
pub mut:
	start Point
	end Point
}
pub struct OrderedRange {
pub mut:
	range PointRange
	order int
}
pub struct RowRange {
pub:
	start u32
	end u32
	order int
}
pub struct OutlineItem {
pub:
	range PointRange
	body ?PointRange
	depth int
}

// Buffer snapshot adapter; ranges and points are scalar copies.
pub interface BufferSnapshot {
	line_len(row u32) u32
	offset(point Point) int
	outline_items() []OutlineItem
}
fn cmp(a Point, b Point) int {
	if a.row < b.row { return -1 }
	if a.row > b.row { return 1 }
	if a.column < b.column { return -1 }
	if a.column > b.column { return 1 }
	return 0
}
fn compare_ranges(a &OrderedRange, b &OrderedRange) int {
	start := cmp(a.range.start, b.range.start)
	if start != 0 { return start }
	return cmp(b.range.end, a.range.end)
}
pub fn merge_ranges(mut ranges []OrderedRange) {
	ranges.sort_with_compare(compare_ranges)
	mut index := 1
	for index < ranges.len {
		mut prev := ranges[index - 1].range.end
		if prev.column > 0 { prev = Point{row: prev.row + 1} }
		if cmp(Point{row: prev.row + 1}, ranges[index].range.start) >= 0 {
			removed := ranges[index]
			ranges.delete(index)
			if cmp(removed.range.end, ranges[index - 1].range.end) > 0 {
				ranges[index - 1].range.end = removed.range.end
			}
			if removed.order < ranges[index - 1].order { ranges[index - 1].order = removed.order }
		} else { index++ }
	}
}
fn clip_range_to_lines(range PointRange, inward bool, buffer &BufferSnapshot) PointRange {
	mut result := range
	if inward {
		if result.start.column > 0 { result.start.column = buffer.line_len(result.start.row) }
		result.end.column = 0
	} else {
		result.start.column = 0
		if result.end.column > 0 { result.end.column = buffer.line_len(result.end.row) }
	}
	return result
}
fn add_outline_item(item PointRange, body ?PointRange, order int, buffer &BufferSnapshot, mut ranges []OrderedRange) {
	if b := body {
		clipped := clip_range_to_lines(b, true, buffer)
		if cmp(item.start, clipped.start) < 0 {
			ranges << OrderedRange{range: PointRange{start: item.start, end: clipped.start}, order: order}
		}
		if cmp(clipped.end, item.end) < 0 {
			ranges << OrderedRange{range: PointRange{start: clipped.end, end: item.end}, order: order}
		}
	} else {
		mut range := item
		range.start.column = 0
		range.end.column = buffer.line_len(range.end.row)
		ranges << OrderedRange{range: range, order: order}
	}
}
pub fn assemble_excerpt_ranges(buffer &BufferSnapshot, input_ranges []OrderedRange) []RowRange {
	return assemble_with_limit(buffer, input_ranges, max_outline_item_body_size)
}
// Tests can supply the original test-only threshold of 24.
pub fn assemble_with_limit(buffer &BufferSnapshot, input_ranges []OrderedRange, limit int) []RowRange {
	mut ranges := []OrderedRange{cap: input_ranges.len}
	for item in input_ranges {
		ranges << OrderedRange{range: clip_range_to_lines(item.range, false, buffer), order: item.order}
	}
	merge_ranges(mut ranges)
	mut outline_ranges := []OrderedRange{}
	outline := buffer.outline_items()
	mut ix := 0
	for input in ranges {
		for ix < outline.len {
			item := outline[ix]
			item_range := clip_range_to_lines(item.range, false, buffer)
			if cmp(item_range.start, input.range.start) > 0 { break }
			if cmp(item_range.end, input.range.start) > 0 {
				mut body := ?PointRange(none)
				if b := item.body {
					clipped := clip_range_to_lines(b, true, buffer)
					if buffer.offset(clipped.end) - buffer.offset(clipped.start) > limit { body = clipped }
				}
				add_outline_item(item_range, body, input.order, buffer, mut outline_ranges)
				if b := body {
					if cmp(input.range.start, b.start) < 0 {
						mut child := ix + 1
						for child < outline.len {
							next := outline[child]
							if cmp(next.range.end, b.end) > 0 { break }
							if next.depth == item.depth + 1 {
								mut next_body := ?PointRange(none)
								if nb := next.body { next_body = clip_range_to_lines(nb, true, buffer) }
								add_outline_item(clip_range_to_lines(next.range, false, buffer), next_body, input.order, buffer, mut outline_ranges)
							}
							child++
						}
					}
				}
			}
			ix++
		}
	}
	ranges << outline_ranges
	merge_ranges(mut ranges)
	mut result := []RowRange{cap: ranges.len}
	for item in ranges { result << RowRange{start: item.range.start.row, end: item.range.end.row, order: item.order} }
	return result
}
