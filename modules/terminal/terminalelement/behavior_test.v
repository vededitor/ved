// SPDX-License-Identifier: GPL-3.0-or-later
module terminalelement

import math

struct Fixture {
mut:
	next                  u64
	acquired              int
	released              int
	live                  map[u64]bool
	parents               map[u64]u64
	state                 Snapshot
	calls                 []Command
	created               []CreateRequest
	shapes                []ShapeRequest
	callbacks             []Callback
	handlers              []TerminalInputHandler
	contrast_calls        int
	shape_width           f32 = 10
	advance               f32 = 8
	palette_calls         int
	fail_paint            bool
	sync_replaces_matches bool
}

__global (
	fixture Fixture
)

fn fixture_native() Native {
	fixture.next++
	fixture.acquired++
	fixture.live[fixture.next] = true
	return new_native(fixture.next, fixture_release)
}

fn fixture_release(id u64) {
	assert id in fixture.live
	if id in fixture.parents {
		assert fixture.parents[id] in fixture.live
	}
	fixture.live.delete(id)
	fixture.released++
}

fn fixture_snapshot(context u64, _ SnapshotRequest) !Snapshot {
	assert context in fixture.live
	return fixture.state.clone()
}

fn fixture_call(context u64, request &Command) !Reply {
	assert context in fixture.live
	fixture.calls << request.clone()
	if request.op == .sync_terminal && fixture.sync_replaces_matches {
		fixture.state.terminal.search_matches.clear()
	}
	if request.op == .paint_shaped && fixture.fail_paint { return error('synthetic paint failure') }
	if request.op == .font_advance { return Reply{ value: fixture.advance } }
	if request.op == .adjusted_font_size { return Reply{ value: request.value + 1 } }
	return Reply{ id: u64(fixture.calls.len) }
}

fn fixture_create(context u64, request &CreateRequest) !Native {
	assert context in fixture.live
	fixture.created << request.clone()
	if request.kind == .hitbox { fixture.state.window.hitbox_bounds = request.bounds }
	native := fixture_native()
	fixture.parents[native.id] = context
	return native
}

fn fixture_shape(context u64, request &ShapeRequest) !ShapedLine {
	assert context in fixture.live
	fixture.shapes << request.clone()
	native := fixture_native()
	fixture.parents[native.id] = context
	return ShapedLine{ owner: native, width: fixture.shape_width }
}

fn fixture_contrast(context u64, fg Hsla, _ Hsla, _ f32) !Hsla {
	assert context in fixture.live
	fixture.contrast_calls++
	return Hsla{ h: fg.h, s: fg.s, l: fg.l + 0.1, a: fg.a }
}

fn fixture_palette(context u64, color Color, _ Theme) !Hsla {
	assert context in fixture.live
	fixture.palette_calls++
	return Hsla{ h: f32(color.r) / 255, s: f32(color.g) / 255, l: f32(color.index) / 255, a: 1 }
}

fn fixture_bind(context u64, callback Callback) ! {
	assert context in fixture.live
	fixture.callbacks << callback.clone()
}

fn fixture_bind_input(context u64, _ u64, handler TerminalInputHandler) ! {
	assert context in fixture.live
	fixture.handlers << handler.clone()
}

fn fixture_debug(context u64, request &DebugRequest) !string {
	assert context in fixture.live
	return match request.kind {
		.string { '"' + request.text + '"' }
		.hsla { 'Hsla { h: 0.0, s: 0.0, l: 0.0, a: 0.0 }' }
		.absolute_length { 'Pixels(Pixels(14.0))' }
		.font { 'Font { fixture }' }
		.text_run { 'TextRun { fixture }' }
		.f32 { '1.0' }
	}
}

fn fixture_block(owner u64, context u64, _ TerminalBounds) !Native {
	assert owner in fixture.live
	assert context in fixture.live
	child := fixture_native()
	fixture.parents[child.id] = owner
	return child
}

