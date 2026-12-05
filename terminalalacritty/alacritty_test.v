module terminalalacritty

import sync.arc

struct TestState {
mut:
	messages []PtyMessage
	errors   []string
	debug    []string
	updates  int
	events   []PtyEvent
	texts    []string
	resets   []ResetRecord
}

struct ResetRecord {
	start ?int
	end   ?int
}

struct TestShared {
mut:
	state shared TestState
}

fn make_log() arc.Arc[TestShared] { return arc.new(TestShared{}) }

fn no_release(_ u64) {}

fn make_handle(id u64) NativeHandle { return native_handle(id, no_release) }

fn native_link(id string, uri string) AlacHyperlink {
	return AlacHyperlink{ data: arc.new(AlacHyperlinkData{ id: id, uri: uri }) }
}

fn native_link_create(id ?string, uri string) AlacHyperlink {
	return native_link(id or { 'generated' }, uri)
}

fn make_row(text string, width int) Row {
	mut cells := []AlacCell{}
	for character in text.runes() { cells << AlacCell{ c: character } }
	for cells.len < width { cells << AlacCell{} }
	return Row{ cells: cells }
}

fn make_term(lines []string, topmost int, visible int, width int) Term {
	mut rows := []Row{}
	for line in lines { rows << make_row(line, width) }
	return Term{ grid: Grid{ rows: rows, topmost: topmost, columns: width, screen_lines: visible, total_lines: u64(lines.len), cursor: AlacPoint{} }, history_size: u64(-topmost) }
}

fn clear_row(row &Row) bool {
	for cell in row.cells { if cell.c != ` ` || cell.flags != 0 { return false } }
	return true
}

fn select_new(kind AlacSelectionType, point AlacPoint, side AlacDirection) AlacSelection {
	return AlacSelection{ ty: kind, start: AlacSelectionEndpoint{ point: point, side: side }, end: AlacSelectionEndpoint{ point: point, side: side } }
}

fn select_update(mut selection AlacSelection, point AlacPoint, side AlacDirection) {
	selection.end = AlacSelectionEndpoint{ point: point, side: side }
}

fn reject_event(_ PtyEvent) ! { return error('receiver closed') }

fn empty_event(_ PtyEvent) ! {}

fn config_defaults() TermConfig {
	return TermConfig{ scrolling_history: 55, osc52: .only_copy, semantic_escape_chars: 'default' }
}

fn escapes() string { return ' /\t' }

fn test_process_ids_and_window_dimensions_preserve_platform_paths() {
	pty := Pty{ native: make_handle(1), raw_fd: 8, child_id: 13, watcher_handle: 0x1_0000_0005, watcher_pid: none }
	assert process_id_from_unix_pty(&pty) == ProcessIdGetter{ descriptor: 8, child_id: 13 }
	api := NativeApi{ process_id: fn (handle u64) u32 {
		assert handle == 0x1_0000_0005
		return 42
	} }
	assert process_id_from_windows_pty(&pty, &api) == ProcessIdGetter{ descriptor: 5, child_id: 42 }
	known := Pty{ native: make_handle(2), watcher_handle: 9, watcher_pid: u32(77) }
	assert process_id_from_windows_pty(&known, &NativeApi{}).child_id == 77
	bounds := TerminalBounds{ line_count: 65537, column_count: 90, cell_width: 8.9, line_height: 17.8 }
	assert window_size_from_terminal_bounds(bounds) == WindowSize{ num_lines: 1, num_cols: 90, cell_width: 8, cell_height: 17 }
	assert bounds.total_lines() == 65537 && bounds.screen_lines() == 65537 && bounds.columns() == 90
	assert float_dimension(-1) == 0 && float_dimension(999999) == 65535
}

fn test_pty_sender_owns_input_and_reports_resize_shutdown_errors() {
	log := make_log()
	log_1 := log.clone()
	log_2 := log.clone()
	log_3 := log.clone()
	log_4 := log.clone()
	api := NativeApi{
		notify_input: fn [log_1] (notifier &NativeHandle, input []u8) {
			assert notifier.id() == 11
			state := log_1.get()
			lock state.state {
				state.state.messages << PtyMessage{ kind: .input, bytes: input }
			}
		}
		send_message: fn [log_2] (notifier &NativeHandle, message PtyMessage) ! {
			assert notifier.id() == 11
			record_message(log_2.clone(), message)
			return error('closed')
		}
		log_error:    fn [log_3] (message string) {
			state := log_3.get()
			lock state.state {
				state.state.errors << message
			}
		}
		log_debug:    fn [log_4] (message string) {
			state := log_4.get()
			lock state.state {
				state.state.debug << message
			}
		}
	}
	sender := PtySender{ notifier: make_handle(11), api: api }
	sender.notify('abc'.bytes())
	sender.resize(TerminalBounds{ line_count: 24, column_count: 80 })
	sender.shutdown()
	state := log.get()
	rlock state.state {
		assert state.state.messages.len == 3
		assert state.state.messages[0].bytes.bytestr() == 'abc'
		assert state.state.messages[1].window_size.num_cols == 80
		assert state.state.messages[2].kind == .shutdown
		assert state.state.errors == ['failed to resize alacritty pty: closed']
		assert state.state.debug == ['failed to shut down alacritty pty loop: closed']
	}
}

