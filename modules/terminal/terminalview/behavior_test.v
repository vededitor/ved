// SPDX-License-Identifier: GPL-3.0-or-later
module terminalview

import encoding.utf8

struct Record implements Owned {
	kind           HostOpKind
	terminal       bool
	op             TerminalOpKind
	ids            []u64
	texts          []string
	paths          []NativePath
	bytes          []u8
	flag           bool
	count          u64
	multiplier     f32
	mouse_mode     MouseInputMode
	item_event     ItemEvent
	search_event   SearchEvent
	terminal_event TerminalEventKind
}

struct MockJob implements Copy {
	kind HostOpKind
mut:
	pending int
}

struct Fixture implements Owned {
mut:
	next_id             u64 = 1
	live                map[u64]NativeKind
	released            map[u64]int
	leases              []WeakNative
	records             []Record
	snapshot            TerminalSnapshot
	jobs                map[u64]MockJob
	pending_polls       int
	fail_poll           bool
	fail_op             ?HostOpKind
	editors             map[u64]string
	clipboard_kind      ClipboardKind
	clipboard_bytes     []u8
	clipboard_paths     []NativePath
	clipboard_text      []string
	clipboard_has_entry bool
	try_handled         bool = true
	try_vi              bool
	mouse_reporting     bool
	blink_visible       bool
	remote              bool
	local               bool = true
	project_id          u64
	workspace_id        u64
	panel_id            u64
	pane_id             u64
	source_pane_id      u64
	source_item_id      u64
	assistant           bool
	active_entry        []NativePath
	active_project      []NativePath
	worktree            []NativePath
	root_exists         bool = true
	root_is_directory   bool = true
	is_directory        bool = true
	db_cwd              []NativePath
	db_title            []string
	new_workspace_id    ?u64
}

__global fixture = Fixture{}

fn fresh(kind NativeKind) NativeHandle {
	id := fixture.next_id
	fixture.next_id++
	fixture.live[id] = kind
	handle := new_native_handle(id, kind, released)
	fixture.leases << downgrade_native(&handle)
	return handle
}

fn released(kind NativeKind, id u64) {
	assert id in fixture.live, 'double native release ${kind}:${id}'
	assert fixture.live[id] == kind
	fixture.live.delete(id)
	fixture.released[id] = fixture.released[id] + 1
}

fn retain_fixture(id u64) NativeHandle {
	assert id > 0 && id < fixture.next_id
	return retained_one(upgrade_native(&fixture.leases[int(id - 1)]))
}

fn retained_one(handles []NativeHandle) NativeHandle {
	defer { drop_owned(handles) }
	assert handles.len == 1
	return clone_native(&handles[0])
}

fn reset_fixture() {
	assert fixture.live.len == 0, 'unreleased native owners ${fixture.live}'
	fixture.leases.clear()
	fixture.live.clear()
	fixture.released.clear()
	fixture.records.clear()
	fixture.jobs.clear()
	fixture.editors.clear()
	fixture.clipboard_bytes.clear()
	fixture.clipboard_paths.clear()
	fixture.clipboard_text.clear()
	fixture.active_entry.clear()
	fixture.active_project.clear()
	fixture.worktree.clear()
	fixture.db_cwd.clear()
	fixture.db_title.clear()
	fixture.next_id = 1
	fixture.pending_polls = 0
	fixture.fail_poll = false
	fixture.fail_op = none
	fixture.clipboard_has_entry = false
	fixture.try_handled = true
	fixture.try_vi = false
	fixture.mouse_reporting = false
	fixture.blink_visible = false
	fixture.remote = false
	fixture.local = true
	fixture.project_id = 0
	fixture.workspace_id = 0
	fixture.panel_id = 0
	fixture.pane_id = 0
	fixture.source_pane_id = 0
	fixture.source_item_id = 0
	fixture.assistant = false
	fixture.root_exists = true
	fixture.root_is_directory = true
	fixture.is_directory = true
	fixture.new_workspace_id = none
	fixture.snapshot = TerminalSnapshot{ total_lines: 50, used_lines: 12, viewport_lines: 10, cursor: Point{ line: 8 }, bounds: TerminalBounds{ line_height: 10, cell_width: 6, width: 600, height: 100 }, title: 'shell', full_title: 'shell — /work', breadcrumb_text: '/work' }
}

fn assert_clean() {
	assert fixture.live.len == 0, 'unreleased native owners ${fixture.live}'
	for _, count in fixture.released {
		assert count == 1
	}
}

fn fixture_path(text string) NativePath { return NativePath{ bytes: text.bytes() } }

fn mock_contains_focus(parent u64, focused u64) bool {
	return parent == focused || parent + 50000 == focused
}

fn mock_host() Host {
	return Host{ call: mock_call, read_terminal: mock_terminal_snapshot, terminal_call: mock_terminal_call, clipboard: mock_clipboard, contains_focus: mock_contains_focus, settings: Settings{ blinking: .on, show_breadcrumbs: true, bell: .system, mouse_wheel_zoom: true } }
}

fn expired_native(kind NativeKind) WeakNative {
	handle := fresh(kind)
	return downgrade_native(&handle)
}

fn fixture_state() TerminalView {
	return TerminalView{ workspace: expired_native(.workspace), project: expired_native(.project), terminal: fresh(.terminal), focus_handle: fresh(.focus), blink_manager: fresh(.blink), show_breadcrumbs: true }
}

fn fixture_entity(project &NativeHandle, workspace &NativeHandle, mut host Host) !ViewRef {
	return new_view(fresh(.terminal), downgrade_native(workspace), u64(7), downgrade_native(project), mut host)
}

