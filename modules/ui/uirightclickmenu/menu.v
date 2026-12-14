// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/ui/src/components/right_click_menu.rs at 1ee5d079.
module uirightclickmenu

import sync.arc

pub enum Anchor { top_left top_right bottom_left bottom_right }
pub enum DispatchPhase { capture bubble }
pub enum MouseButton { left middle right }
pub struct Point implements Copy { pub: x f32 y f32 }
pub struct Bounds implements Copy { pub: origin Point width f32 height f32 }
pub fn (bounds Bounds) corner(anchor Anchor) Point {
	return Point{
		x: bounds.origin.x + if anchor in [.top_right, .bottom_right] { bounds.width } else { 0 }
		y: bounds.origin.y + if anchor in [.bottom_left, .bottom_right] { bounds.height } else { 0 }
	}
}

pub struct ManagedMenu implements Drop {
mut:
	disposed bool
pub:
	id u64
	focus_id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut menu ManagedMenu) drop() {
	if menu.disposed { return }
	menu.disposed = true
	menu.release(menu.id)
}

pub struct Element implements IClone { pub: id u64 label string }
pub struct MouseDownEvent implements Copy { pub: button MouseButton }

@[heap]
struct MenuData {
mut:
	menu ?arc.Arc[ManagedMenu]
	position Point
}
struct StateOwner implements Drop {
mut:
	data &MenuData
}
@[markused]
fn (mut owner StateOwner) drop() {
	if isnil(owner.data) { return }
	if mut menu := owner.data.menu { menu.drop() }
	unsafe { free(owner.data) }
	owner.data = unsafe { nil }
}
pub struct MenuHandleElementState implements IClone, Drop {
	owner arc.Arc[StateOwner]
mut:
	disposed bool
}
pub fn default_element_state() MenuHandleElementState {
	return MenuHandleElementState{owner: arc.new(StateOwner{data: &MenuData{}})}
}
pub fn (state &MenuHandleElementState) clone() MenuHandleElementState {
	assert !state.disposed
	return MenuHandleElementState{owner: state.owner.clone()}
}
@[markused]
pub fn (mut state MenuHandleElementState) drop() {
	if state.disposed { return }
	state.disposed = true
	state.owner.drop()
}
pub fn (state &MenuHandleElementState) has_menu() bool { return state.owner.get().data.menu != none }
pub fn (state &MenuHandleElementState) position() Point { return state.owner.get().data.position }
pub fn (state &MenuHandleElementState) menu() ?arc.Arc[ManagedMenu] {
	if menu := state.owner.get().data.menu { return menu.clone() }
	return none
}
fn (state &MenuHandleElementState) set_menu(menu ?arc.Arc[ManagedMenu]) {
	// GPUI's Rc<RefCell> state is confined to its UI thread. No raw pointer or
	// mutable reference escapes this synchronous update, and Arc owns the cell.
	mut data := unsafe { state.owner.get().data }
	data.menu = menu
}
fn (state &MenuHandleElementState) set_position(position Point) {
	mut data := unsafe { state.owner.get().data }
	data.position = position
}

pub interface Backend {
mut:
	find_element_state(id &string) ?MenuHandleElementState
	store_element_state(id string, state MenuHandleElementState)
	menu_element(menu &arc.Arc[ManagedMenu], anchor ?Anchor, position Point, margin f32, priority int, occlude bool) Element
	request_element_layout(element &Element) int
	request_container_layout(children &[]int) int
	prepaint_element(element &Element)
	paint_element(element Element)
	insert_hitbox(bounds Bounds) u64
	layout_bounds(layout_id int) Bounds
	register_mouse(handler MouseHandler)
	is_hovered(hitbox_id u64) bool
	stop_propagation()
	prevent_default()
	focused() ?u64
	contains_focused(focus_id u64) bool
	focus(focus_id u64)
	subscribe_dismiss(menu &arc.Arc[ManagedMenu], handler DismissHandler)
	on_next_frame(task FrameTask)
	mouse_position() Point
	refresh()
}

