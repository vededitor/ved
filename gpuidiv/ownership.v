// SPDX-License-Identifier: Apache-2.0
// V translation of Zed GPUI div.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuidiv

import sync.arc
import sync

pub fn new_host_resource(id u64, release fn (u64)) HostResource {
	$if !ownership ? { $compile_error('gpuidiv requires V -ownership') }
	return HostResource{ id: id, core: arc.new(ResourceCore{ id: id, release: release }) }
}
pub fn (resource &HostResource) clone() HostResource {
	return HostResource{ id: resource.id, core: resource.core.clone() }
}
@[markused]
fn (mut core ResourceCore) drop() { core.release(core.id) }
@[markused]
pub fn (mut resource HostResource) drop() { drop_resource(mut resource) }
fn drop_resource(mut resource HostResource) { resource.core.drop() }
pub fn (resource &HostResource) strong_count() u64 { return resource.core.strong_count() }

pub fn new_scroll_handle() ScrollHandle {
	return ScrollHandle{ core: arc.new(ScrollCore{ cell: &ScrollCell{ mutex: sync.new_rwmutex(), state: ScrollData{} } }) }
}
pub fn (handle &ScrollHandle) clone() ScrollHandle { return ScrollHandle{ core: handle.core.clone() } }
@[markused]
pub fn (mut handle ScrollHandle) drop() { drop_scroll_handle(mut handle) }
fn drop_scroll_handle(mut handle ScrollHandle) { handle.core.drop() }
@[markused]
fn (mut core ScrollCore) drop() {
	if isnil(core.cell) { return }
	core.cell.mutex.lock()
	drop_owned(core.cell.state)
	core.cell.mutex.unlock()
	core.cell.mutex.destroy()
	unsafe {
		free(core.cell.mutex)
		free(core.cell)
		core.cell = nil
	}
}


pub fn new_scroll_anchor(handle ScrollHandle) ScrollAnchor {
	return ScrollAnchor{ handle: handle, core: arc.new(AnchorCore{ cell: &AnchorCell{ mutex: sync.new_rwmutex(), state: AnchorData{} } }) }
}
pub fn (anchor &ScrollAnchor) clone() ScrollAnchor {
	return ScrollAnchor{ handle: anchor.handle.clone(), core: anchor.core.clone() }
}
@[markused]
pub fn (mut anchor ScrollAnchor) drop() { drop_anchor(mut anchor) }
fn drop_anchor(mut anchor ScrollAnchor) { anchor.handle.drop()
	anchor.core.drop() }

pub fn new_tooltip_state() TooltipState {
	return TooltipState{ core: arc.new(TooltipCore{ cell: &TooltipCell{ mutex: sync.new_rwmutex(), state: TooltipData{} } }) }
}
pub fn (state &TooltipState) clone() TooltipState { return TooltipState{ core: state.core.clone() } }
pub fn (state &TooltipState) downgrade() WeakTooltipState { return WeakTooltipState{ core: state.core.downgrade() } }
pub fn (state &WeakTooltipState) clone() WeakTooltipState { return WeakTooltipState{ core: state.core.clone() } }
pub fn (state &WeakTooltipState) upgrade() []TooltipState {
	if core := state.core.upgrade() { return [TooltipState{ core: core }] }
	return []TooltipState{}
}
@[markused]
pub fn (mut state TooltipState) drop() { drop_tooltip_state(mut state) }
fn drop_tooltip_state(mut state TooltipState) { state.core.drop() }
@[markused]
pub fn (mut state WeakTooltipState) drop() { drop_weak_tooltip_state(mut state) }
fn drop_weak_tooltip_state(mut state WeakTooltipState) { state.core.drop() }
@[markused]
fn (mut core TooltipCore) drop() {
	if isnil(core.cell) { return }
	core.cell.mutex.lock()
	drop_owned(core.cell.state)
	core.cell.mutex.unlock()
	core.cell.mutex.destroy()
	unsafe {
		free(core.cell.mutex)
		free(core.cell)
		core.cell = nil
	}
}


pub fn new_element_state() ElementState {
	return ElementState{ core: arc.new(StateCore{ cell: &StateCell{ mutex: sync.new_rwmutex(), state: StateData{} } }), tooltip: new_tooltip_state() }
}
pub fn (state &ElementState) clone() ElementState {
	return ElementState{ core: state.core.clone(), tooltip: state.tooltip.clone() }
}
@[markused]
pub fn (mut state ElementState) drop() { drop_element_state(mut state) }
fn drop_element_state(mut state ElementState) { state.core.drop()
	state.tooltip.drop() }