fn fixture_host() Host {
	return Host{ owner: fixture_native(), snapshot: fixture_snapshot, call: fixture_call, create: fixture_create, shape: fixture_shape, contrast: fixture_contrast, palette: fixture_palette, bind: fixture_bind, bind_input: fixture_bind_input, debug: fixture_debug }
}

fn base_snapshot() Snapshot {
	return Snapshot{
		settings: Settings{ buffer_font_size: 10, buffer_font: Font{ family: 'Fixture' }, line_height: 1.2 }
		window:   WindowSnapshot{ text_style: TextStyle{ font_size: AbsoluteLength{ value: 10 } }, rem_size: 16, scale_factor: 1, content_mask: Bounds{ size: Size{ width: 1000, height: 1000 } }, focus_focused: true, hitbox_hovered: true }
		view:     ViewSnapshot{ focused: true, terminal_bounds: TerminalBounds{ cell_width: 8, line_height: 12 } }
		theme:    Theme{ foreground: Hsla{ l: 0.8, a: 1 }, ansi_background: Hsla{ l: 0.1, a: 1 }, background: Hsla{ l: 0.2, a: 1 }, cursor: Hsla{ h: 0.3, a: 1 }, selection: Hsla{ h: 0.4, a: 1 }, search_match: Hsla{ h: 0.5, a: 1 }, link_hover: Hsla{ h: 0.6, a: 1 }, red: Hsla{ h: 0.7, a: 1 } }
		terminal: TerminalSnapshot{ cursor: Cursor{ shape: .block }, cursor_char: `x` }
	}
}

fn fixture_reset() {
	assert fixture.acquired == fixture.released
	fixture.next = 0
	fixture.acquired = 0
	fixture.released = 0
	fixture.live.clear()
	fixture.parents.clear()
	fixture.calls.clear()
	fixture.created.clear()
	fixture.shapes.clear()
	fixture.callbacks.clear()
	fixture.handlers.clear()
	fixture.state = base_snapshot()
	fixture.contrast_calls = 0
	fixture.palette_calls = 0
	fixture.shape_width = 10
	fixture.advance = 8
	fixture.fail_paint = false
	fixture.sync_replaces_matches = false
}

fn fixture_done(label string) {
	fixture.handlers.clear()
	fixture.callbacks.clear()
	println('${label}: native acquired=${fixture.acquired} released=${fixture.released}')
	assert fixture.acquired == fixture.released
	assert fixture.live.len == 0
}

fn make_element(host &Host, block bool) TerminalElement {
	terminal := fixture_native()
	view := fixture_native()
	workspace := fixture_native()
	focus := fixture_native()
	mut blocks := []BlockProperties{}
	if block {
		blocks << BlockProperties{ owner: fixture_native(), height: 2, render: fixture_block }
	}
	return terminal_element_new(terminal, view, downgrade_native(&workspace), focus, true, true, Blocks{ values: blocks }, .standalone, clone_host(host))
}

fn index_cell(line int, column u64, c rune) IndexedCell {
	return IndexedCell{ point: GridPoint{ line: line, column: column }, cell: Cell{ character: c } }
}

fn command_count(op Operation) int {
	mut n := 0
	for call in fixture.calls { if call.op == op { n++ } }
	return n
}

fn command_index(op Operation) int {
	for i, call in fixture.calls { if call.op == op { return i } }
	return -1
}

fn test_geometry_blocks_colors_and_derived_contracts() {
	fixture_reset()
	run_geometry() or { panic('missing expected value') }
	fixture_done('geometry')
}

