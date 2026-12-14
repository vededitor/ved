// Modified V translation of crates/tabular_data_preview/src/table_view.rs.
module tabulartable

import math

/// The keyboard cursor: which cell is currently focused for navigation.
/// Both fields are stored in data-space so the selection survives sort/filter changes.
/// In single-cell navigation, `anchor == focus`.
pub struct CellSelection implements Copy {
pub:
	anchor DataCellId
	focus  DataCellId
}

pub fn new_selection(anchor DataCellId, focus DataCellId) CellSelection {
	return CellSelection{anchor, focus}
}

pub fn single_cell(cell DataCellId) CellSelection { return CellSelection{cell, cell} }

pub fn (selection &CellSelection) is_single_cell() bool {
	return selection.anchor == selection.focus
}

/// Returns display-space bounding box `(min_display_row..=max_display_row, min_col..=max_col)` if both anchor and focus are visible.
pub fn (selection &CellSelection) display_bounds(mapping &DisplayToDataMapping) ?SelectionBounds {
	anchor_row := mapping.get_display_row(selection.anchor.row) or { return none }
	focus_row := mapping.get_display_row(selection.focus.row) or { return none }
	return SelectionBounds{IndexRangeInclusive{min_u64(anchor_row, focus_row), max_u64(anchor_row, focus_row)}, IndexRangeInclusive{min_u64(selection.anchor.col, selection.focus.col), max_u64(selection.anchor.col, selection.focus.col)}}
}

fn min_u64(a u64, b u64) u64 { return if a < b { a } else { b } }

fn max_u64(a u64, b u64) u64 { return if a > b { a } else { b } }

fn saturating_sub(a u64, b u64) u64 { return if a < b { 0 } else { a - b } }

fn rust_float_to_usize(value f64) u64 {
	if math.is_nan(value) || value <= 0 { return 0 }
	if value >= f64(~u64(0)) { return ~u64(0) }
	return u64(value)
}

// Shared pure calculation used by TableView.compute_move and imported controls.
pub fn move_position(current CellPosition, direction NavigationDirection, unit MoveUnit, row_count u64, column_count u64, row_height f32, viewport_height f32) CellPosition {
	item_height := row_height + 1
	visible_rows := if item_height > 0 && viewport_height > 0 {
		rust_float_to_usize(math.floor(viewport_height / item_height))
	} else {
		u64(1)
	}
	// 1 row of context overlap: moving by (visible_rows - 2) ensures that
	// jumping from an edge leaves exactly 1 row of context, perfectly matching the 1-row reveal cushion.
	page_rows := max_u64(saturating_sub(visible_rows, 2), 1)
	row := current.row
	column := current.column
	return match direction {
		.up {
			delta := match unit {
				.cell { u64(1) }
				.page { page_rows }
				.edge { row }
			}
			CellPosition{saturating_sub(row, delta), column}
		}
		.down {
			delta := match unit {
				.cell { u64(1) }
				.page { page_rows }
				.edge { saturating_sub(saturating_sub(row_count, 1), row) }
			}
			CellPosition{min_u64(row + delta, saturating_sub(row_count, 1)), column}
		}
		.left {
			delta := match unit {
				.cell, .page { u64(1) }
				.edge { column }
			}
			CellPosition{row, saturating_sub(column, delta)}
		}
		.right {
			delta := match unit {
				.cell, .page { u64(1) }
				.edge { saturating_sub(saturating_sub(column_count, 1), column) }
			}
			CellPosition{row, min_u64(column + delta, saturating_sub(column_count, 1))}
		}
	}
}
