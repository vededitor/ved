// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/tabular_data_preview/src/table_data_engine/filtering_by_column.rs.
module tablecolumnfilter

import sync.arc

$if !ownership ? { $compile_error('tablecolumnfilter requires V -ownership') }

// A virtual cell and a present empty string are different filter values.
pub struct CellValue implements IClone { pub: virtual bool text string }
pub struct TableRow { pub: cells []CellValue }
pub struct TableRows { pub: rows []TableRow }
pub struct FilterEntry { pub: content CellValue pub mut: rows []int }
pub struct FilterEntryState { pub: unavailable bool blocked_by int = -1 is_applied bool }
pub struct FilterResult { pub: entry FilterEntry state FilterEntryState }
pub struct FilterResults { pub: entries []FilterResult }
pub struct FilterStack { pub mut: retention_config map[int][]CellValue }
pub struct TableDataEngine {
pub:
	contents arc.Arc[TableRows]
pub mut:
	all_filters map[int][]FilterEntry
	filter_stack FilterStack
}

pub fn new_engine(rows []TableRow, number_of_cols int) TableDataEngine {
	table := TableRows{rows: rows}
	contents := arc.new(table)
	filters := calculate_available_filters(&contents.get().rows, number_of_cols)
	return TableDataEngine{contents: contents, all_filters: filters}
}

fn equal_value(a &CellValue, b &CellValue) bool {
	return a.virtual == b.virtual && (a.virtual || a.text == b.text)
}

fn contains_value(values &[]CellValue, value &CellValue) bool {
	for candidate in *values { if equal_value(&candidate, value) { return true } }
	return false
}

fn active_contains(stack &FilterStack, column int, value &CellValue) bool {
	if values := stack.retention_config[column] { return contains_value(&values, value) }
	return false
}

fn cell_value(row &TableRow, column int) CellValue {
	if column < 0 || column >= row.cells.len { return CellValue{virtual: true} }
	return row.cells[column].clone()
}

pub fn (entry &FilterEntry) occurred_times() int { return entry.rows.len }

pub fn (engine &TableDataEngine) has_active_filters(col int) bool {
	return col in engine.filter_stack.retention_config
}

// The column's own filter is excluded. Every other column participates,
// independently of activation order, while blocked values remain checked.
pub fn (engine &TableDataEngine) get_filters_for_column(column int) !arc.Arc[FilterResults] {
	if column !in engine.all_filters { return error('Expected column ${column} to have filter entries') }
	passing := retain_rows(&engine.contents.get().rows, &engine.filter_stack, column)
	mut blocking_column := -1
	for col, _ in engine.filter_stack.retention_config {
		if col != column { blocking_column = col; break }
	}
	mut results := []FilterResult{}
	for entry in engine.all_filters[column] {
		mut rows := []int{}
		for row in entry.rows { if row in passing { rows << row } }
		applied := active_contains(&engine.filter_stack, column, &entry.content)
		if rows.len == 0 && blocking_column < 0 {
			return error('Expected an active column other than ${column} to block ${entry.content.text} when it has no rows passing other filters')
		}
		state := FilterEntryState{unavailable: rows.len == 0,
			blocked_by: if rows.len == 0 { blocking_column } else { -1 }, is_applied: applied}
		results << FilterResult{entry: FilterEntry{content: entry.content.clone(), rows: rows}, state: state}
	}
	return arc.new(FilterResults{entries: results})
}

pub fn (mut engine TableDataEngine) clear_filters_for_col(col int) {
	engine.filter_stack.retention_config.delete(col)
}

pub fn (mut engine TableDataEngine) toggle_filter(column int, value CellValue) !bool {
	if active_contains(&engine.filter_stack, column, &value) {
		engine.remove_filter(column, value)!
		return false
	}
	engine.apply_filter(column, value)
	return true
}

pub fn (mut engine TableDataEngine) remove_filter(column int, value CellValue) ! {
	if column !in engine.filter_stack.retention_config {
		return error('Expected column ${column} to be present in active filters')
	}
	mut position := -1
	for index, entry in engine.filter_stack.retention_config[column] {
		if equal_value(&entry, &value) { position = index; break }
	}
	assert position >= 0, 'Expected value to be present in column ${column} active filters'
	if engine.filter_stack.retention_config[column].len == 1 {
		engine.filter_stack.retention_config.delete(column)
	} else {
		engine.filter_stack.retention_config[column].delete(position)
	}
}

pub fn (mut engine TableDataEngine) apply_filter(column int, value CellValue) {
	if !active_contains(&engine.filter_stack, column, &value) {
		engine.filter_stack.retention_config[column] << value
	}
}

fn column_entries(content_rows &[]TableRow, col int) []FilterEntry {
	mut entries := []FilterEntry{}
	for row_index, row in *content_rows {
		value := cell_value(&row, col)
		mut found := -1
		for index, entry in entries { if equal_value(&entry.content, &value) { found = index; break } }
		if found >= 0 { entries[found].rows << row_index }
		else { entries << FilterEntry{content: value, rows: [row_index]} }
	}
	return entries
}

pub fn calculate_available_filters(content_rows &[]TableRow, number_of_cols int) map[int][]FilterEntry {
	mut available := map[int][]FilterEntry{}
	for col in 0 .. number_of_cols { available[col] = column_entries(content_rows, col) }
	return available
}

pub fn retain_rows(content_rows &[]TableRow, filter_stack &FilterStack, exclude ?int) []int {
	mut retained := []int{}
	for index, row in *content_rows {
		mut keep := true
		for col, allowed in filter_stack.retention_config {
			if excluded := exclude { if col == excluded { continue } }
			value := cell_value(&row, col)
			if !contains_value(&allowed, &value) { keep = false; break }
		}
		if keep { retained << index }
	}
	return retained
}
