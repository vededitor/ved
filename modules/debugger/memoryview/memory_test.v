// vtest vflags: -ownership -gc none
module memoryview

import strconv
import sync.arc
import encoding.utf8

fn no_release(_ u64) {}

fn count_release(id u64) {
	unsafe {
		mut n := &int(voidptr(id))
		*n += 1
	}
}

struct FakeRuntime {
mut:
	editor           EditorSnapshot
	placeholder      string
	caps             Capabilities
	cells            []MemoryCell
	ranges           []AddressRange
	access           AccessResult = AccessResult{ ready: true }
	reference_ready  bool         = true
	reference        ?MemoryReference
	breakpoint_ready bool = true
	breakpoint_id    ?string
	expressions      []string
	frames           []u64
	operations       []MemoryOperation
	writes           [][]u8
	write_addresses  []u64
	toasts           []Toast
	contexts         []arc.Arc[DataBreakpointContext]
	created          []Breakpoint
	menu_entries     []MenuEntry
	menu_focused     bool
	focus_view_calls int
	offset           Point
	max_offset       Point  = Point{ y: 100 }
	viewport         Bounds = Bounds{ top: 0, bottom: 100 }
	centered         []u64
	notifications    int
	stopped          int
	waits            int
	releases         &int = unsafe { nil }
	handle_releases  &int = unsafe { nil }
}

fn (r &FakeRuntime) lease() Lease {
	if !isnil(r.releases) { return Lease{ id: u64(voidptr(r.releases)), release: count_release } }
	return Lease{ id: 1, release: no_release }
}

fn (r &FakeRuntime) native_handle(id u64) Handle {
	if !isnil(r.handle_releases) { return handle(u64(voidptr(r.handle_releases)), count_release) }
	return handle(id, no_release)
}

fn (mut r FakeRuntime) new_scroll_handle() Handle { return r.native_handle(10) }

fn (mut r FakeRuntime) new_query_editor() Handle { return r.native_handle(11) }

fn (mut r FakeRuntime) new_focus_handle() Handle { return r.native_handle(12) }

fn (mut r FakeRuntime) new_width_picker() Handle { return r.native_handle(13) }

fn (mut r FakeRuntime) subscribe_focus_out(_ &WeakHandle, _ &Handle) {}

fn (mut r FakeRuntime) editor_snapshot(_ &Handle) EditorSnapshot { return r.editor.clone() }

fn (mut r FakeRuntime) clear_editor(_ &Handle) {
	r.editor = EditorSnapshot{ focused: r.editor.focused, contains_focused: r.editor.contains_focused, read_only: r.editor.read_only }
}

fn (mut r FakeRuntime) set_placeholder(_ &Handle, text string) { r.placeholder = text }

fn (mut r FakeRuntime) set_editor_text(_ &Handle, text string) {
	r.editor = EditorSnapshot{ text: text, focused: r.editor.focused, contains_focused: r.editor.contains_focused, read_only: r.editor.read_only }
}

fn (mut r FakeRuntime) focus_editor(_ &Handle) {
	r.editor = EditorSnapshot{ text: r.editor.text.clone(), focused: true, contains_focused: true, read_only: r.editor.read_only }
}

fn (mut r FakeRuntime) theme_settings() ThemeSettings {
	return ThemeSettings{ buffer_font: 'Mono', font_features: ['liga'], font_weight: 400, local_player: 'local' }
}

fn (mut r FakeRuntime) parse_address(text &string) !u64 {
	return strconv.parse_uint(text.clone(), 0, 64)
}

// Fixture Unicode service: the two non-Letter alphabetic scalars used below
// exercise the imported Rust Alphabetic predicate independently of V is_letter.
fn (mut r FakeRuntime) unicode_is_alphabetic(character rune) bool {
	return utf8.is_letter(character) || character == rune(0x0345) || character == rune(0x2160)
}

fn (mut r FakeRuntime) read_memory(_ &Handle, range AddressRange) []MemoryCell {
	r.ranges << range
	return r.cells.clone()
}

fn (mut r FakeRuntime) access_size(_ &Handle, frame ?u64, expression string) Lease {
	r.expressions << expression
	if id := frame { r.frames << id }
	return r.lease()
}

