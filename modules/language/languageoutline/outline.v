// SPDX-License-Identifier: GPL-3.0-or-later
module languageoutline

import sync.arc

pub struct Point implements Copy {
pub:
	row int
	column int
}
pub struct Range[T] implements Owned, IClone {
pub:
	start T
	end T
}
pub struct HighlightStyle implements Copy {
pub:
	color u32
	weight u16
}
pub struct Highlight implements IClone {
pub:
	range Range[int]
	style HighlightStyle
}
pub struct OutlineItem[T] {
pub:
	depth int
	range Range[T]
	selection_range Range[T]
	source_range_for_text Range[T]
	text arc.Arc[string] @[required]
	highlight_ranges []Highlight
	name_ranges []Range[int]
	body ?Range[T]
	annotation_range ?Range[T]
}
pub fn new_item[T](depth int, text string) OutlineItem[T] {
	return OutlineItem[T]{depth: depth, text: arc.new(text)}
}
pub struct StringMatchCandidate {
pub:
	id int
	text string
}
pub struct StringMatch {
pub:
	candidate_id int
	score f64
	positions []int
	text arc.Arc[string] @[required]
}
pub struct Ancestor implements Owned, IClone { pub: candidate_id int }
pub type OutlineSearchEntry = StringMatch | Ancestor
pub fn (entry &OutlineSearchEntry) candidate_id() int { return match entry { StringMatch { entry.candidate_id } Ancestor { entry.candidate_id } } }
// A match view retains immutable match data, so it may outlive the search entry.
// Its getter borrows that retained owner instead of a sum-type payload address.
pub struct MatchView implements Owned, IClone, Drop {
mut:
	inner arc.Arc[StringMatch]
}
pub fn (view &MatchView) clone() MatchView { return MatchView{inner: view.inner.clone()} }
pub fn (mut view MatchView) drop() { view.inner.drop() }
pub fn (view &'a MatchView) get['a]() &'a StringMatch { return view.inner.get() }
fn retained_match(found &StringMatch) MatchView {
	return MatchView{inner: arc.new(StringMatch{candidate_id: found.candidate_id, score: found.score, positions: found.positions.clone(), text: found.text.clone()})}
}
pub fn (entry &OutlineSearchEntry) as_match() ?MatchView {
	if entry is StringMatch { return retained_match(&entry) }
	return none
}
pub fn into_match(entry OutlineSearchEntry) ?StringMatch {
	return match entry { StringMatch { ?StringMatch(entry) } Ancestor { none } }
}

pub struct Outline[T] implements Drop {
pub:
	items []arc.Arc[OutlineItem[T]]
	candidates []StringMatchCandidate
	leaf_offsets []int
}
pub fn (mut outline Outline[T]) drop() {
	for mut item in outline.items { item.drop() }
	drop_owned(outline.items)
	drop_owned(outline.candidates)
	drop_owned(outline.leaf_offsets)
}
pub fn new_outline[T](items []OutlineItem[T]) Outline[T] {
	capacity := items.len
	mut candidates := []StringMatchCandidate{cap: capacity}
	mut leaf_offsets := []int{cap: capacity}
	mut owners := []arc.Arc[OutlineItem[T]]{cap: capacity}
	mut remaining := items
	mut path_text := ''
	mut path_stack := []int{}
	for remaining.len > 0 {
		id := owners.len
		item := remaining.pop_left()
		if item.depth < path_stack.len {
			path_stack = path_stack[..item.depth].clone()
			end := if path_stack.len > 0 { path_stack.last() } else { 0 }
			path_text = path_text[..end]
		}
		if path_text.len > 0 { path_text += ' ' }
		leaf_offsets << path_text.len
		path_text += *item.text.get()
		path_stack << path_text.len
		candidates << StringMatchCandidate{id: id, text: path_text.clone()}
		owners << arc.new(item)
	}
	return Outline[T]{items: owners, candidates: candidates, leaf_offsets: leaf_offsets}
}

pub struct SimilarityMatch[T] implements Drop {
pub:
	path arc.Arc[string]
	item arc.Arc[OutlineItem[T]]
}
pub fn (mut found SimilarityMatch[T]) drop() {
	found.path.drop()
	found.item.drop()
}

pub fn (outline &Outline[T]) find_most_similar(query &string) ?SimilarityMatch[T] {
	mut position := -1
	mut best := -1.0
	for index, candidate in outline.candidates {
		score := normalized_levenshtein(&candidate.text, query)
		if score >= best { best = score; position = index }
	}
	if position < 0 || best < 0.6 { return none }
	return SimilarityMatch[T]{path: arc.new(outline.candidates[position].text.clone()), item: outline.items[position].clone()}
}