fn run_geometry() ? {
	host := fixture_host()
	assert display_cursor_from(GridPoint{ line: -3, column: 9 }, 4) == DisplayCursor{ line: 1, col: 9 }
	assert display_cursor_line(DisplayCursor{ line: -2 }) == -2
	assert display_cursor_col(DisplayCursor{ col: 7 }) == 7
	assert clone_display_cursor(DisplayCursor{ line: 5 }).line == 5
	assert debug_layout_point(layout_point_new(-2, 3)) == 'LayoutPoint { line: -2, column: 3 }'
	assert clone_layout_point(default_layout_point()) == LayoutPoint{}
	assert layout_point_column(layout_point_new(1, 2)) == 2
	assert layout_point_line(layout_point_new(1, 2)) == 1
	assert !hsla_equal(Hsla{ h: 0 }, Hsla{ h: math.f32_from_bits(0x80000000) })
	nan := math.f32_from_bits(0x7fc00001)
	assert hsla_equal(Hsla{ h: nan }, Hsla{ h: nan })
	assert !hsla_equal(Hsla{ h: nan }, Hsla{ h: math.f32_from_bits(0x7fc00002) })
	assert rust_f32_to_u64(nan) == 0 && rust_f32_to_u64(-2) == 0
	assert rust_f32_to_i32(nan) == 0 && rust_f32_to_i32(f32(1e30)) == 2147483647
	assert rust_f32_to_i32(f32(-1e30)) == -2147483647 - 1
	assert rust_f32_to_u64(f32(1e30)) == u64(0xffffffffffffffff)
	assert next_up_f32(math.f32_from_bits(0x3f7fffff)) == 1
	assert num_lines(TerminalBounds{ line_height: 1, bounds: Bounds{ size: Size{ height: math.f32_from_bits(0x3f7fffff) } } }) == 1
	assert pixels_cmp(nan, 1) > 0 && pixels_cmp(math.f32_from_bits(0xffc00001), 1) < 0
	assert bounds_contains(Bounds{ size: Size{ width: 5, height: 5 } }, Point{ x: 0, y: 0 })
	assert !bounds_contains(Bounds{ size: Size{ width: 5, height: 5 } }, Point{ x: 5, y: 0 })
	assert !bounds_contains(Bounds{ size: Size{ width: 5, height: 5 } }, Point{ x: 0, y: 5 })
	assert sextant_char_to_filled_bits(rune(0x1fb00))? == 1
	assert sextant_char_to_filled_bits(rune(0x1fb14))? == 22
	assert sextant_char_to_filled_bits(rune(0x1fb28))? == 43
	assert sextant_char_to_filled_bits(rune(0x1fb3b))? == 62
	assert sextant_char_to_filled_bits(rune(0x1fb3c)) == none
	assert quadrant_char_to_filled_bits(`▛`)? == 7
	assert quadrant_char_to_filled_bits(`▟`)? == 14
	assert block_char_to_rect(`▁`)? == BlockRect{ line: 21, width: 8, height: 3 }
	assert block_char_to_rect(`█`)? == BlockRect{ width: 8, height: 24 }
	assert block_char_to_rect(`▏`)? == BlockRect{ width: 1, height: 24 }
	assert block_char_to_rect(`▕`)? == BlockRect{ column: 7, width: 1, height: 24 }
	assert shade_char_to_opacity(`▒`)? == 0.5
	assert is_decorative_character(rune(0xe0ca)) && !is_decorative_character(rune(0xe0cb)) && is_decorative_character(rune(0xe0cc))
	assert !is_app_chosen_exact_color(Color{ kind: .indexed, index: 15 }) && is_app_chosen_exact_color(Color{ kind: .indexed, index: 16 })
	mut regions := Regions{}
	assert collect_block_element_regions(mut regions, LayoutPoint{}, `▚`, Hsla{ a: 0.8 })
	assert regions.values.len == 2
	assert collect_block_element_regions(mut regions, LayoutPoint{ column: 1 }, `░`, Hsla{ a: 0.8 })
	assert regions.values.last().color.a == f32(0.2)
	assert !collect_block_element_regions(mut regions, LayoutPoint{}, `A`, Hsla{})
	merged := merge_background_regions(Regions{
		values: [
			background_region_new(0, 0, Hsla{}),
			background_region_new(1, 1, Hsla{}),
			background_region_new(0, 1, Hsla{}),
			background_region_new(1, 0, Hsla{}),
		]
	})
	assert merged.values.len == 1 && merged.values[0].end_line == 1 && merged.values[0].end_col == 1
	assert !background_can_merge(background_region_new(0, 0, Hsla{}), background_region_new(0, 0, Hsla{}))
	assert block_rect_line(block_rect_new(LayoutPoint{ line: -24 }, 8, 24, Hsla{})) == 0
	assert clone_block_rect(block_rect_new(LayoutPoint{}, 1, 1, Hsla{})).num_lines == 1
	assert clone_layout_rect(default_layout_rect()) == LayoutRect{}
	assert clone_background_region(background_region_new(0, 0, Hsla{})).end_col == 0
	assert debug_block_rect(block_rect_new(LayoutPoint{}, 8, 24, Hsla{}), &host).starts_with('BlockElementLayoutRect { point: LayoutPoint')
	assert debug_layout_rect(LayoutRect{}, &host).contains('num_of_cells: 0')
	assert debug_background_region(BackgroundRegion{}, &host).contains('start_line: 0')
	dim := TerminalBounds{ cell_width: 7.3, line_height: 11, bounds: Bounds{ size: Size{ width: 73, height: 22 } } }
	assert cursor_position(DisplayCursor{ line: -1, col: 2 }, dim)? == Point{ x: 14, y: -11 }
	assert cursor_position(DisplayCursor{ line: 2 }, dim) == none
	layout_rect_paint(layout_rect_new(LayoutPoint{ line: 1, column: 1 }, 3, Hsla{}), Point{ x: 0.4, y: 0.5 }, dim, &host)
	assert fixture.calls.last().bounds == Bounds{ origin: Point{ x: 7, y: 11.5 }, size: Size{ width: 22, height: 11 } }
	block_rect_paint(block_rect_new(LayoutPoint{ line: 12, column: 4 }, 4, 12, Hsla{}), Point{}, dim, &host)
	assert fixture.calls.last().bounds.size == Size{ width: 3.65, height: 5.5 }
	assert convert_color(Color{ named: .red }, fixture.state.theme, &host) == fixture.state.theme.red
	convert_color(Color{ kind: .rgb, r: 255 }, fixture.state.theme, &host)
	assert fixture.palette_calls == 1
}

