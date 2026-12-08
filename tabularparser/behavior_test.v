// vtest vflags: -ownership
module tabularparser

import sync.arc

fn test_jsonl_union_headers_values_and_exact_large_numbers() {
	snapshot := new_snapshot('{"b":null,"a":"null","nested":{ "items": [1, true] }}\n{"b":"","late":123456789012345678901234567890}\n{}')!
	parsed := from_json_lines(&snapshot)!
	assert parsed.headers.cells.map(it.content) == ['b', 'a', 'nested', 'late']
	assert parsed.rows.len == 3
	assert parsed.rows[0].cells[0].content == 'null'
	assert parsed.rows[0].cells[1].content == '"null"'
	assert parsed.rows[0].cells[2].content == '{"items":[1,true]}'
	assert parsed.rows[0].cells[3].kind == .virtual
	assert parsed.rows[1].cells[0].content == '""'
	assert parsed.rows[1].cells[3].content == '123456789012345678901234567890'
	assert parsed.rows[2].cells.all(it.kind == .virtual)
}

fn test_jsonl_duplicate_keys_keep_order_and_last_value() {
	snapshot := new_snapshot('{}\n{"id":2,"name":"Grace","active":true}\n{"name":"Ada","tags":[],"id":1,"id":3,"details":{}}\n{"extra":null}')!
	parsed := from_json_lines(&snapshot)!
	assert parsed.headers.cells.map(it.content) == ['id', 'name', 'active', 'tags', 'details',
		'extra']
	assert parsed.rows[2].cells[0].content == '3'
	assert parsed.rows[2].cells[1].content == '"Ada"'
	assert parsed.rows[2].cells[2].kind == .virtual
	assert parsed.rows[2].cells[3].content == '[]'
	assert parsed.rows[2].cells[4].content == '{}'
}

fn test_jsonl_unicode_spans_and_physical_lines() {
	input := '\r\n{"é": "🦀", "same": "🦀"}\r\n \t\r\n{"é": 1.234567890123456789e100}\n'
	snapshot := new_snapshot(input.clone())!
	parsed := from_json_lines(&snapshot)!
	assert parsed.line_numbers == [LineNumber{2, 2}, LineNumber{4, 4}]
	assert parsed.headers.cells.map(it.content) == ['é', 'same']
	assert parsed.rows[0].cells[0].start_offset == input.index('"🦀"')?
	assert parsed.rows[0].cells[1].start_offset == input.last_index('"🦀"')?
	assert parsed.rows[0].cells[0].source_text()? == '"🦀"'
	assert parsed.rows[0].cells[0].source_text()? == '"🦀"'
	assert parsed.rows[1].cells[0].content == '1.234567890123456789e100'
	assert parsed.rows[1].cells[1].kind == .virtual
}

fn test_jsonl_compaction_preserves_strings_escapes_and_huge_exponents() {
	input := r'{"value": { "text": "a b\t\"c\\", "numbers": [ -0, 1e999, 123456789012345678901234567890 ] }}'
	snapshot := new_snapshot(input.clone())!
	parsed := from_json_lines(&snapshot)!
	assert parsed.rows[0].cells[0].content == r'{"text":"a b\t\"c\\","numbers":[-0,1e999,123456789012345678901234567890]}'
	assert parsed.rows[0].cells[0].source_text()?.contains('1e999')
}

fn test_jsonl_invalid_records_report_original_line_number() {
	for invalid in ['{', '{"a":}', '{} trailing', '{} {}', '[]', 'null', 'true', '42', '"text"',
		'{"a":01}', '{"a":1.}', '{"a":1e}', '{"a":[1,]}', '{"a":"bad\\q"}', '{"a":NaN}'] {
		snapshot := new_snapshot('{}\n\n${invalid}\n{}\n')!
		if _ := from_json_lines(&snapshot) {
			assert false, invalid
		} else {
			assert err.msg().contains('line 3')
		}
	}
}

fn test_jsonl_empty_lines_and_zero_column_objects() {
	for input in ['', '\n \t\r\n', '\u00a0\n\u2000\n'] {
		snapshot := new_snapshot(input.clone())!
		parsed := from_json_lines(&snapshot)!
		assert parsed.number_of_cols == 0
		assert parsed.rows.len == 0
	}
	snapshot := new_snapshot('{}\n{}\n')!
	parsed := from_json_lines(&snapshot)!
	assert parsed.number_of_cols == 0
	assert parsed.rows.len == 2
}