fn mock_terminal_snapshot(_ &NativeHandle) !TerminalSnapshot {
	value := &fixture.snapshot
	return TerminalSnapshot{ mode: value.mode, total_lines: value.total_lines, used_lines: value.used_lines, viewport_lines: value.viewport_lines, display_offset: value.display_offset, cursor: value.cursor, bounds: value.bounds, vi_mode_enabled: value.vi_mode_enabled, selection: value.selection, selection_head: value.selection_head, selection_text: value.selection_text.clone(), last_hovered_word: value.last_hovered_word.clone(), working_directory: value.working_directory.clone(), task: value.task.clone(), title: value.title.clone(), full_title: value.full_title.clone(), breadcrumb_text: value.breadcrumb_text.clone(), pid: value.pid }
}

fn mock_terminal_call(handle &NativeHandle, call TerminalCall) !TerminalReply {
	return mock_terminal_call_ref(handle, &call)
}

fn mock_terminal_call_ref(handle &NativeHandle, call &TerminalCall) !TerminalReply {
	assert handle.id in fixture.live
	fixture.records << Record{ terminal: true, op: call.kind, ids: [handle.id], texts: [call.text.clone()], bytes: call.bytes.clone(), count: call.count, multiplier: call.multiplier, mouse_mode: call.mouse_mode }
	if call.kind == .scroll_page_down { fixture.snapshot = snapshot_with_offset(0) }
	if call.kind == .mouse_mode { return TerminalReply{ handled: fixture.mouse_reporting } }
	if call.kind == .try_keystroke {
		return TerminalReply{ handled: fixture.try_handled, vi_mode_enabled: fixture.try_vi }
	}
	return TerminalReply{}
}

fn snapshot_with_offset(offset u64) TerminalSnapshot {
	value := &fixture.snapshot
	return TerminalSnapshot{ mode: value.mode, total_lines: value.total_lines, used_lines: value.used_lines, viewport_lines: value.viewport_lines, display_offset: offset, cursor: value.cursor, bounds: value.bounds, vi_mode_enabled: value.vi_mode_enabled, selection: value.selection, selection_head: value.selection_head, selection_text: value.selection_text.clone(), last_hovered_word: value.last_hovered_word.clone(), working_directory: value.working_directory.clone(), task: value.task.clone(), title: value.title.clone(), full_title: value.full_title.clone(), breadcrumb_text: value.breadcrumb_text.clone(), pid: value.pid }
}

fn mock_clipboard() !Clipboard {
	if fixture.clipboard_has_entry {
		return Clipboard{ entries: [ClipboardEntry{ kind: fixture.clipboard_kind, bytes: fixture.clipboard_bytes.clone(), paths: fixture.clipboard_paths.clone() }], text: fixture.clipboard_text.clone() }
	}
	return Clipboard{ text: fixture.clipboard_text.clone() }
}

fn mock_call(call HostCall) !HostReply { return mock_call_ref(&call) }

fn mock_call_ref(call &HostCall) !HostReply {
	mut ids := call.ids.clone()
	for handle in call.handles { ids << handle.id }
	fixture.records << Record{ kind: call.kind, ids: ids, texts: call.texts.clone(), paths: call.paths.clone(), flag: call.flag, count: call.count, item_event: call.item_event, search_event: call.search_event, terminal_event: call.terminal_event }
	if failed := fixture.fail_op {
		if call.kind == failed { return error('mock leaf failure ${failed}') }
	}
	match call.kind {
		.create_focus { return HostReply{ handles: [fresh(.focus)] } }
		.create_blink {
			assert call.count == cursor_blink_interval_ms
			return HostReply{ handles: [fresh(.blink)] }
		}
		.create_scroll { return HostReply{ handles: [fresh(.scroll)] } }
		.observe_new_workspaces, .observe_terminal, .subscribe_terminal, .subscribe_focus_in,
		.subscribe_focus_out, .observe_blink, .observe_settings, .subscribe_editor_blur,
		.subscribe_context_menu_dismiss {
			return HostReply{ handles: [fresh(.subscription)] }
		}
		.blink_visible { return HostReply{ flag: fixture.blink_visible } }
		.parse_keystroke {
			return HostReply{ keystrokes: [Keystroke{ key: call.texts[0].clone() }] }
		}
		.quote_path { return mock_quote(&call.paths[0]) }
		.create_editor { return mock_create_editor() }
		.editor_set_text {
			fixture.editors[call.handles[0].id] = call.texts[0].clone()
			return HostReply{}
		}
		.editor_snapshot { return mock_editor_snapshot(call.handles[0].id) }
		.create_context_menu {
			assert call.menu.len == 1
			return HostReply{ handles: [fresh(.context_menu), fresh(.focus)] }
		}
		.workspace_project { return HostReply{ handles: [retain_fixture(fixture.project_id)] } }
		.workspace_panel {
			if fixture.panel_id == 0 { return HostReply{} }
			return HostReply{ handles: [retain_fixture(fixture.panel_id)] }
		}
		.workspace_pane {
			if fixture.pane_id == 0 { return HostReply{} }
			return HostReply{ handles: [retain_fixture(fixture.pane_id)] }
		}
		.workspace_database_id { return HostReply{ optional_id: fixture.new_workspace_id } }
		.project_snapshot { return mock_project() }
		.panel_snapshot {
			return HostReply{ panels: [PanelSnapshot{ assistant_enabled: fixture.assistant, panes: [fixture.pane_id], active_pane: retain_fixture(fixture.pane_id) }] }
		}
		.pane_snapshot { return mock_pane(call.handles[0].id) }
		.home_directory { return HostReply{ paths: [fixture_path('/home/user')] } }
		.expand_shell_path {
			if call.texts[0] == 'invalid' { return HostReply{} }
			return HostReply{ paths: [fixture_path('/expanded')] }
		}
		.path_is_directory { return HostReply{ flag: fixture.is_directory } }
		.path_parent { return HostReply{ paths: [fixture_path('/parent')] } }
		.db_get_cwd { return HostReply{ paths: fixture.db_cwd.clone() } }
		.db_get_title { return HostReply{ texts: fixture.db_title.clone() } }
		.compile_search { return mock_compile_search(call) }
		.begin_clone_terminal, .begin_create_shell, .begin_create_local, .begin_save_cwd,
		.begin_save_title, .begin_update_workspace_id, .begin_cleanup, .begin_find_matches,
		.hover_path_like, .add_center_terminal {
			return mock_begin(call.kind)
		}
		.poll_native_task { return mock_poll(call.handles[0].id) }
		.new_terminal_pane { return HostReply{ handles: [fresh(.pane)] } }
		.project_entry_path {
			if call.ids[0] == 0 { return HostReply{} }
			return HostReply{ texts: ['file.txt'] }
		}
		.project_absolute_path { return HostReply{ paths: [fixture_path('/work/file.txt')] } }
		else { return HostReply{} }
	}
}