fn test_batching_style_extras_spacers_and_regions() {
	fixture_reset()
	run_grid() or { panic('missing expected value') }
	fixture_done('grid')
}

fn run_grid() ? {
	host := fixture_host()
	style := TextStyle{ font: Font{ family: 'Fixture', weight: 500, style: .italic }, font_size: AbsoluteLength{ value: 14 } }
	mut cache := ContrastCache{}
	cell := Cell{ character: `A`, dim: true, bold: true, italic: false, underline: true, undercurl: true, strikeout: true }
	run := cell_style(GridPoint{}, &cell, cell.fg, cell.bg, &style, none, 4.5, fixture.state.theme, mut cache, &host)
	assert run.font.weight == 700 && run.font.style == .normal
	assert run.underline?.wavy && run.strikethrough != none
	assert run.color.a == f32(0.7)
	second := cell_style(GridPoint{}, &cell, cell.fg, cell.bg, &style, none, 4.5, fixture.state.theme, mut cache, &host)
	assert fixture.contrast_calls == 1 && hsla_equal(run.color, second.color)
	mut batch := batched_text_run_new(LayoutPoint{}, `A`, run.clone(), AbsoluteLength{ value: 14 })
	assert batched_can_append(&batch, &run)
	batched_append_char(mut batch, `é`)
	zeros := [rune(0x301), rune(0x200d)]
	batched_append_zero_width(mut batch, &zeros)
	assert batch.cell_count == 2 && batch.style.len == 8
	assert debug_batched_text_run(&batch, &host).contains('cell_count: 2')
	batched_paint(&batch, Point{}, TerminalBounds{ cell_width: 8, line_height: 12 }, &host)
	assert fixture.shapes.last().cell_width? == 8
	mut cells := Cells{
		values: [
			IndexedCell{ point: GridPoint{ line: -30 }, cell: Cell{ character: `a`, zero_width: [rune(0x301)] } },
			IndexedCell{ point: GridPoint{ line: -30, column: 1 }, cell: Cell{ character: `x`, wide_spacer: true, bg: Color{ named: .red } } },
			index_cell(-30, 2, ` `),
			index_cell(-30, 3, `b`),
			index_cell(100, 0, `c`),
			IndexedCell{ point: GridPoint{ line: 100, column: 1 }, cell: Cell{ character: `█` } },
			index_cell(100, 2, `d`),
			IndexedCell{ point: GridPoint{ line: 100, column: 3 }, cell: Cell{ character: ` `, inverse: true } },
		]
	}
	result := layout_grid(&cells, 4, &style, none, 0, fixture.state.theme, &host)
	assert result.text_runs.len == 5
	assert result.text_runs[0].text == 'á' && result.text_runs[0].start_point.line == 4
	assert result.text_runs[1].text == 'b'
	assert result.text_runs[2].text == 'c' && result.text_runs[2].start_point.line == 5
	assert result.text_runs[3].text == 'd' && result.text_runs[4].text == ' '
	assert result.block_rects.len == 1
	assert result.rects.len == 2
	assert result.rects[0].point == LayoutPoint{ line: 4, column: 1 }
	assert fixture.calls.last().count_a == 6
	assert is_blank(&Cell{})
	assert !is_blank(&Cell{ hyperlink_present: true })
	assert !is_blank(&Cell{ underline: true })
	assert !is_blank(&Cell{ inverse: true }) && !is_blank(&Cell{ strikeout: true })
	assert is_blank(&Cell{ bold: true, italic: true, dim: true })
	indexed := index_cell(8, 2, `x`)
	assert indexed_cell_point(&indexed) == GridPoint{ line: 8, column: 2 }
	indexed_copy := indexed_cell_cell(&indexed)
	assert indexed_copy.character == `x`
	borrowed := BorrowedIndexedCell{ value: indexed.clone() }
	assert borrowed_indexed_cell_point(&borrowed) == indexed.point
	borrowed_copy := borrowed_indexed_cell_cell(&borrowed)
	assert borrowed_copy.character == `x`
	interfaces := [TerminalLayoutCell(indexed.clone()), TerminalLayoutCell(borrowed.clone())]
	interface_result := layout_grid_from_interfaces(&interfaces, 7, &style, none, 0, fixture.state.theme, &host)
	assert interface_result.text_runs.len == 2 && interface_result.text_runs[0].start_point.line == 7
	assert interface_result.text_runs[1].text == 'x'
}