fn record_message(log arc.Arc[TestShared], message PtyMessage) {
	state := log.get()
	lock state.state {
		state.state.messages << message
	}
}

fn test_configs_disable_only_display_clipboard_and_keep_native_defaults() {
	api := NativeApi{ config_defaults: config_defaults, semantic_escape_chars: escapes }
	display := display_only_term_config(1000, .hollow, &api)
	assert display.osc52 == .disabled && display.scrolling_history == 1000
	assert display.default_cursor_style == CursorStyle{ shape: .hollow_block, blinking: false }
	assert display.semantic_escape_chars == ' /\t─'
	mut pty := pty_term_config(12, .bar, &api)
	assert pty.osc52 == .only_copy && pty.default_cursor_style.shape == .beam
	set_default_cursor_style(mut pty, .underline)
	assert pty.default_cursor_style == CursorStyle{ shape: .underline, blinking: false }
	assert alacritty_cursor_shape(.block) == .block
	assert terminal_cursor_shape_from_alacritty(.hidden) == .hidden
	assert terminal_cursor_shape_from_alacritty(.hollow_block) == .hollow_block
}

fn test_term_creation_config_update_and_shared_lock_clone() {
	api := NativeApi{
		term_new:               fn (config TermConfig, bounds TerminalBounds, listener ZedListener) Term {
			assert config.scrolling_history == 9 && bounds.line_count == 3 && listener.generation == 84
			listener.send_event(AlacEvent{ kind: .wakeup })
			return Term{ mode: alac_mode_alternate_scroll }
		}
		unset_alternate_scroll: fn (mut term Term) { term.mode &= ~alac_mode_alternate_scroll }
		set_options:            fn (mut term Term, config TermConfig) {
			term.cursor_style = config.default_cursor_style
		}
	}
	terminal := new_term(&TermConfig{ scrolling_history: 9 }, TerminalBounds{ line_count: 3 }, EventSender{ send: empty_event }, .off, 84, &api)
	clone := terminal.clone()
	apply_config(&terminal, &TermConfig{ default_cursor_style: CursorStyle{ shape: .beam, blinking: true } }, &api)
	state := clone.state.get()
	rlock state.value {
		assert state.value.mode == 0
		assert state.value.cursor_style.blinking && state.value.cursor_style.shape == .beam
	}
}

fn test_pty_options_open_and_signal_mask_own_their_inputs() {
	options := pty_options([Shell{ program: 'bash', args: ['-l'] }], '/project', [
		EnvironmentVariable{ key: 'A', value: 'one' },
		EnvironmentVariable{ key: 'A', value: 'two' },
	], [make_handle(8)], true)
	assert options.drain_on_exit && options.escape_args && options.env['A'] == 'two'
	assert options.shell[0].args == ['-l'] && options.child_signal_mask[0].id() == 8
	api := NativeApi{
		open_pty:    fn (options &PtyOptions, size WindowSize, id u64) !Pty {
			assert options.working_directory or { '' } == '/project'
			assert size.num_cols == 80 && id == 72
			return Pty{ native: make_handle(1), raw_fd: 4, child_id: 12 }
		}
		signal_mask: fn () !NativeHandle { return make_handle(91) }
	}
	pty := open_pty(&options, TerminalBounds{ column_count: 80 }, 72, &api) or { panic(err) }
	assert pty.child_id == 12
	mask := current_child_signal_mask(&api) or { panic(err) }
	assert mask.id() == 91
}

fn loop_create(term TermLock, listener ZedListener, pty Pty, drain bool, test bool) !EventLoop {
	consume_loop_inputs(term, listener, pty, drain, test)
	return EventLoop{ native: make_handle(25) }
}

fn consume_loop_inputs(term TermLock, listener ZedListener, pty Pty, drain bool, test bool) {
	assert term.state.get().value.mode == 0
	assert listener.generation == 0 && pty.child_id == 16 && drain && !test
}

