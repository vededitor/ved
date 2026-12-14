// SPDX-License-Identifier: GPL-3.0-or-later
module markdownpreview

pub fn supported_options() SupportedOptions { return SupportedOptions{} }

pub fn get_matches(view &MarkdownPreviewView) ([]SourceRange, u64) {
	return view.parsed.search_highlights.clone(), u64(0)
}

pub fn clear_matches(mut view MarkdownPreviewView) {
	had_highlights := view.parsed.search_highlights.len > 0
	view.parsed.search_highlights.clear()
	view.parsed.active_search_highlight = none
	emit(mut view, Effect{ kind: .clear_highlights, target: view.markdown.id, owners: [view.markdown.clone()] })
	if had_highlights {
		emit(mut view, Effect{ kind: .matches_invalidated, target: view.identity.id })
	}
}

pub fn update_matches(mut view MarkdownPreviewView, matches &[]SourceRange, active ?int) {
	for i in 1 .. matches.len {
		assert matches[i - 1].start < matches[i].start || (matches[i - 1].start == matches[i].start && matches[i - 1].end <= matches[i].end)
	}
	changed := view.parsed.search_highlights != *matches
	view.parsed.search_highlights = matches.clone()
	view.parsed.active_search_highlight = active
	emit(mut view, Effect{ kind: .set_highlights, target: view.markdown.id, ranges: matches.clone(), active_index: active, owners: [view.markdown.clone()] })
	if changed { emit(mut view, Effect{ kind: .matches_invalidated, target: view.identity.id }) }
}

pub fn query_suggestion(view &MarkdownPreviewView) string {
	return view.parsed.selected_source.clone()
}

pub fn activate_match(mut view MarkdownPreviewView, index int, matches &[]SourceRange) {
	if index < 0 || index >= matches.len { return }
	view.parsed.active_search_highlight = index
	emit(mut view, Effect{ kind: .active_highlight, target: view.markdown.id, active_index: index, owners: [view.markdown.clone()] })
	emit(mut view, Effect{ kind: .autoscroll, target: view.markdown.id, index: matches[index].start, owners: [view.markdown.clone()] })
}

// Markdown previews intentionally implement neither multi-selection nor
// replacement; the corresponding source methods are empty.
pub fn select_matches(_ &[]SourceRange) {}

pub fn replace(_ SourceRange, _ &NativeHandle) {}

pub fn find_matches(view &MarkdownPreviewView, query NativeHandle) SearchWork {
	return SearchWork{ query: query, source: view.parsed.source.clone(), non_rendered_ranges: view.parsed.non_rendered_ranges.clone() }
}

// Run on the host's background executor. The work value owns the same source,
// exclusions and shared query captured by the Rust background task.
pub fn execute_search(work SearchWork, host &Host) ![]SourceRange {
	matches := host.search(&work.query, &work.source)!
	return filter_non_rendered_matches(matches, &work.non_rendered_ranges)
}

pub fn active_match_index(view &MarkdownPreviewView, direction Direction, matches &[]SourceRange) ?int {
	if matches.len == 0 { return none }
	mut current := view.active_source_index or { 0 }
	if index := view.parsed.active_search_highlight {
		if index >= 0 && index < view.parsed.search_highlights.len {
			current = view.parsed.search_highlights[index].start
		}
	}
	if direction == .next {
		for i in 0 .. matches.len { if matches[i].start >= current { return i } }
		return 0
	}
	for i := matches.len - 1; i >= 0; i-- { if matches[i].start <= current { return i } }
	return matches.len - 1
}

// Exclusions are sorted by start and disjoint. Match order is deliberately
// preserved: search results may arrive in any order.
pub fn filter_non_rendered_matches(matches []SourceRange, exclusions &[]SourceRange) []SourceRange {
	mut result := []SourceRange{}
	for item in matches {
		mut low := 0
		mut high := exclusions.len
		for low < high {
			middle := low + (high - low) / 2
			if exclusions[middle].end <= item.start { low = middle + 1 } else { high = middle }
		}
		if low >= exclusions.len || exclusions[low].start >= item.end { result << item }
	}
	return result
}
