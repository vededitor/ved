// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (mut self Workspace) move_focused_panel_to_next_position(mut window Window, mut cx WorkspaceContext) {
	for dock in self.docks {
		if !dock.has_focus(window) { continue }
		if panel := dock.active_panel() {
			if window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id) {
				cx.emit('panel.move_to_next_position', panel.id, {})
			}
		}
		return
	}
}

pub fn (self &Workspace) is_dock_at_position_open(position DockPosition) bool {
	for dock in self.docks { if dock.position == position { return dock.open } }
	return false
}

pub fn (mut self Workspace) toggle_dock(side DockPosition, mut window Window, mut cx WorkspaceContext) {
	index := self.dock_index(side) or { return }
	other_zoomed := self.zoomed != none && self.zoomed_position != ?DockPosition(side)
	was_visible := self.docks[index].open && !other_zoomed
	if panel := self.docks[index].active_panel() {
		cx.emit('telemetry.panel_button_clicked', panel.id, {
			'name':         panel.name
			'toggle_state': (!was_visible).str()
		})
	}
	if was_visible { self.save_open_dock_positions() }
	self.docks[index].open = !was_visible
	if self.docks[index].active_panel() == none {
		for panel in self.docks[index].panels {
			if panel.enabled {
				self.docks[index].active_panel_id = panel.id
				break
			}
		}
	}
	mut reveal := false
	mut focus_center := false
	if panel := self.docks[index].active_panel() {
		if was_visible {
			focus_center = window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id)
		} else {
			window.focus_id = panel.activation_focus_id
			reveal = true
		}
	}
	if reveal { self.dismiss_zoomed_items_to_reveal(side, mut window, mut cx) }
	if focus_center {
		if pane := self.active_pane() { window.focus_id = pane.focus_id }
	}
	cx.notify()
	self.serialize_workspace(mut window, mut cx)
}

pub fn (self &Workspace) dock_index(position DockPosition) ?int {
	for index, dock in self.docks { if dock.position == position { return index } }
	return none
}

pub fn (self &Workspace) active_dock(window Window) ?Dock {
	for dock in self.docks { if dock.open && dock.has_focus(window) { return dock.clone() } }
	return none
}

pub fn (mut self Workspace) close_active_dock(mut window Window, mut cx WorkspaceContext) bool {
	if dock := self.active_dock(window) {
		self.save_open_dock_positions()
		if index := self.dock_index(dock.position) { self.docks[index].open = false }
		return true
	}
	return false
}

pub fn (mut self Workspace) close_all_docks(mut window Window, mut cx WorkspaceContext) {
	self.save_open_dock_positions()
	for mut dock in self.docks { dock.open = false }
	if pane := self.active_pane() { window.focus_id = pane.focus_id }
	cx.notify()
	self.serialize_workspace(mut window, mut cx)
}

pub fn (self &Workspace) get_open_dock_positions() []DockPosition {
	mut result := []DockPosition{}
	for dock in self.docks { if dock.open { result << dock.position } }
	return result
}

// Remember a nonempty dock configuration for Toggle All Docks.
pub fn (mut self Workspace) save_open_dock_positions() {
	positions := self.get_open_dock_positions()
	if positions.len > 0 { self.last_open_dock_positions = positions }
}

// Close open docks, or restore the last remembered configuration when closed.
pub fn (mut self Workspace) toggle_all_docks(mut window Window, mut cx WorkspaceContext) {
	if self.get_open_dock_positions().len > 0 {
		self.close_all_docks(mut window, mut cx)
	} else if self.last_open_dock_positions.len > 0 {
		self.restore_last_open_docks(mut window, mut cx)
	}
}

// Reopen remembered docks and consume the saved positions.
pub fn (mut self Workspace) restore_last_open_docks(mut window Window, mut cx WorkspaceContext) {
	positions := self.last_open_dock_positions.clone()
	self.last_open_dock_positions.clear()
	for position in positions {
		if index := self.dock_index(position) { self.docks[index].open = true }
	}
	if pane := self.active_pane() { window.focus_id = pane.focus_id }
	cx.notify()
	self.serialize_workspace(mut window, mut cx)
}

// Focus the registered panel matching the external type key.
pub fn (mut self Workspace) focus_panel(kind string, mut window Window, mut cx WorkspaceContext) ?Panel {
	return self.focus_or_unfocus_panel(kind, true, mut window, mut cx)
}

