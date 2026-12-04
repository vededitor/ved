// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxmap

pub fn flatten_capture_regions(range ByteRange, captures &[]CaptureRange) []HighlightRegion {
	mut result := []HighlightRegion{}
	mut stack := []CaptureRange{}
	mut offset := range.start
	mut next := 0
	for {
		mut retained := []CaptureRange{}
		for capture in stack { if capture.range.end > offset { retained << capture } }
		stack = retained.clone()
		for next < captures.len {
			capture := captures[next]
			if capture.range.start > offset { break }
			if capture.range.end > offset { stack << capture }
			next++
		}
		mut boundary := range.end
		for capture in stack { boundary = u64_min(boundary, capture.range.end) }
		if next < captures.len { boundary = u64_min(boundary, captures[next].range.start) }
		if stack.len > 0 && boundary > offset {
			mut refs := []HighlightCaptureRef{}
			for capture in stack { refs << capture.reference }
			result << HighlightRegion{ range: ByteRange{ start: offset, end: boundary }, stack: refs }
		}
		if boundary >= range.end { break }
		offset = boundary
	}
	return result
}

pub fn join_ranges(a &[]ByteRange, b &[]ByteRange) []ByteRange {
	mut result := []ByteRange{}
	mut ia := 0
	mut ib := 0
	for ia < a.len || ib < b.len {
		mut range := ByteRange{}
		if ib >= b.len || (ia < a.len && a[ia].start < b[ib].start) {
			range = a[ia]
			ia++
		} else {
			range = b[ib]
			ib++
		}
		if result.len > 0 && range.start <= result.last().end {
			result[result.len - 1].end = u64_max(result.last().end, range.end)
		} else {
			result << range
		}
	}
	return result
}

pub struct SpliceResult implements Owned, IClone {
pub:
	ranges  []TsRange
	changed IndexRange
}

pub fn splice_included_ranges(input []TsRange, removed &[]ByteRange, new_ranges &[]TsRange) SpliceResult {
	mut ranges := input.clone()
	drop_owned(input)
	mut old_ix := 0
	mut removed_ix := 0
	mut new_ix := 0
	mut changed := IndexRange{}
	mut changed_present := false
	for removed_ix < removed.len || new_ix < new_ranges.len {
		mut remove := ByteRange{}
		mut insert := false
		mut insertion := TsRange{}
		if new_ix >= new_ranges.len {
			remove = removed[removed_ix]
			removed_ix++
		} else if removed_ix < removed.len && removed[removed_ix].end < new_ranges[new_ix].start_byte {
			remove = removed[removed_ix]
			removed_ix++
		} else {
			insertion = new_ranges[new_ix]
			remove = ByteRange{ start: insertion.start_byte, end: insertion.end_byte }
			for removed_ix < removed.len && removed[removed_ix].start <= insertion.end_byte {
				remove.start = u64_min(remove.start, removed[removed_ix].start)
				remove.end = u64_max(remove.end, removed[removed_ix].end)
				removed_ix++
			}
			new_ix++
			insert = true
		}
		mut start := old_ix
		for start < ranges.len && ranges[start].end_byte < remove.start { start++ }
		mut end := old_ix
		for end < ranges.len && ranges[end].start_byte <= remove.end { end++ }
		for start > 0 && ranges[start - 1].end_byte == remove.start { start-- }
		for end < ranges.len && ranges[end].start_byte == remove.end { end++ }
		changed_start := if changed_present { int_min(changed.start, start) } else { start }
		changed_end := int_max(if changed_present { changed.end } else { 0 }, start + if insert {
			1
		} else {
			0
		})
		changed = IndexRange{ start: changed_start, end: changed_end }
		changed_present = true
		if end > start { ranges.delete_many(start, end - start) }
		if insert { ranges.insert(start, insertion) }
		old_ix = start
	}
	return SpliceResult{ ranges: ranges, changed: changed }
}

pub fn insert_newlines_between_ranges(indices IndexRange, mut ranges []TsRange, buffer &BufferSnapshot, host &Shared[Host], start_byte u64, start_point Point) ! {
	mut ix := indices.end + 1
	for ix > indices.start {
		ix--
		if ix == 0 || ix == ranges.len { continue }
		assert ix < ranges.len
		b := ranges[ix]
		a := ranges[ix - 1]
		if a.end_point.column == 0 { continue }
		if a.end_point.row < b.start_point.row {
			end_point := start_point.add(from_ts_point(a.end_point))
			reply := buffer_call(host, buffer, BufferRequest{ operation: .line_len, point: Point{ row: end_point.row } })!
			line_end := Point{ row: end_point.row, column: reply.offset }
			drop_owned(reply)
			if end_point.column >= line_end.column {
				ranges[ix - 1].end_byte++
				ranges[ix - 1].end_point = Point{ row: a.end_point.row + 1, column: 0 }
			} else {
				newline_offset := point_offset(host, buffer, line_end)!
				relative := line_end.sub(start_point)
				ranges.insert(ix, TsRange{ start_byte: newline_offset - start_byte, end_byte: newline_offset - start_byte + 1, start_point: relative, end_point: relative.add(Point{ row: 1 }) })
			}
		}
	}
}

fn u64_min(a u64, b u64) u64 { return if a < b { a } else { b } }

fn u64_max(a u64, b u64) u64 { return if a > b { a } else { b } }

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

fn compare_u64(a u64, b u64) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn compare_optional(a ?u64, b ?u64) int {
	if aa := a {
		if bb := b { return compare_u64(aa, bb) }
		return 1
	}
	if _ := b { return -1 }
	return 0
}