fn loop_channel(value &EventLoop) NativeHandle {
	assert value.native.id() == 25
	return make_handle(26)
}

fn spawn_loop(value EventLoop) {
	assert value.native.id() == 25
}

fn test_event_loop_transfers_term_and_pty_and_adds_error_context() {
	term := TermLock{ state: arc.new(TermState{}) }
	sender := spawn_event_loop(term, EventSender{ send: empty_event }, Pty{ native: make_handle(3), child_id: 16 }, true, NativeApi{ new_event_loop: loop_create, event_loop_channel: loop_channel, event_loop_spawn: spawn_loop }) or { panic(err) }
	assert sender.notifier.id() == 26
	failure := NativeApi{ new_event_loop: fn (term TermLock, listener ZedListener, pty Pty, drain bool, test bool) !EventLoop {
		consume_loop_inputs(term, listener, pty, drain, test)
		return error('poller unavailable')
	} }
	result := spawn_event_loop(TermLock{ state: arc.new(TermState{}) }, EventSender{ send: empty_event }, Pty{ native: make_handle(4), child_id: 16 }, true, failure) or {
		assert err.msg() == 'failed to create event loop: poller unavailable'
		return
	}
	assert result.notifier.id() == 0
}

fn test_parser_and_terminal_operation_forwarding() {
	mut term := Term{ grid: Grid{ display_offset: 5, cursor: AlacPoint{ line: -2 } }, history_size: 7, cursor_style: CursorStyle{ blinking: true }, colors: {
		3: Rgb{ r: 9, g: 8, b: 7 }
	} }
	api := NativeApi{
		parser_new:      fn () NativeHandle { return make_handle(4) }
		parser_advance:  fn (parser &NativeHandle, mut term Term, bytes &[]u8) {
			assert parser.id() == 4
			assert bytes.bytestr() == 'data'
			term.grid.cursor = AlacPoint{ line: 4, column: 2 }
		}
		resize:          fn (mut term Term, bounds TerminalBounds) {
			term.grid.screen_lines = int(bounds.line_count)
			term.grid.columns = int(bounds.column_count)
		}
		scroll_display:  fn (mut term Term, scroll AlacScroll) {
			assert scroll.kind == .delta
			term.grid.display_offset = u64(scroll.delta)
		}
		scroll_to_point: fn (mut term Term, point AlacPoint) { term.grid.cursor = point }
		vi_goto_point:   fn (mut term Term, point AlacPoint) { term.vi_mode_cursor = point }
		toggle_vi_mode:  fn (mut term Term) { term.mode ^= alac_mode_vi }
		vi_motion:       fn (mut term Term, motion AlacViMotion) {
			assert motion == .word_right_end
			term.vi_mode_cursor = AlacPoint{ line: 8, column: 9 }
		}
	}
	assert display_offset(&term) == 5 && history_size(&term) == 7 && cursor_line(&term) == -2 && cursor_blinking(&term)
	assert palette_color(&term, 3) or { Rgb{} } == Rgb{ r: 9, g: 8, b: 7 }
	assert palette_color(&term, 99) == none
	mut parser := new_output_parser(api.clone())
	data := 'data'.bytes()
	parser.advance(mut term, &data)
	assert term.grid.cursor == AlacPoint{ line: 4, column: 2 }
	resize(mut term, TerminalBounds{ line_count: 20, column_count: 90 }, &api)
	scroll_display(mut term, Scroll{ kind: .delta, delta: 6 }, &api)
	scroll_to_point(mut term, Point{ line: 3, column: 4 }, &api)
	vi_goto_point(mut term, Point{ line: 5, column: 6 }, &api)
	toggle_vi_mode(mut term, &api)
	vi_motion(mut term, .word_right_end, &api)
	assert term.grid.screen_lines == 20 && term.grid.columns == 90 && term.grid.display_offset == 6
	assert term.grid.cursor == AlacPoint{ line: 3, column: 4 } && term.vi_mode_cursor == AlacPoint{ line: 8, column: 9 }
	assert term.mode == alac_mode_vi
}