fn mock_project() HostReply {
	if fixture.worktree.len == 0 {
		return HostReply{ projects: [ProjectSnapshot{ is_remote: fixture.remote, is_local: fixture.local, active_entry_directory: fixture.active_entry.clone(), active_project_directory: fixture.active_project.clone() }] }
	}
	return HostReply{ projects: [ProjectSnapshot{ is_remote: fixture.remote, is_local: fixture.local, active_entry_directory: fixture.active_entry.clone(), active_project_directory: fixture.active_project.clone(), worktrees: [Worktree{ path: clone_path(&fixture.worktree[0]), root_exists: fixture.root_exists, root_is_directory: fixture.root_is_directory }] }] }
}

fn mock_pane(id u64) HostReply {
	if id == fixture.source_pane_id && fixture.source_item_id > 0 {
		return HostReply{ panes: [PaneSnapshot{ handle: retain_fixture(id), items: [ItemSnapshot{ handle: retain_fixture(fixture.source_item_id), is_terminal: true }], is_zoomed: true }] }
	}
	return HostReply{ panes: [PaneSnapshot{ handle: retain_fixture(id), active_item_index: 3 }] }
}

fn mock_quote(value &NativePath) HostReply {
	if !utf8.validate(value.bytes.data, value.bytes.len) || u8(0) in value.bytes {
		return HostReply{}
	}
	text := value.bytes.bytestr()
	return HostReply{ texts: ["'" + text.replace("'", "'\\''") + "'"] }
}

fn mock_create_editor() HostReply {
	editor := fresh(.editor)
	fixture.editors[editor.id] = ''
	return HostReply{ handles: [editor] }
}

fn mock_editor_snapshot(id u64) HostReply {
	assert id in fixture.editors
	return HostReply{ editors: [EditorSnapshot{ text: fixture.editors[id].clone(), focus: id + 10000 }] }
}

fn mock_compile_search(call &HostCall) HostReply {
	if call.texts[0] == '[' { return HostReply{} }
	return HostReply{ handles: [fresh(.search)] }
}

fn mock_begin(kind HostOpKind) HostReply {
	receiver := fresh(.task)
	fixture.jobs[receiver.id] = MockJob{ kind: kind, pending: fixture.pending_polls }
	return HostReply{ handles: [receiver] }
}

fn mock_poll(id u64) !HostReply {
	if fixture.fail_poll { return error('mock pending operation failed') }
	assert id in fixture.jobs
	mut job := fixture.jobs[id]
	if job.pending > 0 {
		job.pending--
		fixture.jobs[id] = job
		return HostReply{ pending: true }
	}
	fixture.jobs.delete(id)
	if job.kind in [.begin_create_shell, .begin_create_local, .begin_clone_terminal] {
		return HostReply{ handles: [fresh(.terminal)] }
	}
	if job.kind == .begin_find_matches {
		return HostReply{ matches: [TerminalRange{ start: Point{ line: 1 }, end: Point{ line: 1, column: 4 } }] }
	}
	return HostReply{}
}

fn host_count(kind HostOpKind) int {
	mut n := 0
	for record in fixture.records { if !record.terminal && record.kind == kind { n++ } }
	return n
}

fn term_count(kind TerminalOpKind) int {
	mut n := 0
	for record in fixture.records { if record.terminal && record.op == kind { n++ } }
	return n
}

fn last_text(kind TerminalOpKind) string {
	for i := fixture.records.len - 1; i >= 0; i-- {
		if fixture.records[i].terminal && fixture.records[i].op == kind {
			return fixture.records[i].texts[0].clone()
		}
	}
	return ''
}

fn test_native_constructor_and_release() {
	reset_fixture()
	constructor_scope() or { panic(err) }
	assert_clean()
}

fn constructor_scope() ! {
	mut host := mock_host()
	initialize(mut host)!
	project := fresh(.project)
	workspace := fresh(.workspace)
	entity := fixture_entity(&project, &workspace, mut host)!
	assert view_strong_count(&entity) == 1
	assert host_count(.observe_terminal) == 1
	assert host_count(.subscribe_terminal) == 1
	assert host_count(.create_blink) == 1
	assert host.detached_subscriptions.len == 1
	mut core := entity.core.get()
	lock core.state {
		assert native_strong_count(&core.state.values[0].terminal) == 1
		assert core.state.values[0].terminal_subscriptions.len == 2
		assert core.state.values[0].subscriptions.len == 4
		borrowed_getter_scope(&core.state.values[0])
		assert native_strong_count(&core.state.values[0].terminal) == 1
	}
}

fn borrowed_getter_scope(view &TerminalView) {
	terminal := terminal_view_terminal(view)
	assert native_strong_count(&terminal) == 2
}