fn (mut r FakeRuntime) poll_access_size(_ &Lease) AccessResult { return r.access }

fn (mut r FakeRuntime) memory_reference(_ &Handle, frame ?u64, expression string) Lease {
	r.expressions << expression
	if id := frame { r.frames << id }
	return r.lease()
}

fn (mut r FakeRuntime) poll_memory_reference(_ &Lease) ReferenceResult {
	return ReferenceResult{ ready: r.reference_ready, reference: if ref := r.reference {
		?MemoryReference(ref.clone())
	} else {
		none
	} }
}

fn (mut r FakeRuntime) data_breakpoint_info(_ &Handle, context arc.Arc[DataBreakpointContext]) Lease {
	r.contexts << context
	return r.lease()
}

fn (mut r FakeRuntime) poll_data_breakpoint(_ &Lease) BreakpointResult {
	return BreakpointResult{ ready: r.breakpoint_ready, data_id: if id := r.breakpoint_id {
		?string(id.clone())
	} else {
		none
	} }
}

fn (mut r FakeRuntime) create_data_breakpoint(_ &Handle, context arc.Arc[DataBreakpointContext], id string, bp Breakpoint) {
	assert id == bp.data_id
	assert arc.ptr_eq(&context, &r.contexts[0])
	r.created << bp
}

fn (mut r FakeRuntime) defer_operation(operation MemoryOperation) { r.operations << operation }

fn (mut r FakeRuntime) register_wait(_ &Lease) { r.waits++ }

fn (mut r FakeRuntime) write_memory(_ &Handle, address u64, bytes &[]u8) {
	r.write_addresses << address
	r.writes << bytes.clone()
}

fn (mut r FakeRuntime) capabilities(_ &Handle) Capabilities { return r.caps }

fn (mut r FakeRuntime) adapter_name(_ &Handle) string { return 'test-adapter' }

fn (mut r FakeRuntime) selected_stack_frame(_ &Handle) ?u64 { return u64(7) }

fn (mut r FakeRuntime) show_toast(_ &Handle, toast Toast) { r.toasts << toast }

fn (mut r FakeRuntime) scroll_max_offset(_ &Handle) Point { return r.max_offset }

fn (mut r FakeRuntime) scroll_offset(_ &Handle) Point { return r.offset }

fn (mut r FakeRuntime) scroll_viewport(_ &Handle) Bounds { return r.viewport }

fn (mut r FakeRuntime) set_scroll_offset(_ &Handle, point Point) { r.offset = point }

fn (mut r FakeRuntime) scroll_to_center(_ &Handle, index u64) { r.centered << index }

fn (mut r FakeRuntime) line_height() f32 { return 20 }

fn (mut r FakeRuntime) create_context_menu(entries []MenuEntry, _ &Handle) Handle {
	r.menu_entries = entries
	if !isnil(r.releases) { return handle(u64(voidptr(r.releases)), count_release) }
	return handle(14, no_release)
}

fn (mut r FakeRuntime) focus_menu(_ &Handle) { r.menu_focused = true }

fn (mut r FakeRuntime) subscribe_menu_dismiss(_ &Handle, _ &WeakHandle) Lease { return r.lease() }

fn (mut r FakeRuntime) menu_contains_focus(_ &Handle) bool { return r.menu_focused }

fn (mut r FakeRuntime) focus_view(_ &Handle) { r.focus_view_calls++ }

fn (mut r FakeRuntime) create_empty_drag_image() Handle { return handle(15, no_release) }

fn (mut r FakeRuntime) stop_propagation() { r.stopped++ }

fn (mut r FakeRuntime) notify() { r.notifications++ }

fn new_view(workspace &Handle, stack &Handle, mut runtime Runtime) MemoryView {
	return new_memory_view(handle(100, no_release), handle(2, no_release), workspace.downgrade(), stack.downgrade(), mut runtime)
}

fn finish_one(mut view MemoryView, mut runtime FakeRuntime) {
	mut op := runtime.operations.pop_left()
	result := op.poll(mut runtime)
	if !result.ready {
		runtime.operations << op
		return
	}
	for i in 0 .. result.continuations.len { result.continuations[i].apply(mut view, mut runtime) }
}

