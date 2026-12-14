// SPDX-License-Identifier: GPL-3.0-or-later
module memoryview

import sync.arc

pub struct Drag implements Copy {
pub:
	start_address u64
	end_address   u64
}

pub fn (d Drag) contains(address u64) bool {
	r := d.memory_range()
	return address >= r.start && address <= r.end
}

pub fn (d Drag) memory_range() AddressRange {
	return if d.start_address < d.end_address {
		AddressRange{ start: d.start_address, end: d.end_address }
	} else {
		AddressRange{ start: d.end_address, end: d.start_address }
	}
}

pub enum SelectionKind {
	drag_underway
	drag_complete
}

pub struct SelectedMemoryRange implements Copy {
pub:
	kind  SelectionKind
	value Drag
}

pub fn (s SelectedMemoryRange) contains(address u64) bool { return s.value.contains(address) }

pub fn (s SelectedMemoryRange) is_dragging() bool { return s.kind == .drag_underway }

pub fn (s &'a SelectedMemoryRange) drag['a]() &'a Drag { return &s.value }

pub struct ViewWidth implements IClone {
pub:
	width u8
	label string
}

pub fn new_view_width(width u8, label string) ViewWidth {
	return ViewWidth{ width: width, label: label }
}

pub fn widths() []ViewWidth {
	return [new_view_width(1, '1 byte'), new_view_width(2, '2 bytes'), new_view_width(4, '4 bytes'),
		new_view_width(8, '8 bytes'), new_view_width(16, '16 bytes'), new_view_width(32, '32 bytes'),
		new_view_width(64, '64 bytes')]
}

pub struct ViewState implements Owned {
pub mut:
	base_row      u64
	line_width    ViewWidth
	scroll_handle Handle
	selection     ?SelectedMemoryRange
}

pub fn new_view_state(base_row u64, line_width ViewWidth, mut runtime Runtime) ViewState {
	return ViewState{ base_row: base_row, line_width: line_width, scroll_handle: runtime.new_scroll_handle() }
}

pub fn (s &ViewState) clone() ViewState {
	return ViewState{ base_row: s.base_row, line_width: s.line_width.clone(), scroll_handle: s.scroll_handle.clone(), selection: s.selection }
}

pub fn (s &ViewState) row_count() u64 { return u64(4096) / u64(s.line_width.width) }

pub fn (mut s ViewState) schedule_scroll_down() {
	if s.base_row < u64(0xffffffffffffffff) { s.base_row++ }
}

pub fn (mut s ViewState) schedule_scroll_up() { if s.base_row > 0 { s.base_row-- } }

pub fn (mut s ViewState) set_offset(point Point, mut runtime Runtime) {
	if point.y >= 0 {
		s.schedule_scroll_up()
	} else if point.y <= -runtime.scroll_max_offset(&s.scroll_handle).y {
		s.schedule_scroll_down()
	}
	runtime.set_scroll_offset(&s.scroll_handle, point)
}

pub struct ViewStateCell {
mut:
	value    ViewState
	borrowed bool
}

pub struct ViewStateHandle implements Owned, IClone, Drop {
	owner arc.Arc[ViewStateCell]
}

pub struct ViewStateGuard implements Owned, Drop {
mut:
	owner    arc.Arc[ViewStateCell]
	released bool
}

pub fn new_view_state_handle(base_row u64, line_width ViewWidth, mut runtime Runtime) ViewStateHandle {
	return ViewStateHandle{ owner: arc.new(ViewStateCell{ value: new_view_state(base_row, line_width, mut runtime) }) }
}

pub fn (h &ViewStateHandle) clone() ViewStateHandle {
	return ViewStateHandle{ owner: h.owner.clone() }
}

pub fn (mut h ViewStateHandle) drop() { h.owner.drop() }

pub fn (h &ViewStateHandle) borrow() ViewStateGuard {
	mut cell := unsafe { &ViewStateCell(h.owner.get()) }
	assert !cell.borrowed, 'memory view state already borrowed'
	cell.borrowed = true
	return ViewStateGuard{ owner: h.owner.clone() }
}

pub fn (mut g ViewStateGuard) drop() {
	if g.released { return }
	g.released = true
	mut cell := unsafe { &ViewStateCell(g.owner.get()) }
	cell.borrowed = false
	g.owner.drop()
}

pub fn (mut g ViewStateGuard) state() &ViewState {
	return unsafe { &ViewState(&g.owner.get().value) }
}

pub fn (g &'a ViewStateGuard) read['a]() &'a ViewState { return &g.owner.get().value }

pub fn (h &ViewStateHandle) max_offset(mut runtime Runtime) Point {
	mut g := h.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.scroll_max_offset(&s.scroll_handle)
}

