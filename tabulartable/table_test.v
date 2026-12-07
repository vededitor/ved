module tabulartable

import sync.arc

struct FixtureContent {
	info_value ContentInfo
}

fn (content &FixtureContent) info() ContentInfo { return content.info_value }

struct FixtureFilters {
	value u64
}

fn (filters &FixtureFilters) identity() u64 { return filters.value }

struct Mapping {
	rows []u64
}

fn (mapping &Mapping) get_display_row(data_row u64) ?u64 {
	for i, row in mapping.rows { if row == data_row { return u64(i) } }
	return none
}

fn (mapping &Mapping) get_data_row(display_row u64) ?u64 {
	if display_row >= u64(mapping.rows.len) { return none }
	return mapping.rows[int(display_row)]
}

fn (mapping &Mapping) visible_row_count() u64 { return u64(mapping.rows.len) }

struct PendingJob {
	input      FilterSortInput
	completion FilterSortCompletion
mut:
	canceled  bool
	completed bool
}

struct TableRecord {
mut:
	events               []string
	contents             TableLikeContent = table_content(FixtureContent{})
	rows                 []u64
	widths               []AbsoluteLength
	resize               []ResizeBehavior
	filter_version       u64
	sorting              ?SortDescription
	jobs                 []arc.Arc[PendingJob]
	released             []ResourceKind
	failed_toggle        bool
	row_identifier_width f32            = 40
	viewport             f32            = 110
	scroll               ScrollSnapshot = ScrollSnapshot{ viewport_width: 200 }
	last_list_count      u64
	last_item_height     f32
	list_revealed        []u64
}

struct RecordingServices {
	record arc.Arc[TableRecord]
}

struct RecordingEngine {
	record arc.Arc[TableRecord]
}

fn event(record &arc.Arc[TableRecord], value string) {
	mut data := unsafe { &TableRecord(record.get()) }
	data.events << value
}

fn clear_events(record &arc.Arc[TableRecord]) {
	mut data := unsafe { &TableRecord(record.get()) }
	data.events.clear()
}

fn (host &RecordingServices) new_engine() DataEngine {
	event(&host.record, 'new_engine')
	return RecordingEngine{host.record.clone()}
}

fn (host &RecordingServices) new_interaction_with_editor_scrollbars() NativeResource {
	event(&host.record, 'new_interaction:editor_scrollbars')
	return native_resource(1, .interaction, RecordingServices{host.record.clone()})
}

fn (host &RecordingServices) line_height() f32 {
	event(&host.record, 'line_height')
	return 9.6
}

fn (host &RecordingServices) pixel_snap(value f32) f32 {
	assert value == 9.6
	event(&host.record, 'pixel_snap')
	return 10
}

fn (host &RecordingServices) new_focus_handle() FocusHandle {
	event(&host.record, 'new_focus')
	return focus_handle(native_resource(2, .focus, RecordingServices{host.record.clone()}))
}

fn (host &RecordingServices) new_columns(config ColumnConfiguration) NativeResource {
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.widths = config.widths.clone()
	data.resize = config.resize_behaviors.clone()
	event(&host.record, 'new_columns')
	return native_resource(3, .columns, RecordingServices{host.record.clone()})
}

fn (host &RecordingServices) new_list(count u64, alignment_top bool, gap f32, uniform_height f32) NativeResource {
	assert count == 0 && alignment_top && gap == 1 && uniform_height == 11
	event(&host.record, 'new_list')
	return native_resource(4, .list, RecordingServices{host.record.clone()})
}

fn (host &RecordingServices) reset_list_uniform(id u64, count u64, height f32) {
	assert id == 4
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.last_list_count = count
	data.last_item_height = height
	event(&host.record, 'reset:${count}:${height:g}')
}

fn (host &RecordingServices) column_count(id u64) u64 {
	assert id == 3
	return u64(host.record.get().widths.len)
}

fn (host &RecordingServices) replace_columns(id u64, config ColumnConfiguration) {
	assert id == 3
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.widths = config.widths.clone()
	data.resize = config.resize_behaviors.clone()
	event(&host.record, 'replace_columns')
}

fn (host &RecordingServices) set_column_configuration(id u64, column u64, width AbsoluteLength, resize ResizeBehavior) {
	assert id == 3 && column == 0
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.widths[0] = width
	data.resize[0] = resize
	event(&host.record, 'configure_identifier')
}

