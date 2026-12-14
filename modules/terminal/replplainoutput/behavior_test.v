// vtest vflags: -ownership
module replplainoutput

import sync.arc

struct Metrics {
mut:
	missing bool
	calls   int
}

fn (mut metrics Metrics) advance(style &TextStyle, font_pixels f32, ch rune) ?f32 {
	assert ch == `w` && style.normal_font_style && style.normal_white_space
	assert font_pixels == style.font_size_rem * 16
	metrics.calls++
	if metrics.missing { return none }
	return 8
}

fn release(_ u64) {}

struct NativeState {
mut:
	content     string
	writes      int
	paints      []int
	fail_layout bool
}

fn write(id u64, bytes &[]u8) ! {
	mut state := unsafe { &NativeState(voidptr(id)) }
	state.content += bytes.bytestr()
	state.writes++
}

fn content(id u64) !string {
	state := unsafe { &NativeState(voidptr(id)) }
	return state.content.clone()
}

fn paint_rect(id u64, origin Point, bounds &TerminalBounds) ! {
	mut state := unsafe { &NativeState(voidptr(id)) }
	assert origin == Point{4, 5}
	assert bounds.cell_width == 8 && bounds.line_height == 20
	state.paints << 1
}

fn paint_text(id u64, _ Point, _ &TerminalBounds) ! {
	mut state := unsafe { &NativeState(voidptr(id)) }
	state.paints << 2
}

fn paint_block(id u64, _ Point, _ &TerminalBounds) ! {
	mut state := unsafe { &NativeState(voidptr(id)) }
	state.paints << 3
}

fn layout(id u64, offset int, style &TextStyle, contrast f32) !Grid {
	state := unsafe { &NativeState(voidptr(id)) }
	if state.fail_layout { return error('layout failed') }
	assert offset == 0 && style.line_height_pixels == 20 && contrast == f32(1.5)
	return Grid{ rects: [paint_item(99, id, release, paint_rect)], text_runs: [paint_item(2, id, release, paint_text)], block_rects: [paint_item(4, id, release, paint_block)] }
}

fn terminal_api() TerminalApi {
	return TerminalApi{ write_output: write, get_content: content, layout_grid: layout }
}

fn test_sanitize_matches_rust_unicode_whitespace_and_trailing_rules() {
	assert sanitize_terminal_text('') == ''
	assert sanitize_terminal_text('\n\r\x00\t \n\u0085\u00a0\u2003\u3000\n') == ''
	assert sanitize_terminal_text(' one\t \r\n\n two\x00\r   \n') == ' one\n two\n'
	assert sanitize_terminal_text('a\u00a0\nb\u2003\n') == 'a\u00a0\nb\u2003\n'
	assert sanitize_terminal_text('\u200b\n') == '\u200b\n'
	assert sanitize_terminal_text('x\rY\x00z') == 'xYz\n'
}

fn test_style_and_geometry_preserve_optional_missing_advance() {
	settings := Settings{ font_family: 'Test', font_features: ['liga'], font_fallbacks: ['Fallback'], font_size_rem: f32(0.75), font_weight: 500, terminal_background: 3, terminal_foreground: 7, max_lines: 10, max_columns: 80 }
	window := Window{ line_height: 20 }
	style := text_style(&window, &settings)
	assert style.font_family == 'Test' && style.font_features == ['liga'] && style.font_fallbacks == ['Fallback']
	assert style.font_weight == 500 && style.background_color? == 3 && style.color == 7
	mut metrics := Metrics{}
	assert max_width_for_columns(0, &window, &settings, mut metrics) == none && metrics.calls == 0
	bounds := terminal_size(&window, &settings, mut metrics)
	assert bounds.cell_width == 8 && bounds.line_height == 20 && bounds.bounds.width == 640 && bounds.bounds.height == 200
	assert max_width_for_columns(12, &window, &settings, mut metrics)? == 96
	metrics.missing = true
	assert max_width_for_columns(12, &window, &settings, mut metrics)? == 0
	assert terminal_size(&window, &settings, mut metrics).bounds.width == 0
}

