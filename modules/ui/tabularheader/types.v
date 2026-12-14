// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/tabular_data_preview/src/renderer/table_header.rs.
module tabularheader

import modules.search.fuzzymatcher
import sync.arc
import modules.foundation.utilpaths
import modules.ui.buttonlike as ui

pub type AnyColumn = int

pub enum FilterSortOrder {
	alpha_then_count
	count_then_alpha
}

pub enum SortDirection {
	asc
	desc
}

pub struct AppliedSorting implements Copy {
pub:
	col_idx   AnyColumn
	direction SortDirection
}

@[heap]
pub struct FilterEntry implements Owned, IClone {
pub:
	content ?string
	count   u64
}

pub fn (entry &FilterEntry) occurred_times() u64 { return entry.count }

pub struct FilterEntryState implements Copy {
pub:
	is_applied bool
	blocked_by ?AnyColumn
}

pub struct FilterValue implements Owned, IClone {
pub:
	entry FilterEntry
	state FilterEntryState
}

pub struct FilterEntries implements Owned {
pub:
	values []FilterValue
}

pub struct NaturallyOrdered['a] {
	entry &'a FilterEntry
}

pub fn (ordered &NaturallyOrdered['a]) cmp['a](other &NaturallyOrdered['a]) int {
	left := ordered.entry.content or { panic('natural content must be present') }
	right := other.entry.content or { panic('natural content must be present') }
	return utilpaths.natural_sort(&left, &right)
}

pub fn (ordered &NaturallyOrdered['a]) partial_cmp['a](other &NaturallyOrdered['a]) ?int {
	return ordered.cmp(other)
}

pub fn natural_content['a](entry &'a FilterEntry) ?NaturallyOrdered['a] {
	if entry.content == none { return none }
	return NaturallyOrdered{ entry: entry }
}

pub struct ColumnFilterRow implements Owned, IClone {
pub mut:
	entry      FilterEntry
	is_applied bool
	hidden_by  ?AnyColumn
}

pub enum ListEntryKind {
	header
	row
}

pub struct ColumnFilterListEntry implements Owned {
pub:
	kind      ListEntryKind
	label     string
	row_index int
	positions []int
}

pub struct Match implements Owned {
pub:
	row_index int
	positions []int
}

pub struct ViewLifetime implements Owned {
pub:
	id       u64
	retained []arc.Arc[ui.NativeLease]
}

// Native TableView is defined in the sibling renderer. The shared handle keeps
// its external entity lease alive while a picker, header or button owns it.
pub fn retained_view_entity(owner arc.Arc[ui.NativeLease]) arc.Arc[ViewLifetime] {
	id := owner.get().id
	return arc.new(ViewLifetime{ id: id, retained: [owner] })
}

pub struct DelegateLifetime {}

pub struct CandidateList implements Owned {
pub:
	values []fuzzymatcher.StringCandidate
}

pub interface Runtime {
	get_filters_for_column(view &arc.Arc[ViewLifetime], col AnyColumn) ![]FilterValue
	has_active_filters(view &arc.Arc[ViewLifetime], col AnyColumn) bool
mut:
	toggle_filter(view &arc.Arc[ViewLifetime], col AnyColumn, value ?string)
	clear_filters(view &arc.Arc[ViewLifetime], col AnyColumn)
	apply_filter_sort(view &arc.Arc[ViewLifetime], sorting ?AppliedSorting)
	focus_picker(view &arc.Arc[ViewLifetime], col AnyColumn)
	log_error(message &string)
}

pub struct ColumnFilterDelegate implements Owned {
pub:
	col  AnyColumn
	view arc.Arc[ViewLifetime]
mut:
	lifetime             arc.Arc[DelegateLifetime]
	rows                 []ColumnFilterRow
	available_count      int
	string_candidates    arc.Arc[CandidateList]
	filtered             []ColumnFilterListEntry
	selected_index_value int
	query                string
	cancel               []arc.Atomic[bool]
pub mut:
	notifications int
	dismissals    int
}

pub struct SearchTask implements Owned {
pub:
	ready        bool
	query        string
	candidates   arc.Arc[CandidateList]
	cancellation arc.Atomic[bool]
	lifetime     arc.Weak[DelegateLifetime]
}

pub struct SearchResult implements Owned {
pub:
	ready    bool
	query    string
	lifetime arc.Weak[DelegateLifetime]
pub mut:
	matches []Match
}

pub fn (delegate &'a ColumnFilterDelegate) row_view['a]() &'a []ColumnFilterRow {
	return &delegate.rows
}

pub fn (delegate &'a ColumnFilterDelegate) filter_view['a]() &'a []ColumnFilterListEntry {
	return &delegate.filtered
}