fn (host &RecordingServices) calculate_row_identifier_column_width(info ContentInfo) f32 {
	assert info.header_columns == host.record.get().contents.info().header_columns
	event(&host.record, 'identifier_width')
	return host.record.get().row_identifier_width
}

fn (host &RecordingServices) spawn_filter_sort(input FilterSortInput, completion FilterSortCompletion) NativeTask {
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.jobs << arc.new(PendingJob{ input: input, completion: completion })
	id := u64(data.jobs.len)
	event(&host.record, 'spawn:${id}')
	return native_task(id, RecordingServices{host.record.clone()})
}

fn (host &RecordingServices) notify() { event(&host.record, 'notify') }

fn (host &RecordingServices) log_error(message string) { event(&host.record, 'error:${message}') }

fn (host &RecordingServices) viewport_height(id u64) f32 {
	assert id == 4
	return host.record.get().viewport
}

fn (host &RecordingServices) scroll_to_reveal_item(id u64, row u64) {
	assert id == 4
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.list_revealed << row
	event(&host.record, 'reveal:${row}')
}

fn (host &RecordingServices) rem_size() f32 { return 16 }

fn (host &RecordingServices) pinned_width(id u64, count u64, rem_size f32) f32 {
	assert id == 3
	mut total := f32(0)
	for index in 0 .. int(count) {
		width := host.record.get().widths[index]
		total += if width.unit == .pixels { width.value } else { width.value * rem_size }
	}
	return total
}

fn (host &RecordingServices) horizontal_scroll(id u64) ScrollSnapshot {
	assert id == 1
	data := host.record.get()
	return ScrollSnapshot{data.scroll.offset, data.scroll.viewport_width}
}

fn (host &RecordingServices) set_horizontal_offset(id u64, offset Point) {
	assert id == 1
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.scroll = ScrollSnapshot{offset, data.scroll.viewport_width}
	event(&host.record, 'offset:${offset.x:g}:${offset.y:g}')
}

fn (host &RecordingServices) release(id u64, kind ResourceKind) {
	assert id > 0
	mut data := unsafe { &TableRecord(host.record.get()) }
	data.released << kind
}

fn (host &RecordingServices) cancel(id u64) {
	mut job := unsafe { &PendingJob(host.record.get().jobs[int(id) - 1].get()) }
	if !job.completed && !job.canceled {
		job.canceled = true
		event(&host.record, 'cancel:${id}')
	}
}

fn (engine &RecordingEngine) contents_info() ContentInfo {
	return engine.record.get().contents.info()
}

fn (engine &RecordingEngine) set_contents(contents TableLikeContent) {
	mut data := unsafe { &TableRecord(engine.record.get()) }
	data.contents = contents
	event(&engine.record, 'set_contents')
}

fn (engine &RecordingEngine) clear_filters_for_col(column u64) {
	mut data := unsafe { &TableRecord(engine.record.get()) }
	data.filter_version++
	event(&engine.record, 'clear:${column}')
}

fn (engine &RecordingEngine) toggle_filter(column u64, value ?string) ! {
	event(&engine.record, 'toggle:${column}:${value or { '<none>' }}')
	if engine.record.get().failed_toggle { return error('bad filter') }
	mut data := unsafe { &TableRecord(engine.record.get()) }
	data.filter_version++
}

fn (engine &RecordingEngine) filter_sort_input() FilterSortInput {
	data := engine.record.get()
	return FilterSortInput{ contents: data.contents.clone(), filters: filter_stack(FixtureFilters{data.filter_version}), sorting: data.sorting }
}

fn (engine &RecordingEngine) set_d2d_mapping(mapping DisplayToDataMapping) {
	mut rows := []u64{}
	for index in 0 .. int(mapping.visible_row_count()) {
		rows << (mapping.get_data_row(u64(index)) or { panic('missing mapped row') })
	}
	mut data := unsafe { &TableRecord(engine.record.get()) }
	data.rows = rows
	event(&engine.record, 'set_mapping')
}

fn (engine &RecordingEngine) get_display_row(row u64) ?u64 {
	for index, value in engine.record.get().rows { if value == row { return u64(index) } }
	return none
}