fn test_content_unicode_ime_and_custom_title() {
	reset_fixture()
	content_scope() or { panic(err) }
	assert_clean()
}

fn content_scope() ! {
	assert viewport_line_for_point(Point{ line: -4 }, 3) == none
	assert (viewport_line_for_point(Point{ line: -4 }, 4) or { 999 }) == 0
	assert (viewport_line_for_point(Point{ line: 2147483647 }, u64(0xffffffffffffffff)) or { 0 }) == 2147483647
	mut host := mock_host()
	mut view := fixture_state()
	terminal_view_set_embedded_mode(mut view, u64(5), mut host)!
	mode := terminal_view_content_mode(&view, mut host)!
	assert mode.kind == .inline_content && mode.displayed_lines == 5 && mode.total_lines == 50
	host.focused = view.focus_handle.id
	assert (terminal_view_content_mode(&view, mut host)!).displayed_lines == 12
	fixture.snapshot = TerminalSnapshot{ total_lines: 1001, used_lines: 12 }
	assert (terminal_view_content_mode(&view, mut host)!).kind == .scrollable
	terminal_view_set_background_corner_radii(mut view, Corners{ top_left: 4, top_right: 5, bottom_left: 6, bottom_right: 7 }, mut host)!
	radii := terminal_view_content_background_corner_radii(&view, &ContentMode{ kind: .scrollable }, &host)
	assert radii == Corners{ top_left: 4, bottom_left: 6 }
	terminal_view_set_marked_text(mut view, 'é😀𐍈', mut host)!
	assert (terminal_view_marked_text_range(&view) or { IndexRange{} }).end == 5
	view.read_only = true
	terminal_view_set_marked_text(mut view, 'ignored', mut host)!
	assert view.ime_state[0] == 'é😀𐍈'
	terminal_view_clear_marked_text(mut view, mut host)!
	assert terminal_view_marked_text_range(&view) == none
	terminal_view_set_custom_title(mut view, ['\u00a0\u2003'], mut host)!
	assert view.custom_title.len == 0
	terminal_view_set_custom_title(mut view, ['\u2003label\u00a0'], mut host)!
	assert view.custom_title[0] == '\u2003label\u00a0' && view.needs_serialize
	before := host_count(.notify)
	terminal_view_set_custom_title(mut view, ['\u2003label\u00a0'], mut host)!
	assert host_count(.notify) == before
}

fn test_read_only_keys_and_context() {
	reset_fixture()
	input_scope() or { panic(err) }
	assert_clean()
}

fn input_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	view.read_only = true
	view.has_bell = true
	terminal_view_send_text(mut view, 'no input', mut host)!
	assert view.has_bell && term_count(.input) == 0
	terminal_view_send_keystroke(mut view, 'left', mut host)!
	assert !view.has_bell && host_count(.blink_pause) == 1 && term_count(.try_keystroke) == 0
	fixture.snapshot = TerminalSnapshot{ vi_mode_enabled: true }
	fixture.try_vi = true
	terminal_view_key_down(mut view, &KeyDownEvent{ keystroke: Keystroke{ key: 'h', key_char: ['h'] }, prefer_character_input: true }, mut host)!
	assert term_count(.try_keystroke) == 1 && host_count(.stop_propagation) == 1
	fixture.snapshot = TerminalSnapshot{}
	terminal_view_key_down(mut view, &KeyDownEvent{ keystroke: Keystroke{ key: 'a', key_char: ['a'] }, prefer_character_input: true }, mut host)!
	assert term_count(.try_keystroke) == 1
	terminal_view_copy(&view, mut host)!
	terminal_view_select_all(&view, mut host)!
	terminal_view_focus_in(&view, mut host)!
	terminal_view_focus_out(&view, mut host)!
	assert term_count(.copy) == 1 && term_count(.select_all) == 1
	assert term_count(.focus_in) == 0 && term_count(.focus_out) == 0 && term_count(.set_cursor_shape) == 2
	view.read_only = false
	terminal_view_commit_text(&view, '', mut host)!
	terminal_view_commit_text(&view, 'λ', mut host)!
	assert term_count(.input) == 1
	fixture.snapshot = TerminalSnapshot{ mode: .alt_screen | .app_cursor | .app_keypad | .show_cursor | .line_wrap | .origin | .insert | .line_feed_new_line | .focus_in_out | .alternate_scroll | .bracketed_paste | .mouse_report_click | .mouse_drag | .mouse_motion | .sgr_mouse | .utf8_mouse, vi_mode_enabled: true, selection: TerminalRange{} }
	context := terminal_view_dispatch_context(&view, mut host)!
	assert context.values['screen'] == 'alt' && context.values['mouse_reporting'] == 'click' && context.values['mouse_format'] == 'sgr'
	assert 'selection' in context.tags && 'DECCKM' in context.tags && 'DECPAM' in context.tags && 'any_mouse_reporting' in context.tags
	terminal_view_show_character_palette(&view, mut host)!
	assert host_count(.show_character_palette) == 0 && term_count(.try_keystroke) == 2
}

fn test_clipboard_image_text_and_optional_path_quoting() {
	reset_fixture()
	clipboard_scope() or { panic(err) }
	assert_clean()
}