@[markused]
fn (mut core StateCore) drop() {
	if isnil(core.cell) { return }
	core.cell.mutex.lock()
	drop_owned(core.cell.state)
	core.cell.mutex.unlock()
	core.cell.mutex.destroy()
	unsafe {
		free(core.cell.mutex)
		free(core.cell)
		core.cell = nil
	}
}

pub fn (state &ElementState) snapshot() StateSnapshot {
	mut core := state.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return StateSnapshot{
			clicked: core.state.clicked
			hover: core.state.hover
			hover_listener_state: core.state.hover_listener_state
			pending_mouse_down: core.state.pending_mouse_down
			pending_keyboard_down: core.state.pending_keyboard_down
		}
	}
}

pub fn (event &DragMoveEvent) drag['a](app &'a App) &'a HostResource {
	assert app.active_drag.len > 0
	assert app.active_drag[0].type_id == event.type_id
	return &app.active_drag[0].value
}
pub fn (event &'a DragMoveEvent) dragged_item['a]() &'a HostResource { return &event.value }
pub fn (state &ElementClickedState) is_clicked() bool { return state.element || state.group }

pub fn (mode HoverListenerMode) is_hovered(hitbox Hitbox, window &Window) bool {
	return window.hooks.is_hovered(&window.owner, hitbox.id, mode == .input_modality_independent)
}
pub fn (hitbox Hitbox) is_hovered(window &Window) bool {
	return window.hooks.is_hovered(&window.owner, hitbox.id, false)
}
pub fn (hitbox Hitbox) should_handle_scroll(window &Window) bool {
	return window.hooks.should_scroll(&window.owner, hitbox.id)
}
pub fn (mut window Window) refresh() { window.hooks.refresh(&window.owner) }
pub fn (mut window Window) notify(view u64) { window.hooks.notify(&window.owner, view) }

pub fn group_get(name &string, app &App) ?u64 {
	for i in 0 .. app.groups.len {
		if app.groups[i].name == *name {
			if app.groups[i].hitboxes.len > 0 { return app.groups[i].hitboxes.last() }
			return none
		}
	}
	return none
}
pub fn group_push(name string, hitbox u64, mut app App) {
	for i in 0 .. app.groups.len {
		if app.groups[i].name == name {
			app.groups[i].hitboxes << hitbox
			return
		}
	}
	app.groups << GroupEntry{ name: name, hitboxes: [hitbox] }
}
pub fn group_pop(name &string, mut app App) {
	for i in 0 .. app.groups.len {
		if app.groups[i].name == *name {
			if app.groups[i].hitboxes.len > 0 { app.groups[i].hitboxes.delete_last() }
			return
		}
	}
	panic('group hitbox stack is absent')
}

pub fn (state &ElementState) pending_state() PendingState { return PendingState{ core: state.core.clone() } }
pub fn (state &PendingState) clone() PendingState { return PendingState{ core: state.core.clone() } }
@[markused]
pub fn (mut state PendingState) drop() { drop_pending_state(mut state) }
fn drop_pending_state(mut state PendingState) { state.core.drop() }
pub fn (state &PendingState) has_mouse_down() bool {
	mut core := state.cell()
	{
		core.mutex.rlock()
		defer { core.mutex.runlock() }
		return core.state.pending_mouse_down != none }
}

@[markused]
fn (mut core AnchorCore) drop() {
	if isnil(core.cell) { return }
	core.cell.mutex.lock()
	drop_owned(core.cell.state)
	core.cell.mutex.unlock()
	core.cell.mutex.destroy()
	unsafe {
		free(core.cell.mutex)
		free(core.cell)
		core.cell = nil
	}
}

// Cell references borrow their public owner. They never escape this module.
// The only raw-memory operations are the final-owner destructors above.
fn (handle &'a ScrollHandle) cell['a]() &'a ScrollCell { return handle.core.get().cell }
fn (anchor &'a ScrollAnchor) cell['a]() &'a AnchorCell { return anchor.core.get().cell }
fn (state &'a ElementState) cell['a]() &'a StateCell { return state.core.get().cell }
fn (state &'a PendingState) cell['a]() &'a StateCell { return state.core.get().cell }
fn (state &'a TooltipState) cell['a]() &'a TooltipCell { return state.core.get().cell }
