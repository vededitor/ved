module tablecolumnfilter

fn sample_rows() []TableRow {
	return [TableRow{cells: [CellValue{text: 'a'}, CellValue{text: 'x'}]},
		TableRow{cells: [CellValue{text: 'b'}, CellValue{text: 'y'}]},
		TableRow{cells: [CellValue{text: 'a'}, CellValue{text: 'y'}]},
		TableRow{cells: [CellValue{virtual: true}, CellValue{text: 'y'}]}]
}

fn test_cross_column_blocking_keeps_selected_values_checked() {
	mut engine := new_engine(sample_rows(), 2)
	assert engine.toggle_filter(0, CellValue{text: 'b'}) or { panic(err) }
	assert engine.toggle_filter(1, CellValue{text: 'x'}) or { panic(err) }
	available := engine.get_filters_for_column(0) or { panic(err) }
	mut saw_blocked_checked := false
	mut saw_a := false
	for result in available.get().entries {
		if result.entry.content.text == 'b' {
			assert result.state.unavailable && result.state.is_applied
			assert result.state.blocked_by == 1
			assert result.entry.occurred_times() == 0
			saw_blocked_checked = true
		}
		if result.entry.content.text == 'a' {
			assert !result.state.unavailable && !result.state.is_applied
			assert result.entry.rows == [0]
			saw_a = true
		}
	}
	assert saw_blocked_checked && saw_a
	assert !(engine.toggle_filter(0, CellValue{text: 'b'}) or { panic(err) })
	assert !engine.has_active_filters(0)
	assert retain_rows(&engine.contents.get().rows, &engine.filter_stack, none) == [0]
	engine.clear_filters_for_col(1)
	assert retain_rows(&engine.contents.get().rows, &engine.filter_stack, none) == [0, 1, 2, 3]
}

fn snapshot(engine &TableDataEngine) []string {
	mut result := []string{}
	for col in 0 .. 2 {
		entries := engine.get_filters_for_column(col) or { panic(err) }
		for entry in entries.get().entries {
			result << '${col}:${entry.entry.content.virtual}:${entry.entry.content.text}:${entry.state.unavailable}:${entry.state.is_applied}:${entry.entry.rows}'
		}
	}
	result.sort()
	return result
}

fn test_filter_order_independence_and_own_column_exclusion() {
	mut first := new_engine(sample_rows(), 2)
	mut second := new_engine(sample_rows(), 2)
	first.apply_filter(0, CellValue{text: 'a'})
	first.apply_filter(1, CellValue{text: 'y'})
	second.apply_filter(1, CellValue{text: 'y'})
	second.apply_filter(0, CellValue{text: 'a'})
	assert snapshot(&first) == snapshot(&second)
	assert retain_rows(&first.contents.get().rows, &first.filter_stack, none) == [2]
	assert retain_rows(&first.contents.get().rows, &first.filter_stack, 0) == [1, 2, 3]
	first.apply_filter(0, CellValue{text: 'a'})
	assert first.filter_stack.retention_config[0].len == 1
}

fn test_virtual_and_empty_values_and_missing_column() {
	content := [TableRow{cells: [CellValue{text: ''}]}, TableRow{cells: []CellValue{}}]
	mut engine := new_engine(content, 1)
	entries := engine.get_filters_for_column(0) or { panic(err) }
	assert entries.get().entries.len == 2
	engine.apply_filter(0, CellValue{virtual: true})
	assert retain_rows(&engine.contents.get().rows, &engine.filter_stack, none) == [1]
	if _ := engine.get_filters_for_column(5) { assert false } else { assert err.msg().contains('Expected column 5') }
}
