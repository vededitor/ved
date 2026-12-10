// SPDX-License-Identifier: GPL-3.0-or-later
module tablecolumnfilter

// Complete production-source comment ledger; inline test comments are excluded.

// Rust source line 18
/// Selecting this value would leave zero rows given every other active column's

// Rust source line 19
/// filter. Still carries `is_applied`: a value can be both currently checked

// Rust source line 20
/// *and* blocked (another column's filter was applied afterward), and the UI

// Rust source line 21
/// needs to keep showing it checked so the user can uncheck it.

// Rust source line 30
/// Content to display. None if cell is virtual

// Rust source line 32
/// List of rows in which this value occurs

// Rust source line 44
/// Which cell values are currently allowed for each filtered column

// Rust source line 53
/// Marks an entry unavailable if choosing it would leave zero rows, so users

// Rust source line 54
/// aren't offered filter values that lead to an empty table. Every other

// Rust source line 55
/// active column's filter counts toward this, regardless of activation

// Rust source line 56
/// order: `column`'s own filter is excluded (so its own current selection

// Rust source line 57
/// doesn't block its other values), but a column filtered after `column`

// Rust source line 58
/// blocks exactly as much as one filtered before it.

// Rust source line 75
// Rows that survive every *other* active column's filter. `column`'s own

// Rust source line 76
// filter is excluded so its entries reflect what selecting them would

// Rust source line 77
// add rather than being constrained by the current selection.

// Rust source line 81
// Only used to populate `Unavailable::blocked_by`, which the UI doesn't

// Rust source line 82
// display by name; any other currently active column is a valid choice.

// Rust source line 133
/// Toggle a filter value for a column. Returns `true` if the filter was

// Rust source line 134
/// added, `false` if it was removed.

// Rust source line 190
/// Calculate available filter entries for each column from the table data.

// Rust source line 222
/// Returns the set of data rows that survive all active filters in the stack,

// Rust source line 223
/// optionally ignoring the filter on `exclude` without cloning the stack.