fn test_selection_preserves_noop_endpoints_and_updates_sides() {
	log := make_log()
	log_1 := log.clone()
	api := NativeApi{ selection_new: select_new, selection_update: fn [log_1] (mut selection AlacSelection, point AlacPoint, side AlacDirection) {
		select_update(mut selection, point, side)
		state := log_1.get()
		lock state.state {
			state.state.updates++
		}
	} }
	endpoint := SelectionEndpoint{ point: Point{ line: -1, column: 3 }, side: .left }
	selection := Selection{ ty: .semantic, start: endpoint, end: endpoint }
	native := selection.to_alacritty(&api)
	assert native.start.point == AlacPoint{ line: -1, column: 3 } && native.ty == .semantic
	state := log.get()
	rlock state.state {
		assert state.state.updates == 0
	}
	changed := Selection{ ty: .lines, start: endpoint, end: SelectionEndpoint{ point: endpoint.point, side: .right } }.to_alacritty(&api)
	assert changed.end.side == .right
	mut term := Term{}
	assert !update_selection(mut term, Point{}, .left, &api)
	assert update_selection_to_vi_cursor(mut term, &api) == none
	selections := [selection]
	set_selection(mut term, &selections, &api)
	assert update_selection(mut term, Point{ line: 2, column: 4 }, .right, &api)
	term.vi_mode_cursor = AlacPoint{ line: 5, column: 7 }
	assert update_selection_to_vi_cursor(mut term, &api) or { Point{} } == Point{ line: 5, column: 7 }
	assert term.selection[0].end.side == .right
	empty := []Selection{}
	set_selection(mut term, &empty, &api)
	assert term.selection.len == 0
}

fn test_event_payloads_size_callback_and_generation() {
	for kind in [EventKind.mouse_cursor_dirty, .reset_title, .cursor_blinking_change, .wakeup,
		.bell, .exit] {
		assert event_from_alacritty(AlacEvent{ kind: kind }).kind == kind
	}
	for kind in [EventKind.title, .clipboard_store, .pty_write] {
		event := event_from_alacritty(AlacEvent{ kind: kind, text: 'payload', clipboard_type: 44 })
		assert event.kind == kind && event.text == 'payload'
	}
	clipboard := event_from_alacritty(AlacEvent{ kind: .clipboard_load, clipboard_format: [ClipboardFormat{ format: fn (text string) string {
		return '[' + text + ']'
	} }] })
	assert clipboard.clipboard_format[0].format('copy') == '[copy]'
	color := event_from_alacritty(AlacEvent{ kind: .color_request, index: 7, color_format: [ColorFormat{ format: fn (rgb Rgb) string {
		return '${rgb.r}/${rgb.g}/${rgb.b}'
	} }] })
	assert color.index == 7 && color.color_format[0].format(Rgb{ r: 1, g: 2, b: 3 }) == '1/2/3'
	sized := event_from_alacritty(AlacEvent{ kind: .text_area_size_request, size_format: [AlacSizeFormat{ format: fn (size WindowSize) string {
		return '${size.num_lines}x${size.num_cols}:${size.cell_width}'
	} }] })
	assert sized.size_format[0].get().format(TerminalBounds{ line_count: 20, column_count: 90, cell_width: 7.9 }) == '20x90:7'
	exited := event_from_alacritty(AlacEvent{ kind: .child_exit, status: ExitStatus{ code: 31 } })
	assert exited.status.code or { 0 } == 31
	log := make_log()
	log_1 := log.clone()
	listener := ZedListener{ generation: 87, sender: EventSender{ send: fn [log_1] (event PtyEvent) ! {
		store_event(log_1.clone(), event)
	} } }
	listener.send_event(AlacEvent{ kind: .bell })
	state := log.get()
	rlock state.state {
		assert state.state.events.len == 1 && state.state.events[0].generation == 87 && state.state.events[0].event.kind == .bell
	}
	ZedListener{ sender: EventSender{ send: reject_event } }.send_event(AlacEvent{ kind: .title, text: 'ignored error' })
}

fn store_event(log arc.Arc[TestShared], event PtyEvent) {
	state := log.get()
	lock state.state {
		state.state.events << event
	}
}

fn native_hyperlink_round_trip() arc.Weak[AlacHyperlinkData] {
	native := native_link('id', 'https://example.test')
	weak := native.data.downgrade()
	owner := terminal_hyperlink_from_alacritty(native)
	assert owner.kind == .native
	id := owner.id() or { panic('missing id') }
	assert *id.value() == 'id'
	uri := owner.uri()
	assert *uri.value() == 'https://example.test'
	clone := owner.clone()
	converted := hyperlink_into_alacritty(clone, &NativeApi{})
	assert converted.data.get().id == 'id'
	return weak
}

