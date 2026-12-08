// SPDX-License-Identifier: GPL-3.0-or-later
module tabularheader

// Production commentary retained from the pinned source.
/// Set when this value is hidden because another column's active filter
/// excludes every row containing it.
/// Row order frozen at open time (available entries sorted per the
/// column's `FilterSortOrder`, then entries hidden by other columns'
/// filters). Kept stable so toggling a value doesn't reshuffle the list
/// under the user's cursor; only `is_applied`/`hidden_by`/counts are
/// refreshed in place after a toggle.
/// Number of available (non-hidden) rows, shown in the search placeholder.
/// Assembles the flat list shown to the user from matched
/// `(row_index, positions)` pairs (which must be sorted ascending by
/// `row_index`, matching `rows`' available-then-hidden order), inserting a
/// "Hidden by other filters" header before the first hidden row.
/// Re-fetches this column's filter entries from the engine (e.g. after a
/// toggle changes counts/availability across the cascade) while keeping
/// `rows`' frozen order, then re-applies the current search query.
/// A hidden (blocked-by-another-filter) row can still be selected if it's currently
/// applied, so the user can uncheck it from the popover; a hidden-and-unapplied row
/// can't be newly selected, since doing so would only add a filter guaranteed to
/// leave zero rows.
// Hidden-and-unapplied rows are disabled (can't newly select a value that
// would zero out the table); hidden-and-applied rows stay interactive so the
// user can uncheck them, same as a normal available row, just muted to signal
// it's currently blocked by another filter.
/// Create header for data, which is orderable with text on the left and sort button on the right
// Column names come from the file being previewed, so they may
// hold control characters. Show stand-ins for those, but keep
// the real name for copying.
