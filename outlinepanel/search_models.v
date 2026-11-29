// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

import encoding.utf8
import json2

pub struct NativeSearchSnapshotInput implements IClone {
pub mut:
	snapshot            MultiBufferSnapshot
	match_range         AnchorRange
	render_data_id      u64
	context_range       ?AnchorRange
	missing_requirement string
}

pub struct NativeSearchSnapshotResult implements IClone {
pub mut:
	snapshot MultiBufferSnapshot
}

pub fn (mut cache SearchCache) allocate() u64 {
	id := cache.next_id
	cache.next_id++
	return id
}

pub fn (cache &SearchCache) data(id u64) ?SearchData {
	if data := cache.data_by_id[id] { return data.clone() }
	return none
}

pub fn (cache &SearchCache) highlights(id u64) ?[]HighlightRange {
	if highlights := cache.highlights_by_id[id] { return highlights.clone() }
	return none
}

pub fn (mut cache SearchCache) init_data_once(id u64, data SearchData) bool {
	if id in cache.data_by_id { return false }
	mut stored := data.clone()
	stored.highlights_data_id = id
	cache.data_by_id[id] = stored
	return true
}

pub fn (mut cache SearchCache) init_highlights_once(id u64, highlights []HighlightRange) bool {
	if id in cache.highlights_by_id { return false }
	cache.highlights_by_id[id] = highlights.clone()
	return true
}

pub fn SearchState.new(kind SearchKind, query string, previous_matches map[string]u64, new_matches []AnchorRange, theme map[u32]HighlightStyle, mut _window Window, mut cx OutlineContext) SearchState {
	mut matches := []SearchMatch{cap: new_matches.len}
	for range in new_matches {
		id := previous_matches[range.key()] or { cx.search_cache.allocate() }
		matches << SearchMatch{ range: range, render_data_id: id }
	}
	return SearchState{ kind: kind, query: query.clone(), matches: matches, theme: theme.clone() }
}

pub fn (mut state SearchState) enqueue_highlight(snapshot MultiBufferSnapshot, match_range AnchorRange, render_data_id u64) bool {
	if state.closed { return false }
	state.highlight_queue << HighlightArguments{ multi_buffer_snapshot: snapshot.clone(), match_range: match_range, render_data_id: render_data_id }
	return true
}

fn search_point_less(left TextPoint, right TextPoint) bool {
	return left.row < right.row || (left.row == right.row && left.column < right.column)
}

fn search_saturating_sub(value int, amount int) int {
	return if value > amount { value - amount } else { 0 }
}

fn search_whitespace_prefix(text string) int {
	mut bytes := 0
	for character in text.runes() {
		if !utf8.is_space(character) { break }
		bytes += character.str().len
	}
	return bytes
}

struct SearchCharacter {
	present bool
	value   rune
}

fn search_character_at(snapshot &MultiBufferSnapshot, point TextPoint) !SearchCharacter {
	offset := snapshot.point_offset(point)!
	if offset == snapshot.text.len { return SearchCharacter{} }
	if offset < 0 || offset > snapshot.text.len {
		return error('native point falls outside captured multi-buffer text')
	}
	runes := snapshot.text[offset..].runes()
	if runes.len == 0 { return SearchCharacter{} }
	return SearchCharacter{ present: true, value: runes[0] }
}

// RangeToAnchorExt is from editor.rs at the pinned revision: empty ranges use
// two before anchors, otherwise the start is after and the end is before.
fn search_anchors_for_offsets(snapshot &MultiBufferSnapshot, range OffsetRange) !AnchorRange {
	return AnchorRange{
		start: snapshot.anchor_at_offset(range.start, if range.start == range.end {
			.left
		} else {
			.right
		})!
		end:   snapshot.anchor_at_offset(range.end, .left)!
	}
}