fn test_hyperlink_round_trip_preserves_shared_native_storage_and_owned_optional_id() {
	weak := native_hyperlink_round_trip()
	assert weak.upgrade() == none
	link := new_hyperlink(none, 'owned-uri')
	assert link.id() == none
	native := hyperlink_into_alacritty(link, &NativeApi{ hyperlink_new: native_link_create })
	assert native.data.get().id == 'generated' && native.data.get().uri == 'owned-uri'
	explicit := new_hyperlink('key', 'value')
	id := explicit.id() or { panic('missing owned id') }
	assert *id.value() == 'key'
	copy := explicit.clone()
	uri := copy.uri()
	assert *uri.value() == 'value'
}

fn cell_extra_clone() arc.Weak[CellExtra] {
	extra := arc.new(CellExtra{ zerowidth_present: true, zerowidth: [rune(0x301)], hyperlinks: [native_link('cell', 'link')] })
	weak := extra.downgrade()
	native := AlacCell{ c: `é`, fg: Color{ kind: .indexed, index: 3 }, bg: Color{ kind: .rgb, rgb: Rgb{ r: 8 } }, extra: [extra], flags: cell_bold | cell_italic | cell_undercurl | cell_inverse | cell_dim | cell_strikeout | cell_wide_char_spacer }
	cell := terminal_cell_from_alacritty(&native)
	assert native.extra[0].get() == cell.cell.extra[0].get()
	assert cell.character() == `é` && cell.foreground().index == 3 && cell.background().rgb.r == 8
	view := cell.zerowidth() or { panic('missing combining marks') }
	assert *view.values() == [rune(0x301)]
	assert cell.hyperlink() or { panic('missing link') }.kind == .native
	assert cell.is_inverse() && cell.is_wide_char_spacer() && cell.is_dim() && cell.has_underline() && cell.has_undercurl() && cell.has_strikeout() && cell.is_bold() && cell.is_italic() && cell.has_visible_style_modifier()
	return weak
}

fn test_cell_clones_share_extra_storage_and_style_masks() {
	weak := cell_extra_clone()
	assert weak.upgrade() == none
	plain := Cell{}
	assert plain.zerowidth() == none && plain.hyperlink() == none && !plain.has_visible_style_modifier()
	for flag in [cell_underline, cell_double_underline, cell_dotted_underline, cell_dashed_underline] {
		cell := Cell{ cell: AlacCell{ flags: flag } }
		assert cell.has_underline() && !cell.has_undercurl() && cell.has_visible_style_modifier()
	}
	styled := Cell{ cell: AlacCell{ flags: cell_bold | cell_italic | cell_dim } }
	assert !styled.has_visible_style_modifier()
}

fn extract_rendered_cell(extra arc.Arc[CellExtra]) IndexedCell {
	term := Term{ rendering: RenderableContent{ cells: [AlacIndexedCell{ point: AlacPoint{ line: -2, column: 3 }, cell: AlacCell{ c: `X`, extra: [extra] } }] } }
	mut cells := renderable_cells(&term)
	low, high := cells.size_hint()
	assert low == 1 && high or { 0 } == 1
	cell := cells.next() or { panic('missing renderable') }
	assert cells.next() == none
	remaining, maximum := cells.size_hint()
	assert remaining == 0 && maximum or { -1 } == 0
	return cell
}

fn consume_cell(cell IndexedCell) {
	assert cell.cell.character() == `X` && cell.point == Point{ line: -2, column: 3 }
}

fn test_render_iterator_returns_owned_cells_and_releases_them() {
	extra := arc.new(CellExtra{ zerowidth_present: true, zerowidth: [rune(0x302)] })
	weak := extra.downgrade()
	cell := extract_rendered_cell(extra)
	assert cell.cell.zerowidth() or { panic('missing') }.values().len == 1
	consume_cell(cell)
	assert weak.upgrade() == none
}

fn test_modes_and_point_range_conversions_preserve_known_flags() {
	all := u64(1) << 17 - 1
	assert terminal_modes_from_alacritty(all | (u64(1) << 63)) == all
	assert terminal_modes_from_alacritty(alac_mode_app_cursor | alac_mode_bracketed_paste | alac_mode_alt_screen | alac_mode_mouse_drag | alac_mode_sgr_mouse | alac_mode_vi) == mode_app_cursor | mode_bracketed_paste | mode_alt_screen | mode_mouse_drag | mode_sgr_mouse | mode_vi
	assert terminal_modes_from_alacritty(0) == 0
	point := Point{ line: -9, column: 6 }
	assert terminal_point_from_alacritty(point.to_alacritty()) == point
	range := terminal_selection_range_from_alacritty(AlacSelectionRange{ start: AlacPoint{ line: -2, column: 3 }, end: AlacPoint{ line: 4, column: 8 }, is_block: true })
	assert range == SelectionRange{ start: Point{ line: -2, column: 3 }, end: Point{ line: 4, column: 8 }, is_block: true }
	assert cursor_from_alacritty(RenderableCursor{ shape: .beam, point: AlacPoint{ line: 3, column: 9 } }) == Cursor{ shape: .bar, point: Point{ line: 3, column: 9 } }
	for motion in [ViMotion.up, .down, .left, .right, .first, .last, .first_occupied, .high, .middle,
		.low, .word_left, .word_right, .word_right_end, .bracket, .paragraph_up, .paragraph_down] {
		assert int(motion.to_alacritty()) == int(motion)
	}
	for kind in [ScrollKind.delta, .page_up, .page_down, .top, .bottom] {
		converted := Scroll{ kind: kind, delta: 5 }.to_alacritty()
		assert int(converted.kind) == int(kind)
		assert converted.delta == if kind == .delta { 5 } else { 0 }
	}
}

