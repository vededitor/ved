// SPDX-License-Identifier: GPL-3.0-or-later
module workspacedock

import sync.arc

pub enum DockSignalKind {
	focus
	focus_in
	observed
	workspace_zoom
	panel_observed
	panel_position
	panel_default_size
	panel_event
	resize_mouse_up
}

pub struct DockSignal {
pub:
	kind            DockSignalKind
	panel_id        u64
	panel_event     PanelEvent
	zoom_layer_open bool
	click_count     int
}

pub struct WeakDock implements IClone, Drop {
mut:
	owner arc.Weak[workspacedock.DockCell]
}

pub fn (d &DockHandle) downgrade() WeakDock { return WeakDock{ owner: d.owner.downgrade() } }

pub fn (d &WeakDock) clone() WeakDock { return WeakDock{ owner: d.owner.clone() } }

pub fn (d &WeakDock) upgrade() ?DockHandle {
	owner := d.owner.upgrade() or { return none }
	return DockHandle{ owner: owner }
}

@[markused]
fn (mut d WeakDock) drop() { d.owner.drop() }

// The installed GPUI adapter owns this capture for detached workspace observers.
// It must release it when those observers are cancelled. No strong Dock cycle exists.
pub struct DockListeners implements Owned, Drop {
mut:
	dock          WeakDock
	subscriptions []Subscription
}

pub fn (listeners &DockListeners) dispatch(signal DockSignal) bool {
	mut dock := listeners.dock.upgrade() or { return false }
	defer { dock.drop() }
	return dock.dispatch(signal)
}

@[markused]
fn (mut listeners DockListeners) drop() {
	for listeners.subscriptions.len > 0 {
		mut sub := listeners.subscriptions.pop()
		sub.drop()
	}
	unsafe { listeners.subscriptions.free() }
	listeners.dock.drop()
}

