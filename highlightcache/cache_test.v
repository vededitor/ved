module highlightcache

import sync.arc

struct BudgetPayload implements IClone { text string }
fn test_budget_replacement_lru_oversize_and_clear() {
	mut cache := new_budget_lru[int, BudgetPayload](210, 100)
	cache.insert(1, BudgetPayload{text: 'first'}, 20)
	cache.insert(2, BudgetPayload{text: 'second'}, 20)
	_ := cache.get(1) or { panic('missing first') }
	cache.insert(3, BudgetPayload{text: 'third'}, 20)
	assert cache.get(2) == none
	assert cache.get(1) != none
	before := cache.used_bytes()
	cache.insert(1, BudgetPayload{text: 'too big'}, 101)
	assert cache.used_bytes() == before
	first := cache.get(1) or { panic('replacement should be ignored') }
	assert first.text == 'first'
	cache.insert(1, BudgetPayload{text: 'smaller'}, 1)
	assert cache.used_bytes() < before
	cache.clear()
	assert cache.len() == 0 && cache.used_bytes() == 0
	mut tiny := new_budget_lru[int, BudgetPayload](1, 100)
	tiny.insert(1, BudgetPayload{text: 'zero'}, 0)
	assert tiny.len() == 0 && tiny.used_bytes() == 0
}
fn resolved(grammar &arc.Arc[Grammar]) ResolvedHighlights {
	return ResolvedHighlights{
		sources: [SourceEntry{grammar: grammar.clone(), map_: HighlightMap{grammar_identity: grammar.get().identity, generation: grammar.get().generation.load()}}]
		runs: arc.new([HighlightRun{start: 2, end: 5, highlight_id: 1}, HighlightRun{start: 7, end: 11, highlight_id: 2}])
	}
}
fn test_range_clipping_matches_half_open_intersections() {
	grammar := new_grammar(1, 2)
	first := resolved(&grammar)
	assert first.clone().runs_in_range(3, 8) == [HighlightRun{start: 0, end: 2, highlight_id: 1}, HighlightRun{start: 4, end: 5, highlight_id: 2}]
	assert first.clone().runs_in_range(5, 7).len == 0
	assert first.clone().runs_in_range(6, 6).len == 0
	assert first.is_current()
	grammar.get().generation.store(3)
	assert !first.is_current()
}
fn populate_weak(mut cache TextHighlightCache, key TextHighlightKey) {
	grammar := new_grammar(10, 1)
	returned := cache.insert(key, 'hello'.to_owned(), resolved(&grammar))
	assert returned.sources.len == 1
}
fn test_text_collision_check_weak_cycle_and_multisource_invalidation() {
	chunks := ['he', 'llo']
	key := new_text_highlight_key(&chunks, 5)
	mut cache := new_text_cache()
	populate_weak(mut cache, key)
	assert cache.get(key, &chunks) == none
	grammar := new_grammar(1, 1)
	other := new_grammar(2, 4)
	mut sources := []SourceEntry{}
	sources << SourceEntry{grammar: grammar.clone(), map_: HighlightMap{grammar_identity: 1, generation: 1}}
	sources << SourceEntry{grammar: other.clone(), map_: HighlightMap{grammar_identity: 2, generation: 4}}
	input := ResolvedHighlights{sources: sources, runs: arc.new([HighlightRun{start: 0, end: 5}])}
	returned := cache.insert(key, 'hello'.to_owned(), input)
	assert returned.sources.len == 2
	found := cache.get(key, &chunks) or { panic('cache miss') }
	assert found.runs.get().len == 1
	wrong := ['jello']
	assert cache.get(key, &wrong) == none
	other.get().generation.store(5)
	assert cache.get(key, &chunks) == none
}
fn test_chunk_cache_retains_strong_grammar_until_clear() {
	grammar := new_grammar(1, 1)
	mut cache := new_chunk_cache()
	cache.insert(5, resolved(&grammar))
	assert grammar.strong_count() == 2
	if true {
		found := cache.get(5) or { panic('missing chunk') }
		assert found.is_current()
		assert grammar.strong_count() == 3
	}
	cache.clear()
	assert grammar.strong_count() == 1
	assert cache.get(5) == none
}
fn test_chunks_match_exactly_including_empty_and_utf8_chunks() {
	text := 'café'
	chunks := ['ca', '', 'fé']
	assert chunks_match_text(&text, &chunks)
	assert new_text_highlight_key(&chunks, uint(text.len)) == new_text_highlight_key(&chunks, uint(text.len))
	short := ['ca']
	assert !chunks_match_text(&text, &short)
	long := ['café!']
	assert !chunks_match_text(&text, &long)
}