fn selected_range(start u64, end u64) SelectedMemoryRange {
	return SelectedMemoryRange{ kind: .drag_complete, value: Drag{ start_address: start, end_address: end } }
}

fn test_drag_and_selection_ranges() {
	d := Drag{ start_address: 9, end_address: 3 }
	assert d.memory_range() == AddressRange{ start: 3, end: 9 }
	assert d.contains(3) && d.contains(9) && !d.contains(10)
	s := selected_range(9, 3)
	assert !s.is_dragging()
	assert s.drag().start_address == 9
}

fn test_scroll_saturation_wrapping_and_width_conversion() {
	mut runtime := FakeRuntime{}
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	assert view.snapshot().row_count() == 256
	view.state_handle.set_offset(Point{}, mut runtime)
	assert view.snapshot().base_row == 0
	view.state_handle.set_offset(Point{ y: -100 }, mut runtime)
	assert view.snapshot().base_row == 1
	view.set_width(new_view_width(32, '32 bytes'))
	assert view.snapshot().base_row == 0
	view.set_width(new_view_width(8, '8 bytes'))
	view.page_up(mut runtime)
	assert view.snapshot().base_row == u64(0xfffffffffffffe00)
	view.page_down(mut runtime)
	assert view.snapshot().base_row == 0
	{
		mut g := view.view_state()
		defer { g.drop() }
		mut s := g.state()
		s.base_row = u64(0xffffffffffffffff)
		s.schedule_scroll_down()
		assert s.base_row == u64(0xffffffffffffffff)
		s.base_row = 0
		s.schedule_scroll_up()
		assert s.base_row == 0
	}
}

fn test_jump_and_editor_modes() {
	mut runtime := FakeRuntime{}
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	assert runtime.placeholder == 'Go to Memory Address / Expression'
	view.jump_to_address(0x1234, mut runtime)
	assert view.snapshot().base_row == 256
	assert runtime.centered == [u64(35)]
	view.change_query_bar_mode(true, mut runtime)
	assert view.is_writing_memory && runtime.editor.focused
	assert runtime.placeholder == 'Write to Selected Memory Range'
	view.on_focus_out(mut runtime)
	assert !view.is_writing_memory
	style := editor_style(&view.query_editor, mut runtime)
	assert style.font_family == 'Mono' && style.font_features == ['liga']
}

fn test_confirm_capability_toast_utf8_and_hex_writes() {
	mut runtime := FakeRuntime{}
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.set_selection(selected_range(12, 10))
	view.confirm(mut runtime)
	assert runtime.toasts.len == 1 && runtime.toasts[0].dismiss_after_ms == 2000
	assert runtime.toasts[0].text.contains('test-adapter')
	assert !view.is_writing_memory
	runtime.caps = Capabilities{ write_memory: true }
	view.confirm(mut runtime)
	assert view.is_writing_memory
	runtime.set_editor_text(&view.query_editor, 'é')
	view.confirm(mut runtime)
	assert runtime.writes == [[u8(0xc3), 0xa9]]
	assert runtime.write_addresses == [u64(10)]
	assert !view.is_writing_memory
	view.confirm(mut runtime)
	runtime.set_editor_text(&view.query_editor, '4142')
	view.confirm(mut runtime)
	assert runtime.writes[1] == [u8(65), 66]
	view.confirm(mut runtime)
	runtime.set_editor_text(&view.query_editor, 'abc')
	view.confirm(mut runtime)
	assert runtime.writes.len == 2
	assert !view.is_writing_memory
}

fn test_async_references_preserve_size_type_filter_and_frame() {
	mut runtime := FakeRuntime{ access: AccessResult{ ready: false, size: 4 } }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	address := '0x1000'
	view.go_to_memory_reference(&address, 'long *', u64(7), mut runtime)
	finish_one(mut view, mut runtime)
	assert runtime.waits == 1 && view.selection() == none
	runtime.access = AccessResult{ ready: true, size: 4 }
	finish_one(mut view, mut runtime)
	assert view.selection() or { panic('selection') } == selected_range(4096, 4099)
	assert runtime.frames == [u64(7)]
	runtime.reference = MemoryReference{ reference: '0x2000', typ: 'foo_t*' }
	view.jump_to_expression('ptr', mut runtime)
	assert runtime.expressions.last() == '?' + '$' + '{ptr}'
	finish_one(mut view, mut runtime)
	assert runtime.operations.len == 1
	finish_one(mut view, mut runtime)
	assert view.selection() or { panic('selection') } == selected_range(8192, 8192)
	assert runtime.expressions.len == 2
}