fn test_format_dispatch_case_variants_and_editor_extension_borrows() {
	for extension in ['jsonl', 'ndjson', 'JSONL', 'nDjSoN'] {
		assert format_from_extension(&extension)? == .json_lines
	}
	json_ext := 'json'
	assert format_from_extension(&json_ext) == none
	for extension, delimiter in {
		'csv': ','
		'tsv': '\t'
		'psv': '|'
		'ssv': ';'
	} {
		input := 'name${delimiter}age\nAda${delimiter}36'
		snapshot := new_snapshot(input)!
		format := format_from_extension(&extension)?
		parsed := format.parse(&snapshot)!
		assert parsed.headers.cells.map(it.content) == ['name', 'age']
		assert parsed.rows[0].cells.map(it.content) == ['Ada', '36']
	}
	app := new_app([editor_record(1, 'table.CSV', none, true), editor_record(2, '.csv', none, true),
		editor_record(3, 'name.', none, true), editor_record(4, 'table.jsonl', none, false)])
	editor := new_editor(1)
	assert format_from_editor(&editor, &app)? == .csv
	extension := app.editor_file_extension(&editor)?
	assert *extension == 'CSV'
	dotfile := new_editor(2)
	assert app.editor_file_extension(&dotfile) == none
	trailing := new_editor(3)
	assert *app.editor_file_extension(&trailing)? == ''
	multi := new_editor(4)
	assert format_from_editor(&multi, &app) == none
}

fn test_csv_quoted_byte_ranges_padding_and_unicode_delimiter() {
	text := 'first,"se,cond",third'
	parsed := parse_delimited_text_with_positions(&text, `,`)
	assert parsed.rows[0].cells == [PositionedCell{'first', 0, 5}, PositionedCell{'se,cond', 6, 15},
		PositionedCell{'third', 16, 21}]
	snapshot := new_snapshot('name\nAda,36,Paris\nGrace,37')!
	table := from_buffer_with_delimiter(&snapshot, `,`)
	assert table.number_of_cols == 3
	assert table.headers.cells[1].kind == .virtual
	assert table.rows[1].cells[2].kind == .virtual
	unicode := 'é🦀東京\nα🦀β'
	unicode_snapshot := new_snapshot(unicode.clone())!
	unicode_table := from_buffer_with_delimiter(&unicode_snapshot, `🦀`)
	assert unicode_table.headers.cells.map(it.content) == ['é', '東京']
	assert unicode_table.rows[0].cells[1].content == 'β'
	assert unicode_table.rows[0].cells[1].source_text()? == 'β'
}

fn test_csv_escaped_quotes_multiline_and_mixed_line_endings() {
	text := 'name,description\r\nJohn,"A person with ""quotes""\r\nand, commas"\rJane,simple\n\n'
	snapshot := new_snapshot(text.clone())!
	parsed := from_buffer_with_delimiter(&snapshot, `,`)
	assert parsed.rows.len == 2
	assert parsed.rows[0].cells[1].content == 'A person with "quotes"\nand, commas'
	assert parsed.line_numbers == [LineNumber{2, 3}, LineNumber{4, 4}]
	assert parsed.rows[0].cells[1].source_text()? == '"A person with ""quotes""\r\nand, commas"'
	assert parsed.rows[1].cells.map(it.content) == ['Jane', 'simple']
}

fn retained_contents() TableLikeContent {
	snapshot := new_snapshot('h\nv') or { panic(err) }
	return from_buffer_with_delimiter(&snapshot, `,`)
}

fn test_cells_retain_source_after_snapshot_owner_is_dropped() {
	contents := retained_contents()
	assert contents.rows[0].cells[0].source_text()? == 'v'
	assert contents.rows[0].cells[0].source_text()? == 'v'
	assert contents.headers.cells[0].source_text()? == 'h'
}

fn test_background_debounce_completion_metrics_and_cancellation() {
	snapshot := new_snapshot('h\nv')!
	app := new_app([editor_record(1, 'data.csv', snapshot, true)])
	mut pane := new_preview(new_editor(1), Subscription{})
	first := pane.parse_from_active_editor(true, 10)
	assert first.delay_ns == 0
	assert pane.is_parsing && pane.table.loading
	completion := run_between(first, &app, 10, 20)!
	assert pane.apply(completion)
	assert !pane.is_parsing && !pane.table.loading
	assert pane.last_parse_end_time_ns? == 20
	assert pane.table.parsing_duration_ns? == 10
	assert pane.table.contents.rows[0].cells[0].content == 'v'
	old := pane.parse_from_active_editor(true, 30)
	assert old.delay_ns == reparse_debounce_ns - 10
	latest := pane.parse_from_active_editor(true, 40)
	assert latest.delay_ns == reparse_debounce_ns - 20
	if _ := run_between(old, &app, 200000020, 200000021) {
		assert false
	} else {
		assert err.msg().contains('cancelled')
	}
	assert pane.apply(run_between(latest, &app, 200000020, 200000022)!)
	assert pane.notifications == 2
	assert pane.table.set_contents_count == 2
	ready := pane.parse_from_active_editor(true, 400000030)
	assert ready.delay_ns == 0
	assert pane.apply(run_between(ready, &app, 400000030, 400000031)!)
}

