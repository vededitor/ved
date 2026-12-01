// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module hyperlinks

struct TestCursor implements Copy {
mut:
	index int
	end int
	regex_id u64
}

struct Fixture {
mut:
	cells []Cell
	columns int = 80
	patterns []string
	captures map[string][]Captures
	url_ranges []Range
	next_id u64
	cursors map[u64]TestCursor
	active_iterators int
	url_advances int
	capture_advances int
	grid_advances int
	capture_calls []string
	clock_values []u64
	clock_index int
	logs []string
	parsed_url ParsedUrl
	parse_fails bool
	conversion_fails bool
	converted_path string
	seen_line string
	releases [256]int
	host_releases int
	release_order []u64
}

__global hyperlink_fixture Fixture

fn begin_fixture(text &string, columns int) {
	hyperlink_fixture = Fixture{ columns: columns, patterns: [''] }
	for c in text.runes() {
		hyperlink_fixture.cells << Cell{ c: c }
		if c == `界` { hyperlink_fixture.cells << Cell{ flags: wide_char_spacer } }
	}
	for hyperlink_fixture.cells.len < columns * 3 { hyperlink_fixture.cells << Cell{} }
}

fn fixture_point(index int) Point {
	return Point{ line: index / hyperlink_fixture.columns, column: index % hyperlink_fixture.columns }
}

fn fixture_index(point Point) int { return point.line * hyperlink_fixture.columns + point.column }

fn fixture_cursor(cursor TestCursor) Reply {
	hyperlink_fixture.next_id++
	hyperlink_fixture.cursors[hyperlink_fixture.next_id] = cursor
	hyperlink_fixture.active_iterators++
	return Reply{ resource: hyperlink_fixture.next_id }
}

fn fixture_request(_ u64, request &Request) !Reply {
	match request.op {
		.compile {
			if request.text == 'bad' { return error('invalid regex fixture') }
			hyperlink_fixture.next_id++
			for hyperlink_fixture.patterns.len <= int(hyperlink_fixture.next_id) { hyperlink_fixture.patterns << '' }
			hyperlink_fixture.patterns[int(hyperlink_fixture.next_id)] = request.text.clone()
			return Reply{ resource: hyperlink_fixture.next_id }
		}
		.dimensions { return Reply{ columns: hyperlink_fixture.columns } }
		.cell {
			return Reply{ cell: hyperlink_fixture.cells[fixture_index(request.point)].clone() }
		}
		.move_point {
			mut index := fixture_index(request.point)
			index += if request.direction == .right { request.count } else { -request.count }
			if index < 0 { index = 0 }
			if index >= hyperlink_fixture.cells.len { index = hyperlink_fixture.cells.len - 1 }
			return Reply{ point: fixture_point(index) }
		}
		.line_bounds {
			return Reply{ range: Range{ start: Point{}, end: fixture_point(hyperlink_fixture.cells.len - 1) } }
		}
		.iterate_after {
			assert hyperlink_fixture.active_iterators == 0
			return fixture_cursor(TestCursor{ index: fixture_index(request.point) + 1, end: fixture_index(request.other_point) })
		}
		.next_cell {
			hyperlink_fixture.grid_advances++
			mut cursor := hyperlink_fixture.cursors[request.resource]
			if cursor.index > cursor.end { return Reply{} }
			point := fixture_point(cursor.index)
			cell := hyperlink_fixture.cells[cursor.index].clone()
			cursor.index++
			hyperlink_fixture.cursors[request.resource] = cursor
			return Reply{ present: true, point: point, cell: cell }
		}
		.expand_wide {
			mut index := fixture_index(request.point)
			if request.direction == .right && index + 1 < hyperlink_fixture.cells.len
				&& hyperlink_fixture.cells[index + 1].flags & wide_char_spacer != 0 { index++ }
			if request.direction == .left && hyperlink_fixture.cells[index].flags & wide_char_spacer != 0 { index-- }
			return Reply{ point: fixture_point(index) }
		}
		.bounds_to_string {
			mut result := ''
			for index in fixture_index(request.point) .. fixture_index(request.other_point) + 1 {
				if hyperlink_fixture.cells[index].flags & wide_char_spacers == 0 {
					result += hyperlink_fixture.cells[index].c.str()
				}
			}
			return Reply{ text: result }
		}
		.url_matches {
			assert hyperlink_fixture.active_iterators == 0
			return fixture_cursor(TestCursor{})
		}
		.next_match {
			hyperlink_fixture.url_advances++
			mut cursor := hyperlink_fixture.cursors[request.resource]
			if cursor.index >= hyperlink_fixture.url_ranges.len { return Reply{} }
			range := hyperlink_fixture.url_ranges[cursor.index]
			cursor.index++
			hyperlink_fixture.cursors[request.resource] = cursor
			return Reply{ present: true, range: range }
		}
		.captures {
			assert hyperlink_fixture.active_iterators == 0
			pattern := &hyperlink_fixture.patterns[request.resource]
			hyperlink_fixture.capture_calls << pattern.clone()
			hyperlink_fixture.seen_line = request.text.clone()
			return fixture_cursor(TestCursor{ regex_id: request.resource })
		}
		.next_capture {
			hyperlink_fixture.capture_advances++
			mut cursor := hyperlink_fixture.cursors[request.resource]
			pattern := &hyperlink_fixture.patterns[cursor.regex_id]
			if cursor.index >= hyperlink_fixture.captures[*pattern].len { return Reply{} }
			capture := hyperlink_fixture.captures[*pattern][cursor.index]
			cursor.index++
			hyperlink_fixture.cursors[request.resource] = cursor
			return Reply{ present: true, capture: capture }
		}
		.parse_url {
			if hyperlink_fixture.parse_fails { return error('URL parse rejected') }
			return Reply{ url: hyperlink_fixture.parsed_url.clone() }
		}
		.url_to_file_path {
			if hyperlink_fixture.conversion_fails { return error('URL host cannot convert') }
			return Reply{ text: hyperlink_fixture.converted_path.clone() }
		}
	}
}

