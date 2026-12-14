// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

// Rust Vec results have a unique owner even when their elements are scalar.
// Do not expose the compiler's current freshly-returned scalar-array move gap.
pub struct MatchResults implements Owned {
	values []Range
}
pub fn (results &MatchResults) len() int { return results.values.len }
pub fn (results &MatchResults) at(index int) Range { return results.values[index] }
pub fn (query &Query) matches(text &string,start int,end int,reverse bool) MatchResults {
	return MatchResults{values:query.find_all(text,start,end,reverse)}
}

// build_query retains Aho-Corasick's byte matching and ASCII-only case fold.
// The portable implementation scans directly; a native Aho adapter may replace
// the matcher without altering selection state or wrap/overlap rules.
pub fn build_query(patterns &[]string, case_sensitive bool) !Query {
	if patterns.len > 1 { return error('missing Aho-Corasick adapter for multiple patterns') }
	return Query{ patterns: patterns.clone(), case_sensitive: case_sensitive }
}

fn folded(b u8) u8 { return if b >= `A` && b <= `Z` { b + 32 } else { b } }

fn bytes_match(text &string, offset int, pattern &string, case_sensitive bool) bool {
	if offset < 0 || offset + pattern.len > text.len { return false }
	for i in 0 .. pattern.len {
		if case_sensitive {
			if (*text)[offset + i] != (*pattern)[i] { return false }
		} else if folded((*text)[offset + i]) != folded((*pattern)[i]) {
			return false
		}
	}
	return true
}

fn (query &Query) find_all(text &string, start int, end int, reverse bool) []Range {
	mut results := []Range{}
	if query.patterns.len > 1 { panic('missing Aho-Corasick adapter for multiple patterns') }
	if query.patterns.len == 1 && query.patterns[0].len == 0 {
		for offset in imax(0, start) .. imin(end, text.len) + 1 { results << Range{offset, offset} }
		if reverse { results.reverse_in_place() }
		return results
	}
	mut offset := if reverse { imin(end, text.len) - 1 } else { imax(0, start) }
	for if reverse { offset >= start } else { offset < imin(end, text.len) } {
		mut matched := false
		for pattern in query.patterns {
			if pattern.len == 0 { continue }
			begin := if reverse { offset - pattern.len + 1 } else { offset }
			if begin >= start && begin + pattern.len <= end && bytes_match(text, begin, &pattern, query.case_sensitive) {
				results << Range{begin, begin + pattern.len}
				offset += if reverse { -pattern.len } else { pattern.len }
				matched = true
				break
			}
		}
		if !matched { offset += if reverse { -1 } else { 1 } }
	}
	return results
}

// selection.rs adapted L4-L9
// Record whether match selection began at a caret or from selected text.
// Caret-origin searches always use whole-word matching; selection-origin searches use the configured whole-word option.
// end selection.rs adapted L4-L9
pub fn (e &Editor) build_select_state(query string, origin SelectNextOrigin, done bool) !SelectState {
	options := e.select_next_options or { e.search_options }
	patterns := [query]
	return SelectState{ query: build_query(&patterns, options.case_sensitive)!, wordwise: origin == .caret || options.whole_word, done: done }
}

pub fn (mut e Editor) select_match_ranges(range Range, reversed bool, replace_newest bool, auto_scroll Scroll, snapshot &Snapshot, mut host Host) {
	host.request(Effect{ kind: .unfold_ranges, ranges: [range], unfold_autoscroll: auto_scroll != .none })
	mut collection := e.selections.clone()
	if replace_newest { collection.delete(collection.newest().id) }
	collection.insert_range(if reversed { Range{range.end, range.start} } else { range })
	e.commit(snapshot, collection.values.clone(), scroll_effects(auto_scroll), mut host)
}

pub fn (mut e Editor) select_next(replace_newest bool, snapshot &Snapshot, mut host Host) ! {
	e.select_next_match_internal(replace_newest, .newest, snapshot, mut host)!
}

pub fn (mut e Editor) select_next_match_internal(replace_newest bool, autoscroll Scroll, snapshot &Snapshot, mut host Host) ! {
	e.select_match_direction(false, replace_newest, autoscroll, snapshot, mut host)!
}

// selection.rs adapted L405-L405
// During backward iteration, the oldest selected match lies furthest forward in the buffer.
// end selection.rs adapted L405-L405
pub fn (mut e Editor) select_previous(replace_newest bool, snapshot &Snapshot, mut host Host) ! {
	e.select_match_direction(true, replace_newest, .newest, snapshot, mut host)!
}

