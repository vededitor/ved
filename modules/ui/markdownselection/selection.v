// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed crates/markdown/src/selection.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module markdownselection

import sync.arc

pub struct Range {
pub:
	start int
	end   int
}

// The parser in the sibling Rust module supplies offset events; this adapter
// deliberately preserves byte offsets rather than reparsing Markdown here.
pub enum Tag {
	other
	emphasis
	strong
	strikethrough
	superscript
	subscript
	link
}

pub enum EventKind {
	other
	start
	end
	code
	substituted_code
}

pub struct Event {
pub:
	range Range
	kind  EventKind
	tag   Tag
}

pub struct InlineSpan {
pub:
	range   Range
	content Range
	is_code bool
}

struct StackEntry {
	range Range
mut:
	content ?Range
}

// Delimiter views retain immutable storage. This conservatively extends the
// Rust borrow lifetime without exposing a raw reference that the current V
// compiler does not track across an active-owner move.
pub struct Source implements Drop {
	storage arc.Arc[string]
}

pub struct DelimiterView implements Drop {
	storage arc.Arc[string]
	start   int
	end     int
}

pub fn new_source(text string) Source {
	return Source{ storage: arc.new(text) }
}

fn (mut source Source) drop() { source.storage.drop() }

fn (mut view DelimiterView) drop() { view.storage.drop() }

pub fn (view &DelimiterView) text() string {
	return view.storage.get()[view.start..view.end]
}

pub fn (source &Source) opening(span InlineSpan) DelimiterView {
	if valid_range(source.storage.get(), Range{span.range.start, span.content.start}) {
		return DelimiterView{source.storage.clone(), span.range.start, span.content.start}
	}
	return DelimiterView{source.storage.clone(), 0, 0}
}

pub fn (source &Source) closing(span InlineSpan) DelimiterView {
	if valid_range(source.storage.get(), Range{span.content.end, span.range.end}) {
		return DelimiterView{source.storage.clone(), span.content.end, span.range.end}
	}
	return DelimiterView{source.storage.clone(), 0, 0}
}

fn char_boundary(source &string, index int) bool {
	return index == 0 || index == source.len || (index > 0 && index < source.len && (*source)[index] & 0xc0 != 0x80)
}

fn valid_range(source &string, range Range) bool {
	return range.start >= 0 && range.start <= range.end && range.end <= source.len && char_boundary(source, range.start) && char_boundary(source, range.end)
}

pub fn is_inline_span_tag(tag Tag) bool {
	return tag in [.emphasis, .strong, .strikethrough, .superscript, .subscript, .link]
}

pub fn is_inline_span_tag_end(tag Tag) bool { return is_inline_span_tag(tag) }

pub fn inline_code_full_range(source &string, content Range) Range {
	mut opening := 0
	for i := content.start - 1; i >= 0 && (*source)[i] == `\``; i-- { opening++ }
	mut closing := 0
	for i := content.end; i < source.len && (*source)[i] == `\``; i++ { closing++ }
	ticks := if opening < closing { opening } else { closing }
	return Range{content.start - ticks, content.end + ticks}
}

fn note_child(mut stack []StackEntry, child Range) {
	for mut entry in stack {
		if content := entry.content {
			entry.content = Range{content.start, if content.end > child.end {
				content.end
			} else {
				child.end
			}}
		} else {
			entry.content = child
		}
	}
}

pub fn collect_inline_spans(source &string, events &[]Event) []InlineSpan {
	mut spans := []InlineSpan{}
	mut stack := []StackEntry{}
	for event in events {
		if event.kind == .start && is_inline_span_tag(event.tag) {
			note_child(mut stack, event.range)
			stack << StackEntry{ range: event.range }
		} else if event.kind == .end && is_inline_span_tag_end(event.tag) {
			if stack.len > 0 {
				entry := stack.pop()
				spans << InlineSpan{ range: entry.range, content: entry.content or { entry.range } }
			}
			note_child(mut stack, event.range)
		} else if event.kind in [.code, .substituted_code] {
			range := inline_code_full_range(source, event.range)
			note_child(mut stack, range)
			spans << InlineSpan{ range: range, content: event.range, is_code: true }
		} else {
			note_child(mut stack, event.range)
		}
	}
	return spans
}

pub fn rebalanced_markdown_for_selection(source &string, events &[]Event, root_block_starts &[]int, selection Range) string {
	boundary := snap_to_char_boundaries(source, selection) or { return ''.to_owned() }
	first, last := boundary_block_events(events, root_block_starts, boundary)
	first_events := (*events)[first.start..first.end].clone()
	mut spans := collect_inline_spans(source, &first_events)
	last_events := (*events)[last.start..last.end].clone()
	end_spans := collect_inline_spans(source, &last_events)
	spans << end_spans
	snapped := snap_out_of_delimiters(&spans, boundary) or { return ''.to_owned() }
	if selection_is_only_inside_code_spans(&spans, snapped) {
		return (*source)[snapped.start..snapped.end].to_owned()
	}
	return rebalance_delimiters(source, &spans, snapped)
}

