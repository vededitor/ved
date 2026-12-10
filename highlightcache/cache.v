// SPDX-License-Identifier: GPL-3.0-or-later
// crates/language_core/src/highlight_cache.rs (rank 815).
module highlightcache

import sync.arc
import math.bits

pub const max_text_highlight_cache_bytes = uint(4 * 1024 * 1024)
pub const max_text_highlight_entry_bytes = max_text_highlight_cache_bytes / 8
pub const max_chunk_highlight_cache_bytes = uint(10 * 1024 * 1024)
const approximate_lru_node_bytes = uint(4 * sizeof(uint))

pub struct TextHighlightKey implements Copy {
pub:
	text_hash u64
	text_len uint
}
// collections::FxHasher writes each chunk separately, as Rust does. Collision
// checks still compare the complete text before accepting a cached entry.
pub fn new_text_highlight_key(chunks &[]string, text_len uint) TextHighlightKey {
	mut hash := u64(0)
	for chunk in *chunks {
		bytes := chunk.bytes()
		hash = (hash + fx_hash_bytes(&bytes)) * u64(0xf1357aea2e62a9c5)
	}
	return TextHighlightKey{text_hash: bits.rotate_left_64(hash, 26), text_len: text_len}
}

// Minimal sibling Grammar/HighlightMap adapter: map identity and revision are
// supplied by the language host. Atomic revision changes invalidate old maps.
pub struct Grammar implements Owned, Drop {
pub mut:
	identity u64
	generation arc.Atomic[u64]
}
pub struct HighlightMap implements Copy {
pub:
	grammar_identity u64
	generation u64
}
pub fn new_grammar(identity u64, generation u64) arc.Arc[Grammar] {
	return arc.new(Grammar{identity: identity, generation: arc.new_atomic(generation)})
}
pub fn (grammar &Grammar) highlight_map_matches(map_ HighlightMap) bool {
	return grammar.identity == map_.grammar_identity && grammar.generation.load() == map_.generation
}

pub struct HighlightRun implements Copy {
pub:
	start uint
	end uint
	highlight_id u32
}
pub struct SourceEntry implements Owned, Drop {
pub mut:
	grammar arc.Arc[Grammar]
	map_ HighlightMap
}
pub fn (source &SourceEntry) clone() SourceEntry { return SourceEntry{grammar: source.grammar.clone(), map_: source.map_} }
pub struct ResolvedHighlights implements Owned, Drop {
pub mut:
	sources []SourceEntry
	runs arc.Arc[[]HighlightRun] = arc.new([]HighlightRun{})
}
pub fn (highlights &ResolvedHighlights) clone() ResolvedHighlights {
	mut sources := []SourceEntry{}
	for i in 0 .. highlights.sources.len { sources << highlights.sources[i].clone() }
	return ResolvedHighlights{sources: sources, runs: highlights.runs.clone()}
}

// Rust returns a consuming iterator. V eagerly materializes its owned output;
// the input Arc stays alive until every clipped run has been inspected.
pub fn (highlights ResolvedHighlights) runs_in_range(start uint, end uint) []HighlightRun {
	mut result := []HighlightRun{}
	for run in *highlights.runs.get() {
		if run.start < end && run.end > start {
			result << HighlightRun{start: (if run.start > start { run.start } else { start }) - start, end: (if run.end < end { run.end } else { end }) - start, highlight_id: run.highlight_id}
		}
	}
	return result
}
pub fn (highlights &ResolvedHighlights) is_current() bool {
	for i in 0 .. highlights.sources.len { if !highlights.sources[i].grammar.get().highlight_map_matches(highlights.sources[i].map_) { return false } }
	return true
}
pub fn (highlights &ResolvedHighlights) cost_bytes() uint {
	return uint(highlights.sources.len) * uint(sizeof(SourceEntry)) + uint(highlights.runs.get().len) * uint(sizeof(HighlightRun))
}
pub fn (highlights &ResolvedHighlights) debug_string() string {
 mut runs := []string{}
 for run in *highlights.runs.get() { runs << '(${run.start}..${run.end}, ${run.highlight_id})' }
 return 'ResolvedHighlights { runs: [' + runs.join(', ') + '], .. }'
}

struct LruEntry[K, V] {
	key K
	value V
	cost uint
mut:
	stamp u64
}
pub struct CostBudgetedLru[K, V] {
mut:
	entries []LruEntry[K, V]
	stamp u64
	total_cost uint
	max_total_cost uint
	max_entry_cost uint
}
pub fn new_budget_lru[K, V](max_total_cost uint, max_entry_cost uint) CostBudgetedLru[K, V] {
	return CostBudgetedLru[K, V]{max_total_cost: max_total_cost, max_entry_cost: max_entry_cost}
}