fn clipboard_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	fixture.clipboard_has_entry = true
	fixture.clipboard_kind = .image
	fixture.clipboard_bytes = [u8(1)]
	fixture.clipboard_text = ['fallback']
	terminal_view_paste(&view, mut host)!
	assert fixture.records[fixture.records.len - 1].bytes == [u8(0x16)]
	fixture.clipboard_bytes.clear()
	terminal_view_paste(&view, mut host)!
	assert last_text(.paste) == 'fallback'
	fixture.clipboard_kind = .external_paths
	fixture.clipboard_paths = [fixture_path('a b'), NativePath{ bytes: [u8(0xff)] },
		NativePath{ bytes: [u8(97), 0, 98] }]
	terminal_view_paste(&view, mut host)!
	assert last_text(.paste) == " 'a b' " && host.focused == view.focus_handle.id
	fixture.clipboard_paths = [NativePath{ bytes: [u8(0xff)] }]
	terminal_view_paste(&view, mut host)!
	assert last_text(.paste) == ' '
	terminal_view_paste_text(&view, mut host)!
	assert last_text(.paste) == 'fallback'
	view.read_only = true
	before := term_count(.paste)
	terminal_view_editor_paste(&view, mut host)!
	terminal_view_paste_text(&view, mut host)!
	assert term_count(.paste) == before
}

fn test_block_scroll_zoom_and_alternate_screen() {
	reset_fixture()
	scroll_scope() or { panic(err) }
	assert_clean()
}

fn scroll_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	capture := fresh(.callback)
	terminal_view_set_block_below_cursor(mut view, BlockProperties{ height: 5, render: mock_block_render, captures: [clone_native(&capture)] }, mut host)!
	assert native_strong_count(&capture) == 2
	block_element := render_block(&view.block_below_cursor[0], TerminalBounds{}, mut host)!
	assert block_element.text == 'retained block'
	assert native_strong_count(&capture) == 2
	assert view.scroll_top == 40
	fixture.records.clear()
	terminal_view_scroll_line_up(mut view, mut host)!
	assert view.scroll_top == 30 && host_count(.notify) == 0 && term_count(.scroll_line_up) == 0
	terminal_view_scroll_line_down(mut view, mut host)!
	terminal_view_scroll_line_down(mut view, mut host)!
	assert view.scroll_top == 40 && host_count(.notify) == 0
	terminal_view_scroll_wheel(mut view, ScrollEvent{ kind: .lines, delta: PixelPoint{ y: 1 } }, mut host)!
	assert view.scroll_top == 30 && host_count(.notify) == 1
	terminal_view_scroll_wheel(mut view, ScrollEvent{ secondary: true, delta: PixelPoint{ y: -100 } }, mut host)!
	assert host_count(.adjust_buffer_font_size) == 1 && host_count(.stop_propagation) == 1 && term_count(.scroll_wheel) == 0
	fixture.snapshot = snapshot_with_offset(12)
	terminal_view_scroll_page_down(mut view, mut host)!
	assert view.scroll_top == 40 && fixture.snapshot.display_offset == 0
	view.scroll_top = 20
	terminal_view_scroll_page_up(mut view, mut host)!
	assert view.scroll_top == 0 && fixture.records[fixture.records.len - 2].count == 8
	terminal_view_clear_block_below_cursor(mut view, mut host)!
	assert native_strong_count(&capture) == 1
	host.settings = Settings{ scroll_multiplier: -10 }
	terminal_view_scroll_wheel(mut view, ScrollEvent{}, mut host)!
	assert fixture.records[fixture.records.len - 1].multiplier == f32(0.01)
	fixture.snapshot = TerminalSnapshot{ mode: .alt_screen }
	terminal_view_scroll_to_bottom(mut view, mut host)!
	assert host_count(.propagate) == 1
}

fn test_menu_conditions_descendant_focus_and_mouse_selection() {
	reset_fixture()
	menu_scope() or { panic(err) }
	assert_clean()
}

fn menu_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	actions := context_menu_actions(&view, true, true)
	assert actions[0].label == 'New Terminal' && actions[3].label == 'Copy'
	assert actions[actions.len - 1].payload == '{"save_intent":null,"close_pinned":true}'
	mut embedded := fixture_state()
	embedded.mode = TerminalMode{ kind: .embedded }
	embedded.read_only = true
	small := context_menu_actions(&embedded, true, true)
	assert small.len == 2 && small[0].label == 'Copy' && small[1].label == 'Select All'
	terminal_view_deploy_context_menu(mut view, PixelPoint{ x: 9, y: 8 }, false, mut host)!
	menu_id := view.context_menu[0].menu.id
	host.focused = view.context_menu[0].focus.id + 50000
	context_menu_dismissed(mut view, mut host)!
	assert host.focused == view.focus_handle.id && view.context_menu.len == 0
	assert menu_id !in fixture.live
	fixture.mouse_reporting = true
	right_mouse_down(mut view, MouseEvent{}, mut host)!
	assert view.context_menu.len == 0 && term_count(.select_word) == 0
	fixture.mouse_reporting = false
	right_mouse_down(mut view, MouseEvent{ position: PixelPoint{ x: 3, y: 4 } }, mut host)!
	assert view.context_menu.len == 1 && term_count(.select_word) == 1
	assert view.context_menu[0].position == PixelPoint{ x: 3, y: 4 }
}

fn test_terminal_events_hover_replacement_and_cwd_dirty() {
	reset_fixture()
	events_scope() or { panic(err) }
	assert_clean()
}