fn test_used_lines_respects_cursor_history_and_alternate_screen() {
	api := NativeApi{ row_is_clear: clear_row }
	mut term := make_term(['old', 'one', '', 'tail', ''], -1, 4, 5)
	term.grid.cursor = AlacPoint{ line: 0, column: 1 }
	assert used_lines(&term, &api) == 4
	term.grid.rows[3] = make_row('', 5)
	assert used_lines(&term, &api) == 2
	term.grid.cursor = AlacPoint{ line: -2 }
	assert used_lines(&term, &api) == 2
	term.grid.cursor = AlacPoint{ line: 3 }
	assert used_lines(&term, &api) == 5
	term.mode = alac_mode_alt_screen
	assert used_lines(&term, &api) == 5
}

fn test_clear_saved_screen_preserves_cursor_row_and_resets_surroundings() {
	log := make_log()
	log_1 := log.clone()
	api := NativeApi{
		clear_saved_screen: fn (mut term Term) { term.history_size = 0 }
		reset_region:       fn [log_1] (mut grid Grid, start ?int, end ?int) {
			state := log_1.get()
			lock state.state {
				state.state.resets << ResetRecord{ start: start, end: end }
			}
			a := start or { 0 }
			b := end or { grid.screen_lines }
			for line in a .. b { grid.rows[grid_index(&grid, line)] = make_row('', grid.columns) }
		}
		truncate_grid:      fn (mut grid Grid) { grid.total_lines = 1 }
	}
	mut term := make_term(['first', 'saved', 'after'], 0, 3, 5)
	term.grid.cursor = AlacPoint{ line: 1, column: 3 }
	clear_saved_screen(mut term, &api)
	assert row_to_string(&term.grid.rows[0]) == 'saved'
	assert row_to_string(&term.grid.rows[1]) == '     ' && row_to_string(&term.grid.rows[2]) == '     '
	assert term.grid.cursor == AlacPoint{ line: 0, column: 3 }
	state := log.get()
	rlock state.state {
		assert state.state.resets.len == 2
		assert state.state.resets[0].start == none && state.state.resets[0].end or { -1 } == 1
		assert state.state.resets[1].start or { -1 } == 1 && state.state.resets[1].end == none
	}
	shrink_to_used(mut term, &api)
	assert term.grid.total_lines == 1
	mut single := make_term(['only'], 0, 1, 4)
	single.grid.cursor = AlacPoint{ column: 2 }
	clear_saved_screen(mut single, &api)
	rlock state.state {
		assert state.state.resets.len == 3
	}
}

fn test_hovered_match_reuse_shift_and_checked_differences() {
	previous := Content{ columns: 80, screen_lines: 24, total_lines: 100, display_offset: 20, last_hovered_word: [HoveredWord{ word: 'path', word_match: Range{ start: Point{ line: -2, column: 4 }, end: Point{ line: -1, column: 7 } } }] }
	mut grid := Grid{ columns: 80, screen_lines: 24, total_lines: 100, display_offset: 20 }
	reused, unchanged := adjusted_last_hovered_word(&grid, &previous)
	assert unchanged == .unchanged && reused[0].word_match == previous.last_hovered_word[0].word_match
	grid.total_lines = 103
	grid.display_offset = 23
	shifted, change := adjusted_last_hovered_word(&grid, &previous)
	assert change == .unchanged && shifted[0].word == 'path' && shifted[0].word_match.start == Point{ line: -5, column: 4 }
	grid.display_offset = 22
	missing, changed := adjusted_last_hovered_word(&grid, &previous)
	assert missing.len == 0 && changed == .changed
	grid.display_offset = 23
	grid.columns = 81
	resized, size_change := adjusted_last_hovered_word(&grid, &previous)
	assert resized.len == 0 && size_change == .changed
	grid.total_lines = 0xffff_ffff_ffff_ffff
	overflow, overflow_change := adjusted_last_hovered_word(&grid, &previous)
	assert overflow.len == 0 && overflow_change == .unchanged
	assert checked_signed_diff(4, 9) or { 0 } == -5
	assert checked_signed_diff(0, u64(0x8000_0000_0000_0000)) or { 0 } == i64(-9223372036854775807) - 1
	assert checked_signed_diff(0, u64(0x8000_0000_0000_0001)) == none
}