// Explicit owned captures replace Rust's boxed FnOnce/Rc<Fn> closures.
pub struct ChildBuilder {
pub:
	captures []string
	build fn (&[]string, bool, mut Backend) Element @[required]
}
pub struct MenuBuilder {
pub:
	captures []string
	build fn (&[]string, mut Backend) ?arc.Arc[ManagedMenu] @[required]
}
pub struct RequiredMenuBuilder {
pub:
	captures []string
	build fn (&[]string, mut Backend) arc.Arc[ManagedMenu] @[required]
}
struct SharedBuilder {
	optional ?MenuBuilder
	required ?RequiredMenuBuilder
}
fn (builder &SharedBuilder) build(mut backend Backend) ?arc.Arc[ManagedMenu] {
	if value := builder.optional { return value.build(&value.captures, mut backend) }
	if value := builder.required { return value.build(&value.captures, mut backend) }
	return none
}

pub struct RightClickMenu {
	id string
mut:
	child_builder ?ChildBuilder
	menu_builder ?arc.Arc[SharedBuilder]
	anchor ?Anchor
	attach ?Anchor
}
pub fn right_click_menu(id string) RightClickMenu { return RightClickMenu{id: id} }
pub fn (menu RightClickMenu) menu(builder RequiredMenuBuilder) RightClickMenu {
	mut result := menu
	result.menu_builder = arc.new(SharedBuilder{required: builder})
	return result
}
pub fn (menu RightClickMenu) maybe_menu(builder MenuBuilder) RightClickMenu {
	mut result := menu
	result.menu_builder = arc.new(SharedBuilder{optional: builder})
	return result
}
pub fn (menu RightClickMenu) trigger(builder ChildBuilder) RightClickMenu {
	mut result := menu
	result.child_builder = builder
	return result
}
pub fn (menu RightClickMenu) anchor(anchor Anchor) RightClickMenu {
	mut result := menu
	result.anchor = anchor
	return result
}
pub fn (menu RightClickMenu) attach(attach Anchor) RightClickMenu {
	mut result := menu
	result.attach = attach
	return result
}
pub fn (menu &RightClickMenu) with_element_state(mut backend Backend) MenuHandleElementState {
	if state := backend.find_element_state(&menu.id) { return state }
	state := default_element_state()
	backend.store_element_state(menu.id.clone(), state.clone())
	return state
}
pub fn (menu &RightClickMenu) id() ?string { return menu.id.clone() }
pub fn (menu &RightClickMenu) source_location() ?string { return none }

pub struct RequestLayoutState {
pub:
	layout_id int
pub mut:
	child_layout_id ?int
	child_element ?Element
	menu_element ?Element
}
pub struct PrepaintState implements Copy { pub: hitbox u64 child_bounds ?Bounds }

pub fn (mut menu RightClickMenu) request_layout(mut backend Backend) RequestLayoutState {
	mut state := menu.with_element_state(mut backend)
	defer { state.drop() }
	mut menu_element := ?Element(none)
	mut child_element := ?Element(none)
	mut child_layout_id := ?int(none)
	mut child_ids := []int{}
	if mut active := state.menu() {
		element := backend.menu_element(&active, menu.anchor, state.position(), 8, 1, true)
		child_ids << backend.request_element_layout(&element)
		menu_element = element
		active.drop()
	}
	if builder := menu.child_builder {
		menu.child_builder = none
		element := builder.build(&builder.captures, state.has_menu(), mut backend)
		drop_owned(builder)
		layout_id := backend.request_element_layout(&element)
		child_ids << layout_id
		child_layout_id = layout_id
		child_element = element
	}
	layout_id := backend.request_container_layout(&child_ids)
	return RequestLayoutState{layout_id: layout_id, child_layout_id: child_layout_id, child_element: child_element, menu_element: menu_element}
}