fn events_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	fixture.snapshot = TerminalSnapshot{ working_directory: [fixture_path('/changed')], last_hovered_word: [HoveredWord{ text: 'link', id: 7 }] }
	handle_terminal_event(mut view, &TerminalEvent{ kind: .bell }, mut host)!
	assert view.has_bell && view.needs_serialize && view.previous_cwd[0].bytes.bytestr() == '/changed'
	assert host_count(.play_system_bell) == 1
	view.needs_serialize = false
	handle_terminal_event(mut view, &TerminalEvent{ kind: .title_changed }, mut host)!
	assert !view.needs_serialize
	handle_terminal_event(mut view, &TerminalEvent{ kind: .new_navigation_target, targets: [NavigationTarget{ kind: .url, text: 'https://example.invalid' }] }, mut host)!
	assert view.hover[0].tooltip == 'https://example.invalid'
	before := host_count(.notify)
	handle_terminal_event(mut view, &TerminalEvent{ kind: .new_navigation_target, targets: [NavigationTarget{ kind: .url, text: 'ignored-same-word' }] }, mut host)!
	assert host_count(.notify) == before
	view.hover.clear()
	handle_terminal_event(mut view, &TerminalEvent{ kind: .new_navigation_target, targets: [NavigationTarget{ kind: .path_like, text: 'foo:2', working_directory: [fixture_path('/changed')] }] }, mut host)!
	assert view.hover_tooltip_update.len == 1 && view.hover.len == 0
	capture := fresh(.callback)
	view.block_below_cursor = [new_block(BlockProperties{ height: 3, captures: [clone_native(&capture)] })]
	view.scroll_top = 40
	handle_terminal_event(mut view, &TerminalEvent{ kind: .output_replaced }, mut host)!
	assert view.scroll_top == 0 && view.block_below_cursor.len == 0 && view.hover_tooltip_update.len == 0
	assert native_strong_count(&capture) == 1
	for id, kind in fixture.live {
		assert kind != .task, 'cancelled hover receiver ${id} retained'
	}
	host.settings = Settings{ blinking: .terminal_controlled }
	host.focused = view.focus_handle.id
	handle_terminal_event(mut view, &TerminalEvent{ kind: .blink_changed, blinking: true }, mut host)!
	assert view.blinking_terminal_enabled && host_count(.blink_enable) == 1
	handle_terminal_event(mut view, &TerminalEvent{ kind: .wakeup }, mut host)!
	assert host_count(.invalidate_character_coordinates) == 2
}

fn test_rename_confirmation_and_stale_deferred_blur() {
	reset_fixture()
	rename_scope() or { panic(err) }
	assert_clean()
}

fn rename_scope() ! {
	mut host := mock_host()
	project := fresh(.project)
	workspace := fresh(.workspace)
	entity := fixture_entity(&project, &workspace, mut host)!
	mut core := entity.core.get()
	lock core.state {
		terminal_view_rename_terminal(mut core.state.values[0], mut host)!
	}
	old_editor := current_editor(&entity)
	editor_blurred(&entity, &old_editor, mut host)
	lock core.state {
		terminal_view_rename_terminal(mut core.state.values[0], mut host)!
	}
	host.focused = 0
	poll_detached(mut host)!
	assert current_editor_id(&entity) != old_editor.id
	new_editor := current_editor(&entity)
	host.focused = new_editor.id + 10000
	lock core.state {
		rename_editor_blurred(&core.state.values[0], &new_editor, mut host)
	}
	poll_detached(mut host)!
	assert current_editor_id(&entity) == new_editor.id
	fixture.editors[new_editor.id] = '\u2003label\u00a0'
	lock core.state {
		terminal_view_finish_renaming(mut core.state.values[0], true, mut host)!
		assert core.state.values[0].custom_title[0] == 'label'
		terminal_view_rename_terminal(mut core.state.values[0], mut host)!
	}
	third_editor := current_editor(&entity)
	fixture.editors[third_editor.id] = ' shell '
	lock core.state {
		terminal_view_finish_renaming(mut core.state.values[0], true, mut host)!
		assert core.state.values[0].custom_title.len == 0
		terminal_view_rename_terminal(mut core.state.values[0], mut host)!
	}
	fourth_editor := current_editor(&entity)
	lock core.state {
		rename_editor_blurred(&core.state.values[0], &fourth_editor, mut host)
	}
	host.focused = 0
	poll_detached(mut host)!
	assert current_editor_id(&entity) == 0
}

fn current_editor(entity &ViewRef) NativeHandle {
	core := entity.core.get()
	rlock core.state {
		return clone_native(&core.state.values[0].rename_editor[0])
	}
}

fn current_editor_id(entity &ViewRef) u64 {
	core := entity.core.get()
	rlock core.state {
		if core.state.values[0].rename_editor.len == 0 { return 0 }
		return core.state.values[0].rename_editor[0].id
	}
}

fn test_search_escaping_pending_and_inclusive_match_navigation() {
	reset_fixture()
	search_scope() or { panic(err) }
	assert_clean()
}

fn search_scope() ! {
	mut host := mock_host()
	view := fixture_state()
	dot := terminal_view_find_matches(&view, SearchQuery{ text: '.', regex: true }, mut host)!
	assert task_result(&dot).status == .done && host_count(.compile_search) == 0
	invalid := terminal_view_find_matches(&view, SearchQuery{ text: '[', regex: true }, mut host)!
	assert task_result(&invalid).matches.len == 0 && host_count(.begin_find_matches) == 0
	fixture.pending_polls = 1
	search := terminal_view_find_matches(&view, SearchQuery{ text: 'a.b#&-~😀' }, mut host)!
	mut pattern := ''
	for record in fixture.records {
		if !record.terminal && record.kind == .compile_search { pattern = record.texts[0].clone() }
	}
	assert pattern == 'a\\.b\\#\\&\\-\\~😀'
	assert poll_task(&search, mut host)! == .pending
	assert poll_task(&search, mut host)! == .done
	assert task_result(&search).matches.len == 1
	matches := [
		TerminalRange{ start: Point{ line: 1 }, end: Point{ line: 1, column: 4 } },
		TerminalRange{ start: Point{ line: 3 }, end: Point{ line: 3, column: 2 } },
	]
	fixture.snapshot = TerminalSnapshot{ selection_head: Point{ line: 1, column: 4 } }
	assert ((terminal_view_active_match_index(&view, .next, &matches, mut host)!).value or { 9 }) == 0
	fixture.snapshot = TerminalSnapshot{ selection_head: Point{ line: 2 } }
	assert ((terminal_view_active_match_index(&view, .prev, &matches, mut host)!).value or { 9 }) == 0
	assert ((terminal_view_active_match_index(&view, .next, &matches, mut host)!).value or { 9 }) == 1
	fixture.snapshot = TerminalSnapshot{}
	assert ((terminal_view_active_match_index(&view, .prev, &matches, mut host)!).value or { 9 }) == 1
	assert (terminal_view_active_match_index(&view, .next, &[]TerminalRange{}, mut host)!).value == none
}