fn normalized_levenshtein(a &string, b &string) f64 {
	left := a.runes()
	right := b.runes()
	longest := if left.len > right.len { left.len } else { right.len }
	if longest == 0 { return 1.0 }
	mut previous := []int{len: right.len + 1, init: index}
	for i, lhs in left {
		mut current := []int{len: right.len + 1}
		current[0] = i + 1
		for j, rhs in right {
			deletion := previous[j + 1] + 1
			insertion := current[j] + 1
			substitution := previous[j] + if lhs == rhs { 0 } else { 1 }
			current[j + 1] = if deletion < insertion { deletion } else { insertion }
			if substitution < current[j + 1] { current[j + 1] = substitution }
		}
		previous = current.clone()
	}
	return 1.0 - f64(previous[right.len]) / f64(longest)
}

pub struct FuzzyMatcher {
pub:
	match_strings fn (&[]StringMatchCandidate, &string, int) ![]StringMatch = missing_fuzzy_matcher
}
fn missing_fuzzy_matcher(_ &[]StringMatchCandidate, _ &string, _ int) ![]StringMatch { return error('fuzzy_nucleo matcher is not connected') }
fn is_whitespace(r rune) bool {
	return r in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680), rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (r >= 0x2000 && r <= 0x200a)
}
fn trim_start(query &string) string {
	mut bytes := 0
	for r in query.runes() { if !is_whitespace(r) { break }; bytes += r.length_in_bytes() }
	return query[bytes..]
}

pub fn (outline &Outline[T]) search(query &string, matcher &FuzzyMatcher) ![]OutlineSearchEntry {
	data := outline.search_snapshot()
	return search_data(&data, query, matcher)!
}

fn search_data(data &SearchData, query &string, matcher &FuzzyMatcher) ![]OutlineSearchEntry {
	trimmed := trim_start(query)
	if trimmed.len == 0 { return []OutlineSearchEntry{} }
	mut matches := matcher.match_strings(&data.candidates, &trimmed, 100)!
	matches.sort_with_compare(fn (a &StringMatch, b &StringMatch) int { return if a.candidate_id < b.candidate_id { -1 } else if a.candidate_id > b.candidate_id { 1 } else { 0 } })
	mut single_atom := true
	for r in trimmed.runes() { if is_whitespace(r) { single_atom = false; break } }
	mut filtered := []StringMatch{}
	for found in matches {
		if found.candidate_id < 0 || found.candidate_id >= data.texts.len { return error('fuzzy matcher returned an invalid candidate id') }
		offset := data.leaf_offsets[found.candidate_id]
		mut positions := []int{}
		for position in found.positions { if position >= offset { positions << position - offset } }
		if single_atom && positions.len != found.positions.len { continue }
		score := if positions.len == 0 { 0.0 } else { found.score }
		filtered << StringMatch{candidate_id: found.candidate_id, score: score, positions: positions, text: data.texts[found.candidate_id].clone()}
	}
	return expand_tree(&data.depths, filtered)
}

pub fn expand_tree(depths &[]int, matches []StringMatch) []OutlineSearchEntry {
	mut out := []OutlineSearchEntry{cap: matches.len}
	mut previous := 0
	for found in matches {
		assert found.candidate_id >= previous
		insertion := out.len
		mut depth := (*depths)[found.candidate_id]
		mut index := found.candidate_id - 1
		for index >= previous && depth > 0 {
			if (*depths)[index] == depth - 1 { out.insert(insertion, OutlineSearchEntry(Ancestor{candidate_id: index})); depth-- }
			index--
		}
		previous = found.candidate_id + 1
		out << OutlineSearchEntry(StringMatch{candidate_id: found.candidate_id, score: found.score, positions: found.positions.clone(), text: found.text.clone()})
	}
	return out
}

struct SearchData {
	candidates []StringMatchCandidate
	texts []arc.Arc[string]
	leaf_offsets []int
	depths []int
}

fn (outline &Outline[T]) search_snapshot() SearchData {
	mut candidates := []StringMatchCandidate{}
	for candidate in outline.candidates { candidates << StringMatchCandidate{id: candidate.id, text: candidate.text.clone()} }
	mut texts := []arc.Arc[string]{}
	mut depths := []int{}
	for item in outline.items { texts << item.get().text.clone(); depths << item.get().depth }
	return SearchData{candidates: candidates, texts: texts, leaf_offsets: outline.leaf_offsets.clone(), depths: depths}
}

// Queued work retains immutable search metadata and shared text. This closes
// the compiler's unchecked nested-borrow cases without extending raw pointers.
pub struct SearchTask implements Owned {
	data SearchData
	query string
	matcher FuzzyMatcher
}
pub fn (outline &Outline[T]) search_task(query string, matcher FuzzyMatcher) SearchTask {
	return SearchTask{data: outline.search_snapshot(), query: query, matcher: matcher}
}
pub fn run_search_task(task SearchTask) ![]OutlineSearchEntry { return search_data(&task.data, &task.query, &task.matcher)! }