/// Returns the events of the root blocks containing each selection boundary.
/// The second slice is empty when both boundaries share a block.
// V exposes the two index ranges into the borrowed event array; the caller
// borrows those ranges, so the source storage cannot escape its lifetime.
pub fn boundary_block_events(events &[]Event, starts &[]int, selection Range) (Range, Range) {
	if starts.len == 0 { return Range{0, events.len}, Range{0, 0} }
	first := root_block_index(starts, selection.start)
	last := root_block_index(starts, selection.end)
	a := root_block_events(events, starts, first)
	if first == last { return a, Range{0, 0} }
	return a, root_block_events(events, starts, last)
}

pub fn root_block_index(starts &[]int, offset int) int {
	mut low := 0
	mut high := starts.len
	for low < high {
		mid := low + (high - low) / 2
		if starts[mid] <= offset { low = mid + 1 } else { high = mid }
	}
	return if low > 0 { low - 1 } else { 0 }
}

fn event_partition(events &[]Event, offset int) int {
	mut low := 0
	mut high := events.len
	for low < high {
		mid := low + (high - low) / 2
		if events[mid].range.start < offset { low = mid + 1 } else { high = mid }
	}
	return low
}

pub fn root_block_events(events &[]Event, starts &[]int, block int) Range {
	if block < 0 || block >= starts.len { return Range{0, events.len} }
	start := event_partition(events, starts[block])
	end := if block + 1 < starts.len {
		event_partition(events, starts[block + 1])
	} else {
		events.len
	}
	return if start <= end { Range{start, end} } else { Range{0, events.len} }
}

pub fn snap_to_char_boundaries(source &string, selection Range) ?Range {
	mut start := if selection.start < source.len { selection.start } else { source.len }
	mut end := if selection.end < source.len { selection.end } else { source.len }
	if start < 0 || end < 0 || start >= end { return none }
	for start > 0 && !char_boundary(source, start) { start-- }
	for end < source.len && !char_boundary(source, end) { end++ }
	return Range{start, end}
}

/// Shrinks selection boundaries that fall inside delimiter syntax (`**`,
/// etc.) so no delimiter is left half-selected:
///
/// - an end in `**bold*|*` snaps back to `**bold|**`
/// - a start in `*|*bold**` snaps forward to `**|bold**`
///
/// This repeats until stable, since snapping can land inside a nested span's
/// delimiter. Returns `None` if the selection becomes empty.
pub fn snap_out_of_delimiters(spans &[]InlineSpan, selection Range) ?Range {
	mut start := selection.start
	mut end := selection.end
	for {
		mut changed := false
		for span in spans {
			if end > span.range.start && end <= span.content.start {
				end = span.range.start
				changed = true
			} else if end > span.content.end && end <= span.range.end {
				end = span.content.end
				changed = true
			}
			if start >= span.range.start && start < span.content.start {
				start = span.content.start
				changed = true
			} else if start >= span.content.end && start < span.range.end {
				start = span.range.end
				changed = true
			}
		}
		if !changed { break }
	}
	if start >= end { return none }
	return Range{start, end}
}

pub fn selection_is_only_inside_code_spans(spans &[]InlineSpan, selection Range) bool {
	mut code := false
	mut other := false
	for span in spans {
		if span.content.start <= selection.start && selection.end <= span.content.end {
			if span.is_code { code = true } else { other = true }
		}
	}
	return code && !other
}

/// Re-adds delimiters cut off by the selection so the result is well-formed
/// markdown:
///
/// - selecting `old te` in `**bold text**` yields `**old te**`
/// - nested spans are reopened outermost first: selecting `alic` in
///   `**bold _italic_**` yields `**_alic_**`
pub fn rebalance_delimiters(source &string, spans &[]InlineSpan, selection Range) string {
	mut opened := []InlineSpan{}
	mut closed := []InlineSpan{}
	for span in spans {
		if span.content.start <= selection.start && selection.start < span.content.end {
			opened << span
		}
		if span.content.start < selection.end && selection.end <= span.content.end {
			closed << span
		}
	}
	opened.sort_with_compare(nesting_order)
	closed.sort_with_compare(nesting_order)
	owner := new_source(source.clone())
	mut result := ''.to_owned()
	for span in opened {
		view := owner.opening(span)
		result += view.text()
	}
	result += (*source)[selection.start..selection.end]
	for i := closed.len - 1; i >= 0; i-- {
		view := owner.closing(closed[i])
		result += view.text()
	}
	return result
}

fn nesting_order(a &InlineSpan, b &InlineSpan) int {
	if a.range.start < b.range.start { return -1 }
	if a.range.start > b.range.start { return 1 }
	if a.range.end > b.range.end { return -1 }
	if a.range.end < b.range.end { return 1 }
	return 0
}