pub fn (step &ParseStep) compare(other &ParseStep) int {
	a := step.byte_range()
	b := other.byte_range()
	mut order := compare_u64(other.depth, step.depth)
	if order == 0 { order = compare_u64(b.start, a.start) }
	if order == 0 { order = compare_u64(a.end, b.end) }
	if order == 0 { order = compare_optional(other.id(), step.id()) }
	return order
}

pub fn (step &ParseStep) partial_compare(other &ParseStep) ?int { return step.compare(other) }

fn pop_step(mut steps []ParseStep) ?ParseStep {
	if steps.len == 0 { return none }
	mut best := 0
	for i in 1 .. steps.len {
		candidate := steps[best].clone()
		if steps[i].compare(&candidate) > 0 { best = i }
	}
	result := steps[best].clone()
	steps.delete(best)
	return result
}

pub fn (region ChangedRegion) compare(other ChangedRegion, buffer &BufferSnapshot, host &Shared[Host]) !int {
	mut order := compare_u64(region.depth, other.depth)
	if order == 0 { order = anchor_cmp(host, buffer, region.range.start, other.range.start)! }
	if order == 0 { order = anchor_cmp(host, buffer, other.range.end, region.range.end)! }
	return order
}

pub fn (set &ChangeRegionSet) start_position(buffer_id u64) ChangeStartPosition {
	if set.regions.len == 0 {
		return ChangeStartPosition{ depth: max_offset, position: max_anchor(buffer_id) }
	}
	return ChangeStartPosition{ depth: set.regions[0].depth, position: set.regions[0].range.start }
}

pub fn (set &ChangeRegionSet) intersects(layer &LayerEntry, buffer &BufferSnapshot, host &Shared[Host]) !bool {
	for region in set.regions {
		if region.depth < layer.depth { continue }
		if region.depth > layer.depth { break }
		if anchor_cmp(host, buffer, region.range.end, layer.range.start)! <= 0 { continue }
		if anchor_cmp(host, buffer, region.range.start, layer.range.end)! >= 0 { break }
		return true
	}
	return false
}

pub fn (mut set ChangeRegionSet) insert(region ChangedRegion, buffer &BufferSnapshot, host &Shared[Host]) ! {
	mut index := 0
	for index < set.regions.len {
		order := set.regions[index].compare(region, buffer, host)!
		if order == 0 { return }
		if order > 0 { break }
		index++
	}
	set.regions.insert(index, region)
}

pub fn (mut set ChangeRegionSet) prune(summary LayerSummary, buffer &BufferSnapshot, host &Shared[Host]) !bool {
	before := set.regions.len
	mut remaining := []ChangedRegion{}
	for region in set.regions {
		if region.depth > summary.max_depth || (region.depth == summary.max_depth && anchor_cmp(host, buffer, region.range.end, summary.last_layer_range.start)! > 0) {
			remaining << region
		}
	}
	set.regions = remaining
	return set.regions.len < before
}

pub fn zero_summary(buffer_id u64) LayerSummary {
	return LayerSummary{ range: AnchorRange{ start: max_anchor(buffer_id), end: min_anchor(buffer_id) }, last_layer_range: full_anchor_range(buffer_id) }
}

pub fn (mut summary LayerSummary) add_summary(other LayerSummary, buffer &BufferSnapshot, host &Shared[Host]) ! {
	if other.max_depth > summary.max_depth {
		summary.max_depth = other.max_depth
		summary.range = other.range
	} else {
		if summary.range.start.boundary == .maximum && summary.range.end.boundary == .maximum {
			summary.range.start = other.range.start
		}
		if anchor_cmp(host, buffer, other.range.end, summary.range.end)! > 0 {
			summary.range.end = other.range.end
		}
	}
	summary.last_layer_range = other.last_layer_range
	summary.last_layer_language = other.last_layer_language
	summary.contains_unknown_injections = summary.contains_unknown_injections || other.contains_unknown_injections
	summary.contains_wrap_characters = summary.contains_wrap_characters || other.contains_wrap_characters
}

pub fn (position LayerPosition) compare(location LayerSummary, buffer &BufferSnapshot, host &Shared[Host]) !int {
	mut order := compare_u64(position.depth, location.max_depth)
	if order == 0 {
		order = anchor_cmp(host, buffer, position.range.start, location.last_layer_range.start)!
	}
	if order == 0 {
		order = anchor_cmp(host, buffer, location.last_layer_range.end, position.range.end)!
	}
	if order == 0 { order = compare_optional(position.language, location.last_layer_language) }
	return order
}

pub fn (position ChangeStartPosition) compare(location LayerSummary, buffer &BufferSnapshot, host &Shared[Host]) !int {
	order := compare_u64(position.depth, location.max_depth)
	if order != 0 { return order }
	return anchor_cmp(host, buffer, position.position, location.range.end)
}

pub fn (position LayerPositionBeforeChange) compare(location LayerSummary, buffer &BufferSnapshot, host &Shared[Host]) !int {
	if position.change.compare(location, buffer, host)! <= 0 { return -1 }
	return position.position.compare(location, buffer, host)
}

pub fn (entry &LayerEntry) summary() LayerSummary {
	return LayerSummary{ min_depth: entry.depth, max_depth: entry.depth, range: entry.range, last_layer_range: entry.range, last_layer_language: entry.language_id(), contains_unknown_injections: entry.kind == .pending, contains_wrap_characters: entry.kind == .parsed && entry.languages.len > 0 && entry.languages[0].get().has_wrap_characters }
}

fn language_id_debug(id ?u64) string {
	if value := id { return 'Some(LanguageId(' + value.str() + '))' }
	return 'None'
}