fn test_content_snapshot_selection_bottom_occupancy_and_preserved_bounds() {
	api := NativeApi{ selection_text: fn (_ &Term) ?string { return 'selected' } }
	mut term := make_term(['abcd', '    ', '   Z'], 0, 3, 4)
	term.rendering = RenderableContent{ mode: alac_mode_vi, selection: [AlacSelectionRange{ start: AlacPoint{}, end: AlacPoint{ line: 1, column: 2 }, is_block: true }], cursor: RenderableCursor{ shape: .beam, point: AlacPoint{ line: 0, column: 1 } }, cells: [
		AlacIndexedCell{ point: AlacPoint{ line: 0, column: 0 }, cell: AlacCell{ c: `a` } },
		AlacIndexedCell{ point: AlacPoint{ line: 2, column: 3 }, cell: AlacCell{ c: `Z` } },
	] }
	previous := Content{ columns: 4, screen_lines: 3, total_lines: 3, terminal_bounds: TerminalBounds{ line_count: 99 } }
	snapshot := make_content(&term, &previous, &api)
	assert snapshot.cells.len == 2 && snapshot.mode == mode_vi && snapshot.cursor_char == `b`
	assert snapshot.selection_text or { '' } == 'selected' && snapshot.selection[0].is_block
	assert snapshot.bottom_row_occupied && snapshot.scrolled_to_bottom && snapshot.scrolled_to_top
	assert snapshot.terminal_bounds.line_count == 99 && snapshot.grid_lines_change == .unchanged
	term.rendering.selection = []AlacSelectionRange{}
	term.rendering.cells = [AlacIndexedCell{ point: AlacPoint{ line: 2, column: 3 }, cell: AlacCell{ c: ` `, flags: cell_inverse } }]
	blank := make_content(&term, &previous, &NativeApi{})
	assert !blank.bottom_row_occupied && blank.selection_text == none
	term.rendering.cursor = RenderableCursor{ point: AlacPoint{ line: 2, column: 0 } }
	cursor_bottom := make_content(&term, &previous, &NativeApi{})
	assert cursor_bottom.bottom_row_occupied
}

fn test_logical_lines_combine_wraps_trim_unicode_and_skip_empty_rows() {
	mut term := make_term(['old  ', 'hello', 'world', '     ', 'tail\u00a0'], -2, 3, 5)
	term.grid.rows[1].cells[4] = AlacCell{ c: `o`, flags: cell_wrapline }
	assert find_logical_line_start(&term.grid, 0, -2) == -1
	start, text := logical_line_for_row(&term.grid, 0, -2)
	assert start == -1 && text == 'helloworld'
	assert last_non_empty_lines(&term, 2) == ['helloworld', 'tail']
	assert last_non_empty_lines(&term, 8) == ['old', 'helloworld', 'tail']
	assert last_non_empty_lines(&term, 0).len == 0
	assert process_line('  keep\u2003\u202f') or { '' } == '  keep'
	assert process_line('\t\r\n\u3000') == none
	assert full_content_range(&term) == Range{ start: Point{ line: -2, column: 0 }, end: Point{ line: 2, column: 4 } }
	assert total_lines(&term) == 5 && screen_lines(&term) == 3
	api := NativeApi{ bounds_to_string: fn (_ &Term, start AlacPoint, end AlacPoint) string {
		assert start == AlacPoint{ line: -2, column: 0 } && end == AlacPoint{ line: 2, column: 4 }
		return 'native text'
	} }
	assert content_text(&term, &api) == 'native text'
}