fn test_background_error_and_singleton_branches_match_source() {
	bad := new_snapshot('{bad}')!
	app := new_app([editor_record(1, 'x.jsonl', bad, true), editor_record(2, 'x.csv', none, false)])
	mut pane := new_preview(new_editor(1), Subscription{})
	job := pane.parse_from_active_editor(false, 1)
	assert pane.apply(run_between(job, &app, 1, 2)!)
	assert !pane.is_parsing && !pane.table.loading
	assert pane.parse_error?.contains('line 1')
	assert pane.last_parse_end_time_ns? == 2
	mut multi := new_preview(new_editor(2), Subscription{})
	multi_job := multi.parse_from_active_editor(false, 1)
	assert multi.apply(run_between(multi_job, &app, 1, 2)!)
	assert multi.parse_error? == 'Preview requires a single file'
	assert !multi.is_parsing && multi.table.loading
	assert multi.last_parse_end_time_ns == none
}

fn make_orphaned_job() ParseJob {
	mut pane := new_preview(new_editor(1), Subscription{})
	return pane.parse_from_active_editor(false, 0)
}

fn test_dropped_view_cancels_jobs_and_native_editor_releases_once() {
	job := make_orphaned_job()
	app := new_app([]EditorRecord{})
	if _ := run_between(job, &app, 1, 2) {
		assert false
	}
	counter := arc.new_atomic(0)
	scoped_editor_owners(&counter)
	assert counter.load() == 1
}

fn scoped_editor_owners(counter &arc.Atomic[int]) {
	captured := counter.clone()
	editor := new_native_editor(9, fn [captured] (_ u64) { captured.add(1) })
	other := editor.clone()
	assert other.id() == 9
	assert counter.load() == 0
}

fn test_jsonl_raw_values_scan_deep_nesting_without_a_value_recursion_limit() {
	nested := '{"items":'.repeat(512) + '[]' + '}'.repeat(512)
	snapshot := new_snapshot('{"deep": ${nested} , "next": 2 }')!
	parsed := from_json_lines(&snapshot)!
	assert parsed.rows[0].cells[0].source_text()? == nested
	assert parsed.rows[0].cells[0].content == nested
	assert parsed.rows[0].cells[1].source_text()? == '2'
}

fn test_jsonl_keys_require_unicode_while_raw_values_preserve_surrogate_escapes() {
	for invalid in [r'{"\uD800":1}', r'{"\uDC00":1}'] {
		snapshot := new_snapshot(invalid.clone())!
		if _ := from_json_lines(&snapshot) {
			assert false
		} else {
			assert err.msg().contains('line 1')
		}
	}
	snapshot := new_snapshot(r'{"\uD83E\uDD80":"\uD800","nested":{"\uDC00":1}}')!
	parsed := from_json_lines(&snapshot)!
	assert parsed.headers.cells[0].content == '🦀'
	assert parsed.rows[0].cells[0].content == r'"\uD800"'
	assert parsed.rows[0].cells[1].content == r'{"\uDC00":1}'
}

fn run_between(job ParseJob, app &App, start u64, end u64) !ParseCompletion {
	reads := arc.new_atomic(0)
	clock := ParseClock{
		now_ns: fn [reads, start, end] () u64 {
			return if reads.add(1) < 2 { start } else { end }
		}
	}
	return job.run_with_clock(app, &clock)
}

fn test_background_clock_brackets_parsing_and_records_ui_application_time() {
	snapshot := new_snapshot('h\nv')!
	app := new_app([editor_record(1, 'data.csv', snapshot, true)])
	mut pane := new_preview(new_editor(1), Subscription{})
	job := pane.parse_from_active_editor(false, 10)
	reads := arc.new_atomic(0)
	clock_reads := reads.clone()
	clock := ParseClock{
		now_ns: fn [clock_reads] () u64 {
			return match clock_reads.add(1) {
				0 { u64(10) }
				1 { u64(20) }
				2 { u64(30) }
				else { u64(40) }
			}
		}
	}
	completion := job.run_with_clock(&app, &clock)!
	assert reads.load() == 4
	ui_clock := ParseClock{ now_ns: fn () u64 { return 50 } }
	assert pane.apply_with_clock(completion, &ui_clock)
	assert pane.last_parse_end_time_ns? == 40
	assert pane.table.parsing_duration_ns? == 10
	assert pane.table.parsing_completed_ns? == 50
}

