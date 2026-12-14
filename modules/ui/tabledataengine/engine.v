// SPDX-License-Identifier: GPL-3.0-or-later
module tabledataengine

import sync.arc
import modules.ui.tabularparser
import modules.ui.tabularheader

// Core operations and configuration of the tabular data view.
// DataCellId refers to source data; DisplayCellId refers to transformed
// (sorted/filtered) data rendered onscreen. Core logic is independent
// of the preview pane, context and window handles.
pub type DataRow = int
pub type DisplayRow = int
pub type AnyColumn = tabularheader.AnyColumn
pub type AppliedSorting = tabularheader.AppliedSorting

pub struct ColumnFilter implements IClone {
pub:
 column AnyColumn
 values []tabularheader.FilterEntry
}
pub struct FilterStack implements IClone {
pub:
 filters []ColumnFilter
}

// These operations belong to the filtering_by_column and sorting_by_column
// siblings. Their typed boundary lets the engine own its orchestration.
pub interface TransformHost {
 calculate_available_filters(&[]tabularparser.TableRow,int) !map[AnyColumn][]tabularheader.FilterEntry
 sort_data_rows(&[]tabularparser.TableRow,[]DataRow,AppliedSorting) ![]DataRow
 retain_rows(&[]tabularparser.TableRow,&FilterStack) !map[DataRow]bool
}

// Relation of display rows to source rows after sorting and filtering.
pub struct DisplayToDataMapping {
pub:
 // All rows sorted, regardless of active filtering; recomputed on sorting changes.
 sorted_rows []DataRow
 // Rows surviving active filters, recomputed on filter changes.
 retained_rows map[DataRow]bool
 // Merged result: sorted rows intersected with retained rows.
 mapping arc.Arc[map[DisplayRow]DataRow]
}
pub fn empty_mapping() DisplayToDataMapping {
 return DisplayToDataMapping{mapping:arc.new(map[DisplayRow]DataRow{})}
}

// Computes the full display-to-data mapping from owned inputs.
// Intended to run on a background thread. The Arc keeps contents alive.
pub fn compute(contents &arc.Arc[tabularparser.TableLikeContent],filters &FilterStack,sorting ?AppliedSorting,host &TransformHost) !DisplayToDataMapping {
 rows := &contents.get().rows
 mut sorted := []DataRow{len:rows.len,init:DataRow(index)}
 // Computes sorting.
 if applied := sorting { sorted = host.sort_data_rows(rows,sorted,applied)! }
 retained := host.retain_rows(rows,filters)!
 // Merges precomputed sorting and filtering into the final display mapping.
 mut mapping := map[DisplayRow]DataRow{}
 for row in sorted {
  if row in retained { mapping[DisplayRow(mapping.len)] = row }
 }
 return DisplayToDataMapping{sorted_rows:sorted,retained_rows:retained,mapping:arc.new(mapping)}
}
// Get the data row for a given display row.
pub fn (m &DisplayToDataMapping) get_data_row(display DisplayRow) ?DataRow {
 values := m.mapping.get()
 if display !in values { return none }
 return values[display]
}
// Get the display row for a given data row.
pub fn (m &DisplayToDataMapping) get_display_row(data DataRow) ?DisplayRow {
 for display,row in m.mapping.get() { if row == data { return display } }
 return none
}
// Get the number of filtered rows.
pub fn (m &DisplayToDataMapping) visible_row_count() int { return m.mapping.get().len }

pub struct TableDataEngine {
pub mut:
 filter_stack FilterStack
 applied_sorting ?AppliedSorting
 // Precomputed unique values per column, used to populate filter menus.
 all_filters map[AnyColumn][]tabularheader.FilterEntry
 contents arc.Arc[tabularparser.TableLikeContent]
mut:
 mapping DisplayToDataMapping
}
pub fn new() TableDataEngine {
 return TableDataEngine{contents:arc.new(tabularparser.TableLikeContent{}),mapping:empty_mapping()}
}
fn headers_equal(a &tabularparser.TableRow,b &tabularparser.TableRow) bool {
 if a.cells.len != b.cells.len { return false }
 for i in 0 .. a.cells.len {
  if a.cells[i].content != b.cells[i].content { return false }
 }
 return true
}
pub fn (mut engine TableDataEngine) set_contents(contents tabularparser.TableLikeContent,host &TransformHost) ! {
 if !headers_equal(&engine.contents.get().headers,&contents.headers) {
  // Filters and sorting use column indexes, which may now name different fields.
  engine.filter_stack = FilterStack{}
  engine.applied_sorting = none
 }
 engine.contents = arc.new(contents)
 // The old mapping can reference rows removed by an edit. Keep it empty
 // until the background filter/sort task builds the new mapping.
 engine.mapping = empty_mapping()
 engine.calculate_available_filters(host)!
}
pub fn (engine &'a TableDataEngine) d2d_mapping['a]() &'a DisplayToDataMapping {
 return &engine.mapping
}
pub fn (mut engine TableDataEngine) set_d2d_mapping(mapping DisplayToDataMapping) {
 engine.mapping = mapping
}
// Recompute unique filter entries for each column from current data.
// Must be called after content changes (e.g. after parsing).
pub fn (mut engine TableDataEngine) calculate_available_filters(host &TransformHost) ! {
 engine.all_filters = host.calculate_available_filters(&engine.contents.get().rows,engine.contents.get().number_of_cols)!
}