// The public caches require one mutable owner for access. This is V's exclusive
// borrow counterpart of Rust's internal Mutex: callers cannot alias mutations.
// Values are cloned on lookup rather than exposing a borrow into an array that
// a later insertion may move. Cache payload clones only retain their Arc data.
pub fn (mut lru CostBudgetedLru[K, V]) get[K, V](key K) ?V {
	for index in 0 .. lru.entries.len {
		if lru.entries[index].key == key {
			lru.stamp++
			lru.entries[index].stamp = lru.stamp
			return lru.entries[index].value.clone()
		}
	}
	return none
}
pub fn (mut lru CostBudgetedLru[K, V]) insert[K, V](key K, value V, cost uint) {
	if cost > lru.max_entry_cost { return }
	entry_cost := cost + uint(sizeof(K)) + uint(sizeof(V)) + uint(sizeof(uint)) + approximate_lru_node_bytes
	for index in 0 .. lru.entries.len {
		if lru.entries[index].key == key {
			lru.total_cost -= lru.entries[index].cost
			lru.entries.delete(index)
			break
		}
	}
	lru.stamp++
	lru.entries << LruEntry[K, V]{key: key, value: value, cost: entry_cost, stamp: lru.stamp}
	lru.total_cost += entry_cost
	for lru.total_cost > lru.max_total_cost && lru.entries.len > 0 {
		mut oldest := 0
		for index in 0 .. lru.entries.len { if lru.entries[index].stamp < lru.entries[oldest].stamp { oldest = index } }
		lru.total_cost -= lru.entries[oldest].cost
		lru.entries.delete(oldest)
	}
}
pub fn (mut lru CostBudgetedLru[K, V]) clear[K, V]() { lru.entries.clear(); lru.total_cost = 0 }
pub fn (lru &CostBudgetedLru[K, V]) used_bytes[K, V]() uint { return lru.total_cost }
pub fn (lru &CostBudgetedLru[K, V]) len[K, V]() int { return lru.entries.len }

struct WeakSource implements Owned, Drop {
mut:
	grammar arc.Weak[Grammar]
	map_ HighlightMap
}
// Borrow the whole source while deriving a weak cache entry. Copying the map
// through this borrow preserves the SourceEntry owner returned by insertion.
fn weak_source(source &SourceEntry) WeakSource {
	return WeakSource{grammar: source.grammar.downgrade(), map_: source.map_}
}
fn (source &WeakSource) clone() WeakSource { return WeakSource{grammar: source.grammar.clone(), map_: source.map_} }
struct TextHighlightEntry implements Owned, Drop {
mut:
	text string
	// The grammar owns this cache, so a strong reference would form a cycle.
	sources []WeakSource
	runs arc.Arc[[]HighlightRun]
}
fn (entry &TextHighlightEntry) clone() TextHighlightEntry {
	mut sources := []WeakSource{}
	for i in 0 .. entry.sources.len { sources << entry.sources[i].clone() }
	return TextHighlightEntry{text: entry.text.clone(), sources: sources, runs: entry.runs.clone()}
}
fn (entry &TextHighlightEntry) highlights() ?ResolvedHighlights {
	mut sources := []SourceEntry{}
	for i in 0 .. entry.sources.len {
		grammar := entry.sources[i].grammar.upgrade() or { return none }
		sources << SourceEntry{grammar: grammar, map_: entry.sources[i].map_}
	}
	return ResolvedHighlights{sources: sources, runs: entry.runs.clone()}
}

pub struct TextHighlightCache {
mut:
	lru CostBudgetedLru[TextHighlightKey, TextHighlightEntry]
}
pub fn new_text_cache() TextHighlightCache {
	return TextHighlightCache{lru: new_budget_lru[TextHighlightKey, TextHighlightEntry](max_text_highlight_cache_bytes, max_text_highlight_entry_bytes)}
}
pub fn (mut cache TextHighlightCache) get(key TextHighlightKey, text_chunks &[]string) ?ResolvedHighlights {
	entry := cache.lru.get(key) or { return none }
	highlights := entry.highlights() or { return none }
	if !highlights.is_current() || !chunks_match_text(&entry.text, text_chunks) { return none }
	return highlights
}
pub fn (mut cache TextHighlightCache) insert(key TextHighlightKey, text string, highlights ResolvedHighlights) ResolvedHighlights {
	cost := uint(text.len) + highlights.cost_bytes()
	mut sources := []WeakSource{}
	for i in 0 .. highlights.sources.len { sources << weak_source(&highlights.sources[i]) }
	cache.lru.insert(key, TextHighlightEntry{text: text, sources: sources, runs: highlights.runs.clone()}, cost)
	return highlights
}
pub struct ChunkHighlightCache {
mut:
	lru CostBudgetedLru[uint, ResolvedHighlights]
}
pub fn new_chunk_cache() ChunkHighlightCache {
	return ChunkHighlightCache{lru: new_budget_lru[uint, ResolvedHighlights](max_chunk_highlight_cache_bytes, max_chunk_highlight_cache_bytes)}
}
pub fn (cache &ChunkHighlightCache) debug_string() string { return 'ChunkHighlightCache { .. }' }
pub fn (mut cache ChunkHighlightCache) get(chunk_id uint) ?ResolvedHighlights {
	highlights := cache.lru.get(chunk_id) or { return none }
	if !highlights.is_current() { return none }
	return highlights
}
pub fn (mut cache ChunkHighlightCache) insert(chunk_id uint, highlights ResolvedHighlights) {
	cost := highlights.cost_bytes()
	cache.lru.insert(chunk_id, highlights, cost)
}
pub fn (mut cache ChunkHighlightCache) clear() { cache.lru.clear() }

pub fn chunks_match_text(text &string, chunks &[]string) bool {
	mut offset := 0
	for chunk in *chunks {
		if chunk.len > text.len - offset { return false }
		if (*text)[offset..offset + chunk.len] != chunk { return false }
		offset += chunk.len
	}
	return offset == text.len
}

// Explicit field release makes shared ownership observable at scope exit and
// keeps cleanup idempotent when V subsequently visits the aggregate fields.
pub fn (mut grammar Grammar) drop() { grammar.generation.drop() }
pub fn (mut source SourceEntry) drop() { source.grammar.drop() }
pub fn (mut highlights ResolvedHighlights) drop() { highlights.sources.clear(); highlights.runs.drop() }
fn (mut source WeakSource) drop() { source.grammar.drop() }
fn (mut entry TextHighlightEntry) drop() { entry.sources.clear(); entry.runs.drop() }