fn test_viewport_cursor_highlights_and_layout_rounding() {
	fixture_reset()
	run_layout() or { panic('missing expected value') }
	fixture_done('layout')
}

fn run_layout() ? {
	host := fixture_host()
	mut element := make_element(&host, false)
	fixture.state.terminal.scrolled_to_bottom = true
	fixture.state.terminal.bottom_row_occupied = true
	fixture.state.terminal.cells = [index_cell(-5, 0, `a`), index_cell(-4, 0, `b`),
		index_cell(-3, 0, `c`), index_cell(-2, 0, `d`), index_cell(-1, 0, `e`)]
	fixture.state.window.content_mask = Bounds{ origin: Point{ x: 0, y: 25 }, size: Size{ width: 200, height: 14 } }
	fixture.state.terminal.search_matches = [GridRange{ start: GridPoint{ line: 0 }, end: GridPoint{ line: 1, column: 2 } }]
	fixture.sync_replaces_matches = true
	fixture.state.window.scale_factor = 1.25
	mut layout := prepaint(mut element, Bounds{ origin: Point{ x: 0.3, y: 0.3 }, size: Size{ width: 100, height: 62 } }, none, none)
	assert layout.dimensions.bounds.size.height == 60
	assert layout.dimensions.bounds.origin == Point{ x: 8, y: 1.6 }
	assert layout.batched_text_runs.len == 3
	assert layout.batched_text_runs[0].text == 'b' && layout.batched_text_runs[0].start_point.line == 1
	assert layout.relative_highlighted_ranges.len == 1
	assert layout.cursor.len == 1 && layout.cursor[0].shape == .block
	assert layout.ime_cursor_bounds?.size.width == 10
	lines := to_highlighted_range_lines(GridRange{ start: GridPoint{ line: -3, column: 4 }, end: GridPoint{ line: 5, column: 1 } }, &layout, Point{ x: 3, y: 4 })
	assert lines.present && lines.lines.len == 6
	assert lines.lines[0].start == 3 && lines.lines.last().end == 19
	assert !to_highlighted_range_lines(GridRange{ start: GridPoint{ line: 6 }, end: GridPoint{ line: 7 } }, &layout, Point{}).present
	layout.display_offset = u64(0xffffffffffffffff)
	assert !to_highlighted_range_lines(GridRange{}, &layout, Point{}).present
	fixture.state.window.content_mask = Bounds{ origin: Point{ x: 9999, y: 9999 }, size: Size{ width: 1, height: 1 } }
	fixture.state.terminal.cursor_char = ` `
	fixture.shape_width = 100
	offscreen := prepaint(mut element, Bounds{ size: Size{ width: 100, height: 50 } }, none, none)
	assert offscreen.batched_text_runs.len == 0 && offscreen.ime_cursor_bounds?.size.width == 8
	fixture.state.view.content_mode = ContentMode{ kind: .inline, displayed_lines: 3, total_lines: 100 }
	request_layout(mut element, 11, 22)
	assert fixture.calls.last().height == 36 && !fixture.calls.last().relative_height
	assert fixture.calls.last().global_id? == 11 && fixture.calls.last().inspector_id? == 22
	fixture.state.view.content_mode = ContentMode{}
	fixture.state.terminal.scrolled_to_top = false
	fixture.state.terminal.scrolled_to_bottom = false
	element.mode = .embedded
	request_layout(mut element, 11, 22)
	assert element.interactivity.occlude_mouse
	assert rem_size(&element)? == 11.25
	assert source_location(&element) == none
	ids := element_id(&element)
	assert ids.values.len == 0
}