fn test_working_directory_remote_and_optional_expansion() {
	reset_fixture()
	directories_scope() or { panic(err) }
	assert_clean()
}

fn directories_scope() ! {
	mut host := mock_host()
	project := fresh(.project)
	workspace := fresh(.workspace)
	fixture.project_id = project.id
	fixture.active_entry = [fixture_path('/entry')]
	fixture.active_project = [fixture_path('/project')]
	fixture.worktree = [fixture_path('/first')]
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/entry'
	fixture.active_entry.clear()
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/project'
	fixture.active_project.clear()
	fixture.root_is_directory = false
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/parent'
	host.settings = Settings{ working_directory: .always, directory: 'invalid' }
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/home/user'
	fixture.remote = true
	before_expand := host_count(.expand_shell_path)
	before_home := host_count(.home_directory)
	assert (default_working_directory(&workspace, mut host)!).values.len == 0
	assert host_count(.expand_shell_path) == before_expand && host_count(.home_directory) == before_home
	fixture.remote = false
	host.settings = Settings{ working_directory: .always, directory: '~/valid' }
	fixture.is_directory = false
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/home/user'
	fixture.is_directory = true
	assert (default_working_directory(&workspace, mut host)!).values[0].bytes.bytestr() == '/expanded'
}

fn test_persistence_order_failure_and_deserialize_title() {
	reset_fixture()
	persistence_scope() or { panic(err) }
	assert_clean()
}

fn persistence_scope() ! {
	mut host := mock_host()
	mut view := fixture_state()
	view.workspace_id = u64(7)
	view.needs_serialize = true
	view.custom_title = ['saved']
	fixture.snapshot = TerminalSnapshot{ working_directory: [fixture_path('/cwd')] }
	fixture.pending_polls = 1
	tasks := terminal_view_serialize(mut view, 42, mut host)!
	assert tasks.values.len == 1 && !view.needs_serialize
	assert host_count(.begin_save_cwd) == 1 && host_count(.begin_save_title) == 0
	assert poll_task(&tasks.values[0], mut host)! == .pending
	assert poll_task(&tasks.values[0], mut host)! == .pending
	assert host_count(.begin_save_title) == 1
	assert poll_task(&tasks.values[0], mut host)! == .pending
	assert poll_task(&tasks.values[0], mut host)! == .done
	view.needs_serialize = true
	failed := terminal_view_serialize(mut view, 42, mut host)!
	fixture.fail_poll = true
	assert poll_task(&failed.values[0], mut host)! == .failed && !view.needs_serialize
	fixture.fail_poll = false
	fixture.pending_polls = 0
	project := fresh(.project)
	workspace := fresh(.workspace)
	fixture.project_id = project.id
	fixture.db_title = ['\u2003restored\u00a0']
	fixture.active_entry = [fixture_path('/fallback')]
	fixture.fail_op = .db_get_cwd
	restored := terminal_view_deserialize(clone_native(&project), downgrade_native(&workspace), 7, 55, mut host)!
	assert host_count(.db_get_cwd) == 0
	assert poll_task(&restored, mut host)! == .done
	fixture.fail_op = none
	assert host_count(.log_error) == 1
	result := task_result(&restored)
	assert result.views.len == 1
	core := result.views[0].core.get()
	rlock core.state {
		assert core.state.values[0].custom_title[0] == '\u2003restored\u00a0'
		assert !core.state.values[0].needs_serialize
	}
	closed := terminal_view_deserialize(clone_native(&project), downgrade_native(&workspace), 7, 56, mut host)!
	host.ui_available = false
	db_reads := host_count(.db_get_cwd)
	assert poll_task(&closed, mut host)! == .failed
	assert host_count(.db_get_cwd) == db_reads
	assert task_result(&closed).error_text == 'terminal view window has closed'
	host.ui_available = true
	cleanup := terminal_view_cleanup(7, [u64(42), 55], mut host)!
	assert poll_task(&cleanup, mut host)! == .done
}

fn test_split_clone_keeps_weak_view_and_resets_local_options() {
	reset_fixture()
	clone_scope() or { panic(err) }
	assert_clean()
}

fn clone_scope() ! {
	mut host := mock_host()
	project := fresh(.project)
	workspace := fresh(.workspace)
	fixture.project_id = project.id
	fixture.active_project = [fixture_path('/project')]
	entity := fixture_entity(&project, &workspace, mut host)!
	mut core := entity.core.get()
	mut tasks := []AsyncTask{}
	lock core.state {
		core.state.values[0].mode = TerminalMode{ kind: .embedded }
		core.state.values[0].read_only = true
		core.state.values[0].custom_title = ['custom']
		tasks << terminal_view_clone_on_split(&core.state.values[0], u64(9), mut host)!
	}
	clone_task_result := tasks.pop()
	assert poll_task(&clone_task_result, mut host)! == .done
	result := task_result(&clone_task_result)
	assert result.views.len == 1
	copy_core := result.views[0].core.get()
	rlock copy_core.state {
		assert copy_core.state.values[0].mode.kind == .standalone && !copy_core.state.values[0].read_only
		assert copy_core.state.values[0].custom_title.len == 0
		assert copy_core.state.values[0].workspace_id == ?u64(9)
	}
	expired := clone_then_release_view(&project, &workspace, mut host)!
	assert poll_task(&expired, mut host)! == .done
	assert task_result(&expired).views.len == 0
}