fn (engine &RecordingEngine) get_data_row(row u64) ?u64 {
	if row >= u64(engine.record.get().rows.len) { return none }
	return engine.record.get().rows[int(row)]
}

fn (engine &RecordingEngine) visible_row_count() u64 { return u64(engine.record.get().rows.len) }

fn finish_job(record &arc.Arc[TableRecord], index int, rows []u64) bool {
	mut job := unsafe { &PendingJob(record.get().jobs[index].get()) }
	if job.canceled { return false }
	result := job.completion.complete(Mapping{rows})
	job.completed = true
	return result
}

fn content(rows u64, columns u64) TableLikeContent {
	return table_content(FixtureContent{ContentInfo{columns, columns, rows}})
}

fn test_selection_bounds_use_data_mapping_and_visibility() {
	mapping := DisplayToDataMapping(Mapping{[u64(90), 10, 50]})
	selection := new_selection(DataCellId{50, 4}, DataCellId{90, 1})
	assert !selection.is_single_cell()
	assert selection.display_bounds(&mapping) == ?SelectionBounds(SelectionBounds{IndexRangeInclusive{0, 2}, IndexRangeInclusive{1, 4}})
	assert single_cell(DataCellId{10, 3}).is_single_cell()
	assert new_selection(DataCellId{123, 0}, DataCellId{90, 1}).display_bounds(&mapping) == none
	assert new_selection(DataCellId{90, 1}, DataCellId{123, 0}).display_bounds(&mapping) == none
}

fn test_construction_contents_columns_tasks_and_loading_order() {
	record := arc.new(TableRecord{})
	mut view := new_table_view(RecordingServices{record.clone()})
	assert record.get().events == ['new_interaction:editor_scrollbars', 'line_height', 'pixel_snap',
		'new_engine', 'new_focus', 'new_columns', 'new_list']
	assert record.get().widths == [AbsoluteLength{150, .pixels}]
	assert record.get().resize == [ResizeBehavior.resizable]
	view.set_loading(true)
	assert view.is_loading()
	clear_events(&record)
	view.set_contents(content(8, 3))
	assert !view.is_loading()
	assert record.get().events == ['set_contents', 'reset:0:11.0', 'identifier_width', 'replace_columns',
		'spawn:1']
	assert record.get().widths == [AbsoluteLength{40, .pixels}, AbsoluteLength{150, .pixels},
		AbsoluteLength{150, .pixels}, AbsoluteLength{150, .pixels}]
	assert record.get().resize == [ResizeBehavior.none, .resizable, .resizable, .resizable]
	assert record.get().jobs[0].get().input.contents.info().row_count == 8
	mut data := unsafe { &TableRecord(record.get()) }
	data.widths[1] = AbsoluteLength{250, .pixels}
	data.row_identifier_width = 55
	clear_events(&record)
	view.set_contents(content(9, 3))
	assert record.get().events == ['set_contents', 'reset:0:11.0', 'identifier_width',
		'configure_identifier', 'spawn:2', 'cancel:1']
	assert record.get().widths[0].value == 55 && record.get().widths[1].value == 250
	assert record.get().jobs[0].get().canceled
	assert !finish_job(&record, 0, [u64(9)])
	view.update_measured_row_height(22)
	clear_events(&record)
	assert finish_job(&record, 1, [u64(8), 2, 4])
	assert record.get().events == ['set_mapping', 'reset:3:23.0', 'notify']
	assert record.get().last_list_count == 3 && record.get().last_item_height == 23
	clear_events(&record)
	view.clear_filters(1)
	assert record.get().events == ['clear:1', 'spawn:3']
	assert record.get().jobs[2].get().input.filters.identity() == 1
	data.failed_toggle = true
	clear_events(&record)
	view.toggle_filter(2, 'x')
	assert record.get().events == ['toggle:2:x', 'error:Failed to toggle filter: bad filter']
	assert record.get().jobs.len == 3
	data.failed_toggle = false
	clear_events(&record)
	view.toggle_filter(2, none)
	assert record.get().events == ['toggle:2:<none>', 'spawn:4', 'cancel:3']
}

