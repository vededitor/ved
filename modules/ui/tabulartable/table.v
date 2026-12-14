// Modified V translation of crates/tabular_data_preview/src/table_view.rs.
module tabulartable

import sync.arc

pub struct TableViewSettings {}

struct TableState {
	host                    TableHost
	engine                  DataEngine
	focus_handle            FocusHandle
	table_interaction_state NativeResource
	column_widths           NativeResource
	list_state              NativeResource
	settings                TableViewSettings
mut:
	/// Background task computing the display-to-data mapping after a filter/sort change.
	/// Stored here so that a new change cancels the previous in-flight computation.
	filter_sort_task NativeTask
	/// Performance metrics for debugging and monitoring grid operations.
	performance_metrics PerformanceMetrics
	/// Cached row height, refreshed from the actual text line height on every render.
	/// Used to size not-yet-rendered rows for the scrollbar without a full `.measure_all()`
	/// pass, so it tracks the real row height instead of a hardcoded guess.
	row_height f32
	/// Whether the producer feeding this view is currently computing content. While set, the grid
	/// shows a loading indicator instead of the (stale or empty) table.
	is_loading bool
	/// The keyboard navigation cursor. `None` until the user first navigates.
	selection ?CellSelection
}

pub struct TableView implements Owned {
	state arc.Arc[TableState]
}

pub fn new_table_view(host TableHost) TableView {
	interaction := host.new_interaction_with_editor_scrollbars()
	row_height := host.pixel_snap(host.line_height())
	engine := host.new_engine()
	focus := host.new_focus_handle()
	columns := host.new_columns(ColumnConfiguration{[AbsoluteLength{150, .pixels}], [ResizeBehavior.resizable]})
	list := host.new_list(0, true, 1, row_height + 1)
	return TableView{arc.new(TableState{
		host:                    host
		engine:                  engine
		focus_handle:            focus
		table_interaction_state: interaction
		column_widths:           columns
		list_state:              list
		filter_sort_task:        empty_task()
		row_height:              row_height
	})}
}

/// Replace the data shown by the grid. Recomputes filter menus and column widths, kicks off the
/// display-to-data recomputation, and clears the loading state.
pub fn (mut view TableView) set_contents(contents TableLikeContent) {
	mut state := unsafe { &TableState(view.state.get()) }
	state.engine.set_contents(contents)
	// The old mapping may reference rows removed by this change. Clear it immediately
	// rather than leaving the list showing stale rows until the background task below
	// recomputes the mapping.
	state.host.reset_list_uniform(state.list_state.id, 0, state.row_height + 1)
	view.sync_column_widths()
	state.is_loading = false
	view.apply_filter_sort()
}

/// Toggle the loading indicator (shown while a producer computes new content).
pub fn (mut view TableView) set_loading(is_loading bool) {
	mut state := unsafe { &TableState(view.state.get()) }
	state.is_loading = is_loading
	state.host.notify()
}

pub fn (view &TableView) sync_column_widths() {
	state := view.state.get()
	info := state.engine.contents_info()
	// plus 1 for the row identifier column
	cols := info.header_columns + 1
	line_number_width := state.host.calculate_row_identifier_column_width(info)
	mut widths := []AbsoluteLength{len: int(cols), init: AbsoluteLength{150, .pixels}}
	widths[0] = AbsoluteLength{line_number_width, .pixels}
	mut resize_behaviors := []ResizeBehavior{len: int(cols), init: .resizable}
	resize_behaviors[0] = .none
	if state.host.column_count(state.column_widths.id) != cols {
		state.host.replace_columns(state.column_widths.id, ColumnConfiguration{widths, resize_behaviors})
	} else {
		state.host.set_column_configuration(state.column_widths.id, 0,
			AbsoluteLength{line_number_width, .pixels}, .none)
	}
}

pub fn (mut view TableView) clear_filters(column u64) {
	view.state.get().engine.clear_filters_for_col(column)
	view.apply_filter_sort()
}

pub fn (mut view TableView) toggle_filter(column u64, value ?string) {
	state := view.state.get()
	state.engine.toggle_filter(column, value) or {
		state.host.log_error('Failed to toggle filter: ${err}')
		return
	}
	view.apply_filter_sort()
}

pub struct FilterSortCompletion implements Owned {
	view arc.Weak[TableState]
}

pub fn (completion &FilterSortCompletion) complete(mapping DisplayToDataMapping) bool {
	mut retained := completion.view.upgrade() or { return false }
	defer { retained.drop() }
	state := retained.get()
	state.engine.set_d2d_mapping(mapping)
	visible_rows := state.engine.visible_row_count()
	// Uses the row height measured on the last render. Cheaper than a full
	// `.measure_all()` pass; exact row heights are re-measured on scrolling.
	state.host.reset_list_uniform(state.list_state.id, visible_rows, state.row_height + 1)
	state.host.notify()
	return true
}

