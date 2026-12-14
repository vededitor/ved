// SPDX-License-Identifier: GPL-3.0-or-later
module tabularheader

import modules.search.fuzzymatcher
import sync.arc

fn compare_natural(left &FilterEntry, right &FilterEntry) int {
	if left.content == none { return if right.content == none { 0 } else { -1 } }
	if right.content == none { return 1 }
	a := natural_content(left) or { panic('left') }
	b := natural_content(right) or { panic('right') }
	return a.cmp(&b)
}

fn compare_count(left &FilterEntry, right &FilterEntry) int {
	return if left.count > right.count {
		-1
	} else if left.count < right.count {
		1
	} else {
		0
	}
}

fn compare_rows(left &ColumnFilterRow, right &ColumnFilterRow, order FilterSortOrder) int {
	if left.is_applied != right.is_applied { return if left.is_applied { -1 } else { 1 } }
	if order == .alpha_then_count {
		natural := compare_natural(&left.entry, &right.entry)
		return if natural != 0 { natural } else { compare_count(&left.entry, &right.entry) }
	}
	count := compare_count(&left.entry, &right.entry)
	return if count != 0 { count } else { compare_natural(&left.entry, &right.entry) }
}

fn compare_row_indices(rows &[]ColumnFilterRow, left int, right int, order FilterSortOrder) int {
	return compare_rows(&(*rows)[left], &(*rows)[right], order)
}

pub fn new_delegate(col AnyColumn, view arc.Arc[ViewLifetime], order FilterSortOrder, filters arc.Arc[FilterEntries]) ColumnFilterDelegate {
	mut available := []ColumnFilterRow{}
	mut hidden := []ColumnFilterRow{}
	for index in 0 .. filters.get().values.len {
		value := &filters.get().values[index]
		row := ColumnFilterRow{ entry: value.entry.clone(), is_applied: value.state.is_applied, hidden_by: value.state.blocked_by }
		if value.state.blocked_by == none { available << row } else { hidden << row }
	}
	count := available.len
	mut indices := []int{len: available.len, init: index}
	for index in 1 .. indices.len {
		mut position := index
		for position > 0 && compare_row_indices(&available, indices[position], indices[position - 1], order) < 0 {
			previous := indices[position - 1]
			indices[position - 1] = indices[position]
			indices[position] = previous
			position--
		}
	}
	mut rows := []ColumnFilterRow{}
	for index in indices { rows << available[index].clone() }
	for index in 0 .. hidden.len { rows << hidden[index].clone() }
	mut candidates := []fuzzymatcher.StringCandidate{}
	mut matches := []Match{}
	for index in 0 .. rows.len {
		candidates << fuzzymatcher.string_candidate(index, display_text(&rows[index].entry))
		matches << Match{ row_index: index }
	}
	filtered := build_entries(&rows, matches)
	return ColumnFilterDelegate{ col: col, view: view, lifetime: arc.new(DelegateLifetime{}), rows: rows, available_count: count, string_candidates: arc.new(CandidateList{ values: candidates }), filtered: filtered }
}

pub fn display_text(entry &FilterEntry) string {
	if content := entry.content { return content.clone() }
	return '<null>'
}

pub fn build_entries(rows &[]ColumnFilterRow, matches []Match) []ColumnFilterListEntry {
	mut matches_owned := matches
	mut entries := []ColumnFilterListEntry{}
	mut header_inserted := false
	for matches_owned.len > 0 {
		found := matches_owned.pop_left()
		if (*rows)[found.row_index].hidden_by != none && !header_inserted {
			entries << ColumnFilterListEntry{ kind: .header, label: 'Hidden by other filters' }
			header_inserted = true
		}
		entries << ColumnFilterListEntry{ kind: .row, row_index: found.row_index, positions: found.positions.clone() }
	}
	return entries
}

pub fn (delegate &ColumnFilterDelegate) first_selectable_index() int {
	for index in 0 .. delegate.filtered.len {
		entry := &delegate.filtered[index]
		if entry.kind == .row && delegate.rows[entry.row_index].hidden_by == none { return index }
	}
	return 0
}

fn build_match(candidate &fuzzymatcher.StringCandidate, _ f64, positions &[]int) Match {
	return Match{ row_index: candidate.id, positions: positions.clone() }
}

fn match_strings(candidates &CandidateList, query &string, cancel &arc.Atomic[bool]) []Match {
	mut matcher := fuzzymatcher.from_query(query, false, true)
	prefix := []rune{}
	mut matches := []Match{}
	matcher.match_candidates[fuzzymatcher.StringCandidate, Match](&prefix, &prefix, &candidates.values, mut matches, cancel, build_match)
	matches.sort_with_compare(fn (a &Match, b &Match) int {
		return if a.row_index < b.row_index {
			-1
		} else if a.row_index > b.row_index {
			1
		} else {
			0
		}
	})
	return matches
}

