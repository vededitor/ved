// vtest vflags: -ownership
module uirightclickmenu

import sync.arc

fn release_menu(_ u64) {}
fn required_menu(captures &[]string, mut backend Backend) arc.Arc[ManagedMenu] {
	return arc.new(ManagedMenu{id: u64(captures.len + 10), focus_id: 99, release: release_menu})
}
fn absent_menu(captures &[]string, mut backend Backend) ?arc.Arc[ManagedMenu] { return none }
fn trigger_element(captures &[]string, active bool, mut backend Backend) Element {
	return Element{id: 1, label: if active { 'active' } else { captures[0].clone() }}
}

struct TestBackend {
mut:
	states []MenuHandleElementState
	mouse ?MouseHandler
	dismiss ?DismissHandler
	frames []FrameTask
	log []string
	hovered bool = true
	current_focus ?u64 = u64(7)
	contains bool = true
	container_ids []int
	last_margin f32
	last_priority int
	last_occlude bool
	last_anchor ?Anchor
}
fn (mut backend TestBackend) find_element_state(id &string) ?MenuHandleElementState {
	if backend.states.len > 0 { return backend.states[0].clone() }
	return none
}
fn (mut backend TestBackend) take_mouse() MouseHandler {
	if handler := backend.mouse { return handler }
	panic('missing mouse handler')
}
fn (mut backend TestBackend) take_dismiss() DismissHandler {
	if handler := backend.dismiss { return handler }
	panic('missing dismissal handler')
}
fn (mut backend TestBackend) store_element_state(id string, state MenuHandleElementState) {
	if backend.states.len == 0 { backend.states << state } else { backend.states[0] = state }
}
fn (mut backend TestBackend) menu_element(menu &arc.Arc[ManagedMenu], anchor ?Anchor, position Point, margin f32, priority int, occlude bool) Element {
	backend.last_margin = margin; backend.last_priority = priority; backend.last_occlude = occlude; backend.last_anchor = anchor
	return Element{id: 2, label: 'menu'}
}
fn (mut backend TestBackend) request_element_layout(element &Element) int { backend.log << 'layout:${element.label}'; return int(element.id) }
fn (mut backend TestBackend) request_container_layout(children &[]int) int { backend.container_ids = children.clone(); return 3 }
fn (mut backend TestBackend) prepaint_element(element &Element) { backend.log << 'prepaint:${element.label}' }
fn (mut backend TestBackend) paint_element(element Element) { backend.log << 'paint:${element.label}' }
fn (mut backend TestBackend) insert_hitbox(bounds Bounds) u64 { return 4 }
fn (mut backend TestBackend) layout_bounds(layout_id int) Bounds { return Bounds{origin: Point{x: 10, y: 20}, width: 30, height: 40} }
fn (mut backend TestBackend) register_mouse(handler MouseHandler) { backend.mouse = handler }
fn (mut backend TestBackend) is_hovered(hitbox_id u64) bool { return backend.hovered }
fn (mut backend TestBackend) stop_propagation() { backend.log << 'stop' }
fn (mut backend TestBackend) prevent_default() { backend.log << 'prevent' }
fn (mut backend TestBackend) focused() ?u64 { return backend.current_focus }
fn (mut backend TestBackend) contains_focused(focus_id u64) bool { return backend.contains }
fn (mut backend TestBackend) focus(focus_id u64) { backend.current_focus = focus_id; backend.log << 'focus:${focus_id}' }
fn (mut backend TestBackend) subscribe_dismiss(menu &arc.Arc[ManagedMenu], handler DismissHandler) { backend.dismiss = handler }
fn (mut backend TestBackend) on_next_frame(task FrameTask) { backend.frames << task }
fn (mut backend TestBackend) mouse_position() Point { return Point{x: 80, y: 90} }
fn (mut backend TestBackend) refresh() { backend.log << 'refresh' }
fn (mut backend TestBackend) close() {
	for mut task in backend.frames { task.drop() }
	backend.frames.clear()
	if mut mouse := backend.mouse { mouse.drop() }
	backend.mouse = none
	if mut dismiss := backend.dismiss { dismiss.drop() }
	backend.dismiss = none
	for mut state in backend.states { state.drop() }
	backend.states.clear()
}

