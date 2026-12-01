// SPDX-License-Identifier: GPL-3.0-or-later
module columnarselection

// The returned wrappers own their arrays. Borrowed traversal state stays inside this
// call, so callers cannot keep it while moving or replacing the source snapshot.
// The private carrier retains the Rust source's explicit lifetime internally.
pub fn columns_for_ranges(snapshot &DisplaySnapshot, ranges &[]PointRange) ColumnResults {
	rows := new_rows(snapshot)
	return ColumnResults{ values: rows.columns_for_ranges(ranges) }
}

pub fn points_for_rows(snapshot &DisplaySnapshot, queries &[]RowQuery) PointResults {
	rows := new_rows(snapshot)
	return PointResults{ values: rows.points_for_rows(queries) }
}

// Explicit owners preserve Rust Vec move semantics even on toolchains which
// allow aliasing bare arrays of scalar values. Accessors return scalar copies.
pub struct ColumnResults implements Owned {
	values []ColumnRange
}

pub fn (results &ColumnResults) len() int {
	return results.values.len
}

pub fn (results &ColumnResults) at(index int) ColumnRange {
	return results.values[index]
}

pub struct PointResults implements Owned {
	values []PointResult
}

pub fn (results &PointResults) len() int {
	return results.values.len
}

pub fn (results &PointResults) at(index int) PointResult {
	return results.values[index]
}