fn test_navigation_initial_focus_extension_mapping_and_clear() {
	record := arc.new(TableRecord{})
	mut view := new_table_view(RecordingServices{record.clone()})
	view.set_contents(content(3, 3))
	assert finish_job(&record, 0, [u64(90), 10, 50])
	clear_events(&record)
	view.move_focused_cell(&MoveFocusedCell{.down, .cell})
	assert view.selection() == ?CellSelection(single_cell(DataCellId{90, 0}))
	assert record.get().events == ['reveal:1', 'notify']
	view.move_focused_cell(&MoveFocusedCell{.down, .cell})
	assert view.selection() == ?CellSelection(single_cell(DataCellId{10, 0}))
	clear_events(&record)
	view.extend_selection(&ExtendSelection{.right, .cell})
	assert view.selection() == ?CellSelection(new_selection(DataCellId{10, 0}, DataCellId{10, 1}))
	assert record.get().events == ['reveal:1', 'offset:-120.0:0.0', 'notify']
	view.move_focused_cell(&MoveFocusedCell{.left, .edge})
	assert view.selection() == ?CellSelection(single_cell(DataCellId{10, 0}))
	mut data := unsafe { &TableRecord(record.get()) }
	data.rows = [u64(50), 90]
	view.extend_selection(&ExtendSelection{.down, .cell})
	assert view.selection() == ?CellSelection(new_selection(DataCellId{10, 0}, DataCellId{90, 0}))
	clear_events(&record)
	view.clear_selection()
	view.clear_selection()
	assert view.selection() == none && record.get().events == ['notify']
	view.extend_selection(&ExtendSelection{.right, .cell})
	assert view.selection() == ?CellSelection(new_selection(DataCellId{50, 0}, DataCellId{50, 1}))
	view.clear_selection()
	data.rows = []u64{}
	clear_events(&record)
	view.move_focused_cell(&MoveFocusedCell{.down, .cell})
	assert view.selection() == none && record.get().events.len == 0
	data.rows = [u64(5)]
	data.contents = content(1, 0)
	view.extend_selection(&ExtendSelection{.right, .cell})
	assert view.selection() == none && record.get().events.len == 0
}

fn test_cell_page_edge_moves_and_first_page_navigation() {
	current := CellPosition{5, 3}
	assert move_position(current, .up, .cell, 20, 8, 10, 110) == CellPosition{4, 3}
	assert move_position(current, .up, .page, 20, 8, 10, 110) == CellPosition{0, 3}
	assert move_position(current, .up, .edge, 20, 8, 10, 110) == CellPosition{0, 3}
	assert move_position(current, .down, .cell, 20, 8, 10, 110) == CellPosition{6, 3}
	assert move_position(current, .down, .page, 20, 8, 10, 110) == CellPosition{13, 3}
	assert move_position(current, .down, .edge, 20, 8, 10, 110) == CellPosition{19, 3}
	assert move_position(current, .left, .cell, 20, 8, 10, 110) == CellPosition{5, 2}
	assert move_position(current, .left, .page, 20, 8, 10, 110) == CellPosition{5, 2}
	assert move_position(current, .left, .edge, 20, 8, 10, 110) == CellPosition{5, 0}
	assert move_position(current, .right, .cell, 20, 8, 10, 110) == CellPosition{5, 4}
	assert move_position(current, .right, .page, 20, 8, 10, 110) == CellPosition{5, 4}
	assert move_position(current, .right, .edge, 20, 8, 10, 110) == CellPosition{5, 7}
	assert move_position(CellPosition{0, 0}, .up, .page, 0, 0, 0, 0) == CellPosition{0, 0}
	assert move_position(current, .down, .page, 20, 8, -1, 110) == CellPosition{6, 3}
	assert move_position(current, .down, .page, 20, 8, 10, 3) == CellPosition{6, 3}
	assert move_position(CellPosition{}, .down, .page, 20, 8, 10, f32(1e38)) == CellPosition{19, 0}
	record := arc.new(TableRecord{})
	mut view := new_table_view(RecordingServices{record.clone()})
	view.set_contents(content(20, 3))
	assert finish_job(&record, 0, []u64{len: 20, init: u64(index + 100)})
	view.move_focused_cell(&MoveFocusedCell{.down, .page})
	assert view.selection() == ?CellSelection(single_cell(DataCellId{108, 0}))
	assert record.get().list_revealed == [u64(9)]
}