pub fn SearchData.new(match_range AnchorRange, snapshot &MultiBufferSnapshot) !SearchData {
	match_start := snapshot.anchor_point(match_range.start)!
	match_end := snapshot.anchor_point(match_range.end)!
	context_left := snapshot.clip_point(TextPoint{ row: match_start.row, column: search_saturating_sub(match_start.column, search_match_context_size) }, .left)
	context_right := snapshot.clip_point(TextPoint{ row: match_end.row, column: match_end.column + search_match_context_size }, .right)
	context_start_offset := snapshot.point_offset(context_left)!
	context_end_offset := snapshot.point_offset(context_right)!
	context_anchor_range := search_anchors_for_offsets(snapshot, OffsetRange{ start: context_start_offset, end: context_end_offset })!
	context_offset_range := OffsetRange{ start: snapshot.anchor_offset(context_anchor_range.start)!, end: snapshot.anchor_offset(context_anchor_range.end)! }
	match_offset_range := OffsetRange{ start: snapshot.anchor_offset(match_range.start)!, end: snapshot.anchor_offset(match_range.end)! }
	if match_offset_range.start < context_offset_range.start || match_offset_range.end < context_offset_range.start {
		return error('native match offsets precede captured search context')
	}
	entire_context_text := snapshot.text_range(context_offset_range)!
	left_whitespaces_offset := search_whitespace_prefix(entire_context_text)
	extended_left := snapshot.clip_point(TextPoint{ row: context_left.row, column: search_saturating_sub(context_left.column, 1) }, .left)
	extended_right := snapshot.clip_point(TextPoint{ row: context_right.row, column: context_right.column + 1 }, .right)
	mut truncated_left := false
	if left_whitespaces_offset == 0 && search_point_less(extended_left, context_left) {
		character := search_character_at(snapshot, extended_left)!
		truncated_left = character.present && !utf8.is_space(character.value)
	}
	context_runes := entire_context_text.runes()
	mut truncated_right := false
	if (context_runes.len == 0 || !utf8.is_space(context_runes.last())) && search_point_less(context_right, extended_right) {
		character := search_character_at(snapshot, extended_right)!
		truncated_right = character.present && !utf8.is_space(character.value)
	}
	indices := OffsetRange{
		start: search_saturating_sub(match_offset_range.start - context_offset_range.start, left_whitespaces_offset)
		end:   search_saturating_sub(match_offset_range.end - context_offset_range.start, left_whitespaces_offset)
	}
	trimmed_range := OffsetRange{ start: context_offset_range.start + left_whitespaces_offset, end: context_offset_range.end }
	return SearchData{
		context_range:        search_anchors_for_offsets(snapshot, trimmed_range)!
		context_text:         entire_context_text[left_whitespaces_offset..].clone()
		truncated_left:       truncated_left
		truncated_right:      truncated_right
		search_match_indices: [indices]
	}
}

fn search_highlight_ranges(data &SearchData, snapshot &MultiBufferSnapshot, theme &map[u32]HighlightStyle) ![]HighlightRange {
	context_start := snapshot.anchor_offset(data.context_range.start)!
	context_end := snapshot.anchor_offset(data.context_range.end)!
	chunks := snapshot.chunks(OffsetRange{ start: context_start, end: context_end })!
	mut left_whitespaces_count := 0
	mut non_whitespace_symbol_occurred := false
	mut offset := context_start
	mut context_text := ''
	mut highlight_ranges := []HighlightRange{}
	for chunk in chunks {
		if !non_whitespace_symbol_occurred {
			for character in chunk.text.runes() {
				if utf8.is_space(character) {
					left_whitespaces_count += character.str().len
				} else {
					non_whitespace_symbol_occurred = true
					break
				}
			}
		}
		remaining := context_end - offset
		if remaining < 0 { return error('native search chunks exceed their captured range') }
		text := if chunk.text.len > remaining {
			chunk.text[..remaining].clone()
		} else {
			chunk.text.clone()
		}
		offset += text.len
		if highlight := chunk.syntax_highlight_id {
			if style := theme[highlight] {
				highlight_ranges << HighlightRange{ range: OffsetRange{ start: context_text.len, end: context_text.len + text.len }, style: style.clone() }
			}
		}
		context_text += text
		if offset >= context_end { break }
	}
	for mut highlight in highlight_ranges {
		highlight.range.start = search_saturating_sub(highlight.range.start, left_whitespaces_count)
		highlight.range.end = search_saturating_sub(highlight.range.end, left_whitespaces_count)
	}
	if left_whitespaces_count > context_text.len || context_text[left_whitespaces_count..] != data.context_text {
		return error('Highlighted text that does not match the buffer text')
	}
	return highlight_ranges
}