fn test_data_breakpoint_shares_context_and_preserves_byte_count() {
	mut runtime := FakeRuntime{ breakpoint_id: 'data-id' }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.set_selection(selected_range(10, 14))
	view.toggle_data_breakpoint(mut runtime)
	assert runtime.contexts[0].get().address == '10'
	assert runtime.contexts[0].get().bytes or { panic('bytes') } == 4
	finish_one(mut view, mut runtime)
	assert runtime.created.len == 1
	assert runtime.created[0].data_id == 'data-id'
	assert runtime.created[0].access_type == none
}

fn test_pointer_jump_little_endian_missing_and_oversized() {
	mut runtime := FakeRuntime{ cells: [MemoryCell{ byte: 0x12 }, MemoryCell{ byte: 0x34 }] }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.set_selection(selected_range(1, 2))
	view.go_to_address(mut runtime)
	assert runtime.editor.text == '0x0000000000003412'
	runtime.cells = [MemoryCell{}]
	before := runtime.centered.len
	view.go_to_address(mut runtime)
	assert runtime.centered.len == before
	runtime.cells = []MemoryCell{len: 9, init: MemoryCell{ byte: 1 }}
	view.go_to_address(mut runtime)
	assert runtime.centered.len == before
}

fn test_context_menu_laziness_threshold_and_native_release() {
	mut released := 0
	mut runtime := FakeRuntime{ releases: &released, cells: [MemoryCell{ byte: 1 }] }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.deploy_memory_context_menu(AddressRange{ start: 0, end: 9 }, Point{ x: 5, y: 6 }, mut runtime)
	assert runtime.ranges.len == 0
	assert runtime.menu_entries[0].disabled
	before := released
	view.deploy_memory_context_menu(AddressRange{ start: 0, end: 8 }, Point{}, mut runtime)
	assert runtime.ranges.len == 1
	assert !runtime.menu_entries[0].disabled
	assert released == before + 2
	runtime.caps = Capabilities{ data_breakpoints: true, data_breakpoint_bytes: true }
	runtime.cells = [MemoryCell{}]
	view.deploy_memory_context_menu(AddressRange{ start: 0, end: 20 }, Point{}, mut runtime)
	assert runtime.ranges.len == 2
	assert runtime.menu_entries.len == 2 && runtime.menu_entries[1].disabled
	before_dismiss := released
	view.dismiss_context_menu(mut runtime)
	assert view.open_context_menu.len == 0
	assert runtime.focus_view_calls == 1
	assert released == before_dismiss + 2
}

fn test_row_hex_ascii_selection_and_drag_actions() {
	mut runtime := FakeRuntime{}
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.set_selection(selected_range(0, 1))
	bytes := [MemoryCell{ byte: 65 }, MemoryCell{}, MemoryCell{ byte: 32 }]
	row := render_single_memory_view_line(&bytes, 0, view.identity.downgrade(), &view)
	assert row.children[0].children[0].text == '0000000000000000'
	raw := &row.children[1]
	ascii := &row.children[2]
	assert raw.children[0].children[0].text == '41'
	assert raw.children[1].children[0].text == '??'
	assert raw.children[1].children[0].color == .muted
	assert ascii.children[0].children[0].text == 'A'
	assert ascii.children[1].children[0].text == '·' && ascii.children[2].children[0].text == '·'
	assert (raw.children[0].style.background or { panic('background') }) == ColorRole.selected
	assert raw.children[2].style.background == none
	assert raw.children[0].listeners[0].action == .right_down
	result := raw.children[2].listeners[0].dispatch(InputEvent{ action: .drag_start }, mut view, mut runtime)
	assert result.drag_images.len == 1
	assert (view.selection() or { panic('selection') }).is_dragging()
	_ = raw.children[0].listeners[2].dispatch(InputEvent{ action: .drop, drag: Drag{ start_address: 2 } }, mut view, mut runtime)
	assert view.selection() or { panic('selection') } == selected_range(2, 0)
	_ = raw.children[0].listeners[0].dispatch(InputEvent{ action: .right_down }, mut view, mut runtime)
	assert runtime.stopped == 1
}