fn clone_then_release_view(project &NativeHandle, workspace &NativeHandle, mut host Host) !AsyncTask {
	entity := fixture_entity(project, workspace, mut host)!
	core := entity.core.get()
	rlock core.state {
		return terminal_view_clone_on_split(&core.state.values[0], none, mut host)
	}
}

fn test_render_tree_callbacks_and_native_retention() {
	reset_fixture()
	render_scope() or { panic(err) }
	assert_clean()
}

fn render_scope() ! {
	mut host := mock_host()
	project := fresh(.project)
	workspace := fresh(.workspace)
	entity := fixture_entity(&project, &workspace, mut host)!
	render_tree_scope(&entity, mut host)!
	assert view_strong_count(&entity) == 1
	fixture.snapshot = TerminalSnapshot{ title: 'task title', full_title: 'full task title', pid: u64(123), task: [TerminalTaskState{ spawned_task: SpawnedTask{ id: 'task-1', show_rerun: true }, status: .running }] }
	core := entity.core.get()
	rlock core.state {
		tab := terminal_view_tab_content(&core.state.values[0], TabParams{ selected: false }, mut host)!
		assert tab.focus.len == 1 && tab.children[0].children[0].children[0].icon == 'PlayFilled'
		button := &tab.children[0].children[1].children[0]
		assert button.kind == .icon_button && button.bindings[0].task_id[0] == 'task-1'
		invoke_ui_binding(&button.bindings[0], &UiEvent{ kind: .click }, mut host)!
		assert host_count(.dispatch_action) == 1
		tooltip := terminal_view_tab_tooltip_content(&core.state.values[0], mut host)!
		assert tooltip.values[0].children[0].children[2].text == 'Process ID (PID): 123'
		assert terminal_view_is_dirty(&core.state.values[0], mut host)!
	}
}

fn render_tree_scope(entity &ViewRef, mut host Host) ! {
	core := entity.core.get()
	rlock core.state {
		set_future_scroll(&core.state.values[0].scroll_handle[0], u64(5))
	}
	tree := render(entity, mut host)!
	assert term_count(.scroll_up_by) == 1
	rlock core.state {
		assert take_future_scroll(&core.state.values[0].scroll_handle[0]) == none
	}
	assert tree.id == 'terminal-view' && tree.bindings.len == 21
	assert tree.children[0].style.scrollable && tree.children[0].style.stable_track
	assert view_strong_count(entity) == 2
	copy := clone_element(&tree)
	assert copy.children[0].children[0].children[0].kind == .terminal_element
	assert view_strong_count(entity) == 3
}

fn test_drag_drop_deferred_split_and_optional_selection_paths() {
	reset_fixture()
	drop_scope() or { panic(err) }
	assert_clean()
}

fn drop_scope() ! {
	mut host := mock_host()
	project := fresh(.project)
	workspace := fresh(.workspace)
	pane := fresh(.pane)
	source := fresh(.pane)
	item := fresh(.terminal)
	panel := fresh(.panel)
	fixture.project_id = project.id
	fixture.workspace_id = workspace.id
	fixture.pane_id = pane.id
	fixture.source_pane_id = source.id
	fixture.source_item_id = item.id
	fixture.panel_id = panel.id
	entity := fixture_entity(&project, &workspace, mut host)!
	core := entity.core.get()
	active := PaneSnapshot{ handle: clone_native(&pane), drag_split_direction: .right, is_zoomed: true }
	rlock core.state {
		assert terminal_view_handle_drop(&core.state.values[0], &active, &DropPayload{ kind: .dragged_selection, entry_ids: [u64(0)] }, mut host)!
		assert term_count(.paste) == 0
		assert terminal_view_handle_drop(&core.state.values[0], &active, &DropPayload{ kind: .project_entry, entry_ids: [u64(1)] }, mut host)!
		assert last_text(.paste) == " '/work/file.txt' "
		fixture.local = false
		assert !terminal_view_handle_drop(&core.state.values[0], &active, &DropPayload{ kind: .external_paths, paths: [fixture_path('/file')] }, mut host)!
		fixture.local = true
		assert queue_dragged_tab(&core.state.values[0], &active, &source, mut host)!
	}
	assert host.detached.len == 1 && host_count(.split_pane) == 0
	assert native_strong_count(&source) == 2 && native_strong_count(&project) == 2
	poll_detached(mut host)!
	assert host.detached.len == 0 && host_count(.split_pane) == 1 && host_count(.move_item) == 1
	assert native_strong_count(&source) == 1 && native_strong_count(&project) == 1
	mut operations := []HostOpKind{}
	for record in fixture.records {
		if !record.terminal && record.kind in [.new_terminal_pane, .apply_tab_bar_buttons, .split_pane,
			.move_item] {
			operations << record.kind
		}
	}
	assert operations == [.new_terminal_pane, .apply_tab_bar_buttons, .split_pane, .move_item]
}

fn queue_dragged_tab(view &TerminalView, active &PaneSnapshot, source &NativeHandle, mut host Host) !bool {
	payload := DropPayload{ kind: .dragged_tab, source_pane: [clone_native(source)] }
	return terminal_view_handle_drop(view, active, &payload, mut host)
}

fn mock_block_render(context &BlockContext, mut _host Host) !Element {
	assert context.captures.len == 1
	assert context.captures[0].id in fixture.live
	return Element{ kind: .label, text: 'retained block' }
}