// Focus a panel or return focus to the center; optionally close the panel.
pub fn (mut self Workspace) toggle_panel_focus(kind string, mut window Window, mut cx WorkspaceContext) bool {
	mut should_focus := true
	if panel := self.panel(kind) {
		should_focus = !window.contains_focus(panel.focus_id) && !window.contains_focus(panel.activation_focus_id)
	}
	result := self.focus_or_unfocus_panel(kind, should_focus, mut window, mut cx)
	did_focus := result != none && should_focus
	if !did_focus && self.item_ops.close_panel_on_toggle {
		self.close_panel(kind, mut window, mut cx)
	}
	cx.emit('telemetry.panel_button_clicked', self.id, {
		'name':         kind
		'toggle_state': did_focus.str()
	})
	return did_focus
}

pub fn (mut self Workspace) focus_center_pane(mut window Window, mut cx WorkspaceContext) {
	if item := self.active_item() {
		window.focus_id = item.focus_id
	} else {
		cx.emit('log.error', self.id, {
			'message': 'Could not find a focus target when switching focus to the center panes'
		})
	}
}

pub fn (mut self Workspace) activate_panel_for_proto_id(panel_id u64, mut window Window, mut cx WorkspaceContext) ?Panel {
	for index, dock in self.docks {
		for panel in dock.panels {
			if panel.remote_id == ?u64(panel_id) {
				self.docks[index].active_panel_id = panel.id
				self.docks[index].open = true
				cx.notify()
				self.serialize_workspace(mut window, mut cx)
				return panel.clone()
			}
		}
	}
	return none
}

pub fn (mut self Workspace) focus_or_unfocus_panel(kind string, should_focus bool, mut window Window, mut cx WorkspaceContext) ?Panel {
	mut result := ?Panel(none)
	for index, dock in self.docks {
		mut found := false
		for panel in dock.panels {
			if panel.kind != kind && panel.key != kind { continue }
			self.docks[index].active_panel_id = panel.id
			if should_focus {
				self.docks[index].open = true
				window.focus_id = panel.activation_focus_id
			} else {
				if pane := self.active_pane() { window.focus_id = pane.focus_id }
			}
			result = panel.clone()
			found = true
			break
		}
		if found {
			self.serialize_workspace(mut window, mut cx)
			break
		}
	}
	cx.notify()
	return result
}

pub fn (mut self Workspace) open_panel(kind string, mut window Window, mut cx WorkspaceContext) {
	for mut dock in self.docks {
		for panel in dock.panels {
			if panel.kind == kind || panel.key == kind {
				dock.active_panel_id = panel.id
				dock.open = true
				break
			}
		}
	}
}

// Dismiss a zoomed center item or other dock before revealing the target panel.
pub fn (mut self Workspace) reveal_panel(kind string, mut window Window, mut cx WorkspaceContext) {
	mut position := ?DockPosition(none)
	for dock in self.docks {
		for panel in dock.panels {
			if panel.kind == kind || panel.key == kind {
				position = dock.position
				break
			}
		}
	}
	self.dismiss_zoomed_items_to_reveal(position, mut window, mut cx)
	self.open_panel(kind, mut window, mut cx)
}

pub fn (mut self Workspace) close_panel(kind string, mut window Window, mut cx WorkspaceContext) {
	for mut dock in self.docks {
		for panel in dock.panels {
			if panel.kind == kind || panel.key == kind {
				dock.open = false
				break
			}
		}
	}
}

pub fn (self &Workspace) panel(kind string) ?Panel {
	for dock in self.docks {
		for panel in dock.panels {
			if panel.kind == kind || panel.key == kind { return panel.clone() }
		}
	}
	return none
}

// A zoomed dock gets fallback focus. Focusing the center would dismiss it.
pub fn (self &Workspace) fallback_focus_handle(window Window) u64 {
	for dock in self.docks {
		if !dock.open { continue }
		if panel := dock.active_panel() {
			if panel.zoomed { return panel.activation_focus_id }
		}
	}
	if pane := self.active_pane() { return pane.focus_id }
	return 0
}

pub fn (mut self Workspace) dismiss_zoomed_items_to_reveal(dock_to_reveal ?DockPosition, mut window Window, mut cx WorkspaceContext) {
	// Unzoom center panes, retaining the active one only when revealing center.
	for mut pane in self.panes {
		if pane.id != self.active_pane_id || dock_to_reveal != none { pane.zoomed = false }
	}
	mut focus_center := false
	for mut dock in self.docks {
		if ?DockPosition(dock.position) == dock_to_reveal { continue }
		if panel := dock.active_panel() {
			if panel.zoomed {
				focus_center = focus_center || window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id)
				dock.open = false
			}
		}
	}
	if focus_center {
		if pane := self.active_pane() { window.focus_id = pane.focus_id }
	}
	if self.zoomed_position != dock_to_reveal {
		self.zoomed = none
		self.zoomed_position = none
		cx.emit('workspace.zoom_changed', self.id, {})
	}
	cx.notify()
}