fn test_mouse_callbacks_and_live_captures() {
	fixture_reset()
	run_events()
	fixture_done('mouse callbacks')
}

fn run_events() {
	host := fixture_host()
	element := make_element(&host, false)
	hitbox := fixture_native()
	fixture.state.window.hitbox_bounds = Bounds{ origin: Point{ x: 3, y: 4 }, size: Size{ width: 72, height: 30 } }
	register_mouse_listeners(&element, &hitbox, ContentMode{}, .terminal)
	assert fixture.callbacks.len == 8
	fixture.state.view.scroll_top = 17
	fixture.state.terminal.selection_started = true
	fixture.state.terminal.mouse_mode = false
	left := fixture.callbacks[0].clone()
	dispatch_callback(&left, MouseEvent{ position: Point{ y: 3 } })
	assert fixture.calls[fixture.calls.len - 2].mouse.position.y == 20
	move_callback := fixture.callbacks[1].clone()
	fixture.calls.clear()
	dispatch_callback(&move_callback, MouseEvent{ position: Point{ y: 4 }, pressed_button: MouseButton.left })
	assert fixture.calls.len == 3 && fixture.calls[0].op == .mouse_drag && fixture.calls[2].op == .mouse_move
	assert fixture.calls[0].mouse.position.y == 21 && fixture.calls[2].mouse.position.y == 4
	assert fixture.calls[0].bounds == fixture.state.window.hitbox_bounds
	fixture.calls.clear()
	dispatch_callback(&move_callback, MouseEvent{ phase: .capture, pressed_button: MouseButton.left })
	assert fixture.calls.len == 0
	middle_down := fixture.callbacks[5].clone()
	dispatch_callback(&middle_down, MouseEvent{ button: .middle, position: Point{ y: 2 } })
	assert command_count(.mouse_down) == 1 && fixture.calls[1].mouse.position.y == 2
	middle_up := fixture.callbacks[3].clone()
	right_down := fixture.callbacks[6].clone()
	fixture.calls.clear()
	dispatch_callback(&middle_up, MouseEvent{ button: .middle })
	dispatch_callback(&right_down, MouseEvent{ button: .right })
	assert fixture.calls.len == 0
	left_up := fixture.callbacks[2].clone()
	dispatch_callback(&left_up, MouseEvent{})
	assert command_count(.mouse_up) == 1
	fixture.state.window.focus_focused = false
	fixture.calls.clear()
	dispatch_callback(&left_up, MouseEvent{})
	assert fixture.calls.len == 0
	fixture.state.view.mode = .embedded
	fixture.state.view.focused = false
	scroll := fixture.callbacks[7].clone()
	dispatch_callback(&scroll, MouseEvent{})
	assert fixture.calls.len == 0
	fixture.state.view.focused = true
	dispatch_callback(&scroll, MouseEvent{})
	assert command_count(.scroll_wheel) == 1
	fixture.callbacks.clear()
}