fn test_vertical_cushion_and_horizontal_peek_with_rem_widths() {
	record := arc.new(TableRecord{})
	mut view := new_table_view(RecordingServices{record.clone()})
	view.set_contents(content(4, 3))
	assert finish_job(&record, 0, [u64(0), 1, 2, 3])
	view.scroll_to_reveal_row(2, .down)
	view.scroll_to_reveal_row(3, .down)
	view.scroll_to_reveal_row(0, .up)
	view.scroll_to_reveal_row(2, .up)
	view.scroll_to_reveal_row(2, .left)
	view.scroll_to_reveal_row(1, .right)
	assert record.get().list_revealed == [u64(3), 3, 0, 1, 2, 1]
	mut data := unsafe { &TableRecord(record.get()) }
	data.widths = [AbsoluteLength{40, .pixels}, AbsoluteLength{50, .pixels}, AbsoluteLength{2, .rem},
		AbsoluteLength{120, .pixels}]
	data.scroll = ScrollSnapshot{ viewport_width: 100 }
	clear_events(&record)
	view.scroll_to_reveal_column(0)
	assert record.get().events.len == 0
	view.scroll_to_reveal_column(1)
	assert record.get().scroll.offset == Point{-2, 0}
	view.scroll_to_reveal_column(2)
	assert record.get().scroll.offset == Point{-122, 0}
	view.scroll_to_reveal_column(0)
	assert record.get().scroll.offset == Point{0, 0}
	assert record.get().events == ['offset:-2.0:0.0', 'offset:-122.0:0.0', 'offset:0.0:0.0']
	clear_events(&record)
	view.scroll_to_reveal_column(3)
	data.widths = [AbsoluteLength{40, .pixels}]
	view.scroll_to_reveal_column(0)
	data.rows = []u64{}
	view.scroll_to_reveal_row(0, .down)
	assert record.get().events.len == 0
}

fn table_after_scope(record &arc.Arc[TableRecord]) FocusHandle {
	mut view := new_table_view(RecordingServices{record.clone()})
	view.set_contents(content(5, 2))
	return view.focus_handle()
}

fn consume_focus(handle FocusHandle) {
	assert handle.id() == 2
}

fn test_native_resources_task_cancellation_and_weak_completion_release() {
	record := arc.new(TableRecord{})
	retained_focus := table_after_scope(&record)
	assert record.get().released.len == 3
	assert ResourceKind.focus !in record.get().released
	assert record.get().jobs[0].get().canceled
	clear_events(&record)
	assert !record.get().jobs[0].get().completion.complete(Mapping{[u64(5)]})
	assert record.get().events.len == 0
	consume_focus(retained_focus)
	assert record.get().released.len == 4
	for kind in [ResourceKind.interaction, .columns, .list, .focus] {
		assert record.get().released.filter(it == kind).len == 1
	}
	assert record.strong_count() == 1
}

struct ClockData {
mut:
	times []u64
	index int
}

struct SequenceClock {
	values arc.Arc[ClockData]
}

fn (clock &SequenceClock) now_ns() u64 {
	mut data := unsafe { &ClockData(clock.values.get()) }
	value := data.times[data.index]
	data.index++
	return value
}

struct IncrementOperation {
mut:
	value int
}

fn (mut operation IncrementOperation) run() int {
	operation.value++
	return operation.value
}

fn test_metrics_callback_timing_replacement_and_sorted_format() {
	clock := MonotonicClock(SequenceClock{arc.new(ClockData{
		times: [
			u64(1_000_000_000),
			1_001_250_000,
			2_000_000_000,
			7_000_000_000,
			8_000_000_000,
		]
	})})
	mut metrics := PerformanceMetrics{}
	mut operation := TimedOperation[int](IncrementOperation{ value: 40 })
	assert metrics.record('alpha', mut operation, &clock) == 41
	assert metrics.timings['alpha'] == Timing{1_250_000, 2_000_000_000}
	metrics.timings['beta'] = Timing{2_500_000, 3_000_000_000}
	assert metrics.display(&clock) == 'alpha: 1.250ms 5s ago\nbeta: 2.500ms 5s ago'
	assert metrics.rendered_indices.len == 0
	assert PerformanceMetrics{}.display(&SystemClock{}) == ''
	mut system_operation := TimedOperation[int](IncrementOperation{})
	assert metrics.record('alpha', mut system_operation, &SystemClock{}) == 1
	assert metrics.timings.len == 2
}