fn fixture_clock(_ u64) u64 {
	if hyperlink_fixture.clock_values.len == 0 { return 0 }
	index := hyperlink_fixture.clock_index
	hyperlink_fixture.clock_index++
	return hyperlink_fixture.clock_values[if index < hyperlink_fixture.clock_values.len { index } else { hyperlink_fixture.clock_values.len - 1 }]
}

fn fixture_log(_ u64, _ LogLevel, text &string) { hyperlink_fixture.logs << text.clone() }

fn fixture_release(_ u64, kind ResourceKind, id u64) {
	assert hyperlink_fixture.host_releases == 0
	assert hyperlink_fixture.releases[id] == 0
	if kind in [.grid_iterator, .url_iterator, .path_iterator] {
		assert hyperlink_fixture.active_iterators > 0
		hyperlink_fixture.active_iterators--
	} else { assert hyperlink_fixture.active_iterators == 0 }
	hyperlink_fixture.releases[id]++
	hyperlink_fixture.release_order << id
}

fn fixture_release_host(_ u64) {
	assert hyperlink_fixture.host_releases == 0
	hyperlink_fixture.host_releases++
	hyperlink_fixture.release_order << 0
}

fn fixture_host() Host {
	return new_host(1, HostCallbacks{ request: fixture_request, release_resource: fixture_release,
		release_host: fixture_release_host, now_ns: fixture_clock, log: fixture_log })
}

fn fixture_match(start int, end int) Captures { return Captures{ whole: ByteRange{ start: start, end: end } } }

fn check_url_hover_before_sanitation() {
	text := 'https://unit.test/a(b)).,:'
	begin_fixture(&text, 80)
	hyperlink_fixture.url_ranges = [Range{ start: Point{}, end: Point{ column: text.len - 1 } },
		Range{ start: Point{ column: 40 }, end: Point{ column: 50 } }]
	host := fixture_host()
	term := new_term(&host, 100)
	mut searches := default_searches(&host)
	got := find_from_grid_point(&term, Point{ column: text.len - 1 }, mut searches, .posix) or { panic(err) }
	assert got.present && got.value.text == 'https://unit.test/a(b)'
	assert !got.value.range.contains(Point{ column: text.len - 1 })
	assert hyperlink_fixture.capture_calls.len == 0
	assert hyperlink_fixture.url_advances == 1 && hyperlink_fixture.active_iterators == 0
}