fn (mut state SearchState) flush_highlight_notifications(mut cx OutlineContext) {
	if state.pending_notifications > 0 {
		state.pending_notifications = 0
		cx.notify()
	}
}

fn (mut state SearchState) request_search_snapshot(highlight_job &HighlightArguments, context_range ?AnchorRange, missing_requirement string, mut cx OutlineContext) {
	state.highlight_waiting = cx.request(HostRequest{
		kind:    'multibuffer.resolve_search_snapshot'
		payload: json2.encode(NativeSearchSnapshotInput{ snapshot: highlight_job.multi_buffer_snapshot.clone(), match_range: highlight_job.match_range, render_data_id: highlight_job.render_data_id, context_range: context_range, missing_requirement: missing_requirement })
	})
	state.flush_highlight_notifications(mut cx)
}

fn (mut state SearchState) stop_highlighter(mut cx OutlineContext) {
	state.closed = true
	state.highlight_waiting = none
	state.highlight_queue.clear()
	state.flush_highlight_notifications(mut cx)
}

// This owns the background highlighter's channel queue and OnceLock state.
// The host enriches only missing native snapshot projections; context slicing,
// trim decisions, style ranges, memoization and notification coalescing stay V.
pub fn (mut state SearchState) advance_highlights(mut cx OutlineContext) !bool {
	if state.closed { return false }
	if waiting := state.highlight_waiting {
		reply := cx.take_reply(waiting) or { return false }
		state.highlight_waiting = none
		if reply.cancelled || reply.failure != none {
			state.stop_highlighter(mut cx)
			return error(reply.failure or { 'search highlight task cancelled' })
		}
		resolved := json2.decode[NativeSearchSnapshotResult](reply.payload) or {
			state.stop_highlighter(mut cx)
			return err
		}
		if state.highlight_queue.len == 0 { return false }
		captured := state.highlight_queue[0].multi_buffer_snapshot.clone()
		if resolved.snapshot.id != captured.id || resolved.snapshot.snapshot_id != captured.snapshot_id || resolved.snapshot.text != captured.text {
			state.stop_highlighter(mut cx)
			return error('native search snapshot completion changed captured snapshot identity or text')
		}
		state.highlight_queue[0].multi_buffer_snapshot = resolved.snapshot.clone()
	}
	mut progressed := false
	for state.highlight_queue.len > 0 {
		highlight_job := state.highlight_queue[0].clone()
		if cx.search_cache.data(highlight_job.render_data_id) == none {
			data := SearchData.new(highlight_job.match_range, &highlight_job.multi_buffer_snapshot) or {
				if err.msg().starts_with('missing native ') {
					state.request_search_snapshot(&highlight_job, none, err.msg(), mut cx)
					return progressed
				}
				state.stop_highlighter(mut cx)
				return err
			}
			if cx.search_cache.init_data_once(highlight_job.render_data_id, data) {
				state.pending_notifications++
			}
		}
		data := cx.search_cache.data(highlight_job.render_data_id) or { return error('search data OnceLock was released') }
		if cx.search_cache.highlights(data.highlights_data_id) == none {
			ranges := search_highlight_ranges(&data, &highlight_job.multi_buffer_snapshot, &state.theme) or {
				if err.msg().starts_with('missing native ') {
					state.request_search_snapshot(&highlight_job, data.context_range, err.msg(), mut cx)
					return progressed
				}
				state.stop_highlighter(mut cx)
				return err
			}
			if cx.search_cache.init_highlights_once(data.highlights_data_id, ranges) {
				state.pending_notifications++
			}
		}
		state.highlight_queue.delete(0)
		progressed = true
	}
	state.flush_highlight_notifications(mut cx)
	return progressed
}