pub fn (delegate &ColumnFilterDelegate) matches_for_query(query &string) []Match {
	if query.len == 0 {
		mut matches := []Match{}
		for index in 0 .. delegate.rows.len { matches << Match{ row_index: index } }
		return matches
	}
	cancel := arc.new_atomic(false)
	return match_strings(delegate.string_candidates.get(), query, &cancel)
}

fn content_key(entry &FilterEntry) string {
	if value := entry.content { return 'some:${value}' }
	return 'none'
}

pub fn (mut delegate ColumnFilterDelegate) refresh_rows(mut runtime Runtime) {
	filters := runtime.get_filters_for_column(&delegate.view, delegate.col) or {
		message := 'Failed to get filters for column: ${err}'
		runtime.log_error(&message)
		return
	}
	mut lookup := map[string]FilterValue{}
	for index in 0 .. filters.len {
		lookup[content_key(&filters[index].entry)] = filters[index].clone()
	}
	for index in 0 .. delegate.rows.len {
		key := content_key(&delegate.rows[index].entry)
		if key !in lookup { continue }
		value := lookup[key].clone()
		lookup.delete(key)
		delegate.rows[index].entry = value.entry.clone()
		delegate.rows[index].is_applied = value.state.is_applied
		delegate.rows[index].hidden_by = value.state.blocked_by
	}
	delegate.filtered = build_entries(&delegate.rows, delegate.matches_for_query(&delegate.query))
	maximum := if delegate.filtered.len > 0 { delegate.filtered.len - 1 } else { 0 }
	if delegate.selected_index_value > maximum { delegate.selected_index_value = maximum }
}

pub fn delegate_name() string { return 'table column filter' }

pub fn (delegate &ColumnFilterDelegate) match_count() int { return delegate.filtered.len }

pub fn (delegate &ColumnFilterDelegate) selected_index() int {
	return delegate.selected_index_value
}

pub fn (mut delegate ColumnFilterDelegate) set_selected_index(index int) {
	assert index >= 0
	maximum := if delegate.filtered.len > 0 { delegate.filtered.len - 1 } else { 0 }
	delegate.selected_index_value = if index < maximum { index } else { maximum }
	delegate.notifications++
}

pub fn (delegate &ColumnFilterDelegate) can_select(index int) bool {
	if index < 0 || index >= delegate.filtered.len { return false }
	entry := &delegate.filtered[index]
	if entry.kind != .row { return false }
	row := &delegate.rows[entry.row_index]
	return row.hidden_by == none || row.is_applied
}

pub fn (delegate &ColumnFilterDelegate) placeholder_text() string {
	return 'Search ${delegate.available_count} unique values…'
}

pub fn (mut delegate ColumnFilterDelegate) update_matches(query string) SearchTask {
	delegate.query = query.clone()
	if query.len == 0 {
		delegate.filtered = build_entries(&delegate.rows, delegate.matches_for_query(&query))
		delegate.selected_index_value = delegate.first_selectable_index()
		delegate.notifications++
		return SearchTask{ ready: true, query: query, candidates: delegate.string_candidates.clone(), cancellation: arc.new_atomic(false), lifetime: delegate.lifetime.downgrade() }
	}
	if delegate.cancel.len > 0 { delegate.cancel[0].store(true) }
	cancellation := arc.new_atomic(false)
	delegate.cancel = [cancellation.clone()]
	return SearchTask{ query: query, candidates: delegate.string_candidates.clone(), cancellation: cancellation, lifetime: delegate.lifetime.downgrade() }
}

pub fn (task SearchTask) run() SearchResult {
	return run_search_task(task)
}

fn run_search_task(task SearchTask) SearchResult {
	matches := if task.ready {
		[]Match{}
	} else {
		match_strings(task.candidates.get(), &task.query, &task.cancellation)
	}
	return SearchResult{ ready: task.ready, query: task.query.clone(), lifetime: task.lifetime.clone(), matches: matches }
}

pub fn (mut delegate ColumnFilterDelegate) apply_matches(result SearchResult) {
	apply_search_result(mut delegate, result)
}

fn apply_search_result(mut delegate ColumnFilterDelegate, result SearchResult) {
	if result.ready { return }
	owner := result.lifetime.upgrade() or { return }
	if !arc.ptr_eq(&owner, &delegate.lifetime) || delegate.query != result.query { return }
	delegate.filtered = build_entries(&delegate.rows, result.matches)
	delegate.selected_index_value = delegate.first_selectable_index()
	delegate.notifications++
}

fn copy_content(entry &FilterEntry) ?string {
	if value := entry.content { return value.clone() }
	return none
}

pub fn (mut delegate ColumnFilterDelegate) confirm(mut runtime Runtime) {
	if !delegate.can_select(delegate.selected_index_value) { return }
	index := delegate.filtered[delegate.selected_index_value].row_index
	value := copy_content(&delegate.rows[index].entry)
	runtime.toggle_filter(&delegate.view, delegate.col, value)
	delegate.refresh_rows(mut runtime)
	delegate.notifications++
}

pub fn (_ &ColumnFilterDelegate) dismissed() {}