fn (mut e Editor) select_match_direction(reverse bool, replace_newest bool, scroll Scroll, snapshot &Snapshot, mut host Host) ! {
	mut selections := e.all_selections(snapshot)
	if selections.len == 0 {
		return error('missing selection for select ${if reverse { 'previous' } else { 'next' }} action')
	}
	existing := if reverse {
		clone_select_state(e.select_prev_state)
	} else {
		clone_select_state(e.select_next_state)
	}
	if initial := existing {
		mut state := initial.clone()
		if reverse { e.select_prev_state = none } else { e.select_next_state = none }
		if !state.done {
			mut oldest := selections[0]
			mut newest := selections[0]
			for s in selections {
				if s.id < oldest.id { oldest = s }
				if s.id > newest.id { newest = s }
			}
			// Query storage is forward UTF-8 in the V adapter; reverse scanning
			// corresponds to Rust's reversed-byte iterator and reversed query.
			mut matches := if reverse {
				state.query.find_all(&snapshot.text, 0, newest.start, true)
			} else {
				state.query.find_all(&snapshot.text, newest.end, snapshot.text.len, false)
			}
			wrapped := if reverse {
				state.query.find_all(&snapshot.text, oldest.end, snapshot.text.len, true)
			} else {
				state.query.find_all(&snapshot.text, 0, oldest.start, false)
			}
			matches << wrapped
			mut selected := false
			for r in matches {
				if state.wordwise && (snapshot.is_inside_word(r.start) || snapshot.is_inside_word(r.end)) {
					continue
				}
				mut overlap := false
				if !reverse {
					for s in selections {
						if s.end > r.start && s.start < r.end {
							overlap = true
							break
						}
					}
				}
				if overlap { continue }
				e.select_match_ranges(r, newest.reversed, replace_newest, scroll, snapshot, mut host)
				selected = true
				break
			}
			if !selected { state.done = true }
		}
		if reverse { e.select_prev_state = state } else { e.select_next_state = state }
		return
	}
	mut only_carets := true
	mut same_text := true
	first_text := snapshot.text_for_range(selections[0].range())
	for s in selections {
		only_carets = only_carets && s.start == s.end
		if snapshot.text_for_range(s.range()) != first_text { same_text = false }
	}
	if only_carets {
		for mut s in selections {
			r := snapshot.surrounding_word(s.start)
			s.start = r.start
			s.end = r.end
			s.goal = Goal{}
			s.reversed = false
			s.anchored = false
			e.select_match_ranges(r, false, replace_newest, scroll, snapshot, mut host)
		}
		if selections.len == 1 {
			query := snapshot.text_for_range(selections[0].range())
			state := e.build_select_state(query.clone(), .caret, query.len == 0)!
			if reverse { e.select_prev_state = state } else { e.select_next_state = state }
		} else {
			if reverse { e.select_prev_state = none } else { e.select_next_state = none }
		}
	} else if same_text {
		state := e.build_select_state(first_text.clone(), .selection, false)!
		if reverse { e.select_prev_state = state } else { e.select_next_state = state }
		e.select_match_direction(reverse, replace_newest, scroll, snapshot, mut host)!
	}
}

// selection.rs adapted L326-L326
// The native streaming matcher can fail only through I/O.
// The portable in-memory matcher performs no I/O.
// end selection.rs adapted L326-L326
// selection.rs adapted L346-L351
// Append the initial directed range last. SelectionCollection.select_ranges assigns the newest ID
// to the last range, which becomes the primary cursor for scroll targeting.
// This keeps editing focused on the original match rather than moving focus to the final match.
// end selection.rs adapted L346-L351
pub fn (mut e Editor) select_all_matches(snapshot &Snapshot, mut host Host) ! {
	e.select_next_match_internal(false, .none, snapshot, mut host)!
	if saved := e.select_next_state {
		mut state := saved.clone()
		if state.done { return }
		initial := e.selections.oldest()
		mut ranges := []Range{}
		for r in state.query.find_all(&snapshot.text, 0, snapshot.text.len, false) {
			partial := state.wordwise && (snapshot.is_inside_word(r.start) || snapshot.is_inside_word(r.end))
			if !partial && r != initial.range() {
				ranges << if initial.reversed { Range{r.end, r.start} } else { r }
			}
		}
		// Keep the initial range last so it remains the newest/primary cursor.
		ranges << if initial.reversed { Range{initial.end, initial.start} } else { initial.range() }
		state.done = true
		e.select_next_state = state
		host.request(Effect{ kind: .unfold_ranges, ranges: ranges.clone() })
		mut collection := e.selections.clone()
		collection.select_ranges(&ranges)
		e.commit(snapshot, collection.values.clone(), no_scroll(), mut host)
	}
}

pub fn (mut e Editor) find_next_match(snapshot &Snapshot, mut host Host) ! {
	if e.selections.values.len >= 2 {
		mut c := e.selections.clone()
		c.select_ranges(&[e.selections.values[0].range()])
		e.commit(snapshot, c.values.clone(), Effects{}, mut host)
	} else {
		e.select_next(true, snapshot, mut host)!
	}
}

pub fn (mut e Editor) find_previous_match(snapshot &Snapshot, mut host Host) ! {
	if e.selections.values.len >= 2 {
		mut c := e.selections.clone()
		c.select_ranges(&[e.selections.values[e.selections.values.len - 1].range()])
		e.commit(snapshot, c.values.clone(), Effects{}, mut host)
	} else {
		e.select_previous(true, snapshot, mut host)!
	}
}
