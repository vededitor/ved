// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

// The tab owns its search results. Cursor movement and redraws reuse them.
pub struct SearchHighlights {
mut:
	query    string
	revision u32
	options  SearchOptions
	ranges   []SelectionRange
}

pub fn (mut highlights SearchHighlights) prepare(document &Document, query &string, options SearchOptions) {
	revision := document.buffer.lamport_clock.value
	if highlights.revision == revision && highlights.query == *query && highlights.options == options { return }
	highlights.ranges = document.matches(query, options)
	highlights.query = query.clone()
	highlights.revision = revision
	highlights.options = options
}

pub fn (highlights &SearchHighlights) count() int {
	return highlights.ranges.len
}

pub fn (highlights &SearchHighlights) visible_ranges(start int, end int) []SelectionRange {
	if end <= start { return []SelectionRange{} }
	mut first := 0
	mut upper := highlights.ranges.len
	for first < upper {
		middle := (first + upper) / 2
		if highlights.ranges[middle].end <= start {
			first = middle + 1
		} else {
			upper = middle
		}
	}
	mut last := first
	for last < highlights.ranges.len && highlights.ranges[last].start < end { last++ }
	return highlights.ranges[first..last].clone()
}

// active_index is Zed's active_match_index for the next direction: the
// match that contains the cursor or the first after it, or the last one.
// It is -1 without matches.
pub fn (highlights &SearchHighlights) active_index(cursor int) int {
	if highlights.ranges.len == 0 { return -1 }
	mut first := 0
	mut upper := highlights.ranges.len
	for first < upper {
		middle := (first + upper) / 2
		if highlights.ranges[middle].end < cursor {
			first = middle + 1
		} else {
			upper = middle
		}
	}
	return imin(first, highlights.ranges.len - 1)
}

pub fn (highlights &SearchHighlights) range(index int) SelectionRange {
	return highlights.ranges[index]
}

pub fn (highlights &SearchHighlights) all() []SelectionRange {
	return highlights.ranges.clone()
}