fn test_cached_readonly_buffer_is_shared_and_appends_raw_text() {
	mut state := NativeState{ content: ' first  \n\nsecond\r\n' }
	mut output := TerminalOutput{ terminal: terminal(u64(voidptr(&state)), release, terminal_api()) }
	assert output.full_text()! == ' first\nsecond\n'
	assert output.has_clipboard_content() && output.has_buffer_content()
	assert output.clipboard_content()!.text == ' first\nsecond\n'
	buffer := output.buffer_content()!
	same := output.buffer_content()!
	assert arc.ptr_eq(&buffer.state, &same.state)
	assert buffer.read_only() && buffer.language() == 'Plain Text'
	chunk := '\x1b[31mraw\n'
	output.append_text(&chunk)!
	assert state.writes == 1
	assert buffer.text() == ' first\nsecond\n\x1b[31mraw\n'
	assert same.text() == buffer.text()
	weak_buffer := buffer.state.downgrade()
	output.drop()
	if mut alive := weak_buffer.upgrade() {
		alive.drop()
	} else {
		assert false
	}
}

fn test_canvas_retains_terminal_resources_and_paints_in_source_order() {
	mut state := NativeState{}
	mut output := TerminalOutput{ terminal: terminal(u64(voidptr(&state)), release, terminal_api()) }
	terminal_weak := output.terminal.native.downgrade()
	mut metrics := Metrics{}
	window := Window{ line_height: 20 }
	settings := Settings{ minimum_contrast: f32(1.5) }
	{
		canvas := output.render(&window, &settings, mut metrics)!
		paint_weak := canvas.grid.text_runs[0].native.downgrade()
		assert canvas.height == 100
		output.drop()
		canvas.paint(Bounds{ origin: Point{4, 5}, width: 100, height: 100 })!
		assert state.paints == [1, 2, 3]
		if mut alive := terminal_weak.upgrade() {
			alive.drop()
		} else {
			assert false
		}
		if mut alive := paint_weak.upgrade() {
			alive.drop()
		} else {
			assert false
		}
	}
	assert terminal_weak.upgrade() == none
}

fn test_layout_error_releases_temporary_terminal_owner() {
	mut state := NativeState{ fail_layout: true }
	mut output := TerminalOutput{ terminal: terminal(u64(voidptr(&state)), release, terminal_api()) }
	weak := output.terminal.native.downgrade()
	mut metrics := Metrics{}
	output.render(&Window{}, &Settings{}, mut metrics) or { assert err.msg() == 'layout failed' }
	output.drop()
	assert weak.upgrade() == none
}

fn noop_write(_ u64, _ &[]u8) ! {}

fn empty_content(_ u64) !string { return ''.to_owned() }

fn empty_grid(_ u64, _ int, _ &TextStyle, _ f32) !Grid { return Grid{} }

fn factory(config &DisplayConfiguration) !Terminal {
	assert config.display_only && config.history == 0 && config.local_path_style && config.alternate_scroll
	assert config.cursor_shape == 'beam' && config.bounds.bounds.width == 640
	return terminal(0, release, TerminalApi{ write_output: noop_write, get_content: empty_content, layout_grid: empty_grid })
}

fn test_new_from_empty_grid_and_unavailable_factory() {
	mut metrics := Metrics{}
	window := Window{ line_height: 20 }
	settings := Settings{ cursor_shape: 'beam', alternate_scroll: true, max_columns: 80 }
	text := 'initial'
	output := from_text(&text, &window, &settings, mut metrics, factory)!
	canvas := output.render(&window, &settings, mut metrics)!
	assert canvas.height == 20
	new(&window, &settings, mut metrics, unavailable_factory) or {
		assert err.msg().contains('unavailable')
		return
	}
	assert false
}