pub fn (h &ViewStateHandle) set_offset(point Point, mut runtime Runtime) {
	mut g := h.borrow()
	defer { g.drop() }
	mut s := g.state()
	s.set_offset(point, mut runtime)
}

pub fn (h &ViewStateHandle) offset(mut runtime Runtime) Point {
	mut g := h.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.scroll_offset(&s.scroll_handle)
}

pub fn (h &ViewStateHandle) viewport(mut runtime Runtime) Bounds {
	mut g := h.borrow()
	defer { g.drop() }
	s := g.state()
	return runtime.scroll_viewport(&s.scroll_handle)
}

pub struct OpenMenu implements Owned, Drop {
pub mut:
	menu         Handle
	position     Point
	subscription Lease
}

pub struct MemoryView implements Owned {
pub:
	identity            Handle
	workspace           WeakHandle
	stack_frame_list    WeakHandle
	focus               Handle
	state_handle        ViewStateHandle
	query_editor        Handle
	session             Handle
	width_picker_handle Handle
pub mut:
	is_writing_memory bool
	open_context_menu []OpenMenu
}

pub fn new_memory_view(identity Handle, session Handle, workspace WeakHandle, stack_frame_list WeakHandle, mut runtime Runtime) MemoryView {
	list := widths()
	state := new_view_state_handle(0, list[4].clone(), mut runtime)
	editor := runtime.new_query_editor()
	focus := runtime.new_focus_handle()
	picker := runtime.new_width_picker()
	mut view := MemoryView{ identity: identity, session: session, workspace: workspace, stack_frame_list: stack_frame_list, focus: focus, state_handle: state, query_editor: editor, width_picker_handle: picker, is_writing_memory: true }
	view.change_query_bar_mode(false, mut runtime)
	weak := view.identity.downgrade()
	runtime.subscribe_focus_out(&weak, &view.focus)
	return view
}

pub fn (view &MemoryView) focus_handle() Handle { return view.focus.clone() }

pub fn (view &MemoryView) view_state() ViewStateGuard { return view.state_handle.borrow() }

pub fn (mut view MemoryView) on_focus_out(mut runtime Runtime) {
	view.change_query_bar_mode(false, mut runtime)
	runtime.notify()
}

pub fn (mut view MemoryView) change_query_bar_mode(writing bool, mut runtime Runtime) {
	if writing == view.is_writing_memory { return }
	runtime.clear_editor(&view.query_editor)
	if !view.is_writing_memory {
		runtime.set_placeholder(&view.query_editor, 'Write to Selected Memory Range')
		view.is_writing_memory = true
		runtime.focus_editor(&view.query_editor)
	} else {
		runtime.set_placeholder(&view.query_editor, 'Go to Memory Address / Expression')
		view.is_writing_memory = false
	}
}

pub fn (mut view MemoryView) handle_memory_drag(position Point, mut runtime Runtime) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	selection := s.selection or { return }
	if !selection.is_dragging() { return }
	assert s.row_count() > 1
	viewport := runtime.scroll_viewport(&s.scroll_handle)
	if viewport.bottom < position.y {
		s.schedule_scroll_down()
	} else if viewport.top > position.y {
		s.schedule_scroll_up()
	}
}

pub fn (mut view MemoryView) page_down(mut runtime Runtime) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	s.base_row += s.row_count()
	runtime.notify()
}

pub fn (mut view MemoryView) page_up(mut runtime Runtime) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	s.base_row -= s.row_count()
	runtime.notify()
}

pub fn (mut view MemoryView) jump_to_address(address u64, mut runtime Runtime) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	s.base_row = (address & ~u64(0xfff)) / u64(s.line_width.width)
	line := (address & u64(0xfff)) / u64(s.line_width.width)
	runtime.scroll_to_center(&s.scroll_handle, line)
	runtime.notify()
}

pub fn (mut view MemoryView) cancel(mut runtime Runtime) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	s.selection = none
	runtime.notify()
}

pub fn (mut view MemoryView) set_width(width ViewWidth) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	old := s.line_width.width
	next := width.width
	if old < next {
		s.base_row /= u64(next / old)
	} else if old > next {
		s.base_row *= u64(old / next)
	}
	s.line_width = width
}

pub fn (view &MemoryView) selection() ?SelectedMemoryRange {
	mut g := view.view_state()
	defer { g.drop() }
	s := g.state()
	if selection := s.selection {
		return SelectedMemoryRange{ kind: selection.kind, value: Drag{ start_address: selection.value.start_address, end_address: selection.value.end_address } }
	}
	return none
}

pub fn (mut view MemoryView) set_selection(selection ?SelectedMemoryRange) {
	mut g := view.view_state()
	defer { g.drop() }
	mut s := g.state()
	s.selection = selection
}