fn test_ime_selection_readonly_and_workspace_order() {
	fixture_reset()
	run_ime() or { panic('missing expected value') }
	fixture_done('IME')
}

fn run_ime() ? {
	host := fixture_host()
	workspace := fixture_native()
	handler := TerminalInputHandler{ terminal_view: fixture_native(), workspace: downgrade_native(&workspace), cursor_bounds: Bounds{ origin: Point{ x: 10, y: 20 }, size: Size{ width: 8, height: 12 } }, host: clone_host(&host) }
	fixture.state.view.read_only = true
	assert selected_text_range(&handler, false) == none
	assert selected_text_range(&handler, true)?.range == Utf16Range{}
	text := 'abc'.to_owned()
	replace_text_in_range(&handler, none, &text)
	assert fixture.calls.len == 0
	replace_and_mark_text_in_range(&handler, none, &text, none)
	assert fixture.calls.last().op == .set_marked
	fixture.state.view.read_only = false
	fixture.calls.clear()
	replace_text_in_range(&handler, Utf16Range{ start: 100, end: 200 }, &text)
	assert fixture.calls.len == 4
	assert fixture.calls[0].op == .clear_marked && fixture.calls[1].op == .commit_text && fixture.calls[2].op == .invalidate_coordinates && fixture.calls[3].op == .telemetry_edit
	assert fixture.calls[3].text == 'terminal'
	assert bounds_for_range(&handler, Utf16Range{ start: 3, end: 90 })?.origin.x == 34
	fixture.state.view.marked_range = Utf16Range{ start: 2, end: 4 }
	assert marked_text_range(&handler)? == Utf16Range{ start: 2, end: 4 }
	assert !apple_press_and_hold_enabled(&handler) && character_index_for_point(&handler, Point{}) == none
	result := text_for_range(&handler, Utf16Range{}, none)
	assert result.values.len == 0
	unmark_text(&handler)
	assert fixture.calls.last().op == .clear_marked
}

fn test_paint_order_marked_empty_and_consumed_owners() {
	fixture_reset()
	run_paint()
	fixture_done('paint')
}

