// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

import math

// Pinned language_core::highlight_cache constants, in bytes.
pub const max_text_highlight_entry_bytes = 512 * 1024
const max_text_highlight_cache_bytes = 4 * 1024 * 1024

pub fn (highlights &ResolvedHighlights) runs_in_range(range ByteRange) []HighlightRun {
	mut runs := []HighlightRun{}
	for run in highlights.runs {
		if run.range.start < range.end && run.range.end > range.start {
			runs << HighlightRun{ range: ByteRange{ start: math.max(run.range.start, range.start) - range.start, end: math.min(run.range.end, range.end) - range.start }, id: run.id }
		}
	}
	return runs
}

pub fn highlight_text[T](language &Shared[Language], text &T, range ByteRange, pool &ParserPool, syntax &SyntaxBindings) []HighlightRun {
	mut highlights := highlight_text_resolved(language, text, ByteRange{ end: text.source_len() }, pool, syntax)
	defer { highlights.drop() }
	return highlights.runs_in_range(range)
}

pub fn highlight_text_resolved[T](language &Shared[Language], text &T, range ByteRange, pool &ParserPool, syntax &SyntaxBindings) ResolvedHighlights {
	owner := language.get().grammar() or { return ResolvedHighlights{} }
	grammar := owner.get()
	if grammar.highlights.len == 0 { return ResolvedHighlights{} }
	length := text.source_len()
	mut highlights := ResolvedHighlights{}
	if length > max_text_highlight_entry_bytes {
		highlights = compute_resolved_highlights(language.get(), owner, grammar.highlights[0].query.get(), text, pool, syntax)
	} else {
		chunks := text.source_chunks()
		cached_text := chunks.join('')
		defer {
			release_owned[[]string](chunks)
			release_owned[string](cached_text)
		}
		if value := cached_highlights(&grammar.highlights[0].cache, owner, &cached_text) {
			highlights = value
		} else {
			highlights = compute_resolved_highlights(language.get(), owner, grammar.highlights[0].query.get(), text, pool, syntax)
			cache_highlights(&grammar.highlights[0].cache, &cached_text, &highlights)
		}
	}
	if range.start == 0 && range.end >= length { return highlights }
	result := ResolvedHighlights{ sources: highlights.sources.clone(), runs: highlights.runs_in_range(range) }
	highlights.drop()
	return result
}

struct CaptureJob implements Owned {
	query  Shared[Query]
	tree   Tree
	text   Rope
	length int
}

fn (job &'a CaptureJob) run['a](mut cursor QueryCursor, bindings &TreeSitterBindings) ![]CaptureRange {
	provider := TextProvider['a]{ rope: &job.text }
	bindings.set_byte_range(mut cursor, ByteRange{ end: job.length })
	return bindings.captures(mut cursor, job.query.get(), &job.tree, &provider)
}

fn compute_resolved_highlights[T](language &Language, owner &SharedGrammar, _query &Query, text &T, pool &ParserPool, syntax &SyntaxBindings) ResolvedHighlights {
	grammar := owner.get()
	mut guard := grammar.highlight_map.lock()
	color_map := guard.get().clone()
	guard.drop()
	length := text.source_len()
	tree := text.parse(grammar, pool) or {
		message := err.msg()
		eprintln('highlighting ${language.configuration.name.text} text of ${length} bytes: ${message}')
		release_owned[IError](err)
		release_owned[HighlightMap](color_map)
		return ResolvedHighlights{}
	}
	captures := with_query_cursor[CaptureJob, []CaptureRange](pool, CaptureJob{ query: grammar.highlights[0].query.clone(), tree: tree, text: Rope{ chunks: text.source_chunks() }, length: length }) or {
		release_owned[IError](err)
		release_owned[HighlightMap](color_map)
		return ResolvedHighlights{}
	}
	defer { release_owned[[]CaptureRange](captures) }
	regions := syntax.flatten_capture_regions(ByteRange{ end: length }, &captures)
	defer { release_owned[[]HighlightRegion](regions) }
	mut runs := []HighlightRun{}
	for region in regions {
		mut selected := ?u32(none)
		for i := region.stack.len - 1; i >= 0; i-- {
			capture_id := region.stack[i].capture_id
			if capture_id in color_map.ids {
				selected = color_map.ids[capture_id]
				break
			}
		}
		id := selected or { continue }
		if runs.len > 0 && runs.last().id == id && runs.last().range.end == region.range.start {
			last := runs.last()
			runs[runs.len - 1] = HighlightRun{ range: ByteRange{ start: last.range.start, end: region.range.end }, id: id }
		} else {
			runs << HighlightRun{ range: region.range, id: id }
		}
	}
	return ResolvedHighlights{ sources: [HighlightSourceEntry{ grammar: owner.clone(), map: color_map }], runs: runs }
}

fn cached_highlights(cache &SharedCell[TextHighlightCache], owner &SharedGrammar, text &string) ?ResolvedHighlights {
	mut map_guard := owner.get().highlight_map.lock()
	generation := map_guard.get().generation
	map_guard.drop()
	mut guard := cache.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.stamp++
	for i in 0 .. state.entries.len {
		if state.entries[i].text != *text { continue }
		state.entries[i].stamp = state.stamp
		entry := &state.entries[i]
		if entry.has_source && entry.map.generation != generation { return none }
		mut sources := []HighlightSourceEntry{}
		if entry.has_source {
			sources << HighlightSourceEntry{ grammar: owner.clone(), map: entry.map.clone() }
		}
		return ResolvedHighlights{ sources: sources, runs: entry.runs.clone() }
	}
	return none
}

fn cache_highlights(cache &SharedCell[TextHighlightCache], text &string, highlights &ResolvedHighlights) {
	cost := text.len + highlights.sources.len * int(sizeof(HighlightSourceEntry)) + highlights.runs.len * int(sizeof(HighlightRun))
	if cost > max_text_highlight_entry_bytes { return }
	mut guard := cache.lock()
	defer { guard.drop() }
	mut state := unsafe { &guard.core.get().value }
	state.stamp++
	remove_cached_text(mut state, text)
	mut color_map := HighlightMap{}
	if highlights.sources.len > 0 { color_map = highlights.sources[0].map.clone() }
	entry_cost := cost + int(sizeof(HighlightCacheEntry)) + 4 * int(sizeof(voidptr))
	state.entries << HighlightCacheEntry{ text: text.clone(), map: color_map, runs: highlights.runs.clone(), has_source: highlights.sources.len > 0, cost: entry_cost, stamp: state.stamp }
	state.cost += entry_cost
	for state.cost > max_text_highlight_cache_bytes && state.entries.len > 0 {
		evict_oldest(mut state)
	}
}

fn remove_cached_text(mut state TextHighlightCache, text &string) {
	mut entries := []HighlightCacheEntry{}
	for state.entries.len > 0 {
		entry := state.entries.pop()
		if entry.text == *text {
			state.cost -= entry.cost
			release_owned(entry)
		} else {
			entries << entry
		}
	}
	state.entries = entries
}

fn evict_oldest(mut state TextHighlightCache) {
	mut oldest := state.entries[0].stamp
	for i in 0 .. state.entries.len {
		stamp := state.entries[i].stamp
		if stamp < oldest { oldest = stamp }
	}
	mut retained := []HighlightCacheEntry{}
	for state.entries.len > 0 {
		entry := state.entries.pop()
		if entry.stamp == oldest {
			state.cost -= entry.cost
			release_owned(entry)
		} else {
			retained << entry
		}
	}
	state.entries = retained
}