fn test_layout_paint_event_gate_attachment_and_deferred_focus() {
	mut backend := TestBackend{}
	defer { backend.close() }
	mut menu := right_click_menu('control'.to_owned())
		.menu(RequiredMenuBuilder{captures: ['owned'], build: required_menu})
		.trigger(ChildBuilder{captures: ['trigger'], build: trigger_element})
		.anchor(.bottom_left).attach(.bottom_right)
	assert (menu.id() or { '' }) == 'control'
	assert menu.source_location() == none
	mut layout := menu.request_layout(mut backend)
	assert backend.container_ids == [1]
	prepaint := menu.prepaint(Bounds{}, &layout, mut backend)
	menu.paint(mut layout, &prepaint, mut backend)
	assert layout.child_element == none
	mut handler := backend.take_mouse()
	defer { handler.drop() }
	handler.handle(MouseDownEvent{button: .right}, .capture, mut backend)
	handler.handle(MouseDownEvent{button: .left}, .bubble, mut backend)
	assert backend.frames.len == 0
	backend.hovered = false
	handler.handle(MouseDownEvent{button: .right}, .bubble, mut backend)
	assert backend.frames.len == 0
	backend.hovered = true
	handler.handle(MouseDownEvent{button: .right}, .bubble, mut backend)
	assert backend.log[backend.log.len - 3..] == ['stop', 'prevent', 'refresh']
	mut state := menu.with_element_state(mut backend)
	defer { state.drop() }
	assert state.has_menu()
	assert state.position() == Point{x: 40, y: 60}
	assert (backend.current_focus or { 0 }) == 7
	mut first := backend.frames.pop()
	first.run(mut backend)
	assert (backend.current_focus or { 0 }) == 7 && backend.frames.len == 1
	mut second := backend.frames.pop()
	second.run(mut backend)
	assert (backend.current_focus or { 0 }) == 99
	mut rerender := right_click_menu('control').anchor(.bottom_left)
	next_layout := rerender.request_layout(mut backend)
	assert next_layout.menu_element != none && next_layout.child_element == none
	assert backend.container_ids == [2]
	assert backend.last_margin == 8 && backend.last_priority == 1 && backend.last_occlude
	assert (backend.last_anchor or { Anchor.top_left }) == .bottom_left
	mut dismiss := backend.take_dismiss()
	dismiss.handle(mut backend)
	dismiss.drop()
	assert !state.has_menu()
	assert (backend.current_focus or { 0 }) == 7
}

fn test_missing_menu_still_stops_event_without_refresh() {
	mut backend := TestBackend{}
	defer { backend.close() }
	mut menu := right_click_menu('optional').maybe_menu(MenuBuilder{build: absent_menu})
	mut layout := menu.request_layout(mut backend)
	prepaint := menu.prepaint(Bounds{}, &layout, mut backend)
	menu.paint(mut layout, &prepaint, mut backend)
	mut handler := backend.take_mouse()
	defer { handler.drop() }
	handler.handle(MouseDownEvent{button: .right}, .bubble, mut backend)
	assert backend.log == ['stop', 'prevent']
	assert backend.frames.len == 0
}

fn test_state_clone_shares_menu_position_and_dismiss_respects_other_focus() {
	mut backend := TestBackend{contains: false}
	defer { backend.close() }
	mut state := default_element_state()
	defer { state.drop() }
	mut clone := state.clone()
	defer { clone.drop() }
	clone.set_position(Point{x: 3, y: 4})
	assert state.position() == Point{x: 3, y: 4}
	clone.set_menu(arc.new(ManagedMenu{id: 1, focus_id: 99, release: release_menu}))
	assert state.has_menu()
	mut dismiss := DismissHandler{state: state.clone(), previous_focus: u64(7), menu_focus: 99}
	defer { dismiss.drop() }
	backend.current_focus = 10
	dismiss.handle(mut backend)
	assert !state.has_menu() && (backend.current_focus or { 0 }) == 10
}