fn run_paint() {
	host := fixture_host()
	mut element := make_element(&host, true)
	fixture.state.terminal.cells = [
		IndexedCell{ point: GridPoint{}, cell: Cell{ character: `a`, bg: Color{ named: .red } } },
		index_cell(0, 1, `█`),
	]
	fixture.state.terminal.selection = GridRange{ start: GridPoint{}, end: GridPoint{ column: 1 } }
	fixture.state.window.secondary_modifier = true
	fixture.state.view.hovers = [RegisteredHover{ id: 9, tooltip: 'link' }]
	fixture.state.terminal.last_hovered_word = HoverWord{ id: 9, word_match: GridRange{} }
	mut layout := prepaint(mut element, Bounds{ size: Size{ width: 100, height: 50 } }, none, none)
	assert layout.block_below_cursor_element.len == 1 && layout.hyperlink_tooltip.len == 1
	fixture.state.view.marked_text = ['']
	fixture.calls.clear()
	paint(&element, Bounds{ size: Size{ width: 100, height: 50 } }, mut layout, none, none)
	assert layout.cursor.len == 0 && layout.hyperlink_tooltip.len == 0 && layout.block_below_cursor_element.len == 0
	assert command_count(.paint_cursor) == 0
	assert command_count(.paint_shaped) == 1
	assert command_index(.paint_quad) < command_index(.paint_highlight)
	assert command_index(.paint_highlight) < command_index(.paint_shaped)
	assert command_index(.paint_shaped) < command_index(.paint_element)
	assert command_count(.paint_element) == 2
	assert fixture.calls.last().op == .end_mask
	assert fixture.callbacks.len == 9 && fixture.handlers.len == 1
	fixture.callbacks.clear()
	fixture.handlers.clear()
	mut marked := prepaint(mut element, Bounds{ size: Size{ width: 100, height: 50 } }, none, none)
	fixture.state.view.marked_text = ['marked']
	fixture.fail_paint = true
	fixture.calls.clear()
	paint(&element, Bounds{ size: Size{ width: 100, height: 50 } }, mut marked, none, none)
	assert command_count(.paint_shaped) == 2 && command_count(.log_error) == 2
	assert command_count(.paint_cursor) == 0
	assert fixture.shapes.last().style.underline != none && fixture.shapes.last().cell_width == none
	fixture.callbacks.clear()
	fixture.handlers.clear()
}

fn escaped_layout() LayoutState {
	host := fixture_host()
	mut element := make_element(&host, true)
	return prepaint(mut element, Bounds{ size: Size{ width: 100, height: 50 } }, none, none)
}

fn escaped_scroll() Callback {
	host := fixture_host()
	element := make_element(&host, false)
	hitbox := fixture_native()
	register_mouse_listeners(&element, &hitbox, ContentMode{}, .terminal)
	result := fixture.callbacks[7].clone()
	fixture.callbacks.clear()
	return result
}

fn test_native_children_outlive_host_and_weak_targets_expire() {
	fixture_reset()
	run_escaped_layout()
	fixture_done('escaped layout parent lifetime')
	fixture_reset()
	run_expired_weak()
	fixture_done('expired weak callback')
}

fn run_escaped_layout() {
	layout := escaped_layout()
	assert layout.hitbox.id in fixture.live
	assert layout.cursor[0].text[0].owner.id in fixture.live
	assert layout.block_below_cursor_element[0].id in fixture.live
}

fn run_expired_weak() {
	callback := escaped_scroll()
	assert callback.host.owner.id in fixture.live
	upgraded := upgrade_native(&callback.weak_view[0])
	assert upgraded.values.len == 0
	fixture.calls.clear()
	dispatch_callback(&callback, MouseEvent{})
	assert fixture.calls.len == 0
}

fn scroll_for_external_view(view &Native) Callback {
	host := fixture_host()
	workspace := fixture_native()
	element := terminal_element_new(fixture_native(), clone_native(view), downgrade_native(&workspace), fixture_native(), true, true, Blocks{}, .standalone, clone_host(&host))
	hitbox := fixture_native()
	register_mouse_listeners(&element, &hitbox, ContentMode{}, .terminal)
	result := fixture.callbacks[7].clone()
	fixture.callbacks.clear()
	return result
}

fn test_weak_scroll_preserves_original_entity_identity() {
	fixture_reset()
	run_external_view()
	fixture_done('external view identity')
}

fn run_external_view() {
	mut external := Natives{ values: [fixture_native()] }
	callback := scroll_for_external_view(&external.values[0])
	fixture.calls.clear()
	dispatch_callback(&callback, MouseEvent{})
	assert command_count(.scroll_wheel) == 1
	external.values.clear()
	fixture.calls.clear()
	dispatch_callback(&callback, MouseEvent{})
	assert fixture.calls.len == 0
}
