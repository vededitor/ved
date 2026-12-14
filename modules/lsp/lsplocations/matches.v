// SPDX-License-Identifier: GPL-3.0-or-later
module lsplocations

import math

fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}
fn trim_start(text &string) string {
	runes := text.runes()
	mut first := 0
	for first < runes.len && rust_whitespace(runes[first]) { first++ }
	return runes[first..].string()
}
fn trim_query(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}
fn clamp(value u64, first u64, last u64) u64 { return if value < first { first } else if value > last { last } else { value } }
fn before(a &LocationMatch, b &LocationMatch) bool {
	if a.path.worktree_id != b.path.worktree_id { return a.path.worktree_id < b.path.worktree_id }
	if a.path.path != b.path.path { return a.path.path < b.path.path }
	return a.range.start < b.range.start
}

fn sorted_matches(matches &[]LocationMatch) []LocationMatch {
	mut order := []int{len: matches.len, init: index}
	mut width := 1
	for width < order.len {
		mut next := []int{cap: order.len}
		for start := 0; start < order.len; start += width * 2 {
			middle := math.min(start + width, order.len)
			end := math.min(start + width * 2, order.len)
			mut left := start
			mut right := middle
			for left < middle || right < end {
				if right >= end || (left < middle && !before(&(*matches)[order[right]], &(*matches)[order[left]])) { next << order[left]; left++ }
				else { next << order[right]; right++ }
			}
		}
		order = next.clone()
		width *= 2
	}
	mut result := []LocationMatch{cap: order.len}
	mut previous := -1
	for index in order {
		if previous >= 0 && (*matches)[previous].path == (*matches)[index].path && (*matches)[previous].range == (*matches)[index].range { continue }
		result << (*matches)[index].clone()
		previous = index
	}
	return result
}

pub fn build_location_matches(locations &[]Location, mut host Host) []LocationMatch {
	mut snapshot_indices := map[u64]int{}
	mut snapshots := []Snapshot{}
	mut matches := []LocationMatch{cap: locations.len}
	// The returned rows clone buffers, not snapshots; local snapshot leases end
	// after construction, including the fileless and duplicate paths.
	defer { unsafe { snapshots.free(); matches.free() } }
	for location_index in 0 .. locations.len {
		location := &(*locations)[location_index]
		buffer_id := location.buffer.get().id
		mut snapshot_index := snapshot_indices[buffer_id] or { -1 }
		if snapshot_index < 0 {
			snapshot_index = snapshots.len
			snapshot_indices[buffer_id] = snapshot_index
			snapshots << host.snapshot(buffer_id)
		}
		snapshot := snapshot_at(&snapshots, snapshot_index)
		if snapshot.file.len == 0 { continue }
		assert snapshot.file.len == 1
		id := snapshot.native.get().id
		start := host.offset_for_anchor(id, location.range.start)
		end := host.offset_for_anchor(id, location.range.end)
		row := host.offset_to_point(id, start).row
		line_start := host.point_to_offset(id, Point{row: row})
		line_end := host.point_to_offset(id, Point{row: row, column: host.line_length(id, row)})
		full_line := host.text_for_range(id, ByteRange{start: line_start, end: line_end})
		display_text := trim_start(&full_line)
		visible_start := if line_end >= u64(display_text.len) { line_end - u64(display_text.len) } else { u64(0) }
		mut highlights := []SyntaxHighlight{}
		mut offset := u64(0)
		chunks := host.chunks(id, ByteRange{start: visible_start, end: line_end}, true, false)
		for index in 0 .. chunks.len {
			chunk := &chunks[index]
			length := u64(chunk.text.len)
			if highlight := chunk.syntax_highlight_id { highlights << SyntaxHighlight{range: ByteRange{start: offset, end: offset + length}, id: highlight} }
			offset += length
		}
		clamped_start := clamp(start, visible_start, line_end) - visible_start
		clamped_end := clamp(end, visible_start, line_end) - visible_start
		matches << LocationMatch{
			path: snapshot.file[0].clone()
			buffer: location.buffer.clone()
			anchor_range: location.range
			range: ByteRange{start: start, end: end}
			display_text: display_text
			syntax_highlights: highlights
			match_range: ByteRange{start: math.min(clamped_start, clamped_end), end: math.max(clamped_start, clamped_end)}
			line_number: row + 1
		}
	}
	return sorted_matches(&matches)
}

fn snapshot_at['a](snapshots &'a []Snapshot, index int) &'a Snapshot { return &(*snapshots)[index] }
