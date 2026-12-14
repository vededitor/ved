// SPDX-License-Identifier: GPL-3.0-or-later
module editorapp

import modules.text.textbuffer as tb

// The tab owns its search results. Cursor movement and redraws reuse them.
pub struct SearchHighlights {
mut:
	query    string
	revision u32
	options  SearchOptions
	ranges   []SelectionRange
	// Zed's search within ranges keeps the matches inside them.
	within   []SelectionRange
	scope    []tb.Range[tb.Anchor]
	scoped   bool
	stale    bool
}

// Capture the text on either side of each selection so replacements at
// both edges stay in scope. A later search with only carets reuses it.
pub fn (mut highlights SearchHighlights) search_selection(document &Document) {
	mut scope := []tb.Range[tb.Anchor]{}
	for selection in document.selections() {
		range := selection.range()
		if range.start == range.end { continue }
		scope << document.buffer.snapshot_value.anchor_range_outside(tb.Range[int]{ start: range.start, end: range.end })
	}
	if scope.len > 0 { highlights.scope = scope }
	highlights.scoped = true
	highlights.stale = true
}

pub fn (mut highlights SearchHighlights) clear_selection_scope() {
	highlights.scoped = false
	highlights.within.clear()
	highlights.stale = true
}

pub fn (highlights &SearchHighlights) selection_scope_on() bool { return highlights.scoped }

pub fn (highlights &SearchHighlights) has_scope() bool {
	return highlights.scoped && highlights.scope.len > 0
}

pub fn (highlights &SearchHighlights) within() []SelectionRange { return highlights.within.clone() }

pub fn (mut highlights SearchHighlights) prepare(document &Document, query &string, options SearchOptions) {
	revision := document.buffer.lamport_clock.value
	if !highlights.stale && highlights.revision == revision && highlights.query == *query && highlights.options == options { return }
	if highlights.has_scope() && (highlights.stale || highlights.revision != revision) {
		highlights.within.clear()
		for range in highlights.scope {
			highlights.within << SelectionRange{
				start: document.offset_for_anchor(&range.start)
				end: document.offset_for_anchor(&range.end)
			}
		}
	}
	highlights.stale = false
	highlights.ranges = document.matches(query, options)
	if highlights.within.len > 0 {
		mut kept := []SelectionRange{}
		for found in highlights.ranges {
			for range in highlights.within {
				if found.start >= range.start && found.end <= range.end {
					kept << found
					break
				}
			}
		}
		highlights.ranges = kept
	}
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