pub fn (mut menu RightClickMenu) prepaint(bounds Bounds, layout &RequestLayoutState, mut backend Backend) PrepaintState {
	hitbox := backend.insert_hitbox(bounds)
	if child := layout.child_element { backend.prepaint_element(&child) }
	if element := layout.menu_element { backend.prepaint_element(&element) }
	mut child_bounds := ?Bounds(none)
	if id := layout.child_layout_id { child_bounds = backend.layout_bounds(id) }
	return PrepaintState{hitbox: hitbox, child_bounds: child_bounds}
}

pub fn (mut menu RightClickMenu) paint(mut layout RequestLayoutState, prepaint &PrepaintState, mut backend Backend) {
	if child := layout.child_element { layout.child_element = none; backend.paint_element(child) }
	if element := layout.menu_element { layout.menu_element = none; backend.paint_element(element) }
	if builder := menu.menu_builder {
		menu.menu_builder = none
		state := menu.with_element_state(mut backend)
		backend.register_mouse(MouseHandler{builder: builder, state: state, attach: menu.attach, child_bounds: prepaint.child_bounds, hitbox: prepaint.hitbox})
	}
}

pub struct MouseHandler implements Drop {
	builder arc.Arc[SharedBuilder]
	state MenuHandleElementState
	attach ?Anchor
	child_bounds ?Bounds
	hitbox u64
mut:
	disposed bool
}
@[markused]
pub fn (mut handler MouseHandler) drop() {
	if handler.disposed { return }
	handler.disposed = true
	handler.builder.drop()
	handler.state.drop()
}
pub fn (handler &MouseHandler) handle(event MouseDownEvent, phase DispatchPhase, mut backend Backend) {
	if phase != .bubble || event.button != .right || !backend.is_hovered(handler.hitbox) { return }
	backend.stop_propagation()
	backend.prevent_default()
	if new_menu := handler.builder.get().build(mut backend) {
		previous := backend.focused()
		backend.subscribe_dismiss(&new_menu, DismissHandler{state: handler.state.clone(), previous_focus: previous, menu_focus: new_menu.get().focus_id})
		// Since menus are rendered in a deferred fashion, their focus handles are
		// not linked in the dispatch tree until after the deferred draw callback
		// runs. We need to wait for that to happen before focusing it, so that
		// calling `contains_focused` on the parent's focus handle returns `true`
		// when the menu is focused. This prevents the pane's tab bar buttons from
		// flickering when opening menus.
		backend.on_next_frame(FrameTask{menu: new_menu.clone(), remaining: 2})
		handler.state.set_menu(new_menu)
		mut position := backend.mouse_position()
		if bounds := handler.child_bounds { if attach := handler.attach { position = bounds.corner(attach) } }
		handler.state.set_position(position)
		backend.refresh()
	}
}

pub struct DismissHandler implements Drop {
	state MenuHandleElementState
	previous_focus ?u64
	menu_focus u64
mut:
	disposed bool
}
@[markused]
pub fn (mut handler DismissHandler) drop() {
	if handler.disposed { return }
	handler.disposed = true
	handler.state.drop()
}
pub fn (handler &DismissHandler) handle(mut backend Backend) {
	if backend.contains_focused(handler.menu_focus) {
		if previous := handler.previous_focus { backend.focus(previous) }
	}
	handler.state.set_menu(none)
	backend.refresh()
}

pub struct FrameTask implements Drop {
	menu arc.Arc[ManagedMenu]
	remaining int
mut:
	disposed bool
}
@[markused]
pub fn (mut task FrameTask) drop() {
	if task.disposed { return }
	task.disposed = true
	task.menu.drop()
}
pub fn (mut task FrameTask) run(mut backend Backend) {
	assert !task.disposed
	if task.remaining > 1 {
		backend.on_next_frame(FrameTask{menu: task.menu.clone(), remaining: task.remaining - 1})
	} else { backend.focus(task.menu.get().focus_id) }
	task.drop()
}