fn test_virtual_list_range_width_picker_and_full_render() {
	mut runtime := FakeRuntime{ cells: [MemoryCell{ byte: 1 }, MemoryCell{ byte: 2 },
		MemoryCell{ byte: 3 }, MemoryCell{ byte: 4 }], editor: EditorSnapshot{ contains_focused: true } }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.set_width(new_view_width(2, '2 bytes'))
	list := view.render_memory()
	rows := list.render_range(1, 3, &view, mut runtime)
	assert runtime.ranges[0] == AddressRange{ start: 2, end: 5 }
	assert rows.len == 2
	assert rows[1].children[0].children[0].text == '0000000000000004'
	picker := view.render_width_picker()
	assert picker.children.len == 7 && picker.selected_next_count == 2
	tree := view.render(mut runtime)
	assert tree.listeners.len == 6 && tree.children.len == 3
	assert tree.children[0].children[0].style.border_color == .border_focused
	assert tree.children[2].scroll_axes_both
	assert tree.children[2].tracked_entity == 100
}

fn weak_after_view_scope(w &Handle, stack &Handle, mut runtime Runtime) WeakHandle {
	view := new_view(w, stack, mut runtime)
	return view.identity.downgrade()
}

fn test_real_weak_view_expiry() {
	mut runtime := FakeRuntime{}
	w := handle(3, no_release)
	stack := handle(4, no_release)
	weak := weak_after_view_scope(&w, &stack, mut runtime)
	assert weak.upgrade() == none
}

fn test_pending_operation_native_lease_released_once() {
	mut released := 0
	mut runtime := FakeRuntime{ releases: &released, access: AccessResult{ ready: false, size: 2 } }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	address := '100'
	view.go_to_memory_reference(&address, 'int', none, mut runtime)
	finish_one(mut view, mut runtime)
	assert released == 0
	runtime.access = AccessResult{ ready: true, size: 2 }
	finish_one(mut view, mut runtime)
	assert released == 1
	assert view.selection() or { panic('selection') } == selected_range(100, 101)
}

fn test_expression_type_uses_unicode_alphabetic_property() {
	mut runtime := FakeRuntime{ reference: MemoryReference{ reference: '0x3000', typ: 'Aͅ Ⅰ *' } }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_view(&w, &stack, mut runtime)
	view.jump_to_expression('ptr', mut runtime)
	finish_one(mut view, mut runtime)
	assert runtime.expressions.last() == 'Aͅ Ⅰ *'
	assert runtime.operations.len == 1
	finish_one(mut view, mut runtime)
	assert view.selection() or { panic('selection') } == selected_range(12288, 12288)
}

fn render_lifecycle_scope(counter &int) []WeakHandle {
	mut runtime := FakeRuntime{ handle_releases: counter }
	w := handle(3, no_release)
	stack := handle(4, no_release)
	mut view := new_memory_view(runtime.native_handle(100), runtime.native_handle(2), w.downgrade(), stack.downgrade(), mut runtime)
	list := view.render_memory()
	rows := list.render_range(0, 2, &view, mut runtime)
	assert rows.len == 2
	picker := view.render_width_picker()
	assert picker.children.len == 7
	tree := view.render(mut runtime)
	assert tree.children.len == 3
	mut guard := view.view_state()
	defer { guard.drop() }
	state := guard.state()
	return [view.identity.downgrade(), view.session.downgrade(), view.query_editor.downgrade(),
		view.focus.downgrade(), view.width_picker_handle.downgrade(), state.scroll_handle.downgrade()]
}

fn test_rendered_memory_and_state_snapshots_release_all_native_owners() {
	mut count := 0
	weak := render_lifecycle_scope(&count)
	for i in 0 .. weak.len {
		assert weak[i].upgrade() == none, 'retained native owner ${i}'
	}
	assert count == 6
}