fn test_snapshot_and_cell_reads_preserve_exact_owner_counts() {
	snapshot := new_snapshot('h\nv')!
	assert snapshot.storage.strong_count() == 1
	contents := from_buffer_with_delimiter(&snapshot, `,`)
	assert snapshot.storage.strong_count() == 3
	for _ in 0 .. 32 {
		assert contents.headers.cells[0].source_text()? == 'h'
		assert contents.rows[0].cells[0].source_text()? == 'v'
	}
	assert snapshot.storage.strong_count() == 3
	app := new_app([editor_record(1, 'data.csv', snapshot.clone(), true)])
	assert snapshot.storage.strong_count() == 4
	for _ in 0 .. 16 { read_cloned_snapshot(&app) }
	assert snapshot.storage.strong_count() == 4
}

fn read_cloned_snapshot(app &App) {
	record := app.record(1) or { panic('missing record') }
	copy := record.clone_snapshot() or { panic('missing snapshot') }
	assert *copy.text() == 'h\nv'
}

fn test_completed_background_jobs_release_upgraded_view_owners() {
	snapshot := new_snapshot('h\nv')!
	weak := completed_preview_weak(&snapshot)
	assert weak.upgrade() == none
	assert snapshot.storage.strong_count() == 1
}

fn completed_preview_weak(snapshot &BufferSnapshot) arc.Weak[PaneToken] {
	app := new_app([editor_record(1, 'data.csv', snapshot.clone(), true)])
	mut pane := new_preview(new_editor(1), Subscription{})
	weak := pane.owner.downgrade()
	assert pane.owner.strong_count() == 1
	for i in 0 .. 4 {
		job := pane.parse_from_active_editor(false, u64(i))
		assert pane.active_editor_state.editor.lease.strong_count() == 2
		completion := run_between(job, &app, u64(i), u64(i + 1)) or { panic(err) }
		assert pane.active_editor_state.editor.lease.strong_count() == 1
		assert pane.owner.strong_count() == 1
		assert pane.apply(completion)
		assert pane.owner.strong_count() == 1
		assert snapshot.storage.strong_count() == 4
	}
	return weak
}

fn test_consumed_job_releases_editor_on_early_error_paths() {
	snapshot := new_snapshot('h\nv')!
	app := new_app([editor_record(1, 'data.csv', snapshot.clone(), true)])
	mut pane := new_preview(new_editor(1), Subscription{})
	old := pane.parse_from_active_editor(false, 0)
	latest := pane.parse_from_active_editor(false, 1)
	assert pane.active_editor_state.editor.lease.strong_count() == 3
	if _ := run_between(old, &app, 1, 2) {
		assert false
	} else {
		assert err.msg() == 'parse task cancelled'
	}
	assert pane.active_editor_state.editor.lease.strong_count() == 2
	if _ := run_between(latest, &app, 0, 2) {
		assert false
	} else {
		assert err.msg() == 'parse debounce timer has not elapsed'
	}
	assert pane.active_editor_state.editor.lease.strong_count() == 1
	invalid_clock_job := pane.parse_from_active_editor(false, 0)
	if _ := run_between(invalid_clock_job, &app, 20, 10) {
		assert false
	} else {
		assert err.msg() == 'invalid parse clock readings'
	}
	assert pane.active_editor_state.editor.lease.strong_count() == 1
	assert snapshot.storage.strong_count() == 2
}

fn test_rejected_completions_release_owned_table_snapshots() {
	snapshot := new_snapshot('h\nv')!
	app := new_app([editor_record(1, 'data.csv', snapshot.clone(), true)])
	mut pane := new_preview(new_editor(1), Subscription{})
	job := pane.parse_from_active_editor(false, 0)
	completion := run_between(job, &app, 1, 2)!
	assert snapshot.storage.strong_count() == 4
	newer_job := pane.parse_from_active_editor(false, 1)
	assert !pane.apply(completion)
	assert snapshot.storage.strong_count() == 2
	drop_owned(newer_job)
	other := new_preview(new_editor(1), Subscription{})
	foreign_completion := ParseCompletion{
		request_id:  pane.request_id
		view:        other.owner.downgrade()
		cancelled:   arc.new_atomic(false)
		single_file: true
		contents:    from_buffer_with_delimiter(&snapshot, `,`)
	}
	assert snapshot.storage.strong_count() == 4
	assert !pane.apply(foreign_completion)
	assert snapshot.storage.strong_count() == 2
	owner := arc.new(PaneToken{})
	orphaned_completion := ParseCompletion{
		request_id:  pane.request_id
		view:        owner.downgrade()
		cancelled:   arc.new_atomic(false)
		single_file: true
		contents:    from_buffer_with_delimiter(&snapshot, `,`)
	}
	drop_owned(owner)
	assert !pane.apply(orphaned_completion)
	assert snapshot.storage.strong_count() == 2
}