fn check_osc8_range_and_identity() {
	text := 'abcdefghijkl'
	begin_fixture(&text, 4)
	for index in 3 .. 10 {
		hyperlink_fixture.cells[index] = Cell{ c: rune(`a` + index), hyperlink_present: true,
			hyperlink_id: if index == 9 { 'second' } else { 'first' }, hyperlink_uri: 'zed://settings/theme' }
	}
	host := fixture_host()
	term := new_term(&host, 100)
	mut searches := default_searches(&host)
	got := find_from_grid_point(&term, fixture_point(5), mut searches, .posix) or { panic(err) }
	assert got.present && got.value.is_url && got.value.text == 'zed://settings/theme'
	assert got.value.range == Range{ start: fixture_point(3), end: fixture_point(8) }
}

fn check_wide_character_and_first_tab() {
	text := '\tx界/file.rs  '
	begin_fixture(&text, 80)
	hyperlink_fixture.captures['first'] = [fixture_match(1, 13), fixture_match(500, 600)]
	host := fixture_host()
	term := new_term(&host, 100)
	patterns := ['first']
	mut searches := new_searches(&host, &patterns, 10_000_000)
	got := find_from_grid_point(&term, Point{ column: 3 }, mut searches, .posix) or { panic(err) }
	assert got.present && got.value.text == 'x界/file.rs'
	assert got.value.range == Range{ start: Point{ column: 1 }, end: Point{ column: 11 } }
	assert hyperlink_fixture.seen_line == '\tx界/file.rs'
	assert hyperlink_fixture.capture_advances == 1 && hyperlink_fixture.active_iterators == 0
}

fn check_named_captures_and_delimiter() {
	text := 'load(src/a.v) at +42,+7'
	begin_fixture(&text, 80)
	hyperlink_fixture.captures['first'] = [Captures{ whole: ByteRange{ end: 23 },
		path: ByteRangeOption{ present: true, value: ByteRange{ end: 12 } },
		link: ByteRangeOption{ present: true, value: ByteRange{ end: 13 } },
		line: ByteRangeOption{ present: true, value: ByteRange{ start: 17, end: 20 } },
		column: ByteRangeOption{ present: true, value: ByteRange{ start: 21, end: 23 } } }]
	host := fixture_host()
	term := new_term(&host, 100)
	patterns := ['first']
	mut searches := new_searches(&host, &patterns, 10_000_000)
	got := find_from_grid_point(&term, Point{ column: 9 }, mut searches, .posix) or { panic(err) }
	assert got.present && got.value.text == 'src/a.v:42:7'
	assert got.value.range.start.column == 5 && got.value.range.end.column == 12
}

fn check_first_matching_regex_blocks_fallback() {
	text := 'a.rs b.rs'
	begin_fixture(&text, 80)
	hyperlink_fixture.captures['first'] = [fixture_match(0, 4)]
	hyperlink_fixture.captures['second'] = [fixture_match(5, 9)]
	host := fixture_host()
	term := new_term(&host, 100)
	patterns := ['bad', 'first', 'second']
	mut searches := new_searches(&host, &patterns, 10_000_000)
	got := find_from_grid_point(&term, Point{ column: 6 }, mut searches, .posix) or { panic(err) }
	assert !got.present && hyperlink_fixture.capture_calls == ['first']
	assert hyperlink_fixture.logs.len == 1 && hyperlink_fixture.logs[0].contains('invalid regex fixture')
}

fn check_timeout(elapsed u64, expected bool) {
	text := 'a.rs b.rs'
	begin_fixture(&text, 80)
	hyperlink_fixture.captures['second'] = [fixture_match(5, 9)]
	hyperlink_fixture.clock_values = [u64(500), 500 + elapsed]
	host := fixture_host()
	term := new_term(&host, 100)
	patterns := ['first', 'second']
	mut searches := new_searches(&host, &patterns, 1_000_000)
	got := find_from_grid_point(&term, Point{ column: 6 }, mut searches, .posix) or { panic(err) }
	assert got.present == expected
	assert hyperlink_fixture.logs.len == if expected { 0 } else { 2 }
	assert hyperlink_fixture.capture_calls.len == if expected { 2 } else { 1 }
}