pub fn (handle &DockHandle) dispatch(signal DockSignal) bool {
	mut cell := unsafe { handle.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	return cell.dock.dispatch(signal)
}

pub fn (mut d Dock) dispatch(signal DockSignal) bool {
	match signal.kind {
		.focus { d.on_focus() }
		.focus_in { d.on_focus_in() }
		.observed { d.on_observed() }
		.workspace_zoom { d.zoom_layer_open = signal.zoom_layer_open }
		.panel_observed { d.environment.notify() }
		.panel_position { d.on_panel_position_changed(signal.panel_id) }
		.panel_default_size { d.on_panel_default_size_changed(signal.panel_id) }
		.panel_event { d.on_panel_event(signal.panel_id, signal.panel_event) }
		.resize_mouse_up {
			if signal.click_count == 2 {
				d.reset_panel_sizes()
				d.serialize_workspace()
				return true
			}
		}
	}
	return false
}

fn (d &Dock) on_focus() {
	if entry := d.active_panel_entry() {
		d.environment.focus(entry.panel.activation_focus_handle())
	}
}

fn (d &Dock) on_focus_in() {
	panel := d.active_panel() or { return }
	mut workspace := d.workspace.upgrade() or { return }
	defer { workspace.drop() }
	w := workspace.owner.get()
	if panel.is_zoomed() {
		w.api.set_zoom(&w.resource, panel.panel_id(), d.dock_position)
	} else {
		w.api.set_zoom(&w.resource, none, none)
	}
	w.api.emit_zoom_changed(&w.resource)
	w.api.dismiss_zoomed_items_to_reveal(&w.resource, d.dock_position)
	w.api.update_active_view_for_followers(&w.resource)
}

fn (d &Dock) on_observed() {
	mut workspace := d.workspace.upgrade() or { return }
	defer { workspace.drop() }
	w := workspace.owner.get()
	if d.opened {
		if panel := d.active_panel() {
			if panel.is_zoomed() {
				w.api.set_zoom(&w.resource, panel.panel_id(), d.dock_position)
				w.api.emit_zoom_changed(&w.resource)
				return
			}
		}
	}
	if w.api.zoomed_position(&w.resource) == ?DockPosition(d.dock_position) {
		w.api.set_zoom(&w.resource, none, none)
		w.api.emit_zoom_changed(&w.resource)
	}
}

fn (mut d Dock) on_panel_position_changed(panel_id u64) {
	panel := d.panel_for_id(panel_id) or { return }
	position := panel.position()
	if position == d.dock_position { return }
	mut workspace := d.workspace.upgrade() or { return }
	defer { workspace.drop() }
	w := workspace.owner.get()
	mut target := w.api.dock(&w.resource, position) or { return }
	defer { target.drop() }
	mut cell := unsafe { target.owner.get() }
	cell.mutex.lock()
	defer { cell.mutex.unlock() }
	d.move_panel_to(panel_id, mut cell.dock)
}

pub fn (mut d Dock) move_panel_to(panel_id u64, mut target Dock) bool {
	borrowed := d.panel_for_id(panel_id) or { return false }
	mut panel := borrowed.clone()
	defer { panel.drop() }
	position := panel.position()
	if position == d.dock_position { return false }
	mut workspace := d.workspace.upgrade() or { return false }
	defer { workspace.drop() }
	w := workspace.owner.get()
	if panel.is_zoomed() { w.api.set_zoom_position(&w.resource, position) }
	mut was_visible := false
	if current := d.visible_panel() { was_visible = current.panel_id() == panel_id }
	mut size := d.stored_panel_size_state(&panel) or { PanelSizeState{} }
	if d.dock_position.axis() != position.axis() { size = PanelSizeState{} }
	if !d.remove_panel(panel_id) {
		// Panel was already moved from this dock
		return false
	}
	index := target.add_panel(panel.clone())
	target.set_panel_size_state(&panel, size)
	if was_visible {
		target.set_open(true)
		target.activate_panel(index)
	}
	w.api.serialize(&w.resource)
	return true
}

fn (mut d Dock) on_panel_default_size_changed(panel_id u64) {
	for mut entry in d.panel_entries {
		if entry.panel.panel_id() != panel_id { continue }
		size := entry.panel.default_size()
		if size == entry.last_default_size { return }
		entry.last_default_size = size
		entry.size_state.size = none
		entry.panel.size_state_changed()
		d.environment.notify()
		return
	}
}

fn (mut d Dock) on_panel_event(panel_id u64, event PanelEvent) {
	borrowed := d.panel_for_id(panel_id) or { return }
	mut panel := borrowed.clone()
	defer { panel.drop() }
	match event {
		.zoom_in {
			mut view := panel.to_any()
			defer { view.drop() }
			d.set_panel_zoomed(&view, true)
			if !d.environment.contains_focused(panel.panel_focus_handle()) {
				d.environment.focus(panel.activation_focus_handle())
			}
			if owned_workspace := d.workspace.upgrade() {
				mut workspace := owned_workspace
				defer { workspace.drop() }
				w := workspace.owner.get()
				w.api.set_zoom(&w.resource, panel.panel_id(), panel.position())
				w.api.emit_zoom_changed(&w.resource)
			}
		}
		.zoom_out {
			mut view := panel.to_any()
			defer { view.drop() }
			d.set_panel_zoomed(&view, false)
			if owned_workspace := d.workspace.upgrade() {
				mut workspace := owned_workspace
				defer { workspace.drop() }
				w := workspace.owner.get()
				if w.api.zoomed_position(&w.resource) == ?DockPosition(d.dock_position) {
					w.api.set_zoom(&w.resource, none, none)
					w.api.emit_zoom_changed(&w.resource)
				}
				d.environment.notify()
			}
		}
		.activate {
			for i in 0 .. d.panel_entries.len {
				entry := &d.panel_entries[i]
				if entry.panel.panel_id() == panel_id {
					d.activate_panel(i)
					d.set_open(true)
					d.environment.focus(panel.activation_focus_handle())
					break
				}
			}
		}
		.close {
			if current := d.visible_panel() {
				if current.panel_id() == panel_id { d.set_open(false) }
			}
		}
	}
}