/// Spawns a background task to recompute the display-to-data mapping after a filter or sort
/// change. Storing the task cancels any previous in-flight computation automatically.
pub fn (mut view TableView) apply_filter_sort() {
	mut state := unsafe { &TableState(view.state.get()) }
	input := state.engine.filter_sort_input()
	// Host execution preserves background compute followed by UI-thread completion.
	task := state.host.spawn_filter_sort(input, FilterSortCompletion{view.state.downgrade()})
	state.filter_sort_task.drop()
	state.filter_sort_task = task
}

pub fn (view &TableView) is_selection_enabled() bool {
	$if test || !prod {
		return true
	} $else {
		return false
	}
}

pub fn (mut view TableView) move_focused_cell(action &MoveFocusedCell) {
	view.navigate(action.direction, action.unit, false)
}

pub fn (mut view TableView) extend_selection(action &ExtendSelection) {
	view.navigate(action.direction, action.unit, true)
}

pub fn (mut view TableView) navigate(direction NavigationDirection, unit MoveUnit, extend bool) {
	if !view.is_selection_enabled() { return }
	mut state := unsafe { &TableState(view.state.get()) }
	row_count := state.engine.visible_row_count()
	column_count := state.engine.contents_info().number_of_cols
	if row_count == 0 || column_count == 0 { return }
	mut anchor := DataCellId{}
	mut current := CellPosition{}
	if selection := state.selection {
		anchor = selection.anchor
		if row := state.engine.get_display_row(selection.focus.row) {
			current = CellPosition{row, selection.focus.col}
		}
	} else {
		initial_row := state.engine.get_data_row(0) or { return }
		anchor = DataCellId{initial_row, 0}
	}
	new_position := if state.selection == none && !extend && unit == .cell {
		// First single-cell move initializes focus at (0, 0) without skipping
		CellPosition{0, 0}
	} else {
		view.compute_move(current, direction, unit)
	}
	new_data_row := state.engine.get_data_row(new_position.row) or { return }
	new_cell := DataCellId{new_data_row, new_position.column}
	state.selection = if extend { new_selection(anchor, new_cell) } else { single_cell(new_cell) }
	view.scroll_to_reveal_row(new_position.row, direction)
	view.scroll_to_reveal_column(new_position.column)
	state.host.notify()
}

pub fn (mut view TableView) clear_selection() {
	if !view.is_selection_enabled() { return }
	mut state := unsafe { &TableState(view.state.get()) }
	if state.selection != none {
		state.selection = none
		state.host.notify()
	}
}

pub fn (view &TableView) scroll_to_reveal_row(row u64, direction NavigationDirection) {
	state := view.state.get()
	row_count := state.engine.visible_row_count()
	if row_count == 0 { return }
	reveal_row := match direction {
		.down {
			// When moving down, reveal row + 1 (if not already at the end) so that the focused
			// cell isn't obscured by the bottom border or horizontal scrollbar overlay.
			min_u64(row + 1, saturating_sub(row_count, 1))
		}
		.up {
			// When moving up, reveal row - 1 (if not at top) for top peek cushion.
			saturating_sub(row, 1)
		}
		.left, .right { row }
	}
	state.host.scroll_to_reveal_item(state.list_state.id, reveal_row)
}

pub fn (view &TableView) compute_move(current CellPosition, direction NavigationDirection, unit MoveUnit) CellPosition {
	state := view.state.get()
	return move_position(current, direction, unit, state.engine.visible_row_count(),
		state.engine.contents_info().number_of_cols, state.row_height,
		state.host.viewport_height(state.list_state.id))
}

pub fn (view &TableView) scroll_to_reveal_column(column_index u64) {
	state := view.state.get()
	total_cols := state.host.column_count(state.column_widths.id)
	if total_cols <= 1 || column_index + 2 > total_cols { return }
	rem_size := state.host.rem_size()
	peek_padding := f32(20)
	left_px := state.host.pinned_width(state.column_widths.id, column_index + 1, rem_size) -
		state.host.pinned_width(state.column_widths.id, 1, rem_size)
	right_px := state.host.pinned_width(state.column_widths.id, column_index + 2, rem_size) -
		state.host.pinned_width(state.column_widths.id, 1, rem_size)
	scroll := state.host.horizontal_scroll(state.table_interaction_state.id)
	scroll_x := -scroll.offset.x
	viewport_width := scroll.viewport_width
	if left_px < scroll_x {
		state.host.set_horizontal_offset(state.table_interaction_state.id, Point{-left_px, 0})
	} else if right_px + peek_padding > scroll_x + viewport_width {
		target := right_px + peek_padding - viewport_width
		state.host.set_horizontal_offset(state.table_interaction_state.id, Point{-target, 0})
	}
}

pub fn (view &TableView) focus_handle() FocusHandle { return view.state.get().focus_handle.clone() }

pub fn (view &TableView) selection() ?CellSelection { return view.state.get().selection }

pub fn (view &TableView) is_loading() bool { return view.state.get().is_loading }

pub fn (mut view TableView) update_measured_row_height(row_height f32) {
	mut state := unsafe { &TableState(view.state.get()) }
	state.row_height = row_height
}