fn check_submillisecond_disables_paths() {
	text := 'a.rs'
	begin_fixture(&text, 80)
	host := fixture_host()
	term := new_term(&host, 100)
	patterns := ['first']
	searches := new_searches(&host, &patterns, 999_999)
	got := path_match(&term, Point{}, Point{ column: 3 }, Point{}, &searches) or { panic(err) }
	assert !got.present && hyperlink_fixture.clock_index == 0 && hyperlink_fixture.capture_calls.len == 0
}

fn check_normalization() {
	text := ''
	begin_fixture(&text, 80)
	host := fixture_host()
	hyperlink_fixture.converted_path = 'C:\\work\\a.v:20'
	converted := normalize_hyperlink_match('file:///C:/work/a.v:20', true, Range{}, .windows, &host)
	assert !converted.is_url && converted.text == 'C:\\work\\a.v:20'
	hyperlink_fixture.conversion_fails = true
	hyperlink_fixture.parsed_url = ParsedUrl{ scheme: 'file', path_segments_present: true,
		path_segments: ['host', 'a%20b', 'c'] }
	osc := normalize_hyperlink_match('file://host/a%20b/c', true, Range{}, .posix, &host)
	assert !osc.is_url && osc.text == 'a bc'
	windows := normalize_hyperlink_match('file://host/a%20b/c', true, Range{}, .windows, &host)
	assert !windows.is_url && windows.text == 'host/a%20b/c'
	hyperlink_fixture.parse_fails = true
	fallback := normalize_hyperlink_match('file://broken/%', true, Range{}, .posix, &host)
	assert !fallback.is_url && fallback.text == 'broken/%'
}

fn check_pure_helpers() {
	a := 'αβ(read(/tmp/a'
	b := 'file(copy).v'
	c := ')a(b)c(d'
	assert (first_unbalanced_open_paren(&a) or { -1 }) == 5
	assert first_unbalanced_open_paren(&b) == none
	assert (first_unbalanced_open_paren(&c) or { -1 }) == 7
	assert try_osc8_url_to_path(ParsedUrl{ scheme: 'https', path_segments_present: true }) == none
	assert try_osc8_url_to_path(ParsedUrl{ scheme: 'file', path_segments_present: true,
		path_segments: ['ignored', '%ff'] }) == none
	numbers := '4294967295 4294967296 +17 -1 1x'
	assert (parse_capture_u32(&numbers, ByteRangeOption{ present: true, value: ByteRange{ end: 10 } }) or { 0 }) == u32(4294967295)
	assert parse_capture_u32(&numbers, ByteRangeOption{ present: true, value: ByteRange{ start: 11, end: 21 } }) == none
}

fn escaped_term() Term {
	host := fixture_host()
	return new_term(&host, 100)
}

fn check_escaped_host_lifetime() {
	text := ''
	begin_fixture(&text, 80)
	owner := escaped_term()
	assert hyperlink_fixture.host_releases == 0
	consume_term(owner)
	assert hyperlink_fixture.releases[100] == 1
	assert hyperlink_fixture.host_releases == 1
	assert hyperlink_fixture.release_order == [u64(100), 0]
}

fn assert_host_released() {
	assert hyperlink_fixture.host_releases == 1
	assert hyperlink_fixture.release_order.last() == 0
}

fn test_hyperlinks_behavior() {
	println('check_pure_helpers()')
	check_pure_helpers()
	println('check_url_hover_before_sanitation()')
	check_url_hover_before_sanitation(); assert_host_released()
	println('check_osc8_range_and_identity()')
	check_osc8_range_and_identity(); assert_host_released()
	println('check_wide_character_and_first_tab()')
	check_wide_character_and_first_tab(); assert_host_released()
	println('check_named_captures_and_delimiter()')
	check_named_captures_and_delimiter(); assert_host_released()
	println('check_first_matching_regex_blocks_fallback()')
	check_first_matching_regex_blocks_fallback(); assert_host_released()
	println('check_timeout(1_000_000, true)')
	check_timeout(1_000_000, true); assert_host_released()
	println('check_timeout(1_000_001, false)')
	check_timeout(1_000_001, false); assert_host_released()
	println('check_submillisecond_disables_paths()')
	check_submillisecond_disables_paths(); assert_host_released()
	println('check_normalization()')
	check_normalization(); assert_host_released()
	println('check_escaped_host_lifetime()')
	check_escaped_host_lifetime()
	println('hyperlinks: URL/OSC8, Unicode cells, captures, priority, timeout and native lifetime regressions passed')
}