fn test_vi_scroll_uses_page_delta_and_grid_extremes() {
	api := NativeApi{ vi_scroll: fn (_ &Term, cursor AlacPoint, delta int) AlacPoint {
		return AlacPoint{ line: cursor.line - delta, column: cursor.column }
	} }
	mut term := make_term(['a', 'b', 'c', 'd', 'e'], -2, 3, 1)
	term.vi_mode_cursor = AlacPoint{ line: 1, column: 7 }
	update_vi_cursor_for_scroll(mut term, Scroll{ kind: .delta, delta: 2 }, &api)
	assert term.vi_mode_cursor.line == -1
	update_vi_cursor_for_scroll(mut term, Scroll{ kind: .page_up }, &api)
	assert term.vi_mode_cursor.line == -4
	update_vi_cursor_for_scroll(mut term, Scroll{ kind: .page_down }, &api)
	assert term.vi_mode_cursor.line == -1
	update_vi_cursor_for_scroll(mut term, Scroll{ kind: .top }, &api)
	assert term.vi_mode_cursor == AlacPoint{ line: -2, column: 0 }
	update_vi_cursor_for_scroll(mut term, Scroll{ kind: .bottom }, &api)
	assert term.vi_mode_cursor == AlacPoint{ line: 2, column: 0 }
}

fn test_hyperlink_lookup_clamps_before_delegating() {
	api := NativeApi{
		grid_clamp:           fn (_ &Term, point AlacPoint) AlacPoint {
			assert point == AlacPoint{ line: -999, column: 99 }
			return AlacPoint{ line: -2, column: 3 }
		}
		find_from_grid_point: fn (_ &Term, point AlacPoint, mut regex RegexSearches, style PathStyle) ?HyperlinkMatch {
			assert point == AlacPoint{ line: -2, column: 3 } && regex.native.id() == 47 && style == .windows
			return HyperlinkMatch{ range: Range{ start: Point{ line: -2, column: 3 }, end: Point{ line: -2, column: 8 } }, hyperlink: new_hyperlink(none, 'file') }
		}
	}
	mut searches := RegexSearches{ native: make_handle(47) }
	found := find_from_terminal_point(&Term{}, Point{ line: -999, column: 99 }, mut searches, .windows, &api) or { panic('missing') }
	assert found.range.end.column == 8
}

fn test_task_summary_calls_newline_and_resets_columns_for_each_line() {
	log := make_log()
	log_1 := log.clone()
	log_2 := log.clone()
	api := NativeApi{
		newline: fn [log_1] (mut term Term) {
			state := log_1.get()
			lock state.state {
				state.state.texts << 'newline'
			}
			term.grid.cursor = AlacPoint{ line: term.grid.cursor.line, column: 88 }
		}
		input:   fn [log_2] (mut term Term, character rune) {
			state := log_2.get()
			lock state.state {
				state.state.texts << '${term.grid.cursor.column}:${character.str()}'
			}
			term.grid.cursor = AlacPoint{ line: term.grid.cursor.line, column: term.grid.cursor.column + 1 }
		}
	}
	mut term := Term{ grid: Grid{ cursor: AlacPoint{ line: 4, column: 9 } } }
	lines := ['éX', '', 'last']
	append_text_to_term(mut term, &lines, &api)
	state := log.get()
	rlock state.state {
		assert state.state.texts == ['newline', '0:é', '1:X', 'newline', 'newline', '0:l', '1:a',
			'2:s', '3:t', 'newline']
	}
	assert term.grid.cursor == AlacPoint{ line: 4, column: 0 }
}

fn consume_searcher(term &Term, searcher Search, api &NativeApi) []Range {
	return search_matches(term, searcher, api)
}

fn test_regex_compile_errors_and_full_grid_search_boundary_ownership() {
	count := arc.new_atomic(0)
	factory_count := count.clone()
	api := NativeApi{
		search_new:    fn [factory_count] (query string) !NativeHandle {
			if query == '[' { return error('invalid regex') }
			release_count := factory_count.clone()
			return native_handle(74, fn [release_count] (id u64) {
				assert id == 74
				release_count.add(1)
			})
		}
		regex_matches: fn (_ &Term, mut regex AlacrittySearch, start AlacPoint, end AlacPoint, direction AlacDirection) []AlacRange {
			assert regex.native.id() == 74 && start == AlacPoint{ line: -2, column: 0 } && end == AlacPoint{ line: 2, column: 4 } && direction == .right
			return [AlacRange{ start: AlacPoint{ line: -1, column: 2 }, end: AlacPoint{ line: 1, column: 3 } }]
		}
	}
	assert new_search('[', &api) == none
	searcher := new_search('match', &api) or { panic('valid regex rejected') }
	term := make_term(['', '', '', '', ''], -2, 3, 5)
	ranges := consume_searcher(&term, searcher, &api)
	assert ranges == [Range{ start: Point{ line: -1, column: 2 }, end: Point{ line: 1, column: 3 } }]
	assert count.load() == 1
}
